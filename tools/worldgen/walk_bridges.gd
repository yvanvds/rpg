extends SceneTree
## Sends the real player over the bridges of living roots (#464; docs/design/world-building.md, "The bridge willows"): over each in both directions, in the middle and pressed against either rail, and then
## round it and below it from all sides. Says where they stick, leave the bridge, fall through it or have to climb a step:
##
##     XDG_DATA_HOME=DIR/xdg godot --headless --path . --fixed-fps 60 -s tools/worldgen/walk_bridges.gd [-- --only tarnhold_roots]... [--sides 8]
##
## It needs the whole built world. --sides says from how many sides they run at it, 0 for none. Exit code 1 if something is wrong, or the engine gave an error on the way (EngineErrors).

const EngineErrors := preload("res://tools/worldgen/engine_errors.gd")
const SCENE := "res://scenes/debug/world_walk.tscn"
const STEPS := 60.0  # Physics steps in a second.
const BEFORE := 5.0  # Metres of the path before a bridge and behind it.
const SHORT := 1.4  # Metres of its floor at either end where they leave the rails alone: there it goes into the path, between the roots of its trees.
const AHEAD := 1.3  # Metres ahead that they look where to go.
const PRESSED := 1.6  # Metres from its middle that they want to be who press against a rail.
const STEP := 0.16  # Metres that they go up or down in one step of the physics, at the most.
const STUCK := 2.0  # Seconds in which they come no farther.
const ROUND := 8.0  # Metres from its middle where they start who run at it from a side.
const TURNS: Array[float] = [70.0, -70.0, 110.0, -110.0, 150.0]  # Degrees that they turn when they stick there, one after another.

var _walk: Node3D
var _player: Player


func _init() -> void:
	physics_interpolation = false
	_run.call_deferred()


func _run() -> void:
	var only := []
	var sides := 8
	var args := OS.get_cmdline_user_args()
	for i in range(0, args.size(), 2):
		if i + 1 < args.size() and args[i] == "--only":
			only.append(args[i + 1])
		elif i + 1 < args.size() and args[i] == "--sides":
			sides = args[i + 1].to_int()
		else:
			return _fail("it does not know %s" % " ".join(args.slice(i, i + 2)))
	var errors := EngineErrors.listen()
	root.get_node(^"GameSettings").reset()
	_walk = load(SCENE).instantiate()
	_walk.read_arguments = false
	_walk.with_grass = false
	_walk.start = "-900,-300"
	_player = _walk.get_node(^"%Player")
	_player.capture_mouse = false
	root.add_child(_walk)
	if not _walk.problem.is_empty():
		return _fail(_walk.problem)
	var wrong := 0
	for data in RootBridges.read():
		if not only.is_empty() and data.id not in only:
			continue
		var bridge: Node3D = _walk.bridges.get_node_or_null(NodePath(String(data.id).to_pascal_case()))
		if bridge == null:
			return _fail("%s is not there" % data.id)
		var middle := bridge.global_transform * (bridge.get_meta(RootBridges.FLOOR) as PackedVector3Array)
		var found := PackedStringArray()
		for back in 2:
			for aside: float in [0.0, -PRESSED, PRESSED]:
				var how := "%s, %s" % ["back" if back == 1 else "over it", "in the middle" if aside == 0.0 else "at the left" if aside < 0.0 else "at the right"]
				var said := await _cross(middle, back == 1, aside)
				if not said.is_empty():
					found.append("%s: %s" % [how, said])
		for side in sides:
			var way := Vector2.UP.rotated(TAU * (side + 0.5) / sides)
			var said := await _run_at(Vector2(data.at[0], data.at[1]), way)
			if not said.is_empty():
				found.append("from %d degrees: %s" % [rad_to_deg(way.angle()) + 90.0, said])
		print("%s: %s" % [data.id, "; ".join(found) if not found.is_empty() else "both ways, along both rails, and round it from %d sides" % sides])
		wrong += found.size()
	print("%d things are wrong" % wrong if wrong > 0 else "All of them can be walked.")
	var problem: String = errors.problem()
	if not problem.is_empty():
		printerr(problem)
	quit(1 if wrong > 0 or not problem.is_empty() else 0)


## Walks over the bridge with that [param middle], from one end to the other or [param back]. Returns what went wrong, or "".
func _cross(middle: PackedVector3Array, back: bool, aside: float) -> String:
	var line := middle.duplicate()
	if back:
		line.reverse()
	var first := (_flat(line[0]) - _flat(line[4])).normalized()
	var last := (_flat(line[-1]) - _flat(line[-5])).normalized()
	var way := PackedVector2Array([_flat(line[0]) + first * BEFORE])
	for place in line:
		way.append(_flat(place))
	way.append(_flat(line[-1]) + last * BEFORE)
	_walk.go_to("%f,%f" % [way[0].x, way[0].y], rad_to_deg((way[1] - way[0]).angle()) + 90.0)
	for frame in 20:
		await physics_frame
	var end := way[-1]
	var at := 0.0  # Metres along the way.
	var since := 0
	var step := 0
	var before := _player.global_position.y
	var worst := 0.0
	var was_on := 0
	Input.action_press(&"move_forward")
	while _flat(_player.global_position).distance_to(end) > 1.2 and step < 40.0 * STEPS:
		var here := _flat(_player.global_position)
		var along := _along(way, here)
		if along > at + 0.2:
			at = along
			since = step
		elif step - since > STUCK * STEPS:
			_let_go()
			var on_what := PackedStringArray()
			for i in _player.get_slide_collision_count():
				on_what.append("%s %.1v" % [_player.get_slide_collision(i).get_collider().name, _player.get_slide_collision(i).get_normal()])
			return "stuck at (%.1f, %.1f), %.2f m high, on %s" % [here.x, here.y, _player.global_position.y, ", ".join(on_what)]
		var on := along > BEFORE + SHORT and along < _long(way) - BEFORE - SHORT
		var target := _on(way, along + AHEAD)
		if on:
			var ahead := (_on(way, along + 0.5) - _on(way, along - 0.5)).normalized()
			target += ahead.orthogonal() * -aside
			was_on += 1
			var floor_high: float = _walk.bridges.floor_at(_player.global_position)
			if is_nan(floor_high) or _player.global_position.y < floor_high - 0.25:
				_let_go()
				return "off it at (%.1f, %.1f), %.2f m high, over a floor of %.2f" % [here.x, here.y, _player.global_position.y, floor_high]
			if _player.swimming:
				_let_go()
				return "in the water at (%.1f, %.1f)" % [here.x, here.y]
		var to := (target - here).angle()
		_player.camera_yaw = -to - PI / 2.0
		await physics_frame
		step += 1
		if step > 5 and _player.is_on_floor():
			worst = maxf(worst, absf(_player.global_position.y - before))
		before = _player.global_position.y
	_let_go()
	if was_on == 0:
		return "never on it"
	return "a step of %.2f m" % worst if worst > STEP else ""


## Runs at the [param middle] of a bridge from the side [param way], and on past it, and goes round what is in the way as a player does. Returns where they were caught, or "".
func _run_at(middle: Vector2, way: Vector2) -> String:
	var from := middle + way * ROUND
	var to := middle - way * ROUND
	_walk.go_to("%f,%f" % [from.x, from.y], rad_to_deg((-way).angle()) + 90.0)
	for frame in 20:
		await physics_frame
	var nearest := INF
	var since := 0
	var turn := 0
	var round_until := -1
	var step := 0
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	while step < 60.0 * STEPS:
		var here := _flat(_player.global_position)
		var away := here.distance_to(to)
		if away < 1.5:
			break
		if away < nearest - 0.25:
			nearest = away
			since = step
		var ahead := (to - here).angle()
		if step < round_until:
			ahead += deg_to_rad(TURNS[(turn - 1) % TURNS.size()])
		elif step - maxi(since, round_until) > 0.7 * STEPS:
			if turn >= 3 * TURNS.size():
				# They don't get to the other side from there. That is no fault of the bridge when they fell down a gully, or when they can go back.
				var caught := here.distance_to(middle) < ROUND - 0.5 and not await _gets_away()
				_let_go()
				return "caught at (%.1f, %.1f), %.2f m high" % [here.x, here.y, _player.global_position.y] if caught else ""
			turn += 1
			round_until = step + int(0.9 * STEPS * (1 + turn / TURNS.size()))
		_player.camera_yaw = -ahead - PI / 2.0
		await physics_frame
		step += 1
	_let_go()
	return ""


## Whether they can walk away from where they are, in any direction.
func _gets_away() -> bool:
	var from := _flat(_player.global_position)
	for side in 12:
		_player.camera_yaw = TAU * side / 12.0
		for frame in int(1.5 * STEPS):
			await physics_frame
		if _flat(_player.global_position).distance_to(from) > 2.5:
			return true
	return false


func _let_go() -> void:
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")


static func _flat(place: Vector3) -> Vector2:
	return Vector2(place.x, place.z)


static func _long(way: PackedVector2Array) -> float:
	var long := 0.0
	for i in range(1, way.size()):
		long += way[i].distance_to(way[i - 1])
	return long


## How many metres along the [param way] one is who is at [param here].
static func _along(way: PackedVector2Array, here: Vector2) -> float:
	var best := INF
	var found := 0.0
	var long := 0.0
	for i in range(1, way.size()):
		var nearest := Geometry2D.get_closest_point_to_segment(here, way[i - 1], way[i])
		if nearest.distance_to(here) < best:
			best = nearest.distance_to(here)
			found = long + nearest.distance_to(way[i - 1])
		long += way[i].distance_to(way[i - 1])
	return found


static func _on(way: PackedVector2Array, metres: float) -> Vector2:
	for i in range(1, way.size()):
		var long := way[i].distance_to(way[i - 1])
		if metres <= long:
			return way[i - 1].lerp(way[i], maxf(metres, 0.0) / maxf(long, 0.001))
		metres -= long
	return way[-1]


func _fail(why: String) -> void:
	printerr("walk_bridges.gd: " + why)
	quit(1)
