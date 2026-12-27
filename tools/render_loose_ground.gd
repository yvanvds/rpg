extends SceneTree
## Films the look test of the glints on snow and dry sand and of what the wind blows (#336;
## docs/design/world-building.md, "Glints, and what the wind blows"), and of how strong the wind is (#396;
## docs/design/wind.md): the real player on the continent, who walks on while a gust comes by, as their own camera sees it.
##
## It needs a built world, a real renderer, a user:// of its own, and --fixed-fps, so that every frame is as long:
##
##     XDG_DATA_HOME=DIR/xdg xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --fixed-fps 30 \
##         -s tools/render_loose_ground.gd -- --out DIR [--at PLACE]... [--hour HOUR]... [--settings SET]... [--wind LEVEL]... [--seconds N]
##
## It writes the frames, 30 a second, to <out>/<place>_<hour>_<settings>_<wind>/. PLACE is one of [constant PLACES], or
## x,z,degrees. LEVEL is one of Wind.LEVELS (by itself "strong"), or "rises", from a breeze to a storm. With --time it
## measures instead what the glints cost, and what blows, in a gust.

const SCENE := "res://scenes/debug/world_walk.tscn"
const SIZE := Vector2i(1920, 1080)
## Where to start, and which way, in degrees from north over east.
const PLACES := {
	"snow": ["-1424,-4664", 0.0],
	"ridge": ["ground_snow", 90.0],
	"desert": ["ground_desert", 220.0],
	"beach": ["ground_beach", 191.0],
	"grassland": ["ground_grassland", 0.0],
	"desert_grass": ["ground_desert_grassland", 331.0],
	"meadow": ["ground_meadow", 20.0],
}
const SETTINGS := {
	"low": "low", "medium": "medium", "high": "high", "ultra": "ultra",
	"owner": {"gi": "sdfgi", "ssao": "medium", "ssil": "high", "ssr": "medium", "volumetric_fog": "medium",
		"contact_shadows": "medium", "screen_aa": "fxaa"},
}
## Seconds before the gust is at its strongest that a film begins.
const BEFORE := 4.0
const SETTLE := 15
const TIMED := 60

var _walk: Node3D
var _settings: Node


func _init() -> void:
	physics_interpolation = false
	_run.call_deferred()


func _run() -> void:
	seed(1)
	var out := ""
	var time := false
	var seconds := 9.0
	var picked := {"--at": [], "--hour": [], "--settings": [], "--wind": []}
	var args := OS.get_cmdline_user_args()
	while not args.is_empty():
		if args[0] == "--time":
			time = true
			args = args.slice(1)
			continue
		var value := args[1] if args.size() > 1 else ""
		if args[0] == "--out":
			out = value
		elif args[0] == "--seconds":
			seconds = value.to_float()
		elif picked.has(args[0]):
			picked[args[0]].append(value)
		else:
			return _fail("it does not know %s" % args[0])
		args = args.slice(2)
	if out.is_empty() or DisplayServer.get_name() == "headless" or OS.get_environment("XDG_DATA_HOME").is_empty():
		return _fail("give a folder with --out and a user:// with XDG_DATA_HOME, and run it under xvfb-run")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = SIZE
	_settings = root.get_node(^"GameSettings")
	_walk = load(SCENE).instantiate()
	_walk.read_arguments = false
	(_walk.get_node(^"%Player") as Player).capture_mouse = false
	root.add_child(_walk)
	if not _walk.problem.is_empty():
		return _fail(_walk.problem)
	_walk.get_node(^"Ui").hide()
	_walk.player.hud.hide()
	_walk.player.hud.toasts.hide()
	var clock: Node = root.get_node(^"GameClock")
	clock.paused = true
	var cycle := SunCycle.new()
	cycle.world_environment = _walk.light
	_walk.add_child(cycle)
	for place: String in picked["--at"] if not picked["--at"].is_empty() else ["snow", "desert"]:
		for hour: String in picked["--hour"] if not picked["--hour"].is_empty() else ["12"]:
			clock.hour = hour.to_float()
			for set_name: String in picked["--settings"] if not picked["--settings"].is_empty() else (["medium", "owner"] if time else ["medium"]):
				root.size = Vector2i(2560, 1440) if time and set_name == "owner" else SIZE
				_choose(set_name)
				var parts := place.split(",")
				var there: Array = PLACES[place] if PLACES.has(place) else [parts[0] + "," + parts[1], parts[2].to_float()]
				for level: String in picked["--wind"] if not picked["--wind"].is_empty() else ["strong"]:
					_walk.go_to(there[0], there[1])
					_walk.wind.fixed = Wind.LEVELS["breeze" if level == "rises" else level]
					_walk.wind.strength = _walk.wind.fixed
					for frame in 30:
						await process_frame
					_bring_a_gust(BEFORE * Wind.on(Wind.PACE, _walk.wind.strength))
					if time:
						await _measure("%s, %s, %s, %s" % [place, set_name, level, root.size])
					else:
						await _film(out.path_join("_".join([place.replace(",", "_"), hour, set_name, level])), seconds, level == "rises")
	quit()


func _choose(which: String) -> void:
	_settings.reset()
	_settings.set_values(SettingsCatalog.PRESETS[SETTINGS[which]] if SETTINGS[which] is String else SETTINGS[which])
	Engine.max_fps = 0


## Has the wind blown so long that a strong gust is at the player when it has gone on for [param after] seconds.
func _bring_a_gust(after: float) -> void:
	var loose: LooseGround = _walk.loose
	var at := Vector2(_walk.player.global_position.x, _walk.player.global_position.z)
	var best := 0.0
	var strongest := 0.0
	for second in 400:
		loose.wind_time = 0.5 * second
		var gust := loose.gust_at(at)
		if gust > strongest:
			strongest = gust
			best = loose.wind_time
	_walk.wind.blown = best - after
	loose.veils.clear()
	loose.wind_time = best - after


func _film(folder: String, seconds: float, rises: bool) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var most := 0
	for frame in int(seconds * 30.0):
		if rises:
			_walk.wind.fixed = lerpf(Wind.LEVELS.breeze, Wind.LEVELS.storm, frame / (seconds * 30.0))
		if frame == 15:
			Input.action_press(&"move_forward")
		elif frame == int(seconds * 24.0):
			Input.action_release(&"move_forward")
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(folder.path_join("frame_%04d.jpg" % frame), 0.92)
		most = maxi(most, _walk.loose.veils.count())
	print("%s: %d veils at most, %d ridges" % [folder.get_file(), most, _walk.loose.ridges()])


## By turns without either, with the glints, with what blows, and with both, while the gust stands still.
func _measure(named: String) -> void:
	var loose: LooseGround = _walk.loose
	for frame in int((BEFORE + 1.0) * 30.0):
		await process_frame
	var drift := loose.quality
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	var sums := [0.0, 0.0, 0.0, 0.0]
	var veils := loose.veils.count()
	loose.set_physics_process(false)
	const TURNS := 4
	for turn in TURNS:
		for what in 4:
			loose.glints = what & 1 == 1
			loose.veils.visible = what & 2 == 2
			# Not by its quality, which would clear the veils.
			loose.streaks = what & 2 == 2
			loose._process(0.0)
			for frame in SETTLE + TIMED:
				RenderingServer.force_draw(false, 1.0 / 60.0)
				if frame >= SETTLE:
					sums[what] += RenderingServer.viewport_get_measured_render_time_gpu(viewport) / TIMED / TURNS
	loose.glints = true
	loose.streaks = true
	loose.veils.visible = true
	loose.quality = drift
	loose.set_physics_process(true)
	print("%s, %d veils: gpu %.2f ms, glints %+.2f, blowing %+.2f, both %+.2f"
			% [named, veils, sums[0], sums[1] - sums[0], sums[2] - sums[0], sums[3] - sums[0]])


func _fail(why: String) -> void:
	printerr("render_loose_ground.gd: " + why)
	quit(1)
