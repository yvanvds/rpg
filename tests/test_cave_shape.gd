extends GutTest
## The shape of a cave (scripts/world/cave_shape.gd, #383) in a made-up hillside, without a world: its rock is
## whole and faces the air, the ground is open only at its mouth, and the numbers that the game goes by fit it.

## Of a slope of 31 degrees that begins at x = 0 and goes up to the east.
const SLOPE := 0.6
const BASE := 20.0

var _shape: CaveShape


static func height_at(at: Vector3) -> float:
	return BASE + maxf(at.x, 0.0) * SLOPE


static func data() -> Dictionary:
	return {"id": "small", "name": "Small", "mouth": [1.0, -6.0], "heading": 90,
		"way": [[0, 0, 0, 3.4, 3.0], [6, 0, -0.4, 3.0, 2.8], [12, 1, -1.6, 2.0, 2.5], [14, 7, -2.4, 2.2, 2.5], [19, 11, -3.0, 3.0, 3.0]],
		"chambers": [{"at": [24, 12, -3.0], "across": 16, "high": 7}], "daylight": 12, "lamps": [[24, 6, 1]]}


func before_all() -> void:
	_shape = CaveShape.new(data())
	_shape.look_at_ground(height_at)
	_shape.build()


func test_its_place_is_on_the_ground_at_its_mouth() -> void:
	assert_eq(_shape.problem, "")
	assert_almost_eq(_shape.place.origin, Vector3(1.0, BASE + 0.6, -6.0), Vector3.ONE * 0.01)
	var ahead := _shape.place.basis * Vector3.FORWARD
	assert_almost_eq(ahead, Vector3.RIGHT, Vector3.ONE * 0.001, "it goes in to the east")


func test_the_ground_is_open_at_the_mouth_alone() -> void:
	assert_between(_shape.holes.size(), 1, 6)
	for hole in _shape.holes:
		assert_ne(Vector2(fposmod(hole.x, 4.0), fposmod(hole.z, 4.0)), Vector2.ZERO, "only the nearest level of detail has that vertex")
		assert_lt(hole.distance_to(Vector3(4, 0, -6)), 8.0)


func test_the_rock_is_whole_and_faces_the_air() -> void:
	var vertices: PackedVector3Array = _shape.arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = _shape.arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = _shape.arrays[Mesh.ARRAY_INDEX]
	assert_gt(vertices.size(), 1000)
	var edges := {}
	for i in range(0, indices.size(), 3):
		for corner in 3:
			var edge := Vector2i(indices[i + corner], indices[i + (corner + 1) % 3])
			edges[edge] = edges.get(edge, 0) + 1
	var open := 0
	for edge: Vector2i in edges:
		if edges.get(Vector2i(edge.y, edge.x), 0) == edges[edge]:
			continue
		open += 1
		for end: int in [edge.x, edge.y]:
			var at := _shape.place * vertices[end]
			if at.y > height_at(at) - 0.2:
				fail_test("the rock ends in sight at %s, %.2f m above the ground" % [at, at.y - height_at(at)])
				return
	assert_gt(open, 0, "round the mouth it ends under the ground")
	var floors := 0
	var roofs := 0
	var wrong := 0
	for i in vertices.size():
		var section := _shape.section_at(vertices[i].x, vertices[i].z)
		if section.chamber and section.out < 0.5:
			var is_floor := vertices[i].y < section.floor + 1.0
			floors += int(is_floor)
			roofs += int(not is_floor)
			wrong += int(normals[i].y < 0.5 if is_floor else normals[i].y > 0.0)
	assert_gt(mini(floors, roofs), 200, "the chamber has a floor and a roof")
	assert_lt(wrong, (floors + roofs) / 50, "which face each other, but for a fold here and there")


func test_the_rock_covers_the_edge_of_the_hole() -> void:
	for change: Array in [[1.0, -6.0, 1], [2.1, -5.2, 5], [0.3, -7.4, 9], [3.0, -4.1, 12]]:
		var other := data()
		other.mouth = [change[0], change[1]]
		other.seed = change[2]
		var shape := CaveShape.new(other)
		shape.look_at_ground(height_at)
		shape.build()
		assert_between(lowest_over_edge(shape, height_at), 0.02, 0.5, "metres of rock over the ground there, with the mouth at %s" % [change])


## The least that the rock stands over the ground where that ends at the hole. A cell of the ground with one vertex gone may keep the
## half at the other side or not: the rock has to cover that half too.
static func lowest_over_edge(shape: CaveShape, ground: Callable) -> float:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, shape.arrays)
	var rock := mesh.generate_triangle_mesh()
	var gone := {}
	for hole in shape.holes:
		gone[Vector2i(roundi(hole.x / 2.0), roundi(hole.z / 2.0))] = true
	var cells := {}
	for hole: Vector2i in gone:
		for beside: Vector2i in [Vector2i.ZERO, Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1)]:
			cells[hole + beside] = true
	var places := PackedVector2Array()
	for cell: Vector2i in cells:
		var corners: Array[Vector2i] = [cell, cell + Vector2i(1, 0), cell + Vector2i(1, 1), cell + Vector2i(0, 1)]
		var left := corners.filter(func(corner: Vector2i) -> bool: return not gone.has(corner))
		for i in 4:
			if corners[i] in left and corners[(i + 1) % 4] in left:
				for step in 9:
					places.append(Vector2(corners[i]).lerp(Vector2(corners[(i + 1) % 4]), step / 8.0) * 2.0)
		if left.size() == 3:
			for z in 9:
				for x in 9:
					var at := Vector2(cell) + Vector2(x, z) / 8.0
					var corner: Vector2i = corners.filter(func(one: Vector2i) -> bool: return gone.has(one))[0]
					if absf(at.x - corner.x) + absf(at.y - corner.y) >= 1.0:
						places.append(at * 2.0)
	var lowest := INF
	var back := shape.place.affine_inverse()
	for at in places:
		var height: float = ground.call(Vector3(at.x, 0, at.y))
		var hit := rock.intersect_ray(back * Vector3(at.x, height + 40.0, at.y), Vector3.DOWN)
		lowest = minf(lowest, (shape.place * hit.position).y - height if hit else -INF)
	return lowest


func test_the_floor_and_the_daylight() -> void:
	assert_almost_eq(_shape.floor_at(Vector3(12, 0, -24)), -3.0, 0.01, "in the chamber")
	assert_almost_eq(_shape.floor_at(Vector3(12, -9, -24)), -3.0, 0.01, "also for who fell through it")
	assert_true(is_nan(_shape.floor_at(Vector3(12, 12, -24))), "and not on the hill over it")
	assert_true(is_nan(_shape.floor_at(Vector3(-12, 0, -24))), "nor in the rock beside it")
	assert_eq(_shape.daylight_at(Vector3.ZERO), 1.0)
	assert_eq(_shape.daylight_at(Vector3(12, 0, -24)), 0.0)
	var before := 1.0
	for metres in range(0, 14):
		assert_true(_shape.daylight_along(metres) <= before)
		before = _shape.daylight_along(metres)


func test_a_cave_that_cannot_be_there_says_why() -> void:
	var nowhere := CaveShape.new(data())
	nowhere.look_at_ground(func(_at: Vector3) -> float: return NAN)
	assert_string_contains(nowhere.problem, "no ground")
	var buried := data()
	for point: Array in buried.way:
		point[2] -= 30.0
	var under := CaveShape.new(buried)
	under.look_at_ground(height_at)
	assert_string_contains(under.problem, "does not come out")
