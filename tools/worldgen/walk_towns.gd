extends SceneTree
## Sends the real player to the houses of the towns (#493; docs/design/world-building.md, "The towns"): over the land to every door to outside, in with the usual key, up the first stair, and every ladder from there that one climbs (#585), and down again
## if there is one, down into a cellar and up again, and out. In a town that is laid out (#497) they come along its streets from where the road comes in, and by the gate of the plot, which they open. Says where
## they stick, fall, or don't get in. A plot without a house, such as the museum (#498), they enter by its gate, go to every place that it names, and leave:
##
##     XDG_DATA_HOME=DIR/xdg godot --headless --path . --fixed-fps 60 -s tools/worldgen/walk_towns.gd [-- --only hobday]...
##     xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . -s tools/worldgen/walk_towns.gd -- --time    # in real time, with how long the frames took on the way
##
## It needs the whole built world. Exit code 1 if something is wrong, or the engine gave an error on the way (EngineErrors).

const EngineErrors := preload("res://tools/worldgen/engine_errors.gd")
const WayRound := preload("res://tools/houses/way_round.gd")
const OnLadder := preload("res://tools/houses/on_ladder.gd")
const SCENE := "res://scenes/debug/world_walk.tscn"
const ACROSS := 9.0  # Metres over a green at once, round what stands there.
const REACH := 0.35  # Metres to a point at which one goes on to the next.
const AT_LADDER := 0.2  # The same before a stair that is as narrow as a ladder,
const LADDER := 3.6  # which is one that goes up over fewer metres than this.
const AT_TURN := 0.15  # And before a turn round something.
const BEFORE := 0.8  # Metres before and behind a door from which one goes through.
const FROM := 70.0  # Metres from the front door from which one comes, where there is nothing in the way: past what is loaded near by (TownHouse).
const LEAST := 7.0  # And from any other.
## Of the streets every so many points, a metre from each other; how near a point of another street is to which one walks on;
const EVERY := 2
const MEETS := 3.0
## on planks how near, for beside them is water (#500);
const MEETS_ON_PLANKS := 1.7
## how far round something one looks for a way out of doors, and how far before and behind a gate one goes through.
const ROUND_OUTSIDE := 16.0
const AT_GATE := 1.3
const BEFORE_STEP := 2.2  # Metres from the step of a door to where one is clear of it.
## Farther when one goes over a large place such as the race track (#506), where the next opening in a rail can be a long way off: from so many metres on, and then by coarser steps.
const LARGE := 40.0
const ROUND_LARGE := 48.0
const DROP := 0.35  # The most that one goes down in a step of the physics.

var _walk: Node3D
var _player: Player
var _times := PackedFloat32Array()
var _is_timed := false
var _to: TownHouse
## The plot without a house in which one walks.
var _round: TownPlot
## Who walks: one of the races.
var _race := "human"
## Of each town the net of its streets: the number of each point, and which ones lie so near each other that one walks on from there.
var _nets: Dictionary[String, AStar2D] = {}
## And the number of its first point on planks.
var _first_plank: Dictionary[String, int] = {}
var _last := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := []
	var args := OS.get_cmdline_user_args()
	while not args.is_empty():
		if args[0] == "--time":
			_is_timed = true
			args = args.slice(1)
		elif args[0] == "--only" and args.size() > 1:
			only.append(args[1])
			args = args.slice(2)
		else:
			return _fail("it does not know %s" % args[0])
	physics_interpolation = _is_timed
	var errors := EngineErrors.listen()
	root.get_node(^"GameSettings").reset()
	_walk = load(SCENE).instantiate()
	_walk.read_arguments = false
	_walk.with_grass = _is_timed
	_walk.start = "-900,-300"
	_player = _walk.get_node(^"%Player")
	_player.capture_mouse = false
	root.add_child(_walk)
	if not _walk.problem.is_empty():
		return _fail(_walk.problem)
	if _walk.towns == null:
		return _fail("there are no towns: tools/worldgen/build_towns.py makes them")
	if _is_timed:
		root.size = Vector2i(1920, 1080)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		# Under Xvfb a frame that is shown waits for the display (GpuTime).
		RenderingServer.render_loop_enabled = false
		process_frame.connect(_count)
	var wrong := 0
	var known: Array = _walk.towns.houses.map(func(one: TownHouse) -> String: return one.id) + _walk.towns.plots.map(func(plot: TownPlot) -> String: return plot.id)
	for id: String in only:
		if id not in known:
			return _fail("there is no house or plot %s" % id)
	for one: TownHouse in _walk.towns.houses:
		if not only.is_empty() and one.id not in only:
			continue
		for exit: Dictionary in one.kind.facts.exits:
			_times.clear()
			var found := await _visit(one, exit)
			print("%s, %s: %s" % [one.id, exit.into, found if not found.is_empty() else "in and out"])
			if _is_timed:
				_tell_times()
			wrong += int(not found.is_empty())
	for plot: TownPlot in _walk.towns.plots:
		if plot.house.is_empty() and plot.stands.has("gate") and (only.is_empty() or plot.id in only):
			_times.clear()
			var found := await _go_round(plot)
			print("%s: %s" % [plot.id, found if not found.is_empty() else "in, to %d places, and out" % plot.stands.size()])
			if _is_timed:
				_tell_times()
			wrong += int(not found.is_empty())
	print("%d things are wrong" % wrong if wrong > 0 else "All of them can be walked.")
	var problem: String = errors.problem()
	if not problem.is_empty():
		printerr(problem)
	quit(1 if wrong > 0 or not problem.is_empty() else 0)


func _count() -> void:
	RenderingServer.force_draw(false, maxf(root.get_process_delta_time(), 0.001))
	var now := Time.get_ticks_usec()
	if _last > 0:
		_times.append((now - _last) / 1e6)
		var many := _times.size()
		var to: Node3D = _round if _round != null else _to
		if many > 6 and _times[-1] > 2.0 * _times[-3] and _times[-1] > 2.0 * _times[-5]:
			print("    a jerk: %.0f ms after %.0f, %.1f m from %s, at %s" % [_times[-1] * 1000.0, _times[-3] * 1000.0, to.away(_player.global_position), to.id, (to.global_transform.affine_inverse() * _player.global_position).snappedf(0.1)])
	_last = now


func _tell_times() -> void:
	var sorted := _times.duplicate()
	sorted.sort()
	var many := sorted.size()
	print("    %d frames: %.1f ms the middle one, %.1f ms the 99th of 100, the longest %s ms" % [many, sorted[many / 2] * 1000.0, sorted[many * 99 / 100] * 1000.0,
			", ".join(Array(sorted.slice(-5)).map(func(time: float) -> String: return "%.1f" % (time * 1000.0)))])


## Who walks: a gnome in what is all for gnomes, for nobody else fits in.
func _be(one: TownHouse) -> void:
	var described: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/houses/%s.json" % one.kind.id))
	_be_of("gnome" if described.has("scale") else "human")


func _be_of(race: String) -> void:
	if race != _race:
		_race = race
		_player.set_appearance(CharacterAppearance.preset(race))


func _tall() -> float:
	return 1.25 if _race == "gnome" else WayRound.TALLEST


## To a door, in, up, down and out. Returns what went wrong.
func _visit(one: TownHouse, exit: Dictionary) -> String:
	_to = one
	var way := one.basis * Vector3(exit.way[0], 0.0, exit.way[1])
	var step := one.transform * Vector3(exit.at[0], 0.0, exit.at[1])
	_be(one)
	var plot: TownPlot = _walk.towns.plot_of(one.id)
	if plot != null and plot.stands.has("gate"):
		var front: Dictionary = one.kind.facts.exits.filter(func(other: Dictionary) -> bool: return other.is_front)[0]
		if not exit.is_front and exit.into == front.into and _player.water.at(step) != null:
			return await _go_out_behind(one, plot, front, exit)
		var wrong := await _come_in(plot, exit.is_front)
		if wrong.is_empty():
			wrong = await _walk_out(plot.stands.door if _is_high(one, plot) else _before(step, way, exit))
		if not wrong.is_empty():
			return wrong
		return await _go_in(one, exit, step, way, plot)
	var from := _start(one, step, way, FROM if exit.is_front else LEAST * 2.0)
	if from == Vector3.INF:
		return "there is no room before its door"
	Input.action_release(&"move_forward")
	_walk.go_to("%f,%f" % [from.x, from.z], 0.0)
	for frame in 90 if _is_timed else 20:
		await physics_frame
	_times.clear()
	_last = 0
	# The last metres are straight to the door.
	for at: Vector3 in [step + way * LEAST * 0.6, step + way * 0.4]:
		var wrong := await _walk_to(at)
		if not wrong.is_empty():
			return wrong + ", on the way to the door"
	return await _go_in(one, exit, step, way)


## From the road into a [param plot] that has no house, to each of its places, and out. Returns what went wrong.
func _go_round(plot: TownPlot) -> String:
	_round = plot
	_be_of("human")
	var problem := await _come_in(plot, true)
	for place in plot.stands:
		if problem.is_empty() and place != "gate":
			problem = await _walk_out(plot.stands[place])
			if not problem.is_empty():
				problem += ", on the way to %s" % place
	if problem.is_empty():
		problem = await _pass_gate(plot, false)
	_round = null
	return problem


## To a door over the water that one only comes to through the house (#500): in by the [param front], out by the other door of that room, and in and out again.
func _go_out_behind(one: TownHouse, plot: TownPlot, front: Dictionary, exit: Dictionary) -> String:
	var way := one.basis * Vector3(front.way[0], 0.0, front.way[1])
	var before: Vector3 = one.transform * Vector3(front.at[0], 0.0, front.at[1]) + way * (front.get("ramp", 0.0) + 1.0)
	var problem := await _come_in(plot, false)
	if problem.is_empty():
		problem = await _walk_out(before)
	if not problem.is_empty():
		return problem
	var doors: Array = [front, exit].map(func(of: Dictionary) -> HouseDoor: return one.house.doors().filter(func(door: HouseDoor) -> bool:
		return (door.position + (door.get_node(^"Use") as Node3D).position).distance_to(Vector3(of.door[0], of.door[1], of.door[2])) < 0.1)[0])
	for on: Array in [[doors[0], true], [doors[1], false], [doors[1], true], [doors[0], false]]:
		if problem.is_empty():
			problem = await _go_through(one.house, on[0], (on[0].leads[1] == exit.into) == on[1], true)
	return problem if not problem.is_empty() else await _walk_to(before)


## From before a door on: up a stair outside, in, up, down and out. Returns what went wrong.
func _go_in(one: TownHouse, exit: Dictionary, step: Vector3, way: Vector3, plot: TownPlot = null) -> String:
	# Up to the floor before a door that is high over the ground (#500): straight to the house, from where its plot has one stand.
	var foot := Vector3.INF
	var top := foot
	if plot != null and _is_high(one, plot):
		foot = plot.stands.door
		top = foot - way * ((foot - one.transform * Vector3(exit.door[0], exit.door[1], exit.door[2])).dot(way) - BEFORE)
		var wrong := await _walk_to(top, AT_TURN)
		if not wrong.is_empty():
			return wrong + ", on the ladder"
	# To an upper door by the stair outside.
	if exit.has("up"):
		var wrong := await _walk_to(one.transform * Vector3(exit.up[0], exit.up[1], exit.up[2]))
		if not wrong.is_empty():
			return wrong + ", on the stair outside"
	if not one.is_solid():
		return "its rooms are not there"
	var house := one.house
	var is_at := func(door: HouseDoor) -> bool: return (door.position + (door.get_node(^"Use") as Node3D).position).distance_to(Vector3(exit.door[0], exit.door[1], exit.door[2])) < 0.1
	var door: HouseDoor = house.doors().filter(is_at)[0]
	var problem := await _go_through(house, door, door.leads[1] == exit.into)
	if not problem.is_empty():
		return problem
	if is_nan(one.floor_at(_player.global_position)) or house.room_at(_player.global_position) < 0:
		return "not in it at %s" % _player.global_position
	problem = await _walk_to(house.middle_of(exit.into), REACH, true)
	var has_gone_up := false
	for stair in house.stairs:
		if not problem.is_empty() or stair.to != exit.into and (stair.from != exit.into or has_gone_up):
			continue
		# A stair is told from below: this one goes down from here.
		var is_down: bool = stair.to == exit.into
		has_gone_up = has_gone_up or not is_down
		var reach := AT_LADDER if Vector2(stair.foot.x - stair.top.x, stair.foot.z - stair.top.z).length() < LADDER else REACH
		# From its top first aside: straight to the middle of the room one could step into the stairwell.
		var middle := house.to_local(house.middle_of(stair.to))
		var other: String = stair.from if is_down else stair.to
		var aside := Vector3(stair.top.z - stair.foot.z, 0.0, stair.foot.x - stair.top.x).normalized()
		var ways: Array[Vector3] = [stair.foot, stair.top, stair.top + aside * aside.dot(middle - stair.top), middle]
		# But not into the closed side of the next stair.
		var ray := PhysicsRayQueryParameters3D.create(house.to_global(ways[1] + Vector3.UP), house.to_global(ways[2] + Vector3.UP), 1, [_player.get_rid()])
		if not _player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			ways.remove_at(2)
		if is_down:
			ways = [stair.top, stair.foot, house.to_local(house.middle_of(other))]
		for on in 2:
			for i in ways.size():
				if problem.is_empty():
					# On the stair itself, and off it, straight.
					var is_on: bool = ways[i] in [stair.foot, stair.top] and i > 0 and ways[i - 1] in [stair.foot, stair.top]
					# Down to its last step: from the one before that one would turn back up it.
					if is_on and stair.get("climbs", false):
						problem = await OnLadder.go(_player, house, stair, ways[i] == stair.top, func() -> String: return "was under the ground" if _walk.falls > 0 else "")
					if problem.is_empty():
						problem = await _walk_to(house.to_global(ways[i]), AT_LADDER if is_on and ways[i] == stair.foot else reach if ways[i] in [stair.foot, stair.top] and not is_on else REACH, not is_on)
			if problem.is_empty() and on == 0 and house.rooms[house.room_at(_player.global_position)].id != other:
				problem = "at %s one should be in %s" % [_player.global_position, other]
			if problem.is_empty() and on == 0 and absf(GroundHeight.floor_under(_walk.terrain, _player.global_position) - _player.global_position.y) > 0.15:
				problem = "at %s the floor should be at %.2f" % [_player.global_position, GroundHeight.floor_under(_walk.terrain, _player.global_position)]
			if problem.is_empty() and on == 0 and not is_down:
				problem = await _climb_on(one, other)
			ways.reverse()
		if problem.is_empty():
			problem = await _walk_to(house.middle_of(exit.into), REACH, true)
	if problem.is_empty():
		problem = await _go_through(house, door, door.leads[1] != exit.into, true)
	if problem.is_empty() and exit.has("up"):
		problem = await _walk_to(one.transform * Vector3(exit.up[0], exit.up[1], exit.up[2]))
		if problem.is_empty():
			problem = await _walk_to(step)
	if problem.is_empty() and foot != Vector3.INF:
		problem = await _walk_to(top, AT_TURN)
		if problem.is_empty():
			problem = await _walk_to(foot)
	elif problem.is_empty():
		problem = await _walk_to(step + way * LEAST if plot == null else _before(step, way, exit))
	if problem.is_empty() and plot != null:
		problem = await _pass_gate(plot, false)
	return problem


## From the middle of the room [param from] up each ladder there that one climbs (#585), into the room over it, and back.
func _climb_on(one: TownHouse, from: String) -> String:
	var house := one.house
	var problem := ""
	for stair in house.stairs:
		if stair.from != from or not stair.get("climbs", false):
			continue
		for is_up: bool in [true, false]:
			var ends: Array = [stair.foot, stair.top] if is_up else [stair.top, stair.foot]
			var into: String = stair.to if is_up else stair.from
			if problem.is_empty():
				problem = await _walk_to(house.to_global(ends[0]), AT_LADDER, true)
			if problem.is_empty():
				problem = await OnLadder.go(_player, house, stair, is_up, func() -> String: return "was under the ground" if _walk.falls > 0 else "")
			if problem.is_empty():
				problem = await _walk_to(house.to_global(ends[1]))
			if problem.is_empty():
				problem = await _walk_to(house.middle_of(into), REACH, true)
			if problem.is_empty() and (house.rooms[house.room_at(_player.global_position)].id != into or absf(one.floor_at(_player.global_position) - _player.global_position.y) > 0.15):
				problem = "at %s one should be on the floor of %s" % [_player.global_position, into]
			if problem.is_empty() and is_up:
				problem = await _climb_on(one, into)
	return problem


## Whether its front door is so high over what one comes over that a stair goes up to it.
func _is_high(one: TownHouse, plot: TownPlot) -> bool:
	return plot.stands.has("door") and plot.stands.door.y < one.global_position.y - 1.0


## Where one is clear of the step of a door: nearer to it when something stands there.
func _before(step: Vector3, way: Vector3, exit: Dictionary) -> Vector3:
	var is_free := WayRound.freedom(_player, 0.25, _stands_on, _tall())
	for far: float in [BEFORE_STEP, 1.8, 1.4]:
		var at: Vector3 = step + way * (exit.get("ramp", 0.0) + far)
		if is_free.call(at):
			return at
	return step + way * (exit.get("ramp", 0.0) + BEFORE_STEP)


## Along the streets from where the road comes into the town to the gate of a [param plot], if [param from_road], or else from before that gate; and in. Returns what went wrong.
func _come_in(plot: TownPlot, from_road: bool) -> String:
	var gate := plot.stands.gate
	var ways := _streets_to(plot.town, Vector2(gate.x, gate.z)) if from_road else PackedVector2Array()
	if from_road and ways.is_empty():
		return "no street or walkway goes there"
	var from := ways[0] if from_road else Vector2(gate.x, gate.z)
	Input.action_release(&"move_forward")
	_walk.go_to("%f,%f" % [from.x, from.y], 0.0)
	for frame in 90 if _is_timed else 20:
		await physics_frame
	_times.clear()
	_last = 0
	for i in ways.size():
		var there := Vector3(ways[i].x, 0.0, ways[i].y)
		# On planks beside what stands there, and over a green round it; a street is free.
		var is_open := i > 0 and ways[i].distance_to(ways[i - 1]) > EVERY + MEETS
		var wrong := await _walk_over(ways[i - 1], ways[i]) if is_open else await _walk_out(there) if _player.water != null and _player.water.at(there) != null else await _walk_to(there)
		if not wrong.is_empty():
			return wrong + ", on the street"
	var problem := await _walk_out(gate)
	if not problem.is_empty():
		return problem + ", from the street to the gate"
	if plot.plot == null:
		return "its plot is not there"
	return await _pass_gate(plot, true)


## Goes in or out by the gate of a [param plot], which may have closed by itself, and opens it if it is shut.
func _pass_gate(plot: TownPlot, is_in: bool) -> String:
	var gate := plot.stands.gate
	for found: PlotGate in plot.plot.find_children("*", "HouseDoor", true, false):
		var its := found.threshold()
		# The one that one stands before.
		if Vector2(its.x - gate.x, its.z - gate.z).length() > 4.0:
			continue
		var way := plot.global_basis * found.way
		way *= 1.0 if way.dot(its - gate) > 0.0 == is_in else -1.0
		var problem := await _walk_out(its - way * AT_GATE)
		if problem.is_empty() and not found.is_open:
			problem = await _open(found, way, _player.global_position)
		if problem.is_empty():
			problem = await _walk_to(its + way * AT_GATE)
		if not problem.is_empty():
			return problem + ", at the gate"
	return "" if is_in else await _walk_out(gate)


## The way along the streets of [param town] from the first end of its first street to as near [param at] as they come.
func _streets_to(town: String, at: Vector2) -> PackedVector2Array:
	if not _nets.has(town):
		var net := AStar2D.new()
		var about: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_walk.world.path_join("towns/%s.json" % town)))
		var lines: Array = about.streets.map(func(street: Dictionary) -> Array: return street.line)
		lines.append_array(about.get("bridges", []))
		var streets := lines.size()
		# Over the water one walks on along the planks (#500).
		for plot: TownPlot in _walk.towns.plots:
			if plot.town == town:
				lines.append_array(plot.decks.map(func(deck: PackedVector3Array) -> Array: return Array(deck).map(func(at: Vector3) -> Array: return [at.x, at.z])))
		var on_planks := 0
		for i in lines.size():
			var first := net.get_point_count()
			if i == streets:
				on_planks = first
			var before := -1
			for point: Array in _each_metre(lines[i]):
				var number := net.get_point_count()
				var here := Vector2(point[0], point[1])
				net.add_point(number, here)
				for other in net.get_point_ids():
					var meets := MEETS_ON_PLANKS if i >= streets and other >= on_planks else MEETS
					if other == before or other < first and net.get_point_position(other).distance_to(here) < meets:
						net.connect_points(number, other)
				before = number
		_first_plank[town] = on_planks if lines.size() > streets else net.get_point_count()
		for green: Array in about.get("greens", []):
			_join_over(net, PackedVector2Array(green.map(func(at: Array) -> Vector2: return Vector2(at[0], at[1]))))
		_nets[town] = net
	var net_ := _nets[town]
	var found := net_.get_id_path(0, net_.get_closest_point(at))
	if found.is_empty():
		# Its planks begin somewhere on the shore: by the street as near as one can, and then over the grass.
		for number in range(_first_plank[town], net_.get_point_count()):
			net_.set_point_disabled(number)
		found = net_.get_id_path(0, net_.get_closest_point(at))
		for number in range(_first_plank[town], net_.get_point_count()):
			net_.set_point_disabled(number, false)
	var some := PackedVector2Array()
	for i in found.size():
		var here := net_.get_point_position(found[i])
		var is_by_gap := i > 0 and net_.get_point_position(found[i - 1]).distance_to(here) > MEETS or i < found.size() - 1 and net_.get_point_position(found[i + 1]).distance_to(here) > MEETS
		if i % EVERY == 0 or i == found.size() - 1 or is_by_gap or found[i] >= _first_plank[town]:
			some.append(here)
	return some


## Lets one go on over [param green], which streets come to and none crosses, from each place of a street to each that one sees over it.
static func _join_over(net: AStar2D, green: PackedVector2Array) -> void:
	for round_it: PackedVector2Array in Geometry2D.offset_polygon(green, MEETS):
		var on_it := Array(net.get_point_ids()).filter(func(number: int) -> bool: return Geometry2D.is_point_in_polygon(net.get_point_position(number), round_it))
		for a: int in on_it:
			for b: int in on_it:
				var line := PackedVector2Array([net.get_point_position(a), net.get_point_position(b)])
				if a < b and Geometry2D.clip_polyline_with_polygon(line, round_it).is_empty():
					net.connect_points(a, b)


## The places of [param line], and between those that are farther apart one for each metre.
static func _each_metre(line: Array) -> Array:
	var found := [line[0]]
	for i in range(1, line.size()):
		var a := Vector2(line[i - 1][0], line[i - 1][1])
		var b := Vector2(line[i][0], line[i][1])
		var count := maxi(1, roundi(a.distance_to(b)))
		for k in range(1, count + 1):
			var at := a.lerp(b, float(k) / count)
			found.append([at.x, at.y])
	return found


## What one stands on at [param there]: planks, or the ground. Its y is NAN in the lake: nobody goes to a door through that.
func _stands_on(there: Vector3) -> Vector3:
	var on := GroundHeight.on_ground(_walk.terrain, Vector3(there.x, NAN, there.z))
	var bridges := RootBridges.of(_walk.terrain)
	var planks := bridges.floor_at(on + Vector3.UP * 5.0) if bridges != null else NAN
	if is_finite(planks):
		on.y = maxf(on.y, planks)
	elif _player.water != null and _player.water.at(on) != null and _player.water.at(on).surface > on.y + 0.3:
		on.y = NAN
	return on


## [method WayRound.turns], without what that takes in the times: there it is this tool that thinks, not the game (#505).
func _turns(point: Vector3, looks_round: float, cell: float, steps_over: float, on_floor: Callable) -> Array[Vector3]:
	var before := Time.get_ticks_usec()
	var found := WayRound.turns(_player, point, looks_round, cell, steps_over, on_floor, _tall())
	if _last > 0:
		_last += Time.get_ticks_usec() - before
	return found


## Walks to [param point] out of doors, round what stands between.
func _walk_out(point: Vector3) -> String:
	var is_large := _round != null and _player.global_position.distance_to(point) > LARGE
	for at: Vector3 in _turns(_stands_on(point), ROUND_LARGE if is_large else ROUND_OUTSIDE, 0.4 if is_large else 0.22, 0.25, _stands_on):
		var wrong := await _walk_to(at, AT_TURN)
		if not wrong.is_empty():
			return wrong
	return await _walk_to(point)


## Walks over a green from [param a] to [param b], a piece at a time, round what stands there.
func _walk_over(a: Vector2, b: Vector2) -> String:
	var is_free := WayRound.freedom(_player, 0.25, _stands_on, _tall())
	var parts := ceili(a.distance_to(b) / ACROSS)
	for i in range(1, parts + 1):
		var at := a.lerp(b, float(i) / parts)
		var there := Vector3(at.x, 0.0, at.y)
		if i == parts or is_free.call(there):
			var wrong := await _walk_out(there)
			if not wrong.is_empty():
				return wrong
	return ""


## Where one can come from in a straight line, at most [param far] metres away, or Vector3.INF.
func _start(one: TownHouse, step: Vector3, way: Vector3, far: float) -> Vector3:
	var best := Vector3.INF
	# Aside too: a road seldom comes straight at a door.
	for turned: float in [0.0, 0.25, -0.25, 0.5, -0.5, 0.75, -0.75, 1.0, -1.0]:
		var first := step + way * LEAST * 0.6
		var goes := way.rotated(Vector3.UP, turned)
		var free := 0.0
		while free < far - LEAST and _is_free(first + goes * (free + 0.5)):
			free += 0.5
		if free >= LEAST * 0.4 and (best == Vector3.INF or free > best.distance_to(first) + 5.0):
			best = first + goes * free
	return best


func _is_free(at: Vector3) -> bool:
	return _walk._can_stand(Vector2(at.x, at.z)) and (_walk.farm_things == null or not _walk.farm_things.is_in_the_way(at, BEFORE))


func _go_through(house: House, door: HouseDoor, with_it: bool, goes_round := false) -> String:
	var way := house.global_basis * door.way * (1.0 if with_it else -1.0)
	var problem := await _walk_to(door.threshold() - way * BEFORE, REACH, goes_round)
	if problem.is_empty() and not door.is_open:
		problem = await _open(door, way, _player.global_position)
	return problem if not problem.is_empty() else await _walk_to(door.threshold() + way * BEFORE)


## Opens a door or a gate with the key, looking [param way].
func _open(door: HouseDoor, way: Vector3, at: Vector3) -> String:
	_player.look_toward(way)
	for frame in 8:
		await physics_frame
	if _player.current_interactable == null or _player.current_interactable.get_parent() != door:
		return "the door to %s is not offered at %s" % [door.leads, at]
	var key := InputEventAction.new()
	key.action = &"interact"
	key.pressed = true
	Input.parse_input_event(key)
	for frame in ceili((HouseDoor.SECONDS + 0.2) * Engine.physics_ticks_per_second):
		await physics_frame
	return "" if door.is_open else "the door to %s did not open" % door.leads


## Walks to [param point], straight or, in a house, round what stands between ([param goes_round]).
func _walk_to(point: Vector3, reach := REACH, goes_round := false) -> String:
	if goes_round:
		for at: Vector3 in _turns(point, 4.0, 0.125, 0.4, Callable()):
			var wrong := await _walk_to(at, AT_TURN)
			if not wrong.is_empty():
				return wrong
	var before := _player.global_position.y
	var nearest := INF
	var since := 0
	Input.action_press(&"move_forward")
	var problem := ""
	while problem.is_empty():
		var to := point - _player.global_position
		to.y = 0.0
		if to.length() < reach:
			break
		if to.length() < nearest - 0.05:
			nearest = to.length()
			since = 0
		_player.camera_yaw = lerp_angle(_player.camera_yaw, atan2(-to.x, -to.z), 0.25)
		await physics_frame
		since += 1
		var at := _player.global_position
		if before - at.y > DROP:
			problem = "fell %.2f m at %s" % [before - at.y, at]
		elif _walk.falls > 0:
			problem = "was under the ground at %s" % at
		elif since > 2.0 * Engine.physics_ticks_per_second:
			var against := PackedStringArray()
			for i in _player.get_slide_collision_count():
				var what := _player.get_slide_collision(i).get_collider() as Node
				if what != null and String(_walk.get_path_to(what)) not in against:
					against.append(String(_walk.get_path_to(what)))
			problem = "stuck at %s on the way to %s, against %s" % [at, point, ", ".join(against)]
		before = at.y
	Input.action_release(&"move_forward")
	return problem


func _fail(why: String) -> void:
	printerr("walk_towns.gd: " + why)
	quit(1)
