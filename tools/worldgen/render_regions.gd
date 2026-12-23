extends SceneTree
## Pictures of the built regions, for a look at the ground's textures (#267;
## docs/design/world-building.md, "The ground's regions"). It needs a GPU:
##
##     xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . -s tools/worldgen/render_regions.gd -- --out DIR
##     ... -- --out DIR --only coast                                 # one of VIEWS (repeatable)
##     ... -- --out DIR --view hill 1200 -300 1.7 90 -5              # another place (repeatable)
##     ... -- --world DIR --out DIR
##
## A view is a name, the camera's x and z, how high it stands above the ground, and
## where it looks: degrees from north over east, and up. It has the game's light,
## with less haze, and the sea. Lakes and rivers are dry, as the regions are only the ground.

const BuiltRegions := preload("res://tools/worldgen/built_regions.gd")
const VIEWS := {
	"mountain": [-706.0, -4806.0, 6.0, 262.0, -14.0],
	"plain": [2300.0, 1200.0, 3.0, 75.0, -4.0],
	"forest": [-2300.0, -1900.0, 3.0, 20.0, -4.0],
	"desert": [3500.0, 4300.0, 3.0, 40.0, -3.0],
	"coast": [-2560.0, 4215.0, 6.0, 125.0, -8.0],
}
const SIZE := Vector2i(1920, 1080)
## Of the haze, for a view of kilometres; the village's is thicker.
const FOG := 0.00006


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := BuiltRegions.WORLD
	var out := ""
	var views := {}
	var args := OS.get_cmdline_user_args()
	while not args.is_empty():
		var option := args[0]
		var many := 6 if option == "--view" else 1
		if args.size() <= many or not option in ["--world", "--out", "--only", "--view"] \
				or (option == "--only" and not VIEWS.has(args[1])):
			_fail("usage: -- --out DIR [--world DIR] [--only %s]... [--view NAME X Z ABOVE HEADING PITCH]..." % "|".join(VIEWS.keys()))
			return
		match option:
			"--world":
				world = args[1]
			"--out":
				out = args[1]
			"--only":
				views[args[1]] = VIEWS[args[1]]
			"--view":
				views[args[1]] = Array(args.slice(2, 7)).map(func(number: String) -> float: return number.to_float())
		args = args.slice(many + 1)
	if out.is_empty() or BuiltRegions.facts(world).is_empty():
		_fail("give a folder for the pictures: --out DIR" if out.is_empty() else "no built regions in %s (run build_regions.py first)" % world)
		return
	if DisplayServer.get_name() == "headless":
		_fail("it draws, so it needs a display: run it under xvfb-run")
		return
	DirAccess.make_dir_recursive_absolute(out)

	var light: Node = load("res://scenes/env/world_environment.tscn").instantiate()
	root.add_child(light)
	var look: Environment = light.environment
	look.fog_density = FOG
	look.sky.sky_material.ground_bottom_color = look.sky.sky_material.ground_horizon_color
	light.get_node("Sun").directional_shadow_max_distance = 400.0
	root.msaa_3d = Viewport.MSAA_4X
	root.size = SIZE
	var terrain := BuiltRegions.open(world)
	root.add_child(terrain)
	var camera := Camera3D.new()
	camera.far = 30000.0
	root.add_child(camera)
	camera.make_current()
	terrain.set_camera(camera)
	# Enough rings of the mesh to see across the whole world.
	terrain.mesh_lods = 7
	terrain.ocean_mesh_lods = 10
	terrain.ocean_enabled = true
	for setting: Array in [["sea_level", BuiltRegions.facts(world).sea_level], ["height_scale", 0.4], ["visible_depth", 25.0], ["foam_height", 1.0]]:
		terrain.ocean_material.set_shader_parameter(setting[0], setting[1])

	for view: String in views if not views.is_empty() else VIEWS:
		var place: Array = views.get(view, VIEWS.get(view))
		var at := Vector3(place[0], 0, place[1])
		var ground := terrain.data.get_surface_height(at)
		at.y = maxf(ground if is_finite(ground) else 0.0, 0.0) + place[2]
		camera.position = at
		camera.rotation_degrees = Vector3(place[4], -place[3], 0)
		for frame in 12:
			await physics_frame
			await process_frame
		await RenderingServer.frame_post_draw
		var path := out.path_join(view + ".png")
		var err := root.get_texture().get_image().save_png(path)
		if err != OK:
			_fail("%s: %s" % [path, error_string(err)])
			return
		print("render_regions.gd: %s, from %.0f m up" % [path, at.y])
	quit()


func _fail(why: String) -> void:
	printerr("render_regions.gd: " + why)
	quit(1)
