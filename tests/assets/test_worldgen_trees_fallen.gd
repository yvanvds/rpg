extends "res://tests/assets/worldgen_trees_test.gd"
## The dead wood and the boulders of a forest (#400), as tools/worldgen/build_trees.py lays them: where there is room, and by the parts and the glades. See worldgen_trees_test.gd.


func test_what_fell_lies_where_there_is_room_for_it() -> void:
	if not _has_world():
		return
	var without := _with_fallen()
	without.forests.wood.erase("fallen")
	assert_eq(_build(without)[0], 0)
	assert_null(_trees().fallen, "nothing lies in a wood that names none")
	var before := {}
	var field := _trees()
	for tree in field.count():
		before[field.transform_of(tree)] = field.kind_of(tree)

	var built := _build(_with_fallen())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var once := FileAccess.get_file_as_bytes(_scratch("world/trees/fallen.bin"))
	field = _trees()
	for tree in field.count():
		before.erase(field.transform_of(tree))
	assert_between(before.size(), 10, 2000, "some low growth gives way")
	assert_eq(before.values().filter(func(kind: String) -> bool: return kind != "bramble").size(), 0, "but no tree")

	var fallen := field.fallen
	assert_gt(fallen.count(), 1500)
	var solid: Array[Vector3] = []
	for piece in fallen.count():
		var kind := fallen.kind_of(piece)
		if not kind.ends_with("_branch") and not kind.ends_with("_roots"):
			solid.append(fallen.transform_of(piece).origin)
	_check_nothing_is_in_the_way(solid, 3)
	_check_one_gets_past(field)
	_check_it_lies_on_the_ground(fallen)

	assert_eq(_build(_with_fallen(), 1)[0], 0)
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/trees/fallen.bin")) == once, "the same seed lays the same")
	var other := _with_fallen()
	other.forests.wood.seed = 6
	assert_eq(_build(other)[0], 0)
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/trees/fallen.bin")) != once, "another seed something else")
	# For the other tests there is none.
	assert_eq(_build(_forests())[0], 0)


## Between what lies there and a trunk there is room for a player, who is 0.6 m wide; and none of it reaches onto the road or into the water.
func _check_one_gets_past(field: TreeField) -> void:
	var tightest := INF
	var way := INF
	for piece in field.fallen.lying_in(Rect2(-460, -460, 780, 920)):
		var middle := (piece[0] + piece[1]) / 2.0
		for at in [piece[0], middle, piece[1]]:
			way = minf(way, minf(absf(at.y - ROAD_Z) - ROAD_WIDE / 2.0, absf(at.y - BROOK_Z) - BROOK_WIDE / 2.0) - piece[2].x)
		for tree in field.near(Vector3(middle.x, 0, middle.y), piece[0].distance_to(piece[1]) / 2.0 + 4.0, "oak_tall"):
			var stands := _flat(field.transform_of(tree).origin)
			tightest = minf(tightest, stands.distance_to(Geometry2D.get_closest_point_to_segment(stands, piece[0], piece[1])) - piece[2].x)
	# The trunk of such an oak is half a metre thick from its middle.
	assert_gt(tightest, 1.1, "beside a trunk")
	assert_gt(way, 0.0, "not on the road nor in the brook")


func _check_it_lies_on_the_ground(fallen: FallenField) -> void:
	var highest := -INF
	var lowest := INF
	for piece in fallen.count():
		var lies := fallen.transform_of(piece)
		var end := lies * Vector3(3.0 if fallen.kind_of(piece).ends_with("_trunk") else 0.0, 0.0, 0.0)
		for at in [lies.origin, end]:
			# As in MAKE, away from the lake and the wall.
			if _flat(at).distance_to(Vector2(LAKE.x, LAKE.y)) > LAKE.z + 6.0 and (at.x < WALL.x - 20.0 or at.x > WALL.y + 20.0):
				var up: float = at.y - (100.0 if at.x < WALL.x else 150.0)
				highest = maxf(highest, up)
				lowest = minf(lowest, up)
	assert_between(highest, -0.1, 0.1, "none floats")
	assert_gt(lowest, -0.3, "and none is buried")


func test_what_fell_goes_by_the_parts_and_the_glades() -> void:
	if not _has_world():
		return
	var forests := _with_glades()
	forests.forests.wood.parts = {
		"wild": {"share": 0.5, "layers": {"old": {}, "young": {}}, "glades": {"lawn": 6}, "fallen": {"old_logs": 20}},
		"halls": {"share": 0.5, "layers": {"old": {}}, "glades": {"lawn": 6, "gap": 6}, "fallen": {"stones": 10}},
	}
	forests.forests.wood.glades.kinds = {"lawn": {"size": [14, 17], "fallen": {"uprooted": 1}}, "gap": {"size": [20, 22], "long": 1.6, "fallen": {"fallen_giant": 1}}}
	var built := _build(forests)
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var field := _trees()
	var found := {"wild": {}, "halls": {}}
	var trunks := 0
	var giants := 0
	for piece in field.fallen.count():
		var kind := field.fallen.kind_of(piece)
		var part := _middle_of(field.parts, field.fallen.transform_of(piece).origin)
		if kind == "giant_trunk":
			giants += 1
			# Its middle, not its foot, lies in the middle of the glade (#412).
			var middle := _flat(field.fallen.transform_of(piece) * Vector3(15.0, 0, 0))
			var nearest: float = field.parts.glades.map(func(glade: Dictionary) -> float: return middle.distance_to(Vector2(glade.x, glade.z)) if glade.kind == "gap" else INF).min()
			assert_lt(nearest, 8.0)
		elif kind.ends_with("_trunk"):
			trunks += 1
		elif not part.is_empty() and not kind.ends_with("_branch") and not kind.ends_with("_bough"):
			found[part][kind.get_slice("_", 0)] = true
	assert_false(found.wild.is_empty() or found.halls.is_empty(), "%s" % found)
	assert_false(found.wild.has("boulder"), "no stones where the part names none: %s" % found)
	assert_eq(found.halls.keys(), ["boulder"], "and nothing but stones in the other")
	var glades := field.parts.glades.filter(func(glade: Dictionary) -> bool: return glade.kind == "lawn").size()
	assert_gt(giants, 0)
	assert_between(trunks, ceili(0.7 * glades), glades, "a fallen tree in each glade, where it has room")
	for glade in field.parts.glades:
		for piece in field.fallen.near(Vector3(glade.x, 0, glade.z), 0.5 * glade.size):
			assert_false(field.fallen.kind_of(piece).begins_with("boulder"), "in a glade only what that names")
	assert_eq(_build(_forests())[0], 0)


func test_what_is_wrong_with_what_fell_is_said() -> void:
	if not _has_world():
		return
	var right: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/fallen.json"))
	var wrong := {
		"there is no palm_log in assets/fallen": func(fallen: Dictionary) -> void: fallen.kinds["palm_log"] = {"wide": 0.3},
		"a piece of stumps has an unknown palm_log": func(fallen: Dictionary) -> void: fallen.sets.stumps.pieces[0].kinds["palm_log"] = 1.0,
		"the set stones goes by an unknown moon": func(fallen: Dictionary) -> void: fallen.sets.stones.likes["moon"] = 1.0,
		"the set stones needs pieces": func(fallen: Dictionary) -> void: fallen.sets.stones.erase("pieces"),
		"wood has an unknown set stones": func(fallen: Dictionary) -> void: fallen.sets.erase("stones"),
	}
	for part: String in wrong:
		var fallen := right.duplicate(true)
		wrong[part].call(fallen)
		_write("fallen.json", fallen)
		var built := _build(_with_fallen(), 2, ["--fallen", _scratch("fallen.json")])
		assert_eq(built[0], 2, part)
		assert_string_contains(built[1], part)
