class_name AccountRules
extends RefCounted

# Reglas de las cuentas para avisar rápido en el menú.
# Son las mismas de la API (ranking_server/accounts.py),
# que sigue siendo la que decide.

const MSG_EMAIL := "Correo no válido"
const MSG_USERNAME := "El usuario debe tener de 3 a 16 letras, números o _"
const MSG_PASSWORD_SHORT := "La contraseña debe tener al menos 8 caracteres"
const MSG_PASSWORD_LONG := "La contraseña no puede tener más de 128 caracteres"

const EMAIL_PATTERN := "^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$"
const USERNAME_PATTERN := "^[A-Za-z0-9_]{3,16}$"
const PASSWORD_MIN := 8
const PASSWORD_MAX := 128


static func normalize_email(email: String) -> String:
	return email.strip_edges().to_lower()


# Cada función devuelve "" si el valor es válido,
# o el mensaje para mostrar al jugador.
static func email_error(email: String) -> String:
	var normalized := normalize_email(email)

	if normalized.length() < 3 or normalized.length() > 254:
		return MSG_EMAIL

	if RegEx.create_from_string(EMAIL_PATTERN).search(normalized) == null:
		return MSG_EMAIL

	return ""


static func username_error(username: String) -> String:
	if RegEx.create_from_string(USERNAME_PATTERN).search(username) == null:
		return MSG_USERNAME

	return ""


static func password_error(password: String) -> String:
	if password.length() < PASSWORD_MIN:
		return MSG_PASSWORD_SHORT

	if password.length() > PASSWORD_MAX:
		return MSG_PASSWORD_LONG

	return ""
