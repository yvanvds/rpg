extends "res://tests/assets/worldgen_trees_test.gd"
## The parts of a forest (#424) and the glades in them (#423), as tools/worldgen/build_trees.py lays them out: the trees and the ground go by them. See worldgen_trees_test.gd.


## The part of the wood that is placed by hand: x, z and how far it reaches. It is smaller than a piece of the others may be.
const HEART := Vector3(-60, 20, 75)


## The wood in two parts that share it, and one placed by hand (#424). Their borders are sharp, so that one knows what belongs to which.
func _in_parts() -> Dictionary:
	var forests := _forests()
	forests.forests.wood.layers.append({"id": "briars", "pitch": 1.5, "share": 0.95, "apart": 0.8, "kinds": {"bramble": 1.0}, "groups": [20, 0.0, 0.0]})
	forests.kinds["bramble"] = {"crown": 1.1, "free": 1.25, "size": [0.75, 1.2]}
	forests.forests.wood["parts"] = {
		"halls": {"share": 0.6, "sharp": true, "palette": "northfirs.wintermother", "likes": {"by_road": -2.0, "by_sea": 1.0}, "layers": {"old": {"kinds": {"oak_tall": 1.0}}},
			"ground": {"favours": {"leaf_wood": 2.0, "grassland": -4.0}}},
		"thicket": {"share": 0.4, "sharp": true, "layers": {"young": {"kinds": {"hazel": 1.0}}, "briars": {"groups": [1.0, 1.0]}},
			"ground": {"favours": {"grassland": 9.0}}, "bears": {"grassland": 1.0}},
		"heart": {"at": [[HEART.x, HEART.y, HEART.z]], "layers": {"old": {"larger": 1.4, "kinds": {"oak_tall": 1.0}}}},
	}
	return forests


func test_a_forest_has_parts_and_what_one_leaves_out_does_not_grow_in_it() -> void:
	if not _has_world():
		return
	var built := _build(_in_parts())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var read := func(file: String) -> PackedByteArray: return FileAccess.get_file_as_bytes(_scratch("world").path_join(file))
	var parts: PackedByteArray = read.call("trees/parts.bin")
	var trees: PackedByteArray = read.call("trees/trees.bin")
	assert_true(FileAccess.file_exists(_scratch("world/parts/wood.jpg")), "a map to look at")
	var field := _trees()
	assert_eq(field.parts.at(Vector3(HEART.x, 0, HEART.y)), "heart", "the one that was placed by hand")
	assert_eq(field.parts.at(Vector3(508, 0, 0)), "", "none far outside the wood")
	assert_eq(field.parts.forest_of(1), "wood")
	_check_the_parts_are_places(field)

	var of_part := {"halls": ["oak_tall"], "thicket": ["hazel", "bramble"], "heart": ["oak_tall"]}
	var found := {}
	var nearest := INF
	for tree in field.count():
		var stands := field.transform_of(tree)
		var part := _middle_of(field.parts, stands.origin)
		if part.is_empty():
			continue
		var kind := field.kind_of(tree)
		found.get_or_add(part, {})[kind] = found[part].get(kind, 0) + 1
		if part == "heart":
			assert_gt(stands.basis.get_scale().x, 1.2, "larger ones than elsewhere")
		elif kind == "bramble":
			for other in field.near(stands.origin, 2.6, "bramble"):
				if other != tree:
					var sizes := stands.basis.get_scale().x + field.transform_of(other).basis.get_scale().x
					nearest = minf(nearest, field.transform_of(other).origin.distance_to(stands.origin) - 1.25 * sizes)
	for part: String in of_part:
		var kinds: Array = found.get(part, {}).keys()
		kinds.sort()
		of_part[part].sort()
		assert_eq(kinds, of_part[part], "only what the %s names: %s" % [part, found.get(part)])
	assert_gt(found.thicket.bramble, 1000, "thick with brambles")
	_check_a_part_has_its_own_colours(field)
	assert_between(nearest, -0.1, 0.5, "but between any two one gets through")

	assert_eq(_build(_in_parts(), 1)[0], 0)
	assert_true(read.call("trees/parts.bin") == parts and read.call("trees/trees.bin") == trees, "the same seed gives the same parts and trees")
	_check_the_ground_goes_by_them()
	var other := _in_parts()
	other.forests.wood.seed = 6
	assert_eq(_build(other)[0], 0)
	assert_true(read.call("trees/parts.bin") != parts, "another seed gives others")
	OS.execute("rm", PackedStringArray(["-r", _scratch("world/trees")]))
	built = _build(_in_parts(), 2, ["--only-parts"])
	assert_eq(built[0], 0, built[1])
	assert_true(FileAccess.file_exists(_scratch("world/parts/parts.json")), "the parts alone")
	assert_false(DirAccess.dir_exists_absolute(_scratch("world/trees")))
	# For the other tests there are none.
	assert_eq(_build(_forests())[0], 0)
	assert_eq(_trees().parts.count(), 0)


## The halls have a palette of their own (#413), ice blue, and the heart has that of the forest.
func _check_a_part_has_its_own_colours(field: TreeField) -> void:
	var blue := {"halls": 0, "heart": 0}
	var all := {"halls": 0, "heart": 0}
	for tree in field.count():
		var part := _middle_of(field.parts, field.transform_of(tree).origin)
		if blue.has(part):
			all[part] += 1
			blue[part] += int(field.leaves_of(tree).z > field.leaves_of(tree).x)
	assert_gt(all.heart, 5)
	assert_eq(blue, {"halls": all.halls, "heart": 0})


## What lies by the sea is worked out from the coarse map: all of it near the coast, and none far inland (#413).
func test_the_land_by_the_sea() -> void:
	if not _has_world():
		return
	var output := []
	OS.execute(_python(), PackedStringArray(["-B", "-c", "\n".join(PackedStringArray([
		"import json, sys, types; sys.path.insert(0, sys.argv[1])",
		"import numpy as np, forest_parts, grids, paint",
		"sea = np.zeros((128, 128), bool); sea[:, :20] = True",
		"painter = types.SimpleNamespace(sea=sea, pixel=16.0, size=2048.0)",
		"painter._coarse_at = types.MethodType(paint.Painter._coarse_at, painter)",
		"grid = grids.Grid(-1000.0, 0.0, 100.0, 20)",
		"found = [forest_parts.by_sea(painter, grid)[0].tolist()]",
		"painter.sea = np.zeros_like(sea)",
		"print(json.dumps(found + [forest_parts.by_sea(painter, grid).max()]))"])), ProjectSettings.globalize_path("res://tools/worldgen")]), output, true)
	var found: Variant = JSON.parse_string("".join(output).strip_edges())
	assert_true(found is Array, "".join(output))
	if found is Array:
		# The coast is at x = -704, and the places are 100 m apart.
		assert_eq(found[0][3], 1.0, "on the beach")
		assert_eq(found[0][5], 1.0, "and 200 m from it")
		assert_between(found[0][7], 0.05, 0.95, "less at 400 m")
		assert_eq(found[0][10], 0.0, "and nothing at 700 m")
		assert_eq(found[1], 0.0, "nor in a world without a sea")


## No confetti: each has about the share of the wood that it was given, in pieces that are places.
func _check_the_parts_are_places(field: TreeField) -> void:
	var counts := {}
	var changes := 0
	for z in range(-440, 441, 8):
		var last := -1
		for x in range(-440, 321, 8):
			var number := field.parts.number_at(x, z)
			var id := field.parts.id_of(number)
			counts[id] = counts.get(id, 0) + 1
			changes += int(number != last)
			last = number
	assert_between(counts.halls / float(counts.halls + counts.thicket), 0.5, 0.7, "%s" % counts)
	assert_lt(changes / 111.0, 6.0, "on a line of 760 m")


## What build_regions.py paints with the parts, and without them.
func _check_the_ground_goes_by_them() -> void:
	var output := []
	OS.execute(_python(), PackedStringArray(["-B", "-c", "\n".join(PackedStringArray([
		"import json, sys; sys.path.insert(0, sys.argv[1])",
		"import numpy as np, build_regions, grids, paint, tiles",
		"build_regions._tiles = tiles.Tiles.built(sys.argv[2] + '/ground')[0]",
		"found = {}",
		"for with_parts in (True, False):",
		"    painter = paint.Painter(sys.argv[2], with_parts=with_parts); parts = painter.parts or parts",
		"    grid = grids.Grid(-448.0, -448.0, 2.0, 300); x, z = grid.places()",
		"    control = painter.paint(grid, build_regions.ground_at(grid.grown(painter.margin)))[0]",
		"    for name in ('halls', 'thicket'):",
		"        here = parts.at('wood', x, z) == parts.number('wood', name)",
		"        found[f'{name} {with_parts}'] = float((control[here] >> np.uint32(27) == paint.NUMBER['grassland']).mean())",
		"print(json.dumps(found))"])), ProjectSettings.globalize_path("res://tools/worldgen"), _scratch("world")]), output, true)
	var grass: Variant = JSON.parse_string("".join(output).strip_edges())
	assert_true(grass is Dictionary, "".join(output))
	if grass is Dictionary:
		assert_gt(grass["thicket True"], 0.6, "%s" % grass)
		assert_lt(grass["halls True"], 0.02)
		assert_lt(grass["thicket False"], 0.5, "and without the parts it is as ever")


func test_in_a_glade_no_tree_stands_but_one_that_is_meant_to() -> void:
	if not _has_world():
		return
	var built := _build(_with_glades())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var read := func(file: String) -> PackedByteArray: return FileAccess.get_file_as_bytes(_scratch("world").path_join(file))
	var once := [read.call("trees/trees.bin"), read.call("trees/glades.bin"), read.call("parts/glades.json")]
	var field := _trees()
	var glades := field.parts.glades
	var counts := {}
	var meant := {}
	for glade in glades:
		counts[glade.kind] = counts.get(glade.kind, 0) + 1
		var at := Vector3(glade.x, 0, glade.z)
		assert_eq(field.parts.at(at), "wood", "it lies in a part")
		assert_eq(field.parts.glade_at(at), glade.kind)
		assert_gt(field.near(at, 2.0 * glade.size + 8.0).size(), 20, "with the wood round it")
		if glade.kind == "oak_lawn":
			for tree in field.near(at, 0.5 * glade.size, "oak_tall"):
				meant[tree] = true
				assert_gt(field.transform_of(tree).basis.get_scale().x, 1.3, "a large one")
		if glade.kind == "brookside":
			assert_lt(absf(glade.z - BROOK_Z), 10.0)
		_check_a_glade_lies_in_closed_wood(glade)
		for other in glades:
			if other != glade:
				assert_gt(at.distance_to(Vector3(other.x, 0, other.z)), 50.0 + glade.size, "far from the next")
	assert_gt(counts.get("lawn", 0), 2, "%s" % counts)
	assert_gt(counts.get("oak_lawn", 0), 1, "%s" % counts)
	assert_gt(counts.get("brookside", 0), 0, "%s" % counts)
	assert_eq(meant.size(), counts.get("oak_lawn", 0), "one oak in each of those")
	assert_eq(field.parts.glade_at(Vector3(HAND.x, 0, HAND.y)), "lawn", "the one that was placed by hand")
	var strays := PackedStringArray()
	for tree in field.count():
		var stands := field.transform_of(tree).origin
		if not meant.has(tree) and not _glade_round(field.parts, stands).is_empty():
			strays.append("%s at %s" % [field.kind_of(tree), stands])
	assert_eq(strays.slice(0, 4), PackedStringArray(), "none of any layer in a glade")

	assert_eq(_build(_with_glades(), 1)[0], 0)
	assert_true([read.call("trees/trees.bin"), read.call("trees/glades.bin"), read.call("parts/glades.json")] == once, "the same seed gives the same glades and trees")
	_check_there_is_grass_in_them()
	_check_the_rest_of_the_wood_is_as_without_them(field)
	var other := _with_glades()
	other.forests.wood.seed = 6
	assert_eq(_build(other)[0], 0)
	assert_true(read.call("trees/glades.bin") != once[1], "another seed gives others")
	# For the other tests there are none.
	assert_eq(_build(_forests())[0], 0)
	assert_eq(_trees().parts.glades.size(), 0)


## The kind of the glade at [param place], if it is also 3 m all round it, for the map is no finer; or "".
func _glade_round(parts: ForestParts, place: Vector3) -> String:
	for i in 8:
		if parts.glade_at(place + 3.0 * Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 8.0)).is_empty():
			return ""
	return parts.glade_at(place)


func _check_a_glade_lies_in_closed_wood(glade: Dictionary) -> void:
	var at := Vector2(glade.x, glade.z)
	assert_gt(at.distance_to(Vector2(LAKE.x, LAKE.y)), LAKE.z + glade.size, "not by the lake")
	assert_gt(absf(at.y - RIVER_Z), RIVER_BANKS + glade.size, "nor by the river")
	assert_gt(at.distance_to(Vector2(HAMLET.x, HAMLET.y)), HAMLET.z + glade.size, "nor by a hamlet")
	assert_lt(at.x, WOOD_X - glade.size, "nor at the edge of the wood")
	assert_false(at.x > WALL.x and at.x < WALL.y, "nor on the wall")


func _check_there_is_grass_in_them() -> void:
	var output := []
	OS.execute(_python(), PackedStringArray(["-B", "-c", "\n".join(PackedStringArray([
		"import json, sys; sys.path.insert(0, sys.argv[1])",
		"import numpy as np, build_regions, glades, grids, paint, tiles",
		"build_regions._tiles = tiles.Tiles.built(sys.argv[2] + '/ground')[0]",
		"painter = paint.Painter(sys.argv[2], with_parts=True)",
		"grid = grids.Grid(-448.0, -448.0, 2.0, 390)",
		"control = painter.paint(grid, build_regions.ground_at(grid.grown(painter.margin)))[0]",
		"grass = control >> np.uint32(27) == paint.NUMBER['grassland']",
		"outside = glades.read(sys.argv[2]).over(grid)[0]",
		"print(json.dumps([float(grass[outside < -4.0].mean()), float(grass[outside > 4.0].mean())]))"])),
		ProjectSettings.globalize_path("res://tools/worldgen"), _scratch("world")]), output, true)
	var grass: Variant = JSON.parse_string("".join(output).strip_edges())
	assert_true(grass is Array, "".join(output))
	if grass is Array:
		# The brook has banks.
		assert_gt(grass[0], 0.85, "%s" % [grass])
		assert_lt(grass[1], 0.6, "%s" % [grass])


## Which trees stand well away from any glade does not go by those.
func _check_the_rest_of_the_wood_is_as_without_them(field: TreeField) -> void:
	var glades := field.parts.glades
	var far := func(at: Vector3) -> bool:
		return glades.all(func(glade: Dictionary) -> bool: return Vector2(at.x - glade.x, at.z - glade.z).length() > 2.0 * glade.size + 40.0)
	var forests := _with_glades()
	forests.forests.wood.erase("glades")
	forests.forests.wood.parts.wood.erase("glades")
	assert_eq(_build(forests)[0], 0)
	var without := {}
	for place in _places(_trees()).filter(far):
		without[place] = true
	var places := _places(field).filter(far)
	var same := places.filter(func(at: Vector3) -> bool: return without.has(at)).size()
	assert_gt(without.size(), 1000)
	assert_gt(same, 0.995 * maxi(without.size(), places.size()), "%d of %d and %d" % [same, places.size(), without.size()])
