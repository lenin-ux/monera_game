# Cliente de prueba para la verificación de cuentas en el servidor del juego.
# Necesita un servidor dedicado corriendo en ws://127.0.0.1:9080:
#   godot --headless --path monera.run -- --server --api-url=http://127.0.0.1:<puerto>
#
# Uso:
#   godot --headless --path monera.run --script res://tests/test_world_client.gd -- --token=<código> --expect=spawn:<alias> [--hold=<segundos>]
#   ... --token=<código> --expect=reject-in-game | reject-expired | reject-verify
#   ... --mode=silent --expect=disconnected     (no envía código; el servidor debe cortar a los ~15 s)
#   ... --mode=quit-early --token=<código>      (se va antes de que la API responda)
extends SceneTree

const WORLD_SCENE := "res://scenes/World.tscn"
const SERVER_URL := "ws://127.0.0.1:9080"
const TIMEOUT_MS := 25000

const REJECTIONS := {
	"Esta cuenta ya está en la partida": "reject-in-game",
	"Tu sesión venció. Inicia sesión de nuevo.": "reject-expired",
	"No se pudo verificar la cuenta. Intenta más tarde.": "reject-verify",
}

var args: Dictionary = {}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			var parts := arg.substr(2).split("=", true, 1)
			args[parts[0]] = parts[1]
	_run.call_deferred()


func _arg(key: String, default_value: String = "") -> String:
	return str(args.get(key, default_value))


func _run() -> void:
	await process_frame

	var result: String
	match _arg("mode", "world"):
		"silent":
			result = await _silent_client()
		"quit-early":
			result = await _world_client(true)
		_:
			result = await _world_client(false)

	print("RESULTADO: " + result)
	var expected := _arg("expect")
	var ok := expected.is_empty() or result == expected
	print("OK" if ok else "FALLO: esperado '%s'" % expected)
	quit(0 if ok else 1)


func _is_connected() -> bool:
	var peer := get_multiplayer().multiplayer_peer
	return (
		peer != null
		and not peer is OfflineMultiplayerPeer
		and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED
	)


# Entra como un jugador normal (escena World) con el código indicado.
func _world_client(quit_early: bool) -> String:
	var session := root.get_node("Session")
	session.token = _arg("token")
	session.username = "cliente"
	change_scene_to_file(WORLD_SCENE)

	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < TIMEOUT_MS:
		await process_frame
		var scene := current_scene

		if scene == null:
			continue

		# Rechazado: la partida vuelve al menú y el menú muestra el motivo
		if scene.name == "MainMenu":
			var message: String = scene.error_label.text
			return REJECTIONS.get(message, "reject-other:" + message)

		if scene.name != "World" or not _is_connected():
			continue

		if quit_early:
			await create_timer(1.0).timeout
			return "salio"

		var me := scene.get_node_or_null("Players/%d" % get_multiplayer().get_unique_id())
		if me != null:
			var hold := float(_arg("hold", "0"))
			if hold > 0.0:
				await create_timer(hold).timeout
			return "spawn:" + str(me.get("username"))

	return "timeout"


# Se conecta sin escena World y nunca envía el código.
func _silent_client() -> String:
	var peer := WebSocketMultiplayerPeer.new()
	if peer.create_client(SERVER_URL) != OK:
		return "error"
	get_multiplayer().multiplayer_peer = peer

	var start := Time.get_ticks_msec()
	var was_connected := false
	while Time.get_ticks_msec() - start < TIMEOUT_MS:
		await process_frame
		var status := peer.get_connection_status()
		if status == MultiplayerPeer.CONNECTION_CONNECTED:
			was_connected = true
		elif was_connected and status == MultiplayerPeer.CONNECTION_DISCONNECTED:
			var seconds := (Time.get_ticks_msec() - start) / 1000.0
			return "disconnected" if seconds >= 10.0 else "disconnected-early"

	return "timeout"
