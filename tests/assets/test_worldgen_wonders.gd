extends GutTest
## The mushrooms, the crystals and the ice (#419; docs/design/world-building.md, "Mushrooms, crystals and ice"): tools/worldgen/build_wonders.py puts the same ones there each time,
## between the trees and none in one, on a road, in water, in a settlement or at the mouth of a cave; rings are round, brackets are on the bark, and what a forest has is there only when that
## forest has trees. On the kilometre that worldgen_trees_test.gd makes too, never on the continent. It needs the virtual environment of "The detailed ground"; without it (CI has
## none) its tests are pending.

const World := preload("res://tests/assets/worldgen_trees_test.gd")
const TREES := "res://tools/worldgen/build_trees.py"
const BUILD := "res://tools/worldgen/build_wonders.py"
const CHECK := "res://tools/worldgen/check_wonders.py"
const SCRATCH := "user://test_worldgen_wonders/"
## Where the wood is, and where a giant stands, put there by hand.
const WOOD := Rect2(250, -500, 150, 1000)
const COURT := Vector2(-440, 430)
## Its pieces are given from there, for who looks east (#450).
const NOOK := Vector2(-440, 380)
## Where a guard tree stands (#460).
const WARDEN := Vector2(-440, 330)

static var _is_made := false
var _world := "world"


func before_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", _scratch("")]))
	DirAccess.make_dir_recursive_absolute(_scratch(""))


func after_each() -> void:
	_world = "world"


func after_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", _scratch("")]))


func _scratch(path: String) -> String:
	return ProjectSettings.globalize_path(SCRATCH).path_join(path)


func _python() -> String:
	var venv := OS.get_environment("RPG_WORLDGEN_VENV")
	return (venv if not venv.is_empty() else OS.get_environment("HOME").path_join(".cache/rpg-worldgen/ground")).path_join("bin/python")


func _write(name: String, facts: Dictionary) -> void:
	FileAccess.open(_scratch(name), FileAccess.WRITE).store_string(JSON.stringify(facts, "", false))


## Rings and troops in the wood, crystals in the west.
func _wonders() -> Dictionary:
	return {
		"seed": 5,
		"kinds": {"redcap_a": {"soft": true, "tilt": 0.9}, "ember_c": {}, "giant_russet": {"tilt": 0.1, "steep": 20}, "bracket_a": {"soft": true}, "bracket_glow": {"soft": true}},
		"sets": {
			"embers": {"pieces": [{"kinds": {"ember_c": 1}, "size": [0.6, 1.2]}]},
			"rings": {"lies": "ring", "pieces": [{"kinds": {"redcap_a": 1}, "count": [10, 14], "at": [1.5, 3.0], "size": [0.8, 1.2]}]},
			"troops": {"pieces": [{"kinds": {"redcap_a": 1}, "count": [3, 6], "at": [0.4, 2.0], "size": [0.8, 1.2]}]},
		},
		"regions": {
			"west": {"seed": 3, "area": {"line": [[-300, -600], [-300, 600]], "within": 300}, "parts": {"all": {"sets": {"embers": 8}}}},
			"wood": {"seed": 4, "area": {"feature": "wood"}, "forest": "wood", "parts": {"dark": {"sets": {"troops": 30}}, "*": {"sets": {"rings": 12}}}},
		},
		"landmarks": [],
		"places": [{"id": "court", "name": "The Court", "why": "Nobody dances here.", "from": [COURT.x, COURT.y + 20.0], "pieces": [{"kind": "giant_russet", "at": [COURT.x, COURT.y]}],
			"round": [{"kinds": {"redcap_a": 1}, "count": [5, 5], "at": [2.0, 6.0], "size": [1.0, 1.5]}]},
			{"id": "nook", "name": "The Nook", "lies": [NOOK.x, NOOK.y, 90], "from": [0, -10], "pieces": [{"kind": "giant_russet", "at": [3, 5]}]}],
		"brackets": {"wood": {"trees": ["oak_tall"], "kinds": {"bracket_a": 1}, "glowing": {"bracket_glow": 1}, "count": [1, 3], "size": [0.6, 1.2], "high": [0.4, 2.4],
				"parts": {"dark": [0.6, 0.5], "*": [0.2, 0.0]}}},
	}


func _run(tool: String, more: Array[String]) -> Array:
	var output := []
	var code := OS.execute("python3", PackedStringArray(["-B", ProjectSettings.globalize_path(tool), "--world", _scratch(_world), "--layout", _scratch("layout.json"),
			"--caves", _scratch("caves.json"), "--forests", _scratch("forests.json")] + more), output, true)
	return [code, "".join(output)]


func _build(wonders: Dictionary, jobs := 2, only: Array[String] = []) -> Array:
	_write("wonders.json", wonders)
	return _run(BUILD, (["--wonders", _scratch("wonders.json"), "--jobs", str(jobs), "--godot", OS.get_executable_path()] as Array[String]) + World.with_only(only))


## Makes such ground in the folder [param name], with wood up to [param wood_x].
func _make_ground(name: String, wood_x: float) -> bool:
	_write("places.json", {"lake": [World.LAKE.x, World.LAKE.y, World.LAKE.z], "lake_level": World.LAKE_LEVEL, "wall": [World.WALL.x, World.WALL.y],
			"wood_x": wood_x, "river_z": World.RIVER_Z, "river_banks": World.RIVER_BANKS, "brook_z": World.BROOK_Z, "brook_wide": World.BROOK_WIDE,
			"road_z": World.ROAD_Z, "road_wide": World.ROAD_WIDE})
	var output := []
	var code := OS.execute(_python(), PackedStringArray(["-B", "-c", World.MAKE, ProjectSettings.globalize_path("res://tools/worldgen"), _scratch(name), _scratch("places.json")]), output, true)
	assert_eq(code, 0, "".join(output))
	return code == 0


## Of a small wood, whose parts are dark and light.
func _forests() -> Dictionary:
	return {"grounds": {"leaf_wood": 1.0, "earth": 0.6, "grassland": 0.6}, "steep": [30, 41], "kinds": {"oak_tall": {"crown": 6.0, "free": 1.6, "size": [0.9, 1.1]}},
			"forests": {"wood": {"palette": "elderwood", "seed": 5, "layers": [{"id": "old", "pitch": 6.0, "share": 0.8, "apart": 0.7, "kinds": {"oak_tall": 1.0}}],
				"parts": {"dark": {"share": 0.5}, "light": {"share": 0.5}}}}}


## Makes the world and its trees, once for all tests. Without the environment the test is pending.
func _has_world() -> bool:
	if _is_made:
		return true
	var output := []
	if OS.execute(_python(), PackedStringArray(["-c", "import landlab"]), output, true) != 0:
		pending("there is no virtual environment with Landlab: " + _python())
		return false
	output.clear()
	var made := _make_ground("world", World.WOOD_X)
	_write("layout.json", {
		"features": [{"id": "wood", "type": "forest", "outline": [[250, -500], [400, -500], [400, 500], [250, 500]]}],
		"settlements": [{"id": "hamlet", "at": [World.HAMLET.x, World.HAMLET.y], "radius": World.HAMLET.z},
				{"id": "town", "at": [60, 190], "outline": World.TOWN.map(func(corner: Vector2) -> Array: return [corner.x, corner.y])}],
	})
	_write("caves.json", {"caves": [{"id": "cave", "mouth": [World.MOUTH.x, World.MOUTH.y]}]})
	_write("forests.json", _forests())
	_is_made = made
	return _is_made


func test_without_trees_a_forest_has_none_and_with_them_they_stand_between() -> void:
	if not _has_world():
		return
	var built := _build(_wonders())
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var field: WonderField = autofree(WonderField.open(_scratch("world")))
	assert_gt(field.count(), 50)
	assert_eq(field.trees, "")
	assert_true(range(field.count()).all(func(one: int) -> bool: return not WOOD.has_point(_flat(field, one))), "nothing in the wood without trees")

	built = _run(TREES, ["--jobs", "2", "--godot", OS.get_executable_path()])
	assert_eq(built[0], 0, built[1])
	var trees := FileAccess.get_file_as_bytes(_scratch("world/trees/trees.bin"))
	assert_ne(WonderField.trees_of(_scratch("world")), field.trees, "the game sees that they are of other trees")
	built = _build(_wonders())
	assert_eq(built[0], 0, built[1])
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/trees/trees.bin")) == trees, "the trees stay as they are")
	field = autofree(WonderField.open(_scratch("world")))
	assert_eq(WonderField.trees_of(_scratch("world")), field.trees)
	_check_none_is_in_the_way(field)
	_check_the_rings(field)
	_check_the_brackets(field)
	assert_eq(field.landmarks.map(func(one: Dictionary) -> String: return one.name), ["The Court", "The Nook"])
	assert_eq(field.landmarks[0].look, 0.0)
	assert_eq(field.landmarks[0].why, "Nobody dances here.")
	assert_false(field.landmarks[1].has("why"))
	assert_eq(Array(field.near(Vector3(COURT.x, 0, COURT.y), 8.0)).size(), 6, "the giant, with five round it")
	var nook: Dictionary = field.landmarks[1]
	assert_almost_eq(Vector2(nook.from[0], nook.from[1]), NOOK + Vector2(-10, 0), Vector2(0.01, 0.01), "who looks east stands west of it")
	var in_nook := field.near(Vector3(NOOK.x + 5.0, 0, NOOK.y + 3.0), 2.0)
	assert_eq(in_nook.size(), 1)
	assert_almost_eq(_flat(field, in_nook[0]), NOOK + Vector2(5, 3), Vector2(0.01, 0.01), "3 m to the right and 5 m ahead")
	var checked := _run(CHECK, ["--wonders", _scratch("wonders.json")])
	assert_eq(checked[0], 0, checked[1])

	var once := FileAccess.get_file_as_bytes(_scratch("world/wonders/wonders.bin"))
	assert_eq(_build(_wonders(), 1)[0], 0)
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/wonders/wonders.bin")) == once, "the same again, however many parts at once")
	_check_a_tile_is_as_in_a_build_of_all()
	var other := _wonders()
	other.seed = 6
	assert_eq(_build(other)[0], 0)
	assert_true(FileAccess.get_file_as_bytes(_scratch("world/wonders/wonders.bin")) != once, "another seed puts others there")


## "A few tiles at a time" (#483), in what was just built. In the tile x1z0 are rings and troops of the wood and brackets on its trunks.
func _check_a_tile_is_as_in_a_build_of_all() -> void:
	var files := func() -> Array: return ["wonders.bin", "wonders.json"].map(func(file: String) -> String: return FileAccess.get_md5(_scratch("world/wonders/" + file)))
	var whole: Array = files.call()
	var before := World.in_tile_or_not(autofree(WonderField.open(_scratch("world"))))
	var fewer := _wonders()
	fewer.regions.wood.parts.dark.sets.troops = 5
	fewer.brackets.wood.count = [1, 1]
	var built := _build(fewer, 2, ["x1z0"])
	assert_eq(built[0], 0, built[1])
	var after := World.in_tile_or_not(autofree(WonderField.open(_scratch("world"))))
	assert_true(after[1] == before[1], "the other tiles stay as they are")
	assert_lt(after[0].size(), 0.9 * before[0].size())
	built = _build(_wonders(), 2, ["x1z0"])
	assert_eq(built[0], 0, built[1])
	assert_eq(files.call(), whole, "as it was, also where it meets the others")
	assert_string_contains(_build(_wonders(), 2, ["x0z9"])[1], "there is no such tile")
	# The brackets go by the trees: of a tile that has new ones since, too.
	assert_eq(_run(TREES, ["--only", "x1z1", "--godot", OS.get_executable_path()])[0], 0)
	built = _build(_wonders(), 2, ["x1z0"])
	assert_eq(built[0], 2)
	assert_string_contains(built[1], "add --only x1z1")
	assert_eq(_build(_wonders(), 2, ["x1z0", "x1z1"])[0], 0)
	assert_eq(files.call()[0], whole[0])
	assert_eq((autofree(WonderField.open(_scratch("world"))) as WonderField).trees, WonderField.trees_of(_scratch("world")), "the game sees that they are of these trees")


static func _flat(field: WonderField, one: int) -> Vector2:
	var at := field.transform_of(one).origin
	return Vector2(at.x, at.z)


func _check_none_is_in_the_way(field: WonderField) -> void:
	var trees: TreeField = autofree(TreeField.open(_scratch("world")))
	var town := PackedVector2Array(World.TOWN)
	var in_way: Array[String] = []
	for one in field.count():
		var kind := field.kind_of(one)
		if kind.begins_with("bracket"):
			continue
		var at := _flat(field, one)
		if absf(at.y - World.ROAD_Z) < World.ROAD_WIDE / 2.0 or absf(at.y - World.RIVER_Z) < World.RIVER_BANKS or absf(at.y - World.BROOK_Z) < World.BROOK_WIDE / 2.0 \
				or at.distance_to(Vector2(World.HAMLET.x, World.HAMLET.y)) < World.HAMLET.z or Geometry2D.is_point_in_polygon(at, town) \
				or at.distance_to(World.MOUTH) < 4.0 or not trees.near(Vector3(at.x, 0, at.y), 0.5).is_empty():
			in_way.append("%s at %s" % [kind, at])
	assert_eq(in_way, [] as Array[String], "none on a road, in water, in a settlement, in a cave or in a tree")


## Each of the light part is of a ring: there are others at its other side, and nothing in its middle.
func _check_the_rings(field: WonderField) -> void:
	var parts: ForestParts = (autofree(TreeField.open(_scratch("world"))) as TreeField).parts
	var rings := 0
	for one in field.count():
		var place := field.transform_of(one).origin
		if field.kind_of(one) != "redcap_a" or parts.at(place) != "light":
			continue
		var round_it := Array(field.near(place, 6.5)).filter(func(other: int) -> bool: return field.kind_of(other) == "redcap_a")
		if round_it.size() < 10 or round_it.size() > 14:
			continue  # Two that lie by each other, or a part of one where a tree stood.
		var middle := Vector2.ZERO
		for other: int in round_it:
			middle += _flat(field, other) / round_it.size()
		var away := round_it.map(func(other: int) -> float: return _flat(field, other).distance_to(middle))
		rings += int(away.min() > 0.8 and away.max() < 3.8)
	assert_gt(rings, 20, "of so many the middle is free")


func _check_the_brackets(field: WonderField) -> void:
	var trees: TreeField = autofree(TreeField.open(_scratch("world")))
	var count := 0
	var glowing := 0
	var off := 0
	for one in field.count():
		var kind := field.kind_of(one)
		if not kind.begins_with("bracket"):
			continue
		var lies := field.transform_of(one)
		count += 1
		glowing += int(kind == "bracket_glow")
		var by := trees.near(lies.origin, 1.4)
		if by.is_empty():
			off += 1
			continue
		var tree := trees.transform_of(by[0])
		# On the bark, facing away from the trunk, and level.
		var out := (lies.origin - tree.origin) * Vector3(1, 0, 1)
		if out.length() < 0.15 or lies.basis.z.normalized().dot(out.normalized()) < 0.3 or lies.basis.y.normalized().dot(Vector3.UP) < 0.999 \
				or lies.origin.y < tree.origin.y + 0.2 or lies.origin.y > tree.origin.y + 3.4:
			off += 1
	# One to three on the share of the trees that the part they stand in says.
	var expected := 0.0
	for tree in trees.count():
		expected += 2.0 * (0.6 if trees.parts.at(trees.transform_of(tree).origin) == "dark" else 0.2)
	assert_between(float(count), 0.6 * expected, 1.2 * expected, "as many as wonders.json says")
	assert_between(glowing, 5, count - 5)
	assert_eq(off, 0, "all are on the bark")


## At the foot of the giants, between their roots, by the pools and on a giant that lies there; but none in a pool, and none in a root (the Gloamwood, #412).
func test_they_grow_at_the_foot_of_giants_and_by_pools() -> void:
	if not _has_world():
		return
	var plain := FileAccess.get_file_as_string(_scratch("forests.json"))
	var forests: Dictionary = JSON.parse_string(plain)
	forests.forests.wood.seed = 5  # A whole number, which JSON made a fraction.
	forests.kinds["giant"] = {"crown": 16.0, "free": 6.0, "size": [0.9, 1.1]}
	forests.forests.wood.layers.push_front({"id": "giants", "pitch": 40.0, "share": 0.8, "apart": 0.9, "kinds": {"giant": 1.0}})
	forests.forests.wood.layers[1].share = 0.2
	forests.forests.wood["glades"] = {"apart": 60, "kinds": {"pool": {"size": [12, 15], "ground": {"stones": -1.6}},
			"gap": {"size": [20, 22], "long": 1.6, "fallen": {"fallen_giant": 1}}}}
	for part: String in forests.forests.wood.parts:
		forests.forests.wood.parts[part]["glades"] = {"pool": 7, "gap": 4}
		forests.forests.wood.parts[part]["layers"] = {"giants": {}, "old": {}}
	_write("forests.json", forests)
	var built := _run(TREES, ["--jobs", "2", "--godot", OS.get_executable_path()])
	assert_eq(built[0], 0, built[1])
	var wonders := _wonders()
	wonders.places = []
	wonders.regions.erase("west")
	wonders.regions.wood.area = {"line": [[0, -600], [0, 600]], "within": 700}
	wonders.regions.wood["feet"] = ["giant"]
	wonders.regions.wood.parts = {"foot": {"sets": {"troops": 120}}, "by_pool": {"sets": {"troops": 60}}, "glade_pool": {"sets": {"troops": 60}}, "*": {}}
	wonders.brackets.wood = [
		{"trees": ["giant"], "kinds": {"bracket_a": 1}, "glowing": {"bracket_glow": 1}, "count": [3, 5], "size": [1.0, 2.0], "high": [0.6, 5.0], "from": 11.0, "parts": {"*": [1.0, 0.5]}},
		{"fallen": ["giant_trunk"], "kinds": {"redcap_a": 1}, "glowing": {"redcap_a": 1}, "count": [12, 16], "size": [1.0, 1.5], "high": [0.4, 0.8], "from": 4.5, "top": true, "parts": {"*": [1.0, 0.0]}},
	]
	built = _build(wonders)
	assert_eq(built[0], 0, built[1])
	var checked := _run(CHECK, ["--wonders", _scratch("wonders.json"), "--godot", OS.get_executable_path()])
	assert_eq(checked[0], 0, checked[1])
	_check_the_foot_and_the_pools()
	_write("forests.json", JSON.parse_string(plain))
	DirAccess.remove_absolute(_scratch("world/trees/trees.json"))


func _check_the_foot_and_the_pools() -> void:
	var field: WonderField = autofree(WonderField.open(_scratch("world")))
	var trees: TreeField = autofree(TreeField.open(_scratch("world")))
	var woods := {}
	var found := {"root": 0, "pool": 0, "top": 0, "bracket": 0}
	var wrong: Array[String] = []
	for one in field.count():
		var place := field.transform_of(one).origin
		if field.kind_of(one).begins_with("bracket"):
			found.bracket += 1
			continue
		if Array(trees.fallen.near(place, 40.0)).any(func(piece: int) -> bool: return trees.fallen.kind_of(piece) == "giant_trunk" and _is_on(trees.fallen.transform_of(piece), place)):
			found.top += 1
			continue
		var giants := Array(trees.near(place, 11.0)).filter(func(tree: int) -> bool: return trees.kind_of(tree) == "giant")
		for tree: int in giants:
			if not woods.has("giant"):
				woods.giant = preload("res://tools/worldgen/place_on_wood.gd")._wood(TreeField.TREES % "giant", false)
			var lies := trees.transform_of(tree)
			var back := lies.affine_inverse()
			# From beside it to the middle there is bark, and from outside to it none.
			var out := ((place - lies.origin) * Vector3(1, 0, 1)).normalized()
			if not (woods.giant as TriangleMesh).intersect_segment(back * (place + out * 14.0 + Vector3.UP * 0.4), back * (place + Vector3.UP * 0.4)).is_empty():
				wrong.append("in a root at %s" % place)
			found.root += 1
		for glade in trees.parts.glades:
			if glade.kind == "pool" and Vector2(glade.x, glade.z).distance_to(_flat(field, one)) < glade.size + 9.0:
				found.pool += 1
				if Vector2(glade.x, glade.z).distance_to(_flat(field, one)) < 0.5 * glade.size:
					wrong.append("in a pool at %s" % place)
	assert_eq(wrong, [] as Array[String])
	for where: String in found:
		assert_gt(found[where], 10, "some at a %s: %s" % [where, found])


## Whether [param place] is on top of the giant that [param lies] there, 34 m long.
static func _is_on(lies: Transform3D, place: Vector3) -> bool:
	var at := lies.affine_inverse() * place
	return at.x > 0.0 and at.x < 34.0 and at.z > -2.0 and at.z < 4.5 and at.y > 0.8


## Open land with parts and no trees, as the desert is (#415): what grows there lies over what another region has there, which stays as it is, and in a settlement only when the region names it.
func test_a_region_over_others_moves_nothing_of_theirs() -> void:
	if not _has_world() or not _make_ground("open", -600.0):
		return
	_world = "open"
	var forests := _forests()
	forests.forests = {"waste": {"seed": 9, "layers": [], "area": [[-480, -480], [100, -480], [100, 480], [-480, 480]], "parts": {"dunes": {"share": 0.5}, "garden": {"share": 0.5}}}}
	_write("waste.json", forests)
	var waste: Array[String] = ["--jobs", "2", "--godot", OS.get_executable_path(), "--forests", _scratch("waste.json")]
	var made := _run(TREES, waste)
	assert_eq(made[0], 0, made[1])
	var laid: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_scratch("open/trees/trees.json")))
	assert_eq(int(laid.count), 0, "it has parts, and no trees")
	var parts := ForestParts.of(laid, FileAccess.get_file_as_bytes(_scratch("open/trees/parts.bin")), FileAccess.get_file_as_bytes(_scratch("open/trees/glades.bin")))
	var wonders := _wonders()
	_write("wonders.json", wonders)
	waste.append_array(["--wonders", _scratch("wonders.json")])
	assert_eq(_run(BUILD, waste)[0], 0)
	var hamlet := Vector2(World.HAMLET.x, World.HAMLET.y)
	var first: WonderField = autofree(WonderField.open(_scratch("open")))
	var before := _standing(first)
	assert_eq(range(first.count()).filter(func(one: int) -> bool: return _flat(first, one).distance_to(hamlet) < World.HAMLET.z), [], "none is in the settlement while no region names it")
	wonders.kinds["column_c"] = {"tilt": 0.1}
	wonders.kinds["barrel_a"] = {"tilt": 0.1}
	wonders.sets["columns"] = {"seed": 71, "needs": {"level": [0.2, 0.5]}, "pieces": [{"kinds": {"column_c": 1}, "size": [0.8, 1.2]}]}
	wonders.sets["lost"] = {"seed": 73, "needs": {"snowy": [0.2, 0.5]}, "pieces": [{"kinds": {"column_c": 1}, "size": [3.0, 3.1]}]}
	wonders.sets["barrels"] = {"seed": 72, "pieces": [{"kinds": {"barrel_a": 1}, "size": [0.8, 1.2]}]}
	wonders.regions["waste"] = {"seed": 6, "area": {"line": [[-200, -480], [-200, 480]], "within": 270}, "forest": "waste", "over": true, "grows_in": ["hamlet"],
			"parts": {"garden": {"sets": {"columns": 14, "barrels": 6, "lost": 14}}, "*": {"sets": {"barrels": 14}}}}
	_write("wonders.json", wonders)
	var built := _run(BUILD, waste)
	assert_eq(built[0], 0, built[1])
	var field: WonderField = autofree(WonderField.open(_scratch("open")))
	var after := _standing(field)
	assert_gt(before.size(), 200)
	assert_eq(before.filter(func(one: String) -> bool: return one not in after), [], "all that was there is still there, in the same place")
	var count := {"column_c": 0, "barrel_a": 0}
	var in_hamlet := 0
	var elsewhere := 0
	var snowed := 0
	for one in field.count():
		var kind := field.kind_of(one)
		if kind in count:
			count[kind] += 1
			snowed += int(field.transform_of(one).basis.get_scale().x > 2.5)
			in_hamlet += int(_flat(field, one).distance_to(hamlet) < World.HAMLET.z)
			elsewhere += int(kind == "column_c" and parts.at(field.transform_of(one).origin) != "garden")
	assert_gt(count.column_c, 60)
	assert_gt(count.barrel_a, 60)
	assert_lt(elsewhere, 5, "each in its own part, but for the edge")
	assert_eq(snowed, 0, "a set that needs snow does not lie where there is none")
	assert_gt(in_hamlet, 0, "they grow in the settlement that their region names")
	var checked := _run(CHECK, ["--wonders", _scratch("wonders.json"), "--forests", _scratch("waste.json")])
	assert_eq(checked[0], 0, checked[1])


static func _standing(field: WonderField) -> Array:
	return range(field.count()).map(func(one: int) -> String: return "%s %s" % [field.kind_of(one), field.transform_of(one)])


## A guard tree (#460) is put where nothing is in its ring, and left out, which is said, where there is something; the ring is painted bare.
func test_a_guard_tree_has_its_ring_to_itself_or_is_left_out() -> void:
	if not _has_world():
		return
	var wonders := _wonders()
	for kind: String in ["guard_tree_b", "guard_clod"]:
		wonders.kinds[kind] = {}
	_write("guard_trees.json", {"litter": [{"kinds": {"guard_clod": 1}, "count": [6, 6], "at": [0.9, 1.0], "size": [0.8, 1.0]}],
			"trees": [{"id": "warden", "name": "The Warden", "why": "It watches.", "guards": "court", "kind": "guard_tree_b", "lies": [WARDEN.x, WARDEN.y, 180], "size": 1.1},
					{"id": "lost", "name": "The Lost One", "why": "It stands in the road.", "guards": "road", "kind": "guard_tree_b", "lies": [0, World.ROAD_Z + 6.0, 0], "size": 1.0}]})
	var built := _build(wonders)
	var checked := _run(CHECK, ["--wonders", _scratch("wonders.json")])
	DirAccess.remove_absolute(_scratch("guard_trees.json"))
	assert_eq(built[0], 0, built[1])
	assert_string_contains(built[1], "NO ROOM: the guard tree lost is left out")
	assert_eq(checked[0], 1)
	assert_string_contains(checked[1], "but for lost")
	var field: WonderField = autofree(WonderField.open(_scratch("world")))
	assert_eq(field.landmarks.map(func(one: Dictionary) -> String: return one.id), ["court", "nook", "warden"])
	var warden: Dictionary = field.landmarks[2]
	assert_eq(warden.guards, "court")
	assert_almost_eq(warden.strikes as float, 7.7, 0.01)
	assert_eq(warden.look, 180.0, "one comes from the north")
	assert_lt(warden.from[1] as float, WARDEN.y - 15.0)
	assert_eq(field.guards.size(), 0, "none moves yet")
	field.trodden_in(Rect2())
	assert_eq(field.guards.map(func(tree: GuardTree) -> String: return tree.title), ["warden"])
	assert_almost_eq(field.guards[0].reach, 7.7, 0.01)
	var inside := Array(field.near(Vector3(WARDEN.x, 0, WARDEN.y), 7.7)).map(func(piece: int) -> String: return field.kind_of(piece))
	assert_eq(inside.count("guard_tree_b"), 1)
	assert_eq(inside.count("guard_tree_b") + inside.count("guard_clod"), inside.size(), "nothing else is in it")
	assert_gt(inside.size(), 3)
	var output := []
	OS.execute(_python(), PackedStringArray(["-B", "-c", "import sys, numpy as np; sys.path.insert(0, sys.argv[1]); import guards; x = np.array([[100.0, 104.0, 111.0, 300.0]]); "
			+ "print(guards.beaten([[100.0, 0.0, 7.7]], x, 0.0 * x, lambda *_: 0.0 * x).tolist())", ProjectSettings.globalize_path("res://tools/worldgen")]), output, true)
	assert_string_contains(output[0], "[[1.0, 1.0, 0.0, 0.0]]")


## A resting place (#465) has its pieces as it lists them, and the game finds them by its id; one of which a piece has no room is left out, which is said. A gourd can stand at any place, and boil over there.
func test_a_resting_place_is_there_whole_or_is_left_out() -> void:
	if not _has_world():
		return
	var wonders := _wonders()
	for kind: String in ["bed_bush_a", "kettle_gourd_b", "rest_stone"]:
		wonders.kinds[kind] = {"tilt": 0.0}
	wonders.places[0].pieces.append({"kind": "kettle_gourd_b", "at": [WARDEN.x - 14.0, WARDEN.y], "boils": "over"})
	var pieces: Array = [{"kind": "bed_bush_a", "at": [-2, 1], "way": 20}, {"kind": "kettle_gourd_b", "at": [2, 1]}, {"kind": "rest_stone", "at": [1, -2], "way": 0, "size": 1.0}]
	_write("resting_places.json", {"places": [{"id": "nap", "name": "The Nap", "why": "One is tired.", "lies": [WARDEN.x, WARDEN.y, 90], "trodden": 4.0, "pieces": pieces},
			{"id": "drafty", "name": "The Drafty One", "why": "It stands in the road.", "lies": [0, World.ROAD_Z, 0], "trodden": 4.0, "pieces": pieces}]})
	var built := _build(wonders)
	var checked := _run(CHECK, ["--wonders", _scratch("wonders.json")])
	wonders.places[0].pieces[-1].boils = "jam"
	var wrong := _build(wonders)
	wonders.places[0].pieces[-1].boils = "over"
	wonders.kinds["failed_label"] = {"tilt": 0.0}
	wonders.places[0].pieces.append({"kind": "failed_label", "at": [WARDEN.x - 17.0, WARDEN.y]})
	var blank := _build(wonders)
	wonders.places[0].pieces[-1]["says"] = ["Given up."]
	var labelled := _build(wonders)
	DirAccess.remove_absolute(_scratch("resting_places.json"))
	assert_eq(built[0], 0, built[1])
	assert_string_contains(built[1], "NO ROOM: the resting place drafty is left out")
	assert_string_contains(checked[1], "but for drafty")
	assert_ne(wrong[0], 0)
	assert_string_contains(wrong[1], "and not jam")
	assert_ne(blank[0], 0, "a plate of brass with nothing on it (#466)")
	assert_string_contains(blank[1], "has 1 plates")
	assert_eq(labelled[0], 0, labelled[1])
	var field: WonderField = autofree(WonderField.open(_scratch("world")))
	assert_eq(field.rests.map(func(rest: Dictionary) -> String: return rest.id), ["court", "nap"])
	var bed := field.rest_plant(BedBush.BEGINS, "nap")
	assert_almost_eq(Vector2(bed.position.x, bed.position.z), WARDEN + Vector2(1, -2), Vector2(0.05, 0.05), "to the left and ahead, for who looks east")
	assert_eq((field.rest_plant(KettleGourd.BEGINS, "nap") as KettleGourd).boils, KettleGourd.GENTLY)
	assert_eq((field.rest_plant("failed_label", "court") as BrassLabel).says, PackedStringArray(["Given up."]))
	assert_eq((field.rest_plant(KettleGourd.BEGINS, "court") as KettleGourd).boils, KettleGourd.OVER)
	assert_eq(field.trodden_in(Rect2(WARDEN.x - 2, WARDEN.y - 2, 4, 4)).size(), 1)


func test_what_is_wrong_with_the_settings_is_said() -> void:
	if not _has_world():
		return
	for wrong: Array in [
		[func(wonders: Dictionary) -> void: wonders.kinds["toadstool"] = {}, "there is no toadstool"],
		[func(wonders: Dictionary) -> void: wonders.erase("places"), "wonders.json must have"],
		[func(wonders: Dictionary) -> void: wonders.sets.rings.lies = "square", "unknown square"],
		[func(wonders: Dictionary) -> void: wonders.places[0].pieces[0].kind = "oak", "unknown oak"],
		[func(wonders: Dictionary) -> void: wonders.places[0].pieces[0].at = [0, World.ROAD_Z], "of court can't stand"],
		[func(wonders: Dictionary) -> void: wonders.brackets.wood.erase("parts"), "the brackets of wood needs parts"],
		[func(wonders: Dictionary) -> void:
			wonders.regions["over"] = wonders.regions.west.duplicate(true)
			wonders.regions.over["over"] = true, "embers can't be in a region that lies over others"],
		[func(wonders: Dictionary) -> void: wonders.places[0]["cover"] = "jam", "unknown jam"],
	]:
		var wonders := _wonders()
		wrong[0].call(wonders)
		var built := _build(wonders)
		assert_ne(built[0], 0)
		assert_string_contains(built[1], wrong[1])


## Each at the end of a road, as far from the fork as the world goes, and the way that the road to it takes from the fork, in degrees from north over east (#463).
const FORK := Vector2(-200, 100)
const VILLAGES := {"northend": [Vector2(-200, -70), 0.0], "eastend": [Vector2(0, 80), 84.3], "westend": [Vector2(-450, 100), 270.0]}
const ROADS := """
import json, sys
import numpy as np
folder, at = sys.argv[1], json.load(open(sys.argv[2]))
lines, facts, first = [], [], 0
for name, (x, z) in at['ends'].items():
    a, b = np.array(at['fork'], float), np.array([x, z], float)
    long = float(np.hypot(*(b - a)))
    t = np.linspace(0.0, 1.0, int(long / 2.0) + 1)[:, None]
    line = np.column_stack([a + t * (b - a), np.full(len(t), 100.0), np.full(len(t), 3.0)])
    facts.append({'id': 'road_' + name, 'from': 'fork_1', 'to': name, 'importance': 'main', 'surface': 'earth', 'width': 3.0, 'length': long, 'count': len(line), 'first': first, 'crossings': []})
    first += len(line)
    lines.append(line)
np.save(folder + '/roads.npy', np.concatenate(lines).astype(np.float32))
json.dump({'roads': facts}, open(folder + '/roads.json', 'w'))
"""


## A signpost tree stands at a fork and tells the truth; one put there by hand says what it is told to, and the check finds a lie at a fork.
func test_a_signpost_stands_at_a_fork_and_tells_the_truth() -> void:
	if not _has_world() or not _make_ground("roads", -600.0):
		return
	_world = "roads"
	var layout := FileAccess.get_file_as_string(_scratch("layout.json"))
	var ends := {}
	var villages: Array = []
	for id: String in VILLAGES:
		var at: Vector2 = VILLAGES[id][0]
		ends[id] = [at.x, at.y]
		villages.append({"id": id, "name": id.capitalize(), "kind": "city" if id == "westend" else "town", "at": ends[id], "radius": 12})
	_write("layout.json", {"features": [], "settlements": villages})
	var output := []
	_write("ends.json", {"fork": [FORK.x, FORK.y], "ends": ends})
	assert_eq(OS.execute(_python(), PackedStringArray(["-B", "-c", ROADS, _scratch("roads/ground"), _scratch("ends.json")]), output, true), 0, "".join(output))
	var wonders := _wonders()
	wonders.regions = {}
	wonders.brackets = {}
	for kind: String in ["signpost_a", "signpost_b", "signpost_c", "signpost_old", "signpost_arm_old", "umbrella_tree_a"]:
		wonders.kinds[kind] = {"tilt": 0.0}
	wonders.places = [{"id": "contrary", "name": "The Contrary One", "from": [-440, 440], "pieces": [{"kind": "umbrella_tree_a", "at": [-440, 430], "opens": "dry"}]}]
	var built := _build(wonders)
	assert_eq(built[0], 0, built[1])
	var field: WonderField = autofree(WonderField.open(_scratch("roads")))
	field._load()
	assert_eq(field.signposts.size(), 1)
	assert_eq(field.landmarks.map(func(one: Dictionary) -> String: return one.id), ["contrary"], "that at a fork is none of the places that people know")
	assert_eq(field.umbrellas.map(func(tree: UmbrellaTree) -> String: return tree.opens), ["dry"])
	var post := field.signposts[0]
	var stands := Vector2(post.position.x, post.position.z)
	assert_lt(stands.distance_to(FORK), 11.0)
	for id: String in VILLAGES:
		var nearest := Geometry2D.get_closest_point_to_segment(stands, FORK, VILLAGES[id][0])
		assert_gt(stands.distance_to(nearest), 1.5 + 0.7, "beside the road to %s" % id)
		var branch := Array(post.says).find(id.capitalize())
		assert_gt(branch, -1, "it names %s" % id)
		assert_almost_eq(post.points[branch], VILLAGES[id][1] as float, 1.0, "along the road to %s" % id)
	assert_eq(post.says.size(), 3, "and says nothing twice")
	var checks: Array[String] = ["--wonders", _scratch("wonders.json")]
	var checked := _run(CHECK, checks)
	assert_eq(checked[0], 0, checked[1])
	var path := _scratch("roads/wonders/wonders.json")
	var facts := FileAccess.get_file_as_string(path)
	assert_string_contains(facts, '"Northend"')
	FileAccess.open(path, FileAccess.WRITE).store_string(facts.replace('"Northend"', '"Eastend"').replace('"Westend"', '"Applewick"'))
	checked = _run(CHECK, checks)
	assert_eq(checked[0], 1)
	assert_string_contains(checked[1], "along a road that does not go there")
	assert_string_contains(checked[1], "Applewick, which is no settlement")
	# By hand: the names of the fork, and what nobody checks.
	wonders.places.append({"id": "stubborn", "name": "The Stubborn One", "from": [FORK.x, FORK.y - 3.0], "pieces": [{"kind": "signpost_old", "at": [FORK.x, FORK.y + 6.0],
			"signs": {"roads": true, "arms": [{"says": "Applewick", "points": 45, "arm": "signpost_arm_old"}]}}]})
	built = _build(wonders)
	assert_eq(built[0], 0, built[1])
	field = autofree(WonderField.open(_scratch("roads")))
	field._load()
	assert_eq(field.signposts.size(), 1, "in the place of the other")
	assert_eq(field.signposts[0].says.size(), 4)
	assert_true("Northend" in field.signposts[0].says and "Applewick" in field.signposts[0].says)
	checked = _run(CHECK, checks)
	assert_eq(checked[0], 0, checked[1])
	wonders.places[1].pieces[0].signs = {"arms": [{"says": "Applewick"}]}
	built = _build(wonders)
	assert_eq(built[0], 2)
	assert_string_contains(built[1], "an arm of stubborn needs points")
	FileAccess.open(_scratch("layout.json"), FileAccess.WRITE).store_string(layout)
