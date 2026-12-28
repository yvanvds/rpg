extends GutTest
## The small lakes (#443; docs/design/world-building.md, "The small lakes"): tools/worldgen/small_lakes.py presses three into the finished ground of a small island, as build_ground.py
## does by a small_lakes.json beside the layout: one on a brook, one without any, and the water of a village. tools/worldgen/check_ground.py finds what is wrong with them, and the other tools
## and the game know them by tools/worldgen/small_lakes.py. It never uses the continent: that is output, which is checked by hand (#269). It needs the virtual environment
## of test_worldgen_ground.gd; without it (CI has none) its tests are pending.

const TOOLS := "res://tools/worldgen/"
const SMALL := "res://tests/fixtures/worldgen/layout.json"
const SCRATCH := "user://test_worldgen_lakes/"
const LAKES := {
	"kinds": {
		"pond": {"depth": 1.6, "round": {"reach": [8, 20], "favours": {"grassland": 20.0}}},
		"black_pool": {"dark": 1.0, "depth": 1.2, "trees": {"alder": 1}, "each": 1.0},
	},
	"by_hand": [
		{"id": "on_brook", "name": "The Mill Pond", "about": "For the test.", "kind": "pond", "line": [[-978, -184, 7], [-998, -196, 10], [-1016, -202, 7]]},
		{"id": "still", "name": "The Still Pool", "about": "For the test.", "kind": "black_pool", "line": [[1078, 196, 9], [1096, 206, 13], [1118, 200, 10], [1130, 184, 7]],
			"islets": [[1100, 206, 4]]},
		{"id": "well", "name": "The Well", "about": "For the test.", "kind": "pond", "in": "village", "line": [[-232, 166, 6], [-222, 172, 8], [-212, 168, 5]]},
	],
}
## Where the village has its water, by its layout, and how many metres round that.
const WELL := [-222, 169, 22]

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


## Builds the island twice, once for all tests: without the lakes, in "before", and with them, in "island"; returns whether that worked.
func _island() -> bool:
	if OS.execute(_venv().path_join("bin/python"), PackedStringArray(["-c", "import landlab"])) != 0:
		pending("there is no virtual environment with Landlab in " + _venv())
		return false
	if _built.is_empty():
		var layout := JSON.parse_string(FileAccess.get_file_as_string(SMALL)) as Dictionary
		layout.seed = int(layout.seed)
		layout.settlements = [_settlement("bigton", "city", [450, -120], 110), _settlement("village", "town", [-200, 150], 60)]
		layout.settlements[1].water = WELL
		_write("layout.json", layout)
		_write("caves.json", {"caves": []})
		var args := ["--spec", _scratch("layout.json"), "--out", _scratch("island"), "--tile", "1024", "--jobs", "4"]
		_built = _run("build_ground.py", args)
		if _built[0] == 0:
			assert_eq(OS.execute("cp", PackedStringArray(["-r", _scratch("island"), _scratch("before")])), 0)
			_write("small_lakes.json", LAKES)
			_built = _run("build_ground.py", args)
	assert_eq(_built[0], 0, _built[1])
	return _built[0] == 0


func _check(world := "island") -> String:
	var result := _run("check_ground.py", ["--world", _scratch(world), "--caves", _scratch("caves.json")])
	assert_false(result[1].contains("Traceback"), result[1])
	return result[1]


func test_the_lakes_lie_in_the_ground_and_the_check_finds_nothing() -> void:
	if not _island():
		return
	assert_false(_built[1].contains("careful: small_lakes.json"), _built[1])
	var lakes: Array = _json("island/ground/water.json").small_lakes
	assert_eq(lakes.map(func(lake: Dictionary) -> String: return lake.id), ["on_brook", "still", "well"])
	assert_eq(_json("before/ground/water.json").small_lakes, [], "without that file there are none")
	var found := _check()
	assert_string_contains(found, "3 small lakes, of ")
	assert_string_contains(found, "PASSED")
	assert_string_contains(_check("before"), "the settlement \"village\": it has \"water\" in the layout, and no small lake there")


## Or a brook would have a gap on the maps where a lake is; build_world.py draws them too, by what build_ground.py has made.
func test_the_maps_show_them() -> void:
	if not _island():
		return
	var size: float = JSON.parse_string(FileAccess.get_file_as_string(_scratch("layout.json"))).size
	var colour_at := func(world: String) -> Color:
		var picture := Image.load_from_file(_scratch(world + "/relief.png"))
		return picture.get_pixelv(Vector2i((Vector2(-998, -196) + Vector2.ONE * size / 2.0) * picture.get_width() / size))
	var brook := Color8(44, 92, 140)
	assert_ne(colour_at.call("before"), brook)
	assert_eq(colour_at.call("island"), brook, "as the brook that runs through it")
	DirAccess.remove_absolute(_scratch("island/relief.png"))
	var again := _run("build_world.py", ["--spec", _scratch("layout.json"), "--out", _scratch("island")])
	assert_eq(again[0], 0, again[1])
	assert_eq(colour_at.call("island"), brook, "by build_world.py alone")


## The ground a good way from the lakes, the rivers and the roads; and what the forests grow by, which has no small lake in it.
func test_nothing_else_changes() -> void:
	if not _island():
		return
	for file: String in ["roads.npy", "roads.json"]:
		assert_eq(FileAccess.get_file_as_bytes(_scratch("island/ground/" + file)), FileAccess.get_file_as_bytes(_scratch("before/ground/" + file)), file)
	assert_eq(_json("island/ground/water.json").rivers, _json("before/ground/water.json").rivers, "the rivers")
	var found: Array = _told("""
import climbs, grids, os, small_lakes, tempfile, tiles
one, other = sys.argv[2:]
grid = grids.Grid(-2048.0, -2048.0, 2.0, 2049)
read = lambda world: tiles.Tiles.built(world + '/ground')[0].read(grid)
before, now = read(one), read(other)
rows, columns = np.nonzero(np.abs(now - before) > 0.001)
inside, _ = small_lakes.Built(other + '/ground').at(columns * 2.0 - 2048.0, rows * 2.0 - 2048.0, 200.0)
with tempfile.TemporaryDirectory() as folder:
    was = climbs.as_it_was(other, folder)
    kept = bool((read(was) == before).all())
    brooks = bool(np.array_equal(np.load(was + '/ground/streams.npy'), np.load(one + '/ground/streams.npy')))
    none = len(small_lakes.Built(was + '/ground').lakes)
print(json.dumps([len(rows), float(inside.min()), kept, brooks, none]))
""", [_scratch("before"), _scratch("island")])
	assert_gt(found[0], 100.0, "places of the ground")
	assert_gt(found[1], -60.0, "it ends beside the lakes")
	assert_eq(found.slice(2), [true, true, 0.0], "the forests grow on the ground and by the brooks without them")


## The brook comes down into its pond, its water is that of the pond there, and it goes on from it; none touches the others.
func test_a_brook_runs_in_and_out() -> void:
	if not _island():
		return
	var found: Array = _told("""
import ribbons, small_lakes
folder = sys.argv[2] + '/ground'
facts = json.load(open(folder + '/water.json'))
built = small_lakes.Built(folder)
brooks = ribbons.read(folder, facts)
known = {brook['id']: brook for brook in facts['streams']}
into = [(name, line) for name, into, line in brooks if into == 'on_brook']
out = [(name, line) for name, _, line in brooks if known[name].get('begins_in') == 'on_brook']
level = built.lakes[0]['level']
inside = lambda at: float(built.at(at[None, 0], at[None, 1])[0][0])
print(json.dumps([len(into), len(out), inside(into[0][1][-1, :2]), inside(out[0][1][0, :2]), float(into[0][1][-1, 2] - level), float(out[0][1][0, 2] - level), float(np.diff(out[0][1][:, 2]).max()),
                  sum(known[name].get('begins_in', '') in ('still', 'well') or into in ('still', 'well') for name, into, _ in brooks)]))
""", [_scratch("island")])
	assert_eq(found.slice(0, 2), [1.0, 1.0], "one comes in, one goes out")
	assert_gt(found[2], 0.0, "it ends in the lake")
	assert_gt(found[3], 0.0, "the other begins in it")
	assert_almost_eq(float(found[4]), 0.0, 0.05, "at its level")
	assert_almost_eq(float(found[5]), 0.0, 0.05, "at its level")
	assert_lt(found[6], 0.001, "and never runs uphill")
	assert_eq(found[7], 0.0, "of the others")


## No bowl: what is a circle is named, and so is what stands in a road, a fixed point, a cave or a settlement, and a hole in the shore.
func test_the_check_names_what_is_wrong() -> void:
	if not _island():
		return
	var found: Array = _told("""
import grids, small_lakes
grid = grids.Grid(-60.0, -60.0, 2.0, 61)
x, z = grid.places()
round_ = 20.0 - np.hypot(x, z)
long = 12.0 - np.hypot(np.maximum(np.abs(x) - 24.0, 0.0), z + 6.0 * np.sin(x / 12.0))
ground = lambda inside: np.where(inside > 0.0, 9.85, 10.0) - 0.3 * inside
hole = np.where((np.abs(x) < 4) & (z > 0), 8.0, ground(long))
bump = np.where(np.hypot(x, z) < 4, 11.0, ground(long))
two = np.maximum(long, 8.0 - np.hypot(x, z - 45.0))
print(json.dumps([small_lakes.faults(inside, 9.9, on, grid, []) for inside, on in ((long, ground(long)), (round_, ground(round_)), (long, hole), (long, bump), (two, ground(two)))]))
""")
	assert_eq(found[0], [], "a long one with bends")
	var wrong := ["it is a circle", "its shore is", "its bed comes", "it is in 2 pieces"]
	for i in wrong.size():
		assert_string_contains(" ".join(found[i + 1]), wrong[i])
	_write("caves.json", {"caves": [{"id": "den", "mouth": [1096, 206]}]})
	var said := _check()
	_write("caves.json", {"caves": []})
	assert_string_contains(said, "the small lake \"still\": it lies at the cave \"den\"")
	assert_string_contains(said, "FAILED")


## The sea is drawn wherever the ground is lower, so its foam would shine through a lagoon; and a lake in a hollow is as deep as that, but not at its edge.
func test_a_bed_stays_above_the_sea_and_goes_down_from_the_shore() -> void:
	if not _island():
		return
	var found: Array = _told("""
import grids, small_lakes
settings = small_lakes.read_settings(sys.argv[2])
settings['by_hand'] = [{**small_lakes.LAKE, 'id': 'lagoon', 'kind': 'pond', 'line': [[-20, 0, 9], [0, 8, 12], [22, 4, 9]]}]
told = []
for low in (0.9, 30.0):
    grid = grids.Grid(-120.0, -120.0, 2.0, 121)
    x, z = grid.places()
    ground = np.asarray(low - 6.0 * np.exp(-(x * x + z * z) / 300.0) * (low > 1), np.float32)
    pressed = small_lakes.SmallLakes(7, [], [], [], settings, grid, ground)
    lake = pressed.lakes[0]
    inside, bed = lake.inside, ground[lake.part]
    told.append([float(bed[inside > 0].min()), float((lake.level - bed[inside > 0]).max()), float((lake.level - bed)[(inside > 0) & (inside < 0.5)].max()), pressed.problems])
print(json.dumps(told))
""", [_scratch("small_lakes.json")])
	assert_gt(found[0][0], 0.1, "above the sea, metres")
	assert_gt(found[0][1], 0.4, "and still water that one wades in")
	assert_almost_eq(float(found[1][0]), 24.0, 0.1, "a hollow stays as deep as it was")
	assert_lt(found[1][2], 0.6, "but not at its very edge")
	assert_eq(found.map(func(one: Array) -> Array: return one[3]), [[], []])


func test_the_tools_know_the_lakes_kinds() -> void:
	if not _island():
		return
	var found: Array = _told("""
import grids, small_lakes
built = small_lakes.Built(sys.argv[2] + '/ground')
grid = grids.Grid(-280.0, 110.0, 2.0, 61)
green = built.on(grid, 7)
inside, which = built.at(*grid.places())
name = small_lakes.ROUND + 'pond'
print(json.dumps([list(built.as_causes()), float(green[name][inside > -5].min()), float(green[name][inside < -32].max()),
                  [built.look_of(lake) for lake in built.lakes], float(built.level_at(np.array([-222.0, 0.0]), np.array([170.0, 0.0]))[0] - built.lakes[2]['level'])]))
""", [_scratch("island")])
	assert_eq(found[0], ["round_pond"], "only a kind that does something to the ground is a cause")
	assert_gt(found[1], 0.9, "by the shore")
	assert_eq(found[2], 0.0, "and no farther than it says")
	assert_eq(found[3], [0.0, -1.0, 0.0], "a black pool is told from the others")
	assert_almost_eq(float(found[4]), 0.0, 0.001)


func test_wrong_settings_are_named() -> void:
	if not _island():
		return
	var script := "import sys; sys.path.insert(0, sys.argv[1]); import small_lakes\n" \
			+ "try:\n    small_lakes.read_settings(sys.argv[2])\nexcept small_lakes.SettingsError as error:\n    print(error)"
	var cases := {
		"it must have \"kinds\" and \"by_hand\"": func(settings: Dictionary) -> void: settings.erase("kinds"),
		"the kind pond can't have shape": func(settings: Dictionary) -> void: settings.kinds.pond.shape = 1,
		"the lake still needs line": func(settings: Dictionary) -> void: settings.by_hand[1].erase("line"),
		"the lake well is there twice": func(settings: Dictionary) -> void: settings.by_hand[0].id = "well",
		"the lake still is of an unknown kind, puddle": func(settings: Dictionary) -> void: settings.by_hand[1].kind = "puddle",
		"\"line\" and \"islets\" are lists of points": func(settings: Dictionary) -> void: settings.by_hand[1].line = [[0, 0]],
	}
	for problem: String in cases:
		var settings := LAKES.duplicate(true)
		cases[problem].call(settings)
		_write("wrong.json", settings)
		var result := _run(script, [ProjectSettings.globalize_path(TOOLS), _scratch("wrong.json")])
		assert_string_contains(result[1], problem)
