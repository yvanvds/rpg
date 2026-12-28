extends GutTest
## The ways up into the mountains (#441; docs/design/world-building.md, "The passes and the summits"): tools/worldgen/climbs.py cuts a pass
## and a way to a summit into the finished ground of a small island, as build_ground.py does by a climbs.json beside the layout, tools/worldgen/flats.py
## presses level places into it, and tools/worldgen/check_ground.py finds what is wrong with them. It never uses the
## continent: that is output, which is checked by hand (#269). It needs the virtual environment
## of test_worldgen_ground.gd; without it (CI has none) its tests are pending.

const TOOLS := "res://tools/worldgen/"
const SMALL := "res://tests/fixtures/worldgen/layout.json"
const SCRATCH := "user://test_worldgen_climbs/"
const COLUMNS := 4
## A pass over the ridge of the island, from the road between its two towns to the meadows behind it, and from its saddle a way to a summit.
const CLIMBS := {
	"flats": [
		{"id": "saddle", "line": [[-275, -570, 236, 21], [-285, -608, 236, 21]], "up": 1.5, "down": 0.8, "rolls": 1.0, "ragged": 0.3, "hollows": [[-268, -596, 8, 1.2]]},
		{"id": "top", "line": [[-372, -606, 256, 12]], "up": 1.3, "down": 0.9, "rolls": 0.5, "ragged": 0.3},
	],
	"paths": [
		{"id": "over", "name": "The Way Over", "through": [[-104, -316], [-282, -590], [-330, -1000]]},
		{"id": "up", "name": "The Way Up", "through": [[-290, -596], [-372, -606]]},
	],
	"places": [{"id": "saddle", "name": "The Saddle", "kind": "pass", "at": [-282, -590], "look": 180}],
}

static var _built := []


func before_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", _scratch("")]))
	DirAccess.make_dir_recursive_absolute(_scratch(""))


func after_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", _scratch("")]))


func _scratch(path: String) -> String:
	return ProjectSettings.globalize_path(SCRATCH).path_join(path)


func _venv() -> String:
	var venv := OS.get_environment("RPG_WORLDGEN_VENV")
	return venv if not venv.is_empty() else OS.get_environment("HOME").path_join(".cache/rpg-worldgen/ground")


## Runs one of the tools, or lines of Python with what they need: [exit code, combined output].
func _run(program: String, args: Array) -> Array:
	# -B: no __pycache__ in the project.
	var argv := PackedStringArray(["-B"] + ([ProjectSettings.globalize_path(TOOLS + program)] if program.ends_with(".py") else ["-c", program]))
	for item: String in args:
		argv.append(item)
	var output := []
	var code := OS.execute(_venv().path_join("bin/python"), argv, output, true)
	return [code, "".join(output)]


## What the last line of some Python says, as JSON. It has no double quotes in it, for they get lost on the way.
func _told(program: String, args := []) -> Variant:
	var result := _run("import sys, json; sys.path.insert(0, sys.argv[1]); import numpy as np\n" + program, [ProjectSettings.globalize_path(TOOLS)] + args)
	assert_eq(result[0], 0, result[1])
	return JSON.parse_string(result[1].strip_edges().split("\n")[-1]) if result[0] == 0 else null


func _json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(_scratch(path)))


func _write(path: String, value: Variant) -> void:
	var file := FileAccess.open(_scratch(path), FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()


func _settlement(id: String, kind: String, at: Array, radius: float) -> Dictionary:
	return {"id": id, "name": id.capitalize(), "kind": kind, "at": at, "radius": radius, "people": ["human"], "others": [], "why": "For the test."}


## Builds the island twice, once for all tests: without the ways up, in "before", and with them, in "island"; returns whether that worked.
func _island() -> bool:
	if OS.execute(_venv().path_join("bin/python"), PackedStringArray(["-c", "import landlab"])) != 0:
		pending("there is no virtual environment with Landlab in " + _venv())
		return false
	if _built.is_empty():
		var layout := JSON.parse_string(FileAccess.get_file_as_string(SMALL)) as Dictionary
		layout.seed = int(layout.seed)
		layout.settlements = [_settlement("bigton", "city", [450, -120], 110), _settlement("village", "town", [-200, 150], 60)]
		_write("layout.json", layout)
		var args := ["--spec", _scratch("layout.json"), "--out", _scratch("island"), "--tile", "1024", "--jobs", "4"]
		_built = _run("build_ground.py", args)
		if _built[0] == 0:
			assert_eq(OS.execute("cp", PackedStringArray(["-r", _scratch("island"), _scratch("before")])), 0)
			_write("climbs.json", CLIMBS)
			_built = _run("build_ground.py", args)
	assert_eq(_built[0], 0, _built[1])
	return _built[0] == 0


func _ways(world := "island") -> Array:
	return _json(world + "/ground/roads.json").roads.filter(func(road: Dictionary) -> bool: return road.surface == "mountain_path")


func test_a_climbs_json_beside_the_layout_makes_paths_that_the_roads_know() -> void:
	if not _island():
		return
	assert_eq(_ways("before"), [], "without that file there are none")
	var ways := _ways()
	assert_eq(ways.map(func(road: Dictionary) -> String: return road.id), ["over", "over", "up"], "the way up leaves the pass, which goes on as another stretch")
	assert_eq(ways[0].name, "The Way Over")
	assert_eq(ways[0].to, ways[1].from, "at a fork")
	assert_eq(ways[2].from, ways[0].to)
	var roads: Array = _json("island/ground/roads.json").roads
	assert_true(roads.any(func(road: Dictionary) -> bool: return road.surface != "mountain_path" and road.to == ways[0].from), "it begins at the road, which has a fork there")
	assert_eq(_json("island/ground/roads.json").flats.map(func(flat: Dictionary) -> String: return flat.id), ["saddle", "top"])


## Compares the two islands: the ground far from the ways, the water, and the roads that were there.
func test_nothing_else_changes() -> void:
	if not _island():
		return
	assert_eq(FileAccess.get_file_as_bytes(_scratch("island/ground/streams.npy")), FileAccess.get_file_as_bytes(_scratch("before/ground/streams.npy")), "the brooks")
	assert_eq(FileAccess.get_file_as_string(_scratch("island/ground/water.json")), FileAccess.get_file_as_string(_scratch("before/ground/water.json")), "the rivers and the lakes")
	var found: Array = _told("""
import grids, roads, tiles, json
from scipy.spatial import cKDTree
one, other = sys.argv[2:]
grid = grids.Grid(-2048.0, -2048.0, 2.0, 2049)
moved = np.abs(tiles.Tiles.built(one + '/ground')[0].read(grid) - tiles.Tiles.built(other + '/ground')[0].read(grid))
ways = [line for road, line in roads.read(other + '/ground') if road['surface'] == 'mountain_path']
kept = [line for road, line in roads.read(other + '/ground') if road['surface'] != 'mountain_path']
flats = [point for flat in json.load(open(other + '/ground/roads.json'))['flats'] for point in flat['line']]
rows, columns = np.nonzero(moved > 0.001)
at = np.column_stack([columns, rows]) * 2.0 - 2048.0
away = np.minimum(cKDTree(np.concatenate(ways)[:, :2]).query(at)[0], cKDTree(np.array(flats)[:, :2]).query(at)[0])
before = np.concatenate([line for _, line in roads.read(one + '/ground')])
print(json.dumps([float(moved.max()), float(away.max()), float(cKDTree(np.concatenate(kept)[:, :3]).query(before[:, :3])[0].max())]))
""", [_scratch("before"), _scratch("island")])
	assert_gt(found[0], 1.0, "metres of ground")
	assert_lt(found[1], 160.0, "it ends beside the ways and the flats")
	assert_lt(found[2], 0.01, "the roads are where they were, and as high")


func test_the_check_walks_them_and_finds_what_is_wrong() -> void:
	if not _island():
		return
	var said := func() -> String:
		var result := _run("check_ground.py", ["--world", _scratch("island")])
		assert_false(result[1].contains("Traceback"), result[1])
		return result[1]
	var found: String = said.call()
	assert_string_contains(found, "PASSED")
	assert_false(found.contains("check_ground.py: way up"), "each can be walked: " + found)
	assert_false(found.contains("check_ground.py: flat"), "each flat is reached: " + found)
	assert_string_contains(found, "Way up \"over\": ")
	assert_string_contains(found, "Flat \"saddle\": level over ")
	# A wall across the pass, and a flat on a peak that no path goes to.
	_told("""
import glob, roads
with open(sys.argv[2] + '/ground/roads.json') as f:
    facts = json.load(f)
facts['flats'].append({'id': 'lost', 'line': [[890, -540, 270, 15]]})
with open(sys.argv[2] + '/ground/roads.json', 'w') as f:
    json.dump(facts, f)
ways = np.concatenate([line for road, line in roads.read(sys.argv[2] + '/ground') if road['id'] == 'over'])
at = ways[len(ways) * 2 // 3, :2]
for name in glob.glob(sys.argv[2] + '/ground/height_x*.npy'):
    column, row = (int(part) for part in name.split('height_x')[-1][:-4].split('z'))
    height = np.load(name)
    x, z = np.meshgrid(np.arange(len(height)) * 2.0 - 2048.0 + column * 1024.0, np.arange(len(height)) * 2.0 - 2048.0 + row * 1024.0)
    height[np.hypot(x - at[0], z - at[1]) < 8.0] += 12.0
    np.save(name, height)
print(1)
""", [_scratch("island")])
	found = said.call()
	assert_string_contains(found, "way up \"over\": it is steeper than 30 degrees at ")
	assert_string_contains(found, "flat \"lost\": one doesn't come there from a path")


## On a slope, with a brook beside it: a flat is level with a bowl in it, ends within its reach, and leaves the brook alone.
func test_a_flat_is_level_and_ends() -> void:
	if not _island():
		return
	var found: Array = _told("""
import flats, grids
class World: layout, seed = {'settlements': []}, 3
grid = grids.Grid(-400.0, -400.0, 2.0, 401)
x, z = grid.places()
slope = (200.0 + 0.6 * x).astype(np.float32)
ground = slope.copy()
brook = np.column_stack([np.full(400, 34.0), np.arange(-400.0, 400.0, 2.0), np.full(400, 2.0)])
flat = {'id': 'one', 'line': [[0, 0, 200, 30]], 'up': 1.5, 'down': 0.8, 'rolls': 0.5, 'ragged': 0.2, 'hollows': [[-8, 0, 12, 2.0]]}
assert not list(flats.problems(flat)) and list(flats.problems(dict(flat, hollows=[[1, 2, 3]]))) and list(flats.problems({'id': 'two'}))
flats.Flats(World, [(brook, 3.0)], [], grid, ground).press(flat)
moved, away = np.abs(ground - slope), np.hypot(x, z)
steep = np.degrees(np.arctan(np.hypot(*np.gradient(ground, 2.0))))
print(json.dumps([float(moved[away > 30.0 * 1.4 + flats.FADES[1]].max()), float(moved[np.abs(x - 34.0) < 4.0].max()), float(np.median(steep[away < 20.0])),
                  float(ground[200, 196] - ground[190:211, 206:211].mean()), float(np.degrees(np.arctan(0.6)))]))
""")
	assert_eq(found[0], 0.0, "farther than it reaches")
	assert_eq(found[1], 0.0, "by the brook")
	assert_lt(found[2], 15.0, "level, on a slope of %.0f degrees" % found[4])
	assert_lt(found[3], -1.0, "the bowl")


## Through a brook that comes down a slope of 35 degrees and lies 2 m deep in its bed, but for one step of it.
func test_a_path_wades_through_a_torrent_where_that_falls_least() -> void:
	if not _island():
		return
	var found: Variant = _told("""
from types import SimpleNamespace
import climbs, grids, streams
z = np.arange(-60.0, 60.0, streams.STEP)
fall = np.where((z > 9) & (z < 18), 0.0, 0.7)
brook = np.column_stack([0 * z, z, 300 - np.cumsum(fall) * streams.STEP, 0 * z + 1.2, 0 * z + 0.2])
ways = climbs.Climbs.__new__(climbs.Climbs)
ways.brooks = [brook]
ways.water = SimpleNamespace(crossed_by=lambda line: [(60.0, brook[40], np.array([0.0, 1.0]), 0)])
x = np.arange(-60.0, 61.0, 2.0)
line = ways._to_steps(np.column_stack([x, 0 * x, 0 * x + 300, 0 * x + 2.2]))
crossed = float(line[30, 1])
at = np.abs(z - crossed).argmin()
ford = SimpleNamespace(over='brook', name=0, x=0.0, z=float(z[at]), level=float(brook[at, 2]), depth=0.2)
grid = grids.Grid(-40.0, -40.0, 2.0, 41)
wide, long = grid.places()
level = np.interp(long, z, brook[:, 2])
ground = level + np.where(np.abs(wide) < 2.5, -2.0, 0.5)
before = ground.copy()
ways._fill_beds(SimpleNamespace(line=line, crossings=[ford]), ground, grid)
under = level[:, 20] - ground[:, 20]
near = np.abs(long[:, 20] - crossed)
print(json.dumps([crossed, float(np.abs(line[[0, -1], 1]).max()), float(under[near < 1.0].max()), float(np.abs(ground - before)[near > 8.0].max()), float((before - ground).max())]))
""")
	if found == null:
		return
	assert_between(found[0], 9.0, 18.0, "on the step, not at 0")
	assert_lt(found[1], 0.01, "its ends stay")
	assert_lt(found[2], 0.45, "the bed under it is no deeper than the water")
	assert_eq(found[3], 0.0, "the rest of the bed stays")
	assert_eq(found[4], 0.0, "it only fills")


func test_wrong_settings_are_named() -> void:
	if not _island():
		return
	var script := "import sys; sys.path.insert(0, sys.argv[1]); import climbs\n" \
			+ "try:\n    climbs.read_settings(sys.argv[2])\nexcept climbs.SettingsError as error:\n    print(error)"
	var cases := {
		"it must have flats, paths and places": func(settings: Dictionary) -> void: settings.erase("places"),
		"flats: \"saddle\" must have": func(settings: Dictionary) -> void: settings.flats[0].erase("up"),
		"flats: \"saddle\": \"line\" is a list": func(settings: Dictionary) -> void: settings.flats[0].line[0] = [1, 2, 3],
		"flats: \"saddle\" is there twice": func(settings: Dictionary) -> void: settings.flats[1].id = "saddle",
		"paths: \"up\" must go through two points": func(settings: Dictionary) -> void: settings.paths[1].through = [[0, 0]],
		"places: \"saddle\": its kind must be one of": func(settings: Dictionary) -> void: settings.places[0].kind = "hill",
	}
	for problem: String in cases:
		var settings := CLIMBS.duplicate(true)
		cases[problem].call(settings)
		_write("wrong.json", settings)
		var result := _run(script, [ProjectSettings.globalize_path(TOOLS), _scratch("wrong.json")])
		assert_string_contains(result[1], problem)
