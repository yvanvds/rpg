extends GutTest
## The trees of the forests (#408; docs/design/world-building.md, "The trees"): tools/worldgen/build_trees.py gives the same
## trees each time, places none on a road, in water, in a settlement, at the mouth of a cave or on a steep wall, lays out the parts of a
## forest (#424) and goes by them, leaves its glades open (#423), lays dead wood and boulders where there is room (#400), has hollow trees of several shapes and a list of them (#426), puts rare trees among the others and plants a coppice in rows (#410), and says what is wrong with its settings. On a wood of a kilometre that this test makes, never on the continent. It needs the virtual
## environment of "The detailed ground"; without it (CI has none) its tests are pending.

const BUILD := "res://tools/worldgen/build_trees.py"
const SCRATCH := "user://test_worldgen_trees/"
const LAKE := Vector3(-340, 40, 60)  # x, z and how far it reaches
const LAKE_LEVEL := 97.0
const RIVER_Z := -330.0
const RIVER_BANKS := 6.0  # metres from its middle
const BROOK_Z := -200.0
const BROOK_WIDE := 1.6
const ROAD_Z := -80.0
const ROAD_WIDE := 3.8
## Up to here there is wood, and grassland beyond it.
const WOOD_X := 330.0
## From the first to the second x the ground goes up by 50 m.
const WALL := Vector2(180, 205)
const HAMLET := Vector3(-120, 220, 55)
const TOWN: Array[Vector2] = [Vector2(20, 120), Vector2(120, 140), Vector2(90, 260), Vector2(10, 230)]
const MOUTH := Vector2(-300, 330)
## The part of the wood that is placed by hand: x, z and how far it reaches. It is smaller than a piece of the others may be.
const HEART := Vector3(-60, 20, 75)
## The glade that is placed by hand: x, z and its size.
const HAND := Vector3(-420, -140, 15)
## Makes the world in the folder argv[2], by the places in the file argv[3]: a lake, a river, a brook and a road through a wood, and a steep wall in it.
const MAKE := """
import json, os, sys
sys.path.insert(0, sys.argv[1])
import numpy as np, courses, streams, tiles
folder, at = sys.argv[2], json.load(open(sys.argv[3]))
SIZE, BIOMES = 1024.0, ['sea', 'lake', 'grassland', 'plains', 'heath', 'forest', 'desert', 'rock', 'snow', 'marsh']
os.makedirs(os.path.join(folder, 'ground'))
def height(x, z):
    lake = np.clip((at['lake'][2] - np.hypot(x - at['lake'][0], z - at['lake'][1])) / 20, 0, 1)
    return 100 - 6 * lake + 50 * np.clip((x - at['wall'][0]) / (at['wall'][1] - at['wall'][0]), 0, 1)
x, z = np.meshgrid(*[np.arange(64) * 16.0 - 504.0] * 2)
lake = height(x, z) < at['lake_level']
np.save(os.path.join(folder, 'biome.npy'), np.where(lake, 1, np.where(x < at['wood_x'], 5, 2)).astype(np.uint8))
np.save(os.path.join(folder, 'feature.npy'), np.where(lake, 7, 0).astype(np.uint32))
def save(name, facts):
    with open(os.path.join(folder, name), 'w') as f:
        json.dump(facts, f)
save('map.json', {'size': SIZE, 'pixel': 16.0, 'seed': 7, 'sea_level': 0.0, 'rock_above': 2000.0, 'snow_above': 3000.0,
                  'biomes': BIOMES, 'rivers': [], 'features': {'7': 'mere'}})
along = np.arange(-540.0, 541.0, 2.0)
def line(*values):
    return np.column_stack([along, *(np.full(len(along), value) for value in values)])
save('ground/water.json', {'river_columns': [*courses.COLUMNS, 'bank'], 'lakes': [{'id': 'mere', 'level': at['lake_level']}],
                           'rivers': [{'id': 'river', 'points': line(at['river_z'], 99.0, 6.0, 0.8, at['river_banks']).tolist()}],
                           'streams': [{'id': 'brook', 'flows_into': 'sea', 'first': 0, 'count': len(along)}]})
np.save(os.path.join(folder, 'ground', 'streams.npy'), line(at['brook_z'], 99.8, at['brook_wide'], 0.2).astype(np.float32))
np.save(os.path.join(folder, 'ground', 'roads.npy'), line(at['road_z'], 100.0, at['road_wide']).astype(np.float32))
save('ground/roads.json', {'roads': [{'surface': 'earth', 'first': 0, 'count': len(along)}]})
ground = tiles.Tiles(os.path.join(folder, 'ground'), SIZE, 512.0, 2.0)
for tile in ground.names():
    x, z = ground.grid(tile).places()
    tiles.save(ground.height_path(tile), height(x, z).astype(np.float32))
    tiles.save(os.path.join(folder, 'ground', f'drained_{tile}.npy'), np.zeros(x.shape, np.float32))
    tiles.save(os.path.join(folder, 'ground', f'wetness_{tile}.npy'), np.zeros(x.shape, np.uint8))
save('ground/ground.json', {'size': SIZE, 'tile': 512.0, 'pixel': 2.0, 'sea_level': 0.0, 'input': 'made_up', 'tiles': {tile: 'made_up' for tile in ground.names()}})
"""

static var _is_made := false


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


func _write(name: String, facts: Dictionary) -> void:
	var file := FileAccess.open(_scratch(name), FileAccess.WRITE)
	# In its own order, which that of the kinds in the files follows.
	file.store_string(JSON.stringify(facts, "", false))
	file.close()


## A forest of four kinds: tall oaks as its roof, birches that like its edge, and hazels.
func _forests() -> Dictionary:
	return {
		"grounds": {"leaf_wood": 1.0, "earth": 0.6, "grassland": 0.02},
		"steep": [30, 41],
		"kinds": {
			"oak_tall": {"crown": 6.0, "free": 1.6, "size": [0.9, 1.1]},
			"oak_young": {"crown": 1.8, "free": 0.9, "size": [0.75, 1.2]},
			"birch": {"crown": 3.8, "free": 1.0, "size": [0.8, 1.1], "likes": {"edge": 3.0}},
			"hazel": {"crown": 3.0, "free": 2.0, "size": [0.8, 1.1]},
			"oak_tall_ivy": {"crown": 6.0, "free": 1.6, "size": [0.9, 1.1]},
		},
		"forests": {"wood": {"palette": "elderwood", "seed": 5, "layers": [
			{"id": "old", "pitch": 4.0, "share": 0.9, "apart": 0.7, "kinds": {"oak_tall": 3.0, "birch": 0.3}, "stands": [60, 0.5]},
			{"id": "young", "pitch": 3.0, "share": 0.5, "apart": 0.8, "kin": 1.5, "kinds": {"oak_young": 1.0, "hazel": 1.0}, "more": {"light": 1.0}},
		]}},
	}


## Makes the world, once for all tests. Without the environment the test is pending.
func _has_world() -> bool:
	if _is_made:
		return true
	var output := []
	if OS.execute(_python(), PackedStringArray(["-c", "import landlab"]), output, true) != 0:
		pending("there is no virtual environment with Landlab: " + _python())
		return false
	_is_made = _make("world", WOOD_X)
	return _is_made


## Makes such a world in the folder [param name], with wood up to [param wood_x].
func _make(name: String, wood_x: float) -> bool:
	var output := []
	_write("places.json", {"lake": [LAKE.x, LAKE.y, LAKE.z], "lake_level": LAKE_LEVEL, "wall": [WALL.x, WALL.y], "wood_x": wood_x, "river_z": RIVER_Z,
			"river_banks": RIVER_BANKS, "brook_z": BROOK_Z, "brook_wide": BROOK_WIDE, "road_z": ROAD_Z, "road_wide": ROAD_WIDE})
	var code := OS.execute(_python(), PackedStringArray(["-B", "-c", MAKE, ProjectSettings.globalize_path("res://tools/worldgen"), _scratch(name), _scratch("places.json")]), output, true)
	assert_eq(code, 0, "".join(output))
	_write("layout.json", {
		"features": [{"id": "wood", "type": "forest", "outline": [[-500, -500], [400, -500], [400, 500], [-500, 500]]}],
		"settlements": [{"id": "hamlet", "at": [HAMLET.x, HAMLET.y], "radius": HAMLET.z},
				{"id": "town", "at": [60, 190], "outline": TOWN.map(func(corner: Vector2) -> Array: return [corner.x, corner.y])}],
	})
	_write("caves.json", {"caves": [{"id": "cave", "mouth": [MOUTH.x, MOUTH.y]}]})
	return code == 0


## Places the trees by [param forests]: [exit code, what it printed].
func _build(forests: Dictionary, jobs := 2, more: Array[String] = []) -> Array:
	_write("forests.json", forests)
	var output := []
	var code := OS.execute("python3", PackedStringArray(["-B", ProjectSettings.globalize_path(BUILD), "--world", _scratch("world"), "--layout", _scratch("layout.json"),
			"--caves", _scratch("caves.json"), "--forests", _scratch("forests.json"), "--jobs", str(jobs), "--godot", OS.get_executable_path()] + more), output, true)
	return [code, "".join(output)]


func _trees() -> TreeField:
	var field := TreeField.open(_scratch("world"))
	assert_not_null(field, "the game can read them")
	return autofree(field) if field != null else null


func _places(field: TreeField) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for tree in field.count():
		found.append(field.transform_of(tree).origin)
	return found


func _flat(place: Vector3) -> Vector2:
	return Vector2(place.x, place.z)


func test_the_same_seed_gives_the_same_trees_and_none_stands_in_the_way() -> void:
	if not _has_world():
		return
	var built := _build(_forests())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var once := FileAccess.get_file_as_bytes(_scratch("world/trees/trees.bin"))
	var field := _trees()
	var places := _places(field)
	assert_gt(places.size(), 4000, "a wood")
	_check_nothing_is_in_the_way(places)
	_check_they_stand_on_the_ground(field, places)
	_check_they_look_grown(field, places)

	assert_eq(_build(_forests(), 1)[0], 0)
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/trees/trees.bin")) == once, "the same trees again, however many parts at once")

	# A part of it has the trees that the whole has there.
	var part := _forests()
	part.forests.wood["only"] = [[-200, -300], [100, -300], [100, 0], [-200, 0]]
	assert_eq(_build(part)[0], 0)
	var some := _places(_trees())
	assert_between(some.size(), 1000, places.size() / 2)
	# Places are written to the centimetre, so not right at its edge.
	var inside := func(at: Vector3) -> bool: return at.x > -199 and at.x < 99 and at.z > -299 and at.z < -1
	var before := places.filter(inside)
	var now := some.filter(inside)
	before.sort()
	now.sort()
	assert_true(now == before, "the same ones as before, %d and %d" % [now.size(), before.size()])

	var other := _forests()
	other.forests.wood.seed = 6
	assert_eq(_build(other)[0], 0)
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/trees/trees.bin")) != once, "another seed gives others")


## None of the [param places] is where no tree may stand, and more than [param some] are near each of that.
func _check_nothing_is_in_the_way(places: Array[Vector3], some := 10) -> void:
	var town := PackedVector2Array(TOWN)
	# Name -> how far each place is from what must stay free, below 0 in it.
	var away := {
		"the road": func(at: Vector2) -> float: return absf(at.y - ROAD_Z) - ROAD_WIDE / 2.0,
		"the river": func(at: Vector2) -> float: return absf(at.y - RIVER_Z) - RIVER_BANKS,
		"the brook": func(at: Vector2) -> float: return absf(at.y - BROOK_Z) - BROOK_WIDE / 2.0,
		"the lake": func(at: Vector2) -> float: return at.distance_to(Vector2(LAKE.x, LAKE.y)) - LAKE.z + 10.0,
		"the hamlet": func(at: Vector2) -> float: return at.distance_to(Vector2(HAMLET.x, HAMLET.y)) - HAMLET.z,
		"the town": func(at: Vector2) -> float:
			var nearest := INF
			for i in TOWN.size():
				nearest = minf(nearest, at.distance_to(Geometry2D.get_closest_point_to_segment(at, TOWN[i], TOWN[(i + 1) % TOWN.size()])))
			return -nearest if Geometry2D.is_point_in_polygon(at, town) else nearest,
		"the mouth of the cave": func(at: Vector2) -> float: return at.distance_to(MOUTH) - 12.0,
		"the wall": func(at: Vector2) -> float: return maxf(WALL.x + 2.0 - at.x, at.x - WALL.y + 2.0),
	}
	for what: String in away:
		var nearest := INF
		var beside := 0
		for place in places:
			var far: float = away[what].call(_flat(place))
			nearest = minf(nearest, far)
			beside += int(far < 25.0)
		assert_gt(nearest, 0.5, "none stands in or on " + what)
		assert_gt(beside, some, "but there are some near " + what)


func _check_they_stand_on_the_ground(field: TreeField, places: Array[Vector3]) -> void:
	var highest := -INF
	var lowest := INF
	for place in places:
		# As in MAKE, away from the lake and the foot and the top of the wall, where the ground of 2 m is less sharp.
		if _flat(place).distance_to(Vector2(LAKE.x, LAKE.y)) > LAKE.z + 4.0 and (place.x < WALL.x - 4.0 or place.x > WALL.y + 4.0):
			var up := place.y - (100.0 if place.x < WALL.x else 150.0)
			highest = maxf(highest, up)
			lowest = minf(lowest, up)
	assert_between(highest, -0.05, 0.05, "none floats")
	assert_gt(lowest, -0.3, "and none is buried")


func _check_they_look_grown(field: TreeField, places: Array[Vector3]) -> void:
	var birches := Vector2i.ZERO
	var all := Vector2i.ZERO
	var tight := 0
	for tree in places.size():
		var kind := field.kind_of(tree)
		if places[tree].x > WOOD_X - 45.0:
			all.x += 1
			birches.x += int(kind == "birch")
		elif places[tree].x < WALL.x - 60.0:
			all.y += 1
			birches.y += int(kind == "birch")
		if tree % 20 == 0:
			tight += field.near(places[tree], 1.2).size() - 1
	assert_gt(all.x, 100)
	assert_gt(float(birches.x) / all.x, 1.5 * birches.y / all.y, "birches at the edge: %s of %s, edge and inside" % [birches, all])
	assert_eq(tight, 0, "one can walk between any two")


## Ivy (#409) makes another kind of a tree, and moves none.
func test_some_trees_have_ivy_where_they_stood_without() -> void:
	if not _has_world():
		return
	assert_eq(_build(_forests())[0], 0)
	var without := _trees()
	var before := _places(without)
	var forests := _forests()
	forests.forests.wood["ivy"] = {"on": {"oak_tall": "oak_tall_ivy"}, "share": 0.8, "groups": [60, 0.4, 0.05]}
	var built := _build(forests)
	assert_eq(built[0], 0, built[1])
	var field := _trees()
	var after := _places(field)
	var counts := {}
	for tree in field.count():
		counts[field.kind_of(tree)] = counts.get(field.kind_of(tree), 0) + 1
	before.sort()
	after.sort()
	assert_true(before == after, "all stand where they did")
	assert_gt(counts.get("oak_tall_ivy", 0), 50, "%s" % counts)
	assert_gt(counts.get("oak_tall", 0), 50, "but not all oaks have it")


## The wood in two parts that share it, and one placed by hand (#424).
func _in_parts() -> Dictionary:
	var forests := _forests()
	forests.forests.wood.layers.append({"id": "briars", "pitch": 1.5, "share": 0.95, "apart": 0.8, "kinds": {"bramble": 1.0}, "groups": [20, 0.0, 0.0]})
	forests.kinds["bramble"] = {"crown": 1.1, "free": 1.25, "size": [0.75, 1.2]}
	forests.forests.wood["parts"] = {
		"halls": {"share": 0.6, "likes": {"by_road": -2.0}, "layers": {"old": {"kinds": {"oak_tall": 1.0}}},
			"ground": {"favours": {"leaf_wood": 2.0, "grassland": -4.0}}},
		"thicket": {"share": 0.4, "layers": {"young": {"kinds": {"hazel": 1.0}}, "briars": {"groups": [1.0, 1.0]}},
			"ground": {"favours": {"grassland": 9.0}}, "bears": {"grassland": 1.0}},
		"heart": {"at": [[HEART.x, HEART.y, HEART.z]], "layers": {"old": {"larger": 1.4, "kinds": {"oak_tall": 1.0}}}},
	}
	return forests


func test_a_forest_has_parts_and_what_one_leaves_out_does_not_grow_in_it() -> void:
	if not _has_world():
		return
	var built := _build(_in_parts())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var read := func(file: String) -> PackedByteArray: return FileAccess.get_file_as_bytes(_scratch("world").path_join(file))
	var parts: PackedByteArray = read.call("trees/parts.bin")
	var trees: PackedByteArray = read.call("trees/trees.bin")
	assert_true(FileAccess.file_exists(_scratch("world/parts/wood.jpg")), "a map to look at")
	var field := _trees()
	assert_eq(field.parts.at(Vector3(HEART.x, 0, HEART.y)), "heart", "the one that was placed by hand")
	assert_eq(field.parts.at(Vector3(508, 0, 0)), "", "none far outside the wood")
	assert_eq(field.parts.forest_of(1), "wood")
	_check_the_parts_are_places(field)

	var of_part := {"halls": ["oak_tall"], "thicket": ["hazel", "bramble"], "heart": ["oak_tall"]}
	var found := {}
	var nearest := INF
	for tree in field.count():
		var stands := field.transform_of(tree)
		var part := _middle_of(field.parts, stands.origin)
		if part.is_empty():
			continue
		var kind := field.kind_of(tree)
		found.get_or_add(part, {})[kind] = found[part].get(kind, 0) + 1
		if part == "heart":
			assert_gt(stands.basis.get_scale().x, 1.2, "larger ones than elsewhere")
		elif kind == "bramble":
			for other in field.near(stands.origin, 2.6, "bramble"):
				if other != tree:
					var sizes := stands.basis.get_scale().x + field.transform_of(other).basis.get_scale().x
					nearest = minf(nearest, field.transform_of(other).origin.distance_to(stands.origin) - 1.25 * sizes)
	for part: String in of_part:
		var kinds: Array = found.get(part, {}).keys()
		kinds.sort()
		of_part[part].sort()
		assert_eq(kinds, of_part[part], "only what the %s names: %s" % [part, found.get(part)])
	assert_gt(found.thicket.bramble, 1000, "thick with brambles")
	assert_between(nearest, -0.1, 0.5, "but between any two one gets through")

	assert_eq(_build(_in_parts(), 1)[0], 0)
	assert_true(read.call("trees/parts.bin") == parts and read.call("trees/trees.bin") == trees, "the same seed gives the same parts and trees")
	_check_the_ground_goes_by_them()
	var other := _in_parts()
	other.forests.wood.seed = 6
	assert_eq(_build(other)[0], 0)
	assert_true(read.call("trees/parts.bin") != parts, "another seed gives others")
	OS.execute("rm", PackedStringArray(["-r", _scratch("world/trees")]))
	built = _build(_in_parts(), 2, ["--only-parts"])
	assert_eq(built[0], 0, built[1])
	assert_true(FileAccess.file_exists(_scratch("world/parts/parts.json")), "the parts alone")
	assert_false(DirAccess.dir_exists_absolute(_scratch("world/trees")))
	# For the other tests there are none.
	assert_eq(_build(_forests())[0], 0)
	assert_eq(_trees().parts.count(), 0)


## The id of the part at [param place], if it is the same all round it; or "".
func _middle_of(parts: ForestParts, place: Vector3) -> String:
	var part := parts.number_at(place.x, place.z)
	for i in 16:
		var at := place + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 16.0) * 15.0
		var nearer := place.lerp(at, 0.5)
		if parts.number_at(at.x, at.z) != part or parts.number_at(nearer.x, nearer.z) != part:
			return ""
	return parts.id_of(part)


## No confetti: each has about the share of the wood that it was given, in pieces that are places.
func _check_the_parts_are_places(field: TreeField) -> void:
	var counts := {}
	var changes := 0
	for z in range(-440, 441, 8):
		var last := -1
		for x in range(-440, 321, 8):
			var number := field.parts.number_at(x, z)
			var id := field.parts.id_of(number)
			counts[id] = counts.get(id, 0) + 1
			changes += int(number != last)
			last = number
	assert_between(counts.halls / float(counts.halls + counts.thicket), 0.5, 0.7, "%s" % counts)
	assert_lt(changes / 111.0, 6.0, "on a line of 760 m")


## What build_regions.py paints with the parts, and without them.
func _check_the_ground_goes_by_them() -> void:
	var output := []
	OS.execute(_python(), PackedStringArray(["-B", "-c", "\n".join(PackedStringArray([
		"import json, sys; sys.path.insert(0, sys.argv[1])",
		"import numpy as np, build_regions, grids, paint, tiles",
		"build_regions._tiles = tiles.Tiles.built(sys.argv[2] + '/ground')[0]",
		"found = {}",
		"for with_parts in (True, False):",
		"    painter = paint.Painter(sys.argv[2], with_parts=with_parts); parts = painter.parts or parts",
		"    grid = grids.Grid(-448.0, -448.0, 2.0, 300); x, z = grid.places()",
		"    control = painter.paint(grid, build_regions.ground_at(grid.grown(painter.margin)))[0]",
		"    for name in ('halls', 'thicket'):",
		"        here = parts.at('wood', x, z) == parts.number('wood', name)",
		"        found[f'{name} {with_parts}'] = float((control[here] >> np.uint32(27) == paint.NUMBER['grassland']).mean())",
		"print(json.dumps(found))"])), ProjectSettings.globalize_path("res://tools/worldgen"), _scratch("world")]), output, true)
	var grass: Variant = JSON.parse_string("".join(output).strip_edges())
	assert_true(grass is Dictionary, "".join(output))
	if grass is Dictionary:
		assert_gt(grass["thicket True"], 0.6, "%s" % grass)
		assert_lt(grass["halls True"], 0.02)
		assert_lt(grass["thicket False"], 0.5, "and without the parts it is as ever")


## The wood with glades: some with nothing in them, some with an oak in the middle, one by the brook and one placed by hand, and a layer that would
## stand everywhere.
func _with_glades() -> Dictionary:
	var forests := _forests()
	forests.kinds["bramble"] = {"crown": 1.1, "free": 1.25, "size": [0.75, 1.2]}
	forests.forests.wood.layers.append({"id": "briars", "pitch": 2.0, "share": 0.95, "apart": 0.8, "kinds": {"bramble": 1.0}})
	var grass := {"loose": -1.0, "favours": {"grassland": 9.0, "leaf_wood": -3.0, "earth": -3.0}}
	forests.forests.wood["glades"] = {"apart": 50, "rim": 12, "ways_in": [2, 20], "kinds": {
		"lawn": {"size": [12, 16], "at": [[HAND.x, HAND.y, HAND.z]], "ground": grass, "rim": {"young": {"share": 2.0, "kinds": {"birch": 1.0}}}},
		"oak_lawn": {"size": [18, 22], "middle": {"oak_tall": 1.0}, "larger": 1.3, "ground": grass},
		"brookside": {"size": [12, 14], "long": 1.8, "by_brook": true, "ground": grass},
	}}
	forests.forests.wood["parts"] = {"wood": {"share": 1.0, "layers": {"old": {}, "young": {}, "briars": {}}, "glades": {"lawn": 9, "oak_lawn": 7, "brookside": 4}}}
	return forests


func test_in_a_glade_no_tree_stands_but_one_that_is_meant_to() -> void:
	if not _has_world():
		return
	var built := _build(_with_glades())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var read := func(file: String) -> PackedByteArray: return FileAccess.get_file_as_bytes(_scratch("world").path_join(file))
	var once := [read.call("trees/trees.bin"), read.call("trees/glades.bin"), read.call("parts/glades.json")]
	var field := _trees()
	var glades := field.parts.glades
	var counts := {}
	var meant := {}
	for glade in glades:
		counts[glade.kind] = counts.get(glade.kind, 0) + 1
		var at := Vector3(glade.x, 0, glade.z)
		assert_eq(field.parts.at(at), "wood", "it lies in a part")
		assert_eq(field.parts.glade_at(at), glade.kind)
		assert_gt(field.near(at, 2.0 * glade.size + 8.0).size(), 20, "with the wood round it")
		if glade.kind == "oak_lawn":
			for tree in field.near(at, 0.5 * glade.size, "oak_tall"):
				meant[tree] = true
				assert_gt(field.transform_of(tree).basis.get_scale().x, 1.3, "a large one")
		if glade.kind == "brookside":
			assert_lt(absf(glade.z - BROOK_Z), 10.0)
		_check_a_glade_lies_in_closed_wood(glade)
		for other in glades:
			if other != glade:
				assert_gt(at.distance_to(Vector3(other.x, 0, other.z)), 50.0 + glade.size, "far from the next")
	assert_gt(counts.get("lawn", 0), 2, "%s" % counts)
	assert_gt(counts.get("oak_lawn", 0), 1, "%s" % counts)
	assert_gt(counts.get("brookside", 0), 0, "%s" % counts)
	assert_eq(meant.size(), counts.get("oak_lawn", 0), "one oak in each of those")
	assert_eq(field.parts.glade_at(Vector3(HAND.x, 0, HAND.y)), "lawn", "the one that was placed by hand")
	var strays := PackedStringArray()
	for tree in field.count():
		var stands := field.transform_of(tree).origin
		if not meant.has(tree) and not _glade_round(field.parts, stands).is_empty():
			strays.append("%s at %s" % [field.kind_of(tree), stands])
	assert_eq(strays.slice(0, 4), PackedStringArray(), "none of any layer in a glade")

	assert_eq(_build(_with_glades(), 1)[0], 0)
	assert_true([read.call("trees/trees.bin"), read.call("trees/glades.bin"), read.call("parts/glades.json")] == once, "the same seed gives the same glades and trees")
	_check_there_is_grass_in_them()
	_check_the_rest_of_the_wood_is_as_without_them(field)
	var other := _with_glades()
	other.forests.wood.seed = 6
	assert_eq(_build(other)[0], 0)
	assert_true(read.call("trees/glades.bin") != once[1], "another seed gives others")
	# For the other tests there are none.
	assert_eq(_build(_forests())[0], 0)
	assert_eq(_trees().parts.glades.size(), 0)


## The kind of the glade at [param place], if it is also 3 m all round it, for the map is no finer; or "".
func _glade_round(parts: ForestParts, place: Vector3) -> String:
	for i in 8:
		if parts.glade_at(place + 3.0 * Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 8.0)).is_empty():
			return ""
	return parts.glade_at(place)


func _check_a_glade_lies_in_closed_wood(glade: Dictionary) -> void:
	var at := Vector2(glade.x, glade.z)
	assert_gt(at.distance_to(Vector2(LAKE.x, LAKE.y)), LAKE.z + glade.size, "not by the lake")
	assert_gt(absf(at.y - RIVER_Z), RIVER_BANKS + glade.size, "nor by the river")
	assert_gt(at.distance_to(Vector2(HAMLET.x, HAMLET.y)), HAMLET.z + glade.size, "nor by a hamlet")
	assert_lt(at.x, WOOD_X - glade.size, "nor at the edge of the wood")
	assert_false(at.x > WALL.x and at.x < WALL.y, "nor on the wall")


func _check_there_is_grass_in_them() -> void:
	var output := []
	OS.execute(_python(), PackedStringArray(["-B", "-c", "\n".join(PackedStringArray([
		"import json, sys; sys.path.insert(0, sys.argv[1])",
		"import numpy as np, build_regions, glades, grids, paint, tiles",
		"build_regions._tiles = tiles.Tiles.built(sys.argv[2] + '/ground')[0]",
		"painter = paint.Painter(sys.argv[2], with_parts=True)",
		"grid = grids.Grid(-448.0, -448.0, 2.0, 390)",
		"control = painter.paint(grid, build_regions.ground_at(grid.grown(painter.margin)))[0]",
		"grass = control >> np.uint32(27) == paint.NUMBER['grassland']",
		"outside = glades.read(sys.argv[2]).over(grid)[0]",
		"print(json.dumps([float(grass[outside < -4.0].mean()), float(grass[outside > 4.0].mean())]))"])),
		ProjectSettings.globalize_path("res://tools/worldgen"), _scratch("world")]), output, true)
	var grass: Variant = JSON.parse_string("".join(output).strip_edges())
	assert_true(grass is Array, "".join(output))
	if grass is Array:
		# The brook has banks.
		assert_gt(grass[0], 0.85, "%s" % [grass])
		assert_lt(grass[1], 0.6, "%s" % [grass])


## Which trees stand well away from any glade does not go by those.
func _check_the_rest_of_the_wood_is_as_without_them(field: TreeField) -> void:
	var glades := field.parts.glades
	var far := func(at: Vector3) -> bool:
		return glades.all(func(glade: Dictionary) -> bool: return Vector2(at.x - glade.x, at.z - glade.z).length() > 2.0 * glade.size + 40.0)
	var forests := _with_glades()
	forests.forests.wood.erase("glades")
	forests.forests.wood.parts.wood.erase("glades")
	assert_eq(_build(forests)[0], 0)
	var without := {}
	for place in _places(_trees()).filter(far):
		without[place] = true
	var places := _places(field).filter(far)
	var same := places.filter(func(at: Vector3) -> bool: return without.has(at)).size()
	assert_gt(without.size(), 1000)
	assert_gt(same, 0.995 * maxi(without.size(), places.size()), "%d of %d and %d" % [same, places.size(), without.size()])


## Puts the wood with glades in [param forests], and returns it.
func _add_glades(forests: Dictionary) -> Dictionary:
	forests.merge(_with_glades(), true)
	return forests.forests.wood


## The wood with brambles all over it, and with dead wood and boulders between them (#400): much of it, for a wood of 80 hectares.
func _with_fallen() -> Dictionary:
	var forests := _forests()
	forests.kinds["bramble"] = {"crown": 1.1, "free": 1.25, "size": [0.75, 1.2]}
	forests.forests.wood.layers.append({"id": "briars", "pitch": 3.0, "share": 0.6, "apart": 0.8, "kinds": {"bramble": 1.0}})
	forests.forests.wood["fallen"] = {"uprooted": 8, "snapped": 5, "rocks": 12, "old_logs": 12, "stumps": 10, "stones": 10, "boughs": 0.1, "roots": 0.3}
	return forests


func test_what_fell_lies_where_there_is_room_for_it() -> void:
	if not _has_world():
		return
	var without := _with_fallen()
	without.forests.wood.erase("fallen")
	assert_eq(_build(without)[0], 0)
	assert_null(_trees().fallen, "nothing lies in a wood that names none")
	var before := {}
	var field := _trees()
	for tree in field.count():
		before[field.transform_of(tree)] = field.kind_of(tree)

	var built := _build(_with_fallen())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var once := FileAccess.get_file_as_bytes(_scratch("world/trees/fallen.bin"))
	field = _trees()
	for tree in field.count():
		before.erase(field.transform_of(tree))
	assert_between(before.size(), 10, 2000, "some low growth gives way")
	assert_eq(before.values().filter(func(kind: String) -> bool: return kind != "bramble").size(), 0, "but no tree")

	var fallen := field.fallen
	assert_gt(fallen.count(), 1500)
	var solid: Array[Vector3] = []
	for piece in fallen.count():
		var kind := fallen.kind_of(piece)
		if not kind.ends_with("_branch") and not kind.ends_with("_roots"):
			solid.append(fallen.transform_of(piece).origin)
	_check_nothing_is_in_the_way(solid, 3)
	_check_one_gets_past(field)
	_check_it_lies_on_the_ground(fallen)

	assert_eq(_build(_with_fallen(), 1)[0], 0)
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/trees/fallen.bin")) == once, "the same seed lays the same")
	var other := _with_fallen()
	other.forests.wood.seed = 6
	assert_eq(_build(other)[0], 0)
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/trees/fallen.bin")) != once, "another seed something else")
	# For the other tests there is none.
	assert_eq(_build(_forests())[0], 0)


## Between what lies there and a trunk there is room for a player, who is 0.6 m wide; and none of it reaches onto the road or into the water.
func _check_one_gets_past(field: TreeField) -> void:
	var tightest := INF
	var way := INF
	for piece in field.fallen.lying_in(Rect2(-460, -460, 780, 920)):
		var middle := (piece[0] + piece[1]) / 2.0
		for at in [piece[0], middle, piece[1]]:
			way = minf(way, minf(absf(at.y - ROAD_Z) - ROAD_WIDE / 2.0, absf(at.y - BROOK_Z) - BROOK_WIDE / 2.0) - piece[2].x)
		for tree in field.near(Vector3(middle.x, 0, middle.y), piece[0].distance_to(piece[1]) / 2.0 + 4.0, "oak_tall"):
			var stands := _flat(field.transform_of(tree).origin)
			tightest = minf(tightest, stands.distance_to(Geometry2D.get_closest_point_to_segment(stands, piece[0], piece[1])) - piece[2].x)
	# The trunk of such an oak is half a metre thick from its middle.
	assert_gt(tightest, 1.1, "beside a trunk")
	assert_gt(way, 0.0, "not on the road nor in the brook")


func _check_it_lies_on_the_ground(fallen: FallenField) -> void:
	var highest := -INF
	var lowest := INF
	for piece in fallen.count():
		var lies := fallen.transform_of(piece)
		var end := lies * Vector3(3.0 if fallen.kind_of(piece).ends_with("_trunk") else 0.0, 0.0, 0.0)
		for at in [lies.origin, end]:
			# As in MAKE, away from the lake and the wall.
			if _flat(at).distance_to(Vector2(LAKE.x, LAKE.y)) > LAKE.z + 6.0 and (at.x < WALL.x - 20.0 or at.x > WALL.y + 20.0):
				var up: float = at.y - (100.0 if at.x < WALL.x else 150.0)
				highest = maxf(highest, up)
				lowest = minf(lowest, up)
	assert_between(highest, -0.1, 0.1, "none floats")
	assert_gt(lowest, -0.3, "and none is buried")


func test_what_fell_goes_by_the_parts_and_the_glades() -> void:
	if not _has_world():
		return
	var forests := _with_glades()
	forests.forests.wood.parts = {
		"wild": {"share": 0.5, "layers": {"old": {}, "young": {}}, "glades": {"lawn": 6}, "fallen": {"old_logs": 20}},
		"halls": {"share": 0.5, "layers": {"old": {}}, "glades": {"lawn": 6}, "fallen": {"stones": 10}},
	}
	forests.forests.wood.glades.kinds = {"lawn": {"size": [14, 17], "fallen": {"uprooted": 1}}}
	var built := _build(forests)
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var field := _trees()
	var found := {"wild": {}, "halls": {}}
	var trunks := 0
	for piece in field.fallen.count():
		var kind := field.fallen.kind_of(piece)
		var part := _middle_of(field.parts, field.fallen.transform_of(piece).origin)
		if kind.ends_with("_trunk"):
			trunks += 1
		elif not part.is_empty() and not kind.ends_with("_branch"):
			found[part][kind.get_slice("_", 0)] = true
	assert_false(found.wild.is_empty() or found.halls.is_empty(), "%s" % found)
	assert_false(found.wild.has("boulder"), "no stones where the part names none: %s" % found)
	assert_eq(found.halls.keys(), ["boulder"], "and nothing but stones in the other")
	var glades := field.parts.glades.size()
	assert_between(trunks, ceili(0.7 * glades), glades, "a fallen tree in each glade, where it has room")
	for glade in field.parts.glades:
		for piece in field.fallen.near(Vector3(glade.x, 0, glade.z), 0.5 * glade.size):
			assert_false(field.fallen.kind_of(piece).begins_with("boulder"), "in a glade only what that names")
	assert_eq(_build(_forests())[0], 0)


func test_what_is_wrong_with_what_fell_is_said() -> void:
	if not _has_world():
		return
	var right: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/fallen.json"))
	var wrong := {
		"there is no palm_log in assets/fallen": func(fallen: Dictionary) -> void: fallen.kinds["palm_log"] = {"wide": 0.3},
		"a piece of stumps has an unknown palm_log": func(fallen: Dictionary) -> void: fallen.sets.stumps.pieces[0].kinds["palm_log"] = 1.0,
		"the set stones goes by an unknown moon": func(fallen: Dictionary) -> void: fallen.sets.stones.likes["moon"] = 1.0,
		"the set stones needs pieces": func(fallen: Dictionary) -> void: fallen.sets.stones.erase("pieces"),
		"wood has an unknown set stones": func(fallen: Dictionary) -> void: fallen.sets.erase("stones"),
	}
	for part: String in wrong:
		var fallen := right.duplicate(true)
		wrong[part].call(fallen)
		_write("fallen.json", fallen)
		var built := _build(_with_fallen(), 2, ["--fallen", _scratch("fallen.json")])
		assert_eq(built[0], 2, part)
		assert_string_contains(built[1], part)


## The wood with dead wood in it, in one part, in which there are hollow trees.
func _with_hollows(each := 45) -> Dictionary:
	var forests := _with_fallen()
	for kind: String in ["oak_hollow", "oak_hollow_low", "oak_hollow_split", "oak_hollow_broken"]:
		forests.kinds[kind] = {"crown": 6.0, "free": 2.8, "size": [0.95, 1.1]}
	var wood: Dictionary = forests.forests.wood
	wood["hollow"] = {"apart": 45, "becomes": {"oak_tall": ["oak_hollow", "oak_hollow_low", "oak_hollow_split", "oak_hollow_broken"], "oak_hollow": ["oak_hollow_low"]}}
	wood["parts"] = {"wood": {"share": 1.0, "layers": {"old": {}, "young": {}, "briars": {}}, "fallen": wood.fallen}}
	if each > 0:
		wood.parts.wood["hollow"] = {"each": each, "kinds": {"oak_hollow": 1.0, "oak_hollow_low": 1.0, "oak_hollow_split": 1.0, "oak_hollow_broken": 1.0}}
	return forests


func test_some_old_trees_are_hollow_and_nothing_else_changes() -> void:
	if not _has_world():
		return
	assert_eq(_build(_with_hollows(0))[0], 0)
	var field := _trees()
	assert_eq(field.hollows.all.size(), 0)
	var before := {}
	for tree in field.count():
		before[_flat(field.transform_of(tree).origin)] = [field.kind_of(tree), field.transform_of(tree)]
	var lying := FileAccess.get_file_as_bytes(_scratch("world/trees/fallen.bin"))

	var built := _build(_with_hollows())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/trees/fallen.bin")) == lying, "what lies there lies as it did")
	field = _trees()
	assert_eq(field.count(), before.size())
	var changed := {}
	var wrong := PackedStringArray()
	for tree in field.count():
		var stands := field.transform_of(tree)
		var was: Array = before.get(_flat(stands.origin), ["none", null])
		var kind := field.kind_of(tree)
		if kind.begins_with("oak_hollow"):
			changed[_flat(stands.origin)] = kind
			wrong.append_array([] if was[0] == "oak_tall" else ["%s was %s" % [kind, was[0]]])
		elif was[0] != kind or was[1] != stands:
			wrong.append("%s at %s was %s" % [kind, stands.origin, was])
	assert_eq(wrong.slice(0, 4), PackedStringArray(), "only old trees became something else, where they stood")
	await _check_the_list(field, changed)

	var once := FileAccess.get_file_as_bytes(_scratch("world/trees/trees.json"))
	assert_eq(_build(_with_hollows(), 1)[0], 0)
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/trees/trees.json")) == once, "the same data gives the same ids")
	_check_huge_boulders_change_nothing_else(field)
	# For the other tests there are none.
	assert_eq(_build(_forests())[0], 0)


## Boulders as large as a house (#400) come after all that: what lies in the wood of [param field] and its hollow trees are as without them, and the
## way to every opening stays free.
func _check_huge_boulders_change_nothing_else(field: TreeField) -> void:
	var list := func() -> Array: return JSON.parse_string(FileAccess.get_file_as_string(_scratch("world/trees/trees.json"))).hollows
	var hollows: Array = list.call()
	var before := {}
	for piece in field.fallen.count():
		before[field.fallen.transform_of(piece)] = field.fallen.kind_of(piece)
	var forests := _with_hollows()
	forests.forests.wood.parts.wood.fallen["crags"] = 4
	var built := _build(forests)
	assert_eq(built[0], 0, built[1])
	assert_eq_deep(list.call(), hollows)
	var with := _trees().fallen
	var crags: Array[Transform3D] = []
	for piece in with.count():
		if with.kind_of(piece).begins_with("crag"):
			crags.append(with.transform_of(piece))
		else:
			assert_eq(before.get(with.transform_of(piece), ""), with.kind_of(piece))
	assert_eq(with.count() - crags.size(), before.size())
	assert_gt(crags.size(), 2)
	for crag in crags:
		for hollow: Dictionary in hollows:
			assert_gt(_flat(crag.origin).distance_to(Vector2(hollow.x, hollow.z)), 10.0, "none stands before an opening")


## Each hollow tree is in the list, they are not alike nor beside each other, and there is room in each.
func _check_the_list(field: TreeField, changed: Dictionary) -> void:
	var all := field.hollows.all
	assert_gt(changed.size(), 20)
	assert_eq(all.size(), changed.size(), "every one is in the list")
	var ids := {}
	var kinds := {}
	var looks := {}
	for hollow in all:
		ids[hollow.id] = true
		kinds[hollow.kind] = kinds.get(hollow.kind, 0) + 1
		looks[roundi(rad_to_deg(hollow.looks[0].signed_angle_to(Vector3.FORWARD, Vector3.UP)) / 90.0)] = true
		assert_eq(hollow.part, "wood")
		assert_eq(hollow.looks.size(), 2 if hollow.kind == "oak_hollow_split" else 1)
		assert_eq(hollow.holds, HollowTrees.SMALL if hollow.kind == "oak_hollow_low" else HollowTrees.PERSON)
		assert_eq(field.hollows.near(hollow.place, 44.0).size(), 1, "none is beside another")
	assert_eq(ids.size(), all.size(), "each has an id of its own")
	assert_eq(kinds.size(), 4, "%s" % kinds)
	assert_gt(kinds.values().min(), all.size() / 8, "%s" % kinds)
	assert_gt(looks.size(), 2, "their openings look different ways")

	# The solid trunks, as the game has them.
	add_child(field)
	field.begin(null, null, null)
	var in_the_wood := PackedStringArray()
	for hollow in all:
		field.solidify_near(hollow.place)
		await wait_physics_frames(2)
		var room := CylinderShape3D.new()
		room.radius = hollow.wide
		room.height = hollow.high - 0.1
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = room
		query.transform.origin = hollow.place + Vector3.UP * (0.1 + room.height / 2.0)
		if not field.get_world_3d().direct_space_state.intersect_shape(query).is_empty():
			in_the_wood.append(hollow.id)
		# And out through each opening.
		for way in hollow.looks:
			var ray := PhysicsRayQueryParameters3D.create(hollow.place + Vector3.UP * 0.35, hollow.place + Vector3.UP * 0.35 + way * 4.0)
			if not field.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				in_the_wood.append("%s, to %s" % [hollow.id, way])
	assert_eq(in_the_wood, PackedStringArray(), "what is put there touches no wood")
	remove_child(field)


## Lines and places by which the rare trees of [method _with_rare] are, as x, z and how far from there.
const VEIN: Array[Vector2] = [Vector2(-250, -40), Vector2(-60, -20), Vector2(140, -10)]
const VEIN_REACH := 45.0


## The wood with hollow trees and dead wood, in which some old trees are emberroots with emberwort at their foot, there are rowans, and one tree has a name.
func _with_rare() -> Dictionary:
	var forests := _with_hollows()
	for kind: String in ["rowan", "emberroot"]:
		forests.kinds[kind] = {"crown": 3.0, "free": 1.5, "size": [0.9, 1.1]}
	forests.kinds["emberwort"] = {"crown": 0.6, "free": 0.3, "size": [0.8, 1.1]}
	var wood: Dictionary = forests.forests.wood
	wood["rare"] = {
		"emberroots": {"kinds": {"emberroot": 1.0}, "groups": 3, "apart": 90, "count": [2, 3], "within": 30, "becomes": ["oak_tall"],
				"near": [{"line": VEIN.map(func(at: Vector2) -> Array: return [at.x, at.y]), "within": VEIN_REACH}],
				"with": {"kind": "emberwort", "count": [4, 8], "within": [1.0, 6.0]}},
		"rowans": {"kinds": {"rowan": 1.0}, "groups": 12, "apart": 60, "likes": {"light": 2.0, "edge": 1.0}, "beside": {"boulder_a": 1.0}},
	}
	wood["named"] = [{"id": "old_tom", "name": "Old Tom", "why": "To test it.", "kind": "emberroot", "at": [-200, 60], "size": 1.4}]
	return forests


func test_rare_trees_come_last_and_nothing_moves_for_them() -> void:
	if not _has_world():
		return
	assert_eq(_build(_with_hollows())[0], 0)
	var before := {}
	var field := _trees()
	for tree in field.count():
		before[_flat(field.transform_of(tree).origin)] = [field.kind_of(tree), field.transform_of(tree)]
	var lying := FileAccess.get_file_as_bytes(_scratch("world/trees/fallen.bin"))
	var hollows := field.hollows.all.map(func(hollow: HollowTrees.Hollow) -> String: return hollow.id)

	var built := _build(_with_rare())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	field = _trees()
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/trees/fallen.bin")) == lying, "what lies there lies as it did")
	assert_eq(field.hollows.all.map(func(hollow: HollowTrees.Hollow) -> String: return hollow.id), hollows, "the same trees are hollow")
	var found := {"emberroot": [], "rowan": [], "emberwort": []}
	var wrong := PackedStringArray()
	var stay := 0
	for tree in field.count():
		var stands := field.transform_of(tree)
		var kind := field.kind_of(tree)
		var was: Array = before.get(_flat(stands.origin), ["none", null])
		if found.has(kind):
			found[kind].append(stands.origin)
			wrong.append_array([] if was[0] == ("oak_tall" if kind == "emberroot" else "none") else ["%s was %s" % [kind, was[0]]])
		else:
			stay += 1
			wrong.append_array([] if was == [kind, stands] else ["%s at %s was %s" % [kind, stands.origin, was]])
	assert_eq(wrong.slice(0, 4), PackedStringArray(), "the rest of the wood is as it was")
	assert_eq(stay + found.emberroot.size(), before.size(), "none is gone")
	_check_rare_trees_are_where_they_belong(field, found)

	var once := FileAccess.get_file_as_bytes(_scratch("world/trees/trees.bin"))
	assert_eq(_build(_with_rare(), 1)[0], 0)
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/trees/trees.bin")) == once, "the same data gives the same")
	# For the other tests there are none.
	assert_eq(_build(_forests())[0], 0)


func _check_rare_trees_are_where_they_belong(field: TreeField, found: Dictionary) -> void:
	assert_between(found.emberroot.size(), 5, 10, "three groups of two or three, and the one with a name")
	assert_between(found.rowan.size(), 8, 12)
	assert_gt(found.emberwort.size(), 12)
	_check_nothing_is_in_the_way(Array(found.rowan + found.emberroot, TYPE_VECTOR3, &"", null), -1)
	var named: Array = JSON.parse_string(FileAccess.get_file_as_string(_scratch("world/trees/trees.json"))).named
	assert_eq(named.size(), 1)
	var tom := Vector2(named[0].x, named[0].z)
	assert_lt(tom.distance_to(Vector2(-200, 60)), 30.0, "about where it was put")
	assert_between(Vector2(named[0].from[0], named[0].from[1]).distance_to(tom), 14.5, 22.5, "one can stand before it")
	for place: Vector3 in found.emberroot:
		var nearest := INF
		for i in VEIN.size() - 1:
			nearest = minf(nearest, Geometry2D.get_closest_point_to_segment(_flat(place), VEIN[i], VEIN[i + 1]).distance_to(_flat(place)))
		assert_true(nearest < VEIN_REACH + 0.1 or _flat(place).distance_to(tom) < 0.1, "%s is by the vein, or has a name" % place)
	for place: Vector3 in found.emberwort:
		assert_true(found.emberroot.any(func(tree: Vector3) -> bool: return _flat(tree).distance_to(_flat(place)) < 6.1), "%s is at the foot of an emberroot" % place)
	for i: int in found.rowan.size():
		for j: int in i:
			assert_gt(_flat(found.rowan[i]).distance_to(_flat(found.rowan[j])), 59.9)
		for hollow: HollowTrees.Hollow in field.hollows.all:
			assert_gt(_flat(found.rowan[i]).distance_to(_flat(hollow.place)), 6.0, "not before an opening")


## A small wood that is not in the layout, in open land (#410): its rows, and the ground below it.
func test_a_coppice_is_planted_in_rows_in_open_land() -> void:
	if not _has_world() or not _make("open", -330.0):
		return
	var forests := _forests()
	forests.kinds["stool_grown"] = {"crown": 1.9, "free": 0.7, "size": [0.9, 1.1], "family": "grown"}
	forests.kinds["stool_cut"] = {"crown": 1.2, "free": 0.6, "size": [0.9, 1.1], "family": "cut"}
	var outline := [[60, -60], [400, -60], [400, 90], [60, 90]]
	forests.forests["coppice"] = {"palette": "brookwood", "seed": 8, "area": outline,
			"layers": [{"id": "stools", "pitch": 4.0, "rows": [0, 6.0], "share": 1.0, "apart": 0.6, "kinds": {"stool_grown": 1.0, "stool_cut": 1.0}, "stands": [60, 5.0]}],
			"parts": {"coppice": {"share": 1.0, "layers": {"stools": {}}, "ground": {"favours": {"leaf_wood": 31.0}}, "bears": {"grassland": 1.0, "earth": 1.0, "plains": 1.0}}}}
	assert_eq(_build(forests, 2, ["--world", _scratch("open")])[0], 0)
	var field: TreeField = autofree(TreeField.open(_scratch("open")))
	var kinds := {}
	var out_of_row := 0.0
	var inside := Rect2(60, -60, 340, 150).grow(17.0)
	for tree in field.count():
		if field.kind_of(tree).begins_with("stool"):
			var place := _flat(field.transform_of(tree).origin)
			kinds[field.kind_of(tree)] = kinds.get(field.kind_of(tree), 0) + 1
			assert_true(inside.has_point(place), "%s is in its land" % place)
			out_of_row = maxf(out_of_row, absf(place.y - snappedf(place.y, 6.0)))
	assert_gt(kinds.get("stool_grown", 0), 50)
	assert_gt(kinds.get("stool_cut", 0), 50)
	assert_lt(out_of_row, 0.11 * 6.0 + 0.01, "they stand in rows")
	assert_eq(field.parts.at(Vector3(230, 0, 40)), "coppice")

	forests.forests.erase("coppice")
	var with := _of_kinds(field, forests.kinds.keys().slice(0, 5))
	assert_eq(_build(forests, 2, ["--world", _scratch("open")])[0], 0)
	field = autofree(TreeField.open(_scratch("open")))
	assert_gt(field.count(), 200)
	assert_true(_of_kinds(field, forests.kinds.keys().slice(0, 5)) == with, "the forest beside it is as without it")


func _of_kinds(field: TreeField, kinds: Array) -> Array:
	var found := []
	for tree in field.count():
		if field.kind_of(tree) in kinds:
			found.append(field.transform_of(tree).origin)
	found.sort()
	return found


func test_what_is_wrong_with_the_settings_is_said() -> void:
	if not _has_world():
		return
	var wrong := {
		"there is no species palm": func(forests: Dictionary) -> void: forests.kinds["palm"] = {"crown": 3.0, "free": 1.0, "size": [1, 1]},
		"there is no ground lava": func(forests: Dictionary) -> void: forests.grounds["lava"] = 1.0,
		"there is no forest jungle": func(forests: Dictionary) -> void: forests.forests["jungle"] = forests.forests.wood,
		"unknown kind beech": func(forests: Dictionary) -> void: forests.forests.wood.layers[0].kinds["beech"] = 1.0,
		"goes by an unknown moon": func(forests: Dictionary) -> void: forests.kinds.birch.likes["moon"] = 1.0,
		"the ivy of wood has an unknown kind vine": func(forests: Dictionary) -> void:
			forests.forests.wood["ivy"] = {"on": {"oak_tall": "vine"}, "share": 0.5, "groups": [60, 0.4, 0.05]},
		"the part halls of wood goes by an unknown moon": func(forests: Dictionary) -> void: forests.forests.wood["parts"] = {"halls": {"share": 1.0, "likes": {"moon": 1.0}}},
		"the part halls of wood has an unknown layer middle": func(forests: Dictionary) -> void: forests.forests.wood["parts"] = {"halls": {"share": 1.0, "layers": {"middle": {}}}},
		"the part halls of wood has an unknown lava": func(forests: Dictionary) -> void: forests.forests.wood["parts"] = {"halls": {"share": 1.0, "ground": {"favours": {"lava": 1.0}}}},
		"the part halls of wood needs a share, or a place": func(forests: Dictionary) -> void: forests.forests.wood["parts"] = {"halls": {}},
		"the part wood of wood has an unknown glade moor": func(forests: Dictionary) -> void: _add_glades(forests).parts.wood.glades["moor"] = 1,
		"the glade lawn of wood has an unknown kind beech": func(forests: Dictionary) -> void: _add_glades(forests).glades.kinds.lawn["middle"] = {"beech": 1.0},
		"the glade lawn of wood has an unknown layer middle": func(forests: Dictionary) -> void: _add_glades(forests).glades.kinds.lawn.rim["middle"] = {},
		"the glade lawn of wood goes by an unknown moon": func(forests: Dictionary) -> void: _add_glades(forests).glades.kinds.lawn["likes"] = {"moon": 1.0},
		"the glade lawn of wood needs size": func(forests: Dictionary) -> void: _add_glades(forests).glades.kinds.lawn.erase("size"),
		"the hollow trees of wood needs becomes": func(forests: Dictionary) -> void: forests.forests.wood["hollow"] = {"apart": 50},
		"the hollow trees of wood have an unknown kind yew": func(forests: Dictionary) -> void: forests.forests.wood["hollow"] = {"apart": 50, "becomes": {"yew": ["birch"]}},
		"the hollow trees in the part halls of wood have a kind that is not hollow: birch": func(forests: Dictionary) -> void:
			forests.forests.wood["hollow"] = {"apart": 50, "becomes": {"oak_tall": ["birch"]}}
			forests.forests.wood["parts"] = {"halls": {"share": 1.0, "hollow": {"each": 5, "kinds": {"birch": 1.0}}}},
		"the rare elves of wood needs apart, kinds": func(forests: Dictionary) -> void: forests.forests.wood["rare"] = {"elves": {}},
		"the rare elves of wood has an unknown yew": func(forests: Dictionary) -> void:
			forests.forests.wood["rare"] = {"elves": {"kinds": {"birch": 1.0}, "groups": 1, "apart": 9, "becomes": ["yew"]}},
		"the tree tom has an unknown yew": func(forests: Dictionary) -> void:
			forests.forests.wood["named"] = [{"id": "tom", "name": "Tom", "why": "", "kind": "yew", "at": [0, 0]}],
		"wood is in the layout, so it can't have an \"area\"": func(forests: Dictionary) -> void: forests.forests.wood["area"] = [[0, 0], [9, 0], [9, 9]],
		"needs pitch": func(forests: Dictionary) -> void: forests.forests.wood.layers[0].erase("pitch"),
	}
	for part: String in wrong:
		var forests := _forests()
		wrong[part].call(forests)
		var built := _build(forests)
		assert_eq(built[0], 2, part)
		assert_string_contains(built[1], part)
