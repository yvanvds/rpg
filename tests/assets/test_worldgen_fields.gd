extends "res://tests/assets/worldgen_trees_test.gd"
## The fields round the towns (#496; docs/design/world-building.md, "The farmland"): tools/worldgen/build_fields.py lays the same ones out each time round a town that has an entry in its settings, and round
## no other; none on a road, in water, in the town, on steep ground or through a tree, and with footpaths that go over every hedge by a stile. build_regions.py and build_meadows.py take them along, and the
## trees stay as they were. On the kilometre that worldgen_trees_test.gd makes, never on the continent, and with settings of its own.

const FIELDS := "res://tools/worldgen/build_fields.py"
const MEADOWS := "res://tools/worldgen/build_meadows.py"
## Up to here there is wood, and the land of the hamlet begins well before it.
const EDGE := -230.0
## Prints how near a field comes to each of what it keeps clear of, in the world argv[2], and what the ground was dug.
const ASK := """
import json, os, sys
sys.path.insert(0, sys.argv[1])
import numpy as np, farmland, grids, tiles
folder, at = sys.argv[2], json.load(open(sys.argv[3]))
built = farmland.Built(folder, json.load(open(os.path.join(folder, 'ground/ground.json')))['input'])
grid = grids.Grid(-400.0, -60.0, 1.0, 561)
x, z = grid.places()
number = built.on(grid, 'number')
inside = number > 0
def away(some):
    return float(np.min(some[inside]))
wall = np.maximum(at['wall'][0] - x, x - at['wall'][1])
trees = np.array(at['trees']).reshape(-1, 2)
from scipy.spatial import cKDTree
about = json.load(open(os.path.join(folder, 'fields/hamlet.json')))['map']
sown = np.fromfile(os.path.join(folder, 'fields/hamlet_crops.bin'), np.uint8).reshape(int(about['count']), -1, 2)
rows, columns = np.nonzero((sown[..., 0] > 0) & (sown[..., 1] >= 10))
print(json.dumps({
    'fields': int(number.max()), 'area': int(inside.sum()),
    'road': away(np.abs(z - at['road_z'])), 'lake': away(np.hypot(x - at['lake'][0], z - at['lake'][1])), 'wall': away(wall),
    'tree': float(cKDTree(trees).query(np.column_stack([about['x'] + columns * about['cell'], about['z'] + rows * about['cell']]))[0].min()), 'centre': away(np.hypot(x - at['hamlet'][0], z - at['hamlet'][1])),
    'around': float(np.mean([bool(inside[(np.abs(np.arctan2(z - at['hamlet'][1], x - at['hamlet'][0]) - turn) < 0.2) & (np.hypot(x - at['hamlet'][0], z - at['hamlet'][1]) < 230)].any()) for turn in np.linspace(-3, 3, 12)])),
}))
"""


func _fields() -> Dictionary:
	var fields: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Farmland.PATH))
	fields.towns = {"hamlet": {"seed": 3, "core": [40, 60], "reach": 210, "grows": {"wheat": 0.3, "clover": 0.3, "pasture": 0.4},
			"paths": [{"id": "back_way", "through": ["town", [30, 330]]}], "things": {"haystack": 1, "scarecrow": 1}}}
	return fields


func _lay(fields: Dictionary, only: Array[String] = []) -> Array:
	_write("fields.json", fields)
	var output := []
	var code := OS.execute("python3", PackedStringArray(["-B", ProjectSettings.globalize_path(FIELDS), "--world", _scratch("land"), "--layout", _scratch("layout.json"),
			"--forests", _scratch("forests.json"), "--fields", _scratch("fields.json")] + with_only(only)), output, true)
	return [code, "".join(output)]


func _md5(files: Array) -> Array:
	return files.map(func(file: String) -> String: return FileAccess.get_md5(_scratch("land").path_join(file)))


func _of_fields() -> Array:
	return ["fields/fields.json", "fields/hamlet.json", "fields/hamlet_crops.bin", "fields/hamlet_ground.bin", "fields/hamlet_dug.bin"]


## Makes that world with its forest, once for all tests.
func _has_land() -> bool:
	if not _has_world():
		return false
	if FileAccess.file_exists(_scratch("land/trees/trees.bin")):
		return true
	if not _make("land", EDGE):
		return false
	var built := _build(_forests(), 2, ["--world", _scratch("land")] as Array[String])
	assert_eq(built[0], 0, built[1])
	return built[0] == 0


func test_fields_lie_round_the_town_and_not_in_the_way() -> void:
	if not _has_land():
		return
	var before := _md5(["trees/trees.bin", "trees/fallen.bin"])
	var built := _lay(_fields())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var trees: TreeField = autofree(TreeField.open(_scratch("land")))
	_write("ask.json", {"road_z": ROAD_Z, "lake": [LAKE.x, LAKE.y, LAKE.z], "wall": [WALL.x, WALL.y], "hamlet": [HAMLET.x, HAMLET.y],
			"trees": _places(trees).map(func(at: Vector3) -> Array: return [at.x, at.z])})
	var output := []
	assert_eq(OS.execute(_python(), PackedStringArray(["-B", "-c", ASK, ProjectSettings.globalize_path("res://tools/worldgen"), _scratch("land"), _scratch("ask.json")]), output, true), 0, "".join(output))
	var found: Dictionary = JSON.parse_string(output[0].strip_edges().split("\n")[-1])
	assert_between(int(found.fields), 6, 60, "%s" % found)
	assert_gt(found.road, ROAD_WIDE / 2.0 + 0.5, "none on the road")
	assert_gt(found.lake, LAKE.z - 12.0, "nor in the lake")
	assert_gt(found.wall, 0.0, "nor where it is steep")
	assert_gt(found.tree, 1.0, "nor is anything sown where a tree stands")
	assert_gt(found.centre, 35.0, "nor where the houses stand")
	assert_gt(found.around, 0.6, "but on most sides of the town")
	assert_eq(_md5(["trees/trees.bin", "trees/fallen.bin"]), before, "the trees stay as they are")

	var once := _md5(_of_fields())
	_lay(_fields())
	assert_eq(_md5(_of_fields()), once, "the same again")
	assert_eq(_lay(_fields(), ["x1z0"])[0], 0)
	assert_eq(_md5(_of_fields()), once, "and with a tile alone")
	assert_string_contains(_lay(_fields(), ["x9z1"])[1], "there is no such tile")


## In the game: no field is a rectangle, a footpath has a stile or an opening in each hedge that it goes through, and each thing stands on the ground.
func test_the_game_reads_them() -> void:
	if not _has_land():
		return
	var built := _lay(_fields())
	assert_eq(built[0], 0, built[1])
	var farmland := Farmland.open(_scratch("land"), _fields())
	assert_not_null(farmland)
	if farmland == null:
		return
	assert_eq(farmland.farms.map(func(farm: Dictionary) -> String: return farm.id), ["hamlet"], "no other town has any")
	var farm := farmland.farms[0]
	assert_eq(farmland.nearest(Vector3(HAMLET.x, 0, HAMLET.y), 50.0), 0)
	assert_eq(farmland.nearest(Vector3(4000, 0, 0), 50.0), -1)
	assert_has(farm.fields.map(func(field: Dictionary) -> String: return field.grows), "wheat")
	var straight := 0
	for edge: Dictionary in farm.edges:
		var line: Array = edge.line
		var long := 0.0
		for i in range(1, line.size()):
			long += Vector2(line[i][0], line[i][1]).distance_to(Vector2(line[i - 1][0], line[i - 1][1]))
		straight += int(long > 40.0 and Vector2(line[0][0], line[0][1]).distance_to(Vector2(line[-1][0], line[-1][1])) > 0.998 * long)
	assert_lt(straight, 0.2 * farm.edges.size(), "hardly any of their edges is straight")
	var ways := Farmland.crops(farmland.data)
	assert_eq(ways, ["wheat", "barley", "flax", "beans", "cabbages"])
	for thing: Dictionary in farm.things:
		assert_almost_eq(float(thing.at[1]), FarmThings.height_at(farm, thing.at[0], thing.at[2]), 0.02)
	assert_gt(farm.things.filter(func(thing: Dictionary) -> bool: return thing.kind == "gate").size(), 3)
	# A path meets a hedge only where there is something to get over or through it.
	var openings: Array = farm.things.filter(func(thing: Dictionary) -> bool: return thing.kind in ["stile", "gate", "gate_open"]).map(func(thing: Dictionary) -> Vector2: return Vector2(thing.at[0], thing.at[2]))
	var blocked := []
	var path: Array = farm.paths.back_way
	for bush: Array in farm.bushes:
		for at: Array in path:
			if Vector2(bush[0], bush[1]).distance_to(Vector2(at[0], at[1])) < 0.6:
				blocked.append([bush[0], bush[1]])
	assert_eq(blocked, [], "no bush stands in the path")
	assert_gt(path.size(), 50)
	# Nor do two stiles stand in each other, or a gate hang across the way (#497).
	var stiles: Array = farm.things.filter(func(thing: Dictionary) -> bool: return thing.kind == "stile")
	for one: Dictionary in stiles:
		for other: Dictionary in stiles:
			if one != other:
				assert_gt(Vector2(one.at[0], one.at[2]).distance_to(Vector2(other.at[0], other.at[2])), 1.6, "two stiles")
	for gate: Dictionary in farm.things.filter(func(thing: Dictionary) -> bool: return thing.kind == "gate"):
		var away := INF
		for id: String in farm.paths:
			for at: Array in farm.paths[id]:
				away = minf(away, Vector2(gate.at[0], gate.at[2]).distance_to(Vector2(at[0], at[1])))
		assert_false(gate.open and away > 2.0 and away < 4.0, "an open gate beside a path")
		assert_false(not gate.open and away < 0.6, "a closed gate in a path")
	var things := FarmThings.on_fields(farmland)
	assert_not_null(things)
	autofree(things)
	assert_gt(things.count(), openings.size())


func test_the_meadows_take_them_along() -> void:
	if not _has_land():
		return
	var built := _lay(_fields())
	assert_eq(built[0], 0, built[1])
	var meadows: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Meadows.PATH))
	meadows.regions = {"farmland": meadows.regions.farmland, "mead": {"area": {"line": [[0, -600], [0, 600]], "within": 700}, "seed": 9, "parts": {"all": {"share": 1.0, "flowers": {"poppy": {}}}}}}
	# JSON has made fractions of these.
	meadows.seed = int(meadows.seed)
	meadows.regions.farmland.seed = int(meadows.regions.farmland.seed)
	_write("meadows.json", meadows)
	var output := []
	var code := OS.execute("python3", PackedStringArray(["-B", ProjectSettings.globalize_path(MEADOWS), "--world", _scratch("land"), "--layout", _scratch("layout.json"), "--caves", _scratch("caves.json"),
			"--forests", _scratch("forests.json"), "--meadows", _scratch("meadows.json"), "--jobs", "2", "--godot", OS.get_executable_path()]), output, true)
	assert_eq(code, 0, "".join(output))
	if code != 0:
		return
	var farm := Farmland.open(_scratch("land"), _fields()).farms[0]
	var parts := Meadows.open(_scratch("land"))
	var in_part := {"all": 0, "right": 0}
	for field: Dictionary in farm.fields:
		if field.grows == "clover":
			in_part.all += 1
			in_part.right += int(parts.at(Vector3(field.at[0], 0, field.at[1])) == "clover")
	assert_gt(in_part.all, 0)
	assert_gt(2 * in_part.right, in_part.all, "clover grows in the clover fields")
	var bushes: TreeField = autofree(TreeField.open(_scratch("land/meadows"), false))
	assert_not_null(bushes)
	var planted := 0
	for bush: Array in farm.bushes:
		planted += int(not bushes.near(Vector3(bush[0], 0, bush[1]), 0.4).is_empty())
	assert_gt(planted, 0.85 * farm.bushes.size(), "their hedges are planted")


func test_what_is_wrong_with_the_settings_is_said() -> void:
	if not _has_land():
		return
	var fields := _fields()
	fields.towns.hamlet.grows["pineapples"] = 1.0
	var built := _lay(fields)
	assert_ne(built[0], 0)
	assert_string_contains(built[1], "pineapples")
	assert_false(built[1].contains("Traceback"), built[1])
	fields = _fields()
	fields.towns["nowhere"] = fields.towns.hamlet
	assert_string_contains(_lay(fields)[1], "nowhere")
	fields = _fields()
	fields.towns = {}
	assert_eq(_lay(fields)[0], 0, "no town needs to have any")
	assert_eq(Farmland.open(_scratch("land"), fields).farms, [] as Array[Dictionary])
