extends GutTest
## The rocks of the continent (#417; docs/design/world-building.md, "The rocks"): tools/worldgen/build_rocks.py lays the same ones each time, none on a road, in water,
## in a settlement, at the mouth of a cave or in a forest that has trees, none above the ground or without room to walk past it, each region with its own, and a
## landmark where it is put by hand; and it says what is wrong with its settings. On the kilometre that worldgen_trees_test.gd makes too, never on the continent. It
## needs the virtual environment of "The detailed ground"; without it (CI has none) its tests are pending.

const World := preload("res://tests/assets/worldgen_trees_test.gd")
const BUILD := "res://tools/worldgen/build_rocks.py"
const SCRATCH := "user://test_worldgen_rocks/"
## Where the landmark stands, and where the two regions meet.
const GATE := Vector2(-440, 430)
const MEET := 0.0

## Open land that has parts, and no trees.
const WASTE := [[-450, -480], [-250, -480], [-250, -300], [-450, -300]]

static var _is_made := false


func before_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", _scratch("")]))
	DirAccess.make_dir_recursive_absolute(_scratch(""))


func after_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", _scratch("")]))


func _scratch(path: String) -> String:
	return ProjectSettings.globalize_path(SCRATCH).path_join(path)


func _python() -> String:
	var venv := OS.get_environment("RPG_WORLDGEN_VENV")
	return (venv if not venv.is_empty() else OS.get_environment("HOME").path_join(".cache/rpg-worldgen/ground")).path_join("bin/python")


func _write(name: String, facts: Dictionary) -> void:
	FileAccess.open(_scratch(name), FileAccess.WRITE).store_string(JSON.stringify(facts))


## Granite in the west and ironstone in the east.
func _rocks() -> Dictionary:
	var region := func(from: float, to: float, sets: Dictionary, tone: Array) -> Dictionary:
		return {"seed": 3, "area": {"line": [[(from + to) / 2.0, -600], [(from + to) / 2.0, 600]], "within": (to - from) / 2.0}, "tone": tone, "parts": {"all": {"sets": sets}}}
	return {
		"kinds": {"granite_a": {}, "granite_house": {}, "iron_block": {}, "iron_d": {}, "sand_arch": {"tilt": 0.0}},
		"sets": {
			"houses": {"pieces": [{"kinds": {"granite_house": 1}, "size": [0.6, 1.2]}, {"kinds": {"granite_a": 1}, "count": [2, 5], "at": [4, 9], "size": [0.3, 1.2]}]},
			"blocks": {"pieces": [{"kinds": {"iron_block": 1, "iron_d": 1}, "count": [1, 3], "at": [0, 3], "size": [0.3, 1.0]}]},
		},
		"regions": {
			"grey": region.call(-600.0, MEET, {"houses": 6}, [1.0, 1.0, 1.0]),
			"red": region.call(MEET, 600.0, {"blocks": 14}, [1.5, 0.8, 0.5]),
		},
		"landmarks": [{"id": "gate", "name": "The Gate", "kind": "sand_arch", "at": [GATE.x, GATE.y], "from": [GATE.x, GATE.y - 60.0]}],
	}


## Makes the world, once for all tests. Without the environment the test is pending.
func _has_world() -> bool:
	if _is_made:
		return true
	var output := []
	if OS.execute(_python(), PackedStringArray(["-c", "import landlab"]), output, true) != 0:
		pending("there is no virtual environment with Landlab: " + _python())
		return false
	output.clear()
	_write("places.json", {"lake": [World.LAKE.x, World.LAKE.y, World.LAKE.z], "lake_level": World.LAKE_LEVEL, "wall": [World.WALL.x, World.WALL.y],
			"wood_x": World.WOOD_X, "river_z": World.RIVER_Z, "river_banks": World.RIVER_BANKS, "brook_z": World.BROOK_Z, "brook_wide": World.BROOK_WIDE,
			"road_z": World.ROAD_Z, "road_wide": World.ROAD_WIDE})
	var code := OS.execute(_python(), PackedStringArray(["-B", "-c", World.MAKE, ProjectSettings.globalize_path("res://tools/worldgen"), _scratch("world"), _scratch("places.json")]), output, true)
	assert_eq(code, 0, "".join(output))
	_write("layout.json", {
		"features": [{"id": "wood", "type": "forest", "outline": [[250, -500], [400, -500], [400, 500], [250, 500]]},
				{"id": "waste", "type": "desert", "outline": WASTE}],
		"settlements": [{"id": "hamlet", "at": [World.HAMLET.x, World.HAMLET.y], "radius": World.HAMLET.z},
				{"id": "town", "at": [60, 190], "outline": World.TOWN.map(func(corner: Vector2) -> Array: return [corner.x, corner.y])}],
	})
	_write("caves.json", {"caves": [{"id": "cave", "mouth": [World.MOUTH.x, World.MOUTH.y]}]})
	_write("forests.json", {"grounds": {"earth": 1.0}, "steep": [30, 41], "kinds": {"oak_tall": {"crown": 6.0, "free": 1.6, "size": [0.9, 1.1]}},
			"forests": {"wood": {"palette": "elderwood", "seed": 5, "layers": [{"id": "old", "pitch": 4.0, "share": 0.9, "apart": 0.7, "kinds": {"oak_tall": 1.0}}]},
				"waste": {"seed": 6, "area": WASTE, "layers": [], "parts": {"dunes": {"share": 1.0}}}}})
	_is_made = code == 0
	return _is_made


## Lays them by [param rocks], or only those of some tiles: [exit code, what it printed].
func _build(rocks: Dictionary, jobs := 2, only: Array[String] = []) -> Array:
	_write("rocks.json", rocks)
	var output := []
	var code := OS.execute("python3", PackedStringArray(["-B", ProjectSettings.globalize_path(BUILD), "--world", _scratch("world"), "--layout", _scratch("layout.json"),
			"--caves", _scratch("caves.json"), "--forests", _scratch("forests.json"), "--rocks", _scratch("rocks.json"), "--jobs", str(jobs)] + World.with_only(only)), output, true)
	return [code, "".join(output)]


func test_the_same_seed_lays_the_same_and_none_lies_in_the_way() -> void:
	if not _has_world():
		return
	var built := _build(_rocks())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var once := FileAccess.get_file_as_bytes(_scratch("world/rocks/rocks.bin"))
	var field: RockField = autofree(RockField.open(_scratch("world")))
	assert_not_null(field, "the game can read them")
	assert_gt(field.count(), 500)
	var highest := -INF
	var strays := 0
	var town := PackedVector2Array(World.TOWN)
	var in_way: Array[String] = []
	var circles: Array[Array] = []
	for rock in field.count():
		var kind := field.kind_of(rock)
		var lies := field.transform_of(rock)
		var at := Vector2(lies.origin.x, lies.origin.z)
		if kind == "sand_arch":
			assert_almost_eq(at, GATE, Vector2.ONE * 0.1)
			continue
		# A rock of a set may lie a little way over the border, which goes in and out.
		if (at.x < MEET) != kind.begins_with("granite") and absf(at.x - MEET) > 120.0:
			strays += 1
		if at.distance_to(Vector2(World.LAKE.x, World.LAKE.y)) > World.LAKE.z + 12.0 and (at.x < World.WALL.x - 25.0 or at.x > World.WALL.y + 25.0):
			highest = maxf(highest, lies.origin.y - (100.0 if at.x < World.WALL.x else 150.0))
		if absf(at.y - World.ROAD_Z) < World.ROAD_WIDE / 2.0 or absf(at.y - World.RIVER_Z) < World.RIVER_BANKS or absf(at.y - World.BROOK_Z) < World.BROOK_WIDE / 2.0 \
				or at.distance_to(Vector2(World.HAMLET.x, World.HAMLET.y)) < World.HAMLET.z or Geometry2D.is_point_in_polygon(at, town) \
				or at.distance_to(World.MOUTH) < 4.0 or (at.x > 250.0 and at.x < 400.0):
			in_way.append("%s at %s" % [kind, at])
	assert_eq(in_way, [] as Array[String], "none on a road, in water, in a settlement, in a cave or in a wood")
	assert_eq(strays, 0, "each region has its own")
	assert_lt(highest, 0.02, "none hangs above the ground")
	var waste := PackedVector2Array(WASTE.map(func(corner: Array) -> Vector2: return Vector2(corner[0], corner[1])))
	var there := range(field.count()).filter(func(rock: int) -> bool:
		var at := field.transform_of(rock).origin
		return Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), waste))
	assert_gt(there.size(), 20, "open land that only has parts keeps its rocks (#415)")
	_check_one_gets_past(field)
	assert_eq(field.landmarks.map(func(one: Dictionary) -> String: return one.name), ["The Gate"])
	var red := field.tones.get_image().get_pixelv(((Vector2(200, -400) - Vector2(field.tones_lie.x, field.tones_lie.y)) * field.tones_lie.z * field.tones.get_width()))
	assert_gt(red.r, 1.5 * red.b, "the ground there gets their colour")

	assert_eq(_build(_rocks(), 1)[0], 0)
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/rocks/rocks.bin")) == once, "the same again, however many parts at once")
	var other := _rocks()
	other.regions.grey.seed = 4
	assert_eq(_build(other)[0], 0)
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/rocks/rocks.bin")) != once, "another seed lays others")


## "A few tiles at a time" (#483).
func test_a_tile_is_as_in_a_build_of_all_and_the_others_stay() -> void:
	if not _has_world():
		return
	DirAccess.remove_absolute(_scratch("world/rocks/rocks.json"))
	var built := _build(_rocks(), 2, ["x1z0"])
	assert_eq(built[0], 2)
	assert_string_contains(built[1], "run build_rocks.py without it first")
	assert_eq(_build(_rocks())[0], 0)
	assert_string_contains(_build(_rocks(), 2, ["x2z0"])[1], "there is no such tile")
	var files := func() -> Array: return ["rocks.bin", "tones.bin", "rocks.json"].map(func(file: String) -> String: return FileAccess.get_md5(_scratch("world/rocks/" + file)))
	var whole: Array = files.call()
	var before := World.in_tile_or_not(autofree(RockField.open(_scratch("world"))))
	var fewer := _rocks()
	fewer.regions.red.parts.all.sets.blocks = 5
	fewer.regions.grey.parts.all.sets.houses = 2
	built = _build(fewer, 2, ["x1z0"])
	assert_eq(built[0], 0, built[1])
	var after := World.in_tile_or_not(autofree(RockField.open(_scratch("world"))))
	assert_true(after[1] == before[1], "the other tiles stay as they are")
	assert_lt(after[0].size(), 0.7 * before[0].size())
	built = _build(_rocks(), 1, ["x1z0"])
	assert_eq(built[0], 0, built[1])
	assert_eq(files.call(), whole, "as it was, also where it meets the others")


func test_no_large_one_hides_a_tree_that_stands_in_the_open() -> void:
	if not _has_world():
		return
	assert_eq(_build(_rocks())[0], 0)
	var houses := func() -> Array:
		var field: RockField = autofree(RockField.open(_scratch("world")))
		return range(field.count()).filter(func(rock: int) -> bool: return field.kind_of(rock) == "granite_house").map(func(rock: int) -> Vector2:
			var at := field.transform_of(rock).origin
			return Vector2(at.x, at.z))
	var before: Array = houses.call()
	var tree: Vector2 = before[0]
	# A windharp where one of them lies, as build_groves.py leaves it.
	DirAccess.make_dir_recursive_absolute(_scratch("world/trees"))
	var ground: String = JSON.parse_string(FileAccess.get_file_as_string(_scratch("world/rocks/rocks.json"))).ground
	_write("world/trees/trees.json", {"ground": ground, "count": 1, "squares": 1, "in_the_open": [[tree.x, tree.y]]})
	var numbers := PackedFloat32Array()
	numbers.resize(6 + 12)
	numbers[6] = tree.x
	numbers[8] = tree.y
	FileAccess.open(_scratch("world/trees/trees.bin"), FileAccess.WRITE).store_buffer(numbers.to_byte_array())
	var built := _build(_rocks())
	OS.execute("rm", PackedStringArray(["-rf", _scratch("world/trees")]))
	assert_eq(built[0], 0, built[1])
	var after: Array = houses.call()
	assert_eq(after.filter(func(at: Vector2) -> bool: return at.distance_to(tree) < 13.0), [])
	assert_gt(after.size(), before.size() - 12, "and elsewhere they lie as before")


## Of two large ones that do not touch, a player of 0.6 m wide gets through between.
func _check_one_gets_past(field: RockField) -> void:
	var tight := 0
	var large := range(field.count()).filter(func(rock: int) -> bool: return field.kind_of(rock) == "granite_house")
	assert_gt(large.size(), 20)
	for rock: int in large:
		var at := field.transform_of(rock)
		for other: int in field.near(at.origin, 14.0):
			if other <= rock or field.kind_of(other) != "granite_house":
				continue
			var gap := _gap(at, field.transform_of(other))
			if gap > 0.12 and gap < 0.6:
				tight += 1
	assert_eq(tight, 0)


var _foot: Array = []


## Metres between the feet of two blocks as large as a house.
func _gap(a: Transform3D, b: Transform3D) -> float:
	if _foot.is_empty():
		_foot = JSON.parse_string(FileAccess.get_file_as_string("res://assets/rocks/sizes.json")).granite_house.foot
	var round_it := func(lies: Transform3D) -> PackedVector2Array:
		var foot := PackedVector2Array()
		for i in _foot.size():
			var at := lies * Vector3(cos(TAU * i / _foot.size()) * _foot[i], 0.0, sin(TAU * i / _foot.size()) * _foot[i])
			foot.append(Vector2(at.x, at.z))
		return foot
	var one: PackedVector2Array = round_it.call(a)
	var two: PackedVector2Array = round_it.call(b)
	if not Geometry2D.intersect_polygons(one, two).is_empty():
		return 0.0
	var gap := INF
	for i in one.size():
		for k in two.size():
			var ends := Geometry2D.get_closest_points_between_segments(one[i], one[(i + 1) % one.size()], two[k], two[(k + 1) % two.size()])
			gap = minf(gap, ends[0].distance_to(ends[1]))
	return gap


func test_what_is_wrong_with_the_settings_is_said() -> void:
	if not _has_world():
		return
	var with := func(change: Callable) -> Dictionary:
		var rocks := _rocks()
		change.call(rocks)
		return rocks
	for wrong: Array in [
		[func(rocks: Dictionary) -> void: rocks.kinds["marble"] = {}, "there is no marble"],
		[func(rocks: Dictionary) -> void: rocks.regions.red.parts.all.sets["heaps"] = 1, "unknown heaps"],
		[func(rocks: Dictionary) -> void: rocks.erase("regions"), "rocks.json must have"],
		[func(rocks: Dictionary) -> void: rocks.landmarks[0].at = [0, World.ROAD_Z], "the landmark gate can't stand"],
	]:
		var built := _build(with.call(wrong[0]))
		assert_ne(built[0], 0)
		assert_string_contains(built[1], wrong[1])
