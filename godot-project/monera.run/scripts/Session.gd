extends Node

const API_URL_ARG := "--api-url="

# Información local del jugador
var username: String = ""

# Código de sesión entregado por la API (solo en memoria)
var token: String = ""

# Mensaje que el mundo deja para que el menú lo muestre al volver
var auth_error: String = ""


# URL BASE DE LA API DE CUENTAS
# Web: el mismo origen de la página, bajo /api.
# Escritorio y servidor: --api-url=<url> en los argumentos
# de usuario (después de --) o, si no se pasó, default_url.
func get_api_base_url(default_url: String = "http://192.168.100.42:9081") -> String:
	if OS.has_feature("web"):
		var origin: String = str(
			JavaScriptBridge.eval("window.location.origin")
		)
		return origin + "/api"

	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(API_URL_ARG):
			return arg.trim_prefix(API_URL_ARG).trim_suffix("/")

	return default_url


# CERRAR SESIÓN
func clear_session() -> void:
	username = ""
	token = ""
