@tool
class_name Terrain
extends Node3D
## Hand-authored ground for an outdoor area: flat-shaded, low-poly, with
## gentle hills, and steep slopes around the edges of the walkable area.
##
## The ground is a grid of [member cell_size] metre cells, [member size] across
## and centred on this node's x and z (its height and turn are ignored: the
## heights are absolute, the grid lines up with the axes). Its height is gentle
## noise, plus a rim of hills that rises outside [member playable_area] (too
## steep to climb, so the area needs no invisible walls). Then it follows the
## features found under [member features_root]: [TerrainRiver]s carve their
## beds, [TerrainPad]s level and paint the ground (building plots, the square,
## a pass through the hills), and [TerrainPath]s paint roads. So the ground
## follows the authored layout: move a building, and its plot moves with it.
##
## Nodes in the [constant SNAP_GROUP] group under [member features_root] are
## put on the ground once it is built: place markers, spawns, props, so the
## authored layout only needs their x and z.
##
## The mesh and its collision are built when the node enters the tree (in the
## editor too) and are not saved with the scene. [method get_height] gives the
## ground height of the built mesh at any point, and [method is_clear] tells
## scattered dressing where to stay off.

## How a patch of ground is painted.
enum Surface { GRASS, DIRT, COBBLE, SOIL, FIELD, SAND }

const SURFACE_COLORS := {
	Surface.GRASS: Color(0.39, 0.56, 0.33),
	Surface.DIRT: Color(0.6, 0.47, 0.32),
	Surface.COBBLE: Color(0.6, 0.58, 0.54),
	Surface.SOIL: Color(0.42, 0.31, 0.22),
	Surface.FIELD: Color(0.74, 0.65, 0.38),
	Surface.SAND: Color(0.6, 0.55, 0.42),
}
## Slopes steeper than [member rock_slope_deg] are painted as bare rock.
const ROCK_COLOR := Color(0.5, 0.48, 0.44)
## Width of one furrow of a field, in metres.
const FURROW_WIDTH := 2.5
## Nodes in this group are moved onto the ground when the terrain is built.
const SNAP_GROUP := &"snap_to_ground"

## Emitted when the mesh and collision have been (re)built.
signal built

## Width (x) and depth (z) of the ground, in metres, centred on the origin.
@export var size := Vector2(400, 400)
## Size of one grid cell, in metres.
@export var cell_size := 2.0

@export_group("Variation")
@export var noise_seed := 7
## Height of the gentle hills, in metres, from lowest to highest.
@export var noise_amplitude := 2.5
@export var noise_frequency := 0.012

@export_group("Boundary")
## The walkable area (x, z). Outside it the ground rises too steeply to climb.
@export var playable_area := Rect2(-130, -175, 275, 340)
@export var playable_corner_radius := 40.0
## Inside the edge, the ground starts to rise this far out, in metres...
@export var foothill_width := 25.0
## ... reaching this height at the edge, in metres.
@export var foothill_height := 3.0
## Beyond the edge the ground climbs this many metres per metre (1.0 is 45°).
@export var cliff_slope := 2.0
@export var max_height := 32.0

@export_group("Features")
## The node whose descendants are searched for terrain features.
@export var features_root: NodePath = ^".."
## Ground steeper than this is painted as rock.
@export_range(0.0, 90.0) var rock_slope_deg := 33.0

@export_tool_button("Rebuild") var _rebuild_button := build

var _noise := FastNoiseLite.new()
var _pads: Array[TerrainPad] = []
var _snapped: Array[Node3D] = []
## [path, polyline, bounds] for each TerrainPath.
var _paths: Array = []
## [river, polyline, bounds] for each TerrainRiver.
var _rivers: Array = []
## Vertex heights, row by row (z), [member _columns] per row.
var _heights := PackedFloat32Array()
var _columns := 0
var _rows := 0
var _origin := Vector2.ZERO
var _built := false


func _ready() -> void:
	build()


## Whether the ground has been built.
func is_built() -> bool:
	return _built


## (Re)builds the ground mesh and collision from the current features.
func build() -> void:
	_collect_features()
	_noise.seed = noise_seed
	_noise.frequency = noise_frequency
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.fractal_octaves = 3

	_columns = int(ceil(size.x / cell_size)) + 1
	_rows = int(ceil(size.y / cell_size)) + 1
	var centre := global_position if is_inside_tree() else position
	_origin = Vector2(centre.x, centre.z) - size * 0.5
	_heights.resize(_columns * _rows)
	for row in _rows:
		var z := _origin.y + row * cell_size
		for column in _columns:
			_heights[row * _columns + column] = height_at(_origin.x + column * cell_size, z)
	_build_mesh()
	for node in _snapped:
		var at := node.global_position
		node.global_position = Vector3(at.x, get_height(at.x, at.z), at.z)
	_built = true
	built.emit()


## The ground height of the built mesh at [param x], [param z]. Outside the
## ground, the height of its nearest edge.
func get_height(x: float, z: float) -> float:
	var u := clampf((x - _origin.x) / cell_size, 0.0, _columns - 1.0001)
	var v := clampf((z - _origin.y) / cell_size, 0.0, _rows - 1.0001)
	var column := int(u)
	var row := int(v)
	u -= column
	v -= row
	var a := _heights[row * _columns + column]
	var b := _heights[row * _columns + column + 1]
	var c := _heights[(row + 1) * _columns + column]
	var d := _heights[(row + 1) * _columns + column + 1]
	# Matches the triangulation in _build_mesh: diagonal from a to d.
	if u >= v:
		return a + u * (b - a) + v * (d - b)
	return a + v * (c - a) + u * (d - c)


## The designed height at [param x], [param z], before it is sampled into
## the grid: noise, rivers, rim and pads, in that order.
func height_at(x: float, z: float) -> float:
	var point := Vector2(x, z)
	var h := noise_amplitude * (0.5 + 0.5 * _noise.get_noise_2d(x, z))
	for entry in _rivers:
		if not (entry[2] as Rect2).has_point(point):
			continue
		var river: TerrainRiver = entry[0]
		var distance := _polyline_distance(point, entry[1])
		var half := river.width * 0.5
		var top := river.water_level() + river.bank_height
		var valley := 1.0 - smoothstep(half + river.bank, half + river.bank + river.blend, distance)
		h = lerpf(h, top, valley)
		var channel := 1.0 - smoothstep(half - 2.0, half + river.bank, distance)
		h = lerpf(h, river.water_level() - river.depth, channel)
	# After the rivers, so a river runs into the hills instead of cutting
	# through them; before the pads, so a pad can cut a pass.
	h += _rim_height(point)
	for pad in _pads:
		if not pad.flatten:
			continue
		var distance := pad.distance_to(point)
		if distance >= pad.blend:
			continue
		h = lerpf(h, pad.global_position.y, 1.0 - smoothstep(0.0, pad.blend, distance))
	return h


## Whether [param x], [param z] is free for scattered dressing (grass, rocks,
## trees): at least [param margin] metres from every path, pad (building
## plots, fields, the square, clearings) and river bank, and inside the
## walkable area when [param playable_only].
func is_clear(x: float, z: float, margin: float, playable_only := false) -> bool:
	var point := Vector2(x, z)
	if playable_only and _playable_distance(point) > -margin:
		return false
	for entry in _rivers:
		var river: TerrainRiver = entry[0]
		if (entry[2] as Rect2).has_point(point) \
				and _polyline_distance(point, entry[1]) < river.width * 0.5 + river.bank + margin:
			return false
	for entry in _paths:
		var path: TerrainPath = entry[0]
		if (entry[2] as Rect2).grow(margin).has_point(point) \
				and _polyline_distance(point, entry[1]) < path.width * 0.5 + margin:
			return false
	for pad in _pads:
		if pad.distance_to(point) < margin:
			return false
	return true


## Signed distance, in metres, from [param point] (x, z) to the edge of
## [member playable_area]: negative inside.
func playable_distance(x: float, z: float) -> float:
	return _playable_distance(Vector2(x, z))


## A [Path3D]'s curve as a polyline of world-space (x, z) points.
static func curve_polyline(path: Path3D) -> PackedVector2Array:
	var result := PackedVector2Array()
	if path.curve == null:
		return result
	var xform := path.global_transform if path.is_inside_tree() else path.transform
	for point in path.curve.tessellate(4, 6.0):
		var world := xform * point
		result.append(Vector2(world.x, world.z))
	return result


func _collect_features() -> void:
	_pads.clear()
	_snapped.clear()
	_paths.clear()
	_rivers.clear()
	var root := get_node_or_null(features_root)
	if root == null:
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is TerrainPad:
			_pads.append(node)
		elif node is TerrainPath:
			var line: PackedVector2Array = node.polyline()
			_paths.append([node, line, _bounds(line, node.width * 0.5)])
		elif node is TerrainRiver:
			var line: PackedVector2Array = node.polyline()
			_rivers.append([node, line, _bounds(line, node.width * 0.5 + node.bank + node.blend)])
		if node is Node3D and node.is_in_group(SNAP_GROUP):
			_snapped.append(node)
		stack.append_array(node.get_children())


func _bounds(line: PackedVector2Array, margin: float) -> Rect2:
	if line.is_empty():
		return Rect2()
	var rect := Rect2(line[0], Vector2.ZERO)
	for point in line:
		rect = rect.expand(point)
	return rect.grow(margin)


func _playable_distance(point: Vector2) -> float:
	var centre := playable_area.get_center()
	var radius := minf(playable_corner_radius, minf(playable_area.size.x, playable_area.size.y) * 0.5)
	var q := (point - centre).abs() - (playable_area.size * 0.5 - Vector2(radius, radius))
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - radius


func _rim_height(point: Vector2) -> float:
	var distance := _playable_distance(point)
	if distance <= -foothill_width:
		return 0.0
	if distance <= 0.0:
		var t := (distance + foothill_width) / foothill_width
		return foothill_height * t * t
	# Rough the cliffs up a little so the rim does not look machined.
	var rough := 1.0 + 0.35 * _noise.get_noise_2d(point.x * 2.7 + 500.0, point.y * 2.7)
	var top := max_height * (0.75 + 0.25 * _noise.get_noise_2d(point.x * 1.9 - 300.0, point.y * 1.9))
	return minf(foothill_height + cliff_slope * distance * rough, top)


static func _polyline_distance(point: Vector2, line: PackedVector2Array) -> float:
	var best := INF
	for i in line.size() - 1:
		var a := line[i]
		var ab := line[i + 1] - a
		var t := clampf((point - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		best = minf(best, point.distance_squared_to(a + ab * t))
	return sqrt(best)


## The colour of the ground around [param point] (a cell centre).
func _surface_color(point: Vector2) -> Color:
	for entry in _rivers:
		var river: TerrainRiver = entry[0]
		if (entry[2] as Rect2).has_point(point) \
				and _polyline_distance(point, entry[1]) < river.width * 0.5 + river.bank * 0.6:
			return SURFACE_COLORS[Surface.SAND]
	for entry in _paths:
		var path: TerrainPath = entry[0]
		if (entry[2] as Rect2).has_point(point) and _polyline_distance(point, entry[1]) < path.width * 0.5:
			return SURFACE_COLORS[path.surface]
	# Later pads paint over earlier ones.
	for i in range(_pads.size() - 1, -1, -1):
		var pad := _pads[i]
		if pad.surface == Surface.GRASS or pad.distance_to(point) > 0.0:
			continue
		if pad.surface == Surface.FIELD:
			var furrow := int(floor(pad.to_local_2d(point).x / FURROW_WIDTH))
			return SURFACE_COLORS[Surface.FIELD] if furrow % 2 == 0 else SURFACE_COLORS[Surface.SOIL]
		return SURFACE_COLORS[pad.surface]
	return SURFACE_COLORS[Surface.GRASS]


func _build_mesh() -> void:
	for child in get_children():
		if child.has_meta(&"terrain_generated"):
			remove_child(child)
			child.queue_free()

	var cells := (_columns - 1) * (_rows - 1)
	var vertices := PackedVector3Array()
	vertices.resize(cells * 6)
	var normals := PackedVector3Array()
	normals.resize(cells * 6)
	var colors := PackedColorArray()
	colors.resize(cells * 6)
	var rock_y := cos(deg_to_rad(rock_slope_deg))
	var n := 0
	for row in _rows - 1:
		var z0 := _origin.y + row * cell_size
		var z1 := z0 + cell_size
		for column in _columns - 1:
			var x0 := _origin.x + column * cell_size
			var x1 := x0 + cell_size
			var i := row * _columns + column
			var a := Vector3(x0, _heights[i], z0)
			var b := Vector3(x1, _heights[i + 1], z0)
			var c := Vector3(x0, _heights[i + _columns], z1)
			var d := Vector3(x1, _heights[i + _columns + 1], z1)
			var base := _surface_color(Vector2(x0 + cell_size * 0.5, z0 + cell_size * 0.5))
			for triangle in 2:
				var p: Vector3 = a
				var q: Vector3 = b if triangle == 0 else d
				var r: Vector3 = d if triangle == 0 else c
				# Godot's front faces wind clockwise seen from the front.
				var normal := (p - r).cross(p - q).normalized()
				var color := ROCK_COLOR if normal.y < rock_y else base
				# A little per-face variation, for the low-poly look.
				var jitter := 1.0 + 0.05 * (_hash(column, row, triangle) - 0.5)
				color = Color(color.r * jitter, color.g * jitter, color.b * jitter)
				vertices[n] = p
				vertices[n + 1] = q
				vertices[n + 2] = r
				for k in 3:
					normals[n + k] = normal
					colors[n + k] = color
				n += 3

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	mesh.surface_set_material(0, material)

	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	mesh_instance.mesh = mesh
	mesh_instance.set_meta(&"terrain_generated", true)
	# The vertices are in world space.
	mesh_instance.top_level = true
	add_child(mesh_instance)

	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(vertices)
	var body := StaticBody3D.new()
	body.name = "Body"
	body.set_meta(&"terrain_generated", true)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	body.top_level = true
	add_child(body)


static func _hash(x: int, y: int, k: int) -> float:
	var h := (x * 73856093) ^ (y * 19349663) ^ (k * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h >> 8) & 0xFFFF) / 65535.0
