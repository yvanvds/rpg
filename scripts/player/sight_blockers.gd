class_name SightBlockers
extends RefCounted
## What stands in the way of a camera close by: whatever has a collider, and also what only
## shows, such as a tree's leaves, a bush or a roof that sticks out further than its house's
## collider (#314). The people it is told to leave out don't count.
##
## [codeblock]
## var blockers := SightBlockers.new(world_3d, [player, npc])
## blockers.collect(get_tree().root, region)   # Once: the meshes in the region.
## if blockers.is_free(head, camera): ...
## [/codeblock]

## A mesh longer than this, in metres, is the ground or the water, which has a collider or is
## no obstacle.
const GROUND_SIZE := 60.0
## A mesh that only shows from further off than this is another one's far LOD.
const FAR_LOD := 1.0


class Solid:
	extends RefCounted
	var bounds: AABB
	var to_local: Transform3D
	var mesh: Mesh


var _space: PhysicsDirectSpaceState3D
var _left_out: Array[RID] = []
var _solids: Array[Solid] = []
## Mesh -> its TriangleMesh, for as long as this lasts.
var _triangles := {}


func _init(world: World3D, left_out: Array[CollisionObject3D]) -> void:
	_space = world.direct_space_state
	for body in left_out:
		_left_out.append(body.get_rid())


## Finds the meshes under [param root] that reach into [param region], in the world, except
## those of characters, which move, and have a collider.
func collect(root: Node, region: AABB) -> void:
	_solids.clear()
	for shown: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		if not shown.is_visible_in_tree() or shown.visibility_range_begin > FAR_LOD:
			continue
		var bounds := shown.global_transform * shown.get_aabb()
		if not bounds.intersects(region) or bounds.get_longest_axis_size() > GROUND_SIZE or _is_on_a_character(shown):
			continue
		if shown is MeshInstance3D and shown.mesh != null:
			_add(shown.mesh, shown.global_transform, region)
		elif shown is MultiMeshInstance3D and shown.multimesh != null and shown.multimesh.mesh != null:
			var copies: MultiMesh = shown.multimesh
			var count := copies.visible_instance_count if copies.visible_instance_count >= 0 else copies.instance_count
			for i in count:
				_add(copies.mesh, shown.global_transform * copies.get_instance_transform(i), region)


## Whether nothing is between [param from] and [param to].
func is_free(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = _left_out
	if not _space.intersect_ray(query).is_empty():
		return false
	for solid in _solids:
		if solid.bounds.intersects_segment(from, to) \
				and not _triangles_of(solid.mesh).intersect_segment(solid.to_local * from, solid.to_local * to).is_empty():
			return false
	return true


## Whether nothing with a collider is within [param radius] of [param at].
func has_room(at: Vector3, radius: float) -> bool:
	return _space.intersect_shape(_ball(at, radius), 1).is_empty()


## How far a ball of [param radius] gets from [param from] on its way to [param to], as a
## share of the way, before a collider stops it.
func way_free(from: Vector3, to: Vector3, radius: float) -> float:
	var query := _ball(from, radius)
	query.motion = to - from
	return _space.cast_motion(query)[0]


func _ball(at: Vector3, radius: float) -> PhysicsShapeQueryParameters3D:
	var ball := SphereShape3D.new()
	ball.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform.origin = at
	query.exclude = _left_out
	return query


func _add(mesh: Mesh, at: Transform3D, region: AABB) -> void:
	var solid := Solid.new()
	solid.bounds = at * mesh.get_aabb()
	if not solid.bounds.intersects(region) or is_zero_approx(at.basis.determinant()):
		return
	solid.mesh = mesh
	solid.to_local = at.affine_inverse()
	_solids.append(solid)


func _triangles_of(mesh: Mesh) -> TriangleMesh:
	if not _triangles.has(mesh):
		var made := mesh.generate_triangle_mesh()
		_triangles[mesh] = made if made != null else TriangleMesh.new()
	return _triangles[mesh]


func _is_on_a_character(node: Node) -> bool:
	while node != null:
		if node is CharacterBody3D:
			return true
		node = node.get_parent()
	return false
