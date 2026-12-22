extends GutTest
## The coarse map of the world (#245; docs/design/world-building.md, "The
## coarse map"): tools/worldgen/build_world.py builds the same layers every
## time, a change to one feature stays near it, rivers run down to a lake or
## the sea, and a bad layout fails with the feature's name. It uses a small
## layout of its own on a small map, and then checks the real one,
## data/world/layout.json. It needs python3 with numpy; without it (CI may
## have none) its tests are pending.

const TOOL := "res://tools/worldgen/build_world.py"
const SMALL := "res://tests/fixtures/worldgen/layout.json"
const LAYOUT := "res://data/world/layout.json"
const SCRATCH := "user://test_worldgen/"
const LAYERS: Array[String] = ["height", "land", "biome", "water", "water_level", "feature"]
## Metres from a lake's shore, before or after a change, beyond which the
## change may alter no height: terrain.py's LAKE_MARGIN and BEND_REACH.
const LAKE_REACH := 940.0
## The numbers in the water layer (terrain.py's WATER).
enum Water { NONE, SEA, LAKE, RIVER }


func before_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", _scratch("")]))
	DirAccess.make_dir_recursive_absolute(_scratch(""))


func after_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", _scratch("")]))


func _scratch(path: String) -> String:
	return ProjectSettings.globalize_path(SCRATCH).path_join(path)


## Whether python3 has [param module]; when it doesn't, the test is pending.
func _has(module: String) -> bool:
	var found := OS.execute("python3", PackedStringArray(["-c", "import " + module])) == 0
	if not found:
		pending("python3 with %s is not installed" % module)
	return found


func _small() -> Dictionary:
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SMALL))
	layout.seed = int(layout.seed)  # Godot reads every number as a float.
	return layout


func _feature(layout: Dictionary, id: String) -> Dictionary:
	return layout.features.filter(func(f: Dictionary) -> bool: return f.id == id)[0]


## Writes [param layout] and builds it into the directory [param out];
## returns [exit code, combined output].
func _build_layout(layout: Dictionary, out: String, extra: Array = ["--layers-only"]) -> Array:
	var spec := _scratch(out + ".json")
	var file := FileAccess.open(spec, FileAccess.WRITE)
	file.store_string(JSON.stringify(layout))
	file.close()
	return _build(spec, out, ["--pixel", "32"] + extra)


func _build(spec: String, out: String, extra: Array) -> Array:
	var args := PackedStringArray([ProjectSettings.globalize_path(TOOL), "--spec", spec, "--out", _scratch(out)])
	for item: String in extra:
		args.append(item)
	var output := []
	# -B: no __pycache__ in the project.
	var code := OS.execute("python3", PackedStringArray(["-B"]) + args, output, true)
	return [code, "".join(output)]


func _map(out: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(_scratch(out + "/map.json")))


## The numbers of a layer: a .npy file is a header, whose length is at byte
## 8, and then the raw values.
func _layer(out: String, layer: String) -> Variant:
	var bytes := FileAccess.get_file_as_bytes(_scratch(out + "/%s.npy" % layer))
	var values := bytes.slice(10 + bytes.decode_u16(8))
	match layer:
		"height", "water_level":
			return values.to_float32_array()
		"feature":
			return values.to_int32_array()
	return values


## Where in a layer the pixel is that holds (x, z).
func _index(map: Dictionary, x: float, z: float) -> int:
	var across := int(map.size / map.pixel)
	return floori((z + map.size / 2) / map.pixel) * across + floori((x + map.size / 2) / map.pixel)


func test_the_same_layout_gives_the_same_bytes_in_any_order() -> void:
	if not _has("numpy"):
		return
	var layout := _small()
	var first := _build_layout(layout, "first")
	assert_eq(first[0], 0, first[1])
	assert_eq(_build_layout(layout, "again")[0], 0)
	layout.features.reverse()
	assert_eq(_build_layout(layout, "reversed")[0], 0)
	for layer in LAYERS:
		var bytes := FileAccess.get_file_as_bytes(_scratch("first/%s.npy" % layer))
		assert_gt(bytes.size(), 128 * 128, layer)
		for out: String in ["again", "reversed"]:
			assert_true(FileAccess.get_file_as_bytes(_scratch("%s/%s.npy" % [out, layer])) == bytes,
					"%s is the same, %s" % [layer, out])


func test_changing_a_lake_changes_the_height_only_near_it() -> void:
	if not _has("numpy"):
		return
	assert_eq(_build_layout(_small(), "before")[0], 0)
	var before: PackedFloat32Array = _layer("before", "height")
	var map := _map("before")
	var old: Dictionary = _feature(_small(), "mere")
	var changes := {"moved": {"center": [500, 300]}, "resized": {"radius": 280}}
	for change: String in changes:
		var layout := _small()
		var lake := _feature(layout, "mere")
		lake.merge(changes[change], true)
		var result := _build_layout(layout, change)
		assert_eq(result[0], 0, result[1])
		var after: PackedFloat32Array = _layer(change, "height")
		var near := 0
		var far := 0
		var wrong := 0
		for i in before.size():
			var at := Vector2(i % 128 + 0.5, i / 128 + 0.5) * float(map.pixel) - Vector2.ONE * float(map.size) / 2
			var from_shore := INF
			for shape: Dictionary in [old, lake]:
				from_shore = minf(from_shore, at.distance_to(Vector2(shape.center[0], shape.center[1])) - shape.radius)
			if from_shore <= LAKE_REACH:
				near += int(before[i] != after[i])
			else:
				far += 1
				wrong += int(before[i] != after[i])
		assert_gt(near, 50, "%s: the lake did change the map" % change)
		assert_gt(far, 4000, "%s: much of the map is far from it" % change)
		assert_eq(wrong, 0, "%s: no height farther than %d m from the lake changed" % [change, LAKE_REACH])


func test_every_river_runs_down_to_a_lake_or_the_sea() -> void:
	if not _has("numpy"):
		return
	assert_eq(_build_layout(_small(), "rivers")[0], 0)
	_check_rivers("rivers")
	var rivers := {}
	for river: Dictionary in _map("rivers").rivers:
		rivers[river.id] = river
	assert_eq(rivers.size(), 4)
	assert_eq(rivers.long_river.ends_in, "sea")
	assert_eq(rivers.tarn_beck.ends_in, "tarn")
	assert_eq(rivers.outflow.ends_in, "sea", "a river from a lake leaves it")
	assert_eq(rivers.side_beck.joins, "long_river")


## Checks every river of a built map against its layers.
func _check_rivers(out: String) -> void:
	var map := _map(out)
	var water: PackedByteArray = _layer(out, "water")
	var height: PackedFloat32Array = _layer(out, "height")
	var by_id := {}
	for river: Dictionary in map.rivers:
		by_id[river.id] = river
	for river: Dictionary in map.rivers:
		var points: Array = river.points
		assert_gt(points.size(), 1, "%s has a course" % river.id)
		var uphill := 0
		var above_ground := 0
		var gaps := 0
		for i in points.size():
			var pixel := _index(map, points[i][0], points[i][1])
			# A lake's height is its bed.
			if water[pixel] == Water.RIVER:
				above_ground += int(points[i][2] > height[pixel] + 0.01)
			if i > 0:
				uphill += int(points[i][2] > points[i - 1][2])
				gaps += int(Vector2(points[i][0] - points[i - 1][0], points[i][1] - points[i - 1][1]).length() > map.pixel * 1.5)
		assert_eq(uphill, 0, "%s never runs uphill" % river.id)
		assert_eq(above_ground, 0, "%s never runs above the ground" % river.id)
		assert_eq(gaps, 0, "%s has no gaps" % river.id)
		var last := _index(map, points[-1][0], points[-1][1])
		if river.joins:
			assert_eq(water[last], Water.RIVER, "%s ends in a river" % river.id)
			var meets: bool = by_id[river.joins].points.any(
					func(p: Array) -> bool: return p[0] == points[-1][0] and p[1] == points[-1][1])
			assert_true(meets, "%s ends in %s" % [river.id, river.joins])
			assert_eq(river.ends_in, by_id[river.joins].ends_in)
		else:
			assert_eq(water[last], Water.SEA if river.ends_in == "sea" else Water.LAKE, "%s ends in water" % river.id)


func test_a_bad_layout_fails_and_names_the_feature() -> void:
	if not _has("numpy"):
		return
	var cases := {
		"unknown type": [func(l: Dictionary) -> void: _feature(l, "downs").type = "swamp",
				"feature \"downs\": unknown type \"swamp\""],
		"a point outside the world": [func(l: Dictionary) -> void: _feature(l, "spine").line[1] = [600, -2100],
				"mountains \"spine\": (600, -2100) is outside the world"],
		"a circle outside the world": [func(l: Dictionary) -> void: _feature(l, "wood").center = [-1900, 0],
				"forest \"wood\": (-2250, -350) is outside the world"],
		"a fixed point in the sea": [func(l: Dictionary) -> void: l.fixed_points[0].at = [-1900, 1900],
				"fixed point \"village\": (-1900, 1900) is under water, in the sea"],
		"a fixed point in a lake": [func(l: Dictionary) -> void: l.fixed_points[0].at = [650, 150],
				"fixed point \"village\": (650, 150) is under water, in lake \"mere\""],
		"a fixed point outside the world": [func(l: Dictionary) -> void: l.fixed_points[0].at = [0, 5000],
				"fixed point \"village\": (0, 5000) is outside the world"],
		"a missing field": [func(l: Dictionary) -> void: _feature(l, "tarn").erase("depth"),
				"lake \"tarn\": \"depth\" is missing"],
		"a misspelt field": [func(l: Dictionary) -> void: _feature(l, "tarn").deepth = 3,
				"lake \"tarn\": unknown field \"deepth\""],
		"a wrong value": [func(l: Dictionary) -> void: _feature(l, "downs").height = -4,
				"hills \"downs\": \"height\" must be a number above 0"],
		"an id used twice": [func(l: Dictionary) -> void: _feature(l, "tarn").id = "mere",
				"lake \"mere\": the id is used twice"],
		"a course that rises": [func(l: Dictionary) -> void: _feature(l, "long_river").course[2][2] = 31,
				"river \"long_river\": its course rises from 30 m to 31 m at (0, 400)"],
		"a source in the sea": [func(l: Dictionary) -> void: _feature(l, "side_beck").source = [1900, 1900],
				"river \"side_beck\": its source is in the sea"],
		"a course that ends on dry land": [func(l: Dictionary) -> void: _feature(l, "long_river").course.pop_back(),
				"river \"long_river\": it finds no way along its course to a lake or the sea"],
		"land at the edge": [func(l: Dictionary) -> void: _feature(l, "island").radius = 2048,
				"coast \"island\": it reaches the edge of the world"],
		"a lake in the sea": [func(l: Dictionary) -> void: _feature(l, "tarn").center = [-1500, -200],
				"lake \"tarn\": it runs into the sea"],
		"lakes too close": [func(l: Dictionary) -> void: _feature(l, "tarn").center = [300, 150],
				"lake \"tarn\": it is less than 600 m from lake \"mere\""],
	}
	for case: String in cases:
		var layout := _small()
		cases[case][0].call(layout)
		var result := _build_layout(layout, "bad")
		assert_eq(result[0], 1, "%s fails: %s" % [case, result[1]])
		assert_string_contains(result[1], cases[case][1])
		assert_false(result[1].contains("Traceback"), case)
	assert_false(DirAccess.dir_exists_absolute(_scratch("bad")), "a bad layout writes nothing")


func test_it_writes_the_previews_and_a_summary() -> void:
	if not _has("numpy") or not _has("PIL"):
		return
	var result := _build_layout(_small(), "pictures", [])
	assert_eq(result[0], 0, result[1])
	for picture: String in ["relief", "biomes", "overview"]:
		var image := Image.load_from_file(_scratch("pictures/%s.png" % picture))
		assert_not_null(image, picture)
		if image:
			assert_eq(image.get_size(), Vector2i(2048, 2048), picture)
	var text := FileAccess.get_file_as_string(_scratch("pictures/summary.txt"))
	for part: String in ["Land: ", "forest ", "Highest point: ", "side_beck", "joins long_river", "ends in tarn", "village"]:
		assert_string_contains(text, part)
	assert_string_contains(result[1], text.strip_edges(), "it prints the summary too")


func test_the_committed_layout_fits_mossbrook() -> void:
	if not _has("numpy"):
		return
	var result := _build(ProjectSettings.globalize_path(LAYOUT), "world", ["--layers-only"])
	assert_eq(result[0], 0, result[1])
	if result[0] != 0:
		return
	_check_rivers("world")
	var map := _map("world")
	assert_eq(map.size, 16384.0)
	var height: PackedFloat32Array = _layer("world", "height")
	var biome: PackedByteArray = _layer("world", "biome")
	var features: PackedInt32Array = _layer("world", "feature")
	var fixed: Array = map.fixed_points.filter(func(p: Dictionary) -> bool: return p.id == "mossbrook")
	assert_eq(fixed.size(), 1, "Mossbrook is a fixed point")
	var home := Vector2(fixed[0].at[0], fixed[0].at[1])
	var at := _index(map, home.x, home.y)
	assert_eq(_layer("world", "land")[at], 1, "Mossbrook is on land")
	assert_eq(_layer("world", "water")[at], Water.NONE, "and dry")

	var river: Dictionary = map.rivers.filter(func(r: Dictionary) -> bool: return r.id == "river_moss")[0]
	var nearest := Vector2(INF, INF)
	for point: Array in river.points:
		if Vector2(point[0], point[1]).distance_to(home) < nearest.distance_to(home):
			nearest = Vector2(point[0], point[1])
	assert_between(nearest.x - home.x, 50.0, 250.0, "the river runs on its east side")
	assert_lt(absf(nearest.y - home.y), 100.0)
	assert_eq(river.ends_in, "sea", "and reaches the sea")
	assert_eq(river.joins, "", "under its own name")

	# North is -z.
	for distance: float in [800.0, 1200.0, 1600.0, 2000.0]:
		var north := _index(map, home.x, home.y - distance)
		assert_eq(map.biomes[biome[north]], "forest", "the Elderwood, %d m north" % distance)
	assert_gt(height[_index(map, home.x, home.y - 1600.0)], height[at] + 20.0, "it is on hills")
	var pass_found := false
	for distance in range(200, 2000, 16):
		pass_found = pass_found or _name(map, features[_index(map, home.x, home.y + distance)]) == "south_pass"
	assert_true(pass_found, "a pass lies to the south")

	var on_map := {}
	for number in features:
		on_map[number] = true
	var names := on_map.keys().map(func(number: int) -> String: return _name(map, number))
	for id: String in map.features.values():
		assert_has(names, id, "%s shows on the map" % id)


## The id of the feature that a number in the feature layer stands for. The
## layer's numbers are unsigned.
func _name(map: Dictionary, number: int) -> String:
	return map.features.get(str(number & 0xFFFFFFFF), "")
