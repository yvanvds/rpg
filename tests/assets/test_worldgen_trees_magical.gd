extends "res://tests/assets/worldgen_trees_test.gd"
## The magical trees of a forest (#455; docs/design/world-building.md, "The magical trees"), as tools/worldgen/build_trees.py puts them in the finished wood, which stays as it is. See worldgen_trees_test.gd.

const TREES := "world/trees/trees.bin"


## The wood with glades and dead wood, in which some old oaks are striderwoods, gatetrees stand over the ways into the glades, and dewlights by the brook.
func _with_magical(has := true) -> Dictionary:
	var forests := _with_glades()
	var wood: Dictionary = forests.forests.wood
	wood.parts.wood["fallen"] = {"stumps": 10, "stones": 10, "old_logs": 6}
	forests.kinds.merge({"striderwood": {"crown": 7.0, "free": 2.2, "size": [0.95, 1.05]}, "gatetree": {"crown": 6.0, "free": 3.0, "size": [0.95, 1.05]}, "dewlight": {"crown": 2.4, "free": 0.8, "size": [0.9, 1.1]}})
	if not has:
		return forests
	wood["magical"] = {
		"striderwoods": {"kinds": {"striderwood": 1.0}, "groups": 6, "apart": 80, "count": [1, 2], "within": 30, "steepest": 12, "one_way": true, "becomes": ["oak_tall"]},
		"gatetrees": {"kinds": {"gatetree": 1.0}, "groups": 6, "apart": 60, "over_ways": [1.5, 9.0],
				"stones": {"kinds": {"boulder_e": 1.0}, "size": [0.5, 0.9], "step": [2.0, 3.0], "off": [1.7, 2.2], "run": [12, 7]}},
		"dewlights": {"kinds": {"dewlight": 1.0}, "groups": 8, "apart": 50, "count": [2, 4], "within": 9, "likes": {"by_water": 8.0}},
	}
	wood["named"] = [{"id": "old_strider", "name": "The Old Strider", "why": "To test it.", "kind": "striderwood", "at": [-200, 60], "size": 1.05},
			{"id": "old_gate", "name": "The Old Gate", "why": "To test it.", "kind": "gatetree", "at": [-60, -250], "size": 1.05}]
	return forests


func test_they_come_last_of_all_and_nothing_moves_for_them() -> void:
	if not _has_world():
		return
	var built := _build(_with_magical(false))
	assert_eq(built[0], 0, built[1])
	var field := _trees()
	var before := {}
	for tree in field.count():
		before[_flat(field.transform_of(tree).origin)] = [field.kind_of(tree), field.transform_of(tree)]
	var lay := {}
	for piece in field.fallen.count():
		lay[field.fallen.transform_of(piece)] = field.fallen.kind_of(piece)

	built = _build(_with_magical())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	field = _trees()
	var found := {"striderwood": [], "gatetree": [], "dewlight": []}
	var wrong := PackedStringArray()
	var stay := 0
	for tree in field.count():
		var stands := field.transform_of(tree)
		var kind := field.kind_of(tree)
		var was: Array = before.get(_flat(stands.origin), ["none", null])
		if found.has(kind):
			found[kind].append(stands)
			wrong.append_array([] if was[0] == ("oak_tall" if kind == "striderwood" else "none") else ["%s was %s" % [kind, was[0]]])
		else:
			stay += 1
			wrong.append_array([] if was == [kind, stands] else ["%s at %s was %s" % [kind, stands.origin, was]])
	assert_eq(wrong.slice(0, 4), PackedStringArray(), "the rest of the wood is as it was")
	assert_eq(stay + found.striderwood.size(), before.size(), "none is gone")
	var stones: Array[Transform3D] = []
	for piece in field.fallen.count():
		if not lay.erase(field.fallen.transform_of(piece)):
			assert_eq(field.fallen.kind_of(piece), "boulder_e")
			stones.append(field.fallen.transform_of(piece))
	assert_eq(lay.size(), 0, "what lay there still does")
	assert_between(found.striderwood.size(), 5, 13)
	assert_between(found.gatetree.size(), 4, 7)
	assert_between(found.dewlight.size(), 12, 32)
	_check_the_ways_through(field, found.gatetree, stones)
	_check_where_they_stand(field, found)

	var once := FileAccess.get_file_as_bytes(_scratch(TREES))
	assert_eq(_build(_with_magical(), 1)[0], 0)
	assert_true(FileAccess.get_file_as_bytes(_scratch(TREES)) == once, "the same data gives the same")


## Nothing stands or lies in the way through a gate, seven metres to both sides, and its stones lie in rows beside that.
func _check_the_ways_through(field: TreeField, gates: Array, stones: Array[Transform3D]) -> void:
	assert_gt(stones.size(), 3 * gates.size())
	for gate: Transform3D in gates:
		var at := _flat(gate.origin)
		var way := _flat(gate.basis.z).normalized()
		for tree in field.near(gate.origin, 9.0):
			var stands := field.transform_of(tree).origin
			if stands != gate.origin:
				assert_gt(Geometry2D.get_closest_point_to_segment(_flat(stands), at - way * 7.0, at + way * 7.0).distance_to(_flat(stands)), 1.2, "%s before the gate at %s" % [field.kind_of(tree), at])
	for stone in stones:
		var beside := gates.any(func(gate: Transform3D) -> bool:
			var off := _flat(stone.origin - gate.origin)
			var side := absf(off.dot(_flat(gate.basis.x).normalized()))
			return off.length() < 13.0 and side > 1.6 and side < 2.3)
		assert_true(beside, "%s lies beside the way" % stone.origin)


func _check_where_they_stand(field: TreeField, found: Dictionary) -> void:
	var places: Array = (found.striderwood + found.gatetree + found.dewlight).map(func(stands: Transform3D) -> Vector3: return stands.origin)
	_check_nothing_is_in_the_way(Array(places, TYPE_VECTOR3, &"", null), -1)
	for stands: Transform3D in found.striderwood:
		assert_gt(minf(absf(stands.origin.z - BROOK_Z) - BROOK_WIDE / 2.0, absf(stands.origin.z - ROAD_Z) - ROAD_WIDE / 2.0), 5.3, "its feet are not in the brook or on the road")
	var by_brook := 0
	for stands: Transform3D in found.dewlight:
		by_brook += int(minf(absf(stands.origin.z - BROOK_Z), absf(stands.origin.z - RIVER_Z)) < 25.0)
	assert_gt(by_brook, found.dewlight.size() / 2, "dewlights like the water")
	# Two that are near each other are going the same way.
	for one: Transform3D in found.striderwood:
		for other: Transform3D in found.striderwood:
			if one.origin.distance_to(other.origin) < 31.0:
				assert_lt(absf(one.basis.z.signed_angle_to(other.basis.z, Vector3.UP)), 0.55)
	var named: Array = JSON.parse_string(FileAccess.get_file_as_string(_scratch("world/trees/trees.json"))).named
	assert_eq(named.map(func(one: Dictionary) -> String: return one.id), ["old_strider", "old_gate"])
	for one: Dictionary in named:
		assert_true(found[one.kind].any(func(stands: Transform3D) -> bool: return _flat(stands.origin).distance_to(Vector2(one.x, one.z)) < 0.1), "%s stands there" % one.id)
		assert_between(Vector2(one.from[0], one.from[1]).distance_to(Vector2(one.x, one.z)), 9.0, 22.5, "one can stand before it")


func test_what_is_wrong_with_them_is_said() -> void:
	if not _has_world():
		return
	for wrong: Array in [["over_ways", {}, "ways into the glades"], ["steep", 9, "steep"], ["likes", {"moon": 1.0}, "moon"]]:
		var forests := _with_magical()
		forests.forests.wood.magical.gatetrees[wrong[0]] = wrong[1]
		if wrong[0] == "over_ways":
			forests.forests.wood.magical.gatetrees.over_ways = [1.0, 2.0]
			forests.forests.wood.glades.erase("ways_in")
		var built := _build(forests)
		assert_ne(built[0], 0)
		assert_string_contains(built[1], wrong[2])


## Small groups of which none is smaller than it has to be, and one of them round a tree of another kind that has a name (#456).
func test_a_group_can_be_whole_and_stand_round_one_with_a_name() -> void:
	if not _has_world():
		return
	var forests := _with_magical()
	forests.kinds.merge({"twistwood": {"crown": 1.6, "free": 0.8, "size": [0.95, 1.05]}, "twistwood_contrary": {"crown": 1.6, "free": 0.8, "size": [1.0, 1.0]}})
	forests.forests.wood.magical = {"twisted": {"kinds": {"twistwood": 1.0}, "groups": 9, "apart": 70, "count": [3, 6], "within": 12, "whole": true, "round": "contrary"}}
	forests.forests.wood.named = [{"id": "contrary", "name": "The Contrary One", "why": "To test it.", "kind": "twistwood_contrary", "at": [-150, 60], "here": true}]
	var built := _build(forests)
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var field := _trees()
	var places: Array[Vector3] = []
	var contrary := Vector3.INF
	for tree in field.count():
		if field.kind_of(tree) == "twistwood":
			places.append(field.transform_of(tree).origin)
		elif field.kind_of(tree) == "twistwood_contrary":
			assert_eq(contrary, Vector3.INF, "there is one")
			contrary = field.transform_of(tree).origin
	assert_gt(places.size(), 12)
	_check_nothing_is_in_the_way(places, -1)
	assert_between(places.filter(func(at: Vector3) -> bool: return at.distance_to(contrary) < 13.0).size(), 2, 5, "round the other one")
	for place in places:
		var near := places.filter(func(at: Vector3) -> bool: return at.distance_to(place) < 25.0).size()
		assert_between(near + int(contrary.distance_to(place) < 25.0), 3, 6, "none stands alone")

	forests.forests.wood.magical.twisted["round"] = "nobody"
	assert_string_contains(_build(forests)[1], "stand round nobody")
