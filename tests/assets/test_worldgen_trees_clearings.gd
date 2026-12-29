extends "res://tests/assets/worldgen_trees_test.gd"
## The land round a settlement in a forest (#442; docs/design/world-building.md, "The land round a settlement"), as tools/worldgen/clearings.py has it and build_trees.py grows it. See
## worldgen_trees_test.gd.

## The kinds of trees that people fell, in this wood.
const OLD: Array[String] = ["oak_tall", "birch"]
## From here on, metres past the hamlet, the wood is as it was; and up to here it is worked.
const FAR := 420.0
const GROVE := Vector3(-400, 0, 30)


## The wood of worldgen_trees_test.gd, with hollow trees, one with a name near the hamlet, and the parts that are made for a settlement.
func _with_parts() -> Dictionary:
	var forests := _with_glades()
	forests.grounds["grassland"] = 1.0
	forests.kinds["oak_hollow"] = {"crown": 6.0, "free": 2.8, "size": [0.95, 1.1]}
	var wood: Dictionary = forests.forests.wood
	wood.layers = wood.layers.slice(0, 2)
	wood["hollow"] = {"apart": 45, "becomes": {"oak_tall": ["oak_hollow"]}}
	wood["named"] = [{"id": "old_one", "name": "Old One", "why": "it stands by the hamlet", "kind": "oak_tall", "at": [HAMLET.x - 100.0, HAMLET.y], "size": 1.3}]
	wood.parts.wood.layers.erase("briars")
	wood.parts.wood["hollow"] = {"each": 60, "kinds": {"oak_hollow": 1.0}}
	var grass := {"loose": -1.0, "favours": {"grassland": 9.0, "leaf_wood": -3.0}}
	wood.parts["common"] = {"made": true, "sharp": true, "grazed": true, "layers": {"old": {"share": 0.03, "apart": 2.0}}, "ground": grass}
	wood.parts["felled"] = {"made": true, "sharp": true, "layers": {"young": {"share": 0.4}}, "fallen": {"sawn": 75, "stacks": 6}, "ground": grass}
	return forests


func _clearings() -> Dictionary:
	return {
		"forests": {"wood": {"parts": {"open": "common", "felled": "felled"}, "takes": {"old": [0.0, 1.0]}, "stacks": {"stacks": 2.0}}},
		"stumps": {"oak": "oak_sawn", "birch": "beech_sawn"},
		"settlements": {"hamlet": {"opens": [6, 60], "cuts": 200, "fells": 0.5, "ages": {"felled": 1.0}}},
		"groves": {"grove": {"glade": "lawn", "size": 14, "long": 1.5, "uneven": 2.0}},
	}


## How far it is from the hamlet, past the ground that is kept free for its houses.
func _past(place: Vector2) -> float:
	return place.distance_to(Vector2(HAMLET.x, HAMLET.y)) - HAMLET.z


func _with_a_grove() -> void:
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_scratch("layout.json")))
	layout.settlements.append({"id": "grove", "kind": "grove", "at": [GROVE.x, GROVE.y], "radius": GROVE.z})
	_write("layout.json", layout)


func _by_place(field: TreeField) -> Dictionary:
	var found := {}
	for tree in field.count():
		found[_flat(field.transform_of(tree).origin)] = field.kind_of(tree)
	return found


func _facts() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(_scratch("world/trees/trees.json")))


## Metres from the middle of the hamlet to the first old tree of each of 24 ways.
func _open_ways(places: Dictionary) -> PackedFloat32Array:
	var found := PackedFloat32Array()
	found.resize(24)
	found.fill(400.0)
	for place: Vector2 in places:
		if OLD.has(places[place]):
			var from := place - Vector2(HAMLET.x, HAMLET.y)
			var way := posmod(floori(from.angle() / TAU * 24.0), 24)
			found[way] = minf(found[way], from.length())
	return found


func _spread(values: PackedFloat32Array) -> float:
	var sorted := Array(values)
	sorted.sort()
	return sorted[19] - sorted[4]


func test_the_wood_thins_out_towards_a_settlement_whose_land_is_no_circle() -> void:
	if not _has_world():
		return
	_with_a_grove()
	var built := _build(_with_parts())
	assert_eq(built[0], 0, built[1])
	var before := _by_place(_trees())
	var facts := _facts()
	assert_gt(facts.hollows.size(), 5)
	assert_lt(_spread(_open_ways(before)), 14.0, "without it, the wood stands round the hamlet in a circle")

	_write("clearings.json", _clearings())
	built = _build(_with_parts())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var field := _trees()
	var after := _by_place(field)
	assert_eq(_facts().named, facts.named, "the tree with a name is the same")
	assert_eq(_facts().hollows.map(func(one: Dictionary) -> String: return one.id), facts.hollows.map(func(one: Dictionary) -> String: return one.id), "and so are the hollow ones")
	assert_gt(_spread(_open_ways(after)), 20.0, "with it, it is farther to the wood on one side than on the other")

	# Old trees, by how far from the hamlet: before and after.
	var rings := [[0, 0], [0, 0], [0, 0], [0, 0]]
	var other := 0
	for i in 2:
		var places: Dictionary = [before, after][i]
		for place: Vector2 in places:
			var past := _past(place)
			if OLD.has(places[place]) and past > 0.0 and past < 280.0:
				rings[floori(past / 70.0)][i] += 1
			if past > FAR and place.distance_to(Vector2(GROVE.x, GROVE.y)) > 100.0:
				other += int(before.get(place) != after.get(place))
	gut.p("old trees each 70 m from the hamlet, before and after: %s" % [rings])
	assert_eq(other, 0, "farther away nothing is another")
	var left := rings.map(func(ring: Array) -> float: return ring[1] / maxf(ring[0], 1.0))
	assert_lt(left[0], 0.3)
	assert_lt(left[0], left[1])
	assert_lt(left[1], left[2] + 0.05)
	assert_gt(left[3], 0.85)

	# What people leave: stumps and stacks near the hamlet, and none far away.
	var stumps := 0
	var stacks := 0
	for piece in field.fallen.count():
		var kind := field.fallen.kind_of(piece)
		if kind.ends_with("_sawn") or kind == "cordwood":
			assert_lt(_past(_flat(field.fallen.transform_of(piece).origin)), FAR)
			stumps += int(kind.ends_with("_sawn"))
			stacks += int(kind == "cordwood")
	gut.p("%d stumps and %d stacks" % [stumps, stacks])
	assert_gt(stumps, 50)
	assert_gt(stacks, 2)

	# The game knows the common, and the grove is a glade now.
	var middle := Vector3(HAMLET.x, 0.0, HAMLET.y)
	assert_eq(field.parts.at(middle), "common")
	assert_eq(field.parts.glade_at(Vector3(GROVE.x, 0.0, GROVE.y)), "lawn")
	assert_eq(field.parts.at(Vector3(-400, 0, -400)), "wood")
	var felled := after.keys().filter(func(place: Vector2) -> bool: return field.parts.at(Vector3(place.x, 0, place.y)) == "felled")
	assert_gt(felled.size(), 20, "some of the wood is felled as a whole")
	# The town has nothing of its own, so nothing stands in it, and nowhere in the water nor on the road.
	for place: Vector2 in after:
		assert_false(Geometry2D.is_point_in_polygon(place, PackedVector2Array(TOWN)))
		assert_gt(absf(place.y - ROAD_Z), ROAD_WIDE / 2.0)
		assert_gt(absf(place.y - BROOK_Z), BROOK_WIDE / 2.0)
	assert_eq(_build(_with_parts(), 1)[0], 0)
	assert_eq(_by_place(_trees()), after, "the same settings give the same trees")
	DirAccess.remove_absolute(_scratch("clearings.json"))


func test_settings_that_do_not_fit_are_refused() -> void:
	if not _has_world():
		return
	for wrong: Array in [["settlements", "nowhere", {}, "nowhere"], ["settlements", "hamlet", {"opnes": [1, 2]}, "opnes"], ["groves", "hamlet", {"glade": "bog"}, "bog"],
			["forests", "wood", {"parts": {"open": "square"}, "takes": {}}, "square"], ["forests", "wood", {"takes": {}}, "parts"]]:
		var settings := _clearings()
		settings.groves = {}
		settings[wrong[0]][wrong[1]] = wrong[2]
		_write("clearings.json", settings)
		var built := _build(_with_parts(), 2, ["--only-parts"])
		assert_eq(built[0], 2, wrong[3])
		assert_string_contains(built[1], wrong[3])
		assert_false(built[1].contains("Traceback"), built[1])
	DirAccess.remove_absolute(_scratch("clearings.json"))
