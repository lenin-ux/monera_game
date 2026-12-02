# Prueba de la ventana de cuenta del menú.
# Sin API (validaciones y error de conexión):
#   godot --headless --path monera.run --script res://tests/test_main_menu.gd -- --mode=offline --api-url=http://127.0.0.1:1
# Con la API corriendo (registro, errores de la API y cierre de sesión):
#   godot --headless --path monera.run --script res://tests/test_main_menu.gd -- --mode=online --api-url=http://127.0.0.1:<puerto>
extends SceneTree

const MENU_SCENE := "res://scenes/MainMenu.tscn"
const USUARIO := "El usuario debe tener de 3 a 16 letras, números o _"

var fallos: Array[String] = []
var session: Node


func _check(caso: String, obtenido: Variant, esperado: Variant) -> void:
	if obtenido != esperado:
		fallos.append("%s: esperado '%s', obtuvo '%s'" % [caso, esperado, obtenido])


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	session = root.get_node_or_null("Session")

	if session == null:
		fallos.append("No se encontró el autoload Session")
	elif "--mode=online" in OS.get_cmdline_user_args():
		await _online_tests()
	else:
		await _offline_tests()

	for f in fallos:
		printerr(f)
	print("OK" if fallos.is_empty() else "FALLOS: %d" % fallos.size())
	quit(0 if fallos.is_empty() else 1)


func _new_menu() -> Node:
	var menu: Node = load(MENU_SCENE).instantiate()
	root.add_child(menu)
	await process_frame
	return menu


func _fill(menu: Node, email: String, alias: String, password: String) -> void:
	menu.email_input.text = email
	menu.name_input.text = alias
	menu.password_input.text = password


func _offline_tests() -> void:
	# El mensaje que deja la partida se muestra al volver al menú
	session.auth_error = "Tu sesión venció. Inicia sesión de nuevo."
	var menu := await _new_menu()
	_check("auth_error: ventana", menu.name_overlay.visible, true)
	_check("auth_error: texto", menu.error_label.text, "Tu sesión venció. Inicia sesión de nuevo.")
	_check("auth_error: se borra", session.auth_error, "")
	_check("auth_error: pestaña login", menu.name_input.visible, false)
	await _dispose(menu)

	menu = await _new_menu()
	_check("inicio: ventana oculta", menu.name_overlay.visible, false)
	menu.play_button.pressed.emit()
	_check("login: ventana", menu.name_overlay.visible, true)
	_check("login: título", menu.prompt_label.text, "Inicia sesión")
	_check("login: botón", menu.enter_button.text, "Entrar")
	_check("login: usuario oculto", menu.name_input.visible, false)
	_check("login: cerrar sesión oculto", menu.logout_button.visible, false)

	menu.register_tab_button.pressed.emit()
	_check("registro: título", menu.prompt_label.text, "Crea tu cuenta")
	_check("registro: botón", menu.enter_button.text, "Crear cuenta")
	_check("registro: usuario visible", menu.name_input.visible, true)

	_fill(menu, "a@b", "Pepe", "secreta123")
	await menu._on_enter_pressed()
	_check("validación correo", menu.error_label.text, "Correo no válido")

	_fill(menu, "pepe@mail.com", "ab", "secreta123")
	await menu._on_enter_pressed()
	_check("validación usuario", menu.error_label.text, USUARIO)

	_fill(menu, "pepe@mail.com", "Pepe", "1234567")
	await menu._on_enter_pressed()
	_check("validación clave", menu.error_label.text, "La contraseña debe tener al menos 8 caracteres")

	_fill(menu, "pepe@mail.com", "Pepe", "secreta123")
	await menu._on_enter_pressed()
	_check("sin API: mensaje", menu.error_label.text, "No se pudo conectar con el servidor de cuentas")
	_check("sin API: botones habilitados", menu.enter_button.disabled, false)
	_check("sin API: campos editables", menu.email_input.editable, true)
	_check("sin API: sin token", session.token, "")
	await _dispose(menu)


func _online_tests() -> void:
	var alias := "T" + str(Time.get_unix_time_from_system() * 1000).left(12).replace(".", "")
	var email := "%s@test.com" % alias.to_lower()

	# Registro correcto: guarda alias y código, y empieza a entrar
	var menu := await _new_menu()
	menu.play_button.pressed.emit()
	menu.register_tab_button.pressed.emit()
	_fill(menu, "  " + email.to_upper() + " ", alias, "secreta123")
	await menu._on_enter_pressed()
	_check("registro: alias", session.username, alias)
	_check("registro: código", session.token.length() >= 40, true)
	_check("registro: entrando", menu.entering_game, true)
	var registered_token: String = session.token
	await _dispose(menu)
	session.clear_session()

	# Errores que vienen de la API
	menu = await _new_menu()
	menu.play_button.pressed.emit()
	menu.register_tab_button.pressed.emit()
	_fill(menu, "otro" + email, alias.to_lower(), "secreta123")
	await menu._on_enter_pressed()
	_check("alias repetido", menu.error_label.text, "Ese nombre de usuario ya existe")

	# Enter repetido mientras se espera: una sola petición
	# (el script de prueba cuenta los POST /login en el log de la API)
	menu.login_tab_button.pressed.emit()
	_fill(menu, email, "", "otra-clave")
	menu._on_enter_pressed()
	_check("doble envío: botón bloqueado", menu.enter_button.disabled, true)
	menu._on_enter_pressed()
	while menu.request_in_progress:
		await process_frame
	_check("clave incorrecta", menu.error_label.text, "Correo o contraseña incorrectos")
	_check("clave incorrecta: sin código", session.token, "")
	await _dispose(menu)

	# Con sesión iniciada, Jugar muestra el alias y permite cerrar sesión
	session.username = alias
	session.token = registered_token
	menu = await _new_menu()
	menu.play_button.pressed.emit()
	_check("sesión: título", menu.prompt_label.text, "Sesión iniciada como %s" % alias)
	_check("sesión: botón", menu.enter_button.text, "Jugar")
	_check("sesión: correo oculto", menu.email_input.visible, false)
	_check("sesión: cerrar visible", menu.logout_button.visible, true)
	menu.logout_button.pressed.emit()
	_check("cerrar sesión: código", session.token, "")
	_check("cerrar sesión: título", menu.prompt_label.text, "Inicia sesión")
	await _dispose(menu)

	# Inicio de sesión correcto con el correo en mayúsculas
	menu = await _new_menu()
	menu.play_button.pressed.emit()
	_fill(menu, email.to_upper(), "", "secreta123")
	await menu._on_enter_pressed()
	_check("login: alias", session.username, alias)
	_check("login: código", session.token.length() >= 40, true)
	await _dispose(menu)


# Liberar el menú al final del cuadro, como hace un cambio de escena.
# Un free() inmediato con _start_game esperando el sonido de entrada
# hace fallar a Godot al cerrar.
func _dispose(menu: Node) -> void:
	menu.queue_free()
	await process_frame
