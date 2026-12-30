extends SceneTree
## Films a walk through the Elderwood (#408; docs/design/world-building.md, "The trees"), or anywhere among the rocks (#417), as the real player
## sees it, takes pictures there, and measures what drawing the trees takes.
##
## It needs the built world, with its trees, a real renderer, a user:// of its own, and --fixed-fps, so that every frame is as long:
##
##     XDG_DATA_HOME=DIR/xdg xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --fixed-fps 30 \
##         -s tools/render_forest.gd -- --out DIR [--view NAME]... [--hour HOUR]... [--settings SET] [--seconds N] [--from SECONDS] [--trees 0] [--fallen 0] [--rocks 0] [--wonders 0] [--meadows 0] [--fields 0] [--world FOLDER]
##
## It writes one picture for each view and hour, <out>/<view>_<hour>.jpg, and with --seconds instead a film of so many, as frames,
## 30 a second, in <out>/<view>_<hour>/, of the player who walks its way. A view is one of [constant VIEWS], or x,z,degrees: a place, and the way
## that one looks and walks from there, from north over east; and after it perhaps how far down one looks, in radians. --from is where on that way it begins, --trees 0 hides them, and --fallen 0 the dead wood and the boulders between them (#400), --rocks 0 the rocks outside the forests, --wonders 0 the mushrooms, the crystals and the ice (#419), --meadows 0 the flowers and the bushes of the open land (#416), --fields 0 the crops and what stands on the fields (#496). --world is where the world is built, instead of world_build/. SET is a preset of the graphics settings, or "owner":
## Medium with the effects that the owner plays with. After it can come others of the settings: low,msaa=4x. With --time 1 it writes nothing, and measures instead how long the GPU takes at each view with and without the trees, by turns; with --fallen 0 that is with and without the dead wood and the boulders, and with --rocks 0 with and without the rocks, with --wonders 0 with and without the mushrooms, the crystals and the ice, and with --meadows 0 with and without the flowers and the bushes of the open land, and with --fields 0 with and without the crops and what stands on the fields.

const GpuTime := preload("res://tools/gpu_time.gd")
const SCENE := "res://scenes/debug/world_walk.tscn"
const SIZE := Vector2i(1920, 1080)
## View -> the way that one walks, and how far up one looks, in radians.
const VIEWS := {
	"path": {"way": [Vector2(-1158, -878), Vector2(-1150, -915), Vector2(-1150, -950), Vector2(-1175, -985), Vector2(-1190, -1040), Vector2(-1185, -1100)], "up": 0.06},
	"deep": {"way": [Vector2(-1262, -1118), Vector2(-1250, -1160), Vector2(-1262, -1200), Vector2(-1240, -1240), Vector2(-1200, -1260)], "up": 0.08},
	"dense": {"way": [Vector2(-1030, -985), Vector2(-1000, -1000), Vector2(-960, -985)], "up": 0.05},
	"edge": {"way": [Vector2(-1240, -860), Vector2(-1238, -900), Vector2(-1220, -960)], "up": 0.05},
	"hill": {"way": [Vector2(-1150, -1420), Vector2(-1150, -1400)], "up": -0.12},
	"afar": {"way": [Vector2(-900, -400), Vector2(-960, -480)], "up": 0.02},
	"road": {"way": [Vector2(-1300, -704), Vector2(-1224, -720), Vector2(-1190, -780)], "up": 0.03},
}
const TURN := 1.6  # Radians in a second.

var _walk: Node3D


func _init() -> void:
	physics_interpolation = false
	_run.call_deferred()


func _run() -> void:
	seed(1)
	var given := {"--out": "", "--settings": "medium", "--seconds": "0", "--time": "0", "--from": "0", "--trees": "1", "--fallen": "1", "--rocks": "1", "--wonders": "1", "--meadows": "1", "--fields": "1", "--world": ""}
	var picked := {"--hour": [], "--view": []}
	var args := OS.get_cmdline_user_args()
	for i in range(0, args.size(), 2):
		if i + 1 < args.size() and given.has(args[i]):
			given[args[i]] = args[i + 1]
		elif i + 1 < args.size() and picked.has(args[i]) and (args[i] == "--hour" or not _way_of(args[i + 1]).is_empty()):
			picked[args[i]].append(args[i + 1])
		else:
			return _fail("it does not know %s" % " ".join(args.slice(i, i + 2)))
	var out: String = given["--out"]
	if out.is_empty() or DisplayServer.get_name() == "headless" or OS.get_environment("XDG_DATA_HOME").is_empty():
		return _fail("give a folder with --out and a user:// with XDG_DATA_HOME, and run it under xvfb-run")
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	root.size = Vector2i(2560, 1440) if given["--settings"].begins_with("owner") and given["--time"] == "1" else SIZE
	var settings: Node = root.get_node(^"GameSettings")
	settings.reset()
	var set_to := GpuTime.settings_in(given["--settings"])
	if set_to.is_empty():
		return _fail("there are no such settings: %s" % given["--settings"])
	settings.set_values(set_to)
	Engine.max_fps = 0
	_walk = load(SCENE).instantiate()
	_walk.read_arguments = false
	_walk.start = "-1163,-858"
	if not given["--world"].is_empty():
		_walk.world = given["--world"]
	(_walk.get_node(^"%Player") as Player).capture_mouse = false
	root.add_child(_walk)
	if not _walk.problem.is_empty() or _walk.trees == null or _walk.trees.fallen == null:
		return _fail("%s\nIt needs trees, and what lies between them." % _walk.problem)
	_walk.trees.visible = given["--trees"] == "1"
	_walk.trees.fallen.visible = given["--fallen"] == "1"
	if _walk.rocks != null:
		_walk.rocks.visible = given["--rocks"] == "1"
	if _walk.wonders != null:
		_walk.wonders.visible = given["--wonders"] == "1"
	if _walk.bushes != null:
		_show(_walk.bushes, given["--meadows"] == "1")
	if _walk.farm_things != null:
		_show(_walk.farm_things, given["--fields"] == "1")
	elif given["--fields"] == "0":
		return _fail("there are no fields: run tools/worldgen/build_fields.py")
	if _walk.rocks == null and given["--rocks"] == "0":
		return _fail("there are no rocks: run tools/worldgen/build_rocks.py")
	_walk.get_node(^"Ui").hide()
	_walk.player.hud.hide()
	_walk.player.hud.toasts.hide()
	_walk.wind.fixed = Wind.LEVELS.breeze
	var clock: Node = root.get_node(^"GameClock")
	clock.paused = true
	var cycle := SunCycle.new()
	cycle.world_environment = _walk.light
	_walk.add_child(cycle)
	for hour: String in picked["--hour"] if not picked["--hour"].is_empty() else ["14"]:
		clock.hour = hour.to_float()
		for view: String in picked["--view"] if not picked["--view"].is_empty() else VIEWS.keys():
			var way := _way_of(view)
			var first := way[1] - way[0]
			_walk.go_to("%f,%f" % [way[0].x, way[0].y], rad_to_deg(first.angle()) + 90.0)
			_walk.player.camera_pitch = VIEWS[view].up if VIEWS.has(view) else (view.split_floats(",")[3] if view.count(",") == 3 else 0.05)
			way.remove_at(0)
			for frame in int(given["--from"].to_float() * 30.0):
				Input.action_press(&"move_forward")
				_steer(way)
				await process_frame
			Input.action_release(&"move_forward")
			for frame in 45:
				await process_frame
			var named := "%s_%s" % [view, hour.replace(".", "-")]
			if given["--time"] == "1":
				await _measure("%s, %s, %s" % [named, given["--settings"], root.size], _walk.farm_things if given["--fields"] == "0" else _walk.bushes if given["--meadows"] == "0" else _walk.wonders if given["--wonders"] == "0" else _walk.rocks if given["--rocks"] == "0" else _walk.trees if given["--fallen"] == "1" else _walk.trees.fallen)
				continue
			var frames := int(given["--seconds"].to_float() * 30.0)
			if frames > 0:
				DirAccess.make_dir_recursive_absolute(out.path_join(named))
				Input.action_press(&"move_forward")
			for frame in frames:
				_steer(way)
				await _picture(out.path_join("%s/frame_%04d.jpg" % [named, frame]))
			Input.action_release(&"move_forward")
			if frames == 0:
				await _picture(out.path_join(named + ".jpg"))
			print("render_forest.gd: %s, %s drawn, %s of what lies there, and %s rocks; flowers %s, bushes %s" % [named, _walk.trees.drawn(), _walk.trees.fallen.drawn(),
					_walk.rocks.drawn() if _walk.rocks != null else "no", _walk.grass.meadows.count(), _walk.bushes.drawn() if _walk.bushes != null else "no"])
	quit()


## The places that one passes in that [param view]; none if there is no such view.
static func _way_of(view: String) -> Array[Vector2]:
	var way: Array[Vector2] = []
	var numbers := view.split_floats(",")
	if VIEWS.has(view):
		way.assign(VIEWS[view].way)
	elif numbers.size() in [3, 4]:
		var from := Vector2(numbers[0], numbers[1])
		way = [from, from + 400.0 * Vector2.UP.rotated(deg_to_rad(numbers[2]))]
	return way


## Turns the player toward the next place of the [param way], from which it takes those that they have come to.
func _steer(way: Array[Vector2]) -> void:
	var player: Player = _walk.player
	var at := Vector2(player.global_position.x, player.global_position.z)
	while way.size() > 1 and at.distance_to(way[0]) < 4.0:
		way.remove_at(0)
	if at.distance_to(way[0]) < 1.0:
		return
	var to := (way[0] - at).normalized()
	# Round the trunks, as anyone would, also of those that lie there.
	var in_way: Array[Vector2] = []
	for tree: int in _walk.trees.near(player.global_position, 6.0):
		if not _walk.trees.is_solid(tree):
			continue
		var stands: Vector3 = _walk.trees.transform_of(tree).origin
		in_way.append(Vector2(stands.x, stands.z))
	var round_about := Rect2(at, Vector2.ZERO).grow(6.0)
	for piece: PackedVector2Array in _walk.trees.fallen.lying_in(round_about) + (_walk.rocks.lying_in(round_about) if _walk.rocks != null else []):
		in_way.append(Geometry2D.get_closest_point_to_segment(at, piece[0], piece[1]).lerp(at, 0.3))
	for stands in in_way:
		var off := stands - at
		if off.length() > 6.0:
			continue
		var ahead := off.dot(to)
		var beside := off.dot(to.orthogonal())
		if ahead > -0.5 and absf(beside) < 2.2:
			to -= to.orthogonal() * (1.0 if beside >= 0.0 else -1.0) * (2.2 - absf(beside)) / maxf(ahead, 1.2)
	var yaw := atan2(-to.x, -to.y)
	player.camera_yaw = rotate_toward(player.camera_yaw, yaw, TURN / 30.0)


## Shows [param what] or not; with the bushes of the open land its flowers, and with what stands on the fields the crops.
func _show(what: Node3D, on: bool) -> void:
	what.visible = on
	if what == _walk.bushes and _walk.grass != null:
		_walk.grass.meadows.shown = on
	if what == _walk.farm_things and _walk.grass != null:
		_walk.grass.crops.shown = on


## Times it with and without [param what].
func _measure(named: String, what: Node3D) -> void:
	const TURNS := 3
	const SETTLE := 20
	var times: Array[Array] = [[], [], []]  # The GPU without them and with them, and the CPU with them.
	for turn in TURNS * 2:
		_show(what, turn % 2 == 1)
		for frame in SETTLE:
			await process_frame
		var spent := GpuTime.of(root.get_viewport_rid())
		if not GpuTime.doubt(spent).is_empty():
			print("%s: %s" % [named, GpuTime.doubt(spent)])
		times[turn % 2].append(spent.gpu)
		if turn % 2 == 1:
			times[2].append(spent.cpu)
	print("%s: gpu %s without the %s, %s with them; cpu %s; %s drawn" % [named, GpuTime.told(times[0]),
			"trees" if what == _walk.trees else "flowers and the bushes" if what == _walk.bushes else "rocks" if what == _walk.rocks else "mushrooms, the crystals and the ice" if what == _walk.wonders else "crops and what stands on the fields" if what == _walk.farm_things else "dead wood and the boulders", GpuTime.told(times[1]), GpuTime.told(times[2]), what.drawn()])


func _picture(file: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(file, 0.92)


func _fail(why: String) -> void:
	printerr("render_forest.gd: " + why)
	quit(1)
