extends SceneTree
## Films the look test of the trees' leaf colours (#406; docs/design/trees-and-foliage.md, "Leaf colours"): a group of
## trees in a palette's drifts on a slope of the Elderwood, as the real player sees them who walks in under them, and
## who looks at them from a rise. "near" goes up to one crown of the group.
##
## It needs a built world, a real renderer, a user:// of its own, and --fixed-fps, so that every frame is as long:
##
##     XDG_DATA_HOME=DIR/xdg xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --fixed-fps 30 \
##         -s tools/render_leaf_colours.gd -- --out DIR [--tree ID]... [--palette ID] [--count N] [--hour HOUR]... \
##         [--view inside|hill|near]... [--settings SET] [--seconds N]
##
## With several --tree they stand mixed (#407).
##
## It writes one picture for each hour and view, <out>/<view>_<hour>.jpg, and with --seconds instead a film of so many,
## as frames, 30 a second, in <out>/<view>_<hour>/. Without --palette the trees have their own leaves. With --time 1 it
## writes nothing, and measures instead what drawing takes without the trees, with them, and with the palette too, by turns.

const SCENE := "res://scenes/debug/world_walk.tscn"
const SIZE := Vector2i(1920, 1080)
## The middle of the group, and the hill that looks out over it.
const GROUP := Vector2(-53, -2680)
const HILL := Vector2(8, -2621)
## Metres from tree to tree, at least; the group is as wide as its number of trees needs.
const APART := 7.0
const ROOM := 5.4
## Half the width of the way that is kept free for the one who walks in, from the south.
const WAY := 2.2
## From how far a crown is looked at, and how far up one looks, in radians.
const NEAR := 7.5
const UP := {"near": 0.32, "inside": 0.1, "hill": -0.15}
const SCALES := Vector2(0.9, 1.35)
const OWNER := {"gi": "sdfgi", "ssao": "medium", "ssil": "high", "ssr": "medium", "volumetric_fog": "medium",
	"contact_shadows": "medium", "screen_aa": "fxaa"}

var _walk: Node3D


func _init() -> void:
	physics_interpolation = false
	_run.call_deferred()


func _run() -> void:
	seed(1)
	var given := {"--out": "", "--palette": "", "--count": "30", "--settings": "medium", "--seconds": "0",
		"--time": "0"}
	var picked := {"--tree": [], "--hour": [], "--view": []}
	var args := OS.get_cmdline_user_args()
	for i in range(0, args.size(), 2):
		if i + 1 < args.size() and given.has(args[i]):
			given[args[i]] = args[i + 1]
		elif i + 1 < args.size() and picked.has(args[i]):
			picked[args[i]].append(args[i + 1])
		else:
			return _fail("it does not know %s" % args[i])
	var out: String = given["--out"]
	if out.is_empty() or DisplayServer.get_name() == "headless" or OS.get_environment("XDG_DATA_HOME").is_empty():
		return _fail("give a folder with --out and a user:// with XDG_DATA_HOME, and run it under xvfb-run")
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(2560, 1440) if given["--settings"] == "owner" and given["--time"] == "1" else SIZE
	var settings: Node = root.get_node(^"GameSettings")
	settings.reset()
	settings.set_values(OWNER if given["--settings"] == "owner" else SettingsCatalog.PRESETS[given["--settings"]])
	Engine.max_fps = 0
	_walk = load(SCENE).instantiate()
	_walk.read_arguments = false
	_walk.start = "%d,%d" % [GROUP.x, GROUP.y]
	(_walk.get_node(^"%Player") as Player).capture_mouse = false
	root.add_child(_walk)
	if not _walk.problem.is_empty():
		return _fail(_walk.problem)
	_walk.get_node(^"Ui").hide()
	_walk.player.hud.hide()
	_walk.player.hud.toasts.hide()
	_walk.wind.fixed = Wind.LEVELS.breeze
	var clock: Node = root.get_node(^"GameClock")
	clock.paused = true
	var cycle := SunCycle.new()
	cycle.world_environment = _walk.light
	_walk.add_child(cycle)
	var radius := _plant(picked["--tree"] if not picked["--tree"].is_empty() else ["oak"], given["--palette"], int(given["--count"]))

	for hour: String in picked["--hour"] if not picked["--hour"].is_empty() else ["14", "19"]:
		clock.hour = hour.to_float()
		for view: String in picked["--view"] if not picked["--view"].is_empty() else ["inside", "hill"]:
			var from := HILL if view == "hill" else GROUP + Vector2(0.0, radius * 0.75)
			var to := GROUP
			if view == "near":
				to = _nearest_tree()
				from = to + Vector2(0.0, NEAR)
			var way := to - from
			_walk.go_to("%f,%f" % [from.x, from.y], rad_to_deg(way.angle()) + 90.0)
			_walk.player.camera_pitch = UP[view]
			for frame in 60:
				await process_frame
			var named := "%s_%s" % [view, hour.replace(".", "-")]
			if given["--time"] == "1":
				await _measure("%s, %s, %s" % [named, given["--settings"], root.size], given["--palette"])
				continue
			var frames := int(given["--seconds"].to_float() * 30.0)
			if frames > 0:
				DirAccess.make_dir_recursive_absolute(out.path_join(named))
			if view == "inside" and frames > 0:
				Input.action_press(&"move_forward")
			for frame in frames:
				await _picture(out.path_join("%s/frame_%04d.jpg" % [named, frame]))
			Input.action_release(&"move_forward")
			if frames == 0:
				await _picture(out.path_join(named + ".jpg"))
			print("render_leaf_colours.gd: %s" % named)
	quit()


## Where the tree is that is nearest to the middle of the group.
func _nearest_tree() -> Vector2:
	var nearest := Vector2.INF
	for tree: ProceduralTree in _walk.find_children("*", "ProceduralTree", false, false):
		var at := Vector2(tree.position.x, tree.position.z)
		if at.distance_to(GROUP) < nearest.distance_to(GROUP):
			nearest = at
	return nearest


## Puts [param count] trees, of the species [param ids] by turns, round the middle of the group; returns how far they reach.
func _plant(ids: Array, palette: StringName, count: int) -> float:
	var radius := sqrt(count) * ROOM
	var chance := RandomNumberGenerator.new()
	chance.seed = 4
	var placed: Array[Vector2] = []
	var names := {}
	for attempt in count * 200:
		if placed.size() == count:
			break
		var at := GROUP + Vector2.from_angle(chance.randf() * TAU) * sqrt(chance.randf()) * radius
		if at.y > GROUP.y - radius * 0.6 and absf(at.x - GROUP.x) < WAY \
				or placed.any(func(other: Vector2) -> bool: return other.distance_to(at) < APART):
			continue
		placed.append(at)
		var tree := (load("res://assets/trees/%s.scn" % ids[placed.size() % ids.size()]) as PackedScene).instantiate() as ProceduralTree
		tree.leaf_palette = palette
		tree.rotation.y = chance.randf() * TAU
		tree.scale = Vector3.ONE * chance.randf_range(SCALES.x, SCALES.y)
		tree.position = Vector3(at.x, GroundHeight.at(_walk.terrain, Vector3(at.x, 0.0, at.y)) - 0.1, at.y)
		_walk.add_child(tree)
		if not palette.is_empty():
			var named := LeafPalette.named(palette).name_at(tree.position)
			names[named] = names.get(named, 0) + 1
	print("render_leaf_colours.gd: %d trees within %.0f m, %s" % [placed.size(), radius, names])
	return radius


func _measure(named: String, palette: StringName) -> void:
	const TURNS := 6
	const SETTLE := 15
	const TIMED := 60
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	var sums := [0.0, 0.0, 0.0]  # Without the trees, with them, and in the colours of the palette.
	for turn in TURNS * 3:
		for tree: ProceduralTree in _walk.find_children("*", "ProceduralTree", false, false):
			tree.visible = turn % 3 > 0
			tree.leaf_palette = palette if turn % 3 == 2 else &""
		for frame in SETTLE + TIMED:
			await process_frame
			if frame >= SETTLE:
				sums[turn % 3] += RenderingServer.viewport_get_measured_render_time_gpu(viewport) / TIMED / TURNS
	print("%s: gpu %.2f ms without the trees, %.2f with them, %.2f with the palette" % ([named] + sums))


func _picture(file: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(file, 0.92)


func _fail(why: String) -> void:
	printerr("render_leaf_colours.gd: " + why)
	quit(1)
