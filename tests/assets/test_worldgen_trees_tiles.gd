extends "res://tests/assets/worldgen_trees_test.gd"
## Building only a few tiles of the trees again (#483; docs/design/world-building.md, "A few tiles at a time"), as tools/worldgen/build_trees.py --only does it. See worldgen_trees_test.gd.

## In this world a tile is half of it: so the wood grows in small pieces, and with a tile only what is near it. Without that these tests would not see what a border between two tiles does.
const RUN := """
import sys
sys.path.insert(0, sys.argv.pop(1))
import build_trees
build_trees.PIECE, build_trees.ROUND_TILE = 64, 256.0
sys.exit(build_trees.main())
"""
const FILES: Array[String] = ["trees.bin", "fallen.bin", "canopy.bin", "glades.bin", "parts.bin", "raw/trees.raw", "raw/fallen.bin", "raw/choices.json"]


func before_all() -> void:
	super()
	# How something lies on ground that is quite flat goes by what is left of the rounding.
	swells = 0.8


## All that a forest can have: glades, dead wood, a gradual edge, hollow, rare and magical trees, and some with a name.
func _wood() -> Dictionary:
	var forests := _with_glades()
	for kind: String in ["oak_hollow", "rowan", "gatetree", "dewlight", "emberroot"]:
		forests.kinds[kind] = {"crown": 3.0, "free": 1.5, "size": [0.95, 1.1]}
	var wood: Dictionary = forests.forests.wood
	wood["edge"] = {"inside": 40.0, "outside": 40.0, "strays": 90.0}
	wood["hollow"] = {"apart": 45, "becomes": {"oak_tall": ["oak_hollow"]}}
	wood["rare"] = {"rowans": {"kinds": {"rowan": 1.0}, "groups": 16, "apart": 60, "count": [1, 3], "within": 12}}
	wood["magical"] = {
		"gatetrees": {"kinds": {"gatetree": 1.0}, "groups": 5, "apart": 60, "over_ways": [1.5, 9.0],
				"stones": {"kinds": {"boulder_e": 1.0}, "size": [0.5, 0.9], "step": [2.0, 3.0], "off": [1.7, 2.2], "run": [12, 7]}},
		"dewlights": {"kinds": {"dewlight": 1.0}, "groups": 8, "apart": 50, "count": [2, 4], "within": 9},
	}
	wood["named"] = [{"id": "old_tom", "name": "Old Tom", "why": "To test it.", "kind": "emberroot", "at": [-200, 60], "size": 1.2}]
	wood.parts.wood["hollow"] = {"each": 45, "kinds": {"oak_hollow": 1.0}}
	wood.parts.wood["fallen"] = {"uprooted": 8, "rocks": 12, "old_logs": 12, "stones": 10, "boughs": 0.1}
	return forests


func _grow(forests: Dictionary, only: Array[String] = [], world := "world") -> Array:
	_write("forests.json", forests)
	var args := (["-B", "-c", RUN, ProjectSettings.globalize_path("res://tools/worldgen"), "--world", _scratch(world), "--layout", _scratch("layout.json"), "--caves", _scratch("caves.json"),
			"--forests", _scratch("forests.json"), "--jobs", "4", "--godot", OS.get_executable_path()] as Array[String]) + with_only(only)
	var output := []
	var code := OS.execute(_python(), PackedStringArray(args), output, true)
	return [code, "".join(output)]


func _files() -> Dictionary[String, String]:
	var found: Dictionary[String, String] = {}
	for file in FILES:
		found[file] = FileAccess.get_md5(_scratch("world/trees/" + file))
	return found


func _in_tile() -> Array[Dictionary]:
	var field := _trees()
	return in_tile_or_not(field, field.fallen)


func test_a_tile_is_as_in_a_build_of_all_and_the_others_stay() -> void:
	if not _has_world():
		return
	var built := _grow(_wood())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var whole := _files()
	var before := _in_tile()
	for there in before:
		assert_gt(there.size(), 500)
	for kind: String in ["oak_hollow", "rowan", "dewlight"]:
		for there in before:
			assert_gt(there.keys().filter(func(one: String) -> bool: return one.begins_with(kind)).size(), 0, "some %s in the tile and some elsewhere" % kind)
	var facts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_scratch("world/trees/trees.json")))

	# Fewer young trees, and that only in one tile.
	var changed := _wood()
	changed.forests.wood.layers[1].share = 0.1
	built = _grow(changed, ["x1z0"])
	assert_eq(built[0], 0, built[1])
	var after := _in_tile()
	assert_true(after[1] == before[1], "the other tiles stay as they are")
	assert_lt(after[0].size(), 0.95 * before[0].size())
	assert_gt(after[0].size(), 0.3 * before[0].size())
	assert_eq(_files()["raw/choices.json"], whole["raw/choices.json"], "a tile changes nothing of what was chosen for all of the wood")

	# As it was: over the whole length of its borders it fits what stands in the others.
	built = _grow(_wood(), ["x1z0"])
	assert_eq(built[0], 0, built[1])
	assert_eq(_files(), whole)
	var now: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_scratch("world/trees/trees.json")))
	assert_eq(now.since.map(func(one: Dictionary) -> Array: return one.tiles), [["x1z0"], ["x1z0"]], "it says which tiles were built since all of it was")
	now.erase("since")
	assert_true(now == facts, "and what trees.json says is as it was: the hollow trees, those with a name")
	built = _grow(_wood(), ["x0z1", "x1z1"])
	assert_eq(built[0], 0, built[1])
	assert_eq(_files(), whole, "so it is with more at once")

	# What was chosen for the whole wood by other settings a tile has to choose for itself.
	changed = _wood()
	changed.forests.wood.magical.dewlights.groups = 20
	built = _grow(changed, ["x1z0"])
	assert_eq(built[0], 0, built[1])
	assert_string_contains(built[1], "chose for themselves")
	after = _in_tile()
	assert_true(after[1] == before[1])
	var dewlights := func(there: Dictionary) -> int: return there.keys().filter(func(one: String) -> bool: return one.begins_with("dewlight")).size()
	assert_gt(dewlights.call(after[0]), dewlights.call(before[0]), "more of them in all, so more in the tile too")


func test_what_a_tile_cannot_do_is_said() -> void:
	if not _has_world():
		return
	assert_true(_make("bare", WOOD_X))
	var changed := _wood()
	changed.forests.wood.parts["dark"] = {"share": 0.5, "layers": {"old": {}}}
	for wrong: Array in [[_wood(), "x1z0", "bare", "run build_trees.py without it first"], [_wood(), "x9z1", "bare", "there is no such tile; they are x0z0 to x1z1"]]:
		var built := _grow(wrong[0], [wrong[1]], wrong[2])
		assert_eq(built[0], 2, built[1])
		assert_string_contains(built[1], wrong[3])
	assert_false(DirAccess.dir_exists_absolute(_scratch("bare/trees")))
	if not FileAccess.file_exists(_scratch("world/trees/trees.json")):
		assert_eq(_grow(_wood())[0], 0)
	var before := _files()
	var parts := FileAccess.get_md5(_scratch("world/parts/wood.npy"))
	var built := _grow(changed, ["x1z0"])
	assert_eq(built[0], 2, built[1])
	assert_string_contains(built[1], "other parts or kinds of glades")
	assert_eq(_files(), before, "and nothing changed")
	assert_eq(FileAccess.get_md5(_scratch("world/parts/wood.npy")), parts)
