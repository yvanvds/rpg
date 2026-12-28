extends "res://tests/assets/worldgen_trees_test.gd"
## A way up into the mountains that is cut into the ground (tools/worldgen/climbs.py, #441) takes away the trees that stand in it, and moves none of the others.
## See worldgen_trees_test.gd for the wood.

## The way goes straight to the south here, from the first z to the second, in a cutting whose banks go up at 45 degrees.
const WAY_X := -60.0
const WAY_Z := Vector2(-70, 120)
const WAY_WIDE := 2.2
const FLOOR := 6.0  # metres from its middle to the foot of the bank
const DEEP := 6.0
## Cuts it into the world in the folder argv[2], as build_ground.py does, by the numbers in the file argv[3]. It has no double quotes: they are lost on the way.
const CUT := """
import json, os, sys
sys.path.insert(0, sys.argv[1])
import numpy as np, climbs, tiles
folder, at = os.path.join(sys.argv[2], 'ground'), json.load(open(sys.argv[3]))
class Network:
    def points(self): return np.load(os.path.join(folder, 'roads.npy'))
    def describe(self): return json.load(open(os.path.join(folder, 'roads.json')))
ground = tiles.Tiles(folder, 1024.0, 512.0, 2.0)
x, z = np.meshgrid(*[np.arange(513) * 2.0 - 512.0] * 2)
before = np.zeros(x.shape, np.float32)
parts = {}
for tile in ground.names():
    grid = ground.grid(tile)
    row, column = round((grid.z0 + 512) / 2), round((grid.x0 + 512) / 2)
    parts[tile] = np.s_[row:row + grid.count, column:column + grid.count]
    before[parts[tile]] = np.load(ground.height_path(tile))
wet = np.zeros(x.shape, np.uint8)
water = np.load(os.path.join(folder, 'streams.npy')), json.load(open(os.path.join(folder, 'water.json')))
uncut = climbs.Uncut(before, np.zeros(x.shape, np.float32), wet, Network(), water)
over = (z >= at['from']) & (z <= at['to'])
now = before - np.where(over, np.clip(at['floor'] + at['deep'] - np.abs(x - at['x']), 0, at['deep']), 0).astype(np.float32)
climbs.write_uncut(folder, uncut, parts, now, uncut.drained, wet)
for tile, part in parts.items():
    tiles.save(ground.height_path(tile), now[part])
along = np.arange(at['from'], at['to'] + 1, 2.0)
line = np.column_stack([np.full(len(along), at['x']), along, np.full(len(along), 94.0), np.full(len(along), at['wide'])])
points, known = Network().points(), Network().describe()
known['roads'].append({'surface': climbs.SURFACE, 'first': len(points), 'count': len(along)})
np.save(os.path.join(folder, 'roads.npy'), np.concatenate([points, line]).astype(np.float32))
json.dump(known, open(os.path.join(folder, 'roads.json'), 'w'))
"""


## The wood with dead wood in it, and rowans here and there, which chance puts anywhere.
func _with_rowans() -> Dictionary:
	var forests := _with_fallen()
	forests.kinds["rowan"] = {"crown": 3.0, "free": 1.5, "size": [0.9, 1.1]}
	forests.forests.wood["rare"] = {"rowans": {"kinds": {"rowan": 1.0}, "groups": 12, "apart": 60, "likes": {"light": 2.0, "edge": 1.0}}}
	return forests


func test_a_way_cut_into_the_ground_takes_the_trees_in_it_and_moves_no_other() -> void:
	if not _has_world():
		return
	var built := _build(_with_rowans())
	assert_eq(built[0], 0, built[1])
	var before := _all_of(_trees())

	_write("way.json", {"x": WAY_X, "from": WAY_Z.x, "to": WAY_Z.y, "wide": WAY_WIDE, "floor": FLOOR, "deep": DEEP})
	var output := []
	var code := OS.execute(_python(), PackedStringArray(["-B", "-c", CUT, ProjectSettings.globalize_path("res://tools/worldgen"), _scratch("world"), _scratch("way.json")]), output, true)
	assert_eq(code, 0, "".join(output))
	built = _build(_with_rowans())
	assert_eq(built[0], 0, built[1])
	if code != 0 or built[0] != 0:
		return
	var field := _trees()
	var after := _all_of(field)
	var wrong := PackedStringArray()
	var in_the_way := PackedStringArray()
	for place: Vector2 in after:
		if not before.has(place) or before[place][0] != after[place][0]:
			wrong.append("%s at %s was %s" % [after[place][0], place, before.get(place, ["none"])[0]])
		var away := _from_way(place)
		if away < WAY_WIDE / 2.0 + 0.5 or away > FLOOR + 1.5 and away < FLOOR + DEEP - 1.5 and place.y > WAY_Z.x + 4.0 and place.y < WAY_Z.y - 4.0:
			in_the_way.append("%s, %.1f m from its middle" % [after[place][0], away])
	assert_eq(wrong.slice(0, 4), PackedStringArray(), "every tree stood there before")
	assert_eq(in_the_way.slice(0, 4), PackedStringArray(), "none stands on the way or on its steep banks")
	var gone := 0
	var lost := PackedStringArray()
	for place: Vector2 in before:
		if not after.has(place):
			gone += 1
			lost.append_array([] if _from_way(place) < FLOOR + DEEP + 3.0 else ["%s at %s" % [before[place][0], place]])
	assert_eq(lost.slice(0, 4), PackedStringArray(), "and no tree went that was not beside it")
	assert_gt(gone, 20)
	_check_they_stand_in_the_cutting(after)


## Of each tree of the [param field], by its place: its kind, and how high it stands.
func _all_of(field: TreeField) -> Dictionary:
	var found := {}
	for tree in field.count():
		var at := field.transform_of(tree).origin
		found[_flat(at)] = [field.kind_of(tree), at.y]
	return found


func _from_way(place: Vector2) -> float:
	return place.distance_to(Vector2(WAY_X, clampf(place.y, WAY_Z.x, WAY_Z.y)))


func _check_they_stand_in_the_cutting(trees: Dictionary) -> void:
	var heights := []
	for place: Vector2 in trees:
		if absf(place.x - WAY_X) < FLOOR - 0.5 and place.y > WAY_Z.x + 4.0 and place.y < WAY_Z.y - 4.0:
			heights.append(trees[place][1])
	assert_gt(heights.size(), 5, "some stand beside the way, at the bottom")
	assert_between(heights.min(), 93.5, 94.05, "on the ground as it is now")
	assert_between(heights.max(), 93.5, 94.05)
