extends "res://tests/house_test.gd"
## End-to-end: the real player walks through what lies round a house (#495; docs/design/plots.md), on land that slopes: in by the gate, which is opened with the key, to the front door, and then to every place that the plot
## names: its yard, its garden, the back; and out again. Over a lake they keep to the planks, and go to a deck behind the house by its doors (#561). Nothing holds the player on the way, the camera is never in a hedge or a wall, and a gate that closes by itself does. That is the Lightbournes'.
##
## After a change to the plots, all of them are walked through by hand, with RPG_WALK_PLOTS=all, or some by their ids with a comma between.

const PlotBuilder := preload("res://tools/plots/plot_builder.gd")
## Before and after a gate.
const FROM_GATE := 1.3
## On a deck one keeps so far from its edge.
const ON_PLANKS := 0.05


## The plots that are walked round here, by their ids with a comma between. A test that is run beside this one has others.
func plots() -> String:
	return "lightbourne"


func test_one_walks_in_by_the_gate_to_every_place_of_a_plot_and_out_again() -> void:
	var asked := OS.get_environment("RPG_WALK_PLOTS")
	var ids := (asked if not asked.is_empty() else plots()).split(",")
	if asked == "all":
		ids = PlotBuilder.all_of()
	for id in ids:
		for slope: int in [4] if asked.is_empty() else [0, 5]:
			await _open("--house %s --plot %s --body tallest_elf --hour 15 --at gate --slope %d" % [id, id, slope])
			assert_eq(await _walk_round(), "", "%s on a slope of %d degrees" % [id, slope])
			_go_fast(1)
			if is_instance_valid(_look):
				_look.free()


func _walk_round() -> String:
	_go_fast(FAST)
	_looks_round = 14.0
	_by = 0.22
	_steps_over = 0.25
	if _look.has_lake():
		# Between a stack of beams and the edge of a deck there is hardly room for one.
		_by = 0.125
		# And where a deck comes down to the land it is as steep as a roof.
		_steps_over = 0.3
	var plot: Plot = _look.plots[_house]
	assert_gt(plot.stands.size(), 3)
	var gates: Array[PlotGate] = []
	gates.assign(plot.find_children("*", "HouseDoor", true, false))
	var problem := ""
	var is_in := true
	# In by the first gate, where one begins, round, and out by it.
	for place: String in Array(plot.stands.keys()) + ["gate"]:
		if place == "gate":
			var shut := gates.filter(func(gate: PlotGate) -> bool: return gate.threshold().distance_to(_house.to_global(plot.stands.gate)) < 4.0)
			if not shut.is_empty():
				if not is_in:
					problem = await _walk_to(shut[0].threshold() + _house.global_basis * shut[0].way * FROM_GATE)
				if problem.is_empty():
					problem = await _go_through(shut[0], is_in)
			elif not is_in:
				problem = await _walk_to_place(_house.to_global(plot.stands.gate))
			is_in = false
			if place == "gate" and not problem.is_empty():
				return "%s: %s" % [place, problem]
			continue
		# In a garden that is fenced off, by its own gate.
		for gate in gates:
			if problem.is_empty() and not gate.is_open and gate.threshold().distance_to(_house.to_global(plot.stands[place])) < 4.0 and gate.threshold().distance_to(_house.to_global(plot.stands.gate)) > 4.0:
				problem = await _go_through(gate, (plot.stands[place] as Vector3).direction_to(_house.to_local(gate.threshold())).dot(gate.way) < 0.0)
		if problem.is_empty():
			problem = await _walk_to_place(_house.to_global(plot.stands[place]))
		if not problem.is_empty():
			return "%s: %s" % [place, problem]
		for gate in gates:
			if gate.closes_after > 0.0 and gate.is_open and gate.threshold().distance_to(_player.global_position) > 3.0:
				await wait_seconds(gate.closes_after + HouseDoor.SECONDS + 0.4)
				if gate.is_open:
					return "the gate at %s stays open" % gate.threshold()
	return ""


## Walks to [param point], and through the house when there is water on every other way.
func _walk_to_place(point: Vector3) -> String:
	if not _is_cut_off(point):
		return await _walk_to(point)
	var outside := _house.doors().filter(func(door: HouseDoor) -> bool: return "" in door.leads and door.position.y < UPSTAIRS)
	var nearest := func(at: Vector3) -> HouseDoor:
		return outside.reduce(func(best: HouseDoor, door: HouseDoor) -> HouseDoor: return door if door.threshold().distance_to(at) < best.threshold().distance_to(at) else best)
	var door_in: HouseDoor = nearest.call(_player.global_position)
	var door_out: HouseDoor = nearest.call(point)
	if door_in == door_out:
		return "there is water on the way to %s, and no way through the house" % point
	# Between the planks and the step of a door there can be a gap that one only steps over: there one goes straight.
	var planks_in := _planks_before(door_in)
	var problem := await _walk_to(planks_in)
	if not problem.is_empty():
		return problem + ", to the door"
	var out_of_doors := [_looks_round, _by, _steps_over]
	_looks_round = 4.0
	_by = 0.125
	_steps_over = 0.4
	var rooms: Array = [door_in, door_out].map(func(door: HouseDoor) -> String: return door.leads[0] + door.leads[1])
	problem = await _go_through(door_in, door_in.leads[0] == "")
	if problem.is_empty():
		problem = await _go_to(rooms[0], rooms[1], {})
	if problem.is_empty():
		problem = await _go_through(door_out, door_out.leads[1] == "")
	_looks_round = out_of_doors[0]
	_by = out_of_doors[1]
	_steps_over = out_of_doors[2]
	if problem.is_empty():
		problem = await _walk_to(_planks_before(door_out), REACH, false)
	return problem + ", through the house" if not problem.is_empty() else await _walk_to(point)


## Where one is clear of [param door] on the planks before it, or on the ground.
func _planks_before(door: HouseDoor) -> Vector3:
	var way := _house.global_basis * door.way * (-1.0 if door.leads[0] == "" else 1.0)
	var at := door.threshold() + way * BEFORE
	while door.threshold().distance_to(at) < 3.0:
		var here := _house.to_local(at)
		if not is_nan(_look.stands_at(Vector2(here.x, here.z), 0.3)):
			break
		at += way * 0.1
	return at


## Whether no way was found to [param point], straight or round what stands between. Only water does that: elsewhere one goes there and sticks, which says more.
func _is_cut_off(point: Vector3) -> bool:
	if not _look.has_lake():
		return false
	var is_free := WayRound.freedom(_player, _steps_over, _on_floor, _tall)
	# Or as near as the walk has to come: something may stand beside the place itself.
	return [point, point.move_toward(_player.global_position, REACH)].all(func(at: Vector3) -> bool:
		return not WayRound.is_clear(is_free, _player.global_position, at) and WayRound.turns(_player, at, _looks_round, _by, _steps_over, _on_floor, _tall).is_empty())


## On the planks or the ground, in the house on its own floor, and before a door on its step.
func _on_floor(at: Vector3) -> Vector3:
	if _house.room_at(at) >= 0:
		return at
	var here := _house.to_local(at)
	var high: float = _look.stands_at(Vector2(here.x, here.z), ON_PLANKS)
	if is_nan(high):
		var level := _house.global_position.y
		var hit := _player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x, level + 0.5, at.z), Vector3(at.x, level - 0.3, at.z), 1, [_player.get_rid()]))
		return Vector3(at.x, NAN if hit.is_empty() or _look.plots[_house].is_ancestor_of(hit.collider) else hit.position.y, at.z)
	return Vector3(at.x, _house.to_global(Vector3(0, high, 0)).y, at.z)
