class_name GrassMeshes
extends RefCounted
## The meshes of the grass (#283; docs/design/world-building.md, "The grass"): a tuft of blades,
## and a few stems with a head on them. They are no shapes yet, only which part of which blade a
## vertex is: scenes/world/grass.gdshader bends the blade, and gives it its height, width and
## colour.
##
## For each vertex: ARRAY_VERTEX is (x, how far up its blade it is, z), x and z of the root within
## a circle of radius 1. ARRAY_TEX_UV.x is which side of the blade it is on, -1 to 1, 0 at the tip.
## ARRAY_CUSTOM0 is the same for a whole blade: which way it leans, how far, how high it is among
## the others, and in which order the blades go as one walks away. For a head, ARRAY_CUSTOM1 is
## (out from the stem, aside, the angle of its petal, which of the petals, or -1 for the middle).

const BLADES := 9
const STEMS := 3
const PETALS := 7
## For each level of detail: how far up a blade its pairs of vertices are, and how wide it is there.
## The tip comes after them.
const PROFILES := [
	[[0.0, 0.75], [0.35, 1.0], [0.72, 0.68]],
	[[0.0, 0.85], [0.55, 0.95]],
	[[0.0, 1.0]],
]


## A tuft, in [param detail] 0 (near by) to 2: the same blades in each.
static func tuft(detail: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 283
	var made := _Maker.new()
	for i in BLADES:
		# All round, and evenly over the circle.
		var angle := (i + rng.randf_range(-0.3, 0.3)) * 2.39996
		var root := Vector2.from_angle(angle) * sqrt((i + 0.5) / BLADES)
		var facing := angle + rng.randf_range(-1.1, 1.1)
		var blade := Color(facing, rng.randf_range(0.15, 1.0), rng.randf_range(0.62, 1.12), float(BLADES - 1 - i) / BLADES)
		made.blade(root, blade, PROFILES[detail])
	return made.mesh(false)


## A few stems with heads.
static func stems() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 284
	var made := _Maker.new()
	for i in STEMS:
		var angle := (i + rng.randf_range(-0.2, 0.2)) * TAU / STEMS
		var root := Vector2.from_angle(angle) * rng.randf_range(0.4, 1.0)
		var stem := Color(angle + rng.randf_range(-1.0, 1.0), rng.randf_range(0.2, 1.0), rng.randf_range(0.7, 1.05), float(i) / STEMS)
		made.blade(root, stem, [[0.0, 1.0], [0.4, 0.9], [0.75, 0.8]])
		made.head(root, stem)
	return made.mesh(true)


class _Maker:
	var vertices := PackedVector3Array()
	var sides := PackedVector2Array()
	var blades := PackedFloat32Array()
	var heads := PackedFloat32Array()
	var indices := PackedInt32Array()

	func blade(root: Vector2, about: Color, profile: Array) -> void:
		var first := vertices.size()
		for pair: Array in profile:
			for side: float in [-1.0, 1.0]:
				_add(Vector3(root.x, pair[0], root.y), side * pair[1], about)
		_add(Vector3(root.x, 1.0, root.y), 0.0, about)
		var pairs := profile.size()
		for i in pairs - 1:
			var at := first + 2 * i
			indices.append_array([at, at + 1, at + 2, at + 1, at + 3, at + 2])
		var last := first + 2 * (pairs - 1)
		indices.append_array([last, last + 1, last + 2])

	func head(root: Vector2, about: Color) -> void:
		var tip := Vector3(root.x, 1.0, root.y)
		for i in PETALS:
			var first := vertices.size()
			var order := float(i) / PETALS
			var angle := order * TAU
			for corner: Vector2 in [Vector2(0.12, 0.0), Vector2(0.7, 0.34), Vector2(1.0, 0.0), Vector2(0.7, -0.34)]:
				_add(tip, 0.0, about, Color(corner.x, corner.y, angle, order))
			indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
		var middle := vertices.size()
		for i in 5:
			_add(tip, 0.0, about, Color(0.3, 0.0, i * TAU / 5.0, -1.0))
		indices.append_array([middle, middle + 1, middle + 2, middle, middle + 2, middle + 3, middle, middle + 3, middle + 4])

	func _add(vertex: Vector3, side: float, about: Color, on_head := Color(0, 0, 0, 0)) -> void:
		vertices.append(vertex)
		sides.append(Vector2(side, 0.0))
		blades.append_array([about.r, about.g, about.b, about.a])
		heads.append_array([on_head.r, on_head.g, on_head.b, on_head.a])

	func mesh(with_heads: bool) -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_TEX_UV] = sides
		arrays[Mesh.ARRAY_CUSTOM0] = blades
		var format := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		if with_heads:
			arrays[Mesh.ARRAY_CUSTOM1] = heads
			format |= Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
		arrays[Mesh.ARRAY_INDEX] = indices
		var made := ArrayMesh.new()
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
		return made
