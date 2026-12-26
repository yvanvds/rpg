class_name BlownVeils
extends MultiMeshInstance3D
## Snow and dry sand in the air, that the wind drives low over the ground or off a ridge (#336;
## docs/design/world-building.md, "Glints, and what the wind blows"). [LooseGround] adds them and keeps their
## [member time].
##
## Each is an instance of one mesh, a row of soft clouds, which scenes/world/blown_veil.gdshader moves by itself along
## the path that it was given, from when it began. So nothing is worked out here from frame to frame, and nothing is
## drawn when there is none.

const SHADER := preload("res://scenes/world/blown_veil.gdshader")
## In the air at the same time at most.
const MOST := 160
const CLOUDS := 7
## How many heights a path has, evenly along it.
const HEIGHTS := 5

## Seconds, the same as those in which they begin.
var time := 0.0:
	set(value):
		time = value
		_material.set_shader_parameter("time", time)
		multimesh.visible_instance_count = MOST if time < _last_end else 0

var _material := ShaderMaterial.new()
var _ends := PackedFloat32Array()
var _next := 0
var _last_end := -INF


func _init() -> void:
	name = "Veils"
	_ends.resize(MOST)
	_ends.fill(-INF)
	_material.shader = SHADER
	_material.set_shader_parameter("wind", Vector3(GrassField.WIND_WAY.x, GrassField.WIND_WAY.y, GrassField.WIND_SPEED))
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
	# They are wherever the wind blows.
	custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true


## The noise that makes them uneven.
func look_like(variation: Texture2D) -> void:
	_material.set_shader_parameter("variation", variation)


## How many there are in the air.
func count() -> int:
	var alive := 0
	for end in _ends:
		alive += int(end > time)
	return alive


## Takes away those that there are.
func clear() -> void:
	_ends.fill(-INF)
	_last_end = -INF
	multimesh.visible_instance_count = 0


## One that goes from [param from] along [param heights], which are those of [constant HEIGHTS] places evenly along its
## path, in metres above that; the path is [param length] metres long, and the ground rises [param aside] to its right.
## It lasts [param lives] seconds, is [param size] (wide, high) metres, and [param much] is 0 to 1. One that [param grows]
## (0 or 1) spreads on its way. False when there is no room.
func add(from: Vector3, heights: PackedFloat32Array, length: float, aside: float, lives: float, size: Vector2, colour: Color, much: float, grows := 0.0) -> bool:
	for i in MOST:
		if _ends[_next] <= time:
			break
		_next = (_next + 1) % MOST
	if _ends[_next] > time:
		return false
	multimesh.set_instance_transform(_next, Transform3D(Basis(Vector3(heights[0], heights[1], heights[2]), Vector3(heights[3], heights[4], aside),
			Vector3(length, size.y, size.x)), from))
	# As one sees it; the shader reckons in linear light.
	var linear := colour.srgb_to_linear()
	linear.a = much
	multimesh.set_instance_color(_next, linear)
	multimesh.set_instance_custom_data(_next, Color(time, lives, randf(), grows))
	_ends[_next] = time + lives
	_last_end = maxf(_last_end, _ends[_next])
	multimesh.visible_instance_count = MOST
	return true


## Squares whose vertices are all in the middle: the shader spreads them. In UV the corner, -1 to 1 aside and 0 to 1 up,
## and in UV2 the place in the row and the number.
static func _mesh() -> ArrayMesh:
	var corners := PackedVector2Array()
	var which := PackedVector2Array()
	var points := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in CLOUDS:
		# In the middle one more column, for the ground is not flat.
		for corner: Vector2 in [Vector2(-1, 0), Vector2(0, 0), Vector2(1, 0), Vector2(-1, 1), Vector2(0, 1), Vector2(1, 1)]:
			points.append(Vector3.ZERO)
			corners.append(corner)
			which.append(Vector2((i + 0.5) / CLOUDS, i))
		for j: int in [0, 3, 1, 1, 3, 4, 1, 4, 2, 2, 4, 5]:
			indices.append(6 * i + j)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = corners
	arrays[Mesh.ARRAY_TEX_UV2] = which
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
