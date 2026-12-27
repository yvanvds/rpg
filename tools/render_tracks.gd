extends SceneTree
## Films the look test of the tracks in snow and sand (#335; docs/design/world-building.md, "Tracks in snow and sand"):
## the real player on the continent, who walks, turns and runs, jumps, and stands by their own track.
##
## It needs a built world, a real renderer, a user:// of its own, and --fixed-fps, so that every frame is as long:
##
##     XDG_DATA_HOME=DIR/xdg xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --fixed-fps 30 \
##         -s tools/render_tracks.gd -- --out DIR [--at PLACE]... [--hour HOUR]... [--settings SET]... [--film] [--view VIEW]...
##
## It writes <out>/<place>_<hour>_<settings>_<view>.png, for each of [constant VIEWS], at the end of the walk; and with
## --film the frames of it, 30 a second, as the player's own camera sees them, in a folder; or with --side from low beside them. --brief
## is a run and a landing alone.
## With --time it measures instead what the tracks cost, with each preset, and --flicker how calm they are.

const SCENE := "res://scenes/debug/world_walk.tscn"
const GroundFlicker := preload("res://tools/ground_flicker.gd")
const SIZE := Vector2i(1920, 1080)
## Where to start, and which way, in degrees from north over east.
const PLACES := {
	"snow": ["-1424,-4664", 0.0],
	"steep_snow": ["ground_snow", 90.0],
	"desert": ["ground_desert", 220.0],
	"beach": ["ground_beach", 191.0],
	"wet_beach": ["-6612,-214", 150.0],
	"grassland": ["ground_grassland", 0.0],
}
const ACTIONS: Array[StringName] = [&"move_forward", &"move_back", &"move_left", &"move_right", &"sprint", &"jump"]
## The actions held, and for how many seconds.
const DOES := [[[], 0.3], [["move_forward"], 4.0], [["move_right"], 2.2], [["move_right", "sprint"], 1.1], [["move_back", "sprint"], 0.8],
	[["move_back", "sprint", "jump"], 0.2], [["move_back", "sprint"], 0.8], [["move_left"], 1.8], [["move_forward"], 3.6]]
## For --brief: a run and a landing.
const DOES_BRIEFLY := [[[], 0.3], [["move_forward", "sprint"], 1.2], [["move_forward", "sprint", "jump"], 0.2], [["move_forward", "sprint"], 0.9]]
## And along the sea.
const DOES_THERE := [[[], 0.3], [["move_forward", "sprint"], 1.6], [["move_forward", "sprint", "jump"], 0.2], [["move_forward", "sprint"], 0.9],
	[["move_forward"], 5.0]]
## The camera from the player: metres behind them, to their right and up, degrees it looks up, and how many it sees.
const VIEWS := {
	"eye": [3.4, 0.7, 1.7, -14.0, 60.0],
	"track": [6.0, 0.9, 1.7, -17.0, 60.0],
	"feet": [1.2, 0.5, 1.1, -45.0, 55.0],
	"close": [0.75, 0.35, 0.6, -52.0, 50.0],
}
## For --side.
const SIDE := [0.9, 1.7, 0.6, -8.0, 60.0]
const SETTINGS := {
	"low": "low", "medium": "medium", "high": "high", "ultra": "ultra",
	"owner": {"gi": "sdfgi", "ssao": "medium", "ssil": "high", "ssr": "medium", "volumetric_fog": "medium",
		"contact_shadows": "medium", "screen_aa": "fxaa"},
}
const SETTLE := 15
const TIMED := 50

var _walk: Node3D
var _camera: Camera3D
var _settings: Node
var _brief := false


func _init() -> void:
	physics_interpolation = false
	_run.call_deferred()


func _run() -> void:
	var out := ""
	var film := false
	var side := false
	var time := false
	var flicker := false
	var picked := {"--at": [], "--hour": [], "--settings": [], "--view": []}
	var args := OS.get_cmdline_user_args()
	while not args.is_empty():
		if args[0] in ["--film", "--side", "--brief", "--time", "--flicker"]:
			film = film or args[0] in ["--film", "--side"]
			side = side or args[0] == "--side"
			_brief = _brief or args[0] == "--brief"
			time = time or args[0] == "--time"
			flicker = flicker or args[0] == "--flicker"
			args = args.slice(1)
			continue
		var value := args[1] if args.size() > 1 else ""
		if args[0] == "--out":
			out = value
		elif picked.has(args[0]):
			picked[args[0]].append(value)
		else:
			return _fail("it does not know %s" % args[0])
		args = args.slice(2)
	if out.is_empty() or DisplayServer.get_name() == "headless" or OS.get_environment("XDG_DATA_HOME").is_empty():
		return _fail("give a folder with --out and a user:// with XDG_DATA_HOME, and run it under xvfb-run")
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = SIZE
	_settings = root.get_node(^"GameSettings")
	_walk = load(SCENE).instantiate()
	_walk.read_arguments = false
	# The same in every run.
	_walk.wind_strength = Wind.FAIR
	(_walk.get_node(^"%Player") as Player).capture_mouse = false
	root.add_child(_walk)
	if not _walk.problem.is_empty():
		return _fail(_walk.problem)
	_walk.get_node(^"Ui").hide()
	_walk.player.hud.hide()
	_walk.player.hud.toasts.hide()
	_camera = Camera3D.new()
	_camera.far = 30000.0
	_walk.add_child(_camera)
	var clock: Node = root.get_node(^"GameClock")
	clock.paused = true
	var cycle := SunCycle.new()
	cycle.world_environment = _walk.light
	_walk.add_child(cycle)
	for place: String in picked["--at"] if not picked["--at"].is_empty() else ["snow", "desert", "beach"]:
		for hour: String in picked["--hour"] if not picked["--hour"].is_empty() else ["12"]:
			clock.hour = hour.to_float()
			for set_name: String in picked["--settings"] if not picked["--settings"].is_empty() else ["medium"]:
				_choose(set_name)
				var named := "_".join([place, hour, set_name])
				await _go(place, out.path_join(named + ("_side" if side else "")) if film else "", side)
				if time:
					await _measure(place)
					continue
				if flicker:
					_stop()
					for frame in 60:
						await process_frame
					_walk.player.get_node(^"Visual").visible = false
				for view: String in picked["--view"] if not picked["--view"].is_empty() else VIEWS.keys():
					_look(view)
					if flicker:
						var with := await _flicker(true)
						var without := await _flicker(false)
						print("%s_%s: %.2f %% of the pixels flicker without the prints, and %.2f %% with them" % [named, view, without.y, with.y])
						continue
					for frame in 4:
						await process_frame
					RenderingServer.force_draw(false, 0.0001)
					root.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [named, view]))
				print("%s: %d prints, %d puffs" % [named, _walk.tracks.prints.size(), _walk.tracks.puffs.count()])
	quit()


func _choose(which: String) -> void:
	_settings.reset()
	_settings.set_values(SettingsCatalog.PRESETS[SETTINGS[which]] if SETTINGS[which] is String else SETTINGS[which])
	Engine.max_fps = 0


## Walks there, and films it in [param folder] if there is one.
func _go(place: String, folder: String, side: bool) -> void:
	_walk.go_to(PLACES[place][0], PLACES[place][1])
	_walk.player.get_node(^"%Camera3D").make_current()
	_walk.terrain.set_camera(_walk.player.get_node(^"%Camera3D"))
	if _walk.grass != null:
		_walk.grass.set_camera(_walk.player.get_node(^"%Camera3D"))
	for frame in 30:
		await process_frame
	if not folder.is_empty():
		DirAccess.make_dir_recursive_absolute(folder)
	var shot := 0
	for act: Array in DOES_BRIEFLY if _brief else DOES_THERE if place == "wet_beach" else DOES:
		for action in ACTIONS:
			# The player hears of a jump by an event.
			var event := InputEventAction.new()
			event.action = action
			event.pressed = String(action) in act[0]
			if event.pressed != Input.is_action_pressed(action):
				Input.parse_input_event(event)
		for frame in int(act[1] * 30.0):
			await process_frame
			if not folder.is_empty():
				if side:
					_look("side")
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_jpg(folder.path_join("frame_%04d.jpg" % shot), 0.9)
				shot += 1


func _stop() -> void:
	for action in ACTIONS:
		Input.action_release(action)


func _forward() -> Vector3:
	return _walk.player.get_facing()


func _look(view: String) -> void:
	var from: Array = SIDE if view == "side" else VIEWS[view]
	var forward := _forward()
	var feet: Vector3 = _walk.player.global_position
	var at: Vector3 = feet - forward * from[0] + forward.cross(Vector3.UP) * from[1]
	at.y = GroundHeight.at(_walk.terrain, at, feet.y) + from[2]
	_camera.global_position = at
	_camera.fov = from[4]
	_camera.rotation = Vector3(deg_to_rad(from[3]), atan2(-forward.x, -forward.z) + (deg_to_rad(62.0) if view == "side" else 0.0), 0)
	_camera.make_current()
	_walk.terrain.set_camera(_camera)
	if _walk.grass != null:
		_walk.grass.set_camera(_camera)
		_walk.grass.snap()


## How much the ground flickers as the camera walks on, with the prints that are there or without them.
func _flicker(with: bool) -> Vector2:
	var tracks: GroundTracks = _walk.tracks
	var prints := tracks.prints
	var none: Array[GroundTracks.Print] = []
	tracks.prints = prints if with else none
	var found := await GroundFlicker.measure(root, _walk.terrain, _camera, _forward(), 0.35)
	tracks.prints = prints
	return found


## What the prints and the puffs cost, from eye level behind the player: by turns without and with them.
func _measure(place: String) -> void:
	_look("eye")
	var player: Player = _walk.player
	var tracks: GroundTracks = _walk.tracks
	for set_name: String in SETTINGS:
		root.size = Vector2i(2560, 1440) if set_name == "owner" else SIZE
		_choose(set_name)
		for frame in 10:
			await process_frame
		var prints := tracks.prints
		var none: Array[GroundTracks.Print] = []
		var sums := [0.0, 0.0, 0.0]
		for turn in 3:
			for what in 3:
				# Without any, with the prints, and with puffs in the air as when one runs.
				tracks.prints = prints if what > 0 else none
				await process_frame
				await process_frame
				sums[what] += _gpu(tracks, what == 2, player) / 3.0
		tracks.prints = prints
		print("%s, %s, %s: gpu %.2f ms, with the prints %.2f, and with puffs %.2f" % [place, set_name, root.size, sums[0], sums[1], sums[2]])


func _gpu(tracks: GroundTracks, puffs: bool, player: Player) -> float:
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	if puffs:
		# Those of the last steps of a run, a moment after the last: no time goes by while this measures.
		var kind := GroundMix.TRACKS.merged(GroundMix.read().tracks.snow, true)
		for i in 5:
			tracks.puffs.add(player.global_position - _forward() * 0.6 * i, Vector2(_forward().x, _forward().z), 1.0, 5.0, kind)
		tracks.puffs.time += 0.15
	var gpu := 0.0
	for frame in SETTLE + TIMED:
		RenderingServer.force_draw(false, 1.0 / 60.0)
		if frame >= SETTLE:
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
	tracks.puffs.clear()
	return gpu / TIMED


func _fail(why: String) -> void:
	printerr("render_tracks.gd: " + why)
	quit(1)
