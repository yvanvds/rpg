extends SceneTree
## Pictures and frame times of the trial of three grounds (#277;
## docs/design/world-building.md, "The trial of three grounds"), each beside the old
## ground, for the owner to judge. It needs the built world and a GPU, and a user:// of
## its own, because it changes the graphics settings:
##
##     XDG_DATA_HOME=DIR/xdg xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . \
##         -s tools/render_ground_trial.gd -- --out DIR
##     ... -- --out DIR --only beach --view above --ground new --settings defaults      # each repeatable
##     ... -- --out DIR --flicker --ground new --settings defaults --view eye      # how calm it is
##
## It writes <place>_<view>_<ground>_<settings>.png, at 1920 x 1080: at eye level behind the
## player, close to their feet, from 10 m and from 50 m up, and straight down on 10 m; with the old and the new ground; and with
## the default graphics settings and those that the owner plays with, SDFGI and all. The
## time is the mean of [constant TIMED] frames, as tools/measure_world_walk.gd takes it.
## With --flicker it measures instead how much of the new ground flickers when the camera
## walks, as tools/ground_flicker.gd says, and writes the frames of that walk.

const SCENE := "res://scenes/debug/world_walk.tscn"
const GroundTrial := preload("res://scripts/debug/ground_trial.gd")
const GroundFlicker := preload("res://tools/ground_flicker.gd")
const SIZE := Vector2i(1920, 1080)
## The camera from the player's feet: how far behind them, to the right, up, how many
## degrees it looks up, and how many it sees from the top to the bottom.
const VIEWS := {
	"eye": [4.2, 0.9, 1.75, -9.0, 65.0],
	"feet": [1.5, 0.25, 1.35, -42.0, 65.0],
	"low": [11.0, 0.0, 10.0, -36.0, 65.0],
	"above": [55.0, 0.0, 50.0, -36.0, 65.0],
	# Straight down on 10 m of ground, and as far beside it as the picture is wide.
	"down": [0.0, 0.0, 12.0, -90.0, 45.24],
}
const SETTINGS := {
	"defaults": {},
	"sdfgi": {"gi": "sdfgi", "ssao": "medium", "ssil": "high", "ssr": "medium", "volumetric_fog": "medium",
		"contact_shadows": "medium", "screen_aa": "fxaa"},
}
const GROUNDS := ["old", "new"]
const SETTLE := 90
const TIMED := 200


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := ""
	var flicker := false
	var picked := {"--only": [], "--view": [], "--ground": [], "--settings": []}
	var known := {"--only": GroundTrial.PLACES.keys(), "--view": VIEWS.keys(), "--ground": GROUNDS, "--settings": SETTINGS.keys()}
	var args := OS.get_cmdline_user_args()
	if "--flicker" in args:
		flicker = true
		args.remove_at(args.find("--flicker"))
	for i in range(0, args.size(), 2):
		var value := args[i + 1] if i + 1 < args.size() else ""
		if args[i] == "--out" and not value.is_empty():
			out = value
		elif known.has(args[i]) and value in known[args[i]]:
			picked[args[i]].append(value)
		else:
			_fail("it does not know \"%s %s\"" % [args[i], value])
			return
	if out.is_empty() or DisplayServer.get_name() == "headless":
		_fail("give a folder for the pictures: --out DIR" if out.is_empty() else "it draws, so run it under xvfb-run")
		return
	if OS.get_environment("XDG_DATA_HOME").is_empty():
		_fail("give it a user:// of its own with XDG_DATA_HOME, because it changes the graphics settings")
		return
	for option: String in picked:
		if picked[option].is_empty():
			picked[option] = known[option]
	DirAccess.make_dir_recursive_absolute(out)

	var walk: Node3D = load(SCENE).instantiate()
	walk.read_arguments = false
	walk.trial = GroundTrial.PLACES.keys()[0]
	root.add_child(walk)
	if not walk.problem.is_empty():
		_fail(walk.problem)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = SIZE
	(walk.get_node(^"Ui") as CanvasLayer).hide()
	walk.player.visible = not flicker
	walk.player.hud.hide()
	walk.player.hud.toasts.hide()
	var terrain: Terrain3D = walk.terrain
	var trial := {"new": [terrain.material, terrain.assets]}
	trial["old"] = [load("res://assets/ground/ground_material.tres"), load("res://assets/ground/ground_textures.tres")]
	var camera := Camera3D.new()
	camera.far = 30000.0
	walk.add_child(camera)
	var settings: Node = root.get_node("GameSettings")
	for place: String in picked["--only"]:
		walk.go_to("trial_" + place)
		for frame in 40:
			await physics_frame
		var player: Player = walk.player
		var forward := Vector3(GroundTrial.PLACES[place].look, 0, 0)
		forward = Vector3(sin(deg_to_rad(forward.x)), 0, -cos(deg_to_rad(forward.x)))
		for set_name: String in picked["--settings"]:
			settings.reset()
			settings.set_values(SETTINGS[set_name])
			Engine.max_fps = 0
			for view: String in picked["--view"]:
				var from: Array = VIEWS[view]
				var at: Vector3 = player.global_position - forward * from[0] + forward.cross(Vector3.UP) * from[1]
				at.y = maxf(player.global_position.y if view != "above" else -INF, GroundHeight.at(terrain, at, 0.0)) + from[2]
				camera.global_position = at
				camera.fov = from[4]
				camera.rotation = Vector3(deg_to_rad(from[3]), atan2(-forward.x, -forward.z), 0)
				camera.make_current()
				terrain.set_camera(camera)
				if flicker:
					terrain.material = trial.new[0]
					terrain.assets = trial.new[1]
					var walked := "_".join([place, view, "walk", set_name])
					var clear := await GroundFlicker.measure(root, terrain, camera, forward, 0.0 if view == "above" else 0.35, out.path_join(walked))
					print("%s: %.2f %% of the pixels change clearly, %.2f %% flicker" % [walked, clear.x, clear.y])
					continue
				for ground: String in picked["--ground"]:
					terrain.material = trial[ground][0]
					terrain.assets = trial[ground][1]
					for frame in 8:
						await process_frame
					var time := _time()
					var path := out.path_join("_".join([place, view, ground, set_name]) + ".png")
					root.get_texture().get_image().save_png(path)
					print("%s: %.2f ms a frame, gpu %.2f ms" % [path.get_file(), time.x, time.y])
	quit()


## Milliseconds: (a whole frame, the GPU's part).
func _time() -> Vector2:
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for frame in SETTLE:
		RenderingServer.force_draw(false, 1.0 / 60.0)
	var gpu := 0.0
	var start := Time.get_ticks_usec()
	for frame in TIMED:
		RenderingServer.force_draw(false, 1.0 / 60.0)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
	return Vector2((Time.get_ticks_usec() - start) / 1000.0, gpu) / TIMED


func _fail(why: String) -> void:
	printerr("render_ground_trial.gd: " + why)
	quit(1)
