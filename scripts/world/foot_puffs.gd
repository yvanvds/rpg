class_name FootPuffs
extends MultiMeshInstance3D
## The snow and dry sand that feet kick up (#335; docs/design/world-building.md, "Tracks in snow and sand"): a small
## cloud and some grains for each foot that comes down. [GroundTracks] adds them and keeps their [member time].
##
## Each puff is an instance of one mesh, which scenes/world/foot_puff.gdshader moves by itself, from when it began. So
## nothing is worked out here from frame to frame, and nothing is drawn when there is no puff.

const SHADER := preload("res://scenes/world/foot_puff.gdshader")
## Puffs at the same time at most; the oldest make room.
const MOST := 48
## In a puff.
const CLOUDS := 9
const GRAINS := 36
## Seconds that one lasts at most, for each second of its "puff_hangs".
const LASTS := 1.25

## Seconds, the same as those in which the puffs begin.
var time := 0.0:
	set(value):
		time = value
		_material.set_shader_parameter("time", time)
		while _alive > 0 and _ends[(_next - _alive + MOST) % MOST] <= time:
			_alive -= 1
		multimesh.visible_instance_count = MOST if _alive > 0 else 0

var _material := ShaderMaterial.new()
var _ends := PackedFloat32Array()
var _next := 0
var _alive := 0


func _init() -> void:
	name = "Puffs"
	_ends.resize(MOST)
	_material.shader = SHADER
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = _mesh()
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# They are wherever feet are.
	custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true


## The noise that makes the clouds uneven.
func look_like(variation: Texture2D) -> void:
	_material.set_shader_parameter("variation", variation)


## How many there are in the air.
func count() -> int:
	return _alive


## Takes away those that there are.
func clear() -> void:
	_alive = 0
	multimesh.visible_instance_count = 0


## A puff on the ground at [param place], of a foot that goes [param way] (x, z) with [param speed] m/s: [param much] is
## 0 to 1.5 or so, and [param kind] the settings of the ground (GroundMix.TRACKS).
func add(place: Vector3, way: Vector2, much: float, speed: float, kind: Dictionary) -> void:
	if much <= 0.02:
		return
	# Its z is the way the foot goes.
	var basis := Basis(Vector3(way.y, 0, -way.x), Vector3.UP, Vector3(way.x, 0, way.y))
	multimesh.set_instance_transform(_next, Transform3D(basis, place))
	# As one sees it; the shader reckons in linear light.
	var colour := Color(kind.puff_colour[0], kind.puff_colour[1], kind.puff_colour[2]).srgb_to_linear()
	colour.a = much
	multimesh.set_instance_color(_next, colour)
	multimesh.set_instance_custom_data(_next, Color(time, randf(), kind.puff_hangs, minf(speed, 8.0)))
	_ends[_next] = time + LASTS * kind.puff_hangs
	_next = (_next + 1) % MOST
	_alive = mini(_alive + 1, MOST)
	multimesh.visible_instance_count = MOST


## Squares whose vertices are all in the middle: the shader spreads them. In UV the corner, in UV2 whether it is a grain
## and its number.
static func _mesh() -> ArrayMesh:
	var corners := PackedVector2Array()
	var which := PackedVector2Array()
	var points := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in CLOUDS + GRAINS:
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			points.append(Vector3.ZERO)
			corners.append(corner)
			which.append(Vector2(0.0 if i < CLOUDS else 1.0, i))
		for j: int in [0, 2, 1, 0, 3, 2]:
			indices.append(4 * i + j)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = corners
	arrays[Mesh.ARRAY_TEX_UV2] = which
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
