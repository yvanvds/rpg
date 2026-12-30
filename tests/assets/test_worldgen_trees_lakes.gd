extends "res://tests/assets/worldgen_trees_test.gd"
## What tools/worldgen/lake_shores.py does round the small lakes (#443; docs/design/world-building.md, "The small lakes"): the wood opens there, what likes the water stands on the shore,
## trunks lie in the lake, and no other tree moves. See worldgen_trees_test.gd for the wood.

## One in the middle of the wood, with an islet, and one on the brook.
const LAKES := {
	"kinds": {"pool": {"depth": 1.5, "ragged": 0.4, "opens": [2.0, 5.0], "trees": {"alder": 1.0}, "each": 1.5, "fallen": {"alder_trunk": 1.0}, "lies": 4.0}},
	"by_hand": [
		{"id": "in_the_wood", "kind": "pool", "line": [[-24, 18, 9], [0, 30, 13], [24, 24, 9]], "islets": [[2, 30, 5]]},
		{"id": "on_the_brook", "kind": "pool", "line": [[-250, -199, 8], [-225, -203, 11], [-205, -199, 7]]},
	],
}
## Presses those of the file argv[3] into the world in the folder argv[2], as build_ground.py does. It has no double quotes: they are lost on the way.
const PRESS := """
import json, os, sys
sys.path.insert(0, sys.argv[1])
import numpy as np, climbs, grids, ribbons, small_lakes, streams, tiles
folder = os.path.join(sys.argv[2], 'ground')
load = lambda name: np.load(os.path.join(folder, name))
class Network:
    def points(self): return load('roads.npy')
    def describe(self): return json.load(open(os.path.join(folder, 'roads.json')))
facts = json.load(open(os.path.join(folder, 'water.json')))
ground, grid = tiles.Tiles(folder, 1024.0, 512.0, 2.0), grids.Grid(-512.0, -512.0, 2.0, 513)
height, wet = np.zeros(grid.shape, np.float32), np.zeros(grid.shape, np.uint8)
parts = {}
for tile in ground.names():
    at = ground.grid(tile)
    row, column = round((at.z0 + 512) / 2), round((at.x0 + 512) / 2)
    parts[tile] = np.s_[row:row + at.count, column:column + at.count]
    height[parts[tile]] = load(f'height_{tile}.npy')
drained = np.zeros(grid.shape, np.float32)
uncut = climbs.Uncut(height, drained, wet, Network(), (load('streams.npy'), facts))
line = load('streams.npy').astype(float)
brook = streams.Stream(line, np.full(len(line), 1e5), 'sea', 0)
brook.id = 'brook'
pressed = small_lakes.SmallLakes(7, [np.array(river['points']) for river in facts['rivers']], [brook], [load('roads.npy')[:, [0, 1, 3]]], small_lakes.read_settings(sys.argv[3]), grid, height, drained, wet)
assert not pressed.problems, pressed.problems
known, shapes = pressed.describe()
climbs.write_uncut(folder, uncut, parts, height, drained, wet)
for tile, part in parts.items():
    tiles.save(ground.height_path(tile), height[part])
np.save(os.path.join(folder, small_lakes.FILE), shapes)
lines, first = [], 0
for number, stream in enumerate(pressed.brooks):
    lines.append({'id': stream.id or f'brook_{number}', 'flows_into': stream.into if isinstance(stream.into, str) else 'sea', 'first': first, 'count': len(stream.line)})
    first += len(stream.line)
np.save(os.path.join(folder, 'streams.npy'), np.concatenate([stream.line for stream in pressed.brooks]).astype(np.float32))
json.dump(facts | {'small_lakes': known, 'streams': lines}, open(os.path.join(folder, 'water.json'), 'w'))
"""
## Says how far each of the places in the file argv[3] lies inside the nearest lake, and the level of each lake.
const ASK := """
import json, os, sys
sys.path.insert(0, sys.argv[1])
import numpy as np, small_lakes
built, at = small_lakes.Built(os.path.join(sys.argv[2], 'ground')), np.array(json.load(open(sys.argv[3]))['at'], float).reshape(-1, 2)
print(json.dumps([np.maximum(built.at(at[:, 0], at[:, 1], 40.0)[0], -99.0).round(2).tolist(), [lake['level'] for lake in built.lakes]]))
"""


## The wood with rare rowans in it, which chance puts anywhere, and with the alders that stand by the lakes only.
func _with_alders() -> Dictionary:
	var forests := _with_fallen()
	forests.kinds["rowan"] = {"crown": 3.0, "free": 1.5, "size": [0.9, 1.1]}
	forests.kinds["alder"] = {"crown": 3.2, "free": 0.9, "size": [0.8, 1.1]}
	forests.forests.wood["rare"] = {"rowans": {"kinds": {"rowan": 1.0}, "groups": 12, "apart": 60, "likes": {"light": 2.0, "edge": 1.0}}}
	return forests


func _python_says(program: String, file: String) -> String:
	var output := []
	var code := OS.execute(_python(), PackedStringArray(["-B", "-c", program, ProjectSettings.globalize_path("res://tools/worldgen"), _scratch("world"), _scratch(file)]), output, true)
	assert_eq(code, 0, "".join(output))
	return "".join(output) if code == 0 else ""


## How far inside the nearest lake each of the [param places] lies: below 0 on land.
func _inside(places: Array) -> Array:
	_write("ask.json", {"at": places.map(func(at: Vector2) -> Array: return [at.x, at.y])})
	return JSON.parse_string(_python_says(ASK, "ask.json").strip_edges().split("\n")[-1])[0]


## Of each tree of the [param field], by its place: its kind, and how high it stands.
func _all_of(field: TreeField) -> Dictionary:
	var found := {}
	for tree in field.count():
		var at := field.transform_of(tree).origin
		found[_flat(at)] = [field.kind_of(tree), at.y]
	return found


func test_the_wood_opens_round_the_lakes_and_stays_as_it_was_elsewhere() -> void:
	if not _has_world():
		return
	var built := _build(_with_alders())
	assert_eq(built[0], 0, built[1])
	var before := _all_of(_trees())
	_write("small_lakes.json", LAKES)
	_python_says(PRESS, "small_lakes.json")
	built = _build(_with_alders())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var field := _trees()
	var after := _all_of(field)
	var places := after.keys()
	var inside := _inside(places)
	var wrong := PackedStringArray()
	var planted := 0
	var on_islet := 0
	for i in places.size():
		var kind: String = after[places[i]][0]
		if inside[i] > -0.6:
			wrong.append("%s at %s stands in the water" % [kind, places[i]])
		if before.has(places[i]):
			if before[places[i]][0] != kind:
				wrong.append("%s at %s was %s" % [kind, places[i], before[places[i]][0]])
		elif kind != "alder" or inside[i] < -7.0:
			wrong.append("%s at %s was not there" % [kind, places[i]])
		else:
			planted += 1
			on_islet += int((places[i] as Vector2).distance_to(Vector2(2, 30)) < 6.0)
	assert_eq(wrong.slice(0, 4), PackedStringArray())
	assert_gt(planted, 12, "alders on the shores")
	assert_eq(on_islet, 1, "and one on the islet")
	var gone := before.keys().filter(func(at: Vector2) -> bool: return not after.has(at))
	var off := _inside(gone)
	assert_gt(gone.size(), 30, "the wood opens")
	assert_gt(off.min(), -5.01, "but only round the lakes")
	_check_trunks_lie_in_the_water(field)

	# A lake on the border of two tiles is the same when one of them is built alone (#483).
	var files := ["trees.bin", "fallen.bin", "canopy.bin"].map(func(file: String) -> String: return _scratch("world/trees/" + file))
	var whole := files.map(FileAccess.get_md5)
	built = _build(_with_alders(), 2, with_only(["x0z1"]))
	assert_eq(built[0], 0, built[1])
	assert_eq(files.map(FileAccess.get_md5), whole)


func test_lakes_where_no_forest_is_get_their_trees_too() -> void:
	if not _has_world():
		return
	_write("small_lakes.json", LAKES)
	if not FileAccess.file_exists(_scratch("world/ground/small_lakes.npy")):
		_python_says(PRESS, "small_lakes.json")
	var forests := _with_alders()
	forests.forests.wood = {"palette": "elderwood", "seed": 7, "layers": []}
	var built := _build(forests)
	assert_eq(built[0], 0, built[1])
	if built[0] == 0:
		assert_eq(_kinds_of(_trees()), ["alder"])


func _kinds_of(field: TreeField) -> Array:
	var found := {}
	for tree in field.count():
		found[field.kind_of(tree)] = true
	return found.keys()


func _check_trunks_lie_in_the_water(field: TreeField) -> void:
	var ends := []
	for piece: PackedVector2Array in field.fallen.lying_in(Rect2(-60, -10, 120, 80)):
		ends.append_array([piece[0], piece[1]])
	var inside := _inside(ends)
	var in_water := 0
	for i in range(0, ends.size(), 2):
		var most: float = maxf(inside[i], inside[i + 1])
		var least: float = minf(inside[i], inside[i + 1])
		in_water += int(most > 1.0 and least < 0.5)
		assert_true(most < 0.0 or least < 0.5, "what lies in the water has its foot on the shore")
	assert_gt(in_water, 1)
