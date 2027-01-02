extends Node3D
## The test ground of the player (scenes/debug/player_test.tscn): a slope, steps, a bench and two ladders. It can begin at any place and in any body, as exact_view.gd
## has them:
##
##     godot scenes/debug/player_test.tscn -- --at 14,0,-4 --look 0 --body elf,1.0

const ExactView := preload("res://scripts/debug/exact_view.gd")


func _ready() -> void:
	# Another scene, or a test, that has this one in it is started with words of its own.
	if get_tree().current_scene != self:
		return
	var given := {}
	var words := OS.get_cmdline_user_args()
	for i in range(0, words.size() - 1, 2):
		var flag := words[i]
		var is_known := flag in ["--at", "--look"] or flag in ExactView.FLAGS
		if not is_known or (ExactView.place_of(words[i + 1]) == Vector3.INF if flag == "--at" else not ExactView.is_valid(flag, words[i + 1])):
			push_error("no such thing: %s %s" % [flag, words[i + 1]])
			return
		given[flag] = words[i + 1]
	var player: Player = %Player
	ExactView.set_body(player, given)
	if given.has("--at"):
		player.global_position = ExactView.place_of(given["--at"])
		player.leave_water()
	if given.has("--look"):
		player.look_toward(ExactView.way_of(given["--look"].to_float()))
	ExactView.set_view(player, given)
