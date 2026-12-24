class_name WaterLevel
extends Node
## Where the water of the world is (#295; docs/design/world-building.md, "The water
## level"): its surface, its depth and its current at a place, for the lakes, the rivers
## and the sea. What [GroundHeight] is for the ground. The player swims by it.
##
## The lakes and rivers are read from the meshes that are drawn, so this holds for any
## width and depth they have. The sea has the waves that sea.gdshader draws: this node
## keeps their time, and tells the shader.
##
## tools/worldgen/built_water.gd fills it for the built continent.

## The kinds of water.
const SEA := &"sea"
const LAKE := &"lake"
const RIVER := &"river"

## The swell of sea.gdshader, number for number: the way each wave runs (x, z), its length
## and its height, in metres. tests/assets/test_world_walk.gd compares the two.
const WAVES: Array[Vector4] = [
	Vector4(0.80, 0.60, 47.0, 0.085), Vector4(0.98, -0.20, 31.0, 0.07), Vector4(0.28, 0.96, 23.0, 0.055),
	Vector4(0.60, -0.80, 17.0, 0.04), Vector4(-0.45, 0.89, 12.5, 0.03), Vector4(0.91, 0.42, 9.3, 0.02),
]
## Higher than any water.
const _ABOVE := 10000.0
## Metres to the side where to look again when a ray slips between two triangles.
const _ASIDE := 0.004


## The water at a place.
class Water:
	## [constant SEA], [constant LAKE] or [constant RIVER].
	var kind: StringName
	## The height of its surface now, with the waves of the sea.
	var surface: float
	## The height of its surface without waves.
	var level: float
	## The height of its bed; -INF where the sea has none.
	var ground: float
	## The way it runs, in m/s; nothing in a lake and the sea.
	var current := Vector3.ZERO

	## Metres from its surface to its bed.
	func depth() -> float:
		return surface - ground


## A mesh of water, as at() looks things up in it.
class _Mesh:
	var at: Vector3
	var box: Rect2
	var vertices: PackedVector3Array
	var flow: PackedVector2Array
	var indices: PackedInt32Array
	# Made when the mesh is first asked something: it takes some milliseconds.
	var triangles: TriangleMesh


## The ground under the water. Without it no water has a bed.
var terrain: Terrain3D
## The level of the sea; NAN without a sea.
var sea_level := NAN
## The sea's look, whose waves this moves; null for a sea without waves.
var sea_material: ShaderMaterial
## Seconds that the waves have run.
var time := 0.0

var _meshes: Array[_Mesh] = []


func _process(delta: float) -> void:
	time += delta
	if sea_material != null:
		sea_material.set_shader_parameter("swell_time", time)


## Adds a mesh of a lake or a river: its place, its bounds, and the arrays of a surface,
## whose ARRAY_TEX_UV is the way the water runs, in m/s east and south.
func add_mesh(at: Vector3, bounds: AABB, arrays: Array) -> void:
	var mesh := _Mesh.new()
	mesh.at = at
	mesh.box = Rect2(at.x + bounds.position.x, at.z + bounds.position.z, bounds.size.x, bounds.size.z)
	mesh.vertices = arrays[Mesh.ARRAY_VERTEX]
	mesh.flow = arrays[Mesh.ARRAY_TEX_UV]
	mesh.indices = arrays[Mesh.ARRAY_INDEX]
	_meshes.append(mesh)


## The water at the x and z of [param place], whatever its y is, or null where the ground
## is dry. Something is under water when its y is less than the surface of that.
func at(place: Vector3) -> Water:
	var ground := ground_at(place)
	var found := _fresh(place)
	var sea := _sea(place, ground)
	# Where a river comes to the sea the higher one is seen.
	if found == null or (sea != null and sea.surface > found.surface):
		found = sea
	if found == null or not found.surface > ground:
		return null
	found.ground = ground
	return found


## The height of the ground at the x and z of [param place]: -INF outside the world's
## regions, where the sea has no bottom, and INF in a hole, where there is no water.
func ground_at(place: Vector3) -> float:
	if terrain == null:
		return -INF
	var height := GroundHeight.at(terrain, place)
	if is_nan(height):
		return INF if terrain.data.has_regionp(place) else -INF
	return height


## How much higher than its level the sea is at [param place], over a bed at
## [param ground]: calm and swell_at() of sea.gdshader, near the camera.
func swell_at(place: Vector3, ground: float) -> float:
	if sea_material == null:
		return 0.0
	var at := Vector2(place.x, place.z)
	at += 3.0 * _sines(Vector2(at.y, at.x) * 0.031 + Vector2(0.0, 1.7)) + 1.3 * _sines(Vector2(at.y, at.x) * 0.083 + Vector2(2.1, 0.4))
	var sum := 0.0
	for wave in WAVES:
		var k := TAU / wave.z
		sum += wave.w * sin(at.dot(Vector2(wave.x, wave.y)) * k - time * sqrt(9.8 * k))
	var at_shore: float = sea_material.get_shader_parameter("swell_at_shore")
	var whole_at: float = sea_material.get_shader_parameter("swell_whole_at")
	var calm := lerpf(at_shore, 1.0, smoothstep(0.0, whole_at, sea_level - ground))
	return calm * sum * float(sea_material.get_shader_parameter("swell"))


static func _sines(of: Vector2) -> Vector2:
	return Vector2(sin(of.x), sin(of.y))


func _sea(place: Vector3, ground: float) -> Water:
	if is_nan(sea_level) or ground >= sea_level + 1.0:
		return null
	var water := Water.new()
	water.kind = SEA
	water.level = sea_level
	water.surface = sea_level + swell_at(place, ground)
	return water


## The lake or river whose mesh is over [param place], also where that is in the bank.
func _fresh(place: Vector3) -> Water:
	for mesh in _meshes:
		if not mesh.box.has_point(Vector2(place.x, place.z)):
			continue
		if mesh.triangles == null:
			_index(mesh)
		var from := Vector3(place.x - mesh.at.x, _ABOVE, place.z - mesh.at.z)
		var hit := mesh.triangles.intersect_ray(from, Vector3.DOWN)
		if hit.is_empty():
			hit = mesh.triangles.intersect_ray(from + Vector3(_ASIDE, 0, _ASIDE / 2.0), Vector3.DOWN)
		if hit.is_empty():
			continue
		var water := Water.new()
		water.level = mesh.at.y + hit.position.y
		water.surface = water.level
		var first: int = hit.face_index * 3
		var a := mesh.indices[first]
		var b := mesh.indices[first + 1]
		var c := mesh.indices[first + 2]
		var share := Geometry3D.get_triangle_barycentric_coords(hit.position, mesh.vertices[a], mesh.vertices[b], mesh.vertices[c])
		var flow := mesh.flow[a] * share.x + mesh.flow[b] * share.y + mesh.flow[c] * share.z
		water.current = Vector3(flow.x, 0, flow.y)
		water.kind = LAKE if flow.is_zero_approx() else RIVER
		return water
	return null


static func _index(mesh: _Mesh) -> void:
	var corners := PackedVector3Array()
	corners.resize(mesh.indices.size())
	for i in mesh.indices.size():
		corners[i] = mesh.vertices[mesh.indices[i]]
	mesh.triangles = TriangleMesh.new()
	mesh.triangles.create_from_faces(corners)
