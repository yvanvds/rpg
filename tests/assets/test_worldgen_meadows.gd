extends "res://tests/assets/worldgen_trees_test.gd"
## The flowers and the bushes of the open land (#416; docs/design/world-building.md, "The meadows"): tools/worldgen/build_meadows.py lays out the same parts each time, none in a forest
## that has parts, puts their bushes in them and hedges along the roads, and none in a road, in water, in a settlement, at the mouth of a cave or in a tree. On the kilometre that
## worldgen_trees_test.gd makes, never on the continent, and with settings of its own.

const MEADOWS := "res://tools/worldgen/build_meadows.py"
const SPOT := Vector3(-400, 400, 40)
## What presses small lakes into that kilometre and looks at them (#443), and one that is far from its other water.
const SmallLakes := preload("res://tests/assets/test_worldgen_trees_lakes.gd")
const POND := Vector3(-70, 50, 40)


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


func _lay(meadows: Dictionary, world := "open", jobs := 2, only: Array[String] = []) -> Array:
	_write("meadows.json", meadows)
	_write("forests.json", _with_parts())
	var output := []
	var code := OS.execute("python3", PackedStringArray(["-B", ProjectSettings.globalize_path(MEADOWS), "--world", _scratch(world), "--layout", _scratch("layout.json"), "--caves", _scratch("caves.json"),
			"--forests", _scratch("forests.json"), "--meadows", _scratch("meadows.json"), "--jobs", str(jobs), "--godot", OS.get_executable_path()] + with_only(only)), output, true)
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
	_check_a_tile_is_as_in_a_build_of_all()
	var other := _meadows()
	other.regions.mead.seed = 10
	assert_eq(_lay(other)[0], 0)
	assert_true(_bytes("open/meadows/parts.bin") != once[0], "another seed lays them out in another way")


## "A few tiles at a time" (#483), in what was just built.
func _check_a_tile_is_as_in_a_build_of_all() -> void:
	var files := func() -> Array: return ["parts.bin", "meadows.json", "trees/trees.bin", "trees/fallen.bin", "trees/canopy.bin"].map(func(file: String) -> String: return FileAccess.get_md5(_scratch("open/meadows/" + file)))
	var whole: Array = files.call()
	var before := in_tile_or_not(_bushes())
	var fewer := _meadows()
	fewer.regions.mead.parts.gorsy.bushes.gorse.each = 60
	var built := _lay(fewer, "open", 2, ["x1z0"])
	assert_eq(built[0], 0, built[1])
	var after := in_tile_or_not(_bushes())
	assert_true(after[1] == before[1], "the other tiles stay as they are")
	assert_lt(after[0].size(), before[0].size() - 5)
	built = _lay(_meadows(), "open", 2, ["x1z0"])
	assert_eq(built[0], 0, built[1])
	assert_eq(files.call(), whole, "as it was, also where it meets the others")
	assert_string_contains(_lay(_meadows(), "open", 2, ["x9z1"])[1], "there is no such tile")
	assert_string_contains(_lay(_meadows(), "world", 2, ["x1z0"])[1], "run build_meadows.py without it first")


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


## The small lakes (#443) are finer than the coarse map, and in no other list of water: what likes water has to know of them all the same, and what doesn't stand in it too.
func test_the_meadows_go_by_the_small_lakes_too() -> void:
	if not _has_world() or not _make("pond", -600.0):
		return
	var settings := _meadows()
	settings.regions.mead.parts = {"damp": {"share": 0.5, "likes": {"by_water": 4.0}, "bushes": {"gorse": {"each": 400, "groups": [30, 1.0, 1.0]}}},
			"dry": {"share": 0.5, "bushes": {"gorse": {"each": 400, "groups": [30, 1.0, 1.0]}}}}
	var damp_round := func() -> int:
		var parts := Meadows.open(_scratch("pond"))
		return range(12).filter(func(i: int) -> bool:
			var off := Vector2.from_angle(TAU * i / 12.0) * (POND.z + 10.0)
			return parts.at(Vector3(POND.x + off.x, 0, POND.y + off.y)) == "damp").size()
	var built := _lay(settings, "pond")
	assert_eq(built[0], 0, built[1])
	assert_lt(damp_round.call(), 6, "far from all water it is dry")

	_write("small_lakes.json", {"kinds": {"pool": {"depth": 1.5, "ragged": 0.2}}, "by_hand": [{"id": "pond", "kind": "pool", "line": [[POND.x - 6, POND.y, POND.z], [POND.x + 6, POND.y, POND.z]]}]})
	_python_run("pond", SmallLakes.PRESS, "small_lakes.json")
	built = _lay(settings, "pond")
	assert_eq(built[0], 0, built[1])
	assert_gt(damp_round.call(), 9, "round the pond it is damp")
	var bushes := _bushes("pond")
	var places := range(bushes.count()).map(func(one: int) -> Vector2: return _flat(bushes.transform_of(one).origin))
	_write("ask.json", {"at": places.map(func(at: Vector2) -> Array: return [at.x, at.y])})
	var inside: Array = JSON.parse_string(_python_run("pond", SmallLakes.ASK, "ask.json").strip_edges().split("\n")[-1])[0]
	assert_eq(inside.filter(func(much: float) -> bool: return much > 0.0), [], "no bush stands in it")
	assert_gt(inside.filter(func(much: float) -> bool: return much > -25.0).size(), 5, "but some are near it")


func _python_run(world: String, program: String, file: String) -> String:
	var output := []
	var code := OS.execute(_python(), PackedStringArray(["-B", "-c", program, ProjectSettings.globalize_path("res://tools/worldgen"), _scratch(world), _scratch(file)]), output, true)
	assert_eq(code, 0, "".join(output))
	return "".join(output) if code == 0 else ""
