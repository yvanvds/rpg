extends GutTest
## The land decides which ground lies where (#306; docs/design/world-building.md, "The land decides"): each
## cause of tools/worldgen/causes.py does to the paint what data/world/ground_causes.json says, on a small made-up
## ground of its own for each. Noise breaks up the edges, so it compares how much of a ground lies on some thousand places. It
## needs the virtual environment of "The detailed ground"; without it (CI has none) its tests are pending.

const PREVIEW := "res://tools/worldgen/preview_causes.py"
const SCRATCH := "user://test_worldgen_causes/"
## Makes the grounds in the folder argv[2], a kilometre each, paints them, and prints what lies where as JSON. x goes
## to the east and z to the south.
const MAKE := """
import json, os, sys
sys.path.insert(0, sys.argv[1])
import numpy as np, build_regions, grids, paint, streams, tiles
SIZE, BIOMES = 1024.0, ['sea', 'lake', 'grassland', 'plains', 'heath', 'forest', 'desert', 'rock', 'snow', 'marsh']

def world(name, height, wet=lambda x, z: 0.0 * x, biome=lambda x, z: 0 * x + 2, rock_above=2000.0, snow_above=3000.0, roads=()):
    folder = os.path.join(sys.argv[2], name)
    os.makedirs(os.path.join(folder, 'ground'))
    coarse = np.meshgrid(*[np.arange(64) * 16.0 - 504.0] * 2)
    np.save(os.path.join(folder, 'biome.npy'), biome(*coarse).astype(np.uint8))
    np.save(os.path.join(folder, 'feature.npy'), np.zeros((64, 64), np.uint32))
    json.dump({'size': SIZE, 'pixel': 16.0, 'seed': 7, 'sea_level': 0.0, 'rock_above': rock_above, 'snow_above': snow_above,
               'biomes': BIOMES, 'rivers': [], 'features': {}}, open(os.path.join(folder, 'map.json'), 'w'))
    import courses
    json.dump({'river_columns': courses.COLUMNS, 'rivers': [], 'lakes': [], 'streams': []}, open(os.path.join(folder, 'ground', 'water.json'), 'w'))
    np.save(os.path.join(folder, 'ground', 'streams.npy'), np.zeros((0, len(streams.COLUMNS)), np.float32))
    # Each (its surface, its width, z), straight from the west to the east.
    lines = [np.column_stack([np.arange(-500.0, 501.0, 2.0), np.full(501, z), np.full(501, 100.0), np.full(501, wide)]) for _, wide, z in roads]
    np.save(os.path.join(folder, 'ground', 'roads.npy'), np.concatenate([*lines, np.zeros((0, 4))]).astype(np.float32))
    json.dump({'roads': [{'surface': surface, 'first': 501 * i, 'count': 501} for i, (surface, _, _) in enumerate(roads)]}, open(os.path.join(folder, 'ground', 'roads.json'), 'w'))
    ground = tiles.Tiles(os.path.join(folder, 'ground'), SIZE, 512.0, 2.0)
    for tile in ground.names():
        x, z = ground.grid(tile).places()
        tiles.save(ground.height_path(tile), height(x, z).astype(np.float32))
        tiles.save(os.path.join(folder, 'ground', f'drained_{tile}.npy'), np.zeros(x.shape, np.float32))
        tiles.save(os.path.join(folder, 'ground', f'wetness_{tile}.npy'), wet(x, z).astype(np.uint8))
    json.dump({'size': SIZE, 'tile': 512.0, 'pixel': 2.0, 'sea_level': 0.0, 'input': 'made_up',
               'tiles': {tile: 'made_up' for tile in ground.names()}}, open(os.path.join(folder, 'ground', 'ground.json'), 'w'))
    build_regions._tiles = ground
    return paint.Painter(folder)

def painted(painter, grid=grids.Grid(-512.0, -512.0, 2.0, 512)):
    return painter.paint(grid, build_regions.ground_at(grid.grown(painter.margin)))

def at(painter, few=1000, **places):
    '''Name -> {ground: its share, damp, loose, stones: -1 to 1} of the places for which it says so.'''
    control, colour = painted(painter)
    x, z = grids.Grid(-512.0, -512.0, 2.0, 512).places()
    over = (control >> np.uint32(14) & np.uint32(255)) / 255.0
    found = {}
    for name, where in places.items():
        here = where(x, z)
        assert here.sum() > few, name
        found[name] = {ground: float((((control >> np.uint32(27)) == i) * (1 - over) + ((control >> np.uint32(22) & np.uint32(31)) == i) * over)[here].mean())
                       for i, ground in enumerate(paint.GROUNDS)}
        found[name]['damp'] = float(colour[..., 3][here].mean() / 127.5 - 1)
        for much, shift in (('loose', 9), ('stones', 4)):
            value = (control >> np.uint32(shift) & np.uint32(31)).astype(int)
            found[name][much] = float(np.where(value > 15, value - 32, value)[here].mean() / 15)
    return found

level = lambda x, z: 0 * x + 100.0
found = {}
found['wet'] = at(world('wet', level, wet=lambda x, z: 190 * (x > 0)), dry=lambda x, z: x < -20, wet=lambda x, z: x > 20)
found['shape'] = at(world('shape', lambda x, z: 100 + 12 * np.cos(x * np.pi / 128)),
                    ridge=lambda x, z: np.cos(x * np.pi / 128) > 0.9, hollow=lambda x, z: np.cos(x * np.pi / 128) < -0.9)
cliff = world('cliff', lambda x, z: 60 + 80 * np.clip(x / 28, 0, 1))
found['cliff'] = at(cliff, foot=lambda x, z: (x < -4) & (x > -40), farther=lambda x, z: (x < -70) & (x > -100),
                    away=lambda x, z: x < -250, top=lambda x, z: (x > 34) & (x < 60))
found['facing'] = at(world('facing', lambda x, z: 700 - 0.35 * np.abs(z), rock_above=430.0, snow_above=640.0),
                     north=lambda x, z: (z < -60) & (z > -330), south=lambda x, z: (z > 60) & (z < 330))
found['facing_low'] = at(world('facing_low', lambda x, z: 200 - 0.2 * np.abs(z)),
                         north=lambda x, z: (z < -60) & (z > -400), south=lambda x, z: (z > 60) & (z < 400))
rises = world('rises', lambda x, z: 300 + 0.4 * x, rock_above=310.0, snow_above=420.0)
bands = {str(h): (lambda x, z, h=h: np.abs(300 + 0.4 * x - h) < 10) for h in range(110, 500, 20)}
found['rises'] = at(rises, **bands)
wood = world('wood', level, biome=lambda x, z: np.where(x < 0, 5, 2))
found['wood'] = at(wood, deep=lambda x, z: x < -300, edge=lambda x, z: np.abs(x + 20) < 40, open=lambda x, z: x > 300)
dry_roads = world('dry_roads', level, biome=lambda x, z: np.where(x < 0, 2, 6), roads=[('earth', 3.8, -200.0), ('track', 2.3, 0.0), ('trail', 2.0, 200.0)])
on = {name: (lambda x, z, at=at, side=side: (np.abs(z - at) < 3) & (side * x > 200) & (np.abs(x) < 490))
      for name, at, side in [('earth_grass', -200, -1), ('earth_desert', -200, 1), ('track_grass', 0, -1), ('track_desert', 0, 1), ('trail_desert', 200, 1)]}
found['dry_roads'] = at(dry_roads, few=100, **on)

# A place is painted the same whatever part of the ground it is asked for with.
def whole_and_parts(painter):
    whole = painted(painter)
    for left, top, count in ((-512, -512, 256), (0, -512, 256), (-256, 0, 256), (-90, -34, 100)):
        part = painted(painter, grids.Grid(float(left), float(top), 2.0, count))
        row, column = (top + 512) // 2, (left + 512) // 2
        for one, other in zip(whole, part):
            if not np.array_equal(one[row:row + count, column:column + count], other):
                return f'the part at {left}, {top} is different'
    return 'same'
found['parts'] = [whole_and_parts(cliff), whole_and_parts(wood), whole_and_parts(dry_roads)]

import causes
settings = json.load(open(causes.SETTINGS))
settings['causes']['wet']['favours']['tar'] = 1.0
json.dump(settings, open(os.path.join(sys.argv[2], 'wrong.json'), 'w'))
try:
    causes.read_settings(paint.GROUNDS, os.path.join(sys.argv[2], 'wrong.json'))
    found['wrong'] = 'nothing'
except ValueError as error:
    found['wrong'] = str(error)
print('FOUND ' + json.dumps(found))
"""

static var _found := {}


func before_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", _scratch("")]))
	DirAccess.make_dir_recursive_absolute(_scratch(""))


func after_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", _scratch("")]))


func _scratch(path: String) -> String:
	return ProjectSettings.globalize_path(SCRATCH).path_join(path)


func _python() -> String:
	var venv := OS.get_environment("RPG_WORLDGEN_VENV")
	return (venv if not venv.is_empty() else OS.get_environment("HOME").path_join(".cache/rpg-worldgen/ground")).path_join("bin/python")


## What lies on the made-up grounds, worked out once for all tests; false when there is none.
func _is_painted() -> bool:
	if _found.is_empty():
		var output := []
		if OS.execute(_python(), PackedStringArray(["-c", "import landlab"]), output, true) != 0:
			pending("there is no virtual environment with Landlab: " + _python())
			return false
		output.clear()
		var code := OS.execute(_python(), PackedStringArray(["-B", "-c", MAKE, ProjectSettings.globalize_path("res://tools/worldgen"), _scratch("")]), output, true)
		var line: String = "".join(output).strip_edges().split("\n")[-1]
		if code != 0 or not line.begins_with("FOUND "):
			fail_test("".join(output))
			return false
		_found = JSON.parse_string(line.trim_prefix("FOUND "))
	return true


## Fails unless there is clearly more of [param what] at [param one] than at [param other].
func _more(what: String, one: String, other: String, places: Dictionary, by: float) -> void:
	assert_gt(places[one][what] - places[other][what], by, "%s: %.2f %s, %.2f %s" % [what, places[one][what], one, places[other][what], other])


func test_wet_and_dry_ground_differ_on_the_same_slope_and_biome() -> void:
	if not _is_painted():
		return
	var here: Dictionary = _found.wet
	_more("damp", "wet", "dry", here, 0.5)
	_more("plains", "dry", "wet", here, 0.05)
	_more("grassland", "wet", "dry", here, 0.05)
	assert_gt(here.dry.grassland, 0.4, "it still is grassland")


func test_ridges_are_dry_and_bare_and_soil_gathers_in_hollows() -> void:
	if not _is_painted():
		return
	var here: Dictionary = _found.shape
	_more("damp", "hollow", "ridge", here, 0.5)
	_more("loose", "hollow", "ridge", here, 0.7)
	_more("stones", "ridge", "hollow", here, 0.2)
	_more("grassland", "hollow", "ridge", here, 0.25)
	for id: String in ["plains", "earth"]:
		_more(id, "ridge", "hollow", here, 0.05)


func test_scree_lies_at_the_foot_of_a_cliff_and_stones_farther_out() -> void:
	if not _is_painted():
		return
	var here: Dictionary = _found.cliff
	_more("scree", "foot", "away", here, 0.5)
	assert_lt(here.away.scree + here.top.scree, 0.02, "none far from it, and none above it")
	_more("stones", "farther", "away", here, 0.2)
	_more("stones", "foot", "farther", here, 0.1)


func test_the_shaded_side_is_damp_and_keeps_its_snow() -> void:
	if not _is_painted():
		return
	_more("snow", "north", "south", _found.facing, 0.3)
	_more("damp", "north", "south", _found.facing_low, 0.5)
	_more("plains", "south", "north", _found.facing_low, 0.1)


func test_meadow_heath_rock_and_snow_follow_each_other_gradually() -> void:
	if not _is_painted():
		return
	var here: Dictionary = _found.rises
	var most := {}
	for band: String in here:
		for id: String in ["grassland", "heath", "rock", "snow"]:
			if here[band][id] > most.get(id, [0.0])[0]:
				most[id] = [here[band][id], band.to_int()]
	assert_eq(most.size(), 4, "all four are there: %s" % most)
	assert_lt(most.grassland[1], most.heath[1])
	assert_lt(most.heath[1], most.snow[1])
	assert_gt(here["110"].grassland, 0.4, "a meadow at the bottom")
	assert_gt(here["490"].snow, 0.7, "snow at the top")
	# On three bands of 20 m or more there is some of it, but not everywhere.
	for id: String in ["grassland", "snow"]:
		var both := here.keys().filter(func(band: String) -> bool: return here[band][id] > 0.05 and here[band][id] < 0.95)
		assert_gt(both.size(), 2, "%s begins and ends gradually: %s" % [id, here.keys().map(func(band: String) -> float: return snappedf(here[band][id], 0.01))])


func test_leaves_lie_deep_in_a_wood_and_thin_at_its_edge() -> void:
	if not _is_painted():
		return
	var here: Dictionary = _found.wood
	_more("loose", "deep", "edge", here, 0.4)
	_more("leaf_wood", "deep", "edge", here, 0.2)
	_more("leaf_wood", "edge", "open", here, 0.15)
	_more("grassland", "edge", "deep", here, 0.1)


## A road and a goblin track from a meadow into the desert (#397). A trail has no ground of its own there.
func test_a_road_is_of_dry_sand_in_the_desert_and_as_ever_elsewhere() -> void:
	if not _is_painted():
		return
	var here: Dictionary = _found.dry_roads
	for one: Array in [["earth", "road", "desert_road"], ["track", "track", "desert_track"]]:
		var grass: Dictionary = here[one[0] + "_grass"]
		var desert: Dictionary = here[one[0] + "_desert"]
		assert_almost_eq(grass[one[1]], 0.5, 0.01, "%s in a meadow, half of what is painted there" % one[1])
		assert_eq(grass[one[2]], 0.0)
		assert_almost_eq(desert[one[2]], 0.5, 0.01, "%s in the desert" % one[2])
		assert_eq(desert[one[1]], 0.0)
	assert_almost_eq(here.trail_desert.trail, 0.5, 0.01)


func test_what_is_painted_depends_on_the_place_only() -> void:
	if not _is_painted():
		return
	assert_eq(_found.parts, ["same", "same", "same"])


func test_a_setting_for_a_ground_that_is_not_there_is_refused() -> void:
	if not _is_painted():
		return
	assert_string_contains(_found.wrong, "the cause wet has an unknown tar")


func test_the_preview_draws_every_cause() -> void:
	if not _is_painted():
		return
	var output := []
	var tool := ProjectSettings.globalize_path(PREVIEW)
	assert_eq(OS.execute("python3", PackedStringArray(["-B", tool, "--world", _scratch("cliff"), "--jobs", "2"]), output, true), 0, "".join(output))
	for id: String in ["wet", "hollow", "ridge", "cliff_foot", "north", "south", "high", "deep_wood", "damp", "loose", "stones", "paint"]:
		assert_true(FileAccess.file_exists(_scratch("cliff/causes/%s.jpg" % id)), id)
	var foot := Image.load_from_file(_scratch("cliff/causes/cliff_foot.jpg"))
	assert_eq(foot.get_size(), Vector2i(128, 128), "8 m a pixel")
	assert_gt(foot.get_pixel(62, 64).r, 0.8, "white at the foot of the cliff")
	assert_lt(foot.get_pixel(20, 64).r, 0.1, "black away from it")
	output.clear()
	assert_eq(OS.execute("python3", PackedStringArray(["-B", tool, "--world", _scratch("cliff"), "--at", "0,0", "--metres", "200"]), output, true), 0, "".join(output))
	assert_true(FileAccess.file_exists(_scratch("cliff/causes/at_0_0.jpg")), "one place")
	assert_eq(OS.execute("python3", PackedStringArray(["-B", tool, "--world", _scratch("nothing")]), output, true), 2, "without a ground")
