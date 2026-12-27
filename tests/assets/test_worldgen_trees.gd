extends GutTest
## The trees of the forests (#408; docs/design/world-building.md, "The trees"): tools/worldgen/build_trees.py gives the same
## trees each time, places none on a road, in water, in a settlement, at the mouth of a cave or on a steep wall, and says what is
## wrong with its settings. On a wood of a kilometre that this test makes, never on the continent. It needs the virtual
## environment of "The detailed ground"; without it (CI has none) its tests are pending.

const BUILD := "res://tools/worldgen/build_trees.py"
const SCRATCH := "user://test_worldgen_trees/"
const LAKE := Vector3(-340, 40, 60)  # x, z and how far it reaches
const LAKE_LEVEL := 97.0
const RIVER_Z := -330.0
const RIVER_BANKS := 6.0  # metres from its middle
const BROOK_Z := -200.0
const BROOK_WIDE := 1.6
const ROAD_Z := -80.0
const ROAD_WIDE := 3.8
## Up to here there is wood, and grassland beyond it.
const WOOD_X := 330.0
## From the first to the second x the ground goes up by 50 m.
const WALL := Vector2(180, 205)
const HAMLET := Vector3(-120, 220, 55)
const TOWN: Array[Vector2] = [Vector2(20, 120), Vector2(120, 140), Vector2(90, 260), Vector2(10, 230)]
const MOUTH := Vector2(-300, 330)
## Makes the world in the folder argv[2], by the places in the file argv[3]: a lake, a river, a brook and a road through a wood, and a steep wall in it.
const MAKE := """
import json, os, sys
sys.path.insert(0, sys.argv[1])
import numpy as np, courses, streams, tiles
folder, at = sys.argv[2], json.load(open(sys.argv[3]))
SIZE, BIOMES = 1024.0, ['sea', 'lake', 'grassland', 'plains', 'heath', 'forest', 'desert', 'rock', 'snow', 'marsh']
os.makedirs(os.path.join(folder, 'ground'))
def height(x, z):
    lake = np.clip((at['lake'][2] - np.hypot(x - at['lake'][0], z - at['lake'][1])) / 20, 0, 1)
    return 100 - 6 * lake + 50 * np.clip((x - at['wall'][0]) / (at['wall'][1] - at['wall'][0]), 0, 1)
x, z = np.meshgrid(*[np.arange(64) * 16.0 - 504.0] * 2)
lake = height(x, z) < at['lake_level']
np.save(os.path.join(folder, 'biome.npy'), np.where(lake, 1, np.where(x < at['wood_x'], 5, 2)).astype(np.uint8))
np.save(os.path.join(folder, 'feature.npy'), np.where(lake, 7, 0).astype(np.uint32))
def save(name, facts):
    with open(os.path.join(folder, name), 'w') as f:
        json.dump(facts, f)
save('map.json', {'size': SIZE, 'pixel': 16.0, 'seed': 7, 'sea_level': 0.0, 'rock_above': 2000.0, 'snow_above': 3000.0,
                  'biomes': BIOMES, 'rivers': [], 'features': {'7': 'mere'}})
along = np.arange(-540.0, 541.0, 2.0)
def line(*values):
    return np.column_stack([along, *(np.full(len(along), value) for value in values)])
save('ground/water.json', {'river_columns': [*courses.COLUMNS, 'bank'], 'lakes': [{'id': 'mere', 'level': at['lake_level']}],
                           'rivers': [{'id': 'river', 'points': line(at['river_z'], 99.0, 6.0, 0.8, at['river_banks']).tolist()}],
                           'streams': [{'id': 'brook', 'flows_into': 'sea', 'first': 0, 'count': len(along)}]})
np.save(os.path.join(folder, 'ground', 'streams.npy'), line(at['brook_z'], 99.8, at['brook_wide'], 0.2).astype(np.float32))
np.save(os.path.join(folder, 'ground', 'roads.npy'), line(at['road_z'], 100.0, at['road_wide']).astype(np.float32))
save('ground/roads.json', {'roads': [{'surface': 'earth', 'first': 0, 'count': len(along)}]})
ground = tiles.Tiles(os.path.join(folder, 'ground'), SIZE, 512.0, 2.0)
for tile in ground.names():
    x, z = ground.grid(tile).places()
    tiles.save(ground.height_path(tile), height(x, z).astype(np.float32))
    tiles.save(os.path.join(folder, 'ground', f'drained_{tile}.npy'), np.zeros(x.shape, np.float32))
    tiles.save(os.path.join(folder, 'ground', f'wetness_{tile}.npy'), np.zeros(x.shape, np.uint8))
save('ground/ground.json', {'size': SIZE, 'tile': 512.0, 'pixel': 2.0, 'sea_level': 0.0, 'input': 'made_up', 'tiles': {tile: 'made_up' for tile in ground.names()}})
"""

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
	var file := FileAccess.open(_scratch(name), FileAccess.WRITE)
	file.store_string(JSON.stringify(facts))
	file.close()


## A forest of four kinds: tall oaks as its roof, birches that like its edge, and hazels.
func _forests() -> Dictionary:
	return {
		"grounds": {"leaf_wood": 1.0, "earth": 0.6, "grassland": 0.02},
		"steep": [30, 41],
		"kinds": {
			"oak_tall": {"crown": 6.0, "free": 1.6, "size": [0.9, 1.1]},
			"oak_young": {"crown": 1.8, "free": 0.9, "size": [0.75, 1.2]},
			"birch": {"crown": 3.8, "free": 1.0, "size": [0.8, 1.1], "likes": {"edge": 3.0}},
			"hazel": {"crown": 3.0, "free": 2.0, "size": [0.8, 1.1]},
			"oak_tall_ivy": {"crown": 6.0, "free": 1.6, "size": [0.9, 1.1]},
		},
		"forests": {"wood": {"palette": "elderwood", "seed": 5, "layers": [
			{"id": "old", "pitch": 4.0, "share": 0.9, "apart": 0.7, "kinds": {"oak_tall": 3.0, "birch": 0.3}, "stands": [60, 0.5]},
			{"id": "young", "pitch": 3.0, "share": 0.5, "apart": 0.8, "kin": 1.5, "kinds": {"oak_young": 1.0, "hazel": 1.0}, "more": {"light": 1.0}},
		]}},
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
	_write("places.json", {"lake": [LAKE.x, LAKE.y, LAKE.z], "lake_level": LAKE_LEVEL, "wall": [WALL.x, WALL.y], "wood_x": WOOD_X, "river_z": RIVER_Z,
			"river_banks": RIVER_BANKS, "brook_z": BROOK_Z, "brook_wide": BROOK_WIDE, "road_z": ROAD_Z, "road_wide": ROAD_WIDE})
	var code := OS.execute(_python(), PackedStringArray(["-B", "-c", MAKE, ProjectSettings.globalize_path("res://tools/worldgen"), _scratch("world"), _scratch("places.json")]), output, true)
	assert_eq(code, 0, "".join(output))
	_write("layout.json", {
		"features": [{"id": "wood", "type": "forest", "outline": [[-500, -500], [400, -500], [400, 500], [-500, 500]]}],
		"settlements": [{"id": "hamlet", "at": [HAMLET.x, HAMLET.y], "radius": HAMLET.z},
				{"id": "town", "at": [60, 190], "outline": TOWN.map(func(corner: Vector2) -> Array: return [corner.x, corner.y])}],
	})
	_write("caves.json", {"caves": [{"id": "cave", "mouth": [MOUTH.x, MOUTH.y]}]})
	_is_made = code == 0
	return _is_made


## Places the trees by [param forests]: [exit code, what it printed].
func _build(forests: Dictionary, jobs := 2) -> Array:
	_write("forests.json", forests)
	var output := []
	var code := OS.execute("python3", PackedStringArray(["-B", ProjectSettings.globalize_path(BUILD), "--world", _scratch("world"), "--layout", _scratch("layout.json"),
			"--caves", _scratch("caves.json"), "--forests", _scratch("forests.json"), "--jobs", str(jobs), "--godot", OS.get_executable_path()]), output, true)
	return [code, "".join(output)]


func _trees() -> TreeField:
	var field := TreeField.open(_scratch("world"))
	assert_not_null(field, "the game can read them")
	return autofree(field) if field != null else null


func _places(field: TreeField) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for tree in field.count():
		found.append(field.transform_of(tree).origin)
	return found


func _flat(place: Vector3) -> Vector2:
	return Vector2(place.x, place.z)


func test_the_same_seed_gives_the_same_trees_and_none_stands_in_the_way() -> void:
	if not _has_world():
		return
	var built := _build(_forests())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var once := FileAccess.get_file_as_bytes(_scratch("world/trees/trees.bin"))
	var field := _trees()
	var places := _places(field)
	assert_gt(places.size(), 4000, "a wood")
	_check_nothing_is_in_the_way(places)
	_check_they_stand_on_the_ground(field, places)
	_check_they_look_grown(field, places)

	assert_eq(_build(_forests(), 1)[0], 0)
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/trees/trees.bin")) == once, "the same trees again, however many parts at once")

	# A part of it has the trees that the whole has there.
	var part := _forests()
	part.forests.wood["only"] = [[-200, -300], [100, -300], [100, 0], [-200, 0]]
	assert_eq(_build(part)[0], 0)
	var some := _places(_trees())
	assert_between(some.size(), 1000, places.size() / 2)
	# Places are written to the centimetre, so not right at its edge.
	var inside := func(at: Vector3) -> bool: return at.x > -199 and at.x < 99 and at.z > -299 and at.z < -1
	var before := places.filter(inside)
	var now := some.filter(inside)
	before.sort()
	now.sort()
	assert_true(now == before, "the same ones as before, %d and %d" % [now.size(), before.size()])

	var other := _forests()
	other.forests.wood.seed = 6
	assert_eq(_build(other)[0], 0)
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/trees/trees.bin")) != once, "another seed gives others")


func _check_nothing_is_in_the_way(places: Array[Vector3]) -> void:
	var town := PackedVector2Array(TOWN)
	# Name -> how far each place is from what must stay free, below 0 in it.
	var away := {
		"the road": func(at: Vector2) -> float: return absf(at.y - ROAD_Z) - ROAD_WIDE / 2.0,
		"the river": func(at: Vector2) -> float: return absf(at.y - RIVER_Z) - RIVER_BANKS,
		"the brook": func(at: Vector2) -> float: return absf(at.y - BROOK_Z) - BROOK_WIDE / 2.0,
		"the lake": func(at: Vector2) -> float: return at.distance_to(Vector2(LAKE.x, LAKE.y)) - LAKE.z + 10.0,
		"the hamlet": func(at: Vector2) -> float: return at.distance_to(Vector2(HAMLET.x, HAMLET.y)) - HAMLET.z,
		"the town": func(at: Vector2) -> float:
			var nearest := INF
			for i in TOWN.size():
				nearest = minf(nearest, at.distance_to(Geometry2D.get_closest_point_to_segment(at, TOWN[i], TOWN[(i + 1) % TOWN.size()])))
			return -nearest if Geometry2D.is_point_in_polygon(at, town) else nearest,
		"the mouth of the cave": func(at: Vector2) -> float: return at.distance_to(MOUTH) - 12.0,
		"the wall": func(at: Vector2) -> float: return maxf(WALL.x + 2.0 - at.x, at.x - WALL.y + 2.0),
	}
	for what: String in away:
		var nearest := INF
		var beside := 0
		for place in places:
			var far: float = away[what].call(_flat(place))
			nearest = minf(nearest, far)
			beside += int(far < 25.0)
		assert_gt(nearest, 0.5, "none stands in or on " + what)
		assert_gt(beside, 10, "but there are trees near " + what)


func _check_they_stand_on_the_ground(field: TreeField, places: Array[Vector3]) -> void:
	var highest := -INF
	var lowest := INF
	for place in places:
		# As in MAKE, away from the lake and the foot and the top of the wall, where the ground of 2 m is less sharp.
		if _flat(place).distance_to(Vector2(LAKE.x, LAKE.y)) > LAKE.z + 4.0 and (place.x < WALL.x - 4.0 or place.x > WALL.y + 4.0):
			var up := place.y - (100.0 if place.x < WALL.x else 150.0)
			highest = maxf(highest, up)
			lowest = minf(lowest, up)
	assert_between(highest, -0.05, 0.05, "none floats")
	assert_gt(lowest, -0.3, "and none is buried")


func _check_they_look_grown(field: TreeField, places: Array[Vector3]) -> void:
	var birches := Vector2i.ZERO
	var all := Vector2i.ZERO
	var tight := 0
	for tree in places.size():
		var kind := field.kind_of(tree)
		if places[tree].x > WOOD_X - 45.0:
			all.x += 1
			birches.x += int(kind == "birch")
		elif places[tree].x < WALL.x - 60.0:
			all.y += 1
			birches.y += int(kind == "birch")
		if tree % 20 == 0:
			tight += field.near(places[tree], 1.2).size() - 1
	assert_gt(all.x, 100)
	assert_gt(float(birches.x) / all.x, 1.5 * birches.y / all.y, "birches at the edge: %s of %s, edge and inside" % [birches, all])
	assert_eq(tight, 0, "one can walk between any two")


## Ivy (#409) makes another kind of a tree, and moves none.
func test_some_trees_have_ivy_where_they_stood_without() -> void:
	if not _has_world():
		return
	assert_eq(_build(_forests())[0], 0)
	var without := _trees()
	var before := _places(without)
	var forests := _forests()
	forests.forests.wood["ivy"] = {"on": {"oak_tall": "oak_tall_ivy"}, "share": 0.8, "groups": [60, 0.4, 0.05]}
	var built := _build(forests)
	assert_eq(built[0], 0, built[1])
	var field := _trees()
	var after := _places(field)
	var counts := {}
	for tree in field.count():
		counts[field.kind_of(tree)] = counts.get(field.kind_of(tree), 0) + 1
	before.sort()
	after.sort()
	assert_true(before == after, "all stand where they did")
	assert_gt(counts.get("oak_tall_ivy", 0), 50, "%s" % counts)
	assert_gt(counts.get("oak_tall", 0), 50, "but not all oaks have it")


func test_what_is_wrong_with_the_settings_is_said() -> void:
	if not _has_world():
		return
	var wrong := {
		"there is no species palm": func(forests: Dictionary) -> void: forests.kinds["palm"] = {"crown": 3.0, "free": 1.0, "size": [1, 1]},
		"there is no ground lava": func(forests: Dictionary) -> void: forests.grounds["lava"] = 1.0,
		"there is no forest jungle": func(forests: Dictionary) -> void: forests.forests["jungle"] = forests.forests.wood,
		"unknown kind beech": func(forests: Dictionary) -> void: forests.forests.wood.layers[0].kinds["beech"] = 1.0,
		"goes by an unknown moon": func(forests: Dictionary) -> void: forests.kinds.birch.likes["moon"] = 1.0,
		"the ivy of wood has an unknown kind vine": func(forests: Dictionary) -> void:
			forests.forests.wood["ivy"] = {"on": {"oak_tall": "vine"}, "share": 0.5, "groups": [60, 0.4, 0.05]},
		"needs pitch": func(forests: Dictionary) -> void: forests.forests.wood.layers[0].erase("pitch"),
	}
	for part: String in wrong:
		var forests := _forests()
		wrong[part].call(forests)
		var built := _build(forests)
		assert_eq(built[0], 2, part)
		assert_string_contains(built[1], part)
