extends SceneTree
## Pictures of the sky and the land on the continent at any day and hour (#379;
## docs/design/day-and-night.md), as the player sees them in the game itself, for a person to judge:
## the night with its stars and moons, and dusk and dawn. It needs a built world, a renderer and a
## user:// of its own, because it changes the graphics settings:
##
##     XDG_DATA_HOME=DIR/xdg xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . \
##         -s tools/render_night_look.gd -- --out DIR
##     ... -- --out DIR --at mirrormere,180,8 --night both_full --hour 23 --settings sdfgi --moon green   # each repeatable
##     ... -- --out DIR --time                                                                    # and the frame times
##
## --world is another folder with a built world. --at is a place of the layout (or x:z), degrees from north over east, and degrees up that the camera
## looks. --night is one of [constant NIGHTS] or the number of a day. --moon is a colour of the small moon.
##
## It writes <place>_<heading>_<night>_<hour>_<settings>_<moon>.png, and says how light the upper and the lower
## third of each are, from 0 to 255.

const SCENE := "res://scenes/world/continent.tscn"
const SIZE := Vector2i(1920, 1080)
const PLACES := ["mossbrook,180,4", "mirrormere,0,0", "-790:-1500,5,2"]
## A name -> the day of the evening, or of the hours before noon the day after it.
const NIGHTS := {"first": 1, "both_full": 38, "large_full": 14, "small_full": 13, "no_moon": 20}
const SETTINGS := {
	"defaults": {},
	"low": SettingsCatalog.PRESETS[SettingsCatalog.LOW],
	"sdfgi": {"gi": "sdfgi", "ssao": "medium", "ssil": "high", "ssr": "medium", "volumetric_fog": "medium",
		"contact_shadows": "medium", "screen_aa": "fxaa"},
}
const TIMED := 200


func _init() -> void:
	# What it puts somewhere is there at once, and not a physics step later (#354).
	physics_interpolation = false
	_run.call_deferred()


func _run() -> void:
	var asked := {"--at": [], "--night": [], "--hour": [], "--settings": [], "--moon": []}
	var out := ""
	var world := ""
	var timed := false
	var args := Array(OS.get_cmdline_user_args())
	while not args.is_empty():
		var arg: String = args.pop_front()
		if arg == "--time":
			timed = true
		elif arg == "--out" and not args.is_empty():
			out = args.pop_front()
		elif arg == "--world" and not args.is_empty():
			world = args.pop_front()
		elif asked.has(arg) and not args.is_empty():
			asked[arg].append(args.pop_front())
		else:
			_fail("it does not know %s" % arg)
			return
	if out.is_empty() or DisplayServer.get_name() == "headless" or OS.get_environment("XDG_DATA_HOME").is_empty():
		_fail("give a folder with --out and a user:// with XDG_DATA_HOME, and run it under xvfb-run")
		return
	var defaults := {"--at": PLACES, "--night": ["both_full"], "--hour": ["23"], "--settings": ["defaults"], "--moon": [Moons.small_color]}
	for option: String in asked:
		if asked[option].is_empty():
			asked[option] = defaults[option]
	DirAccess.make_dir_recursive_absolute(out)
	root.get_node(^"SaveSystem").root_dir = "user://night_look_saves"
	var clock := root.get_node(^"GameClock")
	var continent: Continent = load(SCENE).instantiate()
	if not world.is_empty():
		continent.world = world
	(continent.get_node(^"%Player") as Player).capture_mouse = false
	root.add_child(continent)
	# It says so in the first frames, or starts.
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
	var looks := CharacterAppearance.preset("human")
	looks.hair = "hair_wavy_long"
	player.set_appearance(looks)
	player.inventory.add(Item.from_data(root.get_node(^"WorldData"), "leather_jerkin"))
	player.equip("leather_jerkin")

	for at: String in asked["--at"]:
		var parts := at.split(",")
		if parts.size() != 3 or not continent.go_to(parts[0].replace(":", ","), parts[1].to_float()):
			_fail("there is no place \"%s\"" % at)
			return
		player.camera_pitch = deg_to_rad(parts[2].to_float())
		for frame in 60:
			await physics_frame
		for settings: String in asked["--settings"]:
			root.get_node(^"GameSettings").reset()
			root.get_node(^"GameSettings").set_values(SETTINGS[settings])
			Engine.max_fps = 0
			root.size = SIZE
			for night: String in asked["--night"]:
				for hour: String in asked["--hour"]:
					for moon: String in asked["--moon"]:
						Moons.small_color = moon
						clock.day = (NIGHTS[night] if NIGHTS.has(night) else night.to_int()) + (1 if hour.to_float() < 12.0 else 0)
						clock.set_time(hour.to_float())
						for frame in 120 if settings == "sdfgi" else 20:
							await process_frame
						await RenderingServer.frame_post_draw
						var image := root.get_texture().get_image()
						var name := "_".join([parts[0].replace(":", "x"), parts[1], night, hour, settings, moon])
						image.save_png(out.path_join(name + ".png"))
						print("%s: above %.0f, below %.0f%s" % [name, _lightness(image, 0), _lightness(image, SIZE.y * 2 / 3),
								", gpu %.2f ms" % _time() if timed else ""])
	quit()


## The mean of a third of [param image], from the row [param top] on.
static func _lightness(image: Image, top: int) -> float:
	var part := image.get_region(Rect2i(0, top, SIZE.x, SIZE.y / 3))
	part.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
	return part.get_pixel(0, 0).get_luminance() * 255.0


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
	printerr("render_night_look.gd: ", why)
	quit(1)
