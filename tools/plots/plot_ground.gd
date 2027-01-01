extends RefCounted
## What people made of the ground on a plot (#495; docs/design/plots.md, "The ground"): how much worn earth, mud, cobbles, gravel and straw lies where, as a mesh that lies on the ground that is there
## (plot_ground.gdshader), and how high the grass may grow there.

## In the order of the shader's COLOR; and straw, which lies over the others.
const KINDS: PackedStringArray = ["worn", "mud", "cobbles", "gravel", "straw"]
const CELL := 0.35
const GRASS_CELL := 0.25
## Metres over which it thins out.
const SOFT := 0.5

## {"of", "line", "half"} or {"of", "around"} or {"of", "at", "half": Vector2}, with "soft", "much", "wild". Add them by parts_of().
var shapes: Array[Dictionary] = []
## The same, of what grass may do there: "grass", 0 none to 1 as high as elsewhere; and "rough", the share of it that no beast eats, which stands in tufts.
var mown: Array[Dictionary] = []
var ground: Callable

var _wavers := FastNoiseLite.new()
var _tufts := FastNoiseLite.new()


func _init(on: Callable, seed_number := 0) -> void:
	ground = on
	_wavers.seed = seed_number
	_wavers.frequency = 0.45
	_wavers.fractal_octaves = 2
	_tufts.seed = seed_number + 1
	_tufts.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_tufts.frequency = 0.16
	_tufts.fractal_octaves = 3


## [param shape], ready to be asked about: a long line in pieces, each with the box that it is in, because who asks does so for every place of a plot.
static func parts_of(shape: Dictionary) -> Array[Dictionary]:
	const MANY := 8
	var parts: Array[Dictionary] = []
	var line: PackedVector2Array = shape.get("line", PackedVector2Array())
	if line.size() <= MANY or shape.has("ruts"):
		parts.append(shape.duplicate())
	else:
		var i := 0
		while i < line.size() - 1:
			var part := shape.duplicate()
			part["line"] = line.slice(i, i + MANY + 1)
			parts.append(part)
			i += MANY
	for part in parts:
		part["box"] = box_of(part).grow(float(part.get("wild", 0.0)) + float(part.get("soft", SOFT)))
	return parts


## How far [param at] is within [param shape], whose rim wavers by up to "wild" metres.
func inside(shape: Dictionary, at: Vector2) -> float:
	var wild: float = shape.get("wild", 0.0)
	if wild > 0.0:
		at += Vector2(_wavers.get_noise_2dv(at), _wavers.get_noise_2dv(at + Vector2(90, 40))) * wild * 2.2
	return within(shape, at)


## How far [param at] is within [param shape], in metres; below 0 outside.
static func within(shape: Dictionary, at: Vector2) -> float:
	if shape.has("line"):
		var line: PackedVector2Array = shape.line
		var least := INF
		for i in line.size() - 1:
			least = minf(least, at.distance_to(Geometry2D.get_closest_point_to_segment(at, line[i], line[i + 1])))
		return float(shape.half) - least
	if shape.has("around"):
		var around: PackedVector2Array = shape.around
		var least := INF
		for i in around.size():
			least = minf(least, at.distance_to(Geometry2D.get_closest_point_to_segment(at, around[i], around[(i + 1) % around.size()])))
		return least if Geometry2D.is_point_in_polygon(at, around) else -least
	var here: Vector2 = (at - shape.at).rotated(-float(shape.get("turn", 0.0)))
	var half: Vector2 = shape.half
	if shape.get("round", false):
		return (1.0 - (here / half).length()) * minf(half.x, half.y)
	return minf(half.x - absf(here.x), half.y - absf(here.y))


static func box_of(shape: Dictionary) -> Rect2:
	if shape.has("at"):
		var most: float = (shape.half as Vector2).length() + 1.0
		return Rect2(shape.at - Vector2.ONE * most, Vector2.ONE * most * 2.0)
	var points: PackedVector2Array = shape.line if shape.has("line") else shape.around
	var box := Rect2(points[0], Vector2.ZERO)
	for point in points:
		box = box.expand(point)
	return box.grow(float(shape.get("half", 0.0)) + 1.0)


## How much of each of [constant KINDS] lies at [param at].
func lies(at: Vector2) -> PackedFloat32Array:
	var all := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
	for shape in shapes:
		if not (shape.box as Rect2).has_point(at):
			continue
		var soft: float = shape.get("soft", SOFT)
		var much := smoothstep(-soft, soft * 0.6, inside(shape, at)) * float(shape.get("much", 1.0))
		var kind := KINDS.find(shape.of)
		all[kind] = maxf(all[kind], much)
	# What was laid lies over what was only worn.
	var laid := maxf(all[2], all[3])
	all[0] *= 1.0 - 0.9 * laid
	all[1] *= 1.0 - 0.6 * laid
	return all


func is_bare(at: Vector2) -> float:
	var here := lies(at)
	return clampf(here[0] + here[1] + here[2] + here[3] + 0.5 * here[4], 0.0, 1.0)


func whole() -> Rect2:
	var all := Rect2()
	for shape in shapes + mown:
		all = box_of(shape) if all.size == Vector2.ZERO else all.merge(box_of(shape))
	return all


## The mesh, or null when nothing was done to the ground. [param holes]: where a house is dug in.
func mesh(holes: Array[Rect2] = []) -> ArrayMesh:
	if shapes.is_empty():
		return null
	var box := whole()
	var wide := Vector2i(ceili(box.size.x / CELL) + 1, ceili(box.size.y / CELL) + 1)
	var known := PackedInt32Array()
	known.resize(wide.x * wide.y)
	known.fill(-1)
	var much := []
	much.resize(wide.x * wide.y)
	for z in wide.y:
		for x in wide.x:
			much[z * wide.x + x] = lies(box.position + Vector2(x, z) * CELL)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var others := PackedVector2Array()
	var indices := PackedInt32Array()
	var is_there := func(i: int) -> bool: return much[i][0] + much[i][1] + much[i][2] + much[i][3] + much[i][4] > 0.03
	for z in wide.y - 1:
		for x in wide.x - 1:
			var four := [z * wide.x + x, z * wide.x + x + 1, (z + 1) * wide.x + x + 1, (z + 1) * wide.x + x]
			var middle := box.position + Vector2(x + 0.5, z + 0.5) * CELL
			if not four.any(is_there) or holes.any(func(hole: Rect2) -> bool: return hole.has_point(middle)):
				continue
			var corners := PackedInt32Array()
			for i: int in four:
				if known[i] < 0:
					var at := box.position + Vector2(i % wide.x, i / wide.x) * CELL
					var high: float = ground.call(at)
					known[i] = vertices.size()
					vertices.append(Vector3(at.x, high + 0.012, at.y))
					normals.append(Vector3(ground.call(at - Vector2(0.4, 0)) - ground.call(at + Vector2(0.4, 0)), 0.8, ground.call(at - Vector2(0, 0.4)) - ground.call(at + Vector2(0, 0.4))).normalized())
					colors.append(Color(much[i][0], much[i][1], much[i][2], much[i][3]))
					others.append(Vector2(much[i][4], 0.0))
				corners.append(known[i])
			indices.append_array([corners[0], corners[1], corners[2], corners[0], corners[2], corners[3]])
	for shape in shapes:
		if shape.has("ruts"):
			_rut(shape, vertices, others)
	if vertices.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV2] = others
	arrays[Mesh.ARRAY_INDEX] = indices
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made


## Two wheels went along the line of [param shape] each day, "ruts" metres apart.
static func _rut(shape: Dictionary, vertices: PackedVector3Array, others: PackedVector2Array) -> void:
	for i in vertices.size():
		var middle := float(shape.half) - within(shape, Vector2(vertices[i].x, vertices[i].z))
		others[i].y = maxf(others[i].y, 1.0 - smoothstep(0.08, 0.42, absf(middle - float(shape.ruts) / 2.0)))


## How high the grass is at [param at], of [param shape]: what is "rough" of it was left, here a hand's breadth and there some metres of it, and not all of that is as high.
func _eaten(at: Vector2, shape: Dictionary) -> float:
	var rough: float = shape.get("rough", 0.0)
	if rough <= 0.0:
		return shape.grass
	# The noise is seldom beyond 0.55, and half of it is below 0.
	var from := lerpf(0.55, -0.55, rough)
	return lerpf(shape.grass, 1.0, smoothstep(from, from + 0.16, _tufts.get_noise_2dv(at)) * (0.8 + 0.4 * _tufts.get_noise_2dv(at * 2.3)))


## How high grass may be, 0 to 1, in cells of GRASS_CELL: [where the first is, how many across, the bytes].
func grass() -> Array:
	var box := whole()
	var wide := Vector2i(ceili(box.size.x / GRASS_CELL), ceili(box.size.y / GRASS_CELL))
	var bytes := PackedByteArray()
	bytes.resize(wide.x * wide.y)
	for z in wide.y:
		for x in wide.x:
			var at := box.position + (Vector2(x, z) + Vector2(0.5, 0.5)) * GRASS_CELL
			var high := 1.0 - smoothstep(0.15, 0.75, is_bare(at))
			for one in mown:
				if (one.box as Rect2).has_point(at):
					high = minf(high, lerpf(1.0, _eaten(at, one), smoothstep(-float(one.get("soft", 0.15)), 0.1, inside(one, at))))
			bytes[z * wide.x + x] = roundi(high * 255.0)
	return [box.position, wide.x, bytes]
