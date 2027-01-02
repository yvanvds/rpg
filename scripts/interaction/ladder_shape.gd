class_name LadderShape
extends RefCounted
## What one sees of a [Ladder] (#584): two poles that were trees once, not quite straight and thinner at the top, and rungs that somebody cut by hand, no two alike,
## worn thin in the middle by all the feet.
##
## Another scene can build it with its own material: the mesh has UVs in [constant TILE] metres to the whole texture, normals and tangents, and no colours.

const WOOD := "res://scenes/world/ladder_wood.tres"
const TILE := 0.9
## Of a pole, and of a rung.
const POLE_SIDES := 9
const RUNG_SIDES := 7
## How far a pole strays from straight, in metres, and how far the rungs stick out of it.
const CROOKED := 0.014
const STICKS_OUT := 0.022
## A piece of a pole is about so long.
const PIECE := 0.3


static func build(ladder: Ladder) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_all(tool, ladder, func() -> void: pass)
	tool.index()
	tool.generate_tangents()
	return tool.commit()


## The same piece by piece, as the arrays of a mesh each: the two poles and then the rungs, from the lowest up. For who gives every piece of wood a colour of its own.
static func pieces(ladder: Ladder) -> Array[Array]:
	var all: Array[Array] = []
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_all(tool, ladder, func() -> void:
		tool.index()
		tool.generate_tangents()
		all.append(tool.commit_to_arrays())
		tool.clear()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES))
	return all


## Calls [param ends] after each piece.
static func _add_all(tool: SurfaceTool, ladder: Ladder, ends: Callable) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = hash(ladder.variant)
	for side in [-1.0, 1.0]:
		_add_pole(tool, ladder, side, random)
		ends.call()
	for number in range(1, ladder.count()):
		_add_rung(tool, ladder, number, random)
		ends.call()


static func _add_pole(tool: SurfaceTool, ladder: Ladder, side: float, random: RandomNumberGenerator) -> void:
	var long := ladder.get_length() * (1.0 + ladder.above / ladder.height) + random.randf_range(-0.04, 0.05)
	var pieces := maxi(ceili(long / PIECE), 4)
	var phases := Vector4(random.randf() * TAU, random.randf() * TAU, random.randf() * TAU, random.randf() * TAU)
	var middles := PackedVector3Array()
	var radii := PackedFloat32Array()
	for i in pieces + 1:
		var along := long * i / pieces
		var aside := sin(along * 1.9 + phases.x) * 0.7 + sin(along * 4.7 + phases.y) * 0.3
		var off := sin(along * 1.6 + phases.z) * 0.7 + sin(along * 5.3 + phases.w) * 0.3
		middles.append(ladder.point(along, off * CROOKED * 0.6, side * ladder.width * 0.5 + aside * CROOKED))
		radii.append(ladder.thick * lerpf(1.1, 0.88, along / long) * random.randf_range(0.95, 1.05))
	# The ends are rounded off.
	middles.append(middles[-1] + (middles[-1] - middles[-2]).normalized() * ladder.thick * 0.35)
	radii.append(radii[-1] * 0.6)
	_add_round(tool, middles, radii, POLE_SIDES, random)


static func _add_rung(tool: SurfaceTool, ladder: Ladder, number: int, random: RandomNumberGenerator) -> void:
	var half := ladder.width * 0.5
	var middles := PackedVector3Array()
	var radii := PackedFloat32Array()
	var radius := ladder.rung_radius(number)
	var left := half + ladder.thick + STICKS_OUT * random.randf_range(0.2, 1.3)
	var right := half + ladder.thick + STICKS_OUT * random.randf_range(0.2, 1.3)
	for at in [[-left, 0.85], [-half * 0.8, 1.04], [-half * 0.45, 0.97], [0.0, 0.92], [half * 0.45, 0.97], [half * 0.8, 1.04], [right, 0.85]]:
		middles.append(ladder.rung(number, at[0]))
		radii.append(radius * at[1] * random.randf_range(0.97, 1.03))
	_add_round(tool, middles, radii, RUNG_SIDES, random)


## A round piece of wood along [param middles], closed at its ends, with the grain along it.
static func _add_round(tool: SurfaceTool, middles: PackedVector3Array, radii: PackedFloat32Array, sides: int, random: RandomNumberGenerator) -> void:
	var from := Vector2(random.randf(), random.randf())
	var rings: Array[PackedVector3Array] = []
	var outs: Array[PackedVector3Array] = []
	var way := (middles[-1] - middles[0]).normalized()
	var side := way.cross(Vector3.BACK if absf(way.z) < 0.7 else Vector3.UP).normalized()
	var other := way.cross(side)
	# Not quite round, and the same all along.
	var bumps := PackedFloat32Array()
	for k in sides:
		bumps.append(random.randf_range(0.93, 1.05))
	for i in middles.size():
		var ring := PackedVector3Array()
		var out := PackedVector3Array()
		for k in sides:
			var normal := side * cos(TAU * k / sides) + other * sin(TAU * k / sides)
			out.append(normal)
			ring.append(middles[i] + normal * radii[i] * bumps[k])
		rings.append(ring)
		outs.append(out)
	var around := TAU * radii[0] / TILE
	var along := 0.0
	for i in middles.size() - 1:
		var on := along + middles[i].distance_to(middles[i + 1]) / TILE
		for k in sides:
			var next := (k + 1) % sides
			var uvs := [from + Vector2(around * k / sides, along), from + Vector2(around * (k + 1) / sides, along),
					from + Vector2(around * (k + 1) / sides, on), from + Vector2(around * k / sides, on)]
			var points := [rings[i][k], rings[i][next], rings[i + 1][next], rings[i + 1][k]]
			var normals := [outs[i][k], outs[i][next], outs[i + 1][next], outs[i + 1][k]]
			for corner: int in [0, 1, 2, 0, 2, 3]:
				_add_corner(tool, points[corner], normals[corner], uvs[corner])
		along = on
	for end: int in [0, middles.size() - 1]:
		var normal := -way if end == 0 else way
		for k in sides:
			var next := (k + 1) % sides
			var points := [middles[end], rings[end][next], rings[end][k]] if end == 0 else [middles[end], rings[end][k], rings[end][next]]
			for corner: Vector3 in points:
				var off := (corner - middles[end]) / TILE
				_add_corner(tool, corner, normal, from + Vector2(off.dot(side), off.dot(other)))


static func _add_corner(tool: SurfaceTool, at: Vector3, normal: Vector3, uv: Vector2) -> void:
	tool.set_normal(normal)
	tool.set_uv(uv)
	tool.add_vertex(at)
