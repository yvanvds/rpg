extends SceneTree
## Frame times and pictures of the walk on the continent
## (scenes/debug/world_walk.tscn, #268), from a few places as the player sees them. It
## needs a built world and a GPU:
##
##     xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . -s tools/measure_world_walk.gd -- --out DIR
##     ... -- --out DIR --at mirrormere 0 --at 1200,-300 90       # other places (repeatable)
##
## A place is one of the layout or x,z, and degrees from north over east. It draws each
## at 1920 x 1080 with the player's default graphics settings, but without V-Sync and the
## frame cap, and does not show it, because Xvfb is slow at that. The time is the mean of
## [constant TIMED] frames of the whole scene, with the player and the interface, and
## [code]gpu[/code] the part the GPU took for the 3D.

const SCENE := "res://scenes/debug/world_walk.tscn"
const SIZE := Vector2i(1920, 1080)
## The highest peak of the Frostspine, the valley of the River Moss, and the coast.
const PLACES := [["frostspine", 170.0], ["-790,-1500", 5.0], ["-2560,4215", 150.0]]
const SETTLE := 90
const TIMED := 300


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := ""
	var places := []
	var args := OS.get_cmdline_user_args()
	while not args.is_empty():
		if args[0] == "--out" and args.size() > 1:
			out = args[1]
			args = args.slice(2)
		elif args[0] == "--at" and args.size() > 2:
			places.append([args[1], args[2].to_float()])
			args = args.slice(3)
		else:
			_fail("usage: -- --out DIR [--at PLACE|X,Z DEGREES]...")
			return
	if out.is_empty() or DisplayServer.get_name() == "headless":
		_fail("give a folder for the pictures: --out DIR" if out.is_empty() else "it draws, so run it under xvfb-run")
		return
	DirAccess.make_dir_recursive_absolute(out)
	# The scene reads its own arguments from the command line, so it is given these here.
	var walk: Node3D = load(SCENE).instantiate()
	walk.read_arguments = false
	# The same in every run.
	walk.wind_strength = Wind.FAIR
	root.add_child(walk)
	if not walk.problem.is_empty():
		_fail(walk.problem)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.size = SIZE
	# What it is measured with, from the player's settings as they are applied.
	print("%s, %s, %d x MSAA, render scale %s" % [RenderingServer.get_video_adapter_name(), root.size,
			1 << root.msaa_3d, root.scaling_3d_scale])
	for place: Array in places if not places.is_empty() else PLACES:
		if not walk.go_to(place[0], place[1]):
			_fail("there is no place \"%s\"; the places are %s" % [place[0], ", ".join(walk.place_ids())])
			return
		# The player lands, and the terrain moves its mesh.
		for frame in 30:
			await physics_frame
			await process_frame
		var time := _time()
		var path := out.path_join(place[0].replace(",", "_") + ".png")
		root.get_texture().get_image().save_png(path)
		var at: Vector3 = walk.player.global_position
		print("%s, at (%.0f, %.0f), %.0f m up: %.2f ms a frame, gpu %.2f ms, %d draw calls: %s" % [place[0], at.x, at.z, at.y,
				time.x, time.y, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), path])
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
	printerr("measure_world_walk.gd: " + why)
	quit(1)
