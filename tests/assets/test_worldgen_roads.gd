extends GutTest
## The roads (#382; docs/design/world-building.md, "The roads"): tools/worldgen/roads.py joins the settlements of a
## small island, over a river and round a grove of fairies, as build_ground.py lays them; tools/worldgen/paint.py
## paints them; and tools/worldgen/check_ground.py finds what is wrong with them. It never uses the
## continent: that is output, which is checked by hand (#269). It needs the virtual environment
## of test_worldgen_ground.gd; without it (CI has none) its tests are pending.

const TOOLS := "res://tools/worldgen/"
const SMALL := "res://tests/fixtures/worldgen/layout.json"
const SCRATCH := "user://test_worldgen_roads/"
const COLUMNS := 4

static var _built := []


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


## Runs one of the tools, or a line of Python with what it needs: [exit code, combined output].
func _run(program: String, args: Array) -> Array:
	# -B: no __pycache__ in the project.
	var argv := PackedStringArray(["-B"] + ([ProjectSettings.globalize_path(TOOLS + program)] if program.ends_with(".py") else ["-c", program]))
	for item: String in args:
		argv.append(item)
	var output := []
	var code := OS.execute(_venv().path_join("bin/python"), argv, output, true)
	return [code, "".join(output)]


func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(_scratch(path)))


## What changes in the roads is written back with whole numbers, as they were.
func _write_roads(facts: Dictionary) -> void:
	for road: Dictionary in facts.roads:
		road.first = int(road.first)
		road.count = int(road.count)
	_write("island/ground/roads.json", facts)


func _write(path: String, value: Variant) -> void:
	var file := FileAccess.open(_scratch(path), FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()


func _settlement(id: String, kind: String, people: String, at: Array, radius: float) -> Dictionary:
	var found := {"id": id, "name": id.capitalize(), "kind": kind, "at": at, "radius": radius, "people": [people], "others": [], "why": "For the test."}
	if kind == "camp":
		found.merge({"tribe": "The Pots", "in_use": true})
	return found


func _layout() -> Dictionary:
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SMALL))
	layout.seed = int(layout.seed)
	layout.settlements = [
		_settlement("bigton", "city", "human", [450, -120], 110),
		_settlement("village", "town", "human", [-200, 150], 60),
		_settlement("cogs", "town", "gnome", [-250, 900], 50),
		_settlement("leaves", "town", "elf", [-1000, 250], 50),
		_settlement("far_leaves", "town", "elf", [-850, 850], 50),
		_settlement("hollow", "camp", "goblin", [700, 850], 40),
		_settlement("ring", "grove", "dryad", [-650, -60], 40),
		_settlement("silence", "grove", "dryad", [-420, 560], 40),
		_settlement("dell", "grove", "fairy", [-550, 210], 40),
	]
	layout.roads = [
		{"between": ["cogs", "village"], "through": [[-60, 600]], "about": "By the river."},
		{"between": ["silence"], "never": true},
	]
	return layout


## Builds the island with its roads, once for all tests; returns whether that worked.
func _island() -> bool:
	if OS.execute(_venv().path_join("bin/python"), PackedStringArray(["-c", "import landlab"])) != 0:
		pending("there is no virtual environment with Landlab in " + _venv())
		return false
	if _built.is_empty():
		_write("layout.json", _layout())
		_built = _run("build_ground.py", ["--spec", _scratch("layout.json"), "--out", _scratch("island"), "--tile", "1024", "--jobs", "4"])
	assert_eq(_built[0], 0, _built[1])
	return _built[0] == 0


func _roads(world := "island") -> Array:
	return _json(world + "/ground/roads.json").roads


## The points of a road: x, z, its height and its width.
func _points(road: Dictionary, world := "island") -> PackedFloat32Array:
	var bytes := FileAccess.get_file_as_bytes(_scratch(world + "/ground/roads.npy"))
	var all := bytes.slice(10 + bytes.decode_u16(8)).to_float32_array()
	return all.slice(int(road.first) * COLUMNS, int(road.first + road.count) * COLUMNS)


## Which settlements can be reached from [param from] by road.
func _reached(from: String) -> Dictionary:
	var found := {from: true}
	var count := 0
	while count < found.size():
		count = found.size()
		for road: Dictionary in _roads():
			if found.has(road.from) or found.has(road.to):
				found[road.from] = true
				found[road.to] = true
	return found


func test_every_town_is_reached_and_only_who_wants_it() -> void:
	if not _island():
		return
	var found := _reached("bigton")
	for id: String in ["village", "cogs", "leaves", "far_leaves", "hollow", "ring"]:
		assert_true(found.has(id), id)
	assert_false(found.has("silence"), "where the layout says there is never one")
	assert_false(found.has("dell"), "a grove of fairies")
	assert_eq(_json("island/ground/roads.json").by_ship, [])


func test_what_they_are_goes_by_who_lives_at_their_ends() -> void:
	if not _island():
		return
	var kinds := {}
	for road: Dictionary in _roads():
		for end: String in [road.from, road.to]:
			kinds[end] = kinds.get(end, []) + [[road.importance, road.surface, road.width]]
	var widths: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/roads.json")).width
	assert_eq(kinds.bigton[0].slice(0, 2), ["lesser", "cobbles"], "a town near a city of humans")
	assert_eq(kinds.far_leaves[0].slice(0, 2), ["lesser", "trail"], "elves")
	assert_eq(kinds.hollow[0].slice(0, 2), ["track", "track"], "goblins")
	assert_eq(kinds.ring[0].slice(0, 2), ["path", "deer_path"], "dryads")
	assert_true(kinds.cogs.any(func(kind: Array) -> bool: return kind[1] == "earth" and kind[2] < widths.earth.lesser), "gnomes have narrow ones: %s" % [kinds.cogs])


func test_they_run_round_the_groves_and_through_the_points_of_the_layout() -> void:
	if not _island():
		return
	var nearest := {}
	for road: Dictionary in _roads():
		var points := _points(road)
		for i in range(0, points.size(), COLUMNS):
			var at := Vector2(points[i], points[i + 1])
			for place: Array in [["dell", Vector2(-550, 210)], ["silence", Vector2(-420, 560)], ["through", Vector2(-60, 600)]]:
				nearest[place[0]] = minf(nearest.get(place[0], INF), at.distance_to(place[1]))
	assert_gt(nearest.dell, 40.0 + 25.0)
	assert_gt(nearest.silence, 40.0)
	assert_lt(nearest.through, 25.0)


func test_they_cross_the_river_at_a_place_that_is_known() -> void:
	if not _island():
		return
	var crossings := []
	for road: Dictionary in _roads():
		for crossing: Dictionary in road.crossings:
			crossings.append(crossing)
			assert_true(crossing.kind in ["ford", "bridge"])
			assert_gt(crossing.width, 0.0)
			assert_gt(crossing.square, 45.0, "nearly square to it: %s" % crossing)
			if crossing.kind == "bridge":
				assert_gt(crossing.height, crossing.level + 0.4)
	assert_true(crossings.any(func(crossing: Dictionary) -> bool: return crossing.over == "river"), "the river is between the city and the village")


func test_they_are_no_steeper_than_the_settings_say() -> void:
	if not _island():
		return
	var steepest: Dictionary = _json("island/ground/roads.json").steepest
	for road: Dictionary in _roads():
		var points := _points(road)
		var most := 0.0
		for i in range(COLUMNS, points.size(), COLUMNS):
			var step := Vector2(points[i] - points[i - COLUMNS], points[i + 1] - points[i - COLUMNS + 1]).length()
			most = maxf(most, absf(points[i + 2] - points[i - COLUMNS + 2]) / maxf(step, 0.001))
		assert_lt(most, steepest[road.importance] + 0.002, "%s - %s" % [road.from, road.to])


## With the same ground, laid again from the start.
func test_the_same_input_gives_the_same_roads() -> void:
	if not _island():
		return
	assert_eq(OS.execute("cp", PackedStringArray(["-r", _scratch("island"), _scratch("again")])), 0)
	const FILES: Array[String] = ["roads.json", "roads.npy", "height_x1z1.npy", "height_x2z1.npy", "water.json"]
	for file in FILES:
		DirAccess.remove_absolute(_scratch("again/ground/" + file))
	var result := _run("build_ground.py", ["--spec", _scratch("layout.json"), "--out", _scratch("again"), "--tile", "1024", "--jobs", "2"])
	assert_eq(result[0], 0, result[1])
	for file in FILES:
		var first := FileAccess.get_file_as_bytes(_scratch("island/ground/" + file))
		assert_gt(first.size(), 0, file + " is there")
		assert_true(FileAccess.get_file_as_bytes(_scratch("again/ground/" + file)) == first, file)


## Beside the road is its own ground, and the red of the colour says how far its middle is.
func test_they_are_painted() -> void:
	if not _island():
		return
	var road: Dictionary = _roads().filter(func(one: Dictionary) -> bool: return one.surface == "cobbles")[0]
	var points := _points(road)
	var i := int(road.count / 2) * COLUMNS
	var script := "import sys, json; sys.path.insert(0, sys.argv[1]); import ground_env, grids, paint, numpy as np\n" \
			+ "p = paint.Painter(sys.argv[2]); g = grids.Grid(float(sys.argv[3]) - 32, float(sys.argv[4]) - 32, 2.0, 33)\n" \
			+ "across, number = p._road_at(g)\n" \
			+ "print(json.dumps([float(np.abs(across[16, 16])), paint.GROUNDS[number[16, 16]], float(np.abs(across).max()), int((number < 0).sum())]))"
	var result := _run(script, [ProjectSettings.globalize_path(TOOLS), _scratch("island"), str(snappedf(points[i], 2)), str(snappedf(points[i + 1], 2))])
	assert_eq(result[0], 0, result[1])
	var found: Array = JSON.parse_string(result[1].strip_edges().split("\n")[-1])
	assert_lt(found[0], 1.0, "on the road")
	assert_eq(found[1], "cobbles")
	assert_eq(found[2], 4.0, "none near, at the edge of the square")
	assert_gt(found[3], 300.0, "where nothing of it is painted")


func test_the_check_finds_nothing_wrong_and_then_what_is() -> void:
	if not _island():
		return
	var problems := func() -> String:
		var result := _run("check_ground.py", ["--world", _scratch("island")])
		assert_false(result[1].contains("Traceback"), result[1])
		# What it says of the rest of this island is for test_worldgen_ground.gd.
		return "\n".join(Array(result[1].split("\n")).filter(func(line: String) -> bool: return line.to_lower().contains("road")))
	assert_false(problems.call().contains("check_ground.py: road"), problems.call())
	assert_string_contains(problems.call(), "Roads, lesser: ")
	var facts := _json("island/ground/roads.json")
	var changed: Dictionary = facts.duplicate(true)
	changed.roads = changed.roads.filter(func(road: Dictionary) -> bool: return not "cogs" in [road.from, road.to])
	_write_roads(changed)
	assert_string_contains(problems.call(), "the roads: none goes from cogs to the other towns")
	changed = facts.duplicate(true)
	for road: Dictionary in changed.roads:
		road.crossings = []
	changed.steepest.lesser = 0.001
	_write_roads(changed)
	var found: String = problems.call()
	assert_string_contains(found, "it runs in a river or a brook at")
	assert_string_contains(found, "it is too steep")
	changed = facts.duplicate(true)
	changed.settlements[0][1] += 100
	_write_roads(changed)
	assert_string_contains(problems.call(), "they are of an earlier layout")
	_write_roads(facts)


func test_wrong_settings_are_named() -> void:
	if not _island():
		return
	var script := "import sys; sys.path.insert(0, sys.argv[1]); import roads\n" \
			+ "try:\n    roads.read_settings(sys.argv[2])\nexcept roads.SettingsError as error:\n    print(error)"
	var cases := {
		"it must have cobbled": func(settings: Dictionary) -> void: settings.erase("cobbled"),
		"\"through\" must have": func(settings: Dictionary) -> void: settings.through.erase("marsh"),
		"\"steepest\" and \"ford\" must have": func(settings: Dictionary) -> void: settings.ford.erase("main"),
		"\"width\" must have": func(settings: Dictionary) -> void: settings.width.erase("trail"),
		"no road can be narrower than": func(settings: Dictionary) -> void: settings.width.deer_path.path = 0.8,
	}
	for problem: String in cases:
		var settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/roads.json"))
		cases[problem].call(settings)
		_write("settings.json", settings)
		var result := _run(script, [ProjectSettings.globalize_path(TOOLS), _scratch("settings.json")])
		assert_string_contains(result[1], problem)
