extends GutTest
## The coarse map of the world (#245; docs/design/world-building.md, "The
## coarse map"): tools/worldgen/build_world.py builds the same layers every
## time, a change to one feature stays near it, rivers run down to a lake or
## the sea, and a bad layout fails with the feature's name. And
## tools/worldgen/check_world.py finds what is wrong with a built world. It uses
## a small layout of its own on a small map, never the real one: the built world
## is output, which is checked by hand (#269). It needs python3 with numpy;
## without it (CI may have none) its tests are pending.

const TOOL := "res://tools/worldgen/build_world.py"
const SMALL := "res://tests/fixtures/worldgen/layout.json"
## A river for ships, with a delta and tributaries.
const SHIP_RIVER := "res://tests/fixtures/worldgen/ship_river.json"
const CHECK := "res://tools/worldgen/check_world.py"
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


func _small(path := SMALL) -> Dictionary:
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	layout.seed = int(layout.seed)  # Godot reads every number as a float.
	return layout


func _feature(layout: Dictionary, id: String) -> Dictionary:
	return layout.features.filter(func(f: Dictionary) -> bool: return f.id == id)[0]


## A settlement of the layout, for the small world: a town, or what [param more] makes of it.
func _settlement(id: String, at: Array, more := {}) -> Dictionary:
	var settlement := {"id": id, "name": id.capitalize(), "kind": "town", "at": at, "radius": 60,
			"people": ["human"], "others": ["elf"], "why": "A ford."}
	settlement.merge(more, true)
	return settlement


## Puts into [param layout] a settlement of every kind, on dry land.
func _settle(layout: Dictionary) -> void:
	layout.settlements = [
		_settlement("bigton", [500, -100], {"kind": "city", "outline": [[380, -250], [640, -220], [600, 20], [400, 40]], "underground": true}),
		_settlement("village", [-200, 150]),
		_settlement("hollow", [600, 800], {"kind": "camp", "people": ["goblin"], "others": [], "tribe": "The Pots", "in_use": true}),
		_settlement("old_hollow", [450, 900], {"kind": "camp", "people": ["goblin"], "others": [], "tribe": "The Pots", "in_use": false}),
		_settlement("ring", [-600, 0], {"kind": "grove", "people": ["dryad"], "others": []}),
		_settlement("dell", [-450, -100], {"kind": "grove", "people": ["fairy"], "others": []}),
	]
	layout.settlements[0].erase("radius")
	layout.roads = [{"between": ["bigton", "village"], "through": [[100, 0]]}, {"between": ["ring"], "never": true}]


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


## They are planned on the map (#381), and what is planned changes nothing of it.
func test_the_settlements_change_no_layer_of_the_map() -> void:
	if not _has("numpy"):
		return
	assert_eq(_build_layout(_small(), "empty")[0], 0)
	assert_eq(_map("empty").settlements, [], "a layout needs none")
	var layout := _small()
	_settle(layout)
	var result := _build_layout(layout, "settled")
	assert_eq(result[0], 0, result[1])
	for layer in LAYERS:
		assert_true(FileAccess.get_file_as_bytes(_scratch("settled/%s.npy" % layer))
				== FileAccess.get_file_as_bytes(_scratch("empty/%s.npy" % layer)), "%s is the same" % layer)
	var settled := {}
	for settlement: Dictionary in _map("settled").settlements:
		settled[settlement.id] = settlement
	assert_eq(settled.keys(), ["bigton", "dell", "hollow", "old_hollow", "ring", "village"])
	assert_eq([settled.ring.kind, settled.ring.people, settled.ring.biome], ["grove", ["dryad"], "forest"])
	assert_eq([settled.hollow.tribe, settled.hollow.in_use, settled.old_hollow.in_use], ["The Pots", true, false])
	assert_gt(settled.village.height, 0.0)
	assert_string_contains(result[1], "old_hollow         camp   Old Hollow at (450, 900)")
	assert_string_contains(result[1], "goblin; The Pots, not in use")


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


## A river grows with the land that drains into it (#290): it starts small, gets wider where
## another joins it, starts with the water of the lake it leaves, and winds on its way.
func test_rivers_start_small_and_grow() -> void:
	if not _has("numpy"):
		return
	var layout := _small()
	layout.features.append({"id": "tarn_out", "type": "river", "name": "Tarn Out", "source": [-800, -200]})
	# The mere runs out into the long river, which is still small there.
	_feature(layout, "outflow").merge({"valley": 300, "course": [[650, 150, 25], [300, 300, 20], [0, 450, 15], [100, 1600, 0]]})
	var result := _build_layout(layout, "growing")
	assert_eq(result[0], 0, result[1])
	_check_rivers("growing")
	assert_eq(_check("growing")[0], 0)
	var map := _map("growing")
	assert_eq(map.river_columns, ["x", "z", "level", "width", "depth"])
	var rivers := {}
	for river: Dictionary in map.rivers:
		rivers[river.id] = river
		var narrower := 0
		var sharpest := 0.0
		var crosses := 0
		for i in range(1, river.points.size()):
			var at: Array = river.points[i]
			var before: Array = river.points[i - 1]
			narrower += int(at[3] < before[3] or at[4] < before[4])
			if i > 1:
				var way := _way(river.points, i)
				sharpest = maxf(sharpest, absf(_way(river.points, i - 1).angle_to(way)))
				for j in range(1, i - 1):
					crosses += int(Geometry2D.segment_intersects_segment(Vector2(at[0], at[1]), Vector2(before[0], before[1]),
							Vector2(river.points[j][0], river.points[j][1]), Vector2(river.points[j - 1][0], river.points[j - 1][1])) != null)
		assert_eq(narrower, 0, "%s never gets narrower or shallower" % river.id)
		assert_lt(rad_to_deg(sharpest), 35.0, "%s has no corner" % river.id)
		assert_eq(crosses, 0, "%s does not cross itself" % river.id)
		assert_gt(river.points[-1][3], river.points[0][3], "%s ends wider than it starts" % river.id)
		if river.from_lake.is_empty():
			assert_between(river.points[0][3], 1.0, 3.0, "%s is a brook at its source" % river.id)
			assert_between(river.points[0][4], 0.1, 0.5, "%s is ankle to knee deep there" % river.id)

	# What a river has is as its width squared, less that of a spring.
	var spring: float = rivers.long_river.points[0][3] ** 2
	var side: Array = rivers.outflow.points[-1]
	var main: Array = rivers.long_river.points
	var at := range(main.size()).filter(func(i: int) -> bool: return main[i][0] == side[0] and main[i][1] == side[1])
	assert_eq(at.size(), 1)
	assert_eq(rivers.outflow.joins, "long_river")
	# Within a few metres, but without a notch in its bank (#304).
	var on := _further(main, at[0], 1.5)
	assert_gt(main[on][3], 1.5 * main[at[0]][3], "it is clearly wider where another river has joined it")
	assert_almost_eq(main[on][3] ** 2 - main[at[0]][3] ** 2, side[3] ** 2 - spring, 1.5, "by what that one has")
	assert_lt(main[at[0]][3] - main[at[0] - 1][3], 0.1, "not all at once")

	assert_gt(main[-1][3], 6.0 * main[0][3], "from a brook to a river")

	assert_eq([rivers.tarn_beck.ends_in, rivers.tarn_out.from_lake], ["tarn", "tarn"])
	assert_gt(rivers.tarn_out.points[0][3], rivers.tarn_beck.points[-1][3], "out of the tarn runs all that ran into it")

	var first := Vector2(main[0][0], main[0][1])
	assert_gt(rivers.long_river.length / first.distance_to(Vector2(main[-1][0], main[-1][1])), 1.05, "it winds")
	assert_gt(_spread_of_bends(main), 0.4, "no two bends are the same: 0.31 was a zigzag (#304)")


## Its level goes over into the steeper river above it without a step (#304), but that does not
## reach up to its source in the mountains, or it would lie deep in the ground there.
func test_a_river_for_ships_can_begin_high_in_the_mountains() -> void:
	if not _has("numpy"):
		return
	var layout := _small(SHIP_RIVER)
	_feature(layout, "main").course[0][2] = 450
	assert_eq(_build_layout(layout, "high_source")[0], 0)
	var result := _check("high_source")
	assert_eq(result[0], 0, result[1])


## A river for ships (#303) is as wide as the layout says from where they can sail it to the
## sea, and falls gently; its arms leave it, reach the sea and carry together what it had; and
## a tributary joins it from each side.
func test_a_river_for_ships_with_a_delta() -> void:
	if not _has("numpy"):
		return
	var result := _build_layout(_small(SHIP_RIVER), "ships")
	assert_eq(result[0], 0, result[1])
	_check_rivers("ships")
	result = _check("ships")
	assert_eq(result[0], 0, result[1])
	var rivers := {}
	for river: Dictionary in _map("ships").rivers:
		rivers[river.id] = river
	var main: Array = rivers.main.points
	var first := int(rivers.main.ships_from)
	assert_between(first, 1, main.size() - 1)
	assert_lt(Vector2(main[first][0], main[first][1]).distance_to(Vector2(-100, 0)), 400.0, "about where the layout says")
	assert_null(rivers.west_beck.ships_from)
	assert_almost_eq(main[first][3], 110.0, 1.0)

	# It gets that wide little by little, and narrower only where an arm leaves it.
	var splits := {}
	for arm: String in ["west_arm", "east_arm"]:
		assert_eq([rivers[arm].arm_of, rivers[arm].joins, rivers[arm].ends_in], ["main", "", "sea"], arm)
		var start: Array = rivers[arm].points[0]
		var at := range(main.size()).filter(func(i: int) -> bool: return main[i][0] == start[0] and main[i][1] == start[1])
		assert_eq(at.size(), 1, "%s begins in the river" % arm)
		assert_eq(start[2], main[at[0]][2], "%s begins at its level" % arm)
		splits[at[0]] = arm
	var narrowing := {}  # The points of it where it gets narrower for an arm.
	var starts := splits.keys()
	starts.sort()
	var went := 0.0
	for start: int in starts:
		var arm: Array = rivers[splits[start]].points[0]
		went += arm[3] * arm[4]
		var end := _further(main, start, 1.5)
		for i in range(start, end + 1):
			narrowing[i] = true
		assert_lt(main[end][3], main[start][3] - 5.0, "%s takes water" % splits[start])
	var carried: float = main[narrowing.keys().max()][3] * main[narrowing.keys().max()][4] + went
	assert_almost_eq(carried / (main[starts[0] - 1][3] * main[starts[0] - 1][4]), 1.0, 0.03, "what goes on and the arms carry what came")
	for i in range(1, main.size()):
		var change: float = main[i][3] - main[i - 1][3]
		if (change < 0.0 and i not in narrowing) or change < -3.0 or (i < first and change > 1.0):
			fail_test("its width goes from %s to %s m at point %d" % [main[i - 1][3], main[i][3], i])
	var narrowest: float = main.slice(first).map(func(p: Array) -> float: return p[3]).min()
	assert_gt(narrowest, 100.0)

	# No fall in it is steeper than the one before it, so it has no rapids.
	var steeper := 0
	for i in range(first + 40, main.size() - 20, 20):
		steeper += int(main[i][2] - main[i + 20][2] > main[i - 20][2] - main[i][2] + 0.02)
	assert_eq(steeper, 0, "it falls ever more gently")

	var sides := {}
	for beck: String in ["west_beck", "east_beck"]:
		assert_eq(rivers[beck].joins, "main")
		var points: Array = rivers[beck].points
		sides[signf(points[0][0] - points[-1][0])] = beck
		var steepest := 0.0
		for i in range(points.size() - 30, points.size()):
			steepest = maxf(steepest, points[i - 1][2] - points[i][2])
		assert_lt(steepest, 1.0, "%s does not fall into it" % beck)
	assert_eq(sides.size(), 2, "one from each side")


func test_the_check_by_hand_finds_what_is_wrong_with_a_river_for_ships() -> void:
	if not _has("numpy"):
		return
	assert_eq(_build_layout(_small(SHIP_RIVER), "bad_ships")[0], 0)
	var map := _map("bad_ships")
	var rivers := {}
	for river: Dictionary in map.rivers:
		rivers[river.id] = river
	var main: Array = rivers.main.points
	var first := int(rivers.main.ships_from)
	rivers.main.ships_from = first  # Godot reads every number as a float.
	main[first + 20][3] = 80
	main[first + 30][4] = 3
	for point: Array in main.slice(0, first + 60):
		point[2] += 5
	map.fixed_points[0].at = [main[first + 5][0], main[first + 5][1]]
	rivers.east_arm.ends_in = "tarn"
	rivers.west_arm.points[0][3] = 20
	# It runs over the river, and ends in it all the same.
	var across: Array = main[first + 90]
	var beck: Array = rivers.west_beck.points
	beck.insert(beck.size() - 1, [across[0] + 300, across[1], beck[-1][2], 5, 0.5])
	var file := FileAccess.open(_scratch("bad_ships/map.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(map))
	file.close()
	var result := _check("bad_ships")
	assert_eq(result[0], 1, result[1])
	for problem: String in ["river \"main\": ships need it 100 m wide, and it is 80.0 m at", "river \"main\": ships need it 4 m deep, and it is 3.0 m at",
			"river \"main\": ships cannot sail up where it falls", "river \"main\": it gets narrower at",
			"river \"main\": it runs through fixed point \"quay\"", "where west_arm and east_arm leave it, they carry",
			"river \"main\": its delta has 2 arms that reach the sea, not 3 or more", "it crosses west_beck at"]:
		assert_string_contains(result[1], problem)


## The point of a river that lies so many [param times] its width further than [param from], or a little more.
func _further(points: Array, from: int, times: float) -> int:
	var left: float = times * points[from][3]
	var i := from
	while i < points.size() - 1 and left > -points[from][3]:
		i += 1
		left -= _way(points, i).length()
	return i


## How much the lengths of a river's bends differ: their standard deviation, as a part of their mean.
func _spread_of_bends(points: Array) -> float:
	var turns := PackedFloat32Array()
	for i in range(2, points.size()):
		turns.append(_way(points, i - 1).angle_to(_way(points, i)))
	var bends := PackedFloat32Array()
	var before := 0.0
	var length := 0.0
	for i in range(1, turns.size() - 1):
		var turn := turns[i - 1] + turns[i] + turns[i + 1]
		length += _way(points, i + 1).length()
		if turn * before < 0.0:
			bends.append(length)
			length = 0.0
		before = turn
	var mean := 0.0
	for bend in bends:
		mean += bend / bends.size()
	var spread := 0.0
	for bend in bends:
		spread += (bend - mean) ** 2 / bends.size()
	return sqrt(spread) / mean


func _way(points: Array, i: int) -> Vector2:
	return Vector2(points[i][0] - points[i - 1][0], points[i][1] - points[i - 1][1])


## Checks every river of a built map against its layers.
func _check_rivers(out: String) -> void:
	var map := _map(out)
	var water: PackedByteArray = _layer(out, "water")
	var height: PackedFloat32Array = _layer(out, "height")
	var across := roundi(map.size / map.pixel)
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
				# Between two pixels the ground is that of neither.
				var highest := height[pixel]
				for near: int in [-across - 1, -across, 1 - across, -1, 1, across - 1, across, across + 1]:
					highest = maxf(highest, height[pixel + near])
				above_ground += int(points[i][2] > highest + 0.01)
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
		"a river for ships without its width": [func(l: Dictionary) -> void: _feature(l, "main").erase("ship_width"),
				"river \"main\": \"ships_from\" and \"ship_width\" go together", SHIP_RIVER],
		"a river for ships that gets narrower": [func(l: Dictionary) -> void: _feature(l, "main").ship_width = [150, 110],
				"river \"main\": \"ship_width\" must be two widths in metres, the second at least the first", SHIP_RIVER],
		"an arm of nothing": [func(l: Dictionary) -> void: _feature(l, "west_arm").arm_of = "nile",
				"river \"west_arm\": \"arm_of\" must be a river with a \"course\" that is no arm itself and joins no other, and \"nile\" is not", SHIP_RIVER],
		"an arm of an arm": [func(l: Dictionary) -> void: _feature(l, "west_arm").arm_of = "east_arm",
				"that is no arm itself and joins no other, and \"east_arm\" is not", SHIP_RIVER],
		"an arm with more than there is": [func(l: Dictionary) -> void: _feature(l, "west_arm").share = 1.5,
				"river \"west_arm\": \"share\" must be a number between 0 and 1", SHIP_RIVER],
		"arms that take all": [func(l: Dictionary) -> void: _feature(l, "west_arm").share = 0.8,
				"river \"main\": its arms take all its water", SHIP_RIVER],
		"an arm that ends on dry land": [func(l: Dictionary) -> void: _feature(l, "west_arm").course.pop_back(),
				"river \"west_arm\": its course does not come to a lake or the sea", SHIP_RIVER],
		"a river that joins nothing": [func(l: Dictionary) -> void: _feature(l, "west_beck").joins = "nile",
				"river \"west_beck\": \"joins\" must be a river, and \"nile\" is not", SHIP_RIVER],
		"a river that joins itself": [func(l: Dictionary) -> void: _feature(l, "west_beck").joins = "west_beck",
				"river \"west_beck\": the river that it joins comes back to it", SHIP_RIVER],
		"a river that does not come to the one it joins": [func(l: Dictionary) -> void: _feature(l, "west_beck").course.pop_back(),
				"river \"west_beck\": it finds no way along its course to a lake or the sea, or to \"main\"", SHIP_RIVER],
		"settlements that are no list": [func(l: Dictionary) -> void: l.settlements = {}, "world: \"settlements\" must be a list"],
		"a town outside the world": [func(l: Dictionary) -> void: l.settlements[1].merge({"id": "far", "at": [2030, 0]}, true),
				"settlement \"far\": (2090, 60) is outside the world"],
		"a town in the sea": [func(l: Dictionary) -> void: l.settlements[1].merge({"id": "wet", "at": [-1900, 1900]}, true),
				"settlement \"wet\": (-1900, 1900) is outside the land, in the sea"],
		"a town in a lake": [func(l: Dictionary) -> void: l.settlements[1].merge({"id": "wet", "at": [650, 150]}, true),
				"settlement \"wet\": (650, 150) is under water, in lake \"mere\""],
		"a camp in a camp": [func(l: Dictionary) -> void: l.settlements[3].at = [590, 900],
				"settlement \"old_hollow\": it overlaps settlement \"hollow\""],
		"a town over the edge of a city": [func(l: Dictionary) -> void: l.settlements[4].at = [350, -100],
				"settlement \"ring\": it overlaps settlement \"bigton\""],
		"a town in the middle of a city": [func(l: Dictionary) -> void: l.settlements[4].merge({"at": [500, -100], "radius": 5}, true),
				"settlement \"ring\": it overlaps settlement \"bigton\""],
		"a city over a city": [func(l: Dictionary) -> void:
				l.settlements[4].merge({"at": [360, -100], "outline": [[340, -120], [700, -110], [340, -80]]}, true)
				l.settlements[4].erase("radius"),
				"settlement \"ring\": it overlaps settlement \"bigton\""],
		"an unknown kind": [func(l: Dictionary) -> void: l.settlements[1].kind = "hamlet",
				"settlement \"village\": unknown kind \"hamlet\" (one of city, town, camp, grove)"],
		"an unknown people": [func(l: Dictionary) -> void: l.settlements[1].others = ["orc"],
				"settlement \"village\": unknown people \"orc\" (one of human, elf, dwarf, gnome, goblin, dryad, fairy)"],
		"a people twice": [func(l: Dictionary) -> void: l.settlements[1].others = ["human"],
				"settlement \"village\": \"human\" is in its peoples twice"],
		"a town of nobody": [func(l: Dictionary) -> void: l.settlements[1].people = [],
				"settlement \"village\": \"people\" must name one people or more"],
		"a settlement's id used twice": [func(l: Dictionary) -> void: l.settlements[3].id = "hollow",
				"settlement \"hollow\": the id is used twice"],
		"a settlement with the id of a feature": [func(l: Dictionary) -> void: l.settlements[3].id = "mere",
				"settlement \"mere\": the id is used twice"],
		"a settlement away from its fixed point": [func(l: Dictionary) -> void: l.settlements[1].at = [-200, 200],
				"settlement \"village\": it must be at (-200, 150), as the fixed point with its id"],
		"a town without a reason": [func(l: Dictionary) -> void: l.settlements[1].erase("why"),
				"settlement \"village\": \"why\" is missing"],
		"a camp without a tribe": [func(l: Dictionary) -> void: l.settlements[2].erase("tribe"),
				"settlement \"hollow\": \"tribe\" is missing"],
		"a town without a size": [func(l: Dictionary) -> void: l.settlements[1].erase("radius"),
				"settlement \"village\": it needs either a \"radius\" or an \"outline\""],
		"a city beside its outline": [func(l: Dictionary) -> void: l.settlements[0].at = [200, -100],
				"settlement \"bigton\": its \"at\" must lie inside its \"outline\""],
		"roads that are no list": [func(l: Dictionary) -> void: l.roads = {}, "world: \"roads\" must be a list"],
		"a road to nowhere": [func(l: Dictionary) -> void: l.roads[0].between[1] = "atlantis",
				"road \"bigton - atlantis\": there is no settlement \"atlantis\""],
		"a road with one end": [func(l: Dictionary) -> void: l.roads[0].between = ["bigton"],
				"road \"bigton\": \"between\" must be the ids of two settlements, or of one that \"never\" has a road"],
		"a road from a town to itself": [func(l: Dictionary) -> void: l.roads[0].between = ["bigton", "bigton"],
				"road \"bigton - bigton\": \"between\" must be the ids of two settlements"],
		"a road twice": [func(l: Dictionary) -> void: l.roads.append({"between": ["village", "bigton"]}),
				"road \"village - bigton\": it is there twice"],
		"a road to the fairies": [func(l: Dictionary) -> void: l.roads[0].between[1] = "dell",
				"road \"bigton - dell\": no road goes to a grove of fairies"],
		"a road to where none goes": [func(l: Dictionary) -> void: l.roads[0].between[1] = "ring",
				"road \"bigton - ring\": no road goes to one of them, by another entry"],
		"a road that is not there, through a point": [func(l: Dictionary) -> void: l.roads[0].never = true,
				"road \"bigton - village\": a road that is \"never\" there goes \"through\" nothing"],
		"a road through the sky": [func(l: Dictionary) -> void: l.roads[0].through = [[1, 2, 3]],
				"road \"bigton - village\": \"through\" must be a list of points [x, z]"],
		"a road outside the world": [func(l: Dictionary) -> void: l.roads[0].through = [[5000, 0]],
				"road \"bigton - village\": (5000, 0) is outside the world"],
	}
	for case: String in cases:
		var layout := _small(cases[case][2] if cases[case].size() > 2 else SMALL)
		if "settlement" in cases[case][1] or cases[case][1].begins_with("road "):
			_settle(layout)
		if not cases[case][1].begins_with("road "):
			layout.erase("roads")
		cases[case][0].call(layout)
		var result := _build_layout(layout, "bad")
		assert_eq(result[0], 1, "%s fails: %s" % [case, result[1]])
		assert_string_contains(result[1], cases[case][1])
		assert_false(result[1].contains("Traceback"), case)
	assert_false(DirAccess.dir_exists_absolute(_scratch("bad")), "a bad layout writes nothing")


func test_a_settlement_lies_beside_a_river_and_not_in_it() -> void:
	if not _has("numpy"):
		return
	var layout := _small()
	assert_eq(_build_layout(layout, "dry")[0], 0)
	var points: Array = _map("dry").rivers.filter(func(r: Dictionary) -> bool: return r.id == "long_river")[0].points
	var at := [points[points.size() / 2][0], points[points.size() / 2][1]]
	layout.settlements = [_settlement("bridge", at)]
	var result := _build_layout(layout, "in_river")
	assert_eq(result[0], 1, result[1])
	assert_string_contains(result[1], "settlement \"bridge\": (%s, %s) is under water, in river \"long_river\"" % [snapped(at[0], 0.001), snapped(at[1], 0.001)])
	layout.settlements[0].at[0] -= 70
	assert_eq(_build_layout(layout, "by_river")[0], 0, "its footprint may lie over the river")
	# On the shore of the mere, but nearly all of it in the water.
	layout.settlements = [_settlement("pier", [330, 150], {"outline": [[320, 130], [800, 60], [800, 240], [320, 170]]})]
	layout.settlements[0].erase("radius")
	result = _build_layout(layout, "pier")
	assert_eq(result[0], 1, result[1])
	assert_string_contains(result[1], "% of its footprint is under water")


func test_it_writes_the_previews_and_a_summary() -> void:
	if not _has("numpy") or not _has("PIL"):
		return
	var layout := _small()
	_settle(layout)
	var result := _build_layout(layout, "pictures", [])
	assert_eq(result[0], 0, result[1])
	for picture: String in ["relief", "biomes", "overview", "features"]:
		var image := Image.load_from_file(_scratch("pictures/%s.png" % picture))
		assert_not_null(image, picture)
		if image:
			assert_eq(image.get_size(), Vector2i(2048, 2048), picture)
	var text := FileAccess.get_file_as_string(_scratch("pictures/summary.txt"))
	for part: String in ["Land: ", "forest ", "Highest point: ", "side_beck", "joins long_river", "ends in tarn", "village"]:
		assert_string_contains(text, part)
	assert_string_contains(result[1], text.strip_edges(), "it prints the summary too")


## Runs check_world.py on the world built into [param out]: [exit code, output].
func _check(out: String) -> Array:
	var output := []
	var code := OS.execute("python3", PackedStringArray(["-B", ProjectSettings.globalize_path(CHECK),
			"--world", _scratch(out)]), output, true)
	return [code, "".join(output)]


func test_the_check_by_hand_finds_what_is_wrong_with_a_built_world() -> void:
	if not _has("numpy"):
		return
	assert_eq(_build_layout(_small(), "checked")[0], 0)
	var result := _check("checked")
	assert_eq(result[0], 0, result[1])
	assert_string_contains(result[1], "PASSED: 4 rivers, 13 features, 1 fixed points")

	var map := _map("checked")
	var side: Dictionary = map.rivers.filter(func(r: Dictionary) -> bool: return r.id == "side_beck")[0]
	side.points[2][2] = 500
	side.points = side.points.slice(0, -3)
	side.deepest_cut = 228.0
	map.features["77"] = "atlantis"
	map.fixed_points[0].at = [-1900, 1900]
	map.fixed_points.append({"id": "mossbrook", "at": [-200, 150]})
	var file := FileAccess.open(_scratch("checked/map.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(map))
	file.close()
	result = _check("checked")
	assert_eq(result[0], 1, result[1])
	for problem: String in ["river \"side_beck\": it runs uphill at 1 points", "it runs above the ground at 1 points",
			"river \"side_beck\": it lies in a cut of 228 m", "it does not end in long_river, which it joins", "feature \"atlantis\": it does not show on the map",
			"fixed point \"village\": it is not on dry land", "there is no river \"river_moss\"",
			"Mossbrook: no pass lies to the south"]:
		assert_string_contains(result[1], problem)
	assert_eq(_check("no_world")[0], 2, "without a built world")
