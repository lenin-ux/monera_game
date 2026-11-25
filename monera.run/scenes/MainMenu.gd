extends Control

# MODOS DE LA VENTANA DE CUENTA
enum Mode { LOGIN, REGISTER, SIGNED_IN }

const DIALOG := "NameOverlay/DialogCenter/DialogPanel/DialogContents/"
const MSG_NO_CONNECTION := "No se pudo conectar con el servidor de cuentas"
const MSG_CONNECTING := "Conectando…"

# BOTONES DEL MENÚ
@onready var play_button: BaseButton = $MainContent/MenuButtons/PlayButton

# VENTANA DE CUENTA
@onready var name_overlay: Control = $NameOverlay
@onready var tab_row: Control = get_node(DIALOG + "TabRow")
@onready var login_tab_button: Button = get_node(DIALOG + "TabRow/LoginTabButton")
@onready var register_tab_button: Button = get_node(DIALOG + "TabRow/RegisterTabButton")
@onready var prompt_label: Label = get_node(DIALOG + "Prompt")
@onready var email_input: LineEdit = get_node(DIALOG + "EmailInput")
@onready var name_input: LineEdit = get_node(DIALOG + "NameInput")
@onready var password_input: LineEdit = get_node(DIALOG + "PasswordInput")
@onready var error_label: Label = get_node(DIALOG + "ErrorLabel")
@onready var enter_button: Button = get_node(DIALOG + "EnterButton")
@onready var logout_button: Button = get_node(DIALOG + "LogoutButton")
@onready var back_button: Button = get_node(DIALOG + "BackButton")

# AUDIO
@onready var intro_music: AudioStreamPlayer = $IntroMusic
@onready var loop_music: AudioStreamPlayer = $LoopMusic
@onready var enter_sound: AudioStreamPlayer = $EnterSound

# ESTADO
var music_started: bool = false
var entering_game: bool = false
var request_in_progress: bool = false
var mode: Mode = Mode.LOGIN
var api: ApiClient


func _ready() -> void:
	name_overlay.hide()

	api = ApiClient.new()
	add_child(api)

	# Botones
	play_button.pressed.connect(_on_play_pressed)
	login_tab_button.pressed.connect(_set_mode.bind(Mode.LOGIN))
	register_tab_button.pressed.connect(_set_mode.bind(Mode.REGISTER))
	enter_button.pressed.connect(_on_enter_pressed)
	logout_button.pressed.connect(_on_logout_pressed)
	back_button.pressed.connect(_on_back_pressed)

	# Confirmar con Enter en cualquier campo
	for input: LineEdit in [email_input, name_input, password_input]:
		input.text_submitted.connect(_on_text_submitted)

	# Al terminar la introducción, comenzar el loop
	intro_music.finished.connect(_on_intro_finished)

	# En escritorio, reproducir al iniciar el menú
	if not OS.has_feature("web"):
		start_menu_music()

	# Mensaje que dejó la partida al rechazar la cuenta
	if not Session.auth_error.is_empty():
		_open_account_window(Mode.LOGIN)
		_show_message(Session.auth_error)
		Session.auth_error = ""


# INICIAR MÚSICA DEL MENÚ
func start_menu_music() -> void:
	if music_started or entering_game:
		return

	music_started = true

	if intro_music.stream != null:
		intro_music.play()
	elif loop_music.stream != null:
		loop_music.play()


# TERMINÓ LA INTRODUCCIÓN
func _on_intro_finished() -> void:
	if entering_game:
		return

	if loop_music.stream != null:
		loop_music.play()


# BOTÓN JUGAR
func _on_play_pressed() -> void:
	# En navegador, iniciar música con interacción
	if OS.has_feature("web"):
		start_menu_music()

	if Session.token.is_empty():
		_open_account_window(Mode.LOGIN)
	else:
		_open_account_window(Mode.SIGNED_IN)


func _open_account_window(new_mode: Mode) -> void:
	name_overlay.show()
	password_input.clear()
	_set_mode(new_mode)


# CAMBIAR DE MODO (PESTAÑAS O SESIÓN INICIADA)
func _set_mode(new_mode: Mode) -> void:
	mode = new_mode
	var signed_in := mode == Mode.SIGNED_IN

	tab_row.visible = not signed_in
	email_input.visible = not signed_in
	password_input.visible = not signed_in
	name_input.visible = mode == Mode.REGISTER
	logout_button.visible = signed_in

	login_tab_button.set_pressed_no_signal(mode == Mode.LOGIN)
	register_tab_button.set_pressed_no_signal(mode == Mode.REGISTER)

	match mode:
		Mode.LOGIN:
			prompt_label.text = "Inicia sesión"
			enter_button.text = "Entrar"
		Mode.REGISTER:
			prompt_label.text = "Crea tu cuenta"
			enter_button.text = "Crear cuenta"
		Mode.SIGNED_IN:
			prompt_label.text = "Sesión iniciada como %s" % Session.username
			enter_button.text = "Jugar"

	_show_message("")

	if signed_in:
		enter_button.grab_focus()
	else:
		email_input.grab_focus()


func _show_message(message: String) -> void:
	error_label.text = message
	error_label.visible = not message.is_empty()


# BOTÓN CANCELAR
func _on_back_pressed() -> void:
	name_overlay.hide()
	play_button.grab_focus()


# CERRAR SESIÓN
func _on_logout_pressed() -> void:
	Session.clear_session()
	password_input.clear()
	_set_mode(Mode.LOGIN)


# PRESIONAR ENTER EN UN CAMPO
func _on_text_submitted(_text: String) -> void:
	_on_enter_pressed()


# BOTÓN PRINCIPAL: ENTRAR, CREAR CUENTA O JUGAR
func _on_enter_pressed() -> void:
	if request_in_progress or entering_game:
		return

	if mode == Mode.SIGNED_IN:
		_start_game()
		return

	var registering := mode == Mode.REGISTER
	var username := name_input.text.strip_edges()

	# Avisar rápido; la API vuelve a validar
	var validation_error := AccountRules.email_error(email_input.text)
	if validation_error.is_empty() and registering:
		validation_error = AccountRules.username_error(username)
	if validation_error.is_empty():
		validation_error = AccountRules.password_error(password_input.text)

	if not validation_error.is_empty():
		_show_message(validation_error)
		return

	var body := {
		"email": AccountRules.normalize_email(email_input.text),
		"password": password_input.text,
	}
	if registering:
		body["username"] = username

	var route: String = "/register" if registering else "/login"
	var url: String = Session.get_api_base_url() + route

	_set_busy(true)
	_show_message(MSG_CONNECTING)

	var response: Dictionary = await api.post_json(url, body)

	if not is_inside_tree():
		return

	_set_busy(false)

	var status: int = response["status"]
	var data: Dictionary = response["data"]
	var token := str(data.get("token", ""))

	if (status == 200 or status == 201) and not token.is_empty():
		Session.username = str(data.get("username", ""))
		Session.token = token
		_show_message("")
		_start_game()
	elif status == 0 or status == 200 or status == 201:
		_show_message(MSG_NO_CONNECTION)
	else:
		_show_message(str(data.get("error", MSG_NO_CONNECTION)))


# BLOQUEAR LA VENTANA MIENTRAS SE ESPERA
func _set_busy(busy: bool) -> void:
	request_in_progress = busy

	for input: LineEdit in [email_input, name_input, password_input]:
		input.editable = not busy

	for button: BaseButton in [
		login_tab_button,
		register_tab_button,
		enter_button,
		logout_button,
		back_button
	]:
		button.disabled = busy


# ENTRAR A LA PARTIDA
func _start_game() -> void:
	if entering_game:
		return

	entering_game = true

	# Evitar múltiples entradas
	_set_busy(true)

	# Detener música del menú
	intro_music.stop()
	loop_music.stop()

	# Reproducir sonido de entrada completo
	if enter_sound.stream != null:
		enter_sound.play()
		await enter_sound.finished

	if not is_inside_tree():
		return

	# Cargar el mundo multijugador
	var error := get_tree().change_scene_to_file(
		"res://scenes/World.tscn"
	)

	if error != OK:
		push_error("No se pudo cargar World.tscn")
		entering_game = false
		_set_busy(false)
