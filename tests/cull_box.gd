class_name CullBox
extends RefCounted
## The box the renderer culls a skinned part by, and whether the part stays
## in it, for the cull tests (#53). The renderer bounds a skinned mesh by its
## bones: per bone, the box round the vertices the bone moves, as the mesh
## holds them (unshaped for a live mesh, shaped for a baked one), carried by
## the bone's pose and bind pose; the boxes are merged and grown by the
## instance's extra_cull_margin. Blend shapes do not move those boxes.


## The box the renderer culls [param mesh_instance] (skinned on
## [param skeleton]) by, in the skeleton's space.
static func of(mesh_instance: MeshInstance3D, skeleton: Skeleton3D) -> AABB:
	var arrays := mesh_instance.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / vertices.size()
	var skin := mesh_instance.skin
	var bounds := {}
	for i in vertices.size():
		for k in per:
			if weights[i * per + k] > 0.0:
				var bind := bones[i * per + k]
				bounds[bind] = AABB(vertices[i], Vector3.ZERO) if not bounds.has(bind) \
						else (bounds[bind] as AABB).expand(vertices[i])
	var box := AABB()
	var first := true
	for bind: int in bounds:
		var bone := skin.get_bind_bone(bind)
		if bone < 0:
			bone = skeleton.find_bone(skin.get_bind_name(bind))
		var placed: AABB = skeleton.get_bone_global_pose(bone) * skin.get_bind_pose(bind) * bounds[bind]
		box = placed if first else box.merge(placed)
		first = false
	return box.grow(mesh_instance.extra_cull_margin)


## How far, in metres, [param mesh_instance]'s furthest vertex, skinned on
## the CPU for its current shape and pose (GearClipping.posed), lies
## outside its cull box: 0 when every vertex is inside.
static func overshoot(mesh_instance: MeshInstance3D, skeleton: Skeleton3D) -> float:
	var box := of(mesh_instance, skeleton)
	var worst := 0.0
	for point: Vector3 in GearClipping.posed(mesh_instance, skeleton).positions:
		worst = maxf(worst, point.distance_to(point.clamp(box.position, box.end)))
	return worst
