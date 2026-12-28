extends "res://tests/assets/worldgen_trees_test.gd"
## The trees of the forests (#408; docs/design/world-building.md, "The trees"): tools/worldgen/build_trees.py gives the same trees each time, places none on a road, in water, in a
## settlement, at the mouth of a cave or on a steep wall, gives some of them ivy, and plants a coppice in rows (#410). See worldgen_trees_test.gd for the ground they stand on.


func test_the_same_seed_gives_the_same_trees_and_none_stands_in_the_way() -> void:
	if not _has_world():
		return
	var built := _build(_forests())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var once := FileAccess.get_file_as_bytes(_scratch("world/trees/trees.bin"))
	var field := _trees()
	var places := _places(field)
	assert_gt(places.size(), 4000, "a wood")
	_check_nothing_is_in_the_way(places)
	_check_they_stand_on_the_ground(field, places)
	_check_they_look_grown(field, places)

	assert_eq(_build(_forests(), 1)[0], 0)
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/trees/trees.bin")) == once, "the same trees again, however many parts at once")

	# A part of it has the trees that the whole has there.
	var part := _forests()
	part.forests.wood["only"] = [[-200, -300], [100, -300], [100, 0], [-200, 0]]
	assert_eq(_build(part)[0], 0)
	var some := _places(_trees())
	assert_between(some.size(), 1000, places.size() / 2)
	# Places are written to the centimetre, so not right at its edge.
	var inside := func(at: Vector3) -> bool: return at.x > -199 and at.x < 99 and at.z > -299 and at.z < -1
	var before := places.filter(inside)
	var now := some.filter(inside)
	before.sort()
	now.sort()
	assert_true(now == before, "the same ones as before, %d and %d" % [now.size(), before.size()])

	var other := _forests()
	other.forests.wood.seed = 6
	assert_eq(_build(other)[0], 0)
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/trees/trees.bin")) != once, "another seed gives others")


func _check_they_stand_on_the_ground(field: TreeField, places: Array[Vector3]) -> void:
	var highest := -INF
	var lowest := INF
	for place in places:
		# As in MAKE, away from the lake and the foot and the top of the wall, where the ground of 2 m is less sharp.
		if _flat(place).distance_to(Vector2(LAKE.x, LAKE.y)) > LAKE.z + 4.0 and (place.x < WALL.x - 4.0 or place.x > WALL.y + 4.0):
			var up := place.y - (100.0 if place.x < WALL.x else 150.0)
			highest = maxf(highest, up)
			lowest = minf(lowest, up)
	assert_between(highest, -0.05, 0.05, "none floats")
	assert_gt(lowest, -0.3, "and none is buried")


func _check_they_look_grown(field: TreeField, places: Array[Vector3]) -> void:
	var birches := Vector2i.ZERO
	var all := Vector2i.ZERO
	var tight := 0
	for tree in places.size():
		var kind := field.kind_of(tree)
		if places[tree].x > WOOD_X - 45.0:
			all.x += 1
			birches.x += int(kind == "birch")
		elif places[tree].x < WALL.x - 60.0:
			all.y += 1
			birches.y += int(kind == "birch")
		if tree % 20 == 0:
			tight += field.near(places[tree], 1.2).size() - 1
	assert_gt(all.x, 100)
	assert_gt(float(birches.x) / all.x, 1.5 * birches.y / all.y, "birches at the edge: %s of %s, edge and inside" % [birches, all])
	assert_eq(tight, 0, "one can walk between any two")


## Ivy (#409) makes another kind of a tree, and moves none.
func test_some_trees_have_ivy_where_they_stood_without() -> void:
	if not _has_world():
		return
	assert_eq(_build(_forests())[0], 0)
	var without := _trees()
	var before := _places(without)
	var forests := _forests()
	forests.forests.wood["ivy"] = {"on": {"oak_tall": "oak_tall_ivy"}, "share": 0.8, "groups": [60, 0.4, 0.05]}
	var built := _build(forests)
	assert_eq(built[0], 0, built[1])
	var field := _trees()
	var after := _places(field)
	var counts := {}
	for tree in field.count():
		counts[field.kind_of(tree)] = counts.get(field.kind_of(tree), 0) + 1
	before.sort()
	after.sort()
	assert_true(before == after, "all stand where they did")
	assert_gt(counts.get("oak_tall_ivy", 0), 50, "%s" % counts)
	assert_gt(counts.get("oak_tall", 0), 50, "but not all oaks have it")


## Mountain firs thin out up to the tree line, a grove grows in a settlement that is one, a tree with a name stands where it is put in a glade, and a
## kind can have a colour of its own (#411). Down here the ground is at 100 m, and beyond the wall at 150.
func test_a_wood_ends_at_its_heights_and_a_grove_grows_where_nothing_else_may() -> void:
	if not _has_world():
		return
	var forests := _with_glades()
	forests.kinds["birch"]["family"] = "larch"
	var wood: Dictionary = forests.forests.wood
	wood.palette = "northfirs"
	wood["grows_in"] = ["hamlet"]
	wood["named"] = [{"id": "old_tom", "name": "Old Tom", "why": "To test it.", "kind": "oak_tall", "at": [HAND.x + 2.0, HAND.y], "size": 1.4, "here": true}]
	wood["heights"] = [-400, -390, 190, 260]
	var built := _build(forests)
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var field := _trees()
	var in_hamlet := 0
	var in_town := 0
	var toms: Array[Vector3] = []
	var wrong_colour := 0
	for tree in field.count():
		var stands := field.transform_of(tree)
		in_hamlet += int(_flat(stands.origin).distance_to(Vector2(HAMLET.x, HAMLET.y)) < HAMLET.z - 4.0)
		in_town += int(Geometry2D.is_point_in_polygon(_flat(stands.origin), PackedVector2Array(TOWN)))
		if _flat(stands.origin).distance_to(Vector2(HAND.x + 2.0, HAND.y)) < 0.1:
			toms.append(stands.origin)
		# The larches of the Northfirs are golden, the rest is green or ice blue.
		if field.kind_of(tree) in ["birch", "oak_tall"]:
			var red: float = field._trees[tree * TreeField.NUMBERS + 8]
			wrong_colour += int((red > field._trees[tree * TreeField.NUMBERS + 9]) != (field.kind_of(tree) == "birch"))
	assert_gt(in_hamlet, 20, "the wood grows in the one it names")
	assert_eq(in_town, 0, "and in no other")
	assert_eq(toms.size(), 1, "it stands in the glade, where it was put")
	assert_eq(wrong_colour, 0, "each has the colours of its family")

	# What stood on the high ground is gone when the wood ends below it.
	var high := func(place: Vector3) -> bool: return place.x > WALL.y + 5.0
	var before := _places(field).filter(high).size()
	assert_gt(before, 200)
	wood["heights"] = [-400, -390, 30, 110]
	built = _build(forests)
	assert_eq(built[0], 0, built[1])
	var after := _places(_trees())
	assert_lt(after.filter(high).size(), before / 50, "hardly one above the tree line, by the noise in it")
	assert_gt(after.size(), 500, "and a wood below it")
	wood["grows_in"] = ["atlantis"]
	built = _build(forests)
	assert_eq(built[0], 2)
	assert_string_contains(built[1], "wood grows in atlantis, which is no settlement")
	wood["grows_in"] = []
	wood["heights"] = [0, 60, 40, 100]
	built = _build(forests)
	assert_eq(built[0], 2)
	assert_string_contains(built[1], "the heights of wood have to be four")


## A small wood that is not in the layout, in open land (#410): its rows, and the ground below it.
func test_a_coppice_is_planted_in_rows_in_open_land() -> void:
	if not _has_world() or not _make("open", -330.0):
		return
	var forests := _forests()
	forests.kinds["stool_grown"] = {"crown": 1.9, "free": 0.7, "size": [0.9, 1.1], "family": "grown"}
	forests.kinds["stool_cut"] = {"crown": 1.2, "free": 0.6, "size": [0.9, 1.1], "family": "cut"}
	var outline := [[60, -60], [400, -60], [400, 90], [60, 90]]
	forests.forests["coppice"] = {"palette": "brookwood", "seed": 8, "area": outline,
			"layers": [{"id": "stools", "pitch": 4.0, "rows": [0, 6.0], "share": 1.0, "apart": 0.6, "kinds": {"stool_grown": 1.0, "stool_cut": 1.0}, "stands": [60, 5.0]}],
			"parts": {"coppice": {"share": 1.0, "layers": {"stools": {}}, "ground": {"favours": {"leaf_wood": 31.0}}, "bears": {"grassland": 1.0, "earth": 1.0, "plains": 1.0}}}}
	assert_eq(_build(forests, 2, ["--world", _scratch("open")])[0], 0)
	var field: TreeField = autofree(TreeField.open(_scratch("open")))
	var kinds := {}
	var out_of_row := 0.0
	var inside := Rect2(60, -60, 340, 150).grow(17.0)
	for tree in field.count():
		if field.kind_of(tree).begins_with("stool"):
			var place := _flat(field.transform_of(tree).origin)
			kinds[field.kind_of(tree)] = kinds.get(field.kind_of(tree), 0) + 1
			assert_true(inside.has_point(place), "%s is in its land" % place)
			out_of_row = maxf(out_of_row, absf(place.y - snappedf(place.y, 6.0)))
	assert_gt(kinds.get("stool_grown", 0), 50)
	assert_gt(kinds.get("stool_cut", 0), 50)
	assert_lt(out_of_row, 0.11 * 6.0 + 0.01, "they stand in rows")
	assert_eq(field.parts.at(Vector3(230, 0, 40)), "coppice")

	forests.forests.erase("coppice")
	var with := _of_kinds(field, forests.kinds.keys().slice(0, 5))
	assert_eq(_build(forests, 2, ["--world", _scratch("open")])[0], 0)
	field = autofree(TreeField.open(_scratch("open")))
	assert_gt(field.count(), 200)
	assert_true(_of_kinds(field, forests.kinds.keys().slice(0, 5)) == with, "the forest beside it is as without it")


func _of_kinds(field: TreeField, kinds: Array) -> Array:
	var found := []
	for tree in field.count():
		if field.kind_of(tree) in kinds:
			found.append(field.transform_of(tree).origin)
	found.sort()
	return found
