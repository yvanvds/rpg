extends GutTest
## What the tests of tools/worldgen/build_trees.py share (docs/design/world-building.md, "The trees"), which are test_worldgen_trees.gd and the
## test_worldgen_trees_*.gd beside it: a wood of a kilometre that they make, never the continent, and the forest that they grow on it. It is no test itself. It needs the
## virtual environment of "The detailed ground"; without it (CI has none) the tests are pending.

const BUILD := "res://tools/worldgen/build_trees.py"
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
## The glade that is placed by hand: x, z and its size.
const HAND := Vector3(-420, -140, 15)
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
    return 100 + at.get('swells', 0.0) * np.sin(x / 37.0) * np.cos(z / 41.0) - 6 * lake + 50 * np.clip((x - at['wall'][0]) / (at['wall'][1] - at['wall'][0]), 0, 1)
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


## Up to where there is wood in the world of a script, and how many metres its ground, which is flat, goes up and down.
var wood_x := WOOD_X
var swells := 0.0
var _is_made := false


func before_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", _scratch("")]))
	DirAccess.make_dir_recursive_absolute(_scratch(""))


func after_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", _scratch("")]))


## A folder of its own for each script, for they run side by side.
func _scratch(path: String) -> String:
	return ProjectSettings.globalize_path("user://%s/" % (get_script() as Script).resource_path.get_file().get_basename()).path_join(path)


func _python() -> String:
	var venv := OS.get_environment("RPG_WORLDGEN_VENV")
	return (venv if not venv.is_empty() else OS.get_environment("HOME").path_join(".cache/rpg-worldgen/ground")).path_join("bin/python")


func _write(name: String, facts: Dictionary) -> void:
	var file := FileAccess.open(_scratch(name), FileAccess.WRITE)
	# In its own order, which that of the kinds in the files follows.
	file.store_string(JSON.stringify(facts, "", false))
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
	_is_made = _make("world", wood_x)
	return _is_made


## Makes such a world in the folder [param name], with wood up to [param up_to].
func _make(name: String, up_to: float) -> bool:
	var output := []
	_write("places.json", {"lake": [LAKE.x, LAKE.y, LAKE.z], "lake_level": LAKE_LEVEL, "wall": [WALL.x, WALL.y], "wood_x": up_to, "river_z": RIVER_Z,
			"river_banks": RIVER_BANKS, "brook_z": BROOK_Z, "brook_wide": BROOK_WIDE, "road_z": ROAD_Z, "road_wide": ROAD_WIDE, "swells": swells})
	var code := OS.execute(_python(), PackedStringArray(["-B", "-c", MAKE, ProjectSettings.globalize_path("res://tools/worldgen"), _scratch(name), _scratch("places.json")]), output, true)
	assert_eq(code, 0, "".join(output))
	_write("layout.json", {
		"features": [{"id": "wood", "type": "forest", "outline": [[-500, -500], [400, -500], [400, 500], [-500, 500]]}],
		"settlements": [{"id": "hamlet", "at": [HAMLET.x, HAMLET.y], "radius": HAMLET.z},
				{"id": "town", "at": [60, 190], "outline": TOWN.map(func(corner: Vector2) -> Array: return [corner.x, corner.y])}],
	})
	_write("caves.json", {"caves": [{"id": "cave", "mouth": [MOUTH.x, MOUTH.y]}]})
	return code == 0


## Places the trees by [param forests]: [exit code, what it printed].
func _build(forests: Dictionary, jobs := 2, more: Array[String] = []) -> Array:
	_write("forests.json", forests)
	var output := []
	var code := OS.execute("python3", PackedStringArray(["-B", ProjectSettings.globalize_path(BUILD), "--world", _scratch("world"), "--layout", _scratch("layout.json"),
			"--caves", _scratch("caves.json"), "--forests", _scratch("forests.json"), "--jobs", str(jobs), "--godot", OS.get_executable_path()] + more), output, true)
	return [code, "".join(output)]


## The arguments for only those tiles.
static func with_only(tiles: Array[String]) -> Array[String]:
	var args: Array[String] = []
	for tile in tiles:
		args.append_array(["--only", tile])
	return args


## What stands or lies in the tile x1z0 by one or some fields of the game, and what does so in all other tiles: of each its kind, its place, how it is turned and how large it is.
static func in_tile_or_not(field: Node3D, other: Node3D = null) -> Array[Dictionary]:
	var found: Array[Dictionary] = [{}, {}]
	for each: Node3D in [field, other]:
		for one: int in each.count() if each != null else 0:
			var stands: Transform3D = each.transform_of(one)
			found[0 if stands.origin.x >= 0.0 and stands.origin.z < 0.0 else 1]["%s@%s" % [each.kind_of(one), stands]] = true
	return found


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


## None of the [param places] is where no tree may stand, and more than [param some] are near each of that.
func _check_nothing_is_in_the_way(places: Array[Vector3], some := 10) -> void:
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
		assert_gt(beside, some, "but there are some near " + what)


## The id of the part at [param place], if it is the same all round it; or "".
func _middle_of(parts: ForestParts, place: Vector3) -> String:
	var part := parts.number_at(place.x, place.z)
	for i in 16:
		var at := place + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 16.0) * 15.0
		var nearer := place.lerp(at, 0.5)
		if parts.number_at(at.x, at.z) != part or parts.number_at(nearer.x, nearer.z) != part:
			return ""
	return parts.id_of(part)


## The wood with glades: some with nothing in them, some with an oak in the middle, one by the brook and one placed by hand, and a layer that would
## stand everywhere.
func _with_glades() -> Dictionary:
	var forests := _forests()
	forests.kinds["bramble"] = {"crown": 1.1, "free": 1.25, "size": [0.75, 1.2]}
	forests.forests.wood.layers.append({"id": "briars", "pitch": 2.0, "share": 0.95, "apart": 0.8, "kinds": {"bramble": 1.0}})
	var grass := {"loose": -1.0, "favours": {"grassland": 9.0, "leaf_wood": -3.0, "earth": -3.0}}
	forests.forests.wood["glades"] = {"apart": 50, "rim": 12, "ways_in": [2, 20], "kinds": {
		"lawn": {"size": [12, 16], "at": [[HAND.x, HAND.y, HAND.z]], "ground": grass, "rim": {"young": {"share": 2.0, "kinds": {"birch": 1.0}}}},
		"oak_lawn": {"size": [18, 22], "middle": {"oak_tall": 1.0}, "larger": 1.3, "ground": grass},
		"brookside": {"size": [12, 14], "long": 1.8, "by_brook": true, "ground": grass},
	}}
	forests.forests.wood["parts"] = {"wood": {"share": 1.0, "layers": {"old": {}, "young": {}, "briars": {}}, "glades": {"lawn": 9, "oak_lawn": 7, "brookside": 4}}}
	return forests


## The wood with brambles all over it, and with dead wood and boulders between them (#400): much of it, for a wood of 80 hectares.
func _with_fallen() -> Dictionary:
	var forests := _forests()
	forests.kinds["bramble"] = {"crown": 1.1, "free": 1.25, "size": [0.75, 1.2]}
	forests.forests.wood.layers.append({"id": "briars", "pitch": 3.0, "share": 0.6, "apart": 0.8, "kinds": {"bramble": 1.0}})
	forests.forests.wood["fallen"] = {"uprooted": 8, "snapped": 5, "rocks": 12, "old_logs": 12, "stumps": 10, "stones": 10, "boughs": 0.1, "roots": 0.3}
	return forests
