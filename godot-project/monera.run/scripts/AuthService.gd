extends Node

# Verifica con la API de cuentas a quién pertenece un código de sesión.
# La API corre en la misma máquina que el servidor dedicado;
# se puede cambiar con --api-url=<url> en los argumentos.

const DEFAULT_API_URL := "http://127.0.0.1:9081"

var api: ApiClient


func _ready() -> void:
	api = ApiClient.new()
	add_child(api)


# Devuelve {"status": código HTTP (0 sin respuesta), "username": String}
func verify_token(token: String) -> Dictionary:
	var url: String = Session.get_api_base_url(DEFAULT_API_URL) + "/session"
	var response: Dictionary = await api.post_json(url, {"token": token})
	var data: Dictionary = response["data"]

	return {
		"status": response["status"],
		"username": str(data.get("username", "")),
	}
