@tool
class_name TerrainRiver
extends Path3D
## A river along this node's curve. The [Terrain] carves its bed and levels
## its banks; the river shows its own water surface, at this node's height.
## Only the curve's x and z matter.

## Width of the river bed, in metres. The water is a little wider.
@export var width := 10.0
## Depth of the bed below the water surface, in metres.
@export var depth := 1.6
## Width of each sloping bank, in metres.
@export var bank := 3.0
## Height of the bank tops above the water, in metres.
@export var bank_height := 0.5
## Metres over which the level river valley blends back into the land.
@export var blend := 12.0
## The water's colour, including its opacity.
@export var water_color := Color(0.25, 0.47, 0.55, 0.82)

var _water: MeshInstance3D


func _ready() -> void:
	build_water()


## The river as a polyline of (x, z) points, in world space.
func polyline() -> PackedVector2Array:
	return Terrain.curve_polyline(self)


## The water surface height.
func water_level() -> float:
	return global_position.y


## (Re)builds the water surface: a flat ribbon along the curve, wide enough to
## reach into both banks.
func build_water() -> void:
	if _water != null:
		_water.queue_free()
	var points := polyline()
	if points.size() < 2:
		return
	var half := width * 0.5 + bank
	var vertices := PackedVector3Array()
	var y := water_level()
	for i in points.size():
		var tangent := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var side := Vector2(-tangent.y, tangent.x) * half
		vertices.append(Vector3(points[i].x + side.x, y, points[i].y + side.y))
		vertices.append(Vector3(points[i].x - side.x, y, points[i].y - side.y))
	var triangles := PackedVector3Array()
	for i in points.size() - 1:
		var a := vertices[i * 2]
		var b := vertices[i * 2 + 1]
		var c := vertices[i * 2 + 2]
		var d := vertices[i * 2 + 3]
		# Either winding: the water is drawn from both sides.
		triangles.append_array([a, b, c, b, d, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = triangles
	var normals := PackedVector3Array()
	normals.resize(triangles.size())
	normals.fill(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.albedo_color = water_color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.35
	material.metallic_specular = 0.3
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, material)
	_water = MeshInstance3D.new()
	_water.name = "Water"
	_water.mesh = mesh
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# World-space vertices: undo this node's transform.
	_water.top_level = true
	add_child(_water)
