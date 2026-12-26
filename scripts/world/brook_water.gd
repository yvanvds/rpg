class_name BrookWater
extends Node3D
## The water of the brooks (#291, #367; docs/design/world-building.md, "The water"), and of the steep parts of
## the rivers, which are like them (#370, #372), and of the rapids of wide rivers (#374): a mesh for each square with any in it, as
## tools/worldgen/build_water.py makes them.
##
## All of them together are hundreds of megabytes, so a mesh is only read when the camera comes near, and
## forgotten when it is far away again. [WaterLevel] reads one by itself when it is asked for the water there.

const MATERIAL := "res://scenes/world/brook_material.tres"
## Rapids are a piece of their river, and look as that does.
const MATERIAL_OF_RAPIDS := "res://scenes/world/water_material.tres"
## Metres up to which a brook is drawn: there one of 2 m is not a pixel wide any more.
const END := 1400.0
## The same for the steep part of a river, which is up to 9 m wide: farther on the haze has it.
const END_OF_RIVER := 6000.0
## Metres that those of the rivers count as farther away when what is transparent is sorted: a brook that ends in one is
## drawn after it.
const UNDER_BROOKS := 8000.0
## And that rapids count as nearer: they are drawn after their river, whose material they have, where they go over into it.
const OVER_RIVER := 8000.0
## Metres more from which on a mesh is read, and so many more again until it is forgotten.
const AHEAD := 100.0
## Metres that the camera moves before the brooks near it are looked for again.
const MOVED := 16.0
## The bytes of a vertex: its place, normal, flow, course, joins, and how far along the brook it is and how far aside.
const VERTEX := 12 + 12 + 8 + 12 + 8 + 8
const TRIANGLE := 12
## How a surface has the numbers of its vertices: three floats in ARRAY_CUSTOM0, and four halves in ARRAY_CUSTOM1.
const FORMAT := Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT

var _path := ""
## For each mesh: where it is in the file, how many vertices and triangles it has, its place and its bounds from there,
## and the metres up to which it is drawn.
var _parts: Array[Dictionary] = []
var _shown: Dictionary[int, MeshInstance3D] = {}
var _looked_at := Vector2.INF
var _all_there := false


## The brooks of the file at [param path] from the byte [param first] on, as water.json has them in [param facts].
## [param level], if given, gets to know where they are.
static func open(path: String, first: int, facts: Array, level: WaterLevel = null) -> BrookWater:
	var brooks := BrookWater.new()
	brooks.name = "Brooks"
	brooks._path = path
	for part: Dictionary in facts:
		var low := Vector3(part.box[0], part.box[1], part.box[2])
		var bounds := AABB(low, Vector3(part.box[3], part.box[4], part.box[5]) - low)
		var number := brooks._parts.size()
		brooks._parts.append({"first": first, "vertices": int(part.vertices), "triangles": int(part.triangles),
				"at": Vector3(part.at[0], 0, part.at[1]), "bounds": bounds, "end": END if part.of == "brook" else END_OF_RIVER, "of": part.of})
		first += int(part.vertices) * VERTEX + int(part.triangles) * TRIANGLE
		if level != null:
			level.add_later(brooks._parts[-1].at, bounds, brooks.arrays_of.bind(number))
	return brooks


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		show_near(camera.global_position, 1)


## Shows the brooks round [param place], the nearest first and at most [param most] meshes more than there are, and
## forgets those far from it.
func show_near(place: Vector3, most := 1 << 30) -> void:
	var here := Vector2(place.x, place.z)
	if _all_there and here.distance_to(_looked_at) < MOVED:
		return
	_looked_at = here
	var missing := []
	for i in _parts.size():
		var away := _away(i, here)
		if away < _parts[i].end + AHEAD and i not in _shown:
			missing.append([away, i])
		elif away > _parts[i].end + 2 * AHEAD and i in _shown:
			_shown[i].queue_free()
			_shown.erase(i)
	missing.sort()
	for found: Array in missing.slice(0, most):
		_shown[found[1]] = _instance(found[1])
		add_child(_shown[found[1]])
	_all_there = missing.size() <= most


## How many meshes there are in all.
func count() -> int:
	return _parts.size()


## The corner of a mesh, from which its vertices are.
func place_of(number: int) -> Vector3:
	return _parts[number].at


func _away(number: int, place: Vector2) -> float:
	var part := _parts[number]
	var bounds: AABB = part.bounds
	var corner := Vector2(part.at.x + bounds.position.x, part.at.z + bounds.position.z)
	return place.distance_to(place.clamp(corner, corner + Vector2(bounds.size.x, bounds.size.z)))


## The arrays of a mesh, as those of a surface.
func arrays_of(number: int) -> Array:
	var part := _parts[number]
	var count: int = part.vertices
	var file := FileAccess.open(_path, FileAccess.READ)
	file.seek(part.first)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = file.get_buffer(count * 12).to_vector3_array()
	arrays[Mesh.ARRAY_NORMAL] = file.get_buffer(count * 12).to_vector3_array()
	# The way it runs, in m/s east and south.
	arrays[Mesh.ARRAY_TEX_UV] = file.get_buffer(count * 8).to_vector2_array()
	# The metres it still has to go to the sea, those that it is wide, and its depth.
	arrays[Mesh.ARRAY_CUSTOM0] = file.get_buffer(count * 12).to_float32_array()
	# How far it has gone over into the water that it ends in, and, from 0 to 1, how much it has of a river's
	# colour, how much of a torrent it is, and its foam: half floats.
	arrays[Mesh.ARRAY_CUSTOM1] = file.get_buffer(count * 8)
	# How many metres along the brook, and how far aside, in halves of its width.
	arrays[Mesh.ARRAY_TEX_UV2] = file.get_buffer(count * 8).to_vector2_array()
	arrays[Mesh.ARRAY_INDEX] = file.get_buffer(int(part.triangles) * TRIANGLE).to_int32_array()
	return arrays


func _instance(number: int) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays_of(number), [], {}, FORMAT)
	var in_rapids: bool = _parts[number].of == "rapids"
	mesh.surface_set_material(0, load(MATERIAL_OF_RAPIDS if in_rapids else MATERIAL))
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = _parts[number].at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	part.layers = WaterLevel.RENDER_LAYER
	part.visibility_range_end = _parts[number].end
	if in_rapids:
		part.sorting_offset = OVER_RIVER
	elif part.visibility_range_end > END:
		part.sorting_offset = -UNDER_BROOKS
	return part
