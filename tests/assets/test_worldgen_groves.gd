extends "res://tests/assets/worldgen_trees_test.gd"
## The trees outside the forests (#414; docs/design/world-building.md, "The trees of the open land"): tools/worldgen/build_groves.py puts small woods, rows, orchards and groups in the open
## land, the same ones each time, none of them on a road, in water, in a settlement or at the mouth of a cave, and leaves the trees of the forests as they are. On the kilometre that
## worldgen_trees_test.gd makes, never on the continent, and with settings of its own.

const GROVES := "res://tools/worldgen/build_groves.py"
const CHECK := "res://tools/worldgen/check_groves.py"
## Up to here there is wood in the world of these tests, and open land beyond it.
const EDGE := -200.0
const BY_HAND := Vector2(330, 60)
## The kinds that are not in the forest, and what each is part of: nothing else has it.
const KINDS := {"beech_old": "wood", "elder": "under", "poplar": "roads", "alder": "water", "apple": "orchard", "rowan": "group", "oak_broad": "lone", "hawthorn": "fields", "windharp": "harps"}
## Two trees that stand across a wind from the west (#457).
const HARPS: Array[Vector2] = [Vector2(260, 330), Vector2(275, 342)]


func _forests() -> Dictionary:
	var forests := super()
	for kind: String in KINDS:
		forests.kinds[kind] = {"crown": 2.4 if kind in ["poplar", "apple", "hawthorn", "elder"] else 3.4, "free": 0.8, "size": [0.9, 1.1]}
	var layers := {"old": {}, "young": {}}
	forests.forests.wood["parts"] = {"dark": {"share": 0.5, "layers": layers}, "light": {"share": 0.5, "layers": layers}}
	return forests


func _groves() -> Dictionary:
	return {
		"seed": 5, "grounds": {"grassland": 1.0, "road": 1.0, "leaf_wood": 1.0, "earth": 1.0}, "steep": [30, 40],
		"keeps": {"forest": 20, "woods": 20, "level": 8, "steepest": 24, "crossroads": 0.5, "bridges": 0.5}, "seen_afar": {"woods": 0.5, "others": 0.25},
		"layers": {"old": {"pitch": 4.0, "share": 0.95, "apart": 0.7}, "young": {"pitch": 3.0, "share": 0.5, "apart": 0.8}},
		"woods": {"clump": {"size": [18, 26], "glade": 0.5, "layers": {"old": {"kinds": {"beech_old": 1.0}}, "young": {"kinds": {"elder": 1.0}}}, "fallen": {"stones": 20}}},
		"rows": {"avenue": {"kinds": {"poplar": 1.0}, "step": [7, 9], "off": [2.6, 3.0], "run": [90, 160], "both": 1.0},
			"bank": {"kinds": {"alder": 1.0}, "step": [6, 9], "off": [2.0, 5.0], "run": [90, 160], "loose": 1.0},
			"line": {"kinds": {"hawthorn": 1.0}, "step": [4, 6], "off": [0, 0], "run": [60, 90]}},
		"orchards": {"apples": {"kinds": {"apple": 1.0}, "wide": [24, 30], "long": [30, 40], "step": 7.0}},
		"groups": {"rowans": {"kinds": {"rowan": 1.0}, "count": [3, 6]}},
		"towns": {"orchards": {"round": ["town"], "of": ["human"], "each": [1, 1], "within": 90, "kinds": {"apples": 1.0}}, "but": {"hamlet": {"apples": 1}}, "rows": {"along": ["earth"], "times": 2.0, "within": 300}},
		"near_forests": {"within": 100, "share": 0.5, "woods": {"wood": {"clump": 1.0}}},
		"across_wind": {"over": {"wind": 270, "trees": [{"kind": "windharp", "at": [HARPS[0].x, HARPS[0].y]}, {"kind": "windharp", "at": [HARPS[1].x, HARPS[1].y], "size": 0.8, "id": "old_harp", "name": "The Old Harp", "from": [250, 330]}]}},
		"by_hand": [{"wood": "clump", "at": [BY_HAND.x, BY_HAND.y], "size": 24}],
		"regions": {"mead": {"seed": 9, "palette": "elderwood", "everywhere": {"woods": {"each": 14, "kinds": {"clump": 1.0}}, "groups": {"each": 20, "kinds": {"rowans": 1.0}}, "lone": {"each": 30, "kinds": {"oak_broad": 1.0}},
				"fields": {"each": 15, "kinds": {"line": 1.0}}, "roads": {"share": 0.9, "kinds": {"avenue": 1.0}}, "water": {"share": 1.0, "kinds": {"bank": 1.0}}},
			"parts": {"bare": {"share": 0.4, "woods": {"each": 0, "kinds": {}}, "groups": {"each": 0, "kinds": {}}, "lone": {"each": 0, "kinds": {}}}, "copses": {"share": 0.6}}}},
	}


func _meadows() -> Dictionary:
	return {
		"seed": 5, "palette": "elderwood", "flowers": {"poppy": {}}, "grounds": {"grassland": 1.0}, "bushes": {"gorse": {"free": 0.9, "size": [0.8, 1.2]}},
		"hedge": {"along": ["earth"], "kinds": {"gorse": 1.0}, "larger": 0.7, "off": 3.0, "step": 1.7, "long": 260, "gaps": 0.1},
		"regions": {"mead": {"area": {"line": [[0, -600], [0, 600]], "within": 700}, "seed": 9, "parts": {"all": {"share": 1.0, "flowers": {"poppy": {}}}}},
			# The fields round the towns (#496) have no land of their own, and nothing in groves.json.
			"farmland": {"fields": true, "seed": 3, "parts": {"clover": {"flowers": {"poppy": {}}}}}},
	}


## The forest with gradual borders (#440), whose people fell in it (#442).
func _worked_forest() -> Dictionary:
	var forests := _forests()
	forests.grounds["grassland"] = 1.0
	var wood: Dictionary = forests.forests.wood
	wood["edge"] = {"inside": 50.0, "outside": 50.0, "strays": 130.0}
	wood.parts["common"] = {"made": true, "sharp": true, "layers": {"old": {"share": 0.02, "apart": 2.0}}}
	wood.parts["felled"] = {"made": true, "sharp": true, "layers": {"young": {"share": 0.2}}, "fallen": {"sawn": 75}}
	return forests


func _run(tool: String, groves: Dictionary, more: Array[String] = [], forests := _forests()) -> Array:
	_write("groves.json", groves)
	_write("meadows.json", _meadows())
	_write("forests.json", forests)
	var output := []
	var code := OS.execute("python3", PackedStringArray(["-B", ProjectSettings.globalize_path(tool), "--world", _scratch("land"), "--layout", _scratch("layout.json"), "--caves", _scratch("caves.json"),
			"--forests", _scratch("forests.json"), "--groves", _scratch("groves.json"), "--meadows", _scratch("meadows.json")] + more), output, true)
	return [code, "".join(output)]


func _plant(groves: Dictionary, jobs := 2, only: Array[String] = [], forests := _forests()) -> Array:
	return _run(GROVES, groves, (["--jobs", str(jobs), "--godot", OS.get_executable_path()] as Array[String]) + with_only(only), forests)


## Makes that world with its forest, once for all tests.
func _has_land() -> bool:
	if not _has_world():
		return false
	if FileAccess.file_exists(_scratch("land/trees/raw/trees.json")):
		return true
	if not _make("land", EDGE):
		return false
	var built := _build(_forests(), 2, ["--world", _scratch("land")] as Array[String])
	assert_eq(built[0], 0, built[1])
	return built[0] == 0


## Of each tree that is there "kind@x,z,height".
func _standing(of_forest: bool) -> PackedStringArray:
	var field: TreeField = autofree(TreeField.open(_scratch("land")))
	var found := PackedStringArray()
	for tree in field.count():
		if KINDS.has(field.kind_of(tree)) != of_forest:
			var at := field.transform_of(tree).origin
			found.append("%s@%.2f,%.2f,%.2f" % [field.kind_of(tree), at.x, at.z, at.y])
	found.sort()
	return found


func _bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(_scratch("land/trees").path_join(path))


func test_woods_rows_orchards_and_groups_stand_in_the_open_land() -> void:
	if not _has_land():
		return
	var forest := _standing(true)
	assert_gt(forest.size(), 500)
	var fallen := _bytes("fallen.bin").size()
	var groves := _groves()
	var built := _plant(groves)
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var field := TreeField.open(_scratch("land"))
	autofree(field)
	var places: Array[Vector3] = []
	var found := {}
	for tree in field.count():
		var what: String = KINDS.get(field.kind_of(tree), "")
		if what != "":
			var at := field.transform_of(tree).origin
			places.append(at)
			found[what] = (found.get(what, []) as Array) + [_flat(at)]
	for what: String in KINDS.values():
		assert_gt((found.get(what, []) as Array).size(), 5 if what != "harps" else 1, what)
	# Those that were put across the wind all are, and lean to where it goes: to the east.
	for tree in field.count():
		if field.kind_of(tree) == "windharp":
			assert_almost_eq(field.transform_of(tree).basis.z.normalized(), Vector3.RIGHT, Vector3.ONE * 0.001)
			assert_true(_flat(field.transform_of(tree).origin) in HARPS)
	var named: Array = JSON.parse_string(FileAccess.get_file_as_string(_scratch("land/trees/trees.json"))).named
	assert_true(named.any(func(one: Dictionary) -> bool: return one.id == "old_harp" and one.x == HARPS[1].x and one.from == [250.0, 330.0]), "the walk finds the one with a name")
	_check_nothing_is_in_the_way(places, -1)
	assert_eq(places.filter(func(at: Vector3) -> bool: return at.x < EDGE - 40.0), [], "none is in the forest")
	# A row is beside its road, on both sides, and as straight as that.
	var beside: Array = found.roads.map(func(at: Vector2) -> float: return absf(at.y - ROAD_Z) - ROAD_WIDE / 2.0)
	assert_between(beside.min() as float, 2.0, 3.6)
	assert_between(beside.max() as float, 2.0, 3.6)
	for side: int in [-1, 1]:
		assert_gt(found.roads.filter(func(at: Vector2) -> bool: return signf(at.y - ROAD_Z) == side).size(), 8)
	assert_gt(found.wood.filter(func(at: Vector2) -> bool: return at.distance_to(BY_HAND) < 45.0).size(), 12, "the wood that was placed by hand is where it was put")

	var said: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_scratch("land/groves/groves.json")))
	for what: String in ["wood", "roads", "water", "orchard", "group", "fields"]:
		assert_gt(said.places.filter(func(one: Dictionary) -> bool: return one.what == what).size(), 0, "it says where each is: " + what)
	for one: Dictionary in said.places.filter(func(one: Dictionary) -> bool: return one.what == "wood"):
		var of_it: Array = found.wood.filter(func(at: Vector2) -> bool: return at.distance_to(Vector2(one.x, one.z)) < 80.0)
		assert_gte(of_it.size(), 7, "fewer are no wood")
	assert_gt(_bytes("fallen.bin").size(), fallen, "and stones lie in the woods")

	# The forest is the same, and all of it the same again, however many at once.
	assert_true(_standing(true) == forest, "the trees of the forest stay as they are")
	var once := [_bytes("trees.bin"), _bytes("fallen.bin"), _bytes("canopy.bin")]
	assert_eq(_plant(groves, 1)[0], 0)
	assert_true([_bytes("trees.bin"), _bytes("fallen.bin"), _bytes("canopy.bin")] == once, "the same again")
	var checked := _run(CHECK, groves)
	assert_string_contains(checked[1], "trees and bushes outside the forests")
	assert_eq(checked[0], 0, checked[1])


## What a town keeps free for what comes later (#505) is free: no tree stands there, and every other stays where it was.
func test_no_tree_stands_on_the_land_that_a_town_keeps_free() -> void:
	if not _has_land():
		return
	assert_eq(_plant(_groves())[0], 0)
	var before := _standing(false)
	# Round one of the trees beside the road, which are the only ones that are near it.
	var of_road: String = Array(before).filter(func(one: String) -> bool: return KINDS.get(one.get_slice("@", 0)) == "roads")[0]
	var at := of_road.get_slice("@", 1).split_floats(",")
	var around := [[at[0] - 9.0, at[1] - 4.0], [at[0] + 8.0, at[1] - 5.0], [at[0] + 10.0, at[1] + 4.0], [at[0] - 7.0, at[1] + 5.0]]
	DirAccess.make_dir_recursive_absolute(_scratch("kept"))
	_write("kept/hamlet.json", {"houses": [], "free": [{"id": "fair_ground", "around": around}]})
	var built := _run(GROVES, _groves(), ["--jobs", "2", "--godot", OS.get_executable_path(), "--towns", _scratch("kept")] as Array[String])
	assert_eq(built[0], 0, built[1])
	var ground := PackedVector2Array(around.map(func(corner: Array) -> Vector2: return Vector2(corner[0], corner[1])))
	var is_in := func(one: String) -> bool:
		var place := one.get_slice("@", 1).split_floats(",")
		return Geometry2D.is_point_in_polygon(Vector2(place[0], place[1]), ground)
	var there := Array(before).filter(is_in)
	assert_has(there, of_road)
	assert_lt(there.size(), 6, "it is a small piece")
	assert_string_contains(built[1], "hamlet keeps fair_ground free: %d trees go" % there.size())
	assert_eq(Array(before).filter(func(one: String) -> bool: return not is_in.call(one)), Array(_standing(false)), "the others stand as they did")


## "A few tiles at a time" (#483).
func test_a_tile_is_as_in_a_build_of_all_and_the_others_stay() -> void:
	if not _has_land():
		return
	assert_eq(_build(_forests(), 2, ["--world", _scratch("land")] as Array[String])[0], 0)
	var built := _plant(_groves(), 2, ["x1z0"])
	assert_eq(built[0], 2)
	assert_string_contains(built[1], "without")
	assert_eq(_plant(_groves())[0], 0)
	assert_string_contains(_plant(_groves(), 2, ["x1z7"])[1], "there is no such tile")
	var files := func() -> Array:
		var places: Array = JSON.parse_string(FileAccess.get_file_as_string(_scratch("land/groves/groves.json"))).places
		# What came back in a tile is last in the list.
		var said := places.map(func(one: Dictionary) -> String: return str(one))
		said.sort()
		return ["trees.bin", "fallen.bin", "canopy.bin"].map(func(file: String) -> String: return FileAccess.get_md5(_scratch("land/trees/" + file))) + [said]
	var all_of := func() -> Array[Dictionary]:
		var field: TreeField = autofree(TreeField.open(_scratch("land")))
		return in_tile_or_not(field, field.fallen)
	var whole: Array = files.call()
	var before: Array[Dictionary] = all_of.call()
	var fewer := _groves()
	fewer.regions.mead.everywhere.groups.each = 5
	fewer.regions.mead.everywhere.water.share = 0.2
	# And of a kind that is new, for which the forests need not grow again.
	fewer.groups.rowans.kinds = {"moonberry": 1.0}
	var with_new := _forests()
	with_new.kinds["moonberry"] = with_new.kinds["rowan"]
	built = _plant(fewer, 2, ["x1z0"], with_new)
	assert_eq(built[0], 0, built[1])
	var after: Array[Dictionary] = all_of.call()
	assert_true(after[1] == before[1], "the other tiles stay as they are")
	assert_lt(after[0].size(), before[0].size() - 5)
	assert_gt(after[0].keys().filter(func(one: String) -> bool: return one.begins_with("moonberry")).size(), 0)
	built = _plant(_groves(), 2, ["x1z0"])
	assert_eq(built[0], 0, built[1])
	assert_eq(files.call(), whole, "as it was, also where it meets the others")
	# Trees of the forest that are built again in a tile are without those of the open land, until those are built there too.
	built = _build(_forests(), 2, ["--world", _scratch("land"), "--only", "x0z1"] as Array[String])
	assert_eq(built[0], 0, built[1])
	assert_string_contains(built[1], "build_groves.py --only x0z1")
	assert_ne(files.call()[0], whole[0])
	assert_eq(_plant(_groves(), 2, ["x0z1"])[0], 0)
	assert_eq(files.call(), whole)


## What is added later must not plant the whole continent anew.
func test_another_recipe_moves_nothing_that_does_not_go_by_it() -> void:
	if not _has_land():
		return
	assert_eq(_plant(_groves())[0], 0)
	var before := _standing(false)
	var groves := _groves()
	groves.groups["oaks"] = {"kinds": {"oak_broad": 1.0}, "count": [3, 6]}
	groves.rows["other"] = groves.rows.line.duplicate(true)
	groves.regions.mead.parts["glen"] = {"at": [[420, 420, 60]], "groups": {"each": 60, "kinds": {"oaks": 1.0}}}
	assert_eq(_plant(groves)[0], 0)
	var after := {}
	for tree in _standing(false):
		after[tree] = true
	var gone := Array(before).filter(func(tree: String) -> bool: return not after.has(tree))
	assert_eq(gone.filter(func(tree: String) -> bool:
		var at := tree.get_slice("@", 1).split_floats(",")
		return Vector2(at[0], at[1]).distance_to(Vector2(420, 420)) > 200.0), [], "far from the new part all stands where it stood")
	assert_lt(gone.size(), before.size() / 4)


func test_what_is_wrong_with_the_settings_is_said() -> void:
	if not _has_land():
		return
	var wrong := {
		"look at moons": func(groves: Dictionary) -> void: groves["moons"] = 1,
		"the wood clump has an unknown palm": func(groves: Dictionary) -> void: groves.woods.clump.layers.old.kinds["palm"] = 1.0,
		"the wood clump has an unknown moon": func(groves: Dictionary) -> void: groves.woods.clump["likes"] = {"moon": 1.0},
		"the wood clump has an unknown lava": func(groves: Dictionary) -> void: groves.woods.clump.fallen["lava"] = 1,
		"avenue of the rows needs step": func(groves: Dictionary) -> void: groves.rows.avenue.erase("step"),
		"roads in the part copses of mead has an unknown lane": func(groves: Dictionary) -> void: groves.regions.mead.parts.copses["roads"] = {"share": 0.5, "kinds": {"lane": 1.0}},
		"woods in the part copses of mead has no kinds": func(groves: Dictionary) -> void: groves.regions.mead.parts.copses["woods"] = {"each": 5, "kinds": {}},
		"the part copses of mead needs a share": func(groves: Dictionary) -> void: groves.regions.mead.parts.copses.erase("share"),
		"has no region mead": func(groves: Dictionary) -> void: groves.regions.erase("mead"),
		"there is no ground lava": func(groves: Dictionary) -> void: groves.grounds["lava"] = 1.0,
		"across_wind over has an unknown palm": func(groves: Dictionary) -> void: groves.across_wind.over.trees[0].kind = "palm",
		"no windharp can stand at (260, %d)" % roundi(ROAD_Z): func(groves: Dictionary) -> void: groves.across_wind.over.trees[0].at = [260, ROAD_Z],
		"near_forests has an unknown jungle": func(groves: Dictionary) -> void: groves.near_forests.woods["jungle"] = {},
	}
	for part: String in wrong:
		var groves := _groves()
		wrong[part].call(groves)
		var built := _plant(groves)
		assert_eq(built[0], 2, part)
		assert_string_contains(built[1], part)


## The magical ones (#456) come after all else, for which nothing moves: alone, and seen from a road.
func test_magical_trees_stand_alone_where_one_sees_them_from_a_road() -> void:
	if not _has_land():
		return
	assert_eq(_plant(_groves())[0], 0)
	var before := _standing(false)
	var forest := _standing(true)
	var groves := _groves()
	# A kind that nothing else has.
	groves["magical"] = {"cogs": {"region": "mead", "kinds": {"oak_tall": 1.0}, "count": 5, "apart": 70, "from_road": [8, 45], "steepest": 20, "clear": 2.0, "near": [{"line": [[0, 0], [400, 0]], "within": 300}]}}
	groves["named"] = [{"id": "old_cog", "name": "The Old Cog", "why": "To test it.", "kind": "oak_tall", "at": [200, ROAD_Z + 20.0], "size": 1.05}]
	var built := _plant(groves)
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	assert_true(_standing(false) == before, "all else is as it was")
	var more := Array(_standing(true)).filter(func(tree: String) -> bool: return not forest.has(tree))
	assert_eq(_standing(true).size(), forest.size() + more.size())
	assert_between(more.size(), 2, 5)
	var places: Array[Vector3] = []
	for tree: String in more:
		assert_true(tree.begins_with("oak_tall"))
		var at := tree.get_slice("@", 1).split_floats(",")
		places.append(Vector3(at[0], at[2], at[1]))
		assert_between(absf(at[1] - ROAD_Z), 7.0, 46.0, "beside the road")
	_check_nothing_is_in_the_way(places, -1)
	for i in places.size():
		for j in i:
			assert_gt(places[i].distance_to(places[j]), 69.0)
	var named: Array = JSON.parse_string(FileAccess.get_file_as_string(_scratch("land/trees/trees.json"))).named
	assert_eq(named.map(func(one: Dictionary) -> String: return one.id), ["old_harp", "old_cog"], "and the one across the wind keeps its name")
	var cog: Dictionary = named[-1]
	assert_true(places.any(func(at: Vector3) -> bool: return Vector2(at.x, at.z).distance_to(Vector2(cog.x, cog.z)) < 0.1), "it is one of them")
	assert_between(Vector2(cog.from[0], cog.from[1]).distance_to(Vector2(cog.x, cog.z)), 7.0, 20.5, "one can stand before it")

	groves.magical.cogs["region"] = "moon"
	assert_string_contains(_plant(groves)[1], "has an unknown moon")


## The trees of the bridges of living roots (#464) come at the very end, one bridge in the forest and one in the open land: each leans over the middle of its bridge, and only what is in the way goes.
func test_the_trees_of_a_bridge_lean_over_it_and_what_is_in_its_way_goes() -> void:
	if not _has_land():
		return
	var forests := _forests()
	forests.kinds["bridge_willow"] = {"crown": 5.0, "free": 1.0, "size": [0.9, 1.0]}
	assert_eq(_build(forests, 2, ["--world", _scratch("land")] as Array[String])[0], 0)
	assert_eq(_plant(_groves(), 2, [], forests)[0], 0)
	var before := _standing(false) + _standing(true)
	var middles: Array[Vector2] = [Vector2(-350, BROOK_Z), Vector2(100, BROOK_Z)]
	var bridge := func(id: String, at: Vector2, heading: float) -> Dictionary:
		return {"id": id, "at": [at.x, at.y], "heading": heading, "from": 4.8, "to": 4.8,
			"trees": [{"kind": "bridge_willow", "along": -4.6, "aside": -2.2, "size": 1.0}, {"kind": "bridge_willow", "along": 4.6, "aside": 2.2, "size": 0.9}]}
	var bridges := {"leans": {"bridge_willow": 90.0}, "bridges": [bridge.call("in_the_wood", middles[0], 0.0), bridge.call("in_the_open", middles[1], 30.0), bridge.call("elsewhere", Vector2(5000, 0), 0.0)]}
	bridges.bridges[0]["forest"] = "wood"
	_write("bridges.json", bridges)
	var with_bridges: Array[String] = ["--jobs", "2", "--godot", OS.get_executable_path(), "--bridges", _scratch("bridges.json")]
	var built := _run(GROVES, _groves(), with_bridges, forests)
	assert_eq(built[0], 0, built[1])
	assert_string_contains(built[1], "make way for the bridges of roots")
	var field: TreeField = autofree(TreeField.open(_scratch("land")))
	var held := 0
	for tree in field.count():
		if field.kind_of(tree) != "bridge_willow":
			continue
		held += 1
		var stands := field.transform_of(tree)
		var middle := middles[0] if stands.origin.x < 0.0 else middles[1]
		var to := middle - _flat(stands.origin)
		assert_almost_eq(to.length(), Vector2(4.6, 2.2).length(), 0.05)
		assert_lt(absf(_flat(stands.basis.z).angle_to(to)), 0.01, "it leans over the middle")
	assert_eq(held, 4, "none of one that is outside this world")
	var now := {}
	for tree in _standing(false) + _standing(true):
		now[tree] = true
	var gone := Array(before).filter(func(tree: String) -> bool: return not now.has(tree))
	assert_between(gone.size(), 1, 12)
	for tree: String in gone:
		var at := tree.get_slice("@", 1).split_floats(",")
		assert_lt(middles.map(func(middle: Vector2) -> float: return middle.distance_to(Vector2(at[0], at[1]))).min() as float, 12.0, tree + " was in the way")
	for tree: String in now:
		var at := tree.get_slice("@", 1).split_floats(",")
		if not tree.begins_with("bridge_willow"):
			assert_gt(middles.map(func(middle: Vector2) -> float: return middle.distance_to(Vector2(at[0], at[1]))).min() as float, 1.5, tree + " is not on it")
	# A tile again, and the check knows of them.
	assert_eq(_run(GROVES, _groves(), with_bridges + with_only(["x0z0"]), forests)[0], 0)
	var again := {}
	for tree in _standing(false) + _standing(true):
		again[tree] = true
	assert_true(again == now, "the same again")
	var checked := _run(CHECK, _groves(), ["--bridges", _scratch("bridges.json")], forests)
	assert_string_contains(checked[1], "2 bridges of living roots")
	assert_eq(checked[0], 0, checked[1])

	# One with a name is not felled for it.
	bridges.bridges[1].at = [HARPS[1].x, HARPS[1].y]
	_write("bridges.json", bridges)
	built = _run(GROVES, _groves(), with_bridges, forests)
	assert_ne(built[0], 0)
	assert_string_contains(built[1], "old_harp stands in the way of a bridge")
	assert_eq(_build(_forests(), 2, ["--world", _scratch("land")] as Array[String])[0], 0)


## The lamp trees (#458) come last of all, for which nothing moves: before the gates, where roads meet, at a bridge, and at even distances between those that grow until there are none. The road
## of these tests goes to the town in two parts here, with a gate at x = 0, a fork at x = -150 and a bridge at x = 100.
func test_lamp_trees_stand_along_the_road_to_a_town() -> void:
	if not _has_land():
		return
	var land := _scratch("land/ground/roads.json")
	var roads_before := FileAccess.get_file_as_string(land)
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_scratch("layout.json")))
	layout.settlements[1]["kind"] = "town"
	_write("layout.json", layout)
	var road := func(first: int, count: int, from: Variant, to: Variant, importance := "main", crossings := []) -> Dictionary:
		return {"surface": "earth", "importance": importance, "first": first, "count": count, "from": from, "to": to, "crossings": crossings}
	# A point each 2 m, from x = -540 on; the lesser road back from the fork lies on the other.
	_write("land/ground/roads.json", {"roads": [road.call(0, 196, null, null), road.call(195, 76, null, "town"), road.call(270, 271, "town", null, "main", [{"kind": "bridge", "over": "river", "span": 6.0, "at": [100, ROAD_Z]}]),
			road.call(150, 46, null, null, "lesser")]})
	var forests := _forests()
	forests.kinds["lamptree"] = {"crown": 0.7, "free": 0.35, "size": [0.9, 1.1]}
	forests.kinds["lamptree_dead"] = forests.kinds.lamptree
	assert_eq(_build(forests, 2, ["--world", _scratch("land")] as Array[String])[0], 0)
	assert_eq(_plant(_groves(), 2, [], forests)[0], 0)
	var before := _standing(false) + _standing(true)
	var groves := _groves()
	groves["lamps"] = {"along": ["main"], "step": [20, 40], "reach": {"town": 300}, "off": [0.9, 1.4], "kinds": {"lamptree": 1.0, "lamptree_dead": 0.3}, "sound": ["lamptree"]}
	var built := _plant(groves, 2, [], forests)
	assert_eq(built[0], 0, built[1])
	var now := _standing(false) + _standing(true)
	var others := Array(now).filter(func(tree: String) -> bool: return not tree.begins_with("lamptree"))
	assert_true(others == Array(before), "all else is as it was")
	var at: Array[Vector2] = []
	var places: Array[Vector3] = []
	for tree: String in now:
		if tree.begins_with("lamptree"):
			var numbers := tree.get_slice("@", 1).split_floats(",")
			at.append(Vector2(numbers[0], numbers[1]))
			places.append(Vector3(numbers[0], numbers[2], numbers[1]))
	assert_between(at.size(), 14, 26)
	_check_nothing_is_in_the_way(places, -1)
	for one: Vector2 in at:
		assert_lt(absf(one.x), 306.0, "no farther than the light of the town reaches")
		assert_between(absf(one.y - ROAD_Z), ROAD_WIDE / 2.0 + 0.5, 16.0, "beside the road")
	var near := func(x: float, within: float) -> int: return at.filter(func(one: Vector2) -> bool: return absf(one.x - x) < within).size()
	for x: float in [-5.0, 5.0]:
		assert_eq(near.call(x, 4.5), 2, "a pair before the gate at %.0f" % x)
	assert_gt(near.call(-150.0, 14.5), 0, "where roads meet")
	for x: float in [94.0, 106.0]:
		assert_gt(near.call(x, 5.5), 0, "at each end of the bridge")
	var along := at.map(func(one: Vector2) -> float: return one.x).filter(func(x: float) -> bool: return x > -290.0 and x < 170.0)
	along.sort()
	for i in range(1, along.size()):
		assert_lt(along[i] - along[i - 1], 2.0 * 40.0, "one goes from light to light")
	# A tile alone is as in a build of all, and the tool that checks the whole says that all is well.
	var whole := _bytes("trees.bin")
	built = _plant(groves, 2, ["x1z0"], forests)
	assert_eq(built[0], 0, built[1])
	assert_true(_bytes("trees.bin") == whole, "the same again")
	var checked := _run(CHECK, groves, [], forests)
	assert_eq(checked[0], 0, checked[1])
	assert_string_contains(checked[1], "2 of the 2 gates with a road that has them are lit")
	# A town may have a dark gate, where there is no room, as long as another is lit. The road also ends at the town at x = 540 and x = -540 here, where no lamps are.
	var with_gates := func(west: Variant, middle: Variant, east: Variant, crossings := []) -> Array:
		_write("land/ground/roads.json", {"roads": [road.call(0, 196, west, null, "main", crossings), road.call(195, 76, null, middle), road.call(270, 271, middle, east, "main", crossings), road.call(150, 46, null, null, "lesser")]})
		return _run(CHECK, groves, [], forests)
	checked = with_gates.call(null, "town", "town")
	assert_eq(checked[0], 0, checked[1])
	assert_string_contains(checked[1], "2 of the 3 gates with a road that has them are lit; the dark ones are of town")
	checked = with_gates.call("town", null, "town")
	assert_eq(checked[0], 1, "no gate is lit")
	assert_string_contains(checked[1], "no gate of town has a lamp tree")
	checked = with_gates.call("town", null, "town", [{"kind": "bridge", "over": "river", "span": 6.0, "at": [540, ROAD_Z]}, {"kind": "bridge", "over": "river", "span": 6.0, "at": [-540, ROAD_Z]}])
	assert_eq(checked[0], 0, checked[1])
	assert_string_contains(checked[1], "0 of the 0 gates")

	groves.lamps["sound"] = []
	assert_string_contains(_plant(groves, 2, [], forests)[1], "kinds that are sound")
	groves.lamps["sound"] = ["lamptree"]
	groves.lamps["along"] = ["canal"]
	assert_string_contains(_plant(groves, 2, [], forests)[1], "lamps (along) has an unknown canal")
	FileAccess.open(land, FileAccess.WRITE).store_string(roads_before)
	layout.settlements[1].erase("kind")
	_write("layout.json", layout)
	assert_eq(_build(_forests(), 2, ["--world", _scratch("land")] as Array[String])[0], 0, "the others go by the forest without those kinds")


## Where a forest thins out they stand among what is left of it, and on none of its land that people cleared (#440, #442).
func test_they_fit_the_borders_of_a_forest_and_the_land_that_people_cleared_in_it() -> void:
	if not _has_land():
		return
	_write("clearings.json", {
		"forests": {"wood": {"parts": {"open": "common", "felled": "felled"}, "takes": {"old": [0.0, 1.0]}}}, "stumps": {"oak": "oak_sawn", "birch": "beech_sawn"},
		"settlements": {"hamlet": {"opens": [10, 60], "cuts": 200, "fells": 0.8, "ages": {"felled": 1.0}}}})
	var forests := _worked_forest()
	var built := _build(forests, 2, ["--world", _scratch("land")] as Array[String])
	assert_eq(built[0], 0, built[1])
	var forest := _standing(true)
	var groves := _groves()
	groves.regions.mead.parts.copses["woods"] = {"each": 24, "kinds": {"clump": 1.0}}
	groves.near_forests.within = 400
	built = _run(GROVES, groves, ["--jobs", "2", "--godot", OS.get_executable_path()] as Array[String], forests)
	assert_eq(built[0], 0, built[1])
	assert_true(_standing(true) == forest, "the trees of the forest stay as they are")
	var field: TreeField = autofree(TreeField.open(_scratch("land")))
	var of_forest: Array[Vector2] = []
	var others: Array[Vector2] = []
	var on_cleared := 0
	for tree in field.count():
		var at := field.transform_of(tree).origin
		if KINDS.has(field.kind_of(tree)):
			others.append(_flat(at))
			on_cleared += int(field.parts.at(at) in ["common", "felled"])
		elif at.x > EDGE:
			of_forest.append(_flat(at))
	assert_gt(others.size(), 100)
	assert_gt(of_forest.size(), 20, "groups and single trees of the forest stand in the open land")
	assert_eq(on_cleared, 0, "nothing is planted where people cleared the wood")
	var among := 0
	for at: Vector2 in of_forest:
		var nearest := others.reduce(func(least: float, other: Vector2) -> float: return minf(least, at.distance_to(other)), INF) as float
		among += int(nearest < 20.0)
		if nearest < 1.5:
			fail_test("one stands in a tree of the forest at %s" % at)
	assert_gt(among, 5, "they stand among those that are left there")
	var checked := _run(CHECK, groves, [], forests)
	assert_eq(checked[0], 0, checked[1])
	# The others go by the forest without all that.
	DirAccess.remove_absolute(_scratch("clearings.json"))
	DirAccess.remove_absolute(_scratch("land/trees/raw/trees.json"))
