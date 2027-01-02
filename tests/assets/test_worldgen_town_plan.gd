extends "res://tests/assets/worldgen_trees_test.gd"
## A town that is laid out (#497; docs/design/towns.md, "How a town is laid out"): tools/worldgen/build_towns.py lays its streets, plots and common land on the ground that is there, and says what would stand in
## what; the ground is painted by it, and build_fields.py leaves its land alone. On the kilometre that worldgen_trees_test.gd makes, with a plot of its own, never on the continent.

const PlotEdges := preload("res://tools/plots/plot_edges.gd")
const TOWNS := "res://tools/worldgen/build_towns.py"
const FIELDS := "res://tools/worldgen/build_fields.py"
## Prints of the world argv[2] how much is the town's and how high its grass may be at the places argv[3], and how much of it is sown.
const ASK := """
import json, os, sys
sys.path.insert(0, sys.argv[1])
import numpy as np, farmland, grids, tiles, towns
folder, at = sys.argv[2], np.array(json.loads(sys.argv[3]), float)
_, facts = tiles.Tiles.built(os.path.join(folder, 'ground'))
built = towns.Built(folder, facts['input'])
grid = grids.Grid(-400.0, -100.0, 2.0, 351)
kept = built.kept_at(grid)
about = built.towns[0][0]['grass']
high = np.fromfile(os.path.join(folder, 'towns/hamlet_grass.bin'), np.uint8).reshape(about['count'], -1)
columns, rows = np.floor((at - (about['x'], about['z'])) / about['cell']).astype(int).T
print(json.dumps({'streets': [surface for surface, _ in built.streets()], 'kept': [float(kept[int(round((z + 100) / 2)), int(round((x + 400) / 2))]) for x, z in at], 'grass': [int(high[r, c]) for r, c in zip(rows, columns)]}))
"""
## Prints how much higher the ground is made for the town at the places argv[3].
const DUG := """
import json, os, sys
sys.path.insert(0, sys.argv[1])
import farmland, grids, tiles, towns
folder = sys.argv[2]
built = towns.Built(folder, tiles.Tiles.built(os.path.join(folder, 'ground'))[1]['input'])
grid = grids.Grid(-400.0, -100.0, 2.0, 351)
print(json.dumps({'dug': [float(farmland.at_places(grid, built.dug_at(grid), *[__import__('numpy').array([float(v)]) for v in at])[0]) for at in json.loads(sys.argv[3])]}))
"""
## Prints how much of the town's land is sown, and how much is sown at all.
const SOWN := """
import json, os, sys
sys.path.insert(0, sys.argv[1])
import numpy as np, farmland, town_plan, towns
folder = sys.argv[2]
fields = farmland.Built(folder, json.load(open(os.path.join(folder, 'ground/ground.json')))['input'])
plan = town_plan.Plan('hamlet', json.load(open(sys.argv[3])), towns.Place, sys.argv[4])
x, z = np.meshgrid(np.arange(-320.0, 80.0), np.arange(20.0, 420.0))
sown = fields.sown(x, z)
print(json.dumps({'sown': int(sown.sum()), 'in_town': int((sown & plan.land(x, z, np.zeros(x.shape))).sum())}))
"""

## Prints which kinds of edge one steps over, and how many pieces of fence stand along the outline argv[4] of a yard: nearer to it than the fence of a field would be, and how many there are in all.
const FENCED := """
import json, os, sys
sys.path.insert(0, sys.argv[1])
import numpy as np, farmland, town_plan
built = json.load(open(os.path.join(sys.argv[2], 'fields/hamlet.json')))
line = np.array(json.loads(sys.argv[3]), float)
away = [farmland._away_from(np.vstack([line, line[:1]]), (one['at'][0], one['at'][2])) for one in built['things'] if one['kind'] == 'hurdle']
print(json.dumps({'low': sorted(town_plan.LOW), 'near': sum(one < 8.0 for one in away), 'all': len(away), 'joined': min(away, default=99.0), 'fields': built['fields']}))
"""

## Prints of each place of argv[3] whether a house there is one of a settlement at 0, 0 of 50 m, without a plan and with one that has a street to the east; and what towns that aren't there keep free.
const WHOSE := """
import json, sys
sys.path.insert(0, sys.argv[1])
import town_plan, towns
plan = town_plan.Plan('hamlet', {'streets': [{'id': 'lane', 'line': [[0, 0], [70, 8], [140, -6]], 'width': 3.0, 'surface': 'earth'}]}, towns.Place)
here = {'at': [0, 0], 'radius': 50}
print(json.dumps({'of': [[towns.is_of({'at': at}, here, one) for one in (None, plan)] for at in json.loads(sys.argv[3])], 'free': town_plan.kept_free(sys.argv[2] + '/no_towns')}))
"""


func before_all() -> void:
	swells = 1.0
	super()


## A lane that goes by a house, and one from it to a green with a tree; and a ditch that lies farther out than all of those.
func _hamlet() -> Dictionary:
	var at := Vector2(HAMLET.x, HAMLET.y)
	var to := func(x: float, z: float) -> Array: return [at.x + x, at.y + z]
	return {
		"streets": [{"id": "the_lane", "line": [to.call(-44, 22), to.call(-14, 26), to.call(12, 21), to.call(42, 27)], "width": 3.0, "surface": "earth"},
				{"id": "to_the_green", "line": [to.call(12, 21), to.call(17, 6), to.call(25, -6)], "width": 1.4, "surface": "trail"}],
		"greens": [{"id": "green", "around": [to.call(18, -8), to.call(34, -6), to.call(38, -20), to.call(24, -26), to.call(16, -18)]}],
		"ditches": [{"id": "the_drain", "line": [to.call(84, -24), to.call(88, -8), to.call(85, 8)], "wide": 7.0, "deep": 0.8}],
		"plots": [{"id": "fair", "plot": "show", "at": to.call(-60, -4), "faces": 180}],
		"places": [{"id": "hamlet_green", "name": "The green", "at": to.call(27, -10), "looks": 300}],
		"houses": [{"house": "hobday", "at": to.call(-8, 0), "faces": 187}],
		"things": [{"thing": "stump", "at": to.call(30, -12)}],
		"paths": [{"of": "mud", "line": [to.call(34.5, -7), to.call(33, -14), to.call(35.5, -20)], "wide": 2.0, "much": 0.9, "ruts": 1.36}],
		"trees": [{"tree": "apple", "at": to.call(24, -18), "size": 0.8, "turn": 40}],
	}


func _plot() -> Dictionary:
	return {
		"household": "hobday", "town": "hamlet",
		"edge": [{"kind": "rails", "closed": true, "line": [[0.6, 15.0], [11.8, 13.6], [14.0, 1.0], [12.6, -12.4], [-3.0, -14.6], [-14.0, -11.0], [-13.0, 9.2]], "gates": [{"at": [0.6, 15.0], "kind": "gap", "wide": 1.6}]}],
		"paths": [{"of": "worn", "line": [[0.6, 15.4], [0.2, 10.0], [1.0, 6.0]], "wide": 0.9, "much": 0.9}],
		"stands": {"gate": [0.6, 16.4], "door": [1.0, 6.6]},
	}


## A place of the town that has no house (#498).
func _show() -> Dictionary:
	return {
		"household": "show", "town": "hamlet", "house": "none",
		"edge": [{"kind": "rails", "closed": true, "line": [[6.0, -5.5], [6.8, 4.6], [-5.2, 6.3], [-6.4, -4.4]], "gates": [{"at": [6.4, -0.5], "kind": "gap", "wide": 1.6}]}],
		"stands": {"gate": [7.6, -0.4], "middle": [0.4, 0.8]},
	}


func _build_town(about: Dictionary) -> Array:
	OS.execute("rm", PackedStringArray(["-rf", _scratch("towns"), _scratch("plots")]))
	DirAccess.make_dir_recursive_absolute(_scratch("towns"))
	DirAccess.make_dir_recursive_absolute(_scratch("plots"))
	_write("towns/hamlet.json", about)
	_write("plots/hobday.json", _plot())
	_write("plots/show.json", _show())
	return _run(TOWNS, ["--plots", _scratch("plots"), "--godot", OS.get_executable_path()])


func _run(tool: String, more: Array) -> Array:
	var output := []
	var code := OS.execute("python3", PackedStringArray(["-B", ProjectSettings.globalize_path(tool), "--world", _scratch("world"), "--layout", _scratch("layout.json"), "--towns", _scratch("towns"),
			"--forests", _scratch("forests.json")] + more), output, true)
	return [code, "".join(output)]


func _ask(code: String, more: Array) -> Dictionary:
	var output := []
	assert_eq(OS.execute(_python(), PackedStringArray(["-B", "-c", code, ProjectSettings.globalize_path("res://tools/worldgen"), _scratch("world")] + more), output, true), 0, "".join(output))
	return JSON.parse_string(output[0].strip_edges().split("\n")[-1])


func test_a_town_is_laid_on_the_ground_that_is_there() -> void:
	if not _has_world():
		return
	_write("forests.json", {"kinds": {}})
	var built := _build_town(_hamlet())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	assert_string_contains(built[1], "build the regions and the meadows again")
	var folder := _scratch("world/towns")
	var town: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("hamlet.json")))
	assert_eq(town.places[0].id, "hamlet_green")
	var names: Array = town.plots.map(func(plot: Dictionary) -> String: return plot.name)
	assert_has(names, "hobday_plot")
	assert_gt(names.size(), 1, "and there is common land")
	for name_: String in names:
		assert_true(FileAccess.file_exists(folder.path_join(name_ + ".scn")), name_)
	var green := Vector2(HAMLET.x + 27, HAMLET.y - 12)
	var lane := Vector2(HAMLET.x + 41, HAMLET.y + 26.7)
	var far := Vector2(HAMLET.x + 100, HAMLET.y - 60)
	var found := _ask(ASK, [JSON.stringify([[green.x, green.y], [lane.x, lane.y]])])
	assert_eq(found.streets, ["earth", "trail"], "the ground is painted by its streets")
	assert_eq(found.kept[0], 1.0, "the green is the town's")
	assert_between(float(found.grass[0]), 100.0, 230.0, "and kept short")
	assert_lt(float(found.grass[1]), 120.0, "in the lane it is trodden")
	assert_lt(float(_ask(ASK, [JSON.stringify([[HAMLET.x + 33.7, HAMLET.y - 14.2]])]).grass[0]), float(found.grass[0]) * 0.6, "and where a wheel goes over the green")
	assert_eq(_ask(ASK, [JSON.stringify([[green.x, green.y], [lane.x, lane.y]])]).kept.size(), 2)

	var middle := Vector2(HAMLET.x + 87.5, HAMLET.y - 8)
	var dug: Array = _ask(DUG, [JSON.stringify([[middle.x, middle.y], [middle.x + 6, middle.y], [middle.x, middle.y + 22]])]).dug
	assert_between(float(dug[0]), -1.05, -0.5, "the ditch")
	assert_eq([dug[1], dug[2]], [0.0, 0.0], "beside it and past its end the ground is as it was")

	# What the game reads.
	var towns: Towns = autofree(Towns.open(_scratch("world")))
	assert_eq(towns.plots.size(), names.size())
	var gate: Vector3 = towns.plot_of("hobday").stands.gate
	var before := towns.before(towns.houses[0])
	assert_almost_eq(before[0], Vector2(gate.x, gate.z), Vector2.ONE * 0.01, "who comes stands before the gate")
	assert_gt(before[1].dot(Vector2(towns.houses[0].position.x, towns.houses[0].position.z) - before[0]), 0.0, "and looks at the house")
	var fair := towns.plot_of("fair")
	assert_eq([fair.house, fair.town, fair.stands.size()], ["", "hamlet", 2], "a plot without a house stands there too")
	assert_almost_eq(Vector2(fair.stands.gate.x, fair.stands.gate.z), Vector2(HAMLET.x - 60 + 7.6, HAMLET.y - 4 - 0.4), Vector2.ONE * 0.05, "turned to 180 its x goes east and its z south")
	assert_almost_eq(towns.grass_at(green.x, green.y), found.grass[0] / 255.0, 0.01)
	assert_eq(towns.grass_at(far.x, far.y), 1.0, "outside it grows as ever")

	var files: Array = ["towns.json", "hamlet.json", "hamlet_grass.bin", "hamlet_kept.bin"].map(func(file: String) -> String: return folder.path_join(file))
	var once: Array = files.map(FileAccess.get_md5)
	var again := _run(TOWNS, ["--plots", _scratch("plots"), "--godot", OS.get_executable_path()])
	assert_eq(again[0], 0, again[1])
	assert_string_contains(again[1], "nothing else has to be built again")
	assert_eq(files.map(FileAccess.get_md5), once, "the same again")

	# The fields come up to the town, and not in it.
	var fields: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Farmland.PATH))
	fields.towns = {"hamlet": {"seed": 3, "core": [40, 60], "reach": 180, "grows": {"wheat": 0.5, "clover": 0.5}, "paths": [], "things": {}}}
	_write("fields.json", fields)
	var laid := _run(FIELDS, ["--fields", _scratch("fields.json"), "--plots", _scratch("plots")])
	assert_eq(laid[0], 0, laid[1])
	if laid[0] == 0:
		var sown := _ask(SOWN, [_scratch("towns/hamlet.json"), _scratch("plots")])
		assert_gt(sown.sown, 5000.0)
		assert_eq(sown.in_town, 0.0, "nothing is sown on the land of the town")
		again = _run(TOWNS, ["--plots", _scratch("plots"), "--godot", OS.get_executable_path()])
		assert_eq(again[0], 0, "and it fits between them: %s" % again[1])
	OS.execute("rm", PackedStringArray(["-rf", _scratch("world/fields")]))


## The land of a settlement is a circle, and a town isn't (#505): where its streets go its houses can stand.
func test_a_house_is_of_the_town_whose_street_it_is_on() -> void:
	if not _has_world():
		return
	DirAccess.make_dir_recursive_absolute(_scratch("world"))
	var found := _ask(WHOSE, [JSON.stringify([[-30, 20], [-60, 0], [-70, 0], [130, 40], [130, 80]])])
	assert_eq(found.of, [[true, true], [false, true], [false, false], [false, true], [false, false]])
	assert_eq(found.free, [], "without towns nothing is kept free")


## One fence between a yard and a field, and not two (#547): that of the field goes over to the rails that are round the yard. Round a yard without any it goes on, and the fields are the same.
func test_a_yard_and_a_field_have_one_fence_between_them() -> void:
	if not _has_world():
		return
	_write("forests.json", {"kinds": {}})
	for folder: String in ["towns", "plots"]:
		OS.execute("rm", PackedStringArray(["-rf", _scratch(folder)]))
		DirAccess.make_dir_recursive_absolute(_scratch(folder))
	var town := _hamlet()
	town.plots = []
	_write("towns/hamlet.json", town)
	var fields: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Farmland.PATH))
	fields.towns = {"hamlet": {"seed": 3, "core": [40, 60], "reach": 180, "grows": {"wheat": 0.5, "clover": 0.5}, "edges": {"town": {"fence": 1.0}}, "paths": [], "things": {}}}
	_write("fields.json", fields)
	var plot := _plot()
	var outline: Array = plot.edge[0].line
	var turn := PI - deg_to_rad(town.houses[0].faces)
	var there: Array = outline.map(func(at: Array) -> Array: return [town.houses[0].at[0] + at[0] * cos(turn) + at[1] * sin(turn), town.houses[0].at[1] + at[1] * cos(turn) - at[0] * sin(turn)])
	var found := []
	for is_fenced: bool in [true, false]:
		if not is_fenced:
			plot.erase("edge")
			plot["land"] = {"around": outline}
		_write("plots/hobday.json", plot)
		var laid := _run(FIELDS, ["--fields", _scratch("fields.json"), "--plots", _scratch("plots")])
		assert_eq(laid[0], 0, laid[1])
		if laid[0] != 0:
			return
		found.append(_ask(FENCED, [JSON.stringify(there)]))
	OS.execute("rm", PackedStringArray(["-rf", _scratch("world/fields")]))
	assert_gt(int(found[1].near), 5, "the yard lies by a field")
	assert_lt(int(found[0].near), found[1].near / 2.0, "of which the fence stops")
	assert_gt(int(found[0].all), 5, "and goes on elsewhere")
	assert_lt(float(found[0].joined), 1.6, "after it went over to the rails")
	assert_eq(found[0].fields, found[1].fields, "the land of a yard is as large without a fence")
	var low := PlotEdges.KINDS.keys().filter(func(kind: String) -> bool: return not PlotEdges.KINDS[kind].stops)
	low.sort()
	assert_eq(found[0].low, low)


func test_what_is_in_something_else_is_said() -> void:
	if not _has_world():
		return
	_write("forests.json", {"kinds": {}})
	var at := Vector2(HAMLET.x, HAMLET.y)
	for wrong: Array in [
		[func(town: Dictionary) -> void: town.streets[0].line[1] = [at.x - 14, at.y + 9], ["streets", "that of hobday"]],
		[func(town: Dictionary) -> void: town.trees[0].at = [at.x + 12, at.y + 21], ["apple", "street"]],
		[func(town: Dictionary) -> void: town.streets[0].surface = "gold", ["the_lane", "earth"]],
		[func(town: Dictionary) -> void: town.streets[1].id = "the_lane", ["twice"]],
		[func(town: Dictionary) -> void: town.greens[0].around = [[1, 2]], ["green", "at least 3"]],
		[func(town: Dictionary) -> void: town.moat = [], ["moat"]],
		[func(town: Dictionary) -> void: town.ditches[0].deep = 3.0, ["the_drain", "0.1 to 1.2 deep"]],
		[func(town: Dictionary) -> void: town.ditches[0].line = [[at.x - 20, at.y + 24], [at.x - 2, at.y + 24]], ["a ditch", "streets"]],
		[func(town: Dictionary) -> void: town.ditches[0].line = [[at.x - 10, at.y - 2], [at.x - 4, at.y + 2]], ["the house hobday", "a ditch"]],
		[func(town: Dictionary) -> void: town.plots[0].at = [at.x - 14, at.y + 24], ["streets", "that of fair"]],
		[func(town: Dictionary) -> void: town.plots[0].id = "hobday", ["hobday", "a house too"]],
		[func(town: Dictionary) -> void: town.plots[0].plot = "nowhere", ["no plot nowhere"]],
	]:
		var town := _hamlet()
		wrong[0].call(town)
		var built := _build_town(town)
		assert_eq(built[0], 2, str(wrong[1]))
		for part: String in wrong[1]:
			assert_string_contains(built[1], part)
		assert_false(built[1].contains("Traceback"), built[1])


## Land is kept free for what is to come, so nothing may lie on it; but what it was kept for says so, and then it may (#506).
func test_a_plot_lies_on_the_free_land_that_it_names() -> void:
	if not _has_world():
		return
	_write("forests.json", {"kinds": {}})
	var town := _hamlet()
	var at: Array = town.plots[0].at
	town.free = [{"id": "headland", "around": [[at[0] - 12, at[1] - 11], [at[0] + 13, at[1] - 10], [at[0] + 11, at[1] + 12], [at[0] - 13, at[1] + 10]]}]
	assert_string_contains(_build_town(town)[1], "the land of headland and that of fair")
	town.plots[0].on = "meadow"
	assert_string_contains(_build_town(town)[1], "\"on\" is the id of a piece of \"free\" land")
	town.plots[0].on = "headland"
	var built := _build_town(town)
	assert_eq(built[0], 0, built[1])


## Who lives on free land (#570) says so as a plot does, and then may be farther out than the land of the settlement goes.
func test_a_house_stands_on_the_free_land_that_it_names() -> void:
	if not _has_world():
		return
	_write("forests.json", {"kinds": {}})
	var town := _hamlet()
	var at: Array = town.houses[0].at
	town.free = [{"id": "headland", "around": [[at[0] - 21, at[1] - 22], [at[0] + 22, at[1] - 20], [at[0] + 20, at[1] + 18], [at[0] - 22, at[1] + 19]]}]
	assert_string_contains(_build_town(town)[1], "the land of headland and that of hobday")
	town.houses[0].on = "meadow"
	assert_string_contains(_build_town(town)[1], "\"on\" is the id of a piece of \"free\" land")
	town.houses[0].on = "headland"
	var built := _build_town(town)
	assert_eq(built[0], 0, built[1])


## Washing that hangs over a lane (#570) takes only the land of its two posts, and of a pond in a brook only this side is the plot's.
func test_washing_hangs_over_a_lane_and_half_a_pond_is_the_brooks() -> void:
	if not _has_world():
		return
	# How far from the middle of the thing its land goes: to the sides, to the back and to the front.
	var code := """import json, sys; sys.path.insert(0, sys.argv[1]); import town_plan
import numpy as np
parts = list(town_plan._shapes('things', json.loads(sys.argv[3].replace(chr(39), chr(34)))))
line = np.concatenate([part[0] for part in parts])
print(json.dumps({'parts': len(parts), 'round': max(part[1] for part in parts), 'x': float(np.abs(line[:, 0]).max()), 'back': float(line[:, 1].min()), 'front': float(line[:, 1].max())}))"""
	var of := func(thing: Dictionary) -> Dictionary: return _ask(code, [JSON.stringify(thing).replace('"', "'")])
	var low: Dictionary = of.call({"thing": "washing", "at": [0, 0], "how": {"long": 7.0}})
	assert_gt(low.round, 3.0)
	var high: Dictionary = of.call({"thing": "washing", "at": [0, 0], "how": {"long": 7.0, "high": 3.4}})
	assert_eq([int(high.parts), high.x], [2, 3.5])
	assert_lt(high.round, 0.5)
	var pond: Dictionary = of.call({"thing": "pond", "at": [0, 0], "how": {"wide": 5.0, "deep": 3.0, "brook": true}})
	assert_almost_eq(float(pond.back), 0.0, 0.01)
	assert_gt(pond.front, 1.4)


## Over a lake (#500) a house stands on its piles, and nothing is dug; the planks of the town are one piece, with what stands on them, and one is on them when one is over them.
func test_a_town_can_stand_over_a_lake() -> void:
	if not _has_world():
		return
	_write("forests.json", {"kinds": {}})
	var level := 101.6
	_lake(level)
	var at := Vector2(HAMLET.x, HAMLET.y)
	var town := _hamlet()
	town.erase("trees")
	town.houses[0].over = 0.5
	town.decks = [{"line": [[at.x - 6, at.y - 40], [at.x - 3, at.y - 33], [at.x - 6, at.y - 25]], "wide": [1.6, 1.9], "up": 0.02}]
	town.things = [{"thing": "stump", "at": [at.x + 30, at.y - 12]}, {"thing": "barrel", "at": [at.x - 3.2, at.y - 33]}, {"thing": "boat", "at": [at.x - 0.4, at.y - 32.5], "how": {"lies": "floats"}}]
	var built := _build_town(town)
	assert_eq(built[0], 0, built[1])
	if built[0] == 0:
		var folder := _scratch("world/towns")
		var made: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("hamlet.json")))
		assert_almost_eq(made.houses[0].at[1], level + 0.5, 0.01, "so high over the water")
		assert_false(FileAccess.file_exists(folder.path_join("hobday_foot.scn")), "it has piles, and no stones under it")
		var towns: Towns = autofree(Towns.open(_scratch("world")))
		var planks := towns.plots.filter(func(plot: TownPlot) -> bool: return not plot.decks.is_empty())
		assert_eq(planks.size(), 1)
		var terrain: Node3D = autofree(Node3D.new())
		var bridges := RootBridges.new()
		bridges.name = String(RootBridges.NAME)
		terrain.add_child(bridges)
		add_child(terrain)
		for i: int in planks[0].decks.size():
			var floor_ := Node3D.new()
			floor_.set_meta(RootBridges.FLOOR, planks[0].decks[i])
			floor_.set_meta(RootBridges.HALF, planks[0].halves[i])
			bridges.put(floor_, Transform3D.IDENTITY)
		assert_almost_eq(bridges.floor_at(Vector3(at.x - 3.0, level + 1.0, at.y - 33.0)), level + 0.57, 0.05, "the planks are the floor there")
		assert_true(is_nan(bridges.floor_at(Vector3(at.x - 3.0, level - 0.6, at.y - 33.0))), "but not for who swims under them")
		assert_true(is_nan(bridges.floor_at(Vector3(at.x + 1.0, level + 1.0, at.y - 33.0))))
	town.houses[0].erase("over")
	assert_string_contains(_build_town(town)[1], "would stand in the lake")
	town.houses[0].over = 9
	assert_string_contains(_build_town(town)[1], "0.2 to 4")
	town.houses[0].over = 0.5
	_lake(NAN)
	assert_string_contains(_build_town(town)[1], "no lake")


## Water everywhere at that [param level], or nowhere.
func _lake(level: float) -> void:
	var output := []
	var make := "import sys, numpy as np; np.save(sys.argv[1], np.full((64, 64), float(sys.argv[2]), np.float32))"
	assert_eq(OS.execute(_python(), PackedStringArray(["-c", make, _scratch("world/water_level.npy"), str(level)]), output, true), 0, "".join(output))
