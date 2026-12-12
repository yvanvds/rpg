@tool
class_name TerrainPad
extends Marker3D
## A patch of ground the [Terrain] levels to this node's height and, unless
## its surface is GRASS, paints: a building's plot, the village square, a
## garden, a field, a mountain pass.
##
## A circle of [member radius], or, when [member size] is not zero, a rectangle
## of that size turned with the node. The ground blends back to its natural
## height over [member blend] metres around it. Building scenes carry their own
## pad, so moving a building moves the level ground with it.

@export var radius := 5.0
## Width (x) and depth (z) of a rectangular pad. Zero: the pad is a circle.
@export var size := Vector2.ZERO
## Metres over which the ground blends back to its natural height.
@export var blend := 6.0
## How the pad is painted.
@export var surface := Terrain.Surface.GRASS
## Whether the pad levels the ground. A pad that only paints leaves the
## natural height alone.
@export var flatten := true


## Signed distance, in metres, from [param point] (x, z) to the pad's edge,
## measured on the ground plane: negative inside.
func distance_to(point: Vector2) -> float:
	var centre := Vector2(global_position.x, global_position.z)
	if size == Vector2.ZERO:
		return point.distance_to(centre) - radius
	var basis_x := Vector2(global_basis.x.x, global_basis.x.z).normalized()
	var offset := point - centre
	# Local coordinates: along the pad's x axis and its z axis.
	var local := Vector2(offset.dot(basis_x), offset.dot(Vector2(-basis_x.y, basis_x.x)))
	var q := local.abs() - size * 0.5
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0)


## The point (x, z) in the pad's own frame: x along its x axis, y along its
## z axis. Fields use it to lay out their furrows.
func to_local_2d(point: Vector2) -> Vector2:
	var basis_x := Vector2(global_basis.x.x, global_basis.x.z).normalized()
	var offset := point - Vector2(global_position.x, global_position.z)
	return Vector2(offset.dot(basis_x), offset.dot(Vector2(-basis_x.y, basis_x.x)))


## How far, in metres, the pad reaches from its centre, blend included.
func reach() -> float:
	var extent := radius if size == Vector2.ZERO else size.length() * 0.5
	return extent + (blend if flatten else 0.0)
