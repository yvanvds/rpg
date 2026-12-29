extends "res://tests/assets/worldgen_trees_test.gd"
## The forsaken places of a forest, where palewoods stand (#454; docs/design/world-building.md, "The forsaken places"), as tools/worldgen/forsaken.py lays them out and build_trees.py grows the wood round
## them. See worldgen_trees_test.gd.

const PALE: Array[String] = ["palewood", "palewood_low", "palewood_tall"]
## From here on, metres from the outline of a place, the wood is as it was; and up to here no birch stands. The outline has bays of some metres, which this doesn't know.
const FAR := 70.0
const NO_BIRCH := 14.0
const NAMED := Vector2(-100, -420)


## The wood with glades, hollow trees, dead wood and rowans, in two parts, one with many birches, and a tree with a name.
func _wood() -> Dictionary:
	var forests := _with_glades()
	for kind: String in PALE + ["oak_withered"]:
		forests.kinds[kind] = {"crown": 2.5, "free": 1.4, "size": [0.9, 1.2]}
	forests.kinds["oak_hollow"] = {"crown": 6.0, "free": 2.8, "size": [0.95, 1.1]}
	forests.kinds["rowan"] = {"crown": 3.0, "free": 1.5, "size": [0.9, 1.1]}
	var wood: Dictionary = forests.forests.wood
	wood["hollow"] = {"apart": 45, "becomes": {"oak_tall": ["oak_hollow"]}}
	wood["rare"] = {"rowans": {"kinds": {"rowan": 1.0}, "groups": 8, "apart": 60}}
	wood["named"] = [{"id": "old_one", "name": "Old One", "why": "To test it.", "kind": "palewood", "at": [NAMED.x, NAMED.y], "size": 1.3}]
	wood.parts.wood["hollow"] = {"each": 30, "kinds": {"oak_hollow": 1.0}}
	wood.parts.wood["fallen"] = {"old_logs": 12, "stones": 6}
	wood.parts["birches"] = {"share": 0.5, "layers": {"old": {"kinds": {"birch": 6.0, "oak_tall": 1.0}}, "young": {}}, "glades": {"lawn": 5}}
	return forests


func _with_places() -> Dictionary:
	var forests := _wood()
	var wood: Dictionary = forests.forests.wood
	wood.glades.kinds["forsaken"] = {"size": [10, 14], "around": 15, "rim": {"old": {"apart": 1.3, "kinds": {"oak_withered": 1.0}}, "young": {"share": 0.3}, "briars": {"share": 0.05}},
			"fallen": {"pale_limbs": 2, "pale_splinters": 2}, "ground": {"damp": -0.6, "favours": {"earth": 8.0, "leaf_wood": 3.0}}}
	wood["forsaken"] = {"glade": "forsaken", "groups": 4, "apart": 120, "kinds": {"palewood": 1.0, "palewood_low": 1.0}, "tall": "palewood_tall", "count": [3, 5], "hides": ["birch"],
			"takes": {"old": [0.0, 1.1], "young": [0.0, 1.0], "briars": [0.0, 0.8]}, "named": {"old_one": {"size": 13, "count": [1, 1]}}}
	return forests


func _facts() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(_scratch("world/trees/trees.json")))


func _by_place(field: TreeField) -> Dictionary:
	var found := {}
	for tree in field.count():
		found[_flat(field.transform_of(tree).origin)] = field.kind_of(tree)
	return found


## Metres from the middle of the nearest of the [param places] to [param at], less how large that is.
func _outside(places: Array, at: Vector2) -> float:
	return places.reduce(func(least: float, place: Dictionary) -> float: return minf(least, at.distance_to(Vector2(place.x, place.z)) - place.size), INF)


func test_dead_trees_stand_in_an_open_place_of_their_own() -> void:
	if not _has_world():
		return
	var built := _build(_wood())
	assert_eq(built[0], 0, built[1])
	var before := _by_place(_trees())
	var facts := _facts()
	assert_gt(facts.hollows.size(), 5)

	built = _build(_with_places())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var field := _trees()
	var after := _by_place(field)
	var places: Array = _facts().glades.filter(func(glade: Dictionary) -> bool: return glade.kind == "forsaken")
	assert_eq(places.size(), 5, "four, and the one of the tree with a name")
	assert_eq(_facts().named.map(func(one: Dictionary) -> Array: return [one.id, one.x, one.z]), facts.named.map(func(one: Dictionary) -> Array: return [one.id, one.x, one.z]), "that tree stands where it did")
	assert_lt(_outside(places, Vector2(facts.named[0].x, facts.named[0].z)), -5.0, "in a place of its own")
	assert_eq(_facts().hollows.map(func(one: Dictionary) -> String: return one.id), facts.hollows.map(func(one: Dictionary) -> String: return one.id), "the same trees are hollow")
	assert_eq(_facts().glades.size(), facts.glades.size() + places.size(), "the other glades are there still")

	var changed := 0
	var tall := 0
	var in_glade := 0
	var old := Vector2i.ZERO
	for i in 2:
		var trees: Dictionary = [before, after][i]
		for at: Vector2 in trees:
			var outside := _outside(places, at)
			var kind: String = trees[at]
			if outside > FAR:
				changed += int(before.get(at) != after.get(at))
			if kind in ["oak_tall", "birch"] and outside < 15.0:
				old[i] += 1
			if i == 0:
				continue
			if kind in PALE:
				tall += int(kind == "palewood_tall")
				assert_lt(outside, 6.0, "%s at %s" % [kind, at])
				in_glade += int(field.parts.glade_at(Vector3(at.x, 0, at.y)) == "forsaken")
			elif outside < -8.0:
				fail_test("%s stands in a place, at %s" % [kind, at])
			if kind == "birch":
				assert_gt(outside, NO_BIRCH, "no birch is near")
	assert_eq(changed, 0, "farther away nothing is another")
	assert_eq(before.values().filter(func(kind: String) -> bool: return kind == "rowan"), after.values().filter(func(kind: String) -> bool: return kind == "rowan"), "no rowan is gone")
	assert_gt(in_glade, 8, "the game has their places among the glades")
	assert_eq(tall, 4, "each has one tall one, but that of the tree with a name")
	for place: Dictionary in places:
		var pale := after.keys().filter(func(at: Vector2) -> bool: return after[at] in PALE and at.distance_to(Vector2(place.x, place.z)) < 3.0 * place.size)
		assert_between(pale.size(), 2, 6)
	gut.p("old trees in and near the places, before and after: %s" % old)
	assert_lt(old.y, old.x / 3, "the wood keeps away")

	var splinters := 0
	for piece in field.fallen.count():
		var kind := field.fallen.kind_of(piece)
		if kind.begins_with("pale_"):
			splinters += 1
			assert_lt(_outside(places, _flat(field.fallen.transform_of(piece).origin)), 6.0, "%s lies in a place, or right by it" % kind)
		elif not kind.begins_with("boulder"):
			assert_ne(field.parts.glade_at(field.fallen.transform_of(piece).origin), "forsaken", "%s is gone" % kind)
	assert_gt(splinters, 8)
	_check_nothing_is_in_the_way(_places(field))
	var painted: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_scratch("world/parts/glades.json")))
	assert_eq(painted.glades.filter(func(glade: Dictionary) -> bool: return glade.kind == "forsaken").size(), 5, "the ground gets them too")

	assert_eq(_build(_with_places(), 1)[0], 0)
	assert_eq(_by_place(_trees()), after, "the same settings give the same trees")


func test_settings_that_do_not_fit_are_refused() -> void:
	if not _has_world():
		return
	for wrong: Array in [["glade", "bog", "bog"], ["tall", "palewood_high", "palewood_high"], ["named", {"nobody": {"size": 9}}, "nobody"], ["takes", {"moss": [0, 1]}, "moss"], ["grups", 3, "grups"]]:
		var forests := _with_places()
		forests.forests.wood.forsaken[wrong[0]] = wrong[1]
		var built := _build(forests, 2, ["--only-parts"])
		assert_eq(built[0], 2, wrong[2])
		assert_string_contains(built[1], wrong[2])
		assert_false(built[1].contains("Traceback"), built[1])
