class_name CellarGround
extends Node3D
## The ground of a Terrain3D is left out where a house has a cellar (#510; docs/design/world-building.md, "The towns"), and nowhere else: not a hand's breadth beside its walls.
##
## The ground can only have a hole round a vertex, which is a piece of up to 4 m across. So it gets those, in memory, as the caves do ([Caves]), and what they took beside the cellar is put back here: solid,
## and drawn by the ground's own shader, so that nobody sees or feels where the one ends and the other begins. To leave the cellar out in that shader itself cost 25 ms a frame: with a "discard" in it the ground
## is worked out for every depth and shadow map too.
##
## Such a hole is marked. By that [GroundHeight] knows that the ground goes on over it, and the shader that it is only there near by: from afar the ground is coarser, and the hole would be wider than the house.

## The bit of the control map that marks such a hole. Terrain3D has no use for it, and neither has tools/worldgen/paint.py. It is in ground.gdshader too.
const MENDED := 1 << 3
## A sliver of the ground, in square metres, that nobody feels.
const LEAST := 0.0004
## Up to how far, in metres, what was put back is drawn: past the last hole that ground.gdshader has, which is 104 m away along x and z.
const SEEN := 170.0


## Opens [param terrain] in [param cellars], each its corners as x and z.
func _init(terrain: Terrain3D, cellars: Array[PackedVector2Array]) -> void:
	name = "BesideCellars"
	var spacing := terrain.vertex_spacing
	var holes: Array[Dictionary] = []
	var places := PackedVector3Array()
	for cellar in cellars:
		var own: Dictionary[Vector2i, bool] = {}
		_find_holes(cellar, spacing, own)
		holes.append(own)
		for hole in own:
			places.append(Vector3(hole.x * spacing, 0.0, hole.y * spacing))
	var done: Dictionary[Array, bool] = {}
	for i in cellars.size():
		# Near what is in it, for the engine reckons with few digits.
		var middle := cellars[i][0]
		var faces := PackedVector3Array()
		for hole: Vector2i in holes[i]:
			for triangle in _triangles_at(hole):
				if done.has(triangle):
					continue
				done[triangle] = true
				var corners := PackedVector3Array()
				for vertex: Vector2i in triangle:
					var at := Vector3(vertex.x * spacing, 0.0, vertex.y * spacing)
					at.y = terrain.data.get_height(at)
					corners.append(at)
				if is_finite(corners[0].y + corners[1].y + corners[2].y):
					_put_back(corners, cellars, middle, faces)
		if not faces.is_empty():
			_add(terrain, faces, Vector3(middle.x, 0.0, middle.y))
	Caves.open_ground(terrain, places, MENDED)


## Puts [param faces] there, solid and to be seen, as the ground of [param terrain] is.
func _add(terrain: Terrain3D, faces: PackedVector3Array, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = at
	body.collision_layer = terrain.collision_layer
	body.collision_mask = 0
	var solid := ConcavePolygonShape3D.new()
	solid.set_faces(faces)
	var shape := CollisionShape3D.new()
	shape.shape = solid
	body.add_child(shape)
	add_child(body)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = faces
	var ups := PackedVector3Array()
	ups.resize(faces.size())
	ups.fill(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = ups
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var seen := MeshInstance3D.new()
	seen.mesh = mesh
	seen.layers = terrain.render_layers
	seen.cast_shadow = terrain.cast_shadows as int as GeometryInstance3D.ShadowCastingSetting
	seen.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	seen.visibility_range_end = SEEN
	body.add_child(seen)
	# It is no resource of Godot's.
	RenderingServer.instance_geometry_set_material_override(seen.get_instance(), terrain.material.get_material_rid())


## Adds to [param holes] the fewest vertices by which nothing solid is left in [param cellar]: those in it, and where the ground reaches in between them, the nearest beside it.
static func _find_holes(cellar: PackedVector2Array, spacing: float, holes: Dictionary[Vector2i, bool]) -> void:
	var low := cellar[0]
	var high := cellar[0]
	for corner in cellar:
		low = low.min(corner)
		high = high.max(corner)
	var from := Vector2i((low / spacing).floor())
	var to := Vector2i((high / spacing).ceil())
	for z in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			if Geometry2D.is_point_in_polygon(Vector2(x, z) * spacing, cellar):
				holes[Vector2i(x, z)] = true
	for z in range(from.y, to.y):
		for x in range(from.x, to.x):
			for triangle in _triangles_of(Vector2i(x, z)):
				if triangle.any(func(vertex: Vector2i) -> bool: return holes.has(vertex)):
					continue
				var corners := PackedVector2Array(triangle.map(func(vertex: Vector2i) -> Vector2: return Vector2(vertex) * spacing))
				if Geometry2D.intersect_polygons(corners, cellar).all(func(part: PackedVector2Array) -> bool: return _area(part) < LEAST):
					continue
				var nearest: Vector2i = triangle[0]
				for vertex: Vector2i in triangle:
					if _away(cellar, Vector2(vertex) * spacing) < _away(cellar, Vector2(nearest) * spacing):
						nearest = vertex
				holes[nearest] = true


## The two triangles that are solid between four vertices, of which [param first] is the one with the least x and z.
static func _triangles_of(first: Vector2i) -> Array[Array]:
	return [[first, first + Vector2i(1, 0), first + Vector2i.ONE], [first, first + Vector2i.ONE, first + Vector2i(0, 1)]]


## Those that a hole at [param vertex] takes.
static func _triangles_at(vertex: Vector2i) -> Array[Array]:
	var found: Array[Array] = []
	for z in [-1, 0]:
		for x in [-1, 0]:
			found.append_array(_triangles_of(vertex + Vector2i(x, z)).filter(func(triangle: Array) -> bool: return vertex in triangle))
	return found


## Adds what of the triangle with those [param corners] lies beside all [param cellars] to [param faces], seen from [param middle].
static func _put_back(corners: PackedVector3Array, cellars: Array[PackedVector2Array], middle: Vector2, faces: PackedVector3Array) -> void:
	var left: Array[PackedVector2Array] = [PackedVector2Array([Vector2(corners[0].x, corners[0].z), Vector2(corners[1].x, corners[1].z), Vector2(corners[2].x, corners[2].z)])]
	for cellar in cellars:
		var beside: Array[PackedVector2Array] = []
		for part in left:
			beside.append_array(Geometry2D.clip_polygons(part, cellar))
		left = beside
	var plane := Plane(corners[0], corners[1], corners[2])
	for part in left:
		if _area(part) < LEAST:
			continue
		var near := PackedVector2Array(Array(part).map(func(at: Vector2) -> Vector2: return at - middle))
		var numbers := Geometry2D.triangulate_polygon(near)
		for i in range(0, numbers.size(), 3):
			var three := PackedVector3Array()
			for k in 3:
				var at := part[numbers[i + k]]
				three.append(Vector3(near[numbers[i + k]].x, (plane.d - plane.normal.x * at.x - plane.normal.z * at.y) / plane.normal.y, near[numbers[i + k]].y))
			# Its upper side is the solid one.
			if (three[2] - three[0]).cross(three[1] - three[0]).y < 0.0:
				three.reverse()
			faces.append_array(three)


static func _area(polygon: PackedVector2Array) -> float:
	var twice := 0.0
	# From its first corner: kilometres from the middle of the world the products have no digits left for it.
	for i in range(2, polygon.size()):
		twice += (polygon[i - 1] - polygon[0]).cross(polygon[i] - polygon[0])
	return absf(twice) / 2.0


## Metres from [param at] to the edge of [param polygon].
static func _away(polygon: PackedVector2Array, at: Vector2) -> float:
	var nearest := INF
	for i in polygon.size():
		nearest = minf(nearest, at.distance_to(Geometry2D.get_closest_point_to_segment(at, polygon[i - 1], polygon[i])))
	return nearest
