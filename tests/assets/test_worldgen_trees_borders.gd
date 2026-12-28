extends "res://tests/assets/worldgen_trees_test.gd"
## How a forest goes over into the open land beside it, and one part of it into the next (#440; docs/design/world-building.md, "The borders"), as tools/worldgen/borders.py has it and
## build_trees.py grows it. See worldgen_trees_test.gd.

## Up to here the coarse map has wood in this world. The painted ground of the wood ends in patches, some 125 m to both sides of it, but this wood bears trees on grass too,
## as some parts of the Elderwood do: so with sharp borders it ends in a wall of trees at END_X, up to where a forest can go at all (forest_parts.ROUND).
const EDGE_X := -40.0
const END_X := 120.0
const EDGE := {"inside": 60.0, "outside": 60.0, "strays": 90.0, "lasts": {"young": [0.2, 1.0]}}
## West of this no bay of the edge reaches, and east of the other no group of trees.
const DEEP := -200.0
const FAR_OUT := 440.0
## A rock that is a landmark, right before the end of the wood.
const LANDMARK := Vector2(150.0, 0.0)
## The layer of the young ones, by their kinds.
const YOUNG: Array[String] = ["oak_young", "hazel"]


func before_all() -> void:
	super()
	wood_x = EDGE_X
	_write("rocks.json", {"landmarks": [{"id": "gate", "at": [LANDMARK.x, LANDMARK.y]}]})


## The wood of worldgen_trees_test.gd with hollow trees, dead wood, one with a name near its edge, and one part; [param edge] is what it says of its edge.
func _with_edge(edge: Dictionary) -> Dictionary:
	var forests := _with_fallen()
	forests.grounds["grassland"] = 1.0
	for kind: String in ["oak_hollow", "oak_hollow_low"]:
		forests.kinds[kind] = {"crown": 6.0, "free": 2.8, "size": [0.95, 1.1]}
	var wood: Dictionary = forests.forests.wood
	wood["hollow"] = {"apart": 45, "becomes": {"oak_tall": ["oak_hollow", "oak_hollow_low"]}}
	wood["named"] = [{"id": "old_one", "name": "Old One", "why": "it stands at the edge", "kind": "oak_tall", "at": [END_X - 40.0, -130.0], "size": 1.3}]
	wood["parts"] = {"wood": {"share": 1.0, "layers": {"old": {}, "young": {}, "briars": {}}, "fallen": wood.fallen, "hollow": {"each": 60, "kinds": {"oak_hollow": 1.0, "oak_hollow_low": 1.0}}}}
	wood["edge"] = edge
	return forests


## Of each kind where they stand.
func _by_place(field: TreeField) -> Dictionary:
	var found := {}
	for tree in field.count():
		found[_flat(field.transform_of(tree).origin)] = field.kind_of(tree)
	return found


func test_a_wood_thins_out_over_a_wide_zone_and_is_as_it_was_deeper_in() -> void:
	if not _has_world():
		return
	assert_eq(_build(_with_edge({}))[0], 0)
	var before := _by_place(_trees())
	var hollows := func() -> Array: return JSON.parse_string(FileAccess.get_file_as_string(_scratch("world/trees/trees.json"))).hollows.map(func(one: Dictionary) -> String: return one.id)
	var were: Array = hollows.call()
	var named := func() -> Array: return JSON.parse_string(FileAccess.get_file_as_string(_scratch("world/trees/trees.json"))).named
	var had_name: Array = named.call()
	assert_gt(were.size(), 5)
	assert_eq(had_name.size(), 1)

	var built := _build(_with_edge(EDGE.duplicate(true)))
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var field := _trees()
	var after := _by_place(field)
	assert_eq(hollows.call(), were, "the hollow trees are the same")
	assert_eq(named.call(), had_name, "and so is the one with a name")

	var other := 0
	var deep := 0
	for places: Dictionary in [before, after]:
		for place: Vector2 in places:
			if place.x < DEEP:
				deep += 1
				other += int(before.get(place) != after.get(place))
	assert_gt(deep, 1000)
	assert_eq(other, 0, "nothing is another deeper in the wood")

	# Nowhere is there a wall of trees with nothing before it.
	var walls_were := _walls(before)
	var walls := _walls(after)
	gut.p("a closed wood stands right beside open land at %d places, and before at %d" % [walls, walls_were])
	assert_gt(walls_were, 5)
	assert_lt(walls, walls_were / 3.0, "at far fewer places a closed wood stands right beside open land")

	var by_the_rock := func(places: Dictionary) -> int: return places.keys().filter(func(place: Vector2) -> bool: return place.distance_to(LANDMARK) < 44.0).size()
	assert_eq(by_the_rock.call(after), 0, "none stands round a landmark")
	assert_gt(by_the_rock.call(before), 0)

	# Outside of what was wood before stand some now, the farther the fewer, and more young ones than old.
	var beyond := {"old": PackedFloat32Array([0, 0, 0, 0, 0]), "young": PackedFloat32Array([0, 0, 0, 0, 0])}
	var stood := {}
	for place: Vector2 in before:
		if not YOUNG.has(before[place]):
			stood[Vector2i((place / 20.0).floor())] = stood.get(Vector2i((place / 20.0).floor()), []) + [place]
	for place: Vector2 in after:
		assert_true(place.x < FAR_OUT or before.get(place) == after[place], "none far out")
		var away := 99.0
		var cell := Vector2i((place / 20.0).floor())
		for x in range(-5, 6):
			for z in range(-5, 6):
				for other_place: Vector2 in stood.get(cell + Vector2i(x, z), []):
					away = minf(away, place.distance_to(other_place))
		if away > 15.0:
			beyond["young" if YOUNG.has(after[place]) else "old"][mini(int(away / 20.0), 4)] += 1.0
	gut.p("trees so many times 20 m from the old ones that stood before: %s" % [beyond])
	for layer: String in beyond:
		assert_gt(beyond[layer][1], 5.0, layer)
		assert_lt(beyond[layer][3] + beyond[layer][4], beyond[layer][1] + beyond[layer][2], layer)
	var all := func(layer: String) -> float: return Array(beyond[layer]).reduce(func(sum: float, some: float) -> float: return sum + some)
	assert_gt(all.call("young"), all.call("old"), "outside there are more young ones than old")
	_check_nothing_is_in_the_way(_places(field), -1)

	# What grows between them goes by the open land there.
	var open := 0
	for z in range(-440, 440, 8):
		assert_eq(field.parts.grows_by(DEEP, z), 1, "deep in the wood nothing changes")
		assert_eq(field.parts.grows_by(FAR_OUT, z), 0, "and out there it is open land")
		open += int(field.parts.grows_by(END_X - 20.0, z) == 0)
	assert_between(open, 10, 100, "at the edge in places the one and in places the other")
	_check_the_ground_goes_with_it()
	assert_eq(_build(_with_edge(EDGE.duplicate(true)), 1)[0], 0)
	assert_eq(_by_place(_trees()), after, "the same settings give the same trees")
	# For the other tests there is none.
	assert_eq(_build(_forests())[0], 0)


## At how many places a square of 24 m of closed wood lies beside one without an old tree, round the end of the wood where there are no houses.
func _walls(places: Dictionary) -> int:
	var many := {}
	for place: Vector2 in places:
		if not YOUNG.has(places[place]):
			var cell := Vector2i((place / 24.0).floor())
			many[cell] = many.get(cell, 0) + 1
	var some := many.values()
	some.sort()
	@warning_ignore("integer_division")
	var closed: int = some[some.size() / 2]
	var found := 0
	for x in range(0, floori(WALL.x / 24.0) - 1):
		for z in range(-18, 4):
			for to: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
				var one: int = many.get(Vector2i(x, z), 0)
				var other: int = many.get(Vector2i(x, z) + to, 0)
				found += int(mini(one, other) == 0 and maxi(one, other) >= 0.8 * closed)
	return found


## The leaves on the ground end as gradually as the trees do.
func _check_the_ground_goes_with_it() -> void:
	var found: Variant = _python_says([
		"import build_regions, grids, paint, tiles",
		"build_regions._tiles = tiles.Tiles.built(sys.argv[2] + '/ground')[0]",
		"found = []",
		"for with_edges in (True, False):",
		"    painter = paint.Painter(sys.argv[2], with_parts=True)",
		"    painter.edges = painter.edges if with_edges else None",
		"    maps = []",
		"    for x0 in (-500.0, -100.0, 260.0):",
		"        grid = grids.Grid(x0, -40.0, 2.0, 180)",
		"        control = painter.paint(grid, build_regions.ground_at(grid.grown(painter.margin)))[0]",
		"        maps.append(control >> np.uint32(27) == paint.NUMBER['leaf_wood'])",
		"    found.append(maps)",
		"a, b = found",
		"print(json.dumps([float((a[0] != b[0])[:, :150].mean()), [[float(some[i].mean()) for i in (0, 1, 2)] for some in found], float((a[1] != b[1]).mean())]))"])
	if not found is Array:
		return
	gut.p("leaves on the ground in the wood, at its edge and outside: %s, and by the land alone %s; %.2f of the edge is another" % [found[1][0], found[1][1], found[2]])
	assert_eq(found[0], 0.0, "deep in the wood the ground is what it was")
	assert_gt(found[1][0][0], 0.5)
	assert_lt(found[1][0][2], 0.1, "hardly any outside")
	assert_gt(found[2], 0.004, "and at the edge it is another in places")


## What prints JSON, by its lines; argv[2] is the world.
func _python_says(lines: Array[String]) -> Variant:
	var output := []
	OS.execute(_python(), PackedStringArray(["-B", "-c", "\n".join(PackedStringArray(["import json, sys; sys.path.insert(0, sys.argv[1])", "import numpy as np"] + lines)),
			ProjectSettings.globalize_path("res://tools/worldgen"), _scratch("world")]), output, true)
	var found: Variant = JSON.parse_string("".join(output).strip_edges())
	assert_not_null(found, "".join(output))
	return found


## A wood of two parts, of which each has a tree that the other hasn't.
func _of_two(sharp: bool) -> Dictionary:
	var forests := _forests()
	forests.forests.wood.layers = [{"id": "old", "pitch": 4.0, "share": 0.9, "apart": 0.7, "kinds": {"oak_tall": 1.0}}]
	forests.forests.wood["parts"] = {
		"oaks": {"share": 0.5, "sharp": sharp, "layers": {"old": {}}},
		"birches": {"share": 0.5, "sharp": sharp, "layers": {"old": {"kinds": {"birch": 1.0}}}},
	}
	return forests


func test_two_parts_go_over_into_each_other_unless_people_made_the_border() -> void:
	if not _has_world():
		return
	var strays := {}
	for sharp: bool in [false, true]:
		var built := _build(_of_two(sharp))
		assert_eq(built[0], 0, built[1])
		if built[0] != 0:
			return
		var field := _trees()
		# How far beyond the border the trees of a part stand.
		var beyond := PackedFloat32Array()
		var count := 0
		for tree in field.count():
			var at := field.transform_of(tree).origin
			var mine := "oaks" if field.kind_of(tree) == "oak_tall" else "birches"
			if absf(at.x) > 440.0 or absf(at.z) > 440.0 or at.x > EDGE_X - 100.0:
				continue
			count += 1
			if field.parts.at(at) != mine:
				beyond.append(_away_from(field.parts, at, mine))
		assert_gt(count, 1500)
		beyond.sort()
		strays[sharp] = beyond
	gut.p("%d trees stand in the other part, up to %.0f m, and with a sharp border %d, up to %.0f m" % [strays[false].size(), strays[false][-1], strays[true].size(), strays[true][-1]])
	assert_lt(strays[true][-1], 15.0, "by a sharp border they stand no farther than some metres")
	assert_lt(strays[false][-1], 80.0, "but not anywhere")
	var far := func(away: float) -> bool: return away > 15.0
	assert_gt(Array(strays[false]).filter(far).size(), 12, "and by the others much farther")
	assert_eq(Array(strays[true]).filter(far).size(), 0)
	# For the other tests there are none.
	assert_eq(_build(_forests())[0], 0)


## Metres from a place to the nearest of the part [param id], about.
func _away_from(parts: ForestParts, place: Vector3, id: String) -> float:
	for away in range(4, 120, 4):
		for i in 24:
			if parts.at(place + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 24.0) * away) == id:
				return away
	return 120.0


## Toward anything with a shape a wood can thin out, over as many metres as one asks for (#442).
func test_a_wood_gives_way_to_any_shape_with_a_width_of_its_own() -> void:
	if not _has_world():
		return
	var found: Variant = _python_says([
		"import borders, grids",
		"grid = grids.Grid(0.0, 0.0, 4.0, 251); x, z = grid.places()",
		"thinning = borders.Thinning(grid, 5)",
		"thinning.toward(np.hypot(x - 500.0, z - 500.0) - 100.0, 300.0, 40.0)",
		"round = [float(thinning.at(np.array([500.0 + at]), np.array([500.0]))[0]) for at in (0, 140, 200, 270, 340, 401)]",
		"at = np.random.default_rng(1).random((2, 40000)) * 1000.0",
		"away = np.hypot(*(at - 500.0)) - 100.0",
		"def left(channel, lasts):",
		"    stays = thinning.stays(*at, channel, lasts)",
		"    return [float(stays[(away >= near) & (away < near + 60.0)].mean()) for near in (-60, 60, 120, 180, 240, 320)]",
		"old, young = left('old', (0.0, 0.7)), left('young', (0.3, 1.0))",
		"thinning.toward(x, 200.0, 50.0)",
		"print(json.dumps([round, old, young, [float(thinning.at(np.array([v]), np.array([500.0]))[0]) for v in (20.0, 125.0, 500.0)]]))"])
	if not found is Array:
		return
	assert_almost_eq(found[0][0], 1.0, 0.001)
	assert_almost_eq(found[0][1], 1.0, 0.01, "gone up to 40 m from it")
	for i in 5:
		assert_gte(found[0][i] + 0.0001, found[0][i + 1], "and ever less farther away")
	assert_between(found[0][3], 0.4, 0.6, "half way")
	assert_almost_eq(found[0][5], 0.0, 0.001, "and nothing from 300 m on")
	for left: Array in [found[1], found[2]]:
		assert_eq([left[0], left[5]], [0.0, 1.0], "%s" % [left])
		for i in 5:
			assert_lte(left[i], left[i + 1] + 0.05, "%s" % [left])
	assert_gt(found[2][1], found[1][1] + 0.05, "the young ones stay longer than the old: %s" % [found])
	assert_almost_eq(found[3][0], 1.0, 0.001, "to two shapes at once")
	assert_between(found[3][1], 0.4, 0.6)
	assert_almost_eq(found[3][2], 1.0, 0.001, "and the first counts still")


func test_what_is_wrong_with_the_settings_is_said() -> void:
	if not _has_world():
		return
	for wrong: Array in [[{"inside": 40, "layers": {}}, "layers"], [{"lasts": {"moss": [0, 1]}}, "moss"], [{"lasts": {"old": [0.5, 0.2]}}, "lasts"], [{"grounds": {"cheese": 1}}, "cheese"], [{"rim": {"moss": {}}}, "moss"]]:
		var built := _build(_with_edge(wrong[0]))
		assert_eq(built[0], 2, "%s" % [wrong])
		assert_string_contains(built[1], wrong[1])


func test_the_plants_go_over_as_wide_as_the_bushes_between_them() -> void:
	var shader := FileAccess.get_file_as_string("res://scenes/world/grass_tufts.glsl")
	var tool := FileAccess.get_file_as_string("res://tools/worldgen/stands.py")
	assert_eq(shader.get_slice("const float BORDER = ", 1).get_slice(";", 0).to_float(), tool.get_slice("\nBORDER_OF_PLANTS = ", 1).get_slice(" ", 0).to_float())
	assert_eq(FileAccess.get_file_as_string("res://tools/worldgen/borders.py").get_slice("\nOPEN = ", 1).get_slice(" ", 0).to_int(), ForestParts.OPEN)
