# Prueba de las reglas de cuenta del cliente.
# Ejecutar: godot --headless --path monera.run --script res://tests/test_account_rules.gd
extends SceneTree

const Rules := preload("res://scripts/AccountRules.gd")
const USUARIO := "El usuario debe tener de 3 a 16 letras, números o _"

var fallos: Array[String] = []


func _check(caso: String, obtenido: String, esperado: String) -> void:
	if obtenido != esperado:
		fallos.append("%s: esperado '%s', obtuvo '%s'" % [caso, esperado, obtenido])


func _init() -> void:
	_check("normalize", Rules.normalize_email("  Ana@Mail.com "), "ana@mail.com")
	_check("email ok", Rules.email_error("  Ana@Mail.com "), "")
	_check("email sin @", Rules.email_error("sin-arroba.com"), "Correo no válido")
	_check("email sin punto", Rules.email_error("a@b"), "Correo no válido")
	_check("email espacio", Rules.email_error("a b@c.com"), "Correo no válido")
	_check("usuario ok", Rules.username_error("Ana_1"), "")
	_check("usuario corto", Rules.username_error("ab"), USUARIO)
	_check("usuario largo", Rules.username_error("x".repeat(17)), USUARIO)
	_check("usuario ñ", Rules.username_error("ñandú"), USUARIO)
	_check("clave ok", Rules.password_error("  contraseña ñ  "), "")
	_check("clave corta", Rules.password_error("1234567"), "La contraseña debe tener al menos 8 caracteres")
	_check("clave larga", Rules.password_error("x".repeat(129)), "La contraseña no puede tener más de 128 caracteres")
	for f in fallos:
		printerr(f)
	print("OK" if fallos.is_empty() else "FALLOS: %d" % fallos.size())
	quit(0 if fallos.is_empty() else 1)
