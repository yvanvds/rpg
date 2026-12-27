extends GutTest
## What lies in the water and beside it (#307; docs/design/world-building.md, "Beds, banks and coasts"):
## tools/worldgen/beds.py and paint.py give each river, brook, lake and coast the ground that
## data/world/beds_and_banks.json says, by the water and the land round it, on small made-up grounds of its own.
## Noise moves it all, so it compares how much of a ground lies on many places. It needs the virtual
## environment of "The detailed ground"; without it (CI has none) its tests are pending.

const SCRATCH := "user://test_worldgen_beds/"
## Makes the grounds in the folder argv[2], a kilometre each, paints them, and prints what lies where as JSON. x goes
## to the east and z to the south.
const MAKE := """
import json, os, sys
sys.path.insert(0, sys.argv[1])
import numpy as np, beds, build_regions, courses, grids, paint, streams, tiles
from scipy import ndimage
SIZE, BIOMES = 1024.0, ['sea', 'lake', 'grassland', 'plains', 'heath', 'forest', 'desert', 'rock', 'snow', 'marsh']
GRID = grids.Grid(-512.0, -512.0, 2.0, 512)
X, Z = GRID.places()

def world(name, height, biome=lambda x, z: 0 * x + 2, river=None, brooks=(), lake=None):
    folder = os.path.join(sys.argv[2], name)
    os.makedirs(os.path.join(folder, 'ground'))
    coarse = np.meshgrid(*[np.arange(64) * 16.0 - 504.0] * 2)
    kinds = biome(*coarse).astype(np.uint8)
    np.save(os.path.join(folder, 'biome.npy'), kinds)
    np.save(os.path.join(folder, 'feature.npy'), (kinds == 1).astype(np.uint32))
    known = {'id': 'river', 'arm_of': None}
    json.dump({'size': SIZE, 'pixel': 16.0, 'seed': 7, 'sea_level': 0.0, 'rock_above': 2000.0, 'snow_above': 3000.0, 'biomes': BIOMES,
               'rivers': [known] if river is not None else [], 'features': {'1': 'lake'}}, open(os.path.join(folder, 'map.json'), 'w'))
    lines, first = [], 0
    for i, line in enumerate(brooks):
        lines.append({'id': f'brook_{i}', 'first': first, 'count': len(line), 'flows_into': 'sea'})
        first += len(line)
    json.dump({'river_columns': courses.COLUMNS, 'rivers': [known | {'points': river.tolist()}] if river is not None else [],
               'lakes': [{'id': 'lake', 'level': lake}] if lake is not None else [], 'streams': lines}, open(os.path.join(folder, 'ground', 'water.json'), 'w'))
    np.save(os.path.join(folder, 'ground', 'streams.npy'), np.concatenate([*brooks, np.zeros((0, len(streams.COLUMNS)))]).astype(np.float32))
    np.save(os.path.join(folder, 'ground', 'roads.npy'), np.zeros((0, 4), np.float32))
    json.dump({'roads': []}, open(os.path.join(folder, 'ground', 'roads.json'), 'w'))
    ground = tiles.Tiles(os.path.join(folder, 'ground'), SIZE, 512.0, 2.0)
    for tile in ground.names():
        x, z = ground.grid(tile).places()
        tiles.save(ground.height_path(tile), height(x, z).astype(np.float32))
        tiles.save(os.path.join(folder, 'ground', f'drained_{tile}.npy'), np.zeros(x.shape, np.float32))
        tiles.save(os.path.join(folder, 'ground', f'wetness_{tile}.npy'), np.zeros(x.shape, np.uint8))
    json.dump({'size': SIZE, 'tile': 512.0, 'pixel': 2.0, 'sea_level': 0.0, 'input': 'made_up',
               'tiles': {tile: 'made_up' for tile in ground.names()}}, open(os.path.join(folder, 'ground', 'ground.json'), 'w'))
    build_regions._tiles = ground
    painter = paint.Painter(folder)
    control, colour = painter.paint(GRID, build_regions.ground_at(GRID.grown(painter.margin)))
    over = (control >> np.uint32(14) & np.uint32(255)) / 255.0
    share = np.array([((control >> np.uint32(27)) == i) * (1 - over) + ((control >> np.uint32(22) & np.uint32(31)) == i) * over for i in range(len(paint.GROUNDS))])
    return share, (colour[..., 2] / 127.5 - 1) * beds.FARTHEST

def among(share, names, here):
    '''How much there is of each of these grounds at these places, of all of them together.'''
    much = {name: float(share[paint.NUMBER[name]][here].sum()) for name in names}
    return {name: value / max(sum(much.values()), 1e-9) for name, value in much.items()}

BEDS = list(json.load(open(beds.SETTINGS))['beds'])
found = {}

# A river that falls less and less from the north to the south, through a wood on its way, into a marsh.
STEEP = np.array([[-512, 0.3], [-370, 0.3], [-300, 0.03], [-150, 0.02], [-60, 0.004], [230, 0.003], [330, 0.0008], [512, 0.0005]])
z = np.arange(-512.0, 513.0, 4.0)
level = 20.0 + np.cumsum(np.interp(z, *STEEP.T)[::-1])[::-1] * 4.0
river = np.column_stack([0 * z, z, level, 0 * z + 9.0, 0 * z + 0.8])
level_at = lambda at: np.interp(at, z, level)
share, across = world('river', lambda x, at: level_at(at) + np.clip(0.3 * (np.abs(x) - 4.5), -0.8, 2.0),
                      lambda x, at: np.where(at > 280, 9, np.where((at > -200) & (at < 130), 5, 2)), river)
in_river = np.abs(X) < 3
found['along'] = [among(share, BEDS, in_river & (np.abs(Z - at) < 32)) for at in range(-448, 480, 32)]
found['in_river'] = float(share[[paint.NUMBER[name] for name in BEDS]].sum(axis=0)[in_river].mean())
found['far_from_river'] = float(share[[paint.NUMBER[name] for name in BEDS]].sum(axis=0)[np.abs(X) > 14].max())

# A brook of 1.1 m in each of four lands, side by side, in bends.
along = np.arange(-500.0, 500.0, 1.5)
LANDS = {'mountains': (-384, 7, 0.3), 'wood': (-128, 5, 0.02), 'plains': (128, 3, 0.02), 'desert': (384, 6, 0.02)}
fall_of = lambda x: np.select([x < -256, x < 0, x < 256], [0.3, 0.02, 0.02], 0.02)
line_at = lambda middle, at: middle + 9.0 * np.sin(at / 9.0)
lines = [np.column_stack([line_at(middle, along), along, 400 - fall * along - 0.2, 0 * along + 1.1, 0 * along + 0.15]) for middle, _, fall in LANDS.values()]
share, across = world('brooks', lambda x, at: 400 - fall_of(x) * at, lambda x, at: np.select([x < -256, x < 0, x < 256], [7, 5, 3], 6), brooks=lines)
BANKS = list(json.load(open(beds.SETTINGS))['banks']) + ['rock']
found['brooks'], found['banks'], found['bare'] = {}, {}, {}
for (name, (middle, _, _)), line in zip(LANDS.items(), lines):
    away = np.min([np.hypot(X - x0, Z - z0) for x0, z0 in line[:, :2]], axis=0)
    found['brooks'][name] = among(share, BEDS, away < 1.5)
    beside = (away > 0.6) & (away < 3.5)
    found['banks'][name] = among(share, BANKS, beside)
    # How much bare bank there is on each 8 m of either side of it.
    bare = share[[paint.NUMBER[one] for one in BANKS]].sum(axis=0)
    found['bare'][name] = [float((bare * (away < 5) * (np.abs(Z - at) < 4) * ((X > line_at(middle, Z)) == right)).sum()) for at in range(-300, 301, 8) for right in (False, True)]
# The place across the water between the vertices, as the shader has it: on the line and at the edge.
line = lines[2][20:-20]
way = np.gradient(line[:, :2], axis=0)
way /= np.hypot(*way.T)[:, None]
for name, off in (('on_line', 0.0), ('left_edge', -0.55), ('right_edge', 0.55), ('outside', 1.4)):
    at = line[:, :2] + off * np.stack([-way[:, 1], way[:, 0]], axis=1)
    found[name] = float(np.median(np.abs(ndimage.map_coordinates(across, [(at[:, 1] + 512) / 2, (at[:, 0] + 512) / 2], order=1))))

# Three coasts with other land behind them, and that of a marsh. The sea is in the west.
found['coasts'] = {}
for name, steep, kind in (('flat', 0.045, 2), ('hilly', 0.075, 2), ('steep', 0.16, 2), ('marsh', 0.02, 9)):
    share, across = world('coast_' + name, lambda x, at: np.maximum(steep * x, -12.0), lambda x, at: np.where(x < 0, 0, kind))
    height = steep * X
    found['coasts'][name] = among(share, ['beach', 'shingle', 'sea_rock', 'mud', 'marsh'], (height > -0.4) & (height < 0.4) & (np.abs(Z) < 480))

# A lake between the plains and the desert.
away = lambda x, at: np.hypot(x, at)
share, across = world('lake', lambda x, at: np.clip(50 + 0.06 * (away(x, at) - 200), 43.0, 54.0),
                      lambda x, at: np.where(away(x, at) < 200, 1, np.where(x < 0, 3, 6)), lake=50.0)
depth = 0.06 * (200 - away(X, Z))
found['lake'] = {'deep': among(share, BEDS, depth > 5), 'plains': among(share, BEDS, (depth > 0) & (depth < 0.8) & (X < -100)),
                 'desert': among(share, BEDS, (depth > 0) & (depth < 0.8) & (X > 100))}
print(json.dumps(found))
"""

static var _result := []


func before_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", ProjectSettings.globalize_path(SCRATCH)]))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SCRATCH))


func after_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", ProjectSettings.globalize_path(SCRATCH)]))
	_result = []


func _python() -> String:
	var venv := OS.get_environment("RPG_WORLDGEN_VENV")
	return (venv if not venv.is_empty() else OS.get_environment("HOME").path_join(".cache/rpg-worldgen/ground")).path_join("bin/python")


func _run(code: String, args: Array = []) -> Array:
	var output := []
	var exit := OS.execute(_python(), PackedStringArray(["-B", "-c", code, ProjectSettings.globalize_path("res://tools/worldgen")] + args), output, true)
	return [exit, "".join(output)]


## What lies where on the grounds, made once for all tests; empty without the environment, when the test is pending.
func _found() -> Dictionary:
	if _result.is_empty():
		if _run("import landlab")[0] != 0:
			pending("there is no virtual environment with Landlab in " + _python())
			return {}
		_result = _run(MAKE, [ProjectSettings.globalize_path(SCRATCH)])
	assert_eq(_result[0], 0, _result[1])
	return JSON.parse_string(_result[1].strip_edges().split("\n")[-1]) if _result[0] == 0 else {}


static func _most(shares: Dictionary) -> String:
	var most := ""
	for name: String in shares:
		if most.is_empty() or shares[name] > shares[most]:
			most = name
	return most


func test_a_river_changes_its_bed_little_by_little_on_its_way() -> void:
	var found := _found()
	if found.is_empty():
		return
	var kinds := PackedStringArray()
	for here: Dictionary in found.along:
		if _most(here) not in kinds:
			kinds.append(_most(here))
	assert_gte(kinds.size(), 4, "along the river: %s" % kinds)
	assert_eq(kinds[0], "boulders", "where it is steep")
	assert_eq(kinds[-1], "mud_bed", "in the marsh")
	assert_has(kinds, "leaf_mud", "in the wood")
	# In no stretch of 32 m does all of it change.
	var jump := 0.0
	for i in range(1, found.along.size()):
		var changes := 0.0
		for name: String in found.along[i]:
			changes += absf(found.along[i][name] - found.along[i - 1][name]) / 2.0
		jump = maxf(jump, changes)
	assert_lt(jump, 0.8, "from one stretch to the next")
	assert_gt(found.in_river, 0.95, "all under its water is a bed")
	assert_eq(found.far_from_river, 0.0, "and none lies on the land")


func test_a_brook_has_the_bed_and_the_banks_of_its_land() -> void:
	var found := _found()
	if found.is_empty():
		return
	assert_eq(_most(found.brooks.mountains), "boulders", str(found.brooks))
	assert_eq(_most(found.brooks.wood), "leaf_mud", str(found.brooks))
	assert_eq(_most(found.brooks.plains), "river_sand", str(found.brooks))
	assert_eq(_most(found.brooks.desert), "wadi", str(found.brooks))
	assert_gt(found.banks.mountains.gravel_bar, 2.0 * found.banks.wood.gravel_bar, "gravel lies beside steep water")
	assert_gt(found.banks.plains.sand_bar, 2.0 * found.banks.mountains.sand_bar, "sand beside slow water")
	assert_gt(found.banks.wood.mud, 2.0 * found.banks.plains.mud, "mud beside that in a wood")


func test_no_bank_is_a_strip_of_one_width() -> void:
	var found := _found()
	if found.is_empty():
		return
	for land: String in ["mountains", "wood", "plains"]:
		var bare: Array = found.bare[land]
		var mean: float = bare.reduce(func(sum: float, one: float) -> float: return sum + one, 0.0) / bare.size()
		var narrow := bare.filter(func(one: float) -> bool: return one < 0.5 * mean).size()
		var wide := bare.filter(func(one: float) -> bool: return one > 1.5 * mean).size()
		assert_gt(mean, 0.5, "bare banks in the %s" % land)
		assert_gt(narrow, bare.size() / 10, "stretches with hardly any, in the %s: %s" % [land, bare])
		assert_gt(wide, bare.size() / 10, "and with much more, in the %s: %s" % [land, bare])


## The edge of a brook lies between two vertices of the ground.
func test_the_map_says_where_the_edge_of_a_narrow_brook_is() -> void:
	var found := _found()
	if found.is_empty():
		return
	assert_lt(found.on_line, 0.25, "in its middle")
	assert_almost_eq(float(found.left_edge), 1.0, 0.2)
	assert_almost_eq(float(found.right_edge), 1.0, 0.2)
	assert_gt(found.outside, 2.0, "a metre beside it")


func test_the_land_behind_a_coast_decides_what_it_is() -> void:
	var found := _found()
	if found.is_empty():
		return
	assert_eq(_most(found.coasts.flat), "beach", str(found.coasts))
	assert_eq(_most(found.coasts.hilly), "shingle", str(found.coasts))
	assert_eq(_most(found.coasts.steep), "sea_rock", str(found.coasts))
	assert_eq(_most(found.coasts.marsh), "mud", str(found.coasts))


func test_a_lake_goes_from_the_shore_of_its_land_to_silt() -> void:
	var found := _found()
	if found.is_empty():
		return
	assert_gt(found.lake.deep.mud_bed, 0.95, str(found.lake))
	assert_eq(_most(found.lake.desert), "wadi", str(found.lake))
	assert_lt(found.lake.plains.wadi, 0.05, str(found.lake))


func test_a_wrong_setting_is_an_error() -> void:
	if _run("import scipy, numba")[0] != 0:
		pending("there is no virtual environment in " + _python())
		return
	var result := _run("""
import json, os, sys, tempfile
sys.path.insert(0, sys.argv[1])
import beds, paint
BIOMES = ['grassland', 'plains', 'heath', 'forest', 'desert', 'rock', 'snow', 'marsh']
beds.read_settings(paint.GROUNDS, BIOMES)
good = open(beds.SETTINGS).read()
for old, new in (('~boulders~: {~fall~', '~bouldres~: {~fall~'), ('~forest~: 3.7', '~florest~: 3.7'), ('~inside~: 0.7', '~insides~: 0.7'), ('~bed~: ~wadi~', '~bed~: ~sand~'), ('~coasts~', '~coast~')):
    old, new = old.replace('~', chr(34)), new.replace('~', chr(34))
    assert old in good, old
    with tempfile.NamedTemporaryFile('w', suffix='.json') as f:
        f.write(good.replace(old, new, 1)); f.flush()
        try:
            beds.read_settings(paint.GROUNDS, BIOMES, f.name)
            print('no error for', new)
        except beds.SettingsError:
            pass
print('done')
""")
	assert_eq(result[1].strip_edges(), "done")
	assert_eq(result[0], 0)
