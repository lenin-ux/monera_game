class_name ApiClient
extends Node

# Envía peticiones JSON a la API de cuentas.

const TIMEOUT_SECONDS := 8.0


# Devuelve {"status": código HTTP, "data": Dictionary}.
# status es 0 si no hubo respuesta (sin conexión o tiempo agotado).
func post_json(url: String, body: Dictionary) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = TIMEOUT_SECONDS
	add_child(http)

	var error := http.request(
		url,
		["Content-Type: application/json"],
		HTTPClient.METHOD_POST,
		JSON.stringify(body)
	)

	if error != OK:
		http.queue_free()
		return {"status": 0, "data": {}}

	var response: Array = await http.request_completed
	http.queue_free()

	var result: int = response[0]
	var response_code: int = response[1]
	var raw_body: PackedByteArray = response[3]

	if result != HTTPRequest.RESULT_SUCCESS:
		return {"status": 0, "data": {}}

	var parsed: Variant = JSON.parse_string(raw_body.get_string_from_utf8())
	var data: Dictionary = parsed if parsed is Dictionary else {}

	return {"status": response_code, "data": data}
