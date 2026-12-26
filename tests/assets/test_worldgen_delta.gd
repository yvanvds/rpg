extends GutTest
## End-to-end: a river for ships with a delta (#304; docs/design/world-building.md, "The rivers"),
## from the layout to a swim in it. The tools of tools/worldgen/ build a small island of its own,
## 4 km across, with a river of 110 m wide that comes out of hills, two arms that leave it, and a
## beck that joins it: the ground, the water and the regions. Then: the ground is the same
## whatever the number of tiles built at once; the river lies in a flat valley, deepest in the
## outside of its bends; its water is one surface where it splits and where the beck comes in;
## brooks run into all of it (#291), each to its end and never up, and become the water that they end in (#362), and who stands
## in one has wet feet;
## check_ground.py and build_water.py find a river that ships cannot sail, an arm that is cut
## off and a step where rivers meet; and the player swims in the river and in each arm of it. It needs the virtual environment with Landlab; without it (CI has none)
## its tests are pending.

const PLAYER := preload("res://scenes/player/player.tscn")
const BuiltRegions := preload("res://tools/worldgen/built_regions.gd")
const BuiltWater := preload("res://tools/worldgen/built_water.gd")
const TOOLS := "res://tools/worldgen/"
const SPEC := "res://tests/fixtures/worldgen/delta.json"
const SCRATCH := "user://test_worldgen_delta/"
const SIZE := 4096
## The island is 4 x 4 of these.
const TILE := 1024
const PIXEL := 2.0
## Heights along a tile's edge.
const SIDE := 513
const ARMS := ["west_arm", "east_arm"]
## The columns of a river in water.json.
enum { X, Z, LEVEL, WIDTH, DEPTH, BANK }

static var _built := []
var _tiles := {}


func before_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", _scratch("")]))
	DirAccess.make_dir_recursive_absolute(_scratch(""))


func after_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", _scratch("")]))


func after_each() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _scratch(path: String) -> String:
	return ProjectSettings.globalize_path(SCRATCH).path_join(path)


func _venv() -> String:
	var venv := OS.get_environment("RPG_WORLDGEN_VENV")
	return venv if not venv.is_empty() else OS.get_environment("HOME").path_join(".cache/rpg-worldgen/ground")


## Runs one of the tools: [exit code, combined output].
func _run(tool: String, args: Array) -> Array:
	# -B: no __pycache__ in the project.
	var argv := PackedStringArray(["-B", ProjectSettings.globalize_path(TOOLS + tool)])
	for item: String in args:
		argv.append(item)
	var output := []
	var code := OS.execute("python3", argv, output, true)
	return [code, "".join(output)]


func _build_ground(world: String, extra: Array) -> Array:
	return _run("build_ground.py", ["--spec", ProjectSettings.globalize_path(SPEC), "--out", _scratch(world), "--tile", str(TILE)] + extra)


## Builds all of the island, once for all tests; returns whether that worked.
func _island() -> bool:
	if _built.is_empty():
		if OS.execute(_venv().path_join("bin/python"), PackedStringArray(["-c", "import landlab"])) != 0:
			pending("there is no virtual environment with Landlab in " + _venv())
			return false
		_built = _build_ground("island", ["--jobs", "4"])
		if _built[0] == 0:
			_built = _run("build_water.py", ["--world", _scratch("island")])
		if _built[0] == 0:
			_built = _run("build_regions.py", ["--world", _scratch("island"), "--jobs", "4"])
	assert_eq(_built[0], 0, _built[1])
	return _built[0] == 0


func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(_scratch(path)))


func _write(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(_scratch(path), FileAccess.WRITE)
	file.store_string(JSON.stringify(data))


## River -> its points in water.json.
func _rivers(world := "island") -> Dictionary:
	var rivers := {}
	for river: Dictionary in _json(world + "/ground/water.json").rivers:
		rivers[river.id] = river.points
	return rivers


## A .npy file is a header, whose length is at byte 8, and then the raw values.
func _heights(path: String) -> PackedFloat32Array:
	var bytes := FileAccess.get_file_as_bytes(_scratch(path))
	return bytes.slice(10 + bytes.decode_u16(8)).to_float32_array()


## The height of the island nearest to [param at].
func _height(at: Vector2) -> float:
	var place := Vector2i(((at + Vector2.ONE * SIZE / 2.0) / PIXEL).round())
	var tile := (place / (SIDE - 1)).mini(SIZE / TILE - 1)
	if tile not in _tiles:
		_tiles[tile] = _heights("island/ground/height_x%dz%d.npy" % [tile.x, tile.y])
	return _tiles[tile][(place.y - tile.y * (SIDE - 1)) * SIDE + place.x - tile.x * (SIDE - 1)]


func _place(point: Array) -> Vector2:
	return Vector2(point[X], point[Z])


## The way a river runs at a point, over some 40 m.
func _way(points: Array, i: int) -> Vector2:
	return (_place(points[mini(i + 5, points.size() - 1)]) - _place(points[maxi(i - 5, 0)])).normalized()


## A copy of the island as [param world], in which [param change] gets each river's points, and
## may raise the ground: for each tile it returns a Callable (place, height) -> height, or null.
func _broken(world: String, rivers: Callable, ground := Callable()) -> void:
	OS.execute("rm", PackedStringArray(["-rf", _scratch(world)]))
	OS.execute("cp", PackedStringArray(["-r", _scratch("island"), _scratch(world)]))
	var water := _json(world + "/ground/water.json")
	for river: Dictionary in water.rivers:
		rivers.call(river.id, river.points)
	_write(world + "/ground/water.json", water)
	if ground.is_null():
		return
	for z in SIZE / TILE:
		for x in SIZE / TILE:
			var path := _scratch("%s/ground/height_x%dz%d.npy" % [world, x, z])
			var bytes := FileAccess.get_file_as_bytes(path)
			var header := bytes.slice(0, 10 + bytes.decode_u16(8))
			var heights := bytes.slice(header.size()).to_float32_array()
			var corner := Vector2(x, z) * TILE - Vector2.ONE * SIZE / 2.0
			for i in heights.size():
				heights[i] = ground.call(corner + Vector2(i % SIDE, i / SIDE) * PIXEL, heights[i])
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_buffer(header + heights.to_byte_array())


func test_the_same_ground_whatever_the_number_at_once() -> void:
	if not _island():
		return
	# The mouth and an arm of it, with every neighbour of x1z3.
	var only := []
	for z in range(2, 4):
		for x in range(0, 3):
			only += ["--only", "x%dz%d" % [x, z]]
	var result := _build_ground("again", only + ["--jobs", "2"])
	assert_eq(result[0], 0, result[1])
	for file: String in ["ground/continent.npy", "ground/eroded/x1z3.npy"]:
		assert_eq(FileAccess.get_sha256(_scratch("again/" + file)), FileAccess.get_sha256(_scratch("island/" + file)), file)
	assert_eq(_rivers("again"), _rivers(), "the brooks differ, as other tiles of these are missing")


func test_the_river_lies_in_a_flat_valley_and_is_deepest_outside_its_bends() -> void:
	if not _island():
		return
	var main: Array = _rivers().main
	var first := int(_json("island/map.json").rivers.filter(func(r: Dictionary) -> bool: return r.id == "main")[0].ships_from)
	var valley := []
	var middle := 0.0
	var shallow := 0.0
	var outside := []
	var inside := []
	for i in range(first, main.size() - 5, 8):
		var at := _place(main[i])
		if main[i][LEVEL] < 0.35 or main[i][WIDTH] < 100.0:
			continue
		var right := _way(main, i).orthogonal() * -1.0
		var half: float = main[i][WIDTH] / 2.0
		var level: float = main[i][LEVEL]
		middle += level - _height(at)
		for side: float in [-1.0, 1.0]:
			shallow += (level - _height(at + right * side * 0.85 * half)) / 2.0
			# Dry land that is no water of another river either.
			var beside := _height(at + right * side * (half + 45.0)) - level
			if beside > 0.0:
				valley.append(beside)
		# Over some 160 m: to the right it is above 0.
		var turn := _way(main, maxi(i - 15, 0)).angle_to(_way(main, mini(i + 15, main.size() - 1)))
		if absf(turn) > 0.45:
			outside.append(level - _height(at - right * signf(turn) * 0.6 * half))
			inside.append(level - _height(at + right * signf(turn) * 0.6 * half))
	valley.sort()
	assert_gt(valley.size(), 30)
	assert_lt(valley[valley.size() / 2], 3.0, "metres above the water, 45 m from it: no trench")
	assert_lt(valley[valley.size() * 9 / 10], 8.0)
	assert_gt(middle, 2.0 * shallow, "shallow along its sides")
	assert_gt(outside.size(), 5, "it winds")
	var deep: float = outside.reduce(func(sum: float, of: float) -> float: return sum + of, 0.0) / outside.size()
	var bar: float = inside.reduce(func(sum: float, of: float) -> float: return sum + of, 0.0) / inside.size()
	assert_gt(deep, bar + 1.0, "deeper outside a bend than inside it")


## Between the arms the land is just above the water, and there is water in between, too.
func test_the_land_of_the_delta_is_low() -> void:
	if not _island():
		return
	var heights := []
	for z in range(900, 1300, 20):
		for x in range(-450, 450, 20):
			heights.append(_height(Vector2(x, z)))
	heights.sort()
	assert_lt(heights[heights.size() * 9 / 10], 3.0)
	assert_gt(heights[heights.size() * 9 / 10], 0.4, "it is land")


func test_the_check_finds_nothing_wrong_and_then_what_is() -> void:
	if not _island():
		return
	var result := _run("check_ground.py", ["--world", _scratch("island")])
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], "River \"main\": ships have a channel 4 m deep and at least ")

	var rivers := _rivers()
	var shoal := _place(rivers.main[rivers.main.size() * 3 / 4])
	var dam := _place(rivers.east_arm[rivers.east_arm.size() * 2 / 3])
	_broken("cut", func(id: String, points: Array) -> void:
		if id == "west_arm":
			for point: Array in points.slice(0, 10):
				point[LEVEL] += 0.3
		elif id == "beck":
			points[-1][LEVEL] += 0.2,
	func(at: Vector2, height: float) -> float:
		return height + (3.0 if at.distance_to(shoal) < 80.0 else 0.0) + (9.0 if at.distance_to(dam) < 50.0 else 0.0))
	result = _run("check_ground.py", ["--world", _scratch("cut")])
	assert_eq(result[0], 1, result[1])
	for problem: String in ["river \"main\": its channel of 4 m deep is ", "river \"west_arm\": where it leaves main, their levels are 0.30 m apart",
			"river \"beck\": where it joins main, their levels are 0.2", "river \"east_arm\": only 0% of its width is under water at "]:
		assert_string_contains(result[1], problem)
	assert_false(result[1].contains("Traceback"), result[1])


## The points of streams.npy: five numbers each, as a river has them without its bank.
func _brooks(world := "island") -> Array:
	var numbers := _heights(world + "/ground/streams.npy")
	return _json(world + "/ground/water.json").streams.map(func(brook: Dictionary) -> Dictionary:
		return brook.merged({"points": range(brook.first, brook.first + brook.count).map(func(i: int) -> Array:
			return Array(numbers.slice(5 * i, 5 * i + 5)))}))


## Every brook grows and falls all the way, and ends at the water it says.
func test_brooks_run_down_into_other_water() -> void:
	if not _island():
		return
	var brooks := _brooks()
	assert_gt(brooks.size(), 10)
	var rivers := _rivers()
	var ends := {}
	for brook: Dictionary in brooks:
		var points: Array = brook.points
		ends[brook.id] = points
		var wrong := 0
		for i in range(1, points.size()):
			# It comes up in a pool, some 4.5 m long (3 steps), and is narrower only below that.
			wrong += int(points[i][LEVEL] > points[i - 1][LEVEL] or i > 4 and points[i][WIDTH] < points[i - 1][WIDTH] - 0.001)
		assert_eq(wrong, 0, "%s: neither up nor narrower" % brook.id)
		assert_between(points.slice(0, 5).map(func(point: Array) -> float: return point[WIDTH]).max(), 1.5, 2.0, "%s has a pool at its spring" % brook.id)
		assert_between(float(brook.width[0]), 0.3, 0.6, "%s springs small" % brook.id)
		assert_gt(float(brook.length), 60.0, brook.id)
	var into := {}
	for brook: Dictionary in brooks:
		var kind := "sea" if brook.flows_into == "sea" else ("river" if brook.flows_into in rivers else "brook")
		into[kind] = into.get(kind, 0) + 1
		if kind == "sea":
			assert_lt(float(brook.end[2]), 0.1, brook.id)
			continue
		var other: Array = rivers[brook.flows_into] if kind == "river" else ends[brook.flows_into]
		var end := Vector2(brook.end[0], brook.end[1])
		var nearest: Array = other[0]
		for point: Array in other:
			if end.distance_to(_place(point)) < end.distance_to(_place(nearest)):
				nearest = point
		assert_lt(end.distance_to(_place(nearest)), nearest[WIDTH] / 2.0 + 3.0, "%s comes to %s" % [brook.id, brook.flows_into])
		assert_almost_eq(float(brook.end[2]), nearest[LEVEL], 0.35, "%s is as high as %s there" % [brook.id, brook.flows_into])
	assert_gt(into.get("river", 0), 0, str(into))
	assert_gt(into.get("brook", 0), 0, str(into))
	var ids := brooks.map(func(brook: Dictionary) -> String: return brook.id)
	assert_eq(ids.size(), ends.size(), "each has an id of its own")


## Where a brook ends in other water (#362) no edge of its mesh shows, and no gap: what of its outline is not in the ground
## has gone over into the other water, and up to there it is all there.
func test_a_brook_goes_over_into_the_water_that_it_ends_in() -> void:
	if not _island():
		return
	var rivers := _rivers()
	var into := {}
	var ends: Array[Dictionary] = []
	for brook: Dictionary in _brooks():
		if brook.flows_into != "sea":
			ends.append(brook)
			into["river" if brook.flows_into in rivers else "brook"] = true
	assert_eq(into.size(), 2, "some end in a river, and some in a brook")
	var level := WaterLevel.new()
	autofree(level)
	level.terrain = BuiltRegions.open(_scratch("island"))
	add_child_autofree(level.terrain)
	# The rivers by themselves, and the lines of the brooks.
	var only_rivers := WaterLevel.new()
	autofree(only_rivers)
	only_rivers.terrain = level.terrain
	var lines := {}
	for brook: Dictionary in _brooks():
		lines[brook.id] = brook.points
	# Each side of a triangle: how many have it, and its ends as [place, how far it is gone]. The parts of a brook in two
	# squares fit to the centimetre.
	var sides := {}
	var water: Node3D = autofree(BuiltWater.open(_scratch("island")))
	for part: Node in water.get_children():
		if part is MeshInstance3D:
			only_rivers.add_mesh(part.position, part.mesh.get_aabb(), part.mesh.surface_get_arrays(0))
	var brooks: BrookWater = water.get_node("Brooks")
	for number in brooks.count():
		var arrays := brooks.arrays_of(number)
		var corner := brooks.place_of(number)
		var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		# Four half floats for each vertex.
		var joins: PackedByteArray = arrays[Mesh.ARRAY_CUSTOM1]
		assert_eq(joins.size(), 8 * places.size())
		var triangles: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, triangles.size(), 3):
			for side: Array in [[0, 1], [1, 2], [2, 0]]:
				var found := side.map(func(k: int) -> Array: return [places[triangles[i + k]] + corner, joins.decode_half(8 * triangles[i + k])])
				found.sort_custom(func(one: Array, other: Array) -> bool: return one[0] < other[0])
				var key := [Vector3i((found[0][0] * 100.0).round()), Vector3i((found[1][0] * 100.0).round())]
				sides[key] = [sides.get(key, [0])[0] + 1, found]
	var gone_at := {}
	var shown := []
	var gaps := []
	var elsewhere := 0
	for side: Array in sides.values():
		for vertex: Array in side[1]:
			var at := Vector2(vertex[0].x, vertex[0].z)
			for brook in ends:
				if at.distance_to(Vector2(brook.end[0], brook.end[1])) > 12.0:
					continue
				gone_at[brook.id] = maxf(gone_at.get(brook.id, 0.0), vertex[1])
				if side[0] == 1 and vertex[1] < 1.0 and vertex[0].y > level.ground_at(vertex[0]) + 0.01:
					shown.append([brook.id, vertex])
				if vertex[1] > 0.3 and vertex[0].y > level.ground_at(vertex[0]) + 0.01:
					var other: Array = lines.get(brook.flows_into, [])
					if not (only_rivers.at(vertex[0]) != null if other.is_empty()
							else other.any(func(point: Array) -> bool: return at.distance_to(_place(point)) < point[WIDTH] / 2.0 + 0.4)):
						gaps.append([brook.id, vertex])
			if vertex[1] > 0.0:
				elsewhere += int(not ends.any(func(brook: Dictionary) -> bool: return at.distance_to(Vector2(brook.end[0], brook.end[1])) < 26.0))
	assert_eq(elsewhere, 0, "it is all there but at its end")
	assert_eq(shown, [], "no edge shows")
	assert_eq(gone_at.size(), ends.size())
	assert_gt(gone_at.values().min(), 0.99, "nothing of it is left in the end")
	assert_eq(gaps, [], "where a part of it is gone the other water is")


## A brook that comes to a narrow river may end just across the middle of it, or have crossed its line before. It is still
## all there up to that river, and not gone from its spring on. And where it falls short of the middle it goes on into it.
func test_a_brook_is_all_there_up_to_the_end_wherever_that_lies_in_the_river() -> void:
	if OS.execute(_venv().path_join("bin/python"), PackedStringArray(["-c", "import landlab"])) != 0:
		pending("there is no virtual environment with Landlab in " + _venv())
		return
	const MAKE := """
import json, sys
sys.path.insert(0, sys.argv[1])
import numpy as np, grids, ribbons
grid = grids.Grid(-128.0, -128.0, 2.0, 129)
east = np.arange(-120.0, 121.0, 8.0)
river = ribbons.river_line(np.column_stack([east, 0 * east, 0 * east, 0 * east + 2.4]), np.column_stack([0 * east + 0.5, 0 * east]))
found = {}
for name, end, bend in (('across', 1.8, 0.0), ('short', -1.0, 0.0), ('crossed', -0.2, 1.0)):
    south = np.arange(end - 90.0, end + 0.1, 1.5)
    # The bent one is south of the river between 40 and 60 m from its end.
    south = south + bend * 75.0 * np.exp(-((south - end + 50.0) / 9.0) ** 2)
    line = np.column_stack([np.linspace(-20.0, 0.0, len(south)), south, 0 * south, 0 * south + 1.1, 0 * south + 0.2])
    ribbon = ribbons.Ribbon(np.full(grid.shape, -0.2), grid, lambda line: np.zeros(len(line), bool), (name, 'river', line),
                            lambda fall, depth: 0 * fall + 0.5, 1000.0, ribbons.Other(line, river))
    middle = ribbon.gone[:, 1:3].mean(axis=1)
    found[name] = {'gone_from': len(line) - int(np.argmax(middle > 0)), 'last': float(ribbon.gone[-1].min()), 'more': len(middle) - len(line)}
print(json.dumps(found))
"""
	var output := []
	var code := OS.execute(_venv().path_join("bin/python"), PackedStringArray(["-B", "-c", MAKE, ProjectSettings.globalize_path(TOOLS)]), output, true)
	assert_eq(code, 0, "".join(output))
	if code != 0:
		return
	var found: Dictionary = JSON.parse_string(output[0])
	for id: String in found:
		assert_between(int(found[id].gone_from), -4, 4, "%s: points before its end from where it goes" % id)
		assert_gte(float(found[id].last), 0.99, "%s: nothing is left in the end" % id)
	assert_eq([int(found.across.more), int(found.short.more) > 0], [0, true], "it goes on only where it has to")


## The water of a brook is where its line is, and as wide as it says: narrower than the 2 m of the
## ground's grid. Beside it the ground is dry, and wetter than far away.
func test_a_brook_has_water_of_its_own_width_and_wet_banks() -> void:
	if not _island():
		return
	var world := Node3D.new()
	add_child_autofree(world)
	var terrain := BuiltRegions.open(_scratch("island"))
	world.add_child(terrain)
	var player: Player = PLAYER.instantiate()
	player.capture_mouse = false
	world.add_child(player)
	terrain.set_camera(player.get_node(^"%Camera3D"))
	terrain.set_collision_target(player)
	player.water = BuiltWater.add_sea(terrain, 0.0)
	world.add_child(BuiltWater.open(_scratch("island"), player.water))
	var middles := 0
	var wet := 0
	var at_width := 0
	var small := []
	for brook: Dictionary in _brooks():
		var points: Array = brook.points
		for i in range(10, points.size() - 15, 6):
			var at := _place(points[i])
			var side := _way(points, i).orthogonal()
			var here := player.water.at(Vector3(at.x, 0, at.y))
			middles += 1
			if here == null:
				continue
			wet += int(absf(here.level - points[i][LEVEL]) < 0.2 and here.current.length() > 0.05)
			var far: float = points[i][WIDTH] / 2.0 * 1.5 + 0.1
			for sign: float in [-1.0, 1.0]:
				var beside := at + side * far * sign
				at_width += int(player.water.at(Vector3(beside.x, 0, beside.y)) == null)
			if absf(points[i][WIDTH] - 1.0) < 0.15 and points[i - 5][LEVEL] - points[i + 5][LEVEL] < 0.6:
				small.append(points[i])
	assert_gt(middles, 100)
	assert_gt(wet, 0.98 * middles, "water in the middle of the brooks")
	assert_gt(at_width, 0.93 * 2 * middles, "and none beside them")

	# One stands in a brook of 1 m, and does not swim.
	assert_gt(small.size(), 0)
	var spot: Array = small[small.size() / 2]
	player.global_position = Vector3(spot[X], spot[LEVEL] + 0.3, spot[Z])
	player.reset_physics_interpolation()
	terrain.collision.update()
	await wait_physics_frames(40)
	assert_false(player.swimming)
	assert_true(player.is_on_floor())
	assert_between(player.water.at(Vector3(spot[X], 0, spot[Z])).depth(), 0.02, 0.4)


func test_the_check_finds_brooks_that_run_wrong() -> void:
	if not _island():
		return
	OS.execute("cp", PackedStringArray(["-r", _scratch("island"), _scratch("brooks")]))
	var water := _json("brooks/ground/water.json")
	var path := _scratch("brooks/ground/streams.npy")
	var bytes := FileAccess.get_file_as_bytes(path)
	var header := bytes.slice(0, 10 + bytes.decode_u16(8))
	var numbers := bytes.slice(header.size()).to_float32_array()
	water.streams.sort_custom(func(one: Dictionary, other: Dictionary) -> bool: return one.count > other.count)
	# The longest runs up at one place; the second stands above its banks; the third ends where no water is.
	var up: Dictionary = water.streams[0]
	numbers[5 * int(up.first + up.count / 2) + LEVEL] += 0.5
	var high: Dictionary = water.streams[1]
	for i in range(high.first, high.first + high.count):
		numbers[5 * i + LEVEL] += 4.0
	var lost: Dictionary = water.streams[2]
	lost.flows_into = "main" if lost.flows_into != "main" else "beck"
	water.streams.sort_custom(func(one: Dictionary, other: Dictionary) -> bool: return one.first < other.first)
	_write("brooks/ground/water.json", water)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(header + numbers.to_byte_array())
	file.close()
	DirAccess.remove_absolute(_scratch("brooks/ground/wetness_x2z1.npy"))
	var result := _run("check_ground.py", ["--world", _scratch("brooks")])
	assert_eq(result[0], 1, result[1])
	for problem: String in ["brook \"%s\": it runs uphill at 1 points" % up.id, "brook \"%s\": it has ground lower than its water beside it at " % high.id,
			"brook \"%s\": it does not end in %s" % [lost.id, lost.flows_into], "tile x2z1: it has no wetness"]:
		assert_string_contains(result[1], problem)
	assert_false(result[1].contains("Traceback"), result[1])


func test_water_with_a_step_in_it_is_not_built() -> void:
	if not _island():
		return
	_broken("step", func(id: String, points: Array) -> void:
		if id == "west_arm":
			for point: Array in points:
				point[LEVEL] += 0.6)
	OS.execute("rm", PackedStringArray(["-rf", _scratch("step/water")]))
	var result := _run("build_water.py", ["--world", _scratch("step")])
	assert_eq(result[0], 1, result[1])
	assert_string_contains(result[1], "there is a step in the water at (")
	assert_false(DirAccess.dir_exists_absolute(_scratch("step/water")), "nothing is written")


## Down the river and into each arm, and down the beck into the river: one surface, that is at the
## level of the river, falls evenly, and runs the way the river does.
func test_the_water_is_one_where_rivers_meet_and_part() -> void:
	if not _island():
		return
	var level := WaterLevel.new()
	autofree(level)
	level.sea_level = 0.0
	autofree(BuiltWater.open(_scratch("island"), level))
	var rivers := _rivers()
	for id: String in rivers:
		var points: Array = rivers[id]
		var last: WaterLevel.Water = null
		var off := 0.0
		var step := 0.0
		var back := 0
		var backwards := 0
		for i in range(4, points.size() - 4):
			if points[i][LEVEL] < 0.4:
				break
			var at := _place(points[i])
			var here := level.at(Vector3(at.x, 0, at.y))
			if here == null:
				fail_test("%s has no water at %s" % [id, at])
				break
			assert_eq(here.kind, WaterLevel.RIVER)
			var fall: float = absf(points[i - 1][LEVEL] - points[i + 1][LEVEL])
			off = maxf(off, absf(here.level - points[i][LEVEL]) - 3.0 * fall)
			if last != null:
				step = maxf(step, absf(here.level - last.level) - 3.0 * fall)
				# Where an arm leaves it the two have different ways to go.
				back += int(last.to_sea < 200.0 and here.to_sea > last.to_sea + 1.0)
			# In the river that it joins or leaves the water goes that river's way.
			backwards += int(Vector2(here.current.x, here.current.z).dot(_way(points, i)) <= 0.0)
			last = here
		assert_lt(off, 0.06, "%s is at its level" % id)
		assert_lt(step, 0.03, "there is no step in %s" % id)
		assert_eq(backwards, 0, "%s runs on" % id)
		assert_eq(back, 0, "%s comes nearer to the sea" % id)

	# No place has two surfaces, but where a brook comes in: a side belongs to two triangles at most.
	var sides := {}
	for node: Node in autofree(BuiltWater.open(_scratch("island"))).get_children():
		var part := node as MeshInstance3D
		if part == null:
			continue
		var arrays := part.mesh.surface_get_arrays(0)
		var places: Array = Array(arrays[Mesh.ARRAY_VERTEX]).map(func(v: Vector3) -> Vector2i: return Vector2i(roundi((v.x + part.position.x) * 2), roundi((v.z + part.position.z) * 2)))
		var triangles: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, triangles.size(), 3):
			for side: Array in [[0, 1], [1, 2], [2, 0]]:
				var ends := [places[triangles[i + side[0]]], places[triangles[i + side[1]]]]
				ends.sort()
				sides[ends] = sides.get(ends, 0) + 1
	assert_gt(sides.size(), 1000)
	assert_eq(sides.values().max(), 2)


## The player's own scene, on the island as the game loads it: afloat and carried along in the river and in each arm, and the view
## under water is there, also where the river has the waves of the sea.
func test_the_player_swims_in_the_river_and_in_each_arm() -> void:
	if not _island():
		return
	var world := Node3D.new()
	add_child_autofree(world)
	var light := BuiltRegions.light()
	world.add_child(light)
	var terrain := BuiltRegions.open(_scratch("island"))
	assert_not_null(terrain)
	world.add_child(terrain)
	var player: Player = PLAYER.instantiate()
	player.capture_mouse = false
	world.add_child(player)
	terrain.set_camera(player.get_node(^"%Camera3D"))
	terrain.set_collision_target(player)
	player.water = BuiltWater.add_sea(terrain, 0.0, light.get_node(^"Sun"))
	world.add_child(BuiltWater.open(_scratch("island"), player.water))
	var view: UnderwaterView = terrain.get_node(^"UnderwaterView")
	var free := Camera3D.new()
	world.add_child(free)
	var rivers := _rivers()
	for id: String in ["main"] + ARMS:
		var points: Array = rivers[id]
		var i := points.size() / 2
		var at := _place(points[i])
		player.leave_water()
		player.velocity = Vector3.ZERO
		player.global_position = Vector3(at.x, points[i][LEVEL] - player.get_float_depth(), at.y)
		player.reset_physics_interpolation()
		terrain.collision.update()
		await wait_physics_frames(60)
		assert_true(player.swimming, "afloat in %s" % id)
		var here := player.water.at(player.global_position)
		assert_gt(here.depth(), 1.6, "%s is deep enough to dive" % id)
		assert_gt(here.width, 20.0, id)
		var from := player.global_position
		await wait_physics_frames(120)
		var way := player.global_position - from
		assert_gt(Vector2(way.x, way.z).dot(_way(points, i)), 0.3, "%s carries the player down in two seconds" % id)
		free.make_current()
		for up: float in [-0.5, 0.6]:
			free.global_position = Vector3(at.x, here.level + up, at.y)
			await wait_process_frames(2)
			assert_eq(view.visible, up < 0.0, "%.1f m above %s" % [up, id])
		(player.get_node(^"%Camera3D") as Camera3D).make_current()

		# Where it comes to the sea, the water is that of both: never lower than the sea, and its own
		# waves die out up the river.
		var waves := []
		for point: Array in points:
			var mouth := player.water.at(Vector3(point[X], 0, point[Z]))
			if mouth != null and mouth.kind == WaterLevel.RIVER and point[LEVEL] < 1.0:
				waves.append(mouth.waves)
				assert_gt(mouth.surface, player.water.sea_level + player.water.swell_at(Vector3(point[X], 0, point[Z]), mouth.ground) - 0.001)
		assert_gt(waves.size(), 5, id)
		assert_eq(waves[0], 0.0, "%s has none of its own" % id)
		assert_gt(waves[-1], 0.4, "%s has those of the sea at its mouth" % id)
