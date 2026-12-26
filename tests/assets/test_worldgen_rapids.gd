extends GutTest
## The rapids of the wide rivers (#374; docs/design/world-building.md, "The rapids of the wide rivers"): tools/worldgen/rapids.py and
## shallow.py make them in the bed of a small made-up river. Where a river has them; that they come out of the calm river and go back into
## it; that boulders stand in groups beside a way that stays free; that the water piles up and falls between those, is white in some places and
## dark in others, and stays between its banks; and that the same input gives the same. It needs the virtual environment with Landlab;
## without it (CI has none) its tests are pending.

const MAKE := """
import json, sys
sys.path.insert(0, sys.argv[1])
import numpy as np, grids, rapids, ribbons, shallow, torrents
fine = np.arange(0.0, 600.0, torrents.FINE)
def parts(*steep, wide=20.0):
    fall = 0 * fine + 0.004 + sum(tangent * ((fine >= a) & (fine < b)) for a, b, tangent in steep)
    return rapids.stretches(500 - np.cumsum(fall) * torrents.FINE, 0 * fine + wide)
found = {'parts': {'steep': parts((200, 300, 0.1)), 'narrow': parts((200, 300, 0.1), wide=8.0), 'short': parts((200, 230, 0.1)), 'slow': parts((200, 300, 0.06)),
                   'with_a_rest': parts((200, 260, 0.1), (320, 350, 0.1)), 'twice': parts((100, 160, 0.1), (400, 460, 0.1))}}

# Still water over an uneven bed stays still.
bed = np.random.default_rng(1).uniform(0.0, 1.4, (40, 30))
level, down, aside = shallow.run(bed, 0 * bed + 1.0, np.zeros(30), 0 * bed + 0.05, 0.25, 3.0, 1.0)
wet = bed < 0.95
found['still'] = [float(np.abs(level[wet] - 1.0).max()), float(np.hypot(down, aside).max())]

# A river of 20 m wide that runs south, calm but for 100 m, with banks 0.3 m high and lower land outside those.
grid = grids.Grid(-256.0, -256.0, 2.0, 257)
x, z = np.meshgrid(grid.x0 + 2.0 * np.arange(257), grid.z0 + 2.0 * np.arange(257))
level = lambda z: 0.003 * (240 - z) + 0.1 * np.clip(50 - z, 0, 100)
ground = (level(z) + np.interp(np.abs(x), [0, 8, 11, 13, 16], [-1.3, -1.3, 0.2, 0.3, -1.0])).astype(np.float32)
south = np.arange(-200.0, 200.1, 4.0)
line = np.column_stack([0 * south, south, level(south), 0 * south + 20.0, 0 * south + 1.3])
points, itself = ribbons.part_of(line, np.column_stack([0 * south, 0 * south + 1.0]), 118.5, 282.0)
mouth = (9.0, 0.0, 4.0)
make = lambda: rapids.Rapids(ground, grid, 'beck', points, itself.line[:, 3:5], [mouth], 4.0, 1000.0)
one = make()
at = one.along[..., 0]
end = np.minimum(at, at.max() - at)
off = one.vertices[..., 1] - level(one.vertices[..., 2])
seen = one.vertices[..., 1] > level(one.vertices[..., 2]) - 1.2
inside = np.abs(one.vertices[..., 0]) < 8
middle, mouths = inside & (end > 45), np.hypot(one.vertices[..., 0] - mouth[0], one.vertices[..., 2] - mouth[1]) < mouth[2]
foam, gone = one.joins[..., 3], one.joins[..., 0]
stones = one.boulders(lambda places: np.zeros(len(places)))
high = one.stones[one.stones[:, 6] > np.interp(one.stones[:, 0], one.s, one.level) + 0.3]
# It runs south, so what lies aside of it lies in the west.
nearest = np.min([np.hypot(at - s, one.vertices[..., 0] + a) / min(one_way, other) for s, a, one_way, _, other, *_ in high], axis=0)
beside = (nearest < 1.1) & (np.abs(one.vertices[..., 0]) < 9)
large = one.stones[one.stones[:, 2] > 0.8]
drawn = np.zeros(at.shape, bool)
drawn[:-1, :-1] = one.cells
squares, sorted_stones = ribbons.stones([stones], 64.0)
found['rapids'] = {
    'open': len(one.open), 'dry': len(one.dry), 'same': bool(np.array_equal(one.vertices, make().vertices)),
    'ends': [float(gone[0].min()), float(gone[-1].min()), float(gone[end > 12.1].max())],
    'off_at_ends': float(np.abs(off[inside & (end < 26)]).max()), 'off_at_mouth': float(np.abs(off[mouths]).max()), 'off': [float(off[middle].min()), float(off[middle].max()), float(off[middle].std())],
    'rapids': [float(np.abs(one.joins[end < 26, 2]).max()), float(one.joins[middle, 2].max())], 'foam_at_ends': float(foam[end < 26].max()),
    'white': float((foam[middle] > 0.5).mean()), 'dark': float((foam[middle] < 0.2).mean()),
    'beside_stones': float(np.hypot(*np.moveaxis(one.flow, -1, 0))[beside].max()), 'fastest': float(np.hypot(*np.moveaxis(one.flow, -1, 0)).max()), 'over_bank': float(off[np.abs(one.vertices[..., 0]) > 11].max()),
    'widest': float(np.abs(one.vertices[..., 0][drawn]).max()),
    'boulders': len(large), 'groups': len(one.groups), 'in_the_way': float((np.abs(large[:, 1] - np.interp(large[:, 0], one.s, one.free_way)) - large[:, 2]).min()),
    'in_the_mouth': int((np.hypot(stones[:, 3] - mouth[0], stones[:, 11] - mouth[1]) < mouth[2]).sum()),
    'tops': [float(v) for v in np.quantile(large[:, 6] - np.interp(large[:, 0], one.s, one.level), [0.0, 0.5, 1.0])],
    'apart': [float(v) for v in np.quantile(np.diff(np.sort([group[0] for group in one.groups])), [0.1, 0.9])],
    'stones': [len(stones), len(sorted_stones), int(squares[:, 3:].sum())],
}
found['meshes'] = [[len(mesh[1]), len(mesh[7]), int(mesh[7].max()), float(mesh[1][:, [0, 2]].min()), float(mesh[1][:, [0, 2]].max())] for mesh in rapids.make([one], 64.0, 512.0)]
found['cells'] = int(one.cells.sum())
corners = [mesh[1][mesh[7]] for mesh in rapids.make([one], 64.0, 512.0)]
found['turned'] = max(float(np.cross(c[:, 1] - c[:, 0], c[:, 2] - c[:, 0])[:, 1].max()) for c in corners)
print(json.dumps(found))
"""

static var _result := {}


func after_all() -> void:
	_result = {}


func _python(code: String) -> Array:
	var venv := OS.get_environment("RPG_WORLDGEN_VENV")
	var python := (venv if not venv.is_empty() else OS.get_environment("HOME").path_join(".cache/rpg-worldgen/ground")).path_join("bin/python")
	var output := []
	var exit := OS.execute(python, PackedStringArray(["-B", "-c", code, ProjectSettings.globalize_path("res://tools/worldgen")]), output, true)
	return [exit, "".join(output)]


## What is known of them, made once for all tests; empty without the environment, when the test is pending.
func _found() -> Dictionary:
	if _result.is_empty():
		if _python("import landlab")[0] != 0:
			pending("there is no virtual environment with Landlab")
			return {}
		var made := _python(MAKE)
		assert_eq(made[0], 0, made[1])
		_result = JSON.parse_string(made[1].strip_edges().split("\n")[-1]) if made[0] == 0 else {}
	return _result


func test_a_wide_river_has_rapids_where_it_is_steep_for_long_enough() -> void:
	var found := _found()
	if found.is_empty():
		return
	var parts: Dictionary = found.parts
	assert_eq([parts.steep.size(), parts.with_a_rest.size(), parts.twice.size()], [1, 1, 2])
	assert_between(float(parts.steep[0][0]), 185.0, 205.0)
	assert_between(float(parts.steep[0][1]), 295.0, 315.0)
	assert_between(float(parts.with_a_rest[0][1]), 345.0, 365.0, "over a short rest they go on")
	assert_eq([parts.narrow, parts.short, parts.slow], [[], [], []], "a narrow one is a torrent there, or has some white in it")


func test_still_water_stays_still() -> void:
	var found := _found()
	if found.is_empty():
		return
	assert_lt(float(found.still[0]), 1e-4)
	assert_lt(float(found.still[1]), 1e-4)


func test_they_come_out_of_the_calm_river_and_go_back_into_it() -> void:
	var found := _found()
	if found.is_empty():
		return
	var rapids: Dictionary = found.rapids
	assert_gt(float(rapids.ends[0]), 0.99, "nothing of them is there where they begin")
	assert_gt(float(rapids.ends[1]), 0.99, "nor where they end")
	assert_lt(float(rapids.ends[2]), 0.01, "and all of them between")
	assert_lt(float(rapids.off_at_ends), 0.03, "at both ends they are as high as the river, or one sees two waters")
	assert_lt(float(rapids.rapids[0]), 0.01, "and look like it")
	assert_lt(float(rapids.foam_at_ends), 0.01)
	assert_lt(float(rapids.rapids[1]), -0.99, "less than 0 of a torrent: the shader's sign of rapids")
	assert_lt(float(rapids.off_at_mouth), 0.05, "and where a brook comes in the water is as it was")
	assert_eq(int(rapids.in_the_mouth), 0, "without boulders")


func test_the_water_piles_up_and_falls_but_stays_between_its_banks() -> void:
	var found := _found()
	if found.is_empty():
		return
	var rapids: Dictionary = found.rapids
	assert_eq([int(rapids.open), int(rapids.dry)], [0, 0], "no edge in the open, and water everywhere")
	assert_true(rapids.same, "the same input gives the same")
	assert_lt(float(rapids.off[0]), -0.25, "hollows")
	assert_gt(float(rapids.off[1]), 0.25, "and crests")
	assert_between(float(rapids.off[2]), 0.07, 0.4)
	assert_lt(maxf(-float(rapids.off[0]), float(rapids.off[1])), 0.9)
	assert_lt(float(rapids.over_bank), 0.25, "below the top of its bank")
	assert_lt(float(rapids.widest), 13.5, "and nothing of it outside")
	assert_lt(float(rapids.fastest), 4.01, "a swimmer can stand it")
	assert_lt(float(rapids.beside_stones), 1.2, "and it doesn't hold them against a boulder")


func test_they_are_white_and_dark() -> void:
	var found := _found()
	if found.is_empty():
		return
	assert_between(float(found.rapids.white), 0.1, 0.6)
	assert_gt(float(found.rapids.dark), 0.12, "with tongues of dark water")


func test_boulders_stand_in_groups_beside_a_free_way() -> void:
	var found := _found()
	if found.is_empty():
		return
	var rapids: Dictionary = found.rapids
	assert_gt(int(rapids.groups), 8)
	assert_gt(int(rapids.boulders), int(rapids.groups))
	assert_gt(float(rapids.in_the_way), 1.0, "none in the way through")
	assert_lt(float(rapids.tops[0]), 0.1, "some lie under the water")
	assert_gt(float(rapids.tops[2]), 0.4, "and some stand well out of it")
	assert_gt(float(rapids.apart[1]), 4.0 * float(rapids.apart[0]), "not in rows")
	assert_eq([int(rapids.stones[1]), int(rapids.stones[2])], [int(rapids.stones[0]), int(rapids.stones[0])], "all are in the file")


func test_its_meshes_are_whole() -> void:
	var found := _found()
	if found.is_empty():
		return
	var triangles := 0
	for mesh: Array in found.meshes:
		triangles += int(mesh[1])
		assert_eq(int(mesh[2]), int(mesh[0]) - 1, "every vertex is used")
		assert_between(float(mesh[3]), -1.0, 65.0)
		assert_between(float(mesh[4]), -1.0, 65.0)
	assert_eq(triangles, 2 * int(found.cells))
	assert_lt(float(found.turned), 0.0, "clockwise from above, which is the front in Godot")
