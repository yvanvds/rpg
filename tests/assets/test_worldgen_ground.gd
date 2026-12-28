extends GutTest
## The detailed ground (#265; docs/design/world-building.md, "The detailed
## ground"): tools/worldgen/build_ground.py makes the same tiles whatever the
## number built at once, neighbours have the same heights on their common edge,
## rivers lie in their beds, lakes hold water, the coast stays where the coarse
## map has it, the mountains keep their height (#266) and the pass can be walked. And tools/worldgen/check_ground.py finds what is wrong with a built
## ground. It uses a small island of its own, never the continent: the built world
## is output, which is checked by hand (#269). It needs the virtual environment
## of that chapter; without it (CI has none) its tests are pending.

const BUILD := "res://tools/worldgen/build_ground.py"
const CHECK := "res://tools/worldgen/check_ground.py"
const SMALL := "res://tests/fixtures/worldgen/layout.json"
const SCRATCH := "user://test_worldgen_ground/"
## The island is 4 x 4 of these.
const TILE := 1024
const TILES := 4
const PIXEL := 2.0
## Heights along a tile's edge.
const SIDE := 513

static var _built := {}


func before_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", _scratch("")]))
	DirAccess.make_dir_recursive_absolute(_scratch(""))


func after_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", _scratch("")]))


func _scratch(path: String) -> String:
	return ProjectSettings.globalize_path(SCRATCH).path_join(path)


func _venv() -> String:
	var venv := OS.get_environment("RPG_WORLDGEN_VENV")
	return venv if not venv.is_empty() else OS.get_environment("HOME").path_join(".cache/rpg-worldgen/ground")


## Whether the environment is there; when it isn't, the test is pending.
func _has_environment() -> bool:
	var found := OS.execute(_venv().path_join("bin/python"), PackedStringArray(["-c", "import landlab"])) == 0
	if not found:
		pending("there is no virtual environment with Landlab in " + _venv())
	return found


## Runs one of the tools: [exit code, combined output].
func _run(tool: String, args: Array, env: Array = []) -> Array:
	# -B: no __pycache__ in the project.
	var argv := PackedStringArray(env + ["python3", "-B", ProjectSettings.globalize_path(tool)])
	for item: String in args:
		argv.append(item)
	var output := []
	var code := OS.execute("env", argv, output, true)
	return [code, "".join(output)]


func _build(out: String, extra: Array, spec := ProjectSettings.globalize_path(SMALL)) -> Array:
	return _run(BUILD, ["--spec", spec, "--out", _scratch(out), "--tile", str(TILE)] + extra)


## Builds the whole island, once for all tests; returns whether that worked.
func _island() -> bool:
	if not _built.has("island"):
		_built.island = _build("island", ["--jobs", "4"])
	assert_eq(_built.island[0], 0, _built.island[1])
	return _built.island[0] == 0


func _check(out: String, extra: Array = []) -> Array:
	return _run(CHECK, ["--world", _scratch(out)] + extra)


func _bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(_scratch(path))


## A .npy file is a header, whose length is at byte 8, and then the raw values.
func _heights(out: String, tile: String) -> PackedFloat32Array:
	var bytes := _bytes("%s/ground/height_%s.npy" % [out, tile])
	return bytes.slice(10 + bytes.decode_u16(8)).to_float32_array()


func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(_scratch(path)))


## The height of the island nearest to (x, z).
func _height_at(tiles: Dictionary, x: float, z: float) -> float:
	var column := roundi((x + TILE * TILES / 2.0) / PIXEL)
	var row := roundi((z + TILE * TILES / 2.0) / PIXEL)
	var at := Vector2i(mini(column / (SIDE - 1), TILES - 1), mini(row / (SIDE - 1), TILES - 1))
	var tile := "x%dz%d" % [at.x, at.y]
	if not tiles.has(tile):
		tiles[tile] = _heights("island", tile)
	return tiles[tile][(row - at.y * (SIDE - 1)) * SIDE + column - at.x * (SIDE - 1)]


func test_neighbours_have_the_same_heights_on_their_common_edge() -> void:
	if not _has_environment() or not _island():
		return
	var tiles := {}
	for z in TILES:
		for x in TILES:
			tiles[Vector2i(x, z)] = _heights("island", "x%dz%d" % [x, z])
			assert_eq(tiles[Vector2i(x, z)].size(), SIDE * SIDE, "x%dz%d" % [x, z])
	var off := 0
	for at: Vector2i in tiles:
		for i in SIDE:
			if at.x + 1 < TILES:
				off += int(tiles[at][i * SIDE + SIDE - 1] != tiles[at + Vector2i.RIGHT][i * SIDE])
			if at.y + 1 < TILES:
				off += int(tiles[at][(SIDE - 1) * SIDE + i] != tiles[at + Vector2i.DOWN][i])
	assert_eq(off, 0, "heights that differ on a common edge")


func test_the_same_input_gives_the_same_bytes_whatever_the_number_at_once() -> void:
	if not _has_environment() or not _island():
		return
	# With every neighbour of x0z0, so that it is joined as on the island.
	var result := _build("again", ["--only", "x0z0", "--only", "x1z0", "--only", "x0z1", "--only", "x1z1", "--jobs", "2"])
	assert_eq(result[0], 0, result[1])
	assert_true(_bytes("again/ground/continent.npy") == _bytes("island/ground/continent.npy"), "the continent")
	for z in 2:
		for x in 2:
			var path := "ground/eroded/x%dz%d.npy" % [x, z]
			assert_true(_bytes("again/" + path) == _bytes("island/" + path), path)
	assert_eq(_json("again/ground/water.json").rivers, _json("island/ground/water.json").rivers)
	assert_false(FileAccess.file_exists(_scratch("again/ground/height_x3z3.npy")), "--only builds no other tile")

	# All of it from what is eroded, by one after another: joined, and with its brooks (#291).
	OS.execute("rm", PackedStringArray(["-rf", _scratch("again")]))
	OS.execute("cp", PackedStringArray(["-r", _scratch("island"), _scratch("again")]))
	var files := Array(DirAccess.get_files_at(_scratch("island/ground"))).filter(func(file: String) -> bool:
		return file.ends_with(".npy") and file != "continent.npy" or file == "water.json")
	assert_eq(files.size(), 3 * TILES * TILES + 4, "heights, drained and wetness, the points of the brooks and the roads, the small lakes, and water.json")
	for file: String in files:
		DirAccess.remove_absolute(_scratch("again/ground/" + file))
	result = _build("again", ["--jobs", "1"])
	assert_eq(result[0], 0, result[1])
	for file: String in files:
		assert_true(_bytes("again/ground/" + file) == _bytes("island/ground/" + file), file)

	# Again from the island's own files: nothing is eroded twice, unless forced. Not for a new
	# settlement either, which changes nothing of the ground (#381).
	var before := _bytes("island/ground/height_x2z1.npy")
	var settlements := """"settlements": [{"id": "village", "name": "Village", "kind": "town", "at": [-200, 150], "radius": 60,
			"people": ["human"], "others": [], "why": "A ford."}],"""
	var spec := FileAccess.open(_scratch("settled.json"), FileAccess.WRITE)
	# In its text: Godot reads every number as a float, and that is other input.
	spec.store_string(FileAccess.get_file_as_string(SMALL).replace("\"features\": [", settlements + "\"features\": ["))
	spec.close()
	result = _build("island", ["--only", "x2z1"], _scratch("settled.json"))
	assert_eq(result[0], 0, result[1])
	assert_false(result[1].contains("is eroded"), result[1])
	assert_true(_bytes("island/ground/height_x2z1.npy") == before, "x2z1, joined again")
	assert_eq(_json("island/map.json").settlements.size(), 1, "the settlement was in it")
	assert_eq(_build("island", ["--only", "x9z1"])[0], 2, "there is no such tile")


func test_rivers_lie_in_their_beds_and_lakes_hold_water() -> void:
	if not _has_environment() or not _island():
		return
	var water := _json("island/ground/water.json")
	var map := _json("island/map.json")
	var tiles := {}
	assert_eq(water.rivers.size(), map.rivers.size())
	for river: Dictionary in water.rivers:
		var uphill := 0
		var dry := 0
		for i in river.points.size():
			var point: Array = river.points[i]
			uphill += int(i > 0 and point[2] > river.points[i - 1][2])
			# The nearest height is up to 1.42 m further up, where the water of a steep brook is
			# higher too, by its fall there.
			var above: Array = river.points[maxi(i - 1, 0)]
			var fall := (float(above[2]) - float(point[2])) / maxf(Vector2(above[0] - point[0], above[1] - point[1]).length(), 0.01)
			dry += int(_height_at(tiles, point[0], point[1]) >= point[2] + 1.42 * fall)
		assert_eq(uphill, 0, "%s never runs uphill" % river.id)
		assert_eq(dry, 0, "%s lies below its water" % river.id)
	for lake: Dictionary in _json("island/map.json").lakes:
		var level: float = water.lakes.filter(func(l: Dictionary) -> bool: return l.id == lake.id)[0].level
		assert_almost_eq(level, float(lake.level), 0.06, lake.id)
	# The middle of the mere, whose shape is bent by at most some 640 m.
	assert_lt(_height_at(tiles, 650, 150), water.lakes[0].level, "the mere is under water in its middle")


func test_the_check_finds_nothing_wrong_and_then_what_is() -> void:
	if not _has_environment() or not _island():
		return
	var result := _check("island")
	assert_eq(result[0], 0, result[1])
	# That the mountains are as high as in the coarse map and the pass can be walked, too.
	for line: String in [" brooks, 0 roads, 2 lakes and 0 small ones, 0 problems", "PASSED: 16 tiles, 4 rivers, ", "Range \"spine\": ", "Pass \"gap\": at most "]:
		assert_string_contains(result[1], line)
	assert_false(result[1].contains("m square from"), "the Frostspine's square is not on this island")

	OS.execute("cp", PackedStringArray(["-r", _scratch("island"), _scratch("broken")]))
	# All of the ground 3 m higher: beds rise out of the water, and sea becomes land.
	for z in TILES:
		for x in TILES:
			_raise("x%dz%d" % [x, z], 3.0)
	# And one tile more than its neighbours.
	_raise("x1z2", 0.25)
	result = _check("broken")
	assert_eq(result[0], 1, result[1])
	for problem: String in ["tile x1z2: its edge is up to 0.250 m off from that of x2z2",
			"tile x1z1: its edge is up to 0.250 m off from that of x1z2", "river \"long_river\": it does not lie in a bed below its water",
			"river \"side_beck\": it does not lie in a bed", "lake \"mere\": ", "or more is under less than 0.6 m of water", "the coast: "]:
		assert_string_contains(result[1], problem)
	assert_false(result[1].contains("Traceback"), result[1])

	# Lower, water stands above the ground beside it.
	for z in TILES:
		for x in TILES:
			_raise("x%dz%d" % [x, z], -7.0)
	result = _check("broken")
	for problem: String in ["river \"long_river\": it has ground lower than its water beside it",
			"lake \"mere\": its water runs out over its shore"]:
		assert_string_contains(result[1], problem)

	DirAccess.remove_absolute(_scratch("broken/ground/height_x3z0.npy"))
	result = _check("broken")
	assert_eq(result[0], 1, result[1])
	assert_string_contains(result[1], "tile x3z0: it is not built")
	assert_eq(_check("no_world")[0], 2, "without a built ground")


## A river that gets narrower on its way, one that is as wide at its source as at its end, and
## one with a corner (#290); and what map.json does not have.
func test_the_check_finds_rivers_that_do_not_grow_or_turn_sharply() -> void:
	if not _has_environment() or not _island():
		return
	OS.execute("cp", PackedStringArray(["-r", _scratch("island"), _scratch("odd")]))
	var water := _json("odd/ground/water.json")
	var rivers := {}
	for river: Dictionary in water.rivers:
		rivers[river.id] = river.points
	rivers.long_river[200][3] -= 1.0
	for point: Array in rivers.tarn_beck:
		point[3] = 5.0
	rivers.side_beck[20][0] += 6.0
	var file := FileAccess.open(_scratch("odd/ground/water.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(water))
	file.close()
	var result := _check("odd")
	assert_eq(result[0], 1, result[1])
	for problem: String in ["river \"long_river\": it gets narrower or shallower downstream at 1 points",
			"river \"tarn_beck\": it is as wide at its source, 5.0 m, as at its end, 5.0 m", "river \"side_beck\": it turns sharply at ",
			"river \"side_beck\": it is not where map.json has it"]:
		assert_string_contains(result[1], problem)
	assert_false(result[1].contains("Traceback"), result[1])


func test_the_check_finds_mountains_that_are_too_low_or_too_steep() -> void:
	if not _has_environment() or not _island():
		return
	OS.execute("cp", PackedStringArray(["-r", _scratch("island"), _scratch("worn")]))
	# The mead is level: all of it can be walked.
	var result := _check("worn", ["--crop", "-300", "400", "400"])
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], "Of the 400 m square from (-300, 400), ")
	# The peaks cut off, and the north half in steps of 8 m.
	for z in TILES:
		for x in TILES:
			_change("worn", "x%dz%d" % [x, z], func(i: int, height: float) -> float:
				return minf(height, 200.0) + (8.0 if z < 2 and (i / SIDE) % 8 < 4 else 0.0))
	result = _check("worn", ["--crop", "-1000", "-1000", "900"])
	assert_eq(result[0], 1, result[1])
	for problem: String in ["the highest peak: it is 208 m, not within 5% of the coarse map's",
			"pass \"gap\": it is too steep to walk at ", "the mountains: "]:
		assert_string_contains(result[1], problem)
	assert_false(result[1].contains("Traceback"), result[1])


## Where the eroded ground comes up to a lake's level, its bed is no flat shoal just
## under the water (#274): only its edge is shallow, and it goes on rolling.
func test_a_lake_gets_deeper_away_from_its_shore() -> void:
	if not _has_environment():
		return
	var script := "\n".join(PackedStringArray([
		"import sys; sys.path.insert(0, sys.argv[1])",
		"import numpy as np, grids, layout, terrain, waters",
		"water = waters.Waters(terrain.World(layout.load(sys.argv[2]), 16.0))",
		"grid = grids.Grid(200.0, -300.0, 2.0, 451)",  # Round the mere, 12 m deep.
		"level, inside = max(water.lakes_at(grid), key=lambda lake: lake[1].max())",
		"def bed(height, at=grid): return water.shape(at, np.full(at.shape, height))",
		"high, low, still = level - bed(level + 5.0), level - bed(level - 24.0), np.isinf(water.banks(grid).most)",
		"far = inside > 40",
		"south, east = np.gradient(high, 2.0)",
		"print('edge', high[(inside > 0) & (inside < 2) & still].max() < 0.6, high[inside > 0].min() > 0.399)",
		"print('far', high[far].min() > 0.6, high[inside > 100].min() > 1.2, high[far].max() < 12)",
		"print('flat', (np.hypot(south, east) < 0.005)[far].mean() < 0.05)",
		"print('deep ground stays', np.abs(low - 24)[inside > 0].max() < 0.2)",
		"print('shore', ((level - high)[(inside <= 0) & (inside > -20) & still] >= level + 0.29).all())",
		# Another grid gives the same: so tiles fit together.
		"part = grids.Grid(500.0, 0.0, 2.0, 101)",
		"print('everywhere', np.array_equal(bed(level + 5.0, part), bed(level + 5.0)[150:251, 150:251]))",
	]))
	var output := []
	var code := OS.execute("env", PackedStringArray(["NUMBA_CACHE_DIR=" + _scratch("numba"), _venv().path_join("bin/python"),
			"-B", "-c", script, ProjectSettings.globalize_path("res://tools/worldgen"), ProjectSettings.globalize_path(SMALL)]), output, true)
	assert_eq(code, 0, output[0])
	for line: String in ["edge True True", "far True True True", "flat True", "deep ground stays True", "shore True", "everywhere True"]:
		assert_string_contains(output[0], line)


## What the erosion does with the ground before the water runs over it, and with
## its slopes (runoff.py): both must not show the directions of the grid.
func test_hollows_are_filled_and_slopes_slide_evenly_all_round() -> void:
	if not _has_environment():
		return
	var script := "\n".join(PackedStringArray([
		"import sys; sys.path.insert(0, sys.argv[1])",
		"import numpy as np, runoff",
		"z, x = np.mgrid[-100:101, -100:101]",
		"away = np.hypot(x, z)",
		# A pit in high ground: its sides slide to a cone, which is round.
		"cone = runoff.limit_slope(np.where(away < 1, 0, 1e4).astype(np.float32), 2.0, np.full(x.shape, 0.5, np.float32))",
		"off = (cone / np.maximum(away, 1))[(away > 20) & (away < 90)]",
		"print('cone', off.min() > 0.999, off.max() < 1.03)",
		# A bowl 5 m deep in a plain that falls off to the west by 1 cm a pixel.
		"ground = (10 + 0.01 * x - 5 * np.maximum(1 - away / 40, 0)).astype(np.float32)",
		"filled = runoff.fill(ground, x == -100, np.float32(0.002))",
		"print('bowl', (filled >= ground).all(), np.array_equal(filled[away > 45], ground[away > 45]), abs(filled[100, 100] - 9.68) < 0.1)",
	]))
	var output := []
	var code := OS.execute("env", PackedStringArray(["NUMBA_CACHE_DIR=" + _scratch("numba"), _venv().path_join("bin/python"),
			"-B", "-c", script, ProjectSettings.globalize_path("res://tools/worldgen")]), output, true)
	assert_eq(code, 0, output[0])
	assert_string_contains(output[0], "cone True True")
	assert_string_contains(output[0], "bowl True True True")


## A deep hollow in a plain is filled to its rim. Filled only in part, what is
## left would be drained through a gorge, whose sides are scarps (#273). In a
## range it is filled only in part, so that its valleys stay.
func test_a_deep_hollow_leaves_no_scarps_on_a_plain() -> void:
	if not _has_environment():
		return
	var script := "\n".join(PackedStringArray([
		"import sys; sys.path.insert(0, sys.argv[1])",
		"import numpy as np, erode, grids, layout, noise, terrain",
		"world = terrain.World(layout.load(sys.argv[2]), erode.COARSE)",
		# A plain at 60 m in the west of the island, and a pit of 45 m in it.
		"away = np.hypot(world.x + 500, world.z - 600)",
		"world.height += (60 - world.height) * noise.smoothstep((450 - away) / 200) - 45 * np.maximum(1 - away / 120, 0)",
		"erosion = erode.Erosion(world)",
		"grid = grids.over_world(erosion.size, erode.CONTINENT)",
		"height, (x, z) = erosion.continent(), grid.places()",
		"slope = np.degrees(np.arctan(np.hypot(*np.gradient(height, grid.pixel))))",
		"near = np.hypot(x + 500, z - 600) < 200",
		"print('plain', height[near].min() > 55, slope[near].max() < 10, height[near].min(), slope[near].max())",
		# The same pit on level ground, there and in the middle of the range.
		"grid = grids.over_world(erosion.size, erode.COARSE)",
		"for name, at in (('plain', (-500, 600)), ('range', (870, -540))):",
		"    away = np.hypot(*(v - w for v, w in zip(grid.places(), at)))",
		"    pit = (100 - 45 * np.maximum(1 - away / 120, 0)).astype(np.float32)",
		"    raised = (erosion.fill_hollows(pit, np.zeros(grid.shape, bool), grid) - pit).flat[pit.argmin()]",
		"    print('pit in the', name, raised > 40 if name == 'plain' else abs(raised - erode.HOLLOW) < 0.01, raised)",
	]))
	var output := []
	var code := OS.execute("env", PackedStringArray(["NUMBA_CACHE_DIR=" + _scratch("numba"), _venv().path_join("bin/python"),
			"-B", "-c", script, ProjectSettings.globalize_path("res://tools/worldgen"), ProjectSettings.globalize_path(SMALL)]), output, true)
	assert_eq(code, 0, output[0])
	for line: String in ["plain True True", "pit in the plain True", "pit in the range True"]:
		assert_string_contains(output[0], line)


func _raise(tile: String, metres: float) -> void:
	_change("broken", tile, func(_i: int, height: float) -> float: return height + metres)


## Gives each height of a tile what [change] makes of its index and itself.
func _change(out: String, tile: String, change: Callable) -> void:
	var path := "%s/ground/height_%s.npy" % [out, tile]
	var bytes := _bytes(path)
	var header := bytes.slice(0, 10 + bytes.decode_u16(8))
	var heights := _heights(out, tile)
	for i in heights.size():
		heights[i] = change.call(i, heights[i])
	var file := FileAccess.open(_scratch(path), FileAccess.WRITE)
	file.store_buffer(header)
	file.store_buffer(heights.to_byte_array())
	file.close()


func test_a_changed_layout_makes_the_other_tiles_old() -> void:
	if not _has_environment() or not _island():
		return
	OS.execute("cp", PackedStringArray(["-r", _scratch("island"), _scratch("changed")]))
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SMALL))
	layout.seed = int(layout.seed)  # Godot reads every number as a float.
	layout.features.filter(func(f: Dictionary) -> bool: return f.id == "spine")[0].height = 400
	var spec := _scratch("changed.json")
	var file := FileAccess.open(spec, FileAccess.WRITE)
	file.store_string(JSON.stringify(layout))
	file.close()
	var result := _build("changed", ["--only", "x2z1"], spec)
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], "15 other tiles are of an earlier layout or tool")
	result = _check("changed")
	assert_eq(result[0], 1, result[1])
	assert_string_contains(result[1], "tile x1z1: it is of an earlier layout or tool")
	assert_false(result[1].contains("tile x2z1: it is of an earlier"), result[1])


func test_wrong_settings_of_the_brooks_are_named() -> void:
	if not _has_environment():
		return
	var script := "\n".join(PackedStringArray([
		"import json, sys; sys.path.insert(0, sys.argv[1])",
		"import streams",
		"good = streams.read_settings()",
		"name = {'id': 'one', 'name': 'One', 'at': [0, 0]}",
		"for change in ({'rain': {'plains': 1}}, {'rill': good['stream'] + 1}, {'names': [name, name]}, None):",
		"    wrong = dict(good, **change) if change else {'rain': good['rain']}",
		"    json.dump(wrong, open(sys.argv[2], 'w'))",
		"    try:",
		"        streams.read_settings(sys.argv[2])",
		"        print('read')",
		"    except streams.SettingsError as error:",
		"        print(error)",
	]))
	var output := []
	var code := OS.execute("env", PackedStringArray(["NUMBA_CACHE_DIR=" + _scratch("numba"), _venv().path_join("bin/python"),
			"-B", "-c", script, ProjectSettings.globalize_path("res://tools/worldgen"), _scratch("streams.json")]), output, true)
	assert_eq(code, 0, output[0])
	for line: String in ["\"rain\" must have ", "a rill must need less water", "two names have the same id", "it has no names, rill, stream"]:
		assert_string_contains(output[0], line)
	assert_false(output[0].contains("read\n"), output[0])


func test_it_draws_the_relief_and_the_slope() -> void:
	if not _has_environment() or not _island():
		return
	for picture: String in ["relief", "slope"]:
		var image := Image.load_from_file(_scratch("island/ground/%s.jpg" % picture))
		assert_eq(image.get_size() if image else Vector2i.ZERO, Vector2i(SIDE, SIDE), picture)
	var tile := Image.load_from_file(_scratch("island/ground/tile_x1z1.jpg"))
	assert_eq(tile.get_size() if tile else Vector2i.ZERO, Vector2i(2 * SIDE, SIDE), "both of one tile, side by side")


func test_without_the_environment_it_says_where_the_setup_is() -> void:
	if OS.execute("python3", PackedStringArray(["-c", "import landlab"])) != 1:
		pending("python3 has Landlab itself, or there is no python3")
		return
	for tool: String in [BUILD, CHECK]:
		var result := _run(tool, [], ["RPG_WORLDGEN_VENV=" + _scratch("no_venv")])
		assert_eq(result[0], 2, result[1])
		assert_string_contains(result[1], "docs/design/world-building.md, \"The detailed ground\"")
		assert_false(result[1].contains("Traceback"), result[1])
