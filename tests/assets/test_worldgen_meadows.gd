extends "res://tests/assets/worldgen_trees_test.gd"
## The flowers and the bushes of the open land (#416; docs/design/world-building.md, "The meadows"): tools/worldgen/build_meadows.py lays out the same parts each time, none in a forest
## that has parts, puts their bushes in them and hedges along the roads, and none in a road, in water, in a settlement, at the mouth of a cave or in a tree. On the kilometre that
## worldgen_trees_test.gd makes, never on the continent, and with settings of its own.

const MEADOWS := "res://tools/worldgen/build_meadows.py"
const SPOT := Vector3(-400, 400, 40)


## Gorse in the one, hedges in the other, and a place chosen by hand.
func _meadows() -> Dictionary:
	return {
		"seed": 5, "palette": "elderwood",
		"flowers": {"poppy": {}},
		"grounds": {"grassland": 1.0, "road": 1.0, "leaf_wood": 1.0},
		"bushes": {"gorse": {"free": 0.9, "size": [0.8, 1.2]}, "hawthorn": {"free": 1.4, "size": [0.8, 1.1]}, "moonberry": {"free": 0.9, "size": [0.9, 1.1]}},
		"hedge": {"along": ["earth"], "kinds": {"hawthorn": 1.0}, "larger": 0.7, "off": 3.0, "step": 1.7, "long": 260, "gaps": 0.1},
		"regions": {"mead": {"area": {"line": [[0, -600], [0, 600]], "within": 700}, "seed": 9, "parts": {
			"gorsy": {"share": 0.5, "flowers": {"poppy": {}}, "bushes": {"gorse": {"each": 200, "groups": [30, 1.0, 1.0]}}},
			"lanes": {"share": 0.5, "hedges": 1.0},
			"spot": {"at": [[SPOT.x, SPOT.y, SPOT.z]], "bushes": {"moonberry": {"each": 150, "groups": [30, 1.0, 1.0]}}},
		}}},
	}


func _lay(meadows: Dictionary, world := "open", jobs := 2) -> Array:
	_write("meadows.json", meadows)
	_write("forests.json", _with_parts())
	var output := []
	var code := OS.execute("python3", PackedStringArray(["-B", ProjectSettings.globalize_path(MEADOWS), "--world", _scratch(world), "--layout", _scratch("layout.json"), "--caves", _scratch("caves.json"),
			"--forests", _scratch("forests.json"), "--meadows", _scratch("meadows.json"), "--jobs", str(jobs), "--godot", OS.get_executable_path()]), output, true)
	return [code, "".join(output)]


func _with_parts() -> Dictionary:
	var forests := _forests()
	forests.forests.wood["parts"] = {"dark": {"share": 0.5}, "light": {"share": 0.5}}
	return forests


func _bushes(world := "open") -> TreeField:
	return autofree(TreeField.open(_scratch(world + "/meadows"), false))


func _bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(_scratch(path))


func test_bushes_and_hedges_stand_in_their_parts_and_not_in_the_way() -> void:
	if not _has_world() or not _make("open", -600.0):
		return
	var built := _lay(_meadows())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var parts := Meadows.open(_scratch("open"))
	var bushes := _bushes()
	assert_not_null(parts)
	assert_not_null(bushes)
	assert_eq(parts.at(Vector3(SPOT.x, 0, SPOT.y)), "spot")
	var found := {}
	var strays: Array[String] = []
	for one in bushes.count():
		var at := bushes.transform_of(one).origin
		var flat := _flat(at)
		var kind := bushes.kind_of(one)
		found[kind] = found.get(kind, 0) + 1
		if absf(flat.y - ROAD_Z) < ROAD_WIDE / 2.0 + 0.5 or absf(flat.y - RIVER_Z) < RIVER_BANKS or absf(flat.y - BROOK_Z) < BROOK_WIDE / 2.0 or flat.distance_to(Vector2(LAKE.x, LAKE.y)) < LAKE.z - 20.0 \
				or flat.distance_to(Vector2(HAMLET.x, HAMLET.y)) < HAMLET.z or Geometry2D.is_point_in_polygon(flat, PackedVector2Array(TOWN)) or flat.distance_to(MOUTH) < 4.0 \
				or flat.x > WALL.x + 2.0 and flat.x < WALL.y - 2.0:
			strays.append("%s at %s" % [kind, flat])
		# They go over into each other over some metres, but a hedge is beside its road.
		if kind == "hawthorn" and absf(flat.x) < 500.0 and (parts.at(at) != "lanes" or absf(absf(flat.y - ROAD_Z) - ROAD_WIDE / 2.0 - 3.0) > 1.0):
			strays.append("a hedge at %s" % flat)
		if kind == "moonberry" and flat.distance_to(Vector2(SPOT.x, SPOT.y)) > 1.7 * SPOT.z + 14.0:
			strays.append("a moonberry at %s" % flat)
	assert_eq(strays, [] as Array[String])
	for kind: String in ["gorse", "hawthorn", "moonberry"]:
		assert_gt(found.get(kind, 0), 20, "%s" % found)

	var once := [_bytes("open/meadows/parts.bin"), _bytes("open/meadows/trees/trees.bin")]
	assert_eq(_lay(_meadows(), "open", 1)[0], 0)
	assert_true([_bytes("open/meadows/parts.bin"), _bytes("open/meadows/trees/trees.bin")] == once, "the same again, however many pieces at once")
	var other := _meadows()
	other.regions.mead.seed = 10
	assert_eq(_lay(other)[0], 0)
	assert_true(_bytes("open/meadows/parts.bin") != once[0], "another seed lays them out in another way")


## A road of a surface that no road has would be without hedges, and nobody would see why.
func test_what_is_wrong_with_the_settings_is_said() -> void:
	if not _has_world():
		return
	for wrong: Array in [[["hedge", "along"], ["marble"], "roads of marble"], [["regions", "mead", "parts", "gorsy", "likes"], {"moon": 1.0}, "an unknown moon"],
			[["regions", "mead", "parts", "gorsy", "bushes"], {"oak": {"each": 3}}, "an unknown oak"], [["regions", "mead", "parts", "lanes", "tall"], 1, "can't have tall"],
			[["grounds", "moor"], 1.0, "no ground moor"]]:
		var settings := _meadows()
		var at: Dictionary = settings
		for key: String in (wrong[0] as Array).slice(0, -1):
			at = at[key]
		at[wrong[0][-1]] = wrong[1]
		var built := _lay(settings, "world")
		assert_ne(built[0], 0)
		assert_string_contains(built[1], wrong[2])
		assert_false(built[1].contains("Traceback"), built[1])


func test_a_forest_keeps_its_own_ground_and_no_bush_is_in_a_tree() -> void:
	if not _has_world():
		return
	var trees := _build(_with_parts())
	assert_eq(trees[0], 0, trees[1])
	var before := _bytes("world/trees/trees.bin")
	var settings := _meadows()
	settings.regions.mead.parts.erase("spot")
	var built := _lay(settings, "world")
	assert_eq(built[0], 0, built[1])
	assert_true(_bytes("world/trees/trees.bin") == before, "the trees stay as they are")
	var wood: TreeField = autofree(TreeField.open(_scratch("world")))
	var parts := Meadows.open(_scratch("world"))
	var both := 0
	for z in range(-480, 481, 24):
		for x in range(-480, 481, 24):
			both += int(wood.parts.at(Vector3(x, 0, z)) != "" and parts.at(Vector3(x, 0, z)) != "")
	assert_lt(both, 20, "where a forest has a part, the open land has none, but for a rim of a few metres")
	var bushes := _bushes("world")
	assert_gt(bushes.count(), 20)
	assert_eq(range(bushes.count()).filter(func(one: int) -> bool: return not wood.near(bushes.transform_of(one).origin, 0.6).is_empty()), [], "none is in a tree")
