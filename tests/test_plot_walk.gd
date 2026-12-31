extends "res://tests/house_test.gd"
## End-to-end: the real player walks through what lies round a house (#495; docs/design/plots.md), on land that slopes: in by the gate, which is opened with the key, to the front door, and then to every place that the plot
## names: its yard, its garden, the back; and out again. Nothing holds the player on the way, the camera is never in a hedge or a wall, and a gate that closes by itself does. That is the Lightbournes'.
##
## After a change to the plots, all of them are walked through by hand, with RPG_WALK_PLOTS=all, or some by their ids with a comma between.

const PlotBuilder := preload("res://tools/plots/plot_builder.gd")
## Before and after a gate.
const FROM_GATE := 1.3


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
			is_in = false
			if place == "gate" and not problem.is_empty():
				return "%s: %s" % [place, problem]
			continue
		# In a garden that is fenced off, by its own gate.
		for gate in gates:
			if problem.is_empty() and not gate.is_open and gate.threshold().distance_to(_house.to_global(plot.stands[place])) < 4.0 and gate.threshold().distance_to(_house.to_global(plot.stands.gate)) > 4.0:
				problem = await _go_through(gate, (plot.stands[place] as Vector3).direction_to(_house.to_local(gate.threshold())).dot(gate.way) < 0.0)
		if problem.is_empty():
			problem = await _walk_to(_house.to_global(plot.stands[place]))
		if not problem.is_empty():
			return "%s: %s" % [place, problem]
		for gate in gates:
			if gate.closes_after > 0.0 and gate.is_open and gate.threshold().distance_to(_player.global_position) > 3.0:
				await wait_seconds(gate.closes_after + HouseDoor.SECONDS + 0.4)
				if gate.is_open:
					return "the gate at %s stays open" % gate.threshold()
	return ""


func _on_floor(at: Vector3) -> Vector3:
	var here := _house.to_local(at)
	return Vector3(at.x, _house.to_global(Vector3(0, _look.ground_at(Vector2(here.x, here.z)), 0)).y, at.z)
