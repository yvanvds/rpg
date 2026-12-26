extends GutTest
## The steep brooks (#367; docs/design/world-building.md, "The steep brooks"): tools/worldgen/ribbons.py and torrents.py
## make the water of a brook in a gully of a small made-up ground. It falls over ledges and between stones, and never up; no ledge
## runs straight across; it lies at the bottom of its gully; and the same input gives the same. A brook on level ground stays as it
## is. The steep upper part of a river is one of these too (#370), up to where it is calm. It needs the virtual environment with Landlab; without it (CI has none) its tests are pending.

const MAKE := """
import json, sys
sys.path.insert(0, sys.argv[1])
import numpy as np, grids, ribbons, torrents
grid = grids.Grid(-128.0, -128.0, 2.0, 129)
x, z = np.meshgrid(grid.x0 + 2.0 * np.arange(129), grid.z0 + 2.0 * np.arange(129))
found = {}
for name, fall, wide in (('level', 0.004, 1.2), ('small', 0.8, 1.2), ('wide', 0.8, 3.4), ('foothill', 0.12, 3.4), ('broad', 0.4, 5.0)):
    # A gully that runs south, 1.5 m deeper than the line of the brook where it is steep, as streams.py leaves it.
    bends = 3.0 * np.sin(z / 25.0) * (fall < 0.01)
    ground = (-fall * z + np.minimum(0.5 * np.maximum(np.abs(x - bends) - (2.0 if fall < 0.01 else 0.0), 0.0), 6.0) - (1.5 if fall > 0.5 else 0.3)).astype(np.float32)
    south = np.arange(-90.0, 90.1, 1.5)
    line = np.column_stack([3.0 * np.sin(south / 25.0) * (fall < 0.01), south, -fall * south, 0 * south + wide, 0 * south + 0.1 * wide])
    make = lambda: ribbons.Ribbon(ground, grid, lambda line: np.zeros(len(line), bool), (name, 'sea', line), lambda fall, depth: 0 * fall + 1.0, 1000.0)
    ribbon = make()
    middle = ribbon.vertices.shape[1] // 2
    level, along, foam = ribbon.vertices[:, middle, 1], ribbon.along[:, :, 0], ribbon.joins[:, middle, 3]
    slope = -np.diff(level) / np.maximum(np.diff(ribbon.line[:, 1]), 1e-6)
    stones = ribbon.torrent.stones(ribbon.own, lambda places: np.zeros(len(places)))
    straight = np.ptp(along, axis=1) < 0.02
    falls = np.append(False, slope > 2.0 * fall)
    inside = np.abs(ribbon.line[:, 1]) < 70
    found[name] = {
        'rows': len(level), 'points': len(line), 'across': ribbon.vertices.shape[1], 'up': int((np.diff(ribbon.line[:, 2]) > 1e-9).sum()),
        'as_before': bool(len(level) == len(line) and np.allclose(ribbon.line[:, :3], line[:, :3])),
        'open': len(ribbon.open), 'dry': len(ribbon.dry), 'falls': len(ribbon.torrent.ledges) if ribbon.torrent.any else 0, 'straight_falls': int((falls & straight).sum()),
        'steep_rows': float((slope[inside[1:]] > 1.3 * fall).mean()), 'calm_rows': float((slope[inside[1:]] < 0.6 * fall).mean()),
        'above_ground': float((ribbon.line[:, 2] - (-fall * ribbon.line[:, 1] - (1.5 if fall > 0.5 else 0.3)))[inside].max()),
        'back': int((np.diff(along, axis=0) <= 0).sum()), 'stones': len(stones),
        'stones_aside': float(np.abs(stones[:, 3]).max()) if len(stones) else 0.0,
        'stones_off': float(np.abs(stones[:, 7] + fall * stones[:, 11]).max()) if len(stones) else 0.0,
        'sizes': [float(v) for v in np.linalg.norm(stones[:, [0, 4, 8]], axis=1)[:200]],
        'lengths': [float(v) for v in np.diff(ribbon.line[falls, 1])],
        'askew': float(np.ptp(ribbon.vertices[falls, 1:-1, 1], axis=1).mean()) if falls.any() else 0.0, 'lanes_up': int((np.diff(ribbon.vertices[:, 1:-1, 1], axis=0) > 1e-6).sum()),
        'same': bool(np.array_equal(ribbon.vertices, make().vertices)),
    }
    if name == 'wide':
        squares, sorted_stones = ribbons.stones([ribbon], lambda places: np.zeros(len(places)), 32.0)
        found['file'] = {'counts': squares[:, 3:].sum(axis=0).tolist(), 'first': squares[:, 2].tolist(), 'of_square': squares[:, 3:].sum(axis=1).tolist(),
                         'inside': bool(((sorted_stones[:, [3, 11]] >= 0) & (sorted_stones[:, [3, 11]] <= 32)).all()), 'all': len(sorted_stones)}
print(json.dumps(found))
"""

## A river that falls fast for 200 m and is calm after that: how far it is steep, and its ribbon up to there.
const RIVER := """
import json, sys
sys.path.insert(0, sys.argv[1])
import numpy as np, grids, ribbons, torrents
fine = np.arange(0.0, 600.0, torrents.FINE)
def head(*steep, wide=2.4):
    fall = 0 * fine + 0.005 + sum(tangent * ((fine >= a) & (fine < b)) for a, b, tangent in steep)
    return torrents.head(500 - np.cumsum(fall) * torrents.FINE, 0 * fine + wide)
found = {'heads': {'steep': head((0, 200, 0.4)), 'calm': head(), 'slow': head((0, 200, 0.06)), 'later': head((200, 300, 0.4)), 'with_a_rest': head((0, 100, 0.4), (170, 250, 0.4)),
                   'twice': head((0, 100, 0.4), (350, 450, 0.4)), 'wide': head((0, 200, 0.4), wide=20.0)}}
grid = grids.Grid(-256.0, -256.0, 2.0, 257)
x, z = np.meshgrid(grid.x0 + 2.0 * np.arange(257), grid.z0 + 2.0 * np.arange(257))
level = lambda z: 0.005 * (240 - z) - 0.4 * np.minimum(z, 0.0)
south = np.arange(-200.0, 200.1, 4.0)
line = np.column_stack([0 * south, south, level(south), 0 * south + 2.4, 0 * south + 0.3])
ground = (level(z) - 0.3 + np.maximum(np.abs(x) - 1.4, 0.0) * 0.8).astype(np.float32)
points, itself = ribbons.head_of(line, np.column_stack([0 * south, 0 * south + 0.5]), 240.0)
ribbon = ribbons.Ribbon(ground, grid, lambda line: np.zeros(len(line), bool), ('beck', None, points), lambda fall, depth: 0 * fall + 0.5, 1000.0, itself)
at, gone, colour = ribbon.line[:, 1] + 200.0, ribbon.gone[:, 1:-1].mean(axis=1), ribbon.joins[:, 1, 1]
calm = at > 215.0
found.update({'open': len(ribbon.open), 'dry': len(ribbon.dry), 'falls': len(ribbon.torrent.ledges), 'last_fall': max(ledge for ledge, *_ in ribbon.torrent.ledges),
              'whole_until': float(at[gone <= 0].max()), 'last': [float(at[-1]), float(gone[-1])], 'colours': [float(colour[at < 160].max()), float(colour[at > 226].min())],
              'off': float(np.abs(ribbon.line[calm, 2] - level(ribbon.line[calm, 1])).max()), 'up': int((np.diff(ribbon.line[:, 2]) > 1e-9).sum()),
              'below_line': float((level(ribbon.line[:, 1]) - ribbon.line[:, 2])[at > 3].max()), 'begins': float(np.ptp(ribbon.vertices[0, 1:-1, 0]) / np.ptp(ribbon.vertices[8, 1:-1, 0])),
              'own': [ribbons.COMES, ribbons.GOES]})
print(json.dumps(found))
"""

static var _result := []


func after_all() -> void:
	_result = []


func _python(code: String) -> Array:
	var venv := OS.get_environment("RPG_WORLDGEN_VENV")
	var python := (venv if not venv.is_empty() else OS.get_environment("HOME").path_join(".cache/rpg-worldgen/ground")).path_join("bin/python")
	var output := []
	var exit := OS.execute(python, PackedStringArray(["-B", "-c", code, ProjectSettings.globalize_path("res://tools/worldgen")]), output, true)
	return [exit, "".join(output)]


## What is known of each of the brooks, made once for all tests; empty without the environment, when the test is pending.
func _found() -> Dictionary:
	if _result.is_empty():
		if _python("import landlab")[0] != 0:
			pending("there is no virtual environment with Landlab")
			return {}
		_result = _python(MAKE)
	assert_eq(_result[0], 0, _result[1])
	return JSON.parse_string(_result[1].strip_edges().split("\n")[-1]) if _result[0] == 0 else {}


func test_a_brook_on_level_ground_stays_as_it_is() -> void:
	var found := _found()
	if found.is_empty():
		return
	assert_true(found.level.as_before)
	assert_eq([int(found.level.across), int(found.level.falls), int(found.level.stones)], [4, 0, 0])


func test_a_steep_brook_falls_from_pool_to_pool() -> void:
	var found := _found()
	if found.is_empty():
		return
	for name: String in ["small", "wide"]:
		var brook: Dictionary = found[name]
		assert_gt(int(brook.falls), 40, name)
		assert_gt(float(brook.steep_rows), 0.25, "%s: it falls steeper than its gully" % name)
		assert_gt(float(brook.calm_rows), 0.2, "%s: and hardly in between" % name)
		assert_lt(float(brook.above_ground), 1.15, "%s: it lies at the bottom, and not where its line was" % name)
		# No regular stairs.
		assert_gt(brook.lengths.max(), 2.0 * float(brook.lengths.min()), name)
	assert_gt(int(found.foothill.falls), 3, "also where it is not that steep")
	for name: String in ["level", "small", "wide", "foothill", "broad"]:
		assert_eq([int(found[name].up), int(found[name].open), int(found[name].dry), int(found[name].back)], [0, 0, 0, 0],
				"%s: never up, no edge in the open, water everywhere, and no triangle turned over" % name)
		assert_true(found[name].same, "the same input gives the same")


func test_no_ledge_runs_straight_across() -> void:
	var found := _found()
	if found.is_empty():
		return
	for name: String in ["small", "wide"]:
		assert_lt(float(found[name].straight_falls), 0.05 * int(found[name].falls), name)
	assert_eq([int(found.small.across), int(found.wide.across)], [4, 6], "the wide one bends more than once")


func test_wide_water_has_no_stairs() -> void:
	var found := _found()
	if found.is_empty():
		return
	assert_eq(int(found.broad.across), 8)
	assert_gt(float(found.broad.askew), 0.15, "its ledges are lower where they bend down the brook")
	assert_lt(float(found.small.askew), 0.02, "those of a small brook are level")
	assert_eq(int(found.broad.lanes_up), 0, "nowhere it runs up")


func test_stones_lie_in_it_and_beside_it() -> void:
	var found := _found()
	if found.is_empty():
		return
	for name: String in ["small", "wide"]:
		var brook: Dictionary = found[name]
		assert_gt(int(brook.stones), 100, name)
		assert_lt(float(brook.stones_aside), 4.0, "%s: none far from it" % name)
		assert_lt(float(brook.stones_off), 2.6, "%s: none in the air or deep in the ground" % name)
		assert_gt(brook.sizes.max(), 2.0 * float(brook.sizes.min()), "%s: large and small" % name)
	var file: Dictionary = found.file
	assert_true(file.inside, "each in its own square")
	var next := 0
	for i in file.first.size():
		assert_eq(int(file.first[i]), next)
		next += int(file.of_square[i])
	assert_eq(next, int(file.all))


func test_the_steep_part_of_a_river_is_that_from_its_source_on() -> void:
	var found := _river()
	if found.is_empty():
		return
	var heads: Dictionary = found.heads
	assert_between(float(heads.steep), 195.0, 225.0)
	assert_between(float(heads.with_a_rest), 245.0, 275.0, "over a short rest it goes on")
	assert_between(float(heads.twice), 95.0, 125.0, "but not over a long one")
	assert_eq([float(heads.calm), float(heads.slow), float(heads.later), float(heads.wide)], [0.0, 0.0, 0.0, 0.0])


func test_the_steep_part_of_a_river_becomes_the_calm_one() -> void:
	var found := _river()
	if found.is_empty():
		return
	assert_gt(int(found.falls), 30)
	assert_lt(float(found.last_fall), 215.0, "none where it is calm")
	assert_eq([int(found.open), int(found.dry), int(found.up)], [0, 0, 0])
	assert_lt(float(found.off), 0.02, "there it is as high as the river")
	assert_lt(float(found.below_line), 0.6, "and never far from it")
	# The river's own surface has come up under it before it begins to go.
	assert_almost_eq(float(found.whole_until), 240.0 - float(found.own[1]), 1.6)
	assert_almost_eq(float(found.last[0]), 240.0, 0.1)
	assert_gt(float(found.last[1]), 0.99, "nothing of it is left in the end")
	assert_lt(float(found.colours[0]), 0.01, "it is a brook where it is steep")
	assert_gt(float(found.colours[1]), 0.99, "and has a river's colour before it goes")
	assert_lt(float(found.begins), 0.6, "it comes up round")


## What is known of the river; empty without the environment, when the test is pending.
func _river() -> Dictionary:
	if _python("import landlab")[0] != 0:
		pending("there is no virtual environment with Landlab")
		return {}
	var result := _python(RIVER)
	assert_eq(result[0], 0, result[1])
	return JSON.parse_string(result[1].strip_edges().split("\n")[-1]) if result[0] == 0 else {}
