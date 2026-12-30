class_name GuardDust
extends Node3D
## What flies up where the club of a [GuardTree] comes down (#460): dust, crumbs of earth and leaves; and the bark that falls when it begins to move. Each is an instance of one mesh, which
## scenes/world/guard_dust.gdshader moves by itself, from when it began; none is drawn when there is none.

const SHADER := preload("res://scenes/world/guard_dust.gdshader")
## At the same time; the oldest makes room.
const MOST := 6
const CLOUDS := 20
const CRUMBS := 60
const LEAVES := 22
## Seconds that one lasts.
const LASTS := 3.2

static var _mesh: ArrayMesh

var _parts: Array[MeshInstance3D] = []
var _begun := PackedFloat32Array()
var _next := 0


func _init() -> void:
	name = "Dust"
	top_level = true
	if _mesh == null:
		_mesh = _make_mesh()
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"variation", load("res://assets/wonders/textures/fire_noise.webp"))
	for i in MOST:
		var part := MeshInstance3D.new()
		part.mesh = _mesh
		part.material_override = material
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		part.custom_aabb = AABB(Vector3(-6, -1, -6), Vector3(12, 7, 12))
		part.visible = false
		add_child(part)
		_parts.append(part)
		_begun.append(INF)


## Where a club hits the ground, at [param place].
func burst(place: Vector3, size := 1.0) -> void:
	_begin(place, size, 0.0)


## Where bark comes off, high up.
func crumble(place: Vector3) -> void:
	_begin(place, 0.35, 1.0)


func _begin(place: Vector3, size: float, falls: float) -> void:
	var part := _parts[_next]
	part.global_position = place
	part.visible = true
	part.set_instance_shader_parameter(&"how", Vector4(0.0, randf(), size, falls))
	_begun[_next] = 0.0
	_next = (_next + 1) % MOST


func _process(delta: float) -> void:
	for i in MOST:
		if not _parts[i].visible:
			continue
		_begun[i] += delta
		var how: Vector4 = _parts[i].get_instance_shader_parameter(&"how")
		how.x = _begun[i]
		_parts[i].set_instance_shader_parameter(&"how", how)
		_parts[i].visible = _begun[i] < LASTS


## How many there are in the air.
func count() -> int:
	return _parts.filter(func(part: MeshInstance3D) -> bool: return part.visible).size()


## Squares whose corners are all in the middle: the shader spreads them. In UV the corner, in UV2 what it is, 0 dust, 1 a crumb, 2 a leaf, and its number.
static func _make_mesh() -> ArrayMesh:
	var points := PackedVector3Array()
	var corners := PackedVector2Array()
	var which := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in CLOUDS + CRUMBS + LEAVES:
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			points.append(Vector3.ZERO)
			corners.append(corner)
			which.append(Vector2(0.0 if i < CLOUDS else 1.0 if i < CLOUDS + CRUMBS else 2.0, i))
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
