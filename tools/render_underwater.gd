extends SceneTree
## Renders the view under water (#296) on the built continent, for a person to judge: in the
## warm and the cold sea, a mountain lake, a low lake and a river, along the bed, up at the
## surface, down, and at the player who swims there; by day and at night; with the default
## settings and with SDFGI and the other effects. With --time it also measures what the GPU
## takes for it.
##
##     xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --fixed-fps 30 -s tools/render_underwater.gd -- --out DIR \
##         [--water ID]... [--view along|up|down|swimmer]... [--hour 23]... [--settings defaults|effects|low]... [--time]
##
## It writes <out>/<water>_<view>_<settings>_<hour>.png. It needs a built world and a real
## renderer. tools/render_swim_look_test.gd films the player as they dive in and come up.

const SCENE := "res://scenes/debug/world_walk.tscn"
const SIZE := Vector2i(1920, 1080)
## A place in each water, or on its shore, the degrees from north over east to where it gets
## deep, and how deep to go for a place.
const WATERS := {
	"sea_south": ["300,6200", 180.0, 5.0], "sea_desert": ["6300,3600", 90.0, 5.0], "sea_north": ["-1500,-6300", 0.0, 5.0],
	"lake_high": ["mirrormere", NAN, 5.0], "lake_low": ["reedwater", NAN, 3.5], "river": ["gloam_river", NAN, 1.8],
}
const VIEWS := ["along", "up", "down", "swimmer"]
const SETTINGS := {
	"defaults": {},
	"effects": {"gi": "sdfgi", "ssao": "medium", "ssil": "high", "ssr": "medium", "contact_shadows": "medium", "volumetric_fog": "medium", "screen_aa": "fxaa"},
	"low": SettingsCatalog.PRESETS[SettingsCatalog.LOW],
}
const TIMED := 200


class Clock:
	extends Node
	var hour := 12.0


var _walk: Node3D


func _init() -> void:
	# What it puts somewhere is there at once, and not a physics step later (#354).
	physics_interpolation = false
	_run.call_deferred()


func _run() -> void:
	var asked := {"--water": [], "--view": [], "--hour": [], "--settings": []}
	var out := ""
	var timed := false
	var args := Array(OS.get_cmdline_user_args())
	while not args.is_empty():
		var arg: String = args.pop_front()
		if arg == "--time":
			timed = true
		elif arg == "--out" and not args.is_empty():
			out = args.pop_front()
		elif asked.has(arg) and not args.is_empty():
			asked[arg].append(args.pop_front())
		else:
			_fail("it does not know %s" % arg)
			return
	if out.is_empty() or DisplayServer.get_name() == "headless":
		_fail("give a folder with --out, and run it under xvfb-run")
		return
	DirAccess.make_dir_recursive_absolute(out)
	_walk = load(SCENE).instantiate()
	_walk.read_arguments = false
	# The same in every run.
	_walk.wind_strength = Wind.FAIR
	(_walk.get_node(^"%Player") as Player).capture_mouse = false
	root.add_child(_walk)
	if not _walk.problem.is_empty():
		_fail(_walk.problem)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.size = SIZE
	_walk.get_node(^"Ui").hide()
	_walk.player.hud.hide()
	_walk.player.set_appearance(CharacterAppearance.preset("human"))
	_walk.set_physics_process(false)
	var clock := Clock.new()
	var cycle := SunCycle.new()
	cycle.clock = clock
	cycle.world_environment = root.find_children("*", "WorldEnvironment", true, false)[0]
	_walk.add_child(clock)
	_walk.add_child(cycle)
	var camera := Camera3D.new()
	camera.fov = 70.0
	camera.near = 0.05
	camera.far = 30000.0
	_walk.add_child(camera)
	camera.make_current()
	_walk.terrain.set_camera(camera)

	# The window has its size by then: the effects can't start on a smaller one.
	for frame in 40:
		await physics_frame
	for id: String in asked["--water"] if not asked["--water"].is_empty() else WATERS.keys():
		var there := _find(WATERS[id])
		var place: Vector3 = there[0]
		var way: Vector3 = there[1]
		var here: WaterLevel.Water = _walk.player.water.at(place)
		print("%s: %s, at %s, %.1f m deep" % [id, here.kind, place, here.depth()])
		for settings: String in asked["--settings"] if not asked["--settings"].is_empty() else ["defaults", "effects"]:
			root.get_node(^"GameSettings").reset()
			root.get_node(^"GameSettings").set_values(SETTINGS[settings])
			Engine.max_fps = 0
			root.size = SIZE
			for hour: String in asked["--hour"] if not asked["--hour"].is_empty() else ["12"]:
				clock.hour = hour.to_float()
				for view: String in asked["--view"] if not asked["--view"].is_empty() else VIEWS:
					await _look(camera, view, place, way, here)
					root.get_texture().get_image().save_png(out.path_join("%s_%s_%s_%s.png" % [id, view, settings, hour]))
					if timed:
						await _measure("%s %s %s %s" % [id, view, settings, hour])
	quit()


## A place in the water as deep as asked, or as deep as it gets, and the way back to the shore.
func _find(from: Array) -> Array[Vector3]:
	_walk.go_to(from[0], from[1])
	var way: Vector3 = _walk.player.get_facing()
	var at: Vector3 = _walk.player.global_position
	var best := at
	var most := 0.0
	if _walk._rivers.has(from[0]):
		# From its bank straight to the middle, and from there down it.
		var line: Array = _walk._rivers[from[0]]
		at = Vector3(line[line.size() / 2][0], 0, line[line.size() / 2][1])
	for metre in 2500:
		var here: WaterLevel.Water = _walk.player.water.at(at)
		if here != null and here.depth() > most:
			most = here.depth()
			best = at
		if most > from[2] or (_walk._rivers.has(from[0]) and most > 0.0):
			break
		at += way
	return [best, -way]


func _look(camera: Camera3D, view: String, place: Vector3, way: Vector3, here: WaterLevel.Water) -> void:
	var player: Player = _walk.player
	var side := way.cross(Vector3.UP)
	player.global_position = place + way * 4.0 + Vector3.UP * 3.0
	var deep := here.depth()
	var eye := Vector3(place.x, here.level - deep * 0.6, place.z)
	player.set_physics_process(false)
	match view:
		"along":
			camera.look_at_from_position(eye, eye + way * 10.0 + side * 3.0 + Vector3.DOWN * 1.2)
			player.global_position = eye - way * 8.0
		"up":
			camera.look_at_from_position(eye, eye + way + side * 0.3 + Vector3.UP * 0.7)
			player.global_position = eye - way * 8.0
		"down":
			camera.look_at_from_position(Vector3(place.x, here.level - 0.4, place.z), eye + way * 1.5 + Vector3.DOWN)
			player.global_position = eye - way * 8.0
		"swimmer":
			player.global_position = Vector3(place.x, maxf(here.level - deep * 0.5 - 1.2, here.ground + 0.2), place.z) + way * 3.0
			player._set_swimming(true)
			player.diving = true
			player._play(&"swim")
			player._visual.rotation.y = PlayerMovement.yaw_facing(way)
			player._visual.position.y = 0.9
			(player.get_node(^"%Visual") as Node3D).show()
			var from := player.global_position - way * 3.2 + side * 1.2
			from.y = minf(player.global_position.y + 1.3, here.level - 0.3)
			camera.look_at_from_position(from, player.global_position + Vector3.UP * 0.9)
	for frame in 45:
		await process_frame


## The mean time that the GPU takes for the 3D, with the view under water and without, when the
## camera draws the water's own meshes as above water.
func _measure(what: String) -> void:
	var under: UnderwaterView = get_nodes_in_group(UnderwaterView.GROUP)[0]
	var times := {true: [], false: []}
	for turn in 3:
		for on: bool in times:
			under.set_process(on)
			if not on:
				under._leave()
			for frame in 3:
				await process_frame
			times[on].append(_time())
	under.set_process(true)
	for on: bool in times:
		times[on].sort()
	print("%s: gpu %.2f ms, %.2f ms without the view" % [what, times[true][1], times[false][1]])


func _time() -> float:
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for frame in 60:
		RenderingServer.force_draw(false, 1.0 / 60.0)
	var gpu := 0.0
	for frame in TIMED:
		RenderingServer.force_draw(false, 1.0 / 60.0)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
	return gpu / TIMED


func _fail(why: String) -> void:
	printerr("render_underwater.gd: " + why)
	quit(1)
