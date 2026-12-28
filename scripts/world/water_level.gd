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

## The render layer of all of the water that is drawn, and of nothing else (#297). A camera
## under water leaves it out ([UnderwaterView]).
const RENDER_LAYER := 1 << 19

## The swell of sea_swell.gdshaderinc, number for number: the way each wave runs (x, z), its length
## and its height, in metres. tests/assets/test_world_walk.gd compares the two.
const WAVES: Array[Vector4] = [
	Vector4(0.80, 0.60, 47.0, 0.085), Vector4(0.98, -0.20, 31.0, 0.07), Vector4(0.28, 0.96, 23.0, 0.055),
	Vector4(0.60, -0.80, 17.0, 0.04), Vector4(-0.45, 0.89, 12.5, 0.03), Vector4(0.91, 0.42, 9.3, 0.02),
]
## Metres above the sea up to where its waves run up a river, as in water.gdshader (swell_reach):
## the less, the higher the river lies.
const SWELL_REACH := 0.35
## The numbers in ARRAY_CUSTOM0 for each vertex.
const COURSE := 3
## Metres along a square of [member _meshes]: as those of build_water.py.
const SQUARE := 512.0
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
	## Which way its surface faces, without waves: straight up but for a river that falls.
	var normal := Vector3.UP
	## The part of the sea's swell that it has here: none but in the sea and where a river comes to it.
	var waves := 0.0
	## The metres that a river still has to go to the sea; 0 in the sea.
	var to_sea := INF
	## How wide a river is here, in metres, from bank to bank; 0 in a lake and the sea.
	var width := 0.0
	## How black the water of a small lake is (#443), and how clear, 0 to 1; both are 0 elsewhere.
	var dark := 0.0
	var clear := 0.0

	## Metres from its surface to its bed.
	func depth() -> float:
		return surface - ground


## A mesh of water, as at() looks things up in it.
class _Mesh:
	var at: Vector3
	var box: Rect2
	var vertices: PackedVector3Array
	var normals: PackedVector3Array
	var flow: PackedVector2Array
	# COURSE for each vertex: metres to the sea, metres wide, and deep.
	var course: PackedFloat32Array
	var indices: PackedInt32Array
	# Gives the arrays when they are first needed; not valid if they are there.
	var read: Callable
	# Made when the mesh is first asked something: it takes some milliseconds.
	var triangles: TriangleMesh


## The ground under the water. Without it no water has a bed.
var terrain: Terrain3D
## The level of the sea; NAN without a sea.
var sea_level := NAN
## The sea's look, whose waves this moves; null for a sea without waves.
var sea_material: ShaderMaterial
## The looks of the lakes, the rivers and the brooks, whose mouths have the same waves.
var river_materials: Array[ShaderMaterial] = []
## Seconds that the waves have run. They go on by the physics, as those who swim in them do, and
## outside a physics step this is the time that the frame shows: between the last two steps (#354).
var time := 0.0

# The meshes by the squares of SQUARE metres that they lie in: with the brooks there are some thousand.
var _meshes: Dictionary[Vector2i, Array] = {}
## The time of the last physics step, and how long that was.
var _stepped := 0.0
var _step := 0.0


func _init() -> void:
	# The sea is where it is drawn before any other node asks for it (Player's camera).
	process_priority = -100
	process_physics_priority = -100


func _physics_process(delta: float) -> void:
	_stepped += delta
	_step = delta
	time = _stepped


func _process(_delta: float) -> void:
	time = _stepped
	if is_inside_tree() and get_tree().physics_interpolation:
		time -= _step * (1.0 - Engine.get_physics_interpolation_fraction())
	if sea_material != null:
		sea_material.set_shader_parameter("swell_time", time)
	for material in river_materials:
		material.set_shader_parameter("swell_time", time)


## Adds a mesh of a lake or a river: its place, its bounds, and the arrays of a surface,
## whose ARRAY_TEX_UV is the way the water runs, in m/s east and south. ARRAY_CUSTOM0,
## three floats each, is the metres it still has to go to the sea, those that its river is
## wide, and its depth; without them it is far, and its width not known.
func add_mesh(at: Vector3, bounds: AABB, arrays: Array) -> void:
	var mesh := _Mesh.new()
	_fill(mesh, arrays)
	_add(mesh, at, bounds)


## The same for a mesh whose arrays are not read yet: [param read] gives them, when the water there is first
## asked for.
func add_later(at: Vector3, bounds: AABB, read: Callable) -> void:
	var mesh := _Mesh.new()
	mesh.read = read
	_add(mesh, at, bounds)


func _add(mesh: _Mesh, at: Vector3, bounds: AABB) -> void:
	mesh.at = at
	mesh.box = Rect2(at.x + bounds.position.x, at.z + bounds.position.z, bounds.size.x, bounds.size.z)
	for square in _squares(mesh.box):
		if square not in _meshes:
			_meshes[square] = []
		_meshes[square].append(mesh)


static func _fill(mesh: _Mesh, arrays: Array) -> void:
	mesh.vertices = arrays[Mesh.ARRAY_VERTEX]
	mesh.flow = arrays[Mesh.ARRAY_TEX_UV]
	mesh.indices = arrays[Mesh.ARRAY_INDEX]
	if arrays[Mesh.ARRAY_NORMAL] != null:
		mesh.normals = arrays[Mesh.ARRAY_NORMAL]
	if arrays[Mesh.ARRAY_CUSTOM0] != null:
		mesh.course = arrays[Mesh.ARRAY_CUSTOM0]


## The water at the x and z of [param place], whatever its y is, or null where the ground
## is dry. Something is under water when its y is less than the surface of that. In a cave ([Caves]) there is none,
## whatever lies on the ground over it.
func at(place: Vector3) -> Water:
	var ground := ground_at(place)
	var found := _fresh(place)
	if found != null and found.level < sea_level + SWELL_REACH:
		var share := minf(1.0 - (found.level - sea_level) / SWELL_REACH, 1.0)
		found.surface += share * swell_at(place, ground)
		found.waves = share * calm_at(ground)
	var sea := _sea(place, ground)
	# Where a river comes to the sea the higher one is seen.
	if found == null or (sea != null and sea.surface > found.surface):
		found = sea
	if found == null or not found.surface > ground or terrain != null and GroundHeight.is_under(terrain, place):
		return null
	found.ground = ground
	return found


## Whether there may be water in [param area] (x and z), for who looks at many places: false
## where at() finds none anywhere in it. [param lowest] is that of the ground there.
func may_be_in(area: Rect2, lowest: float) -> bool:
	return (not is_nan(sea_level) and lowest < sea_level + 1.0) \
			or _squares(area).any(func(square: Vector2i) -> bool:
				return _meshes.get(square, []).any(func(mesh: _Mesh) -> bool: return mesh.box.intersects(area, true)))


## The height of the ground at the x and z of [param place]: -INF outside the world's
## regions, where the sea has no bottom, and INF in a hole, where there is no water.
func ground_at(place: Vector3) -> float:
	if terrain == null:
		return -INF
	var height := GroundHeight.at(terrain, place)
	if is_nan(height):
		return INF if terrain.data.has_regionp(place) else -INF
	return height


## The part of the swell that the sea has over a bed at [param ground]: swell_over() of sea_swell.gdshaderinc.
func calm_at(ground: float) -> float:
	if sea_material == null:
		return 0.0
	var at_shore: float = sea_material.get_shader_parameter("swell_at_shore")
	var whole_at: float = sea_material.get_shader_parameter("swell_whole_at")
	return lerpf(at_shore, 1.0, smoothstep(0.0, whole_at, sea_level - ground))


## How much higher than its level the sea is at [param place], over a bed at
## [param ground]: swell_over() and swell_at() of sea_swell.gdshaderinc, near the camera.
func swell_at(place: Vector3, ground: float) -> float:
	if sea_material == null:
		return 0.0
	var at := Vector2(place.x, place.z)
	at += 3.0 * _sines(Vector2(at.y, at.x) * 0.031 + Vector2(0.0, 1.7)) + 1.3 * _sines(Vector2(at.y, at.x) * 0.083 + Vector2(2.1, 0.4))
	var sum := 0.0
	for wave in WAVES:
		var k := TAU / wave.z
		sum += wave.w * sin(at.dot(Vector2(wave.x, wave.y)) * k - time * sqrt(9.8 * k))
	return calm_at(ground) * sum * float(sea_material.get_shader_parameter("swell"))


static func _sines(of: Vector2) -> Vector2:
	return Vector2(sin(of.x), sin(of.y))


func _sea(place: Vector3, ground: float) -> Water:
	if is_nan(sea_level) or ground >= sea_level + 1.0:
		return null
	var water := Water.new()
	water.kind = SEA
	water.level = sea_level
	water.surface = sea_level + swell_at(place, ground)
	water.waves = calm_at(ground)
	water.to_sea = 0.0
	return water


## The squares of [member _meshes] that [param area] lies in.
static func _squares(area: Rect2) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	var first := Vector2i((area.position / SQUARE).floor())
	var last := Vector2i((area.end / SQUARE).floor())
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			found.append(Vector2i(x, z))
	return found


## The lake, river or brook whose mesh is over [param place], also where that is in the bank: the
## highest of them, for where a brook comes to a river, that one's mesh goes on under its bed.
func _fresh(place: Vector3) -> Water:
	var highest: Water = null
	for mesh: _Mesh in _meshes.get(Vector2i((Vector2(place.x, place.z) / SQUARE).floor()), []):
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
		if highest != null and mesh.at.y + hit.position.y <= highest.level:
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
		if not mesh.normals.is_empty():
			water.normal = (mesh.normals[a] * share.x + mesh.normals[b] * share.y + mesh.normals[c] * share.z).normalized()
		if not mesh.course.is_empty():
			water.to_sea = mesh.course[COURSE * a] * share.x + mesh.course[COURSE * b] * share.y + mesh.course[COURSE * c] * share.z
			water.width = mesh.course[COURSE * a + 1] * share.x + mesh.course[COURSE * b + 1] * share.y \
					+ mesh.course[COURSE * c + 1] * share.z
			if water.width < 0.0:
				# As water.gdshader has it: a small lake says there how it looks.
				water.dark = clampf(-water.width, 0.0, 1.0) if water.width > -1.5 else 0.0
				water.clear = clampf(-water.width - 2.0, 0.0, 1.0)
				water.width = 0.0
		water.kind = LAKE if flow.is_zero_approx() else RIVER
		highest = water
	return highest


static func _index(mesh: _Mesh) -> void:
	if mesh.read.is_valid():
		_fill(mesh, mesh.read.call())
	var corners := PackedVector3Array()
	corners.resize(mesh.indices.size())
	for i in mesh.indices.size():
		corners[i] = mesh.vertices[mesh.indices[i]]
	mesh.triangles = TriangleMesh.new()
	mesh.triangles.create_from_faces(corners)
