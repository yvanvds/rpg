extends SceneTree
## Pictures and films of the sky on the continent, for a person to judge (#386; docs/design/sky-and-weather.md), as the player
## sees it in the game itself: the clouds, the sun's colours, the clouds that remember a forest, low cloud in the valleys and the
## smog over Gearhaven. It needs a built world, a renderer, and a user:// of its own, because it changes the graphics settings:
##
##     XDG_DATA_HOME=DIR/xdg xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --fixed-fps 30 \
##         -s tools/render_sky_look.gd -- --out DIR --shot name=noon,hour=13,clouds=half --shot name=dusk,hour=19.5
##
## A shot is what differs from the one before, each as key=value: "name"; "at", a place of the layout or x:z; "look", degrees from north over
## east; "pitch", degrees up; "up", metres over the ground, in flight, or 0 to stand; "day", "hour"; "clouds", "wind", "sky" and "weather" as
## the game's command line has them, or "clock"; "sun", the same; "set", one of [constant SETTINGS]; "quality", of the clouds, or "none"; "falls", the quality of rain and snow, or "none"; "seconds" for
## a film of so long at 30 frames a second, over so many "hours", in which the player walks on if "walk" is 1; "then", the weather that
## it goes over to from the start of the film on, and "after", the one from halfway on; with "gather=1" the player stands by the
## nearest heap of magic dust, takes it a third of the way on, and opens the pack in the last third. With --time it
## says how long the GPU takes for a frame, and with --size WIDTHxHEIGHT the pictures are of another size.
##
## It writes <name>.png, or a film's frames to <name>/.

const SCENE := "res://scenes/world/continent.tscn"
const SETTINGS := {
	"low": SettingsCatalog.PRESETS[SettingsCatalog.LOW],
	"medium": {},
	"owner": {"gi": "sdfgi", "ssao": "medium", "ssil": "high", "ssr": "medium", "volumetric_fog": "medium",
		"contact_shadows": "medium", "screen_aa": "fxaa"},
}
const FPS := 30
const TIMED := 200

var _shot := {"name": "sky", "at": "mossbrook", "look": "150", "pitch": "10", "up": "0", "day": "2", "hour": "13", "clouds": "half", "wind": "fair",
		"sky": "nothing", "sun": "plain", "set": "medium", "quality": "", "seconds": "0", "hours": "0", "walk": "0",
		"weather": "clear", "then": "", "after": "", "falls": "", "gather": "0"}
var _was := {}
var _continent: Continent
var _clock: Node
var _size := Vector2i(1920, 1080)


func _init() -> void:
	# What it puts somewhere is there at once, and not a physics step later (#354).
	physics_interpolation = false
	_run.call_deferred()


func _run() -> void:
	var out := ""
	var world := ""
	var time := false
	var shots := PackedStringArray()
	var args := Array(OS.get_cmdline_user_args())
	while not args.is_empty():
		var arg: String = args.pop_front()
		if arg == "--time":
			time = true
		elif arg == "--out" and not args.is_empty():
			out = args.pop_front()
		elif arg == "--world" and not args.is_empty():
			world = args.pop_front()
		elif arg == "--shot" and not args.is_empty():
			shots.append(args.pop_front())
		elif arg == "--size" and not args.is_empty():
			_size = GraphicsApplier.resolution_size(args.pop_front())
		else:
			return _fail("it does not know %s" % arg)
	if out.is_empty() or DisplayServer.get_name() == "headless" or OS.get_environment("XDG_DATA_HOME").is_empty():
		return _fail("give a folder with --out and a user:// with XDG_DATA_HOME, and run it under xvfb-run")
	DirAccess.make_dir_recursive_absolute(out)
	root.get_node(^"SaveSystem").root_dir = "user://sky_look_saves"
	_clock = root.get_node(^"GameClock")
	_continent = load(SCENE).instantiate()
	if not world.is_empty():
		_continent.world = world
	(_continent.get_node(^"%Player") as Player).capture_mouse = false
	root.add_child(_continent)
	while _continent.problem.is_empty() and not _continent.is_processing():
		await process_frame
	if not _continent.problem.is_empty():
		return _fail(_continent.problem)
	await _continent.started
	_clock.paused = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var player := _continent.player
	player.hud.hide()
	player.hud.toasts.hide()
	(_continent.get_node(^"Ui") as CanvasLayer).hide()
	var looks := CharacterAppearance.preset("human")
	looks.hair = "hair_wavy_long"
	player.set_appearance(looks)
	player.inventory.add(Item.from_data(root.get_node(^"WorldData"), "leather_jerkin"))
	player.equip("leather_jerkin")
	for shot in shots:
		for part in shot.split(","):
			var key := part.get_slice("=", 0)
			if not _shot.has(key):
				return _fail("a shot has no \"%s\"" % key)
			_shot[key] = part.get_slice("=", 1)
		if not await _set_up():
			return
		if _shot.seconds.to_float() > 0.0:
			await _film(out.path_join(_shot.name))
		else:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join(_shot.name + ".png"))
		var sky := _continent.sky
		print("%s: %s, cover %.2f, light %.2f%s" % [_shot.name, _continent.weather.kind(), sky.cover, _continent.sun_cycle._sun.light_energy, ", gpu %.2f ms" % _time() if time else ""])
	quit()


func _set_up() -> bool:
	var player := _continent.player
	var sky := _continent.sky
	if _shot.set != _was.get("set") or _shot.quality != _was.get("quality") or _shot.falls != _was.get("falls"):
		var settings := root.get_node(^"GameSettings")
		settings.reset()
		settings.set_values(SETTINGS[_shot.set])
		if not _shot.quality.is_empty() and _shot.quality != "none":
			settings.set_values({"clouds": _shot.quality})
		if not _shot.falls.is_empty() and _shot.falls != "none":
			settings.set_values({"weather": _shot.falls})
		_continent.falling.visible = _shot.falls != "none"
		# What a frame takes without any clouds.
		_continent.sun_cycle.weather = null if _shot.quality == "none" else sky
		_continent.low_clouds.visible = _shot.quality != "none"
		if _shot.quality == "none":
			(_continent.light.environment.sky.sky_material as ShaderMaterial).set_shader_parameter(&"cloud_steps", 0)
		Engine.max_fps = 0
		root.size = _size
	sky.fixed_cover = NAN
	sky.fixed_sun = ""
	sky.fixed_event = ""
	_continent.wind.fixed = NAN
	_continent.weather.fixed = ""
	for key: String in ["clouds", "sun", "sky", "wind"]:
		if _shot[key] != "clock":
			var wrong := sky.apply_command_line(["--%s=%s" % [key, _shot[key]]])
			if not wrong.is_empty():
				_fail(wrong)
				return false
	if _shot.weather != "clock":
		var wrong := _continent.weather.apply_command_line(["--weather=" + _shot.weather])
		if not wrong.is_empty():
			_fail(wrong)
			return false
	_clock.day = _shot.day.to_int()
	_clock.set_time(_shot.hour.to_float())
	# There at once.
	sky._hours = NAN
	sky.sun_strength = 0.0
	_continent.weather.begin()
	_continent.wind._started = false
	if [_shot.at, _shot.look, _shot.up] != [_was.get("at"), _was.get("look"), _was.get("up")]:
		if not _continent.go_to(_shot.at.replace(":", ","), _shot.look.to_float()):
			_fail("there is no place \"%s\"" % _shot.at)
			return false
		if _shot.up.to_float() > 0.0:
			_continent.fly()
			player.global_position.y = GroundHeight.at(_continent.terrain, player.global_position, 0.0) + _shot.up.to_float()
			_continent._show_round_player()
		for frame in 40:
			await physics_frame
	_continent.dust.look()
	player.camera_pitch = deg_to_rad(_shot.pitch.to_float())
	for frame in 120 if _shot.set == "owner" else 25:
		await process_frame
	_was = _shot.duplicate()
	return true


func _film(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var frames := int(_shot.seconds.to_float() * FPS)
	var from: float = _shot.hour.to_float()
	var heap: MaterialPickup = null
	var player := _continent.player
	var gathers: bool = _shot.gather == "1" and not _continent.dust.heaps().is_empty()
	if gathers:
		var near := func(a: Node3D, b: Node3D) -> bool:
			return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position)
		var heaps := _continent.dust.heaps()
		heaps.sort_custom(near)
		heap = heaps[0]
		var way := (heap.global_position - player.global_position) * Vector3(1, 0, 1)
		# A little beside it, so that one sees it past them.
		var stand := heap.global_position - way.normalized().rotated(Vector3.UP, 0.75) * 0.95
		_continent.go_to("%f,%f" % [stand.x, stand.z], rad_to_deg(Vector2(way.x, way.z).angle()) + 90.0)
		player.camera_pitch = deg_to_rad(_shot.pitch.to_float())
		for frame in 30:
			await physics_frame
	if _shot.walk == "1":
		Input.action_press(&"move_forward")
	for frame in frames:
		if frame == 0 and not _shot.then.is_empty():
			_continent.weather.fixed = _shot.then
		elif frame == frames / 2 and not _shot.after.is_empty():
			_continent.weather.fixed = _shot.after
		if gathers and frame == frames / 3:
			heap.interact(player)
		elif gathers and frame == 2 * frames / 3:
			(_continent.get_node(^"Ui") as CanvasLayer).show()
			print("the pack %s" % ("opens" if _continent.inventory_screen.open() else "does not open"))
		var hours: float = from + _shot.hours.to_float() * frame / frames
		_clock.day = _shot.day.to_int() + int(hours / 24.0)
		_clock.set_time(fposmod(hours, 24.0))
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(folder.path_join("%04d.jpg" % frame), 0.93)
	Input.action_release(&"move_forward")
	_continent.inventory_screen.close()
	(_continent.get_node(^"Ui") as CanvasLayer).hide()


func _time() -> float:
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	var gpu := 0.0
	for frame in TIMED + 60:
		RenderingServer.force_draw(false, 1.0 / 60.0)
		if frame >= 60:
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
	return gpu / TIMED


func _fail(why: String) -> void:
	printerr("render_sky_look.gd: ", why)
	quit(1)
