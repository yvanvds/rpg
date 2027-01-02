extends SceneTree
## Renders the look test of climbing (#584): the real player on a ladder of the test ground (scenes/debug/player_test.tscn), who gets on, goes up and off, comes back, goes half
## way down, hangs there, goes down and off, as frame sequences to judge in motion.
##
## Each body does it once for each view: "game" is the player's own camera, "side" one beside the ladder, and "back" one behind them. It writes
## <out>/<ladder>_<body>_<view>/frame_NNNN.jpg, and steps.txt with what it measured in each frame. Join a sequence with ffmpeg, as for render_swim_look_test.gd.
##
## It needs a real renderer, and --fixed-fps, so that every frame is as long:
##
##     xvfb-run -a godot --path . --fixed-fps 30 --resolution 960x540 \
##         -s tools/render_climb_look_test.gd -- --out DIR [--ladder Loft|LowLoft]... [--only BODY]... [--view VIEW]... [--sprint]

const SCENE := "res://scenes/debug/player_test.tscn"
const ExactView := preload("res://scripts/debug/exact_view.gd")
const LADDERS: Array[String] = ["Loft", "LowLoft"]
## As "--body" of the scene has them.
const BODIES: Array[String] = ["gnome,0.0", "elf,1.0"]
const VIEWS: Array[String] = ["game", "side", "back"]
const ACTIONS: Array[StringName] = [&"move_forward", &"move_back", &"sprint"]
## What the player does: the actions held, the seconds, and what ends it sooner.
const DOES := [
	[[], 0.5, ""], [["interact"], 2.0, "on"], [["move_forward"], 30.0, "off"], [["move_forward"], 0.7, ""], [["move_back"], 0.5, ""], [[], 0.5, ""],
	[["interact"], 3.0, "on"], [["move_back"], 1.9, ""], [[], 1.5, ""], [["move_forward"], 0.7, ""], [["move_back"], 30.0, "off"], [["move_back"], 0.5, ""], [[], 0.5, ""],
]

var _out := ""
var _sprints := false


func _init() -> void:
	# What it puts somewhere is there at once, and not a physics step later (#354).
	physics_interpolation = false
	var asked := {"--ladder": [], "--only": [], "--view": []}
	var args := OS.get_cmdline_user_args()
	while not args.is_empty():
		var value := args[1] if args.size() > 1 else ""
		if args[0] == "--sprint":
			_sprints = true
			args = args.slice(1)
			continue
		if args[0] == "--out" and not value.is_empty():
			_out = value
		elif asked.has(args[0]) and not value.is_empty():
			asked[args[0]].append(value)
		else:
			_fail("it does not know %s" % args[0])
			return
		args = args.slice(2)
	if _out.is_empty() or DisplayServer.get_name() == "headless":
		_fail("give a folder with --out, and run it under xvfb-run")
		return
	_run.call_deferred(asked)


func _run(asked: Dictionary) -> void:
	for ladder: String in asked["--ladder"] if not asked["--ladder"].is_empty() else LADDERS:
		for body: String in asked["--only"] if not asked["--only"].is_empty() else BODIES:
			for view: String in asked["--view"] if not asked["--view"].is_empty() else VIEWS:
				await _render(ladder, body, view)
	quit()


func _render(at: String, body: String, view: String) -> void:
	var folder := _out.path_join("%s_%s_%s" % [at, body.get_slice(",", 0), view])
	DirAccess.make_dir_recursive_absolute(folder)
	var scene: Node3D = load(SCENE).instantiate()
	var player: Player = scene.get_node(^"%Player")
	player.capture_mouse = false
	root.add_child(scene)
	var ladder: Ladder = scene.get_node("Level/%s/Ladder" % at)
	player.set_appearance(ExactView.body_of(body))
	player.global_position = ladder.to_global(Vector3(0.25, 0.0, 0.95))
	player.leave_water()
	player.look_toward(Vector3.FORWARD.rotated(Vector3.UP, 0.2))
	var camera: Camera3D = player.get_node(^"%Camera3D")
	if view != "game":
		camera = Camera3D.new()
		camera.fov = 40.0
		scene.add_child(camera)
		camera.make_current()
	var skeleton := Gaze.skeleton_of(player.get_model())
	for frame in 20:
		await process_frame
	var shot := 0
	var log := PackedStringArray()
	for act: Array in DOES:
		for action in ACTIONS:
			if String(action) in act[0] or (_sprints and action == &"sprint" and player.climbing):
				Input.action_press(action)
			else:
				Input.action_release(action)
		if "interact" in act[0]:
			player.interact()
		var left: float = act[1]
		while left > 0.0:
			left -= 1.0 / 30.0
			if (act[2] == "on" and player.climbing) or (act[2] == "off" and not player.climbing):
				break
			await process_frame
			if view != "game":
				var tall := player._neck_height
				var middle := ladder.to_global(Vector3(0.0, player.global_position.y - ladder.global_position.y + tall * 0.55, 0.1))
				var off := Vector3(1.0, 0.12, 0.25) if view == "side" else Vector3(0.45, 0.25, 1.0)
				camera.look_at_from_position(middle + off.normalized() * (1.2 + tall * 1.55), middle)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg(folder.path_join("frame_%04d.jpg" % shot), 0.85)
			shot += 1
			var hips := (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(&"Hips"))).origin
			log.append("%d %s on=%s at=%.2v hips=%.2v eye=%.2v reach=%.2f seen=%s %s" % [shot, act[0], player.climbing, player.global_position, hips, camera.global_position,
					player._drawn_reach, player.get_node(^"%Visual").visible, player.get_prompt().get("verb", "")])
	for action in ACTIONS:
		Input.action_release(action)
	FileAccess.open(folder.path_join("steps.txt"), FileAccess.WRITE).store_string("\n".join(log))
	print("render_climb_look_test.gd: %s: %d frames" % [folder, shot])
	scene.free()
	await process_frame


func _fail(why: String) -> void:
	printerr("render_climb_look_test.gd: " + why)
	quit(1)
