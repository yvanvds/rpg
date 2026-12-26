extends GutTest
## The steep brooks (#367; docs/design/world-building.md, "The steep brooks"): tools/worldgen/ribbons.py and torrents.py
## make the water of a brook in a gully of a small made-up ground. It falls over ledges and between stones, and never up; no ledge
## runs straight across; it lies at the bottom of its gully; and the same input gives the same. A brook on level ground stays as it
## is. It needs the virtual environment with Landlab; without it (CI has none) its tests are pending.

const MAKE := """
import json, sys
sys.path.insert(0, sys.argv[1])
import numpy as np, grids, ribbons, torrents
grid = grids.Grid(-128.0, -128.0, 2.0, 129)
x, z = np.meshgrid(grid.x0 + 2.0 * np.arange(129), grid.z0 + 2.0 * np.arange(129))
found = {}
for name, fall, wide in (('level', 0.004, 1.2), ('small', 0.8, 1.2), ('wide', 0.8, 3.4), ('foothill', 0.12, 3.4)):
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
        'same': bool(np.array_equal(ribbon.vertices, make().vertices)),
    }
    if name == 'wide':
        squares, sorted_stones = ribbons.stones([ribbon], lambda places: np.zeros(len(places)), 32.0)
        found['file'] = {'counts': squares[:, 3:].sum(axis=0).tolist(), 'first': squares[:, 2].tolist(), 'of_square': squares[:, 3:].sum(axis=1).tolist(),
                         'inside': bool(((sorted_stones[:, [3, 11]] >= 0) & (sorted_stones[:, [3, 11]] <= 32)).all()), 'all': len(sorted_stones)}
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
	for name: String in ["level", "small", "wide", "foothill"]:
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
