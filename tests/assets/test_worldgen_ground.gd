extends GutTest
## The detailed ground (#265; docs/design/world-building.md, "The detailed
## ground"): tools/worldgen/build_ground.py makes the same tiles whatever the
## number built at once, neighbours have the same heights on their common edge,
## rivers lie in their beds, lakes hold water and the coast stays where the coarse
## map has it. And tools/worldgen/check_ground.py finds what is wrong with a built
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


## Whether the environment is there; when it isn't, the test is pending.
func _has_environment() -> bool:
	var venv := OS.get_environment("RPG_WORLDGEN_VENV")
	if venv.is_empty():
		venv = OS.get_environment("HOME").path_join(".cache/rpg-worldgen/ground")
	var found := OS.execute(venv.path_join("bin/python"), PackedStringArray(["-c", "import landlab"])) == 0
	if not found:
		pending("there is no virtual environment with Landlab in " + venv)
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


func _check(out: String) -> Array:
	return _run(CHECK, ["--world", _scratch(out)])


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
	assert_true(_bytes("again/ground/height_x0z0.npy") == _bytes("island/ground/height_x0z0.npy"), "x0z0, joined to its neighbours")
	assert_true(_bytes("again/ground/water.json") == _bytes("island/ground/water.json"), "water.json")
	assert_false(FileAccess.file_exists(_scratch("again/ground/height_x3z3.npy")), "--only builds no other tile")

	# Again from the island's own files: nothing is eroded twice, unless forced.
	var before := _bytes("island/ground/height_x2z1.npy")
	result = _build("island", ["--only", "x2z1"])
	assert_eq(result[0], 0, result[1])
	assert_false(result[1].contains("is eroded"), result[1])
	assert_true(_bytes("island/ground/height_x2z1.npy") == before, "x2z1, joined again")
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
			dry += int(_height_at(tiles, point[0], point[1]) >= point[2])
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
	assert_string_contains(result[1], "PASSED: 16 tiles, 4 rivers, 2 lakes")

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
			"river \"side_beck\": it does not lie in a bed", "lake \"mere\": ", "the coast: "]:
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


func _raise(tile: String, metres: float) -> void:
	var path := "broken/ground/height_%s.npy" % tile
	var bytes := _bytes(path)
	var header := bytes.slice(0, 10 + bytes.decode_u16(8))
	var heights := _heights("broken", tile)
	for i in heights.size():
		heights[i] += metres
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
