extends "res://tests/assets/worldgen_trees_test.gd"
## The houses of the towns (#493; docs/design/world-building.md, "The towns"): tools/worldgen/build_towns.py stands each on the ground that is there, digs as little as it can, and says so when one would stand
## in something. The ground's regions and the meadows take along what it dug. On the kilometre that worldgen_trees_test.gd makes, never on the continent.

const TOWNS := "res://tools/worldgen/build_towns.py"
const HouseParts := preload("res://tools/houses/house_parts.gd")
const Finish := preload("res://tools/worldgen/finish_towns.gd")
## Prints of the world argv[2] how much of the ground is dug, at most and how far from the first house.
const ASK := """
import json, os, sys
sys.path.insert(0, sys.argv[1])
import numpy as np, grids, tiles, towns
folder = sys.argv[2]
ground, facts = tiles.Tiles.built(os.path.join(folder, 'ground'))
built = towns.Built(folder, facts['input'])
grid = grids.Grid(-400.0, -100.0, 2.0, 351)
dug = built.dug_at(grid)
x, z = grid.places()
height = towns.Dug(ground, built).read(grid)
house = built.towns[0][0]['houses'][0]
away = np.hypot(x - house['at'][0], z - house['at'][2])
print(json.dumps({'most': float(dug.min()), 'raised': float(dug.max()), 'far': float(away[dug < 0].max()) if (dug < 0).any() else 0.0,
                  'over': float((height - house['at'][1])[away < 4.5].max()), 'same': bool(np.allclose(height, ground.read(grid) + dug, equal_nan=True))}))
"""


func before_all() -> void:
	# The land of the hamlet goes up and down.
	swells = 3.0
	super()


func _settings(houses: Array, town := "hamlet") -> void:
	OS.execute("rm", PackedStringArray(["-rf", _scratch("towns")]))
	DirAccess.make_dir_recursive_absolute(_scratch("towns"))
	if not houses.is_empty():
		_write("towns/%s.json" % town, {"houses": houses})


func _stand(world: String, only: Array[String] = []) -> Array:
	var output := []
	var code := OS.execute("python3", PackedStringArray(["-B", ProjectSettings.globalize_path(TOWNS), "--world", _scratch(world), "--layout", _scratch("layout.json"), "--towns", _scratch("towns"),
			"--forests", _scratch("forests.json"), "--godot", OS.get_executable_path()] + with_only(only)), output, true)
	return [code, "".join(output)]


func _ask(world: String) -> Dictionary:
	var output := []
	assert_eq(OS.execute(_python(), PackedStringArray(["-B", "-c", ASK, ProjectSettings.globalize_path("res://tools/worldgen"), _scratch(world)]), output, true), 0, "".join(output))
	return JSON.parse_string(output[0].strip_edges().split("\n")[-1])


func _town(world: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(_scratch(world).path_join("towns/hamlet.json")))


func test_a_house_stands_on_the_ground_that_is_there() -> void:
	if not _has_world():
		return
	_write("forests.json", {"kinds": {}})
	_settings([{"house": "hobday", "at": [HAMLET.x, HAMLET.y], "faces": 90}])
	var built := _stand("world")
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	var house: Dictionary = _town("world").houses[0]
	assert_eq(house.id, "hobday")
	var turned := Basis(Vector3.UP, float(house.turn)) * Vector3.BACK
	assert_almost_eq(turned, Vector3.RIGHT, Vector3.ONE * 0.001, "its front looks to the east")
	var facts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_scratch("world/towns/hobday.json")))
	assert_eq(facts.called, "Hobday's")
	assert_eq(facts.exits.size(), 2)
	assert_gt(facts.lines.size(), 4, "its walls have a foot")
	var found := _ask("world")
	assert_lt(found.over, 0.2, "no earth stands higher than its floors: %s" % found)
	assert_eq(found.raised, 0.0, "nothing is raised for it")
	assert_lt(found.far, 25.0, "and what is dug is at the house")
	assert_true(found.same)
	var towns: Towns = autofree(Towns.open(_scratch("world")))
	assert_eq(towns.houses.size(), 1)
	var way := towns.houses[0].before_door()[1]
	assert_almost_eq(way, Vector2.LEFT, Vector2.ONE * 0.001, "who comes looks at its front")

	var files := ["towns.json", "hamlet.json", "hamlet_dug.bin", "hobday.json"].map(func(file: String) -> String: return _scratch("world/towns").path_join(file))
	var once: Array = files.map(FileAccess.get_md5)
	var again := _stand("world")
	assert_eq(again[0], 0)
	assert_false(again[1].contains("cut hobday"), "a house that is as it was is not cut again")
	assert_string_contains(again[1], "nothing else has to be built again")
	assert_eq(files.map(FileAccess.get_md5), once, "the same again")
	assert_eq(_stand("world", ["x1z0"])[0], 0)
	assert_eq(files.map(FileAccess.get_md5), once, "and with a tile alone")
	assert_string_contains(_stand("world", ["x9z1"])[1], "there is no such tile")


func test_where_it_is_steep_a_little_is_dug() -> void:
	if not _has_world():
		return
	_write("forests.json", {"kinds": {}})
	# On the side of a swell.
	var steepest := Vector2.ZERO
	var most := 0.0
	for x in range(-160, -80, 4):
		for z in range(180, 260, 4):
			var slope := Vector2(cos(x / 37.0) * cos(z / 41.0) / 37.0, sin(x / 37.0) * sin(z / 41.0) / 41.0).length()
			if slope > most and Vector2(x - HAMLET.x, z - HAMLET.y).length() < HAMLET.z - 10.0:
				most = slope
				steepest = Vector2(x, z)
	_settings([{"house": "hobday", "at": [steepest.x, steepest.y], "faces": 45}])
	var built := _stand("world")
	assert_eq(built[0], 0, built[1])
	if built[0] != 0:
		return
	assert_string_contains(built[1], "is dug away")
	assert_string_contains(built[1], "build the regions and the meadows again")
	var found := _ask("world")
	assert_between(float(found.most), -2.5, -0.05, "%s" % found)
	assert_lt(found.over, 0.2, "no earth in its rooms")
	assert_true(FileAccess.file_exists(_scratch("world/towns/hobday_foot.scn")), "and its walls go down to where the ground is lowest")
	# Without its file the ground is to be as it was.
	_settings([])
	built = _stand("world")
	assert_eq(built[0], 0, built[1])
	assert_string_contains(built[1], "build the regions and the meadows again")
	assert_false(DirAccess.dir_exists_absolute(_scratch("world/towns")))
	assert_null(Towns.open(_scratch("world")))


## A house that is half in the ground (#579): it stands that much lower, and a yard is dug before it also where the land is flat.
func test_a_house_is_sunk_into_a_bank() -> void:
	if not _has_world():
		return
	_write("forests.json", {"kinds": {}})
	_settings([{"house": "hobday", "at": [HAMLET.x, HAMLET.y], "faces": 90}])
	assert_eq(_stand("world")[0], 0)
	var before := float(_town("world").houses[0].at[1])
	_settings([{"house": "hobday", "at": [HAMLET.x, HAMLET.y], "faces": 90, "sunk": 0.9}])
	var built := _stand("world")
	assert_eq(built[0], 0, built[1])
	assert_string_contains(built[1], "is dug away")
	assert_almost_eq(float(_town("world").houses[0].at[1]), before - 0.9, 0.3, "as it may have been dug a little already")
	var found := _ask("world")
	assert_lt(float(found.most), -0.5, "%s" % found)
	assert_lt(found.over, 0.2, "no earth in its rooms")
	for wrong: Dictionary in [{"sunk": 3.0}, {"sunk": 0.9, "over": 1.0}]:
		_settings([{"house": "hobday", "at": [HAMLET.x, HAMLET.y], "faces": 90}.merged(wrong)])
		built = _stand("world")
		assert_ne(built[0], 0)
		assert_string_contains(built[1], "\"sunk\"")
	_settings([])
	_stand("world")


func test_what_it_would_stand_in_is_said() -> void:
	if not _has_world():
		return
	_write("forests.json", {"kinds": {}})
	var at := [HAMLET.x, HAMLET.y]
	for wrong: Array in [
		[[{"house": "palace", "at": at, "faces": 0}], "hamlet", "no house palace"],
		[[{"house": "hobday", "at": at}], "hamlet", "faces"],
		[[{"house": "hobday", "at": [HAMLET.x + 200, HAMLET.y], "faces": 0}], "hamlet", "outside the land"],
		[[{"house": "hobday", "at": at, "faces": 0}], "atlantis", "no settlement atlantis"],
		[[{"house": "hobday", "at": at, "faces": 0}, {"house": "hobday", "at": at, "faces": 0}], "hamlet", "two hobday"],
		[[{"house": "hobday", "at": at, "faces": 0}, {"house": "hobday", "id": "second", "at": [HAMLET.x + 6, HAMLET.y], "faces": 0}], "hamlet", "the house hobday"],
	]:
		_settings(wrong[0], wrong[1])
		var built := _stand("world")
		assert_eq(built[0], 2, wrong[2])
		assert_string_contains(built[1], wrong[2])
		assert_false(built[1].contains("Traceback"), built[1])


func test_none_stands_on_a_road_or_in_water() -> void:
	if not _has_world():
		return
	_write("forests.json", {"kinds": {}})
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_scratch("layout.json")))
	layout.settlements[0].radius = 600
	_write("layout.json", layout)
	for one: Array in [[ROAD_Z + 5.0, "a road"], [BROOK_Z, "the water"]]:
		_settings([{"house": "hobday", "at": [-60, one[0]], "faces": 180}])
		var built := _stand("world")
		assert_eq(built[0], 2, one[1])
		assert_string_contains(built[1], one[1])
	layout.settlements[0].radius = HAMLET.z
	_write("layout.json", layout)


## Steps go down to the ground before a door, and stones under a wall, only where the ground is lower than the house was built for.
func test_the_foot_goes_as_far_down_as_the_ground() -> void:
	var facts := {"lines": [{"line": [[-4, 3], [4, 3]], "way": [0, 1]}], "exits": [{"at": [0, 4.2], "way": [0, 1]}]}
	assert_null(HouseParts.foot(facts, func(_at: Vector2) -> float: return 0.0, 1), "on level ground it needs none")
	var foot: Node3D = autofree(HouseParts.foot(facts, func(_at: Vector2) -> float: return -0.9, 1))
	assert_not_null(foot)
	var stones := (foot.get_node(^"Stones") as MeshInstance3D).mesh.get_aabb()
	assert_between(stones.position.y, -1.4, -0.95, "they go on into the ground")
	assert_lt(stones.end.y, HouseParts.OWN_STEP, "and stay under what the house has itself")
	var tops := []
	for node in foot.get_children():
		if node is StaticBody3D:
			var box := (node.get_child(0) as CollisionShape3D).shape as BoxShape3D
			tops.append(node.position.y + box.size.y / 2.0)
	assert_eq(tops.size(), 5)
	var from := HouseParts.OWN_STEP
	for top: float in tops:
		assert_almost_eq(from - top, HouseParts.STEP.x, 0.001, "each is as high as one steps")
		from = top
	assert_lt(from + 0.9, HouseParts.STEP_OVER)


## Of the ground round a house, straight between its places.
## Before a door of two leaves there is a ramp, with flat sides that were never meant to be seen.
func test_a_ramp_gets_stones_at_its_sides() -> void:
	var facts := {"lines": [], "exits": [{"at": [0.0, 1.7], "way": [0.0, 1.0], "ramp": 2.8}]}
	assert_null(HouseParts.foot(facts, func(_at: Vector2) -> float: return 0.0, 1), "on level ground they are in it")
	var foot: Node3D = autofree(HouseParts.foot(facts, func(_at: Vector2) -> float: return -0.6, 1))
	var box := (foot.get_node(^"Stones") as MeshInstance3D).mesh.get_aabb()
	assert_almost_eq(box.position.z, 0.1, 0.1, "from the wall on")
	assert_between(box.end.y, 0.15, 0.4, "as high as the ramp is there")
	assert_lt(box.position.y, -0.6)
	assert_gt(box.size.x, 2.8, "and the steps before it are as wide")


func test_the_ground_is_read_between_its_places() -> void:
	var ground := {"x": -1.0, "z": -1.0, "cell": 1.0, "count": 3, "heights": [0, 1, 2, 0, 1, 2, 0, 1, 2]}
	assert_almost_eq(Finish.height_in(Vector2(0.25, 0.4), ground), 1.25, 0.001)
	assert_almost_eq(Finish.height_in(Vector2(9, 0), ground), 2.0, 0.01, "past its edge it goes on level")


## A box with that middle and size, as part of a surface made of [param material].
func _box_into(made: ArrayMesh, material: String, boxes: Array) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for box: AABB in boxes:
		var mesh := BoxMesh.new()
		mesh.size = box.size
		tool.append_from(mesh, 0, Transform3D(Basis.IDENTITY, box.get_center()))
	var arrays := tool.commit_to_arrays()
	var count: int = arrays[Mesh.ARRAY_VERTEX].size()
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray(range(count).map(func(_i: int) -> Color: return Color(0.2, 0.9, 0.0, 0.5)))
	arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array(range(count).map(func(_i: int) -> Vector2: return Vector2.ZERO))
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	made.surface_set_material(made.get_surface_count() - 1, load("res://assets/houses/%s.tres" % material))


func _leaf(door: HouseDoor, called: String, paint: Color, middle: Vector3, raised: float) -> void:
	var leaf := AnimatableBody3D.new()
	leaf.name = called
	door.add_child(leaf)
	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	mesh.mesh = ArrayMesh.new()
	# Boards 6 cm thick, a ledge behind them, and before them what is raised.
	_box_into(mesh.mesh, "inside_paint", [AABB(middle + Vector3(-0.55, -1.2, -0.03), Vector3(1.1, 2.4, 0.06)), AABB(middle + Vector3(-0.5, 0.0, -0.06), Vector3(1.0, 0.16, 0.03))]
			+ ([AABB(middle + Vector3(-0.2, 0.2, 0.03), Vector3(0.4, 0.4, raised))] if raised > 0.0 else []))
	mesh.set_instance_shader_parameter(&"paint", paint)
	leaf.add_child(mesh)
	var solid := CollisionShape3D.new()
	solid.name = "Shape"
	solid.shape = BoxShape3D.new()
	solid.position = middle
	leaf.add_child(solid)


## A house of one room and two doors to outside, which look along +z: a wide one with two leaves, and one with something raised on it, in a colour of its own. With a sign, and an outside mesh.
func _house_with_doors() -> House:
	var house := House.new()
	var outside := MeshInstance3D.new()
	outside.name = "Outside"
	outside.mesh = ArrayMesh.new()
	_box_into(outside.mesh, "outside_boards", [AABB(Vector3(-4, 0, -4), Vector3(8, 3, 3.9))])
	outside.set_instance_shader_parameter(&"paint", Color.RED)
	house.add_child(outside)
	var sign_ := Label3D.new()
	sign_.name = "Sign"
	house.add_child(sign_)
	var body := Node3D.new()
	body.name = "Body"
	house.add_child(body)
	var solid := CollisionShape3D.new()
	solid.shape = ConcavePolygonShape3D.new()
	(solid.shape as ConcavePolygonShape3D).set_faces((outside.mesh as ArrayMesh).get_faces())
	body.add_child(solid)
	var doors := Node3D.new()
	doors.name = "Doors"
	house.add_child(doors)
	for x: float in [-2.0, 2.0]:
		var door := HouseDoor.new()
		door.name = "Wide" if x < 0.0 else "Raised"
		door.position = Vector3(x, 0.4, 0.0)
		door.leads = PackedStringArray(["", "hall"])
		door.way = Vector3.FORWARD
		doors.add_child(door)
		var use := Node3D.new()
		use.name = "Use"
		door.add_child(use)
		if x < 0.0:
			_leaf(door, "Leaf", Color.RED, Vector3(0.55, 1.2, 0.0), 0.0)
			_leaf(door, "Other", Color.RED, Vector3(-0.55, 1.2, 0.0), 0.0)
			(door.get_node(^"Other") as Node3D).position.x = 2.2
		else:
			_leaf(door, "Leaf", Color.BLUE, Vector3(0.55, 1.2, 0.0), 0.3)
	for node in house.find_children("*", "", true, false):
		node.owner = house
	return house


## [how much of a leaf, in hundredths of a square metre, looks outwards, how many triangles inwards]; and what it is made of goes into [param materials].
func _seen(mesh: Mesh, materials := []) -> Array:
	var faces := mesh.get_faces()
	var area := 0.0
	var back := 0
	for i in range(0, faces.size(), 3):
		# Of Godot's triangles the front is where the corners go round with the clock.
		var normal := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i])
		if normal.normalized().z > 0.9:
			area += normal.length() / 2.0
		elif normal.normalized().z < -0.9:
			back += 1
	for surface in mesh.get_surface_count():
		materials.append(mesh.surface_get_material(surface).resource_path.get_file())
	return [roundi(area * 100.0), back]


func test_every_leaf_of_a_door_has_an_outer_side() -> void:
	var house := _house_with_doors()
	var from_afar: Node3D = autofree(HouseParts.afar(house))
	var outside: Node3D = autofree(HouseParts.outside(house))
	# Boards of 1.1 x 2.4 m, the hidden side of the ledge on them (16), and what is raised on them (16).
	var shown: MeshInstance3D = outside.get_node(^"Leaves")
	assert_eq(_seen(shown.mesh), [560, 0], "both leaves of the wide door, and nothing of their other side")
	assert_eq(shown.get_instance_shader_parameter(&"paint"), Color.RED)
	assert_almost_eq(shown.mesh.get_aabb().size.x, 2.2, 0.01, "each where it hangs")
	assert_eq(shown.get_child_count(), 1)
	var blue := shown.get_child(0) as MeshInstance3D
	assert_eq(_seen(blue.mesh), [296, 0], "and that of the other one, with what is raised on it")
	assert_eq(blue.get_instance_shader_parameter(&"paint"), Color.BLUE, "in its own colour")
	var far_ones := from_afar.get_node(^"Walls").get_children()
	assert_eq(far_ones.map(func(node: Node) -> Variant: return node.get_instance_shader_parameter(&"paint")), [Color.BLUE], "from afar too")
	assert_true(from_afar.has_node(^"Sign"), "what else is outside is there from afar")
	for part: Node3D in [from_afar, outside]:
		for node: GeometryInstance3D in part.find_children("*", "GeometryInstance3D", true, false):
			assert_eq(node.layers, House.OUTER_LAYER, "the light of the rooms leaves out %s" % node.name)

	var rooms: House = autofree(HouseParts.inside(house))
	assert_false(rooms.has_node(^"Sign"), "and once")
	for path: String in ["Wide/Leaf", "Wide/Other", "Raised/Leaf"]:
		var leaf := rooms.get_node("Doors/" + path)
		var materials := []
		var outer: MeshInstance3D = leaf.get_node(^"Outer")
		assert_eq(_seen(outer.mesh, materials), [296 if path == "Raised/Leaf" else 280, 0], path)
		assert_eq(materials, ["outside_paint.tres"], path)
		assert_eq(outer.owner, rooms)
		var inner: Array = _seen((leaf.get_node(^"Mesh") as MeshInstance3D).mesh)
		assert_eq(inner[0], 0, "%s: the side of the room has none of it" % path)
		assert_gt(inner[1], 0)


## Seen from afar the rooms are not there, but dark walls are, and they may not come through a roof that is lower than the windows. The sides of a door's opening are of the rooms too.
func test_from_afar_nothing_of_the_rooms_sticks_out() -> void:
	var house: House = autofree(_house_with_doors())
	var inside := MeshInstance3D.new()
	inside.name = "Inside"
	inside.mesh = ArrayMesh.new()
	# A roof that comes down to 1 m on the left, from 5 m on the right; and the side of the opening of the door "Raised", with a post behind the leaf.
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3(0.4, -0.9, 0.0))
	tool.set_color(Color.WHITE)
	tool.set_uv2(Vector2.ZERO)
	for at: Vector3 in [Vector3(-4, 1, -4), Vector3(4, 5, -4), Vector3(4, 5, 0), Vector3(-4, 1, -4), Vector3(4, 5, 0), Vector3(-4, 1, 0)]:
		tool.add_vertex(at)
	tool.index()
	var roof := tool.commit_to_arrays()
	(inside.mesh as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, roof)
	inside.mesh.surface_set_material(0, load("res://assets/houses/inside_boards.tres"))
	_box_into(inside.mesh, "inside_timber", [AABB(Vector3(1.96, 0.4, 0.05), Vector3(0.02, 2.4, 0.2)), AABB(Vector3(1.96, 0.4, -0.5), Vector3(0.02, 2.4, 0.2))])
	house.add_child(inside)
	house.rooms = [{"id": "hall", "box": AABB(Vector3(-4, 0.4, -4), Vector3(8, 4.0, 4)), "outline": PackedVector2Array([Vector2(-4, -4), Vector2(4, -4), Vector2(4, 0), Vector2(-4, 0)]), "firelight": 0.0, "daylight": 0.5}]
	for door in house.doors():
		door.size = Vector3(1.1, 2.4, 0.06)
		(door.get_node(^"Use") as Node3D).position.x = 0.55
	var from_afar: Node3D = autofree(HouseParts.afar(house))
	var dark := (from_afar.get_node(^"Dark") as MeshInstance3D).mesh.get_faces()
	assert_gt(dark.size(), 100)
	var highest := -INF
	for at in dark:
		if at.y > 3.0 + at.x * 0.5 and absf(at.z) > 0.25:
			fail_test("it is under the roof, not at %s" % at)
			return
		highest = maxf(highest, at.y)
	assert_gt(highest, 2.7, "and as high as the doors, where there is room")
	var outside: Node3D = autofree(HouseParts.outside(house))
	var sides := outside.find_children("*", "MeshInstance3D", true, false).filter(func(node: MeshInstance3D) -> bool:
		return range(node.mesh.get_surface_count()).any(func(i: int) -> bool: return node.mesh.surface_get_material(i).resource_path.ends_with("outside_timber.tres")))
	assert_eq(sides.size(), 1, "one sees the side of its opening")
	assert_eq(sides[0].get_instance_shader_parameter(&"paint"), Color.BLUE, "that of its own door")
	assert_almost_eq((sides[0].mesh as Mesh).get_aabb().position.z, -0.03, 0.05, "and not what is behind the leaf")


## A room upstairs can have a door to the stair outside, and one onto a gallery.
func test_a_stair_outside_goes_to_one_door() -> void:
	var house := _house_with_doors()
	for door in house.doors():
		door.position.y = 3.4
		(door.get_node(^"Use") as Node3D).position.x = 0.55
	assert_eq(HouseParts.measure(house).exits, [], "one doesn't get there")
	house.outside_stairs = [{"to": "hall", "foot": Vector3(3.4, 0.0, 0.7), "top": Vector3(3.4, 3.4, -3.0)}]
	var exits: Array = HouseParts.measure(house).exits
	house.free()
	assert_eq(exits.size(), 1)
	assert_almost_eq(float(exits[0].at[0]), 3.4, 0.01)
	assert_between(float(exits[0].at[1]), -0.15, 0.3, "where the lowest of what is solid is, not a step before it")
	assert_almost_eq(float(exits[0].door[0]), 2.55, 0.01, "the nearest to its top")
