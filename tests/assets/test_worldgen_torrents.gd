extends GutTest
## The steep brooks (#367; docs/design/world-building.md, "The steep brooks"): tools/worldgen/ribbons.py and torrents.py
## make the water of a brook in a gully of a small made-up ground. It falls over ledges and between stones, and never up; no ledge
## runs straight across; it lies at the bottom of its gully; and the same input gives the same. A brook on level ground stays as it
## is. The steep upper part of a river is one of these too (#370), up to where it is calm, and so is a steep
## stretch farther down (#372), between calm water above and below it. It needs the virtual environment with Landlab; without it (CI has none) its tests are pending.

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

## A river that falls fast for 200 m and is calm after that: how far it is steep, and its ribbon up to there. Then a wide one, calm for 180 m,
## that falls less fast for 100 m, and is calm again: its ribbon with 32 m of calm water at either end.
const RIVER := """
import json, sys
sys.path.insert(0, sys.argv[1])
import numpy as np, grids, ribbons, torrents
fine = np.arange(0.0, 600.0, torrents.FINE)
def parts(*steep, wide=2.4):
    fall = 0 * fine + 0.005 + sum(tangent * ((fine >= a) & (fine < b)) for a, b, tangent in steep)
    return torrents.stretches(500 - np.cumsum(fall) * torrents.FINE, 0 * fine + wide)
found = {'parts': {'steep': parts((0, 200, 0.4)), 'calm': parts(), 'slow': parts((0, 200, 0.06)), 'later': parts((200, 300, 0.4)), 'with_a_rest': parts((0, 100, 0.4), (170, 250, 0.4)),
                   'twice': parts((0, 100, 0.4), (350, 450, 0.4)), 'wide': parts((0, 200, 0.4), wide=20.0), 'short': parts((200, 220, 0.4)),
                   'after_a_riffle': parts((200, 230, 0.06), (290, 390, 0.12))}}
grid = grids.Grid(-256.0, -256.0, 2.0, 257)
x, z = np.meshgrid(grid.x0 + 2.0 * np.arange(257), grid.z0 + 2.0 * np.arange(257))
level = lambda z: 0.005 * (240 - z) - 0.4 * np.minimum(z, 0.0)
south = np.arange(-200.0, 200.1, 4.0)
line = np.column_stack([0 * south, south, level(south), 0 * south + 2.4, 0 * south + 0.3])
ground = (level(z) - 0.3 + np.maximum(np.abs(x) - 1.4, 0.0) * 0.8).astype(np.float32)
points, itself = ribbons.part_of(line, np.column_stack([0 * south, 0 * south + 0.5]), 0.0, 240.0)
ribbon = ribbons.Ribbon(ground, grid, lambda line: np.zeros(len(line), bool), ('beck', None, points), lambda fall, depth: 0 * fall + 0.5, 1000.0, itself)
at, gone, colour = ribbon.line[:, 1] + 200.0, ribbon.gone[:, 1:-1].mean(axis=1), ribbon.joins[:, 1, 1]
calm = at > 215.0
found.update({'open': len(ribbon.open), 'dry': len(ribbon.dry), 'falls': len(ribbon.torrent.ledges), 'last_fall': max(ledge for ledge, *_ in ribbon.torrent.ledges),
              'whole_until': float(at[gone <= 0].max()), 'last': [float(at[-1]), float(gone[-1])], 'colours': [float(colour[at < 160].max()), float(colour[at > 226].min())],
              'off': float(np.abs(ribbon.line[calm, 2] - level(ribbon.line[calm, 1])).max()), 'up': int((np.diff(ribbon.line[:, 2]) > 1e-9).sum()),
              'below_line': float((level(ribbon.line[:, 1]) - ribbon.line[:, 2])[at > 3].max()), 'begins': float(np.ptp(ribbon.vertices[0, 1:-1, 0]) / np.ptp(ribbon.vertices[8, 1:-1, 0])),
              'own': [ribbons.COMES, ribbons.GOES]})
level = lambda z: 0.005 * (240 - z) + 0.12 * (np.clip(80 - z, 0, 100))
line = np.column_stack([0 * south, south, level(south), 0 * south + 8.5, 0 * south + 0.7])
ground = (level(z) - 0.7 + np.maximum(np.abs(x) - 4.5, 0.0) * 0.8).astype(np.float32)
points, itself = ribbons.part_of(line, np.column_stack([0 * south, 0 * south + 0.5]), 148.5, 312.0)
ribbon = ribbons.Ribbon(ground, grid, lambda line: np.zeros(len(line), bool), ('beck', None, points), lambda fall, depth: 0 * fall + 0.5, 1000.0, itself)
at, gone, colour = ribbon.line[:, 1] + 200.0, ribbon.gone[:, 1:-1].mean(axis=1), ribbon.joins[:, 1, 1]
near_end = np.minimum(at - 148.5, 312.0 - at)
off = np.abs(ribbon.vertices[:, 1:-1, 1] - level(ribbon.vertices[:, 1:-1, 2])).max(axis=1)
found['farther_down'] = {
    'open': len(ribbon.open), 'dry': len(ribbon.dry), 'across': ribbon.vertices.shape[1], 'falls': [float(ledge) for ledge, *_ in ribbon.torrent.ledges],
    'ends': [float(gone[0]), float(gone[-1])], 'whole': [float(at[gone <= 0].min()), float(at[gone <= 0].max())], 'off_at_ends': float(off[near_end < 26].max()), 'off': float(off.max()),
    'colours': [float(colour[near_end < 26].min()), float(colour[near_end > 70].max())], 'round': float(np.ptp(ribbon.vertices[0, 1:-1, 0])),
}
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
	var parts: Dictionary = found.parts
	assert_eq([parts.steep.size(), parts.with_a_rest.size(), parts.twice.size()], [1, 1, 2])
	assert_eq([float(parts.steep[0][0]), float(parts.with_a_rest[0][0]), float(parts.twice[0][0])], [0.0, 0.0, 0.0])
	assert_between(float(parts.steep[0][1]), 195.0, 225.0)
	assert_between(float(parts.with_a_rest[0][1]), 245.0, 275.0, "over a short rest it goes on")
	assert_between(float(parts.twice[0][1]), 95.0, 125.0, "but not over a long one")
	assert_eq([parts.calm, parts.slow, parts.wide], [[], [], []])


func test_a_steep_stretch_farther_down_is_one_too() -> void:
	var found := _river()
	if found.is_empty():
		return
	var parts: Dictionary = found.parts
	for part: Array in [[parts.later[0], 200.0, 300.0], [parts.twice[1], 350.0, 450.0], [parts.after_a_riffle[0], 290.0, 390.0]]:
		assert_between(float(part[0][0]), part[1] - 25.0, part[1] + 5.0)
		assert_between(float(part[0][1]), part[2] - 5.0, part[2] + 25.0)
	assert_eq([parts.later.size(), parts.after_a_riffle.size()], [1, 1])
	assert_eq(parts.short, [], "not a fall of some metres")


func test_a_steep_stretch_comes_out_of_calm_water_and_goes_back_into_it() -> void:
	var found := _river()
	if found.is_empty():
		return
	var part: Dictionary = found.farther_down
	assert_eq([int(part.open), int(part.dry), int(part.across)], [0, 0, 12])
	assert_gt(part.falls.size(), 6, "it has ledges, though it is less steep than a mountain's")
	assert_between(float(part.falls.min()), 26.0, 60.0, "from its beginning on, but none where it goes over into the river")
	assert_lt(float(part.falls.max()), 163.5 - 26.0)
	assert_gt(float(part.ends[0]), 0.99, "nothing of it is there where it begins")
	assert_gt(float(part.ends[1]), 0.99, "nor where it ends")
	assert_almost_eq(float(part.whole[0]), 148.5 + float(found.own[1]), 1.6)
	assert_almost_eq(float(part.whole[1]), 312.0 - float(found.own[1]), 1.6)
	assert_lt(float(part.off_at_ends), 0.03, "at both ends it is as high as the river, or one sees two waters")
	assert_between(float(part.off), 0.1, 0.8, "between them it falls from pool to pool")
	assert_gt(float(part.colours[0]), 0.9, "it has a river's colour at both ends")
	assert_lt(float(part.colours[1]), 0.01, "and that of a brook where it is steep")
	assert_gt(float(part.round), 4.0, "it begins as wide as the river")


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
