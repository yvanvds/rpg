extends SceneTree
## Pictures and frame times of the grounds of the continent (#277, #305;
## docs/design/world-building.md, "Pictures of the grounds"): each of them, and where two
## meet, at the places of scripts/debug/ground_places.gd. It needs the built world and a
## GPU, and a user:// of its own, because it changes the graphics settings:
##
##     XDG_DATA_HOME=DIR/xdg xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . \
##         -s tools/render_grounds.gd -- --out DIR
##     ... -- --out DIR --only beach --view above --settings defaults      # each repeatable
##     ... -- --out DIR --flicker --settings defaults --view eye           # how calm it is
##     ... -- --out DIR --no-grass                                         # the bare ground
##     ... -- --out DIR --only plains --wind --view eye                    # frames of the wind in the grass
##
## It writes <place>_<view>_<settings>.png, at 1920 x 1080: at eye level behind the
## player, close to their feet, from 10 m and from 50 m up, and straight down on 10 m; with
## the default graphics settings and those that the owner plays with, SDFGI and all. The
## time is the mean of [constant TIMED] frames, as tools/measure_world_walk.gd takes it.
## With --flicker it measures instead how much of the ground flickers when the camera
## walks, as tools/ground_flicker.gd says, and writes the frames of that walk. With --wind it
## writes [constant WIND_FRAMES] frames of the wind, 30 for each second.

const SCENE := "res://scenes/debug/world_walk.tscn"
const GroundPlaces := preload("res://scripts/debug/ground_places.gd")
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
const SETTLE := 90
const TIMED := 200
const WIND_FRAMES := 180


func _init() -> void:
	# What it puts somewhere is there at once, and not a physics step later (#354).
	physics_interpolation = false
	_run.call_deferred()


func _run() -> void:
	var out := ""
	var flicker := false
	var grass := true
	var wind := false
	var picked := {"--only": [], "--view": [], "--settings": []}
	var known := {"--only": GroundPlaces.PLACES.keys(), "--view": VIEWS.keys(), "--settings": SETTINGS.keys()}
	var args := OS.get_cmdline_user_args()
	if "--flicker" in args:
		flicker = true
		args.remove_at(args.find("--flicker"))
	if "--no-grass" in args:
		grass = false
		args.remove_at(args.find("--no-grass"))
	if "--wind" in args:
		wind = true
		args.remove_at(args.find("--wind"))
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
	# The same in every run.
	walk.wind_strength = Wind.FAIR
	walk.with_grass = grass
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
	var camera := Camera3D.new()
	camera.far = 30000.0
	walk.add_child(camera)
	if grass:
		walk.grass.set_camera(camera)
	var settings: Node = root.get_node("GameSettings")
	for place: String in picked["--only"]:
		walk.go_to(GroundPlaces.PREFIX + place)
		for frame in 40:
			await physics_frame
		var player: Player = walk.player
		var forward := Vector3(GroundPlaces.PLACES[place].look, 0, 0)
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
				if grass:
					walk.grass.snap()
				if flicker:
					var walked := "_".join([place, view, "walk", set_name])
					var clear := await GroundFlicker.measure(root, terrain, camera, forward, 0.0 if view == "above" else 0.35, out.path_join(walked), walk.grass)
					print("%s: %.2f %% of the pixels change clearly, %.2f %% flicker" % [walked, clear.x, clear.y])
					continue
				if wind and grass:
					await _film(walk.grass, out.path_join("_".join([place, view, "wind", set_name])))
					continue
				for frame in 8:
					await process_frame
				var time := _time()
				var path := out.path_join("_".join([place, view, set_name]) + ".png")
				root.get_texture().get_image().save_png(path)
				print("%s: %.2f ms a frame, gpu %.2f ms" % [path.get_file(), time.x, time.y])
	quit()


func _film(grass: GrassField, folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	grass.wind.blows = false
	for i in WIND_FRAMES:
		grass.wind.blown = i / 30.0
		for frame in 2:
			await process_frame
		RenderingServer.force_draw(false, 0.0001)
		root.get_texture().get_image().save_png(folder.path_join("%03d.png" % i))
	grass.wind.blows = true
	print("%s: %d frames, 30 a second" % [folder, WIND_FRAMES])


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
	printerr("render_grounds.gd: " + why)
	quit(1)
