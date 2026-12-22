extends Node
## Run as the main scene in a Godot process of its own by
## tests/test_game_settings.gd, as the game is: it prints what the
## GameSettings autoload made of the player's file as one line,
## "PROBE={json}", then sets the choices in its arguments ("-- ssao=high") and
## quits at once, before the delayed save.


func _ready() -> void:
	var settings: Node = get_node("/root/GameSettings")
	var environment: Environment = $WorldEnvironment.environment
	print("PROBE=" + JSON.stringify({
		"persistent": settings.persistent,
		"path": ProjectSettings.globalize_path(settings.path),
		"changed": settings.changed_from_defaults(),
		"ssao": environment.ssao_enabled,
		"max_fps": Engine.max_fps,
		"ui_scale": get_tree().root.content_scale_factor,
	}))
	for arg in OS.get_cmdline_user_args():
		settings.set_value(arg.get_slice("=", 0), arg.get_slice("=", 1))
	get_tree().quit()
