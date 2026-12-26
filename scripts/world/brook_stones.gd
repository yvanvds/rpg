class_name BrookStones
extends Node3D
## The stones of the steep brooks (#367; docs/design/world-building.md, "The steep brooks"): those that
## the water falls over and between, and those that lie beside it. Where each lies, how large it
## is and how it lies is worked out by tools/worldgen/torrents.py, with the water. And the boulders of the
## rapids (#374; rapids.py), in a file of their own: larger and fewer, and seen from farther away.
##
## There are hundreds of thousands, so none are read before the camera is near. Each square of them
## is a MultiMesh for each shape, with fewer triangles farther away.
##
## The larger ones have collision round the [member walker] (#371), whom [method make_solid] names: in blocks
## smaller than the squares, each made a second or more before one can be there, and what is near at
## once, before the walker's own step. So they are also there for someone who is put somewhere else.

const MATERIAL := "res://scenes/world/brook_stone_material.tres"
## Metres from the camera up to where they are drawn, and up to where they have all their triangles; and the same for boulders.
const END := 110.0
const NEAR := 26.0
const END_OF_BOULDERS := 900.0
const NEAR_OF_BOULDERS := 40.0
## The numbers of each stone in the file: those of a MultiMesh with custom data.
const NUMBERS := 16
## How often the sides of a stone's first shape are divided, near and far.
const DIVIDED := [3, 1]
## How many squares are read in a frame, so that none takes long.
const A_FRAME := 2
## Metres that a stone stands out of the ground, from which on one can't walk through it: about as much as the player
## steps up ([member Player.max_step_height]). Over a smaller one one walks as if it were not there.
const SOLID_FROM := 0.3
## The part of a square's side that a block of solid stones has.
const BLOCKS := 4
## Metres from the walker to the edge of a block up to which it is solid, one more in each step, and up to
## which it always is.
const SOLID_WITHIN := 14.0
const SOLID_AT_ONCE := 3.0

## Who can bump against the stones, or null.
var walker: Node3D

## Metres from the camera up to where these are drawn, and up to where they have all their triangles.
var end := END
var near := NEAR

var _path := ""
## The square (column, row) -> where it is in the file: its first stone, and how many it has of each shape.
var _squares: Dictionary[Vector2i, PackedInt32Array] = {}
var _shown: Dictionary[Vector2i, Node3D] = {}
var _cell := 32.0
var _start := 0
## For each shape: its mesh near and far.
var _meshes: Array[Array] = []
var _terrain: Terrain3D
## For each shape: its corners, for the collision.
var _corners: Array[PackedVector3Array] = []
## The block (column, row) -> its solid stones, or null where it has none.
var _solid: Dictionary[Vector2i, StaticBody3D] = {}
## The numbers of the squares that have solid blocks: each has several.
var _numbers: Dictionary[Vector2i, Array] = {}


## The boulders of the rapids, as [method open] gives the stones of the brooks.
static func open_boulders(path: String, facts: Dictionary) -> BrookStones:
	var boulders := open(path, facts)
	if boulders != null:
		boulders.name = "Boulders"
		boulders.end = END_OF_BOULDERS
		boulders.near = NEAR_OF_BOULDERS
	return boulders


## The stones of the file at [param path], as water.json describes them in [param facts]; null if there are none.
static func open(path: String, facts: Dictionary) -> BrookStones:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or int(facts.get("squares", 0)) == 0:
		return null
	var stones := BrookStones.new()
	stones.name = "Stones"
	stones._path = path
	stones._cell = facts.cell
	var shapes := int(facts.shapes)
	var row := 3 + shapes
	var index := file.get_buffer(int(facts.squares) * row * 4).to_int32_array()
	stones._start = file.get_position()
	for i in range(0, index.size(), row):
		stones._squares[Vector2i(index[i], index[i + 1])] = index.slice(i + 2, i + row)
	for shape in shapes:
		stones._meshes.append(DIVIDED.map(func(times: int) -> ArrayMesh: return rock(shape, times)))
	return stones


## Gives the larger stones on [param terrain] collision round [param who].
func make_solid(terrain: Terrain3D, who: Node3D) -> void:
	_terrain = terrain
	walker = who
	# Before the walker's own step.
	process_physics_priority = who.process_physics_priority - 1
	for of_shape in _meshes:
		_corners.append(of_shape[-1].surface_get_arrays(0)[Mesh.ARRAY_VERTEX])


func _physics_process(_delta: float) -> void:
	if walker != null:
		solidify_near(walker.global_position, 1)


## Has the larger stones round [param place] solid: at once those that one could soon reach, and of the others
## at most [param most] blocks more. Forgets those far from it.
func solidify_near(place: Vector3, most := 1 << 30) -> void:
	var size := _cell / BLOCKS
	var here := Vector2(place.x, place.z)
	for block: Vector2i in _solid.keys():
		if _to_block(block, here) > SOLID_WITHIN + size:
			if _solid[block] != null:
				_solid[block].queue_free()
			_solid.erase(block)
	var first := Vector2i(((here - Vector2.ONE * SOLID_WITHIN) / size).floor())
	var last := Vector2i(((here + Vector2.ONE * SOLID_WITHIN) / size).floor())
	var missing := []
	for row in range(first.y, last.y + 1):
		for column in range(first.x, last.x + 1):
			var block := Vector2i(column, row)
			var away := _to_block(block, here)
			if away < SOLID_WITHIN and block not in _solid and Vector2i((Vector2(block) / BLOCKS).floor()) in _squares:
				missing.append([away, block])
	missing.sort()
	for found: Array in missing:
		if found[0] > SOLID_AT_ONCE:
			most -= 1
			if most < 0:
				break
		_solid[found[1]] = _solid_block(found[1])
	for square: Vector2i in _numbers.keys():
		if _away(square, here) > SOLID_WITHIN + 2 * _cell:
			_numbers.erase(square)


## Metres from [param place] to the edge of a block.
func _to_block(block: Vector2i, place: Vector2) -> float:
	var corner := Vector2(block) * _cell / BLOCKS
	return place.distance_to(place.clamp(corner, corner + Vector2.ONE * _cell / BLOCKS))


## A body with the larger stones whose middle is in that block, or null if there are none.
func _solid_block(block: Vector2i) -> StaticBody3D:
	var square := Vector2i((Vector2(block) / BLOCKS).floor())
	if square not in _numbers:
		_numbers[square] = numbers_of(square)
	var corner := Vector3(square.x, 0, square.y) * _cell
	var inside := Rect2(Vector2(block - square * BLOCKS) * _cell / BLOCKS, Vector2.ONE * _cell / BLOCKS)
	var body: StaticBody3D
	for shape in _corners.size():
		var numbers: PackedFloat32Array = _numbers[square][shape]
		for i in range(0, numbers.size(), NUMBERS):
			if not inside.has_point(Vector2(numbers[i + 3], numbers[i + 11])):
				continue
			var stone := transform_of(numbers, i)
			var ground := GroundHeight.at(_terrain, corner + stone.origin, INF)
			# How high it reaches at most, which spares most of the small ones the rest.
			if stone.origin.y + Vector3(numbers[i + 4], numbers[i + 5], numbers[i + 6]).length() < ground + SOLID_FROM:
				continue
			var corners := stone * _corners[shape]
			var top := -INF
			for place in corners:
				top = maxf(top, place.y)
			if top < ground + SOLID_FROM:
				continue
			if body == null:
				body = StaticBody3D.new()
				body.position = corner
			var solid := ConvexPolygonShape3D.new()
			solid.points = corners
			body.shape_owner_add_shape(body.create_shape_owner(body), solid)
	if body != null:
		add_child(body)
	return body


## Where the stone lies whose numbers begin at [param i], from the corner of its square.
static func transform_of(numbers: PackedFloat32Array, i: int) -> Transform3D:
	return Transform3D(Vector3(numbers[i], numbers[i + 4], numbers[i + 8]), Vector3(numbers[i + 1], numbers[i + 5], numbers[i + 9]),
			Vector3(numbers[i + 2], numbers[i + 6], numbers[i + 10]), Vector3(numbers[i + 3], numbers[i + 7], numbers[i + 11]))


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		show_near(camera.global_position, A_FRAME)


## Shows the stones round [param place], of at most [param most] squares more than there are, and
## forgets those far from it.
func show_near(place: Vector3, most := 1 << 30) -> void:
	var here := Vector2(place.x, place.z)
	var reach := end + _cell
	for square: Vector2i in _shown.keys():
		if _away(square, here) > reach + _cell:
			_shown[square].queue_free()
			_shown.erase(square)
	var first := Vector2i(((here - Vector2.ONE * reach) / _cell).floor())
	var last := Vector2i(((here + Vector2.ONE * reach) / _cell).floor())
	for row in range(first.y, last.y + 1):
		for column in range(first.x, last.x + 1):
			var square := Vector2i(column, row)
			if square in _squares and square not in _shown and _away(square, here) < reach:
				_shown[square] = _read(square)
				add_child(_shown[square])
				most -= 1
				if most <= 0:
					return


## How many stones there are now.
func count() -> int:
	var found := 0
	for square in _shown:
		for shape in _meshes.size():
			found += _squares[square][1 + shape]
	return found


## Metres from [param place] to the middle of a square.
func _away(square: Vector2i, place: Vector2) -> float:
	return ((Vector2(square) + Vector2.ONE * 0.5) * _cell).distance_to(place)


## The [constant NUMBERS] of each stone in a square, for each shape, from the corner of the square.
func numbers_of(square: Vector2i) -> Array[PackedFloat32Array]:
	var at := _squares[square]
	var file := FileAccess.open(_path, FileAccess.READ)
	file.seek(_start + at[0] * NUMBERS * 4)
	var found: Array[PackedFloat32Array] = []
	for shape in _meshes.size():
		found.append(file.get_buffer(at[1 + shape] * NUMBERS * 4).to_float32_array())
	return found


func _read(square: Vector2i) -> Node3D:
	var node := Node3D.new()
	node.position = Vector3(square.x, 0, square.y) * _cell
	var of_shapes := numbers_of(square)
	for shape in _meshes.size():
		var numbers := of_shapes[shape]
		if numbers.is_empty():
			continue
		for far in 2:
			var stones := MultiMesh.new()
			stones.transform_format = MultiMesh.TRANSFORM_3D
			stones.use_custom_data = true
			stones.mesh = _meshes[shape][far]
			stones.instance_count = numbers.size() / NUMBERS
			stones.buffer = numbers
			var part := MultiMeshInstance3D.new()
			part.multimesh = stones
			part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			# Its distance is that of its middle.
			part.visibility_range_begin = 0.0 if far == 0 else near + _cell / 2
			part.visibility_range_end = near + _cell / 2 if far == 0 else end
			if far == 1:
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(part)
	return node


## A stone about 1 m to each side of its middle, of that [param shape], always the same: a ball that
## pieces broke off, worn round. Its sides are divided so many [param times].
static func rock(shape: int, times: int) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = 367 + shape
	var broken: Array[Plane] = []
	for i in 11:
		var way := Vector3(random.randfn(), random.randfn(), random.randfn()).normalized()
		broken.append(Plane(way, random.randf_range(0.58, 0.86)))
	var dents := FastNoiseLite.new()
	dents.seed = shape
	dents.frequency = 0.9
	dents.fractal_octaves = 3
	var places := PackedVector3Array()
	var triangles := PackedInt32Array()
	_ball(times, places, triangles)
	for i in places.size():
		var way := places[i]
		# To the nearest of the planes, and round where two of them meet.
		var far := 0.0
		for plane in broken:
			var toward := way.dot(plane.normal)
			if toward > 0.05:
				far += pow(toward / plane.d, 14.0)
		places[i] = way * minf(pow(maxf(far, 1e-6), -1.0 / 14.0), 1.05) * (1.0 + 0.09 * dents.get_noise_3dv(way * 1.0))
	var normals := PackedVector3Array()
	normals.resize(places.size())
	for i in range(0, triangles.size(), 3):
		var a := places[triangles[i]]
		var face := (places[triangles[i + 2]] - a).cross(places[triangles[i + 1]] - a)
		for k in 3:
			normals[triangles[i + k]] += face
	for i in normals.size():
		normals[i] = normals[i].normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = places
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = triangles
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, load(MATERIAL))
	return mesh


## An icosahedron whose triangles are divided so many [param times], on a ball of 1 m.
static func _ball(times: int, places: PackedVector3Array, triangles: PackedInt32Array) -> void:
	var long := (1.0 + sqrt(5.0)) / 2.0
	for corner: Vector3 in [Vector3(-1, long, 0), Vector3(1, long, 0), Vector3(-1, -long, 0), Vector3(1, -long, 0),
			Vector3(0, -1, long), Vector3(0, 1, long), Vector3(0, -1, -long), Vector3(0, 1, -long),
			Vector3(long, 0, -1), Vector3(long, 0, 1), Vector3(-long, 0, -1), Vector3(-long, 0, 1)]:
		places.append(corner.normalized())
	triangles.append_array([0, 5, 11, 0, 1, 5, 0, 7, 1, 0, 10, 7, 0, 11, 10, 1, 9, 5, 5, 4, 11, 11, 2, 10, 10, 6, 7, 7, 8, 1,
			3, 4, 9, 3, 2, 4, 3, 6, 2, 3, 8, 6, 3, 9, 8, 4, 5, 9, 2, 11, 4, 6, 10, 2, 8, 7, 6, 9, 1, 8])
	for time in times:
		var between: Dictionary[Vector2i, int] = {}
		var smaller := PackedInt32Array()
		for i in range(0, triangles.size(), 3):
			var middles := PackedInt32Array()
			for k in 3:
				var one := triangles[i + k]
				var other := triangles[i + (k + 1) % 3]
				var side := Vector2i(mini(one, other), maxi(one, other))
				if side not in between:
					between[side] = places.size()
					places.append((places[one] + places[other]).normalized())
				middles.append(between[side])
			smaller.append_array([triangles[i], middles[0], middles[2], triangles[i + 1], middles[1], middles[0],
					triangles[i + 2], middles[2], middles[1], middles[0], middles[1], middles[2]])
		triangles.clear()
		triangles.append_array(smaller)
