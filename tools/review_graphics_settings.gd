extends SceneTree
## Renders the village by day with each lighting technique of the settings
## window on alone, with none, at each level of anti-aliasing and with the
## presets, for the owner to compare, and times a frame of each
## (docs/design/settings.md). It sets them through the GameSettings
## autoload, as the window does.
##
## Four views ([constant VIEWS]): "square", over the village square;
## "close", a character with long hair and gear under an oak with a berry
## bush, which the painterly shaders, the hair and the leaves are judged in;
## "hair", that character's head and shoulders, which anti-aliasing (#212)
## is judged in: the strands' ends, the brows and lashes, the oak's leaves;
## and "grass", that character out on the grass instead of the dirt path,
## for the colour global illumination bounces off the ground (#251).
## The clock stands at 10:00 (--hour), and nothing moves.
##
## It writes <out>/<view>_<case>.png and <out>/frame_times.json (per view and
## case, the milliseconds the GPU takes, and a whole frame takes, to draw it
## at the --resolution given, without showing it), and prints the times. It
## needs a real renderer, not --headless. From the repo root:
##
##     xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --resolution 1920x1080 \
##         -s tools/review_graphics_settings.gd -- [--out DIR] [--hour H] [--view VIEW]... [--case CASE]...
##
## --out defaults to user://graphics_review; --view and --case (repeatable)
## pick views and cases, all by default. The output is a review render, not
## an asset: nothing is committed.

const VILLAGE := preload("res://scenes/world/village.tscn")

const VIEWS: Array[String] = ["square", "close", "hair", "grass"]
## Case -> the settings it changes from the defaults, or the preset it is.
const CASES := {
	"defaults": {},
	"sdfgi": {"gi": "sdfgi", "gi_quality": "high"},
	"ssao": {"ssao": "high"},
	"ssil": {"ssil": "high"},
	"ssr": {"ssr": "high"},
	"contact_shadows": {"contact_shadows": "high"},
	"volumetric_fog": {"volumetric_fog": "high"},
	"glow": {"glow": true},
	"msaa_off": {"msaa": "off"},
	"msaa_off_fxaa": {"msaa": "off", "screen_aa": "fxaa"},
	"msaa_off_smaa": {"msaa": "off", "screen_aa": "smaa"},
	"msaa_2x": {"msaa": "2x"},
	"msaa_2x_smaa": {"msaa": "2x", "screen_aa": "smaa"},
	"msaa_4x_fxaa": {"screen_aa": "fxaa"},
	"msaa_4x_smaa": {"screen_aa": "smaa"},
	"msaa_8x": {"msaa": "8x"},
	"msaa_8x_smaa": {"msaa": "8x", "screen_aa": "smaa"},
	"low": "low",
	"high": "high",
	"ultra": "ultra",
}
## Frames drawn before a case is timed and shot: SDFGI and the fog need a
## while to settle.
const SETTLE_FRAMES := 150
const TIMED_FRAMES := 200


func _init() -> void:
	# What it puts somewhere is there at once, and not a physics step later (#354).
	physics_interpolation = false
	var args := OS.get_cmdline_user_args()
	var out := "user://graphics_review"
	var hour := 10.0
	var views: Array[String] = []
	var cases: Array[String] = []
	var i := 0
	while i < args.size():
		var value := args[i + 1] if i + 1 < args.size() else ""
		if args[i] == "--out" and value != "":
			out = value
		elif args[i] == "--hour" and value.is_valid_float():
			hour = value.to_float()
		elif args[i] == "--view" and value in VIEWS:
			views.append(value)
		elif args[i] == "--case" and CASES.has(value):
			cases.append(value)
		else:
			_fail("unknown argument or value: %s %s" % [args[i], value])
			return
		i += 2
	if DisplayServer.get_name() == "headless":
		_fail("needs a real renderer: run it under xvfb-run, not --headless")
		return
	if views.is_empty():
		views = VIEWS.duplicate()
	if cases.is_empty():
		cases.assign(CASES.keys())
	DirAccess.make_dir_recursive_absolute(out)
	_render_all.call_deferred(out, hour, views, cases)


func _fail(message: String) -> void:
	push_error("review_graphics_settings.gd: " + message)
	quit(2)


func _render_all(out: String, hour: float, views: Array[String], cases: Array[String]) -> void:
	var clock: Node = root.get_node("GameClock")
	clock.paused = true
	clock.set_time(hour)
	var village: Village = VILLAGE.instantiate()
	var player: Player = village.get_node("%Player")
	player.capture_mouse = false
	root.add_child(village)
	player.hud.visible = false
	player.hud.toasts.visible = false
	for frame in 60:
		await physics_frame
	var cameras := {"square": _square_camera(village), "close": _close_camera(village), "hair": _hair_camera(village)}
	var on_path := player.global_position
	var on_grass := _on_ground(village, on_path + Vector3(5.0, 0.0, -6.0))
	cameras["grass"] = _character_camera(village, on_grass)
	for frame in 10:
		await physics_frame
	village.process_mode = Node.PROCESS_MODE_DISABLED

	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	var settings: Node = root.get_node("GameSettings")
	var times := {}
	for view in views:
		cameras[view].current = true
		player.global_position = on_grass if view == "grass" else on_path
		times[view] = {}
		for case in cases:
			settings.reset()
			if CASES[case] is String:
				settings.apply_preset(CASES[case])
			else:
				settings.set_values(CASES[case])
			await process_frame
			for frame in SETTLE_FRAMES:
				RenderingServer.force_draw(false, 1.0 / 60.0)
			var gpu := 0.0
			var start := Time.get_ticks_usec()
			for frame in TIMED_FRAMES:
				RenderingServer.force_draw(false, 1.0 / 60.0)
				gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
			var frame_ms := (Time.get_ticks_usec() - start) / 1000.0 / TIMED_FRAMES
			root.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [view, case]))
			times[view][case] = {"gpu_ms": snappedf(gpu / TIMED_FRAMES, 0.01), "frame_ms": snappedf(frame_ms, 0.01)}
			print("review_graphics_settings.gd: %s %s: %.2f ms on the GPU, %.2f ms a frame"
					% [view, case, gpu / TIMED_FRAMES, frame_ms])
	var file := FileAccess.open(out.path_join("frame_times.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"gpu": RenderingServer.get_video_adapter_name(),
			"resolution": [root.size.x, root.size.y], "hour": hour, "times": times}, "\t") + "\n")
	file.close()
	print("review_graphics_settings.gd: wrote %s" % ProjectSettings.globalize_path(out))
	quit(0)


func _square_camera(village: Village) -> Camera3D:
	var square := village.get_place_position("square")
	return _camera(village, square + Vector3(9.0, 3.2, 12.0), square + Vector3(-2.0, 1.2, 0.0), 70.0)


## The player in the grass by the village entrance, dressed, with long hair,
## between an oak and a berry bush.
func _close_camera(village: Village) -> Camera3D:
	var player := village.player
	var looks := CharacterAppearance.preset("human")
	looks.hair = "hair_wavy_long"
	player.set_appearance(looks)
	player.look_toward(Vector3(0.35, 0.0, 1.0))
	var world: Node = root.get_node("WorldData")
	for id in ["leather_jerkin", "iron_sword"]:
		player.inventory.add(Item.from_data(world, id))
		player.equip(id)
	var at := player.global_position
	for prop: Array in [["res://assets/trees/oak.scn", Vector3(-3.4, 0.0, -2.6)],
			["res://assets/trees/berry_bush.scn", Vector3(1.9, 0.0, -1.2)],
			["res://scenes/world/props/barrel.tscn", Vector3(-1.5, 0.0, -0.6)]]:
		var node: Node3D = load(prop[0]).instantiate()
		village.add_child(node)
		node.global_position = _on_ground(village, at + prop[1])
	return _character_camera(village, at)


## The whole of a character that stands at [param at].
func _character_camera(village: Village, at: Vector3) -> Camera3D:
	return _camera(village, at + Vector3(0.9, 1.7, 3.0), at + Vector3(-0.35, 1.25, 0.0), 50.0)


## [param spot] put on the ground under or over it.
func _on_ground(village: Village, spot: Vector3) -> Vector3:
	var ground := village.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 5.0, spot + Vector3.DOWN * 5.0))
	return ground.get("position", spot)


## The same character's head and shoulders, with the oak behind.
func _hair_camera(village: Village) -> Camera3D:
	var head := village.player.global_position + Vector3(0.0, 1.55, 0.0)
	return _camera(village, head + Vector3(0.35, 0.08, 1.15), head, 40.0)


func _camera(village: Village, from: Vector3, to: Vector3, fov: float) -> Camera3D:
	var camera := Camera3D.new()
	camera.fov = fov
	village.add_child(camera)
	camera.look_at_from_position(from, to)
	return camera
