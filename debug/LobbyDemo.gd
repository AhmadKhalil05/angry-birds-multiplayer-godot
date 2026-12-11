extends Node
## Opt-in debug launcher used by tools/run_lobby.py. Normal Lobby has no CLI logic.

func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		get_window().size = Vector2i(960, 540)
	if not OS.is_debug_build():
		return
	_launch.call_deferred()


func _launch() -> void:
	var role := ""
	var selected_port := NetworkManager.PORT
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--lobby-role="):
			role = argument.get_slice("=", 1)
		elif argument.begins_with("--lobby-port="):
			selected_port = int(argument.get_slice("=", 1))
	var lobby := get_parent()
	lobby.port.value = selected_port
	if role == "host":
		DisplayServer.window_set_title("Angry Birds / Host")
		lobby.player_name.text = "Host"
		lobby._on_host_pressed()
	elif role == "client":
		DisplayServer.window_set_title("Angry Birds / Guest")
		lobby.player_name.text = "Guest"
		lobby.host_address.text = "127.0.0.1"
		lobby._on_join_pressed()
