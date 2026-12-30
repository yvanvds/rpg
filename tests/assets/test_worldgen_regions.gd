extends GutTest
## The ground's regions for Terrain3D (#267; docs/design/world-building.md, "The
## ground's regions"): tools/worldgen/build_regions.py gives the heights of the
## ground back, paints each biome with its ground, steep ground with rock, beaches
## with sand and river beds with stones, and leaves deep sea out. And
## tools/worldgen/check_regions.gd finds what is wrong with built regions. On the same
## ground, tools/worldgen/build_water.py makes the lakes and rivers (#268), which end
## inside their banks. It uses a
## small island of its own, whose ground is the coarse map with the water cut in,
## without the erosion, which would take minutes; never the continent, which is
## output and is checked by hand (#269). It needs the virtual environment of "The
## detailed ground"; without it (CI has none) its tests are pending.

const BuiltRegions := preload("res://tools/worldgen/built_regions.gd")
const BUILD := "res://tools/worldgen/build_regions.py"
const BuiltWater := preload("res://tools/worldgen/built_water.gd")
const WATER := "res://tools/worldgen/build_water.py"
const CHECK := "res://tools/worldgen/check_regions.gd"
const SMALL := "res://tests/fixtures/worldgen/layout.json"
const SCRATCH := "user://test_worldgen_regions/"
## The island is 2 x 2 tiles of these, and 8 x 8 regions of 512 m.
const TILE := 2048
const VERTICES := 1025
const PIXEL := 2.0
## Pixels along the coarse map, and metres each.
const COARSE := 256
const COARSE_PIXEL := 16.0
const HALF := 2048.0
## A plateau in the grassland of the south, with sides of 60 degrees.
const PLATEAU := Vector2(-380, 1130)
## Along this line, over all of the island, runs a rill (#291).
const RILL_Z := 960.0

static var _built := []

var _heights := {}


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


## Runs a program: [exit code, combined output].
func _run(program: String, args: Array) -> Array:
	var output := []
	var code := OS.execute(program, PackedStringArray(args), output, true)
	return [code, "".join(output)]


func _build(world: String, extra: Array = []) -> Array:
	return _run("python3", ["-B", ProjectSettings.globalize_path(BUILD), "--world", _scratch(world), "--godot", OS.get_executable_path()] + extra)


func _check(world: String) -> Array:
	return _run(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", CHECK, "--", "--world", _scratch(world)])


## Makes the island and its regions, once for all tests; returns whether they are
## there. Without the environment the test is pending.
func _island() -> bool:
	if _built.is_empty():
		if _run(_venv().path_join("bin/python"), ["-c", "import landlab"])[0] != 0:
			pending("there is no virtual environment with Landlab in " + _venv())
			return false
		_built = _run(_venv().path_join("bin/python"), ["-B", "-c", "\n".join(PackedStringArray([
			"import json, os, sys; sys.path.insert(0, sys.argv[1])",
			"import numpy as np, build_world, grids, layout, terrain, tiles, waters",
			"spec, out = layout.load(sys.argv[2]), sys.argv[3]",
			# Its peaks are too low for snow, and too steep.
			"spec.update(rock_above=110, snow_above=170)",
			"world = terrain.World(spec, 16.0)",
			"build_world.write(world, spec, out)",
			"os.makedirs(os.path.join(out, 'ground'))",
			"island = tiles.Tiles(os.path.join(out, 'ground'), spec['size'], %d.0, %f)" % [TILE, PIXEL],
			"water, coarse = waters.Waters(world), grids.Layer(grids.over_world(spec['size'], 16.0), world.height)",
			"for name in island.names():",
			"    grid = island.grid(name)",
			"    x, z = grid.places()",
			"    rise = 40 * np.clip((100 - np.hypot(x - %f, z - %f)) / 23, 0, 1)" % [PLATEAU.x, PLATEAU.y],
			"    tiles.save(island.height_path(name), (water.shape(grid, coarse.at(grid)) + rise).astype(np.float32))",
			# No brooks (test_worldgen_delta.gd has those), but a rill along the row at RILL_Z.
			"json.dump(water.describe() | {'streams': []}, open(os.path.join(out, 'ground', 'water.json'), 'w'))",
			"np.save(os.path.join(out, 'ground', 'streams.npy'), np.zeros((0, 5), np.float32))",
			"json.dump({'roads': []}, open(os.path.join(out, 'ground', 'roads.json'), 'w'))",
			"np.save(os.path.join(out, 'ground', 'roads.npy'), np.zeros((0, 4), np.float32))",
			"for name in island.names():",
			"    drained = np.where(island.grid(name).places()[1] == %f, np.float32(20000), np.float32(0))" % RILL_Z,
			"    tiles.save(os.path.join(out, 'ground', f'drained_{name}.npy'), drained)",
			"    tiles.save(os.path.join(out, 'ground', f'wetness_{name}.npy'), (drained > 0).astype(np.uint8) * np.uint8(255))",
			"json.dump({'size': spec['size'], 'tile': %d, 'pixel': %f, 'sea_level': 0.0, 'input': 'made_up'," % [TILE, PIXEL],
			"           'tiles': {name: 'made_up' for name in island.names()}}, open(os.path.join(out, 'ground', 'ground.json'), 'w'))",
		])), ProjectSettings.globalize_path("res://tools/worldgen"), ProjectSettings.globalize_path(SMALL), _scratch("island")])
		if _built[0] == 0:
			_built = _build("island", ["--jobs", "4"])
	assert_eq(_built[0], 0, _built[1])
	return _built[0] == 0


## "A few tiles at a time" (#483): in another ground a tile gets its regions anew, and in the same again it has the same.
func test_a_tile_is_as_in_a_build_of_all_and_the_others_stay() -> void:
	if not _island():
		return
	_run("cp", ["-r", _scratch("island"), _scratch("again")])
	var maps := func(world: String) -> Dictionary[Vector2i, String]:
		var data := _terrain(world).data
		var found: Dictionary[Vector2i, String] = {}
		for region in data.get_regions_active():
			var all := PackedByteArray()
			for map: Image in [region.height_map, region.control_map, region.color_map]:
				all.append_array(map.get_data())
			found[region.location] = Marshalls.raw_to_base64(all).md5_text()
		return found
	var whole: Dictionary[Vector2i, String] = maps.call("island")
	var path := _scratch("again/ground/height_x1z0.npy")
	var ground := FileAccess.get_file_as_bytes(path)
	var raised := ground.duplicate()
	for i in range(raised.size() - 4 * VERTICES * VERTICES / 2, raised.size() - 4 * VERTICES * VERTICES / 4, 4):
		raised.encode_float(i, raised.decode_float(i) + 3.0)
	for heights: PackedByteArray in [raised, ground]:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(heights)
		file.close()
		var built := _build("again", ["--only", "x1z0"])
		assert_eq(built[0], 0, built[1])
		var now: Dictionary[Vector2i, String] = maps.call("again")
		if heights == ground:
			assert_eq(now, whole, "as it was, also where it meets the others")
			continue
		assert_eq(now.keys().filter(func(at: Vector2i) -> bool: return now[at] != whole.get(at) and (at.x < 0 or at.y >= 0)), [], "the other tiles stay as they are")
		assert_ne(now, whole)
	var wrong := _build("again", ["--only", "x5z0"])
	assert_eq(wrong[0], 2)
	assert_string_contains(wrong[1], "there is no such tile")
	_run("rm", ["-r", _scratch("again/terrain")])
	wrong = _build("again", ["--only", "x1z0"])
	assert_eq(wrong[0], 2)
	assert_string_contains(wrong[1], "run build_regions.py without it first")


## The island's terrain, as the game would load it.
func _terrain(world := "island") -> Terrain3D:
	var terrain := BuiltRegions.open(_scratch(world))
	add_child_autofree(terrain)
	terrain.set_clipmap_target(terrain)
	return terrain


## A .npy file is a header, whose length is at byte 8, and then the raw values.
func _npy(path: String) -> PackedByteArray:
	var bytes := FileAccess.get_file_as_bytes(_scratch(path))
	return bytes.slice(10 + bytes.decode_u16(8))


## The height of the ground at the vertex (x, z), counted from the north-west.
func _ground(x: int, z: int) -> float:
	var tile := Vector2i(x / (VERTICES - 1), z / (VERTICES - 1))
	if not _heights.has(tile):
		_heights[tile] = _npy("island/ground/height_x%dz%d.npy" % [tile.x, tile.y]).to_float32_array()
	return _heights[tile][(z - tile.y * (VERTICES - 1)) * VERTICES + x - tile.x * (VERTICES - 1)]


func _place(x: int, z: int) -> Vector3:
	return Vector3(x * PIXEL - HALF, 0, z * PIXEL - HALF)


## Degrees, between the vertices on both sides.
func _slope(x: int, z: int) -> float:
	return rad_to_deg(atan(Vector2(_ground(x + 1, z) - _ground(x - 1, z), _ground(x, z + 1) - _ground(x, z - 1)).length() / (2 * PIXEL)))


func test_the_heights_come_back_and_deep_sea_has_no_region() -> void:
	if not _island():
		return
	var data := _terrain().data
	var worst := 0.0
	var wrong := PackedStringArray()
	var left_out := 0
	for rz in 8:
		for rx in 8:
			var highest := -INF
			for z in range(rz * 256, rz * 256 + 256, 3):
				for x in range(rx * 256, rx * 256 + 256, 3):
					highest = maxf(highest, _ground(x, z))
			var there := data.has_region(Vector2i(rx - 4, rz - 4))
			left_out += int(not there)
			# Only every third vertex was looked at: close to the limit it can be either.
			if there != (highest > -40.0) and absf(highest + 40.0) > 0.5:
				wrong.append("%d, %d: at most %.1f m" % [rx, rz, highest])
			if there:
				for z in range(rz * 256, rz * 256 + 256, 15):
					for x in range(rx * 256, rx * 256 + 256, 15):
						worst = maxf(worst, absf(data.get_surface_height(_place(x, z)) - _ground(x, z)))
	assert_eq(wrong, PackedStringArray(), "regions that should be there, or not")
	assert_between(left_out, 1, 60, "some of the sea is deep")
	assert_true(worst <= 0.01, "the heights are at most %f m off" % worst)


func test_each_biome_has_its_ground() -> void:
	if not _island():
		return
	var data := _terrain().data
	var biomes := _npy("island/biome.npy")
	var names: Array = JSON.parse_string(FileAccess.get_file_as_string(_scratch("island/map.json"))).biomes
	var grounds: Array = BuiltRegions.facts(_scratch("island")).grounds
	var expected := {"sea": ["beach"], "lake": ["mud_bed", "river_sand", "river_stones"], "grassland": ["grassland"], "plains": ["plains"], "heath": ["heath"],
			"forest": ["leaf_wood"], "desert": ["desert", "desert_pan"]}
	var found := {}
	for row in range(4, COARSE - 4):
		for column in range(4, COARSE - 4):
			# Well inside the biome, on ground that is neither steep nor a beach. The
			# island's peaks are small, and steep all over.
			var biome := biomes[row * COARSE + column]
			var x := int(column * COARSE_PIXEL / PIXEL) + 4
			var z := int(row * COARSE_PIXEL / PIXEL) + 4
			var peak: bool = names[biome] in ["rock", "snow"]
			var reach := 1 if peak else 4
			var whole := [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)].all(func(way: Vector2i) -> bool:
					return biomes[(row + way.y * reach) * COARSE + column + way.x * reach] == biome)
			if whole and data.has_regionp(_place(x, z)) and _slope(x, z) < (36.0 if peak else 20.0) and (names[biome] == "sea" or _ground(x, z) > 8.0):
				var counts: Dictionary = found.get_or_add(names[biome], {})
				var lies: String = grounds[data.get_control_base_id(_place(x, z))]
				counts[lies] = counts.get(lies, 0) + 1
	# Its peaks are hardly higher than the lines of rock and snow are ragged: scree lies among the rock, and there
	# is only more snow on them than lower (test_worldgen_causes.gd has a slope as high as a mountain).
	assert_gt(_share(found, "snow", ["snow"]), 1.5 * _share(found, "rock", ["snow"]), "snow lies on the peaks: %s" % found)
	assert_gt(_share(found, "rock", ["rock", "scree"]), 0.6, "rock and scree lie below it: %s" % found)
	for biome: String in expected:
		assert_has(found, biome, "%s is on the island" % biome)
		# The rest is patches of something else.
		assert_gt(_share(found, biome, expected[biome]), 0.6, "%s has mostly %s: %s" % [biome, expected[biome], found.get(biome)])


## What part of the places in a biome has one of these grounds.
func _share(found: Dictionary, biome: String, grounds: Array) -> float:
	var counts: Dictionary = found.get(biome, {})
	var all := 0
	var these := 0
	for ground: String in counts:
		all += counts[ground]
		these += counts[ground] if ground in grounds else 0
	return these / maxf(all, 1.0)


func test_steep_ground_is_rock_and_water_has_its_shores() -> void:
	if not _island():
		return
	var data := _terrain().data
	var grounds: Array = BuiltRegions.facts(_scratch("island")).grounds
	# The sides of the plateau, all round, and its top.
	var sides := {}
	for i in 72:
		var at := PLATEAU + Vector2.from_angle(TAU * i / 72.0) * 88.0
		var lies: String = grounds[data.get_control_base_id(Vector3(at.x, 0, at.y))]
		sides[lies] = sides.get(lies, 0) + 1
	assert_eq(sides, {"rock": 72}, "a slope of 60 degrees")
	assert_ne(grounds[data.get_control_base_id(Vector3(PLATEAU.x, 0, PLATEAU.y))], "rock", "level ground on top of it")

	var mix: Dictionary = GroundMix.read().painted
	var beds := 0.0
	var points := 0.0
	const COAST := ["beach", "shingle", "sea_rock", "mud"]
	for river: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(_scratch("island/ground/water.json"))).rivers:
		for point: Array in river.points:
			var at := Vector3(point[0], 0, point[1])
			if point[2] > 3.0:
				points += 1
				var lie := [data.get_control_base_id(at), data.get_control_overlay_id(at)]
				beds += int(lie.any(func(id: int) -> bool: return mix[grounds[id]].get("bed", 0.0) > 0.0))
			elif point[2] == 0.0 and data.has_regionp(at):
				assert_has(COAST, grounds[data.get_control_base_id(at)], "the mouth of a river, at %s" % at)
	assert_gt(points, 100.0)
	assert_gt(beds, 0.95 * points, "a bed in each river")

	var beach := 0.0
	var sand := 0.0
	for z in range(2, 2 * VERTICES - 4, 7):
		for x in range(2, 2 * VERTICES - 4, 7):
			var height := _ground(x, z)
			if height > -2.0 and height < 0.6 and _slope(x, z) < 20.0:
				beach += 1
				sand += int(grounds[data.get_control_base_id(_place(x, z))] in COAST)
	assert_gt(beach, 100.0)
	assert_gt(sand, 0.9 * beach, "all round the island is a coast")


## It has no water, but one sees where it runs.
func test_a_rill_is_a_line_of_stones_and_earth_in_the_grass() -> void:
	if not _island():
		return
	var data := _terrain().data
	var grounds: Array = BuiltRegions.facts(_scratch("island")).grounds
	var bare := {}
	for off: float in [0.0, -20.0, 20.0]:
		for x in range(-600, 100, 2):
			var texture := data.get_texture_id(Vector3(x, 0, RILL_Z + off))
			var over := texture.z > 0.5
			bare[off] = bare.get(off, 0) + int(grounds[int(texture.y if over else texture.x)] in ["earth", "gravel_bar"])
	assert_between(bare[0.0], 180, 330, "of 350, for in places the grass grows over it: %s" % bare)
	assert_lt(maxi(bare[-20.0], bare[20.0]), 150, "beside it: %s" % bare)


func test_bare_slopes_in_the_mountains_are_scree() -> void:
	if not _island():
		return
	var data := _terrain().data
	var grounds: Array = BuiltRegions.facts(_scratch("island")).grounds
	var found := {}
	for z in range(2, 2 * VERTICES - 4, 5):
		for x in range(2, 2 * VERTICES - 4, 5):
			# Its rock begins at 110 m, so its scree up to 190 m below that: also here.
			var slope := _slope(x, z)
			if _ground(x, z) > 30.0 and slope > 29.0 and slope < 32.0:
				var lies: String = grounds[data.get_control_base_id(_place(x, z))]
				found[lies] = found.get(lies, 0) + 1
	assert_gt(found.get("scree", 0), 20, str(found))
	assert_gt(found.get("scree", 0), 5 * found.get("earth", 0), str(found))


## The island is too low and too far south for firs, so it is made colder.
func test_the_floor_of_a_wood_is_of_firs_where_it_is_cold() -> void:
	if not _island():
		return
	var result := _run(_venv().path_join("bin/python"), ["-B", "-c", "\n".join(PackedStringArray([
		"import sys; sys.path.insert(0, sys.argv[1])",
		"import json, os, numpy as np, build_regions, paint, tiles",
		"built, _ = tiles.Tiles.built(os.path.join(sys.argv[2], 'ground'))",
		"build_regions._tiles, painter = built, paint.Painter(sys.argv[2])",
		"def woods():",
		"    count = dict.fromkeys(['leaf_wood', 'fir_wood'], 0)",
		"    for place in [(x, z) for z in range(-4, 4) for x in range(-4, 4)]:",
		"        grid = paint.region_grid(*place, 256, built.pixel)",
		"        control = painter.paint(grid, build_regions.ground_at(grid.grown(painter.margin)))[0]",
		"        for name in count:",
		"            count[name] += int((control >> 27 == paint.NUMBER[name]).sum())",
		"    return count",
		"mild = woods()",
		"paint.FIRS = (-900.0, -800.0)",
		"print(json.dumps([mild, woods()]))",
	])), ProjectSettings.globalize_path("res://tools/worldgen"), _scratch("island")])
	assert_eq(result[0], 0, result[1])
	if result[0] != 0:
		return
	var counts: Array = JSON.parse_string(result[1].strip_edges().split("\n")[-1])
	assert_gt(int(counts[0].leaf_wood), 1000)
	assert_eq(int(counts[0].fir_wood), 0)
	assert_eq(int(counts[1].leaf_wood), 0)
	assert_eq(int(counts[1].fir_wood), int(counts[0].leaf_wood), "the same woods")


func test_the_same_ground_gives_the_same_regions() -> void:
	if not _island():
		return
	for part: String in ["ground", "map.json", "biome.npy", "feature.npy"]:
		DirAccess.make_dir_recursive_absolute(_scratch("again"))
		OS.execute("cp", PackedStringArray(["-r", _scratch("island").path_join(part), _scratch("again")]))
	var result := _build("again", ["--jobs", "1"])
	assert_eq(result[0], 0, result[1])
	var files := DirAccess.get_files_at(_scratch("island/terrain"))
	assert_eq(files, DirAccess.get_files_at(_scratch("again/terrain")))
	for file in files:
		assert_true(file == "terrain.json" or file.ends_with(".res"), "%s is left over" % file)
		if file.ends_with(".res"):
			var one: Terrain3DRegion = ResourceLoader.load(_scratch("island/terrain/" + file), "", ResourceLoader.CACHE_MODE_IGNORE)
			var other: Terrain3DRegion = ResourceLoader.load(_scratch("again/terrain/" + file), "", ResourceLoader.CACHE_MODE_IGNORE)
			for map in 3:
				assert_true(one.get_map(map).get_data() == other.get_map(map).get_data(), "%s, map %d" % [file, map])


func test_the_check_finds_nothing_wrong_and_then_what_is() -> void:
	if not _island():
		return
	var result := _check("island")
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], "PASSED")

	OS.execute("cp", PackedStringArray(["-r", _scratch("island"), _scratch("broken")]))
	# One region gone, and the ground of a tile 20 cm higher.
	DirAccess.remove_absolute(_scratch("broken/terrain").path_join(Terrain3DUtil.location_to_filename(Vector2i(0, 0))))
	var path := _scratch("broken/ground/height_x0z0.npy")
	var bytes := FileAccess.get_file_as_bytes(path)
	var header := bytes.slice(0, 10 + bytes.decode_u16(8))
	var heights := bytes.slice(header.size()).to_float32_array()
	for i in heights.size():
		heights[i] += 0.2
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(header + heights.to_byte_array())
	file.close()
	result = _check("broken")
	assert_eq(result[0], 1, result[1])
	for problem: String in ["region (0, 0), in tile x1z1, is missing", "their height is up to 0.200 m off"]:
		assert_string_contains(result[1], problem)
	assert_eq(_check("no_world")[0], 2, "without built regions")


func test_without_a_whole_ground_it_builds_nothing() -> void:
	if not _island():
		return
	assert_eq(_build("no_world")[0], 2)
	OS.execute("cp", PackedStringArray(["-r", _scratch("island"), _scratch("half")]))
	DirAccess.remove_absolute(_scratch("half/ground/height_x1z0.npy"))
	var result := _build("half")
	assert_eq(result[0], 2, result[1])
	assert_string_contains(result[1], "1 tiles of the ground are not built: x1z0")
	assert_false(result[1].contains("Traceback"), result[1])


func _build_water(world: String) -> Array:
	return _run("python3", ["-B", ProjectSettings.globalize_path(WATER), "--world", _scratch(world)])


func test_the_lakes_and_rivers_have_water_at_their_level_up_to_their_banks() -> void:
	if not _island():
		return
	var result := _build_water("island")
	assert_eq(result[0], 0, result[1])
	assert_eq(BuiltWater.facts(_scratch("island")).ground, "made_up")
	var water: Node3D = autofree(BuiltWater.open(_scratch("island")))
	# Vertex -> its level, and side of a triangle -> how many triangles have it.
	var levels := {}
	# And the metres it still has to go to the sea.
	var to_sea := {}
	var widths := {}
	# And how far it is gone, where the river has the water of a brook upstream (#370).
	var gone := {}
	var sides := {}
	var uphill := 0
	# Triangles that tilt another way than their normals say: a little is right, where the fall
	# changes. water.gdshader measures the
	# depth of the water along the normal, so where a river falls it has to be right (#293). Where one falls
	# steeply it is a ribbon (#370, #372), so what is left falls by 8 degrees at most.
	var askew := PackedStringArray()
	var steepest := 0.0
	for part: MeshInstance3D in water.get_children().filter(func(node: Node) -> bool: return node is MeshInstance3D):
		var arrays := part.mesh.surface_get_arrays(0)
		var joins: PackedByteArray = arrays[Mesh.ARRAY_CUSTOM1]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var left: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
		var triangles: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var places: Array[Vector2i] = []
		for i in vertices.size():
			var at := part.position + vertices[i]
			places.append(Vector2i(roundi((at.x + HALF) / PIXEL), roundi((at.z + HALF) / PIXEL)))
			if absf(levels.get(places[i], at.y) - at.y) > 0.001:
				fail_test("two meshes have different levels at %s" % at)
			levels[places[i]] = at.y
			to_sea[places[i]] = left[3 * i]
			widths[places[i]] = left[3 * i + 1]
			gone[places[i]] = joins.decode_half(8 * i)
			assert_almost_eq(left[3 * i + 2], at.y - _ground(places[i].x, places[i].y), 0.001, "its depth")
		for i in range(0, triangles.size(), 3):
			var a := places[triangles[i]]
			var b := places[triangles[i + 1]]
			var c := places[triangles[i + 2]]
			uphill += int(Vector2(b - a).cross(c - a) <= 0)
			var corners := [vertices[triangles[i]], vertices[triangles[i + 1]], vertices[triangles[i + 2]]]
			var tilt: Vector3 = (corners[2] - corners[0]).cross(corners[1] - corners[0]).normalized()
			steepest = maxf(steepest, rad_to_deg(tilt.angle_to(Vector3.UP)))
			var normal := (normals[triangles[i]] + normals[triangles[i + 1]] + normals[triangles[i + 2]]).normalized()
			if rad_to_deg(tilt.angle_to(normal)) > 6.0:
				askew.append("%s: %.0f degrees" % [part.position + corners[0], rad_to_deg(tilt.angle_to(normal))])
			for side: Array in [[a, b], [b, c], [c, a]]:
				side.sort()
				sides[side] = sides.get(side, 0) + 1
	assert_gt(levels.size(), 1000)
	assert_eq(uphill, 0, "all triangles have their front above")
	assert_gt(steepest, 8.0, "it falls somewhere, where level normals would be wrong")
	assert_eq(askew.slice(0, 10), PackedStringArray(), "triangles whose normals are not theirs")

	# Where the water ends, it is inside the bank, or it has come down to the sea.
	var ends := 0
	var gaps := PackedStringArray()
	# Where it ends in the sea it has faded away (#288).
	var mouths := 0
	var seen := PackedStringArray()
	for side: Array in sides:
		if sides[side] == 1:
			ends += 1
			for at: Vector2i in side:
				if gone[at] >= 1.0:
					continue
				if _ground(at.x, at.y) < levels[at] - 0.01 and levels[at] > 0.35:
					gaps.append(str(_place(at.x, at.y)))
				elif _ground(at.x, at.y) < levels[at] - 0.01:
					mouths += 1
					if to_sea[at] > 0.0:
						seen.append(str(_place(at.x, at.y)))
	assert_gt(ends, 1000)
	assert_gt(mouths, 0, "a river ends in the sea")
	assert_eq(seen.slice(0, 10), PackedStringArray(), "places where a river ends in the sea with an edge")
	assert_eq(gaps.slice(0, 10), PackedStringArray(), "places where water ends above the ground")

	var facts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_scratch("island/ground/water.json")))
	assert_eq(facts.lakes.size(), 2)
	for lake: Dictionary in facts.lakes:
		var found := levels.values().filter(func(level: float) -> bool: return absf(level - lake.level) < 0.001)
		assert_gt(found.size(), 500, "%s is at its level" % lake.id)
		var inside := to_sea.keys().filter(func(at: Vector2i) -> bool: return absf(levels[at] - lake.level) < 0.001 and to_sea[at] >= 1000.0)
		assert_gt(inside.size(), 500, "%s does not fade" % lake.id)
	assert_eq(facts.rivers.size(), 4)
	# All of the water, with the ribbons.
	var all := WaterLevel.new()
	autofree(all)
	autofree(BuiltWater.open(_scratch("island"), all))
	# For each river the first and the last of its points in each part where it falls as a brook does.
	var as_brooks: Dictionary[String, Array] = {}
	for river: Dictionary in facts.rivers:
		var worst := 0.0
		var off := 0.0
		for i in range(1, river.points.size() - 1):
			var point: Array = river.points[i]
			if point[2] < 0.35:
				continue
			var at := Vector2i(roundi((point[0] + HALF) / PIXEL), roundi((point[1] + HALF) / PIXEL))
			# The nearest vertex is up to 1.5 m away, on water that falls.
			if gone.get(at, 1.0) > 0.0:
				# It falls as a steep brook there: over ledges, and never far from its level.
				var here := all.at(Vector3(point[0], 0, point[1]))
				assert_true(here != null and absf(here.level - point[2]) < 1.0, "%s has water at %s" % [river.id, at])
				var parts: Array = as_brooks.get_or_add(river.id, [])
				if parts.is_empty() or parts[-1][1] < i - 1:
					parts.append([i, i])
				parts[-1][1] = i
				continue
			var fall := absf(river.points[i - 1][2] - river.points[i + 1][2]) / maxf(Vector2(river.points[i - 1][0] - river.points[i + 1][0], river.points[i - 1][1] - river.points[i + 1][1]).length(), 1.0)
			worst = maxf(worst, absf(levels.get(at, -INF) - point[2]) - 6.0 * fall)
			# At its ends lie a lake and the river that it joins, which are wider.
			if i > 20 and i < river.points.size() - 20:
				off = maxf(off, absf(widths.get(at, -INF) - point[3]) / point[3])
		assert_lt(worst, 0.1, "%s is at its level all along" % river.id)
		assert_lt(off, 0.25, "%s knows how wide it is" % river.id)
	assert_between(as_brooks.size(), 1, 3, "a steep river falls as a brook, and not every river")
	for river: String in as_brooks:
		var parts := as_brooks[river]
		assert_eq(parts[0][0], 1, "%s is steep from its source on" % river)
		assert_gt(parts[0][1], 15, "over more than 60 m, without a gap")
	# And the long one once more farther down (#372), after calm water.
	assert_eq(as_brooks.values().map(func(parts: Array) -> int: return parts.size()).max(), 2)
	assert_eq(as_brooks.long_river.size(), 2)
	assert_gt(as_brooks.long_river[1][0] - as_brooks.long_river[0][1], 20, "80 m of its own surface between them")
	assert_gt(as_brooks.long_river[1][1] - as_brooks.long_river[1][0], 15, "without a gap")


func test_the_same_ground_gives_the_same_water() -> void:
	if not _island():
		return
	var files := {}
	for run in 2:
		var result := _build_water("island")
		assert_eq(result[0], 0, result[1])
		for file: String in ["water.bin", "water.json"]:
			var sum := FileAccess.get_sha256(_scratch("island/water").path_join(file))
			assert_eq(files.get_or_add(file, sum), sum, file)


func test_water_that_does_not_fit_its_ground_is_not_built() -> void:
	if not _island():
		return
	assert_eq(_build_water("no_world")[0], 2, "without any ground")
	OS.execute("cp", PackedStringArray(["-r", _scratch("island"), _scratch("leaking")]))
	OS.execute("rm", PackedStringArray(["-rf", _scratch("leaking/water")]))
	# A quarter of the island 3 m lower: its rivers and lakes stand above their banks.
	var path := _scratch("leaking/ground/height_x0z0.npy")
	var bytes := FileAccess.get_file_as_bytes(path)
	var header := bytes.slice(0, 10 + bytes.decode_u16(8))
	var heights := bytes.slice(header.size()).to_float32_array()
	for i in heights.size():
		heights[i] -= 3.0
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(header + heights.to_byte_array())
	file.close()
	var result := _build_water("leaking")
	assert_eq(result[0], 1, result[1])
	assert_string_contains(result[1], "the water ends in the open at")
	assert_false(DirAccess.dir_exists_absolute(_scratch("leaking/water")), "nothing is written")
