extends "res://tests/race_track_test.gd"
## What stands in the way on the race track of Goldthorpe (#506), with the real player at a run: each is got over, or round where that is meant to be, and nobody gets stuck at one. Who leaves the course to go round one has no lap.

## How far before each they begin to run, and how far behind it they have to come, in metres.
const RUN_UP := 6.5
const BEHIND := 6.5
## Where one runs over each: in metres from its middle, to the left and to the right.
const LANES := [-2.9, 0.2, 2.9]
## And past it without a jump, in places of its own: x to the right, and y how far before it.
const PAST := {"jump_oak": [Vector2(4.25, 2.0), Vector2(4.25, -2.5)], "jump_barrels": [Vector2(1.45, 3.0), Vector2(1.45, -3.0)]}


func after_each() -> void:
	Input.action_release(&"sprint")
	super()


func test_one_gets_over_each_at_a_run() -> void:
	await _open_track()
	_go_fast(FAST)
	var all := _in_the_way()
	assert_eq(all.keys(), ["jump_brush", "jump_shafts", "jump_oak", "jump_wash", "jump_mound", "jump_barrels", "stone_wall"])
	for id: String in all:
		for lane: float in LANES:
			_begin(all[id], lane)
			# One only lifts one's feet over the shafts, and runs up the bank and down.
			assert_eq(await _race(_places(all[id], [Vector2(lane, -BEHIND)]), id not in ["jump_shafts", "jump_mound"]), "", "over %s, %.1f m from its middle" % [id, lane])
			assert_lt(_jumps, 3, "%s, %.1f m from its middle" % [id, lane])


func test_one_gets_round_what_leaves_room_without_a_jump() -> void:
	await _open_track()
	_go_fast(FAST)
	var all := _in_the_way()
	for id: String in PAST:
		_begin(all[id], 0.0)
		assert_eq(await _race(_places(all[id], PAST[id] + [Vector2(0.0, -BEHIND)]), false), "", "round %s" % id)
	# Through the gate that nobody closes, and between the bales.
	var wall: Dictionary = _plan.edge.filter(func(edge: Dictionary) -> bool: return edge.kind == "stone_wall")[0]
	var gate := (all.stone_wall as Transform3D).affine_inverse() * Vector3(wall.gates[0].at[0], 0, wall.gates[0].at[1])
	_begin(all.stone_wall, 0.0)
	assert_eq(await _race(_places(all.stone_wall, [Vector2(gate.x, gate.z + 2.0), Vector2(gate.x, gate.z - 2.0), Vector2(0.0, -BEHIND)]), false), "", "through the gate")
	var bales: Array = _plan.things.filter(func(one: Dictionary) -> bool: return one.thing == "bales" and one.at[1] < 5.0).map(_frame)
	assert_eq(bales.size(), 3)
	# One passes the first and the last on their left, and the one between them on its right.
	_begin(bales[0], -2.6)
	var past: Array = [_place(bales[0], Vector2(-2.9, 0.0)), _place(bales[1], Vector2(3.3, 0.0)), _place(bales[2], Vector2(-2.5, 0.0)), _place(bales[2], Vector2(-1.5, -BEHIND))]
	assert_eq(await _race(past, false), "", "between the bales")


func test_who_ran_into_one_still_gets_over_it() -> void:
	await _open_track()
	_go_fast(FAST)
	var all := _in_the_way()
	for id: String in ["jump_brush", "jump_oak", "jump_wash", "jump_barrels", "stone_wall"]:
		_begin(all[id], -2.0)
		assert_ne(await _race(_places(all[id], [Vector2(-2.0, -BEHIND)]), false), "", "%s is really in the way" % id)
		assert_eq(await _race(_places(all[id], [Vector2(-2.0, -BEHIND)])), "", "over %s from where they stand" % id)


func test_who_goes_round_one_outside_the_course_has_no_lap() -> void:
	await _open_track()
	var clock: LapClock = _plot.find_children("*", "LapClock", true, false)[0]
	var path := PackedVector2Array([Vector2(-16, 12), Vector2(-4, 15.5)] + COURSE + [Vector2(-16, 12), Vector2(-4, 15.5)])
	assert_true(_counts(clock, path), "the course")
	for id: String in _in_the_way():
		var it: Transform3D = _in_the_way()[id]
		for side: float in [-7.5, 7.5]:
			# Out before it, and back behind it.
			var out := PackedVector2Array()
			var is_past := false
			for at in path:
				var there := it.affine_inverse() * Vector3(at.x, 0, at.y)
				if Vector2(there.x, there.z).length() > 8.0:
					out.append(at)
				elif not is_past:
					is_past = true
					out.append_array(_places(it, [Vector2(side, 7.0), Vector2(side, -7.0)]))
			assert_true(is_past)
			assert_false(_counts(clock, out), "past %s, %.1f m beside it" % [id, side])


## Whether a lap along [param path] is one, for the clock [param clock].
func _counts(clock: LapClock, path: PackedVector2Array) -> bool:
	var run := LapRun.new(clock.start, clock.finish, clock.gates)
	var is_lap := false
	for i in range(1, path.size()):
		for metre in ceili(path[i - 1].distance_to(path[i])):
			is_lap = is_lap or LapRun.FINISHED in run.step(path[i - 1].move_toward(path[i], metre), path[i - 1].move_toward(path[i], metre + 1), 0.15)
	return is_lap


## Where each stands on the plot: its front, +Z, is towards who comes.
func _in_the_way() -> Dictionary:
	var all := {}
	for thing: Dictionary in _plan.things:
		if String(thing.thing).begins_with("jump_"):
			all[thing.thing] = _frame(thing)
	var wall: Array = _plan.edge.filter(func(edge: Dictionary) -> bool: return edge.kind == "stone_wall")[0].line
	var from := Vector2(wall[0][0], wall[0][1])
	var to := Vector2(wall[-1][0], wall[-1][1])
	var middle := (from + to) / 2.0
	var right := Vector3(to.x - from.x, 0, to.y - from.y).normalized()
	all["stone_wall"] = Transform3D(Basis(right, Vector3.UP, right.cross(Vector3.UP)), Vector3(middle.x, 0, middle.y))
	return all


func _frame(thing: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(thing.faces)), Vector3(thing.at[0], 0, thing.at[1]))


func _place(frame: Transform3D, at: Vector2) -> Vector2:
	var there := frame * Vector3(at.x, 0, at.y)
	return Vector2(there.x, there.z)


func _places(frame: Transform3D, all: Array) -> Array:
	return all.map(func(at: Vector2) -> Vector2: return _place(frame, at))


func _begin(frame: Transform3D, lane: float) -> void:
	var at := _plot.to_global(frame * Vector3(lane, 0, RUN_UP))
	at.y = float(_look.ground_at(Vector2(at.x, at.z))) + 0.1
	_put(at)
