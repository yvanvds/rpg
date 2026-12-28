extends SceneTree
## Frame times and pictures of the walk on the continent
## (scenes/debug/world_walk.tscn, #268), from a few places as the player sees them. It
## needs a built world and a GPU:
##
##     xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . -s tools/measure_world_walk.gd -- --out DIR
##     ... -- --out DIR --at mirrormere 0 --at 1200,-300 90       # other places (repeatable)
##     ... -- --out DIR --settings low --settings medium          # compares settings (repeatable)
##
## A place is one of the layout or x,z, and degrees from north over east. It draws each
## at 1920 x 1080 with the player's default graphics settings, but without V-Sync and the
## frame cap, and does not show it, so that the GPU stays at work ([GpuTime]). The time is
## the mean of the whole scene, with the player and the interface, and [code]gpu[/code] the
## part the GPU took for the 3D.
##
## Settings are a preset, or "owner": Medium with the effects that the owner plays with; and
## after it others of the settings: low,msaa=4x. Several are timed by turns, [constant TURNS]
## of each, and the time is that of the middle one. --size 2560x1440 is another size, for which
## Xvfb needs a screen as large.

const GpuTime := preload("res://tools/gpu_time.gd")
const SCENE := "res://scenes/debug/world_walk.tscn"
const SIZE := Vector2i(1920, 1080)
## The highest peak of the Frostspine, the valley of the River Moss, and the coast.
const PLACES := [["frostspine", 170.0], ["-790,-1500", 5.0], ["-2560,4215", 150.0]]
const TURNS := 3
## Frames in which the scene takes on other settings: the grass and the trees are laid out anew.
const CHANGE := 60


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := ""
	var places := []
	var sets: Array[String] = []
	var size := SIZE
	var args := OS.get_cmdline_user_args()
	while not args.is_empty():
		if args[0] == "--out" and args.size() > 1:
			out = args[1]
			args = args.slice(2)
		elif args[0] == "--at" and args.size() > 2:
			places.append([args[1], args[2].to_float()])
			args = args.slice(3)
		elif args[0] == "--settings" and args.size() > 1 and not GpuTime.settings_in(args[1]).is_empty():
			sets.append(args[1])
			args = args.slice(2)
		elif args[0] == "--size" and args.size() > 1 and args[1].split_floats("x").size() == 2:
			size = Vector2i(int(args[1].get_slice("x", 0)), int(args[1].get_slice("x", 1)))
			args = args.slice(2)
		else:
			_fail("usage: -- --out DIR [--at PLACE|X,Z DEGREES]... [--settings SET]... [--size WIDTHxHEIGHT], where SET is a preset or \"owner\", and after it others: low,msaa=4x")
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
	root.size = size
	print("%s, %s" % [RenderingServer.get_video_adapter_name(), root.size])
	if sets.is_empty():
		sets.append(SettingsCatalog.MEDIUM)  # The defaults.
	for place: Array in places if not places.is_empty() else PLACES:
		if not walk.go_to(place[0], place[1]):
			_fail("there is no place \"%s\"; the places are %s" % [place[0], ", ".join(walk.place_ids())])
			return
		# The player lands, and the terrain moves its mesh.
		for frame in 30:
			await physics_frame
			await process_frame
		var at: Vector3 = walk.player.global_position
		print("%s, at (%.0f, %.0f), %.0f m up:" % [place[0], at.x, at.z, at.y])
		var times: Dictionary[String, Array] = {}
		var told: Dictionary[String, String] = {}
		for turn in TURNS:
			for set_to in sets:
				_apply(set_to)
				for frame in CHANGE:
					await process_frame
				var spent := GpuTime.of(root.get_viewport_rid())
				times.get_or_add(set_to, []).append(spent)
				if not GpuTime.doubt(spent).is_empty():
					print("  %s: %s" % [set_to, GpuTime.doubt(spent)])
				if turn == 0:
					var path := out.path_join("%s_%s.png" % [place[0].replace(",", "_"), set_to.validate_filename()])
					root.get_texture().get_image().save_png(path)
					told[set_to] = "%d x MSAA, render scale %s, %d draw calls: %s" % [1 << root.msaa_3d, root.scaling_3d_scale,
							RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), path]
		for set_to in sets:
			print("  %s: %s a frame, gpu %s, %s" % [set_to, GpuTime.told(times[set_to].map(func(spent: Dictionary) -> float: return spent.whole)),
					GpuTime.told(times[set_to].map(func(spent: Dictionary) -> float: return spent.gpu)), told[set_to]])
	quit()


func _apply(set_to: String) -> void:
	var settings: Node = root.get_node(^"GameSettings")
	var values := GpuTime.settings_in(set_to)
	# "owner" says only what differs from Medium.
	values.merge(SettingsCatalog.PRESETS[SettingsCatalog.MEDIUM])
	settings.set_values(values)


func _fail(why: String) -> void:
	printerr("measure_world_walk.gd: " + why)
	quit(1)
