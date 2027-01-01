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
	return ["fields/fields.json", "fields/hamlet.json", "fields/hamlet_crops.bin", "fields/hamlet_ground.bin", "fields/hamlet_dug.bin", "fields/afar.bin"]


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
	assert_eq(farmland.near(Vector3(HAMLET.x, 0, HAMLET.y), 50.0), [0] as Array[int])
	assert_eq(farmland.near(Vector3(4000, 0, 0), 50.0), [] as Array[int])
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


## A footpath of one town can end among the fields of the next (#500): there it gets over every ditch by a plank, and no tree stands on it.
func test_the_footpath_of_another_town_stays_open() -> void:
	if not _has_land():
		return
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_scratch("layout.json")))
	var before := FileAccess.get_file_as_string(_scratch("layout.json"))
	layout.settlements.append({"id": "croft", "at": [20, 300], "radius": 40})
	_write("layout.json", layout)
	var fields := _fields()
	fields.towns.hamlet.reach = 100
	fields.towns.hamlet.paths[0].through = ["town", [70, 330]]
	fields.towns.croft = {"seed": 5, "core": [20, 30], "reach": 130, "grows": {"wheat": 0.5, "pasture": 0.5}, "paths": [], "things": {}, "hedge_trees": {"alder": 1.0}, "edges": {}}
	for beside: String in fields.edges:
		fields.towns.croft.edges[beside] = {"ditch": 1.0}
	var built := _lay(fields)
	_write("layout.json", JSON.parse_string(before))
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var farms := Farmland.open(_scratch("land"), fields).farms
	var croft: Dictionary = farms.filter(func(farm: Dictionary) -> bool: return farm.id == "croft")[0]
	var hamlet: Dictionary = farms.filter(func(farm: Dictionary) -> bool: return farm.id == "hamlet")[0]
	assert_eq(croft.paths, {}, "it is still that of the hamlet")
	var line: Array = hamlet.paths.back_way.map(func(at: Array) -> Vector2: return Vector2(at[0], at[1]))
	var over := 0
	for edge: Dictionary in croft.edges:
		for i in range(1, edge.line.size()):
			var a := Vector2(edge.line[i - 1][0], edge.line[i - 1][1])
			var b := Vector2(edge.line[i][0], edge.line[i][1])
			for k in range(1, line.size()):
				var at: Variant = Geometry2D.segment_intersects_segment(a, b, line[k - 1], line[k])
				if at != null:
					over += 1
					assert_true(croft.things.any(func(thing: Dictionary) -> bool: return thing.kind == "plank" and Vector2(thing.at[0], thing.at[2]).distance_to(at) < 3.0), "a plank at %s" % at)
	assert_gt(over, 0, "it goes over ditches")
	assert_gt(croft.bushes.size(), 10)
	for bush: Array in croft.bushes:
		for at: Vector2 in line:
			if at.distance_to(Vector2(bush[0], bush[1])) < 1.5:
				fail_test("a tree stands on it at %s" % at)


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


## Open land (#503): one large field beside the other up to the outline that the town has, with cart tracks through it, and in it what is left of the hedges, or was put there by hand.
func test_open_land_goes_on_to_its_outline() -> void:
	if not _has_land():
		return
	var fields := _fields()
	var outline := PackedVector2Array([Vector2(-220, -170), Vector2(165, -160), Vector2(160, 430), Vector2(-60, 400), Vector2(-215, 430)])
	fields.towns = {
		"croft": {"seed": 5, "core": [20, 30], "reach": 80, "grows": {"wheat": 1.0}, "paths": [], "things": {}},
		"hamlet": {"seed": 3, "core": [40, 60], "grows": {"wheat": 1.0}, "tall": {"wheat": 1.34}, "outline": Array(outline).map(func(at: Vector2) -> Array: return [at.x, at.y]),
			"fields": {"long": [150, 220], "wide": [110, 160], "merged": 0.1, "bends": [9.0, 120.0], "wavers": [2.4, 30.0], "smallest": 2000, "narrowest": 20},
			"edges": {"road": {"baulk": 1.0}, "town": {"baulk": 1.0}, "water": {"baulk": 1.0}, "wild": {"baulk": 1.0}, "beasts": {"bank": 1.0}, "open": {"nothing": 1.0}},
			"tracks": [{"id": "to_the_edge", "through": ["town", [-10, 410]]}],
			"crofts": [{"at": [60, 60], "long": 70, "wide": 50, "turn": 0.4, "grows": "pasture", "edge": "hedge"}],
			"traces": {"many": 4, "long": [10, 20], "corners": 0.5, "kinds": {"hedge": 1.0}},
			"old": [{"kind": "hedge", "line": [[-40, 190], [-36, 205]], "gate": true}],
			"placed": [{"kind": "apple_old", "at": [-60, 0], "size": 1.1, "free": 5.0}, {"kind": "barn", "at": [-120, 340], "turn": 0.3}]},
	}
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_scratch("layout.json")))
	var before := FileAccess.get_file_as_string(_scratch("layout.json"))
	layout.settlements.append({"id": "croft", "at": [110, 310], "radius": 30})
	_write("layout.json", layout)
	var trees := _md5(["trees/trees.bin", "trees/fallen.bin"])
	var built := _lay(fields)
	_write("layout.json", JSON.parse_string(before))
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	assert_eq(_md5(["trees/trees.bin", "trees/fallen.bin"]), trees, "the trees stay as they are")
	var farmland := Farmland.open(_scratch("land"), fields)
	var farm: Dictionary = farmland.farms.filter(func(one: Dictionary) -> bool: return one.id == "hamlet")[0]
	var croft: Dictionary = farmland.farms.filter(func(one: Dictionary) -> bool: return one.id == "croft")[0]

	var grown := outline.duplicate()
	for i in grown.size():
		grown[i] += (grown[i] - Vector2(-20, 130)).normalized() * 45.0
	var sown := 0
	var within := 0
	var wrong := {"outside": 0, "road": 0, "track": 0, "tree": 0, "twice": 0}
	var track: Array = farm.tracks.to_the_edge.map(func(at: Array) -> Vector2: return Vector2(at[0], at[1]))
	for z in range(-200, 460, 4):
		for x in range(-250, 180, 4):
			var at := Vector2(x, z)
			within += int(Geometry2D.is_point_in_polygon(at, outline))
			if _room(farm, at) < 1.5:
				continue
			sown += 1
			wrong.outside += int(not Geometry2D.is_point_in_polygon(at, grown))
			wrong.road += int(absf(z - ROAD_Z) < ROAD_WIDE / 2.0 + 0.5)
			wrong.track += int(track.any(func(on: Vector2) -> bool: return on.distance_to(at) < 1.3))
			wrong.tree += int(at.distance_to(Vector2(-60, 0)) < 3.0)
			wrong.twice += int(_room(croft, at) >= 1.5)
	assert_eq(wrong, {"outside": 0, "road": 0, "track": 0, "tree": 0, "twice": 0})
	# The west of it is wood, and the south-east the other town's.
	assert_gt(sown, 0.45 * within, "and all else is wheat: %d of %d" % [sown, within])

	var long := 0.0
	var aside := 0.0
	for i in range(1, track.size()):
		long += track[i].distance_to(track[i - 1])
		aside = maxf(aside, Geometry2D.get_closest_point_to_segment(track[i], track[0], track[-1]).distance_to(track[i]))
	assert_between(aside, 0.5, 8.0, "nobody drew the track with a ruler")
	assert_lt(long, 1.02 * track[0].distance_to(track[-1]), "but it goes where it goes")

	assert_true(farm.fields.filter(func(field: Dictionary) -> bool: return field.grows == "wheat").all(func(field: Dictionary) -> bool: return field.tall == 1.34))
	assert_eq(farm.fields.filter(func(field: Dictionary) -> bool: return field.grows == "pasture").size(), 1, "the small field is still there")
	var hedges: Array = farm.edges.filter(func(edge: Dictionary) -> bool: return edge.kind == "hedge")
	assert_between(hedges.size(), 3, 10, "round that, and what is left of others")
	assert_true(farm.things.any(func(thing: Dictionary) -> bool: return thing.kind == "gate" and not thing.open and Vector2(thing.at[0], thing.at[2]).distance_to(Vector2(-38, 197)) < 2.5), "a gate that is shut, in no hedge")
	assert_true(farm.things.any(func(thing: Dictionary) -> bool: return thing.kind == "barn" and Vector2(thing.at[0], thing.at[2]).distance_to(Vector2(-120, 340)) < 0.1))
	assert_true(farm.bushes.any(func(bush: Array) -> bool: return Vector2(bush[0], bush[1]).distance_to(Vector2(-60, 0)) < 0.1), "a tree by hand")

	# From afar: as high as it stands, and nothing where nothing is sown.
	var high := 1.34 * float(fields.grows.wheat.high) / Farmland.HIGHEST
	var on_field := _from_afar(farmland, Vector2(farm.fields[0].at[0], farm.fields[0].at[1]))
	for field: Dictionary in farm.fields:
		if field.grows == "wheat" and _room(farm, Vector2(field.at[0], field.at[1])) > 6.0:
			on_field = _from_afar(farmland, Vector2(field.at[0], field.at[1]))
	assert_almost_eq(on_field.y, high, 0.01)
	assert_almost_eq(on_field.x, 1.0, 0.01)
	assert_lt(_from_afar(farmland, Vector2(0, ROAD_Z)).x, 0.05, "the road")
	assert_eq(_from_afar(farmland, Vector2(60, 60)).x, 0.0, "the pasture")


## How far the edge of what is sown is, in metres, at [param at] in the fields of one town; 0 where nothing is.
func _room(farm: Dictionary, at: Vector2) -> float:
	var place := Vector2i(((at - Vector2(farm.map.x, farm.map.z)) / farm.map.cell).round())
	if not Rect2i(Vector2i.ZERO, farm.fields_map.get_size()).has_point(place):
		return 0.0
	var here: Color = farm.fields_map.get_pixelv(place)
	return here.g * 25.5 if here.r8 > 0 and farm.fields[here.r8 - 1].grows != "pasture" else 0.0


## How much of the land at [param at] is under crops from afar, and how high those stand.
func _from_afar(farmland: Farmland, at: Vector2) -> Vector2:
	var place := Vector2i(((at - Vector2(farmland.afar.x, farmland.afar.z)) / float(farmland.afar.cell)).floor())
	return Vector2(farmland.afar.tones.get_pixelv(place).a, farmland.afar.heights.get_pixelv(place).r)
