extends SceneTree
## Pictures of a cave of data/world/caves.json on the built continent (#383; docs/design/world-building.md, "A cave"),
## as the player sees them in the game itself who walks in and out again, for a person to judge: whether it is dark
## and enclosed inside, with daylight at the mouth, and without gaps or light that leaks. It needs a built world, a
## renderer and a user:// of its own, because it changes the graphics settings:
##
##     XDG_DATA_HOME=DIR/xdg xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --fixed-fps 30 \
##         -s tools/render_cave_look.gd -- --out DIR
##     ... -- --out DIR --view 12,in --view 2,out --hour 13 --hour 23 --settings sdfgi   # each repeatable
##     ... -- --out DIR --view 12,in --time                                             # and the frame times
##
## --world is another folder with a built world, --cave another cave than the first. A --view is metres on the way in from the
## mouth, or before it when they are less than 0, "in", "out" or degrees to the right of the way in, and
## degrees up that the camera looks, 0 if left out: the player walks the last metre up to there. --who is a race.
##
## It writes <view>_<hour>_<settings>.png, and says how light each is, from 0 to 255.

const NightLook := preload("res://tools/render_night_look.gd")
const SCENE := "res://scenes/world/continent.tscn"
const SIZE := Vector2i(1920, 1080)
## Going in, looking about in the chamber, and going out.
const VIEWS := ["-25,in", "-8,in", "-2,in", "3,in", "8,in", "14,in", "20,in", "30,in", "41,60,25", "41,out", "32,out", "20,out",
		"13,out", "8,out", "3,out", "-3,out"]
const RUN_UP := 1.0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var asked := {"--view": [], "--hour": [], "--settings": []}
	var given := {"--out": "", "--world": "", "--cave": "", "--who": "human"}
	var timed := false
	var args := Array(OS.get_cmdline_user_args())
	while not args.is_empty():
		var arg: String = args.pop_front()
		if arg == "--time":
			timed = true
		elif asked.has(arg) and not args.is_empty():
			asked[arg].append(args.pop_front())
		elif given.has(arg) and not args.is_empty():
			given[arg] = args.pop_front()
		else:
			_fail("it does not know %s" % arg)
			return
	var out: String = given["--out"]
	if out.is_empty() or DisplayServer.get_name() == "headless" or OS.get_environment("XDG_DATA_HOME").is_empty():
		_fail("give a folder with --out and a user:// with XDG_DATA_HOME, and run it under xvfb-run")
		return
	var defaults := {"--view": VIEWS, "--hour": ["13"], "--settings": ["defaults"]}
	for option: String in asked:
		if asked[option].is_empty():
			asked[option] = defaults[option]
	DirAccess.make_dir_recursive_absolute(out)
	root.get_node(^"SaveSystem").root_dir = "user://cave_look_saves"
	var clock := root.get_node(^"GameClock")
	var continent: Continent = load(SCENE).instantiate()
	if not given["--world"].is_empty():
		continent.world = given["--world"]
	(continent.get_node(^"%Player") as Player).capture_mouse = false
	root.add_child(continent)
	while continent.problem.is_empty() and not continent.is_processing():
		await process_frame
	if not continent.problem.is_empty():
		_fail(continent.problem)
		return
	await continent.started
	clock.paused = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = SIZE
	var player := continent.player
	player.hud.hide()
	player.hud.toasts.hide()
	var looks := CharacterAppearance.preset(given["--who"])
	looks.hair = "hair_wavy_long"
	player.set_appearance(looks)
	for piece in ["leather_jerkin"]:
		player.inventory.add(Item.from_data(root.get_node(^"WorldData"), piece))
		player.equip(piece)
	var cave: Cave = null
	for found in continent.caves.get_caves():
		if cave == null or found.name == given["--cave"]:
			cave = found
	if cave == null:
		_fail("there is no cave: %s" % ", ".join(continent.caves.problems))
		return
	for settings: String in asked["--settings"]:
		root.get_node(^"GameSettings").reset()
		root.get_node(^"GameSettings").set_values(NightLook.SETTINGS[settings])
		Engine.max_fps = 0
		root.size = SIZE
		for hour: String in asked["--hour"]:
			clock.set_time(hour.to_float())
			for view: String in asked["--view"]:
				await _go(continent, cave, view.split(","))
				if settings == "sdfgi":
					for frame in 60:
						await process_frame
				await RenderingServer.frame_post_draw
				var image := root.get_texture().get_image()
				var name := "%s_%s_%s" % [view.replace(",", "_"), hour, settings]
				image.save_png(out.path_join(name + ".png"))
				image.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
				print("%s: %.1f light, camera %.2f m away%s" % [name, image.get_pixel(0, 0).get_luminance() * 255.0,
						player.get_viewport().get_camera_3d().global_position.distance_to(player.global_position + Vector3.UP * 1.5),
						", gpu %.2f ms" % _time() if timed else ""])
	quit()


## Has the player walk up to [param view] and look as it says.
func _go(continent: Continent, cave: Cave, view: PackedStringArray) -> void:
	var player := continent.player
	var metres := view[0].to_float()
	var here := cave.shape.on_way(metres)
	var ahead := cave.shape.on_way(metres + 1.5) - cave.shape.on_way(metres - 0.5)
	ahead.y = 0.0
	ahead = (cave.global_basis * ahead).normalized()
	if view[1] == "out":
		ahead = -ahead
	elif view[1] != "in":
		ahead = ahead.rotated(Vector3.UP, -deg_to_rad(view[1].to_float()))
	var start := cave.to_global(here) - ahead * RUN_UP
	player.look_toward(ahead)
	player.camera_pitch = deg_to_rad(view[2].to_float() if view.size() > 2 else -6.0)
	continent._put_down(start if GroundHeight.is_under(continent.terrain, start + Vector3.UP * 0.1) else start + Vector3.UP * 1000.0)
	continent._show_round_player()
	Input.action_press(&"move_forward")
	for step in roundi(RUN_UP / player.walk_speed * Engine.physics_ticks_per_second):
		await physics_frame
	Input.action_release(&"move_forward")
	# The probes of the rooms are drawn one by one, once they are in sight.
	for frame in 60:
		await process_frame


func _time() -> float:
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	var gpu := 0.0
	for frame in 180:
		RenderingServer.force_draw(false, 1.0 / 60.0)
		if frame >= 60:
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
	return gpu / 120.0


func _fail(why: String) -> void:
	printerr("render_cave_look.gd: ", why)
	quit(1)
