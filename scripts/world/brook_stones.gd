class_name BrookStones
extends Node3D
## The stones of the steep brooks (#367; docs/design/world-building.md, "The steep brooks"): those that
## the water falls over and between, and those that lie beside it. Where each lies, how large it
## is and how it lies is worked out by tools/worldgen/torrents.py, with the water.
##
## There are hundreds of thousands, so none are read before the camera is near. Each square of them
## is a MultiMesh for each shape, with fewer triangles farther away. One walks through them: they
## have no collision.

const MATERIAL := "res://scenes/world/brook_stone_material.tres"
## Metres from the camera up to where they are drawn, and up to where they have all their triangles.
const END := 110.0
const NEAR := 26.0
## The numbers of each stone in the file: those of a MultiMesh with custom data.
const NUMBERS := 16
## How often the sides of a stone's first shape are divided, near and far.
const DIVIDED := [3, 1]
## How many squares are read in a frame, so that none takes long.
const A_FRAME := 2

var _path := ""
## The square (column, row) -> where it is in the file: its first stone, and how many it has of each shape.
var _squares: Dictionary[Vector2i, PackedInt32Array] = {}
var _shown: Dictionary[Vector2i, Node3D] = {}
var _cell := 32.0
var _start := 0
## For each shape: its mesh near and far.
var _meshes: Array[Array] = []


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


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		show_near(camera.global_position, A_FRAME)


## Shows the stones round [param place], of at most [param most] squares more than there are, and
## forgets those far from it.
func show_near(place: Vector3, most := 1 << 30) -> void:
	var here := Vector2(place.x, place.z)
	var reach := END + _cell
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
			part.visibility_range_begin = 0.0 if far == 0 else NEAR + _cell / 2
			part.visibility_range_end = NEAR + _cell / 2 if far == 0 else END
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
