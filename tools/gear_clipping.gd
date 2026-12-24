class_name GearClipping
extends RefCounted
## Finds where a character's body shows through its gear (docs/design/gear.md),
## for the gear tests and tools/check_asset.gd. The body and the piece are skinned on the CPU in the
## skeleton's current pose. From every body vertex the gear does not hide
## (outside its hidden zones), a short ray goes out along the vertex normal and
## another goes in against it, both cast against the posed piece. The body shows
## through where the inward ray meets the piece's outer surface, and the outward
## ray does not meet the piece's inner surface first. That is, the piece passes
## under the body's skin.
##
## Other cases do not count:
##
## - A vertex whose outward ray meets the piece's inner surface is covered.
## - A vertex whose outward ray meets the outer surface first lies inside
##   the piece's thickness. It is still covered.
## - A vertex with no hit either way is not under the piece (for example an
##   arm below a sleeve, or a thigh that swung out from under a hem).
##
## [method weapon_through] does the same for a held weapon: where its edges
## cross the posed body.
##
## The rays are segments cast at a [method surface] with [method cross],
## which other tests use too.

## How much the faces and the segments are scaled up before they are tested
## against each other (#210). Godot's segment-triangle test (Geometry3D,
## TriangleMesh and the physics server's trimeshes alike) takes a segment for
## parallel to a triangle when e1 . (segment x e2), which grows with the
## segment's length times two of the triangle's edges, is within an absolute
## epsilon (1e-5) of zero. At their own size, a 4 cm segment met about one
## in five of the base body's 5 mm triangles, and a 1 cm one hardly any.
## Scaled up by 100, the product is a million times bigger.
const SCALE := 100.0
## How far the rays look (metres).
const OUTWARD := 0.04
const INWARD := 0.025
## Body vertices further than this from the piece's bounds are skipped.
const MARGIN := 0.05

## For each vertex the last [method find] returned: its zone, and how far
## under the skin the piece's outer surface lies (metres).
static var last_zones := PackedStringArray()
static var last_depths := PackedFloat32Array()
## For the last [method weapon_through]: the weapon's axis from its grip to
## its tip, the height of its lowest point and where the fist holds it
## (the skeleton's space).
static var last_weapon_axis := Vector3.ZERO
static var last_weapon_low := 0.0
static var last_weapon_grip := Vector3.ZERO


## The body vertices of [param model] (a base-body instance wearing the
## piece in [param slot]) that show through the piece, as skeleton-space
## positions, in the skeleton's current pose.
static func find(model: Node, slot: String) -> PackedVector3Array:
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var piece := CharacterGear.piece_mesh(model, slot)
	var body: MeshInstance3D = skeleton.find_child("Body", true, false)
	var shown := _shown_mask(model)
	var gear := posed(piece, skeleton)
	var bounds := AABB(gear.positions[0], Vector3.ZERO)
	for point in gear.positions:
		bounds = bounds.expand(point)
	bounds = bounds.grow(MARGIN)

	# Each face's normal from its winding (the vertex normals bend round the
	# piece's rims), turned to agree with the vertex normals on the whole.
	var faces := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices: PackedInt32Array = gear.indices
	var agreement := 0.0
	for i in range(0, indices.size(), 3):
		var a: Vector3 = gear.positions[indices[i]]
		var b: Vector3 = gear.positions[indices[i + 1]]
		var c: Vector3 = gear.positions[indices[i + 2]]
		faces.append_array([a, b, c])
		var normal := (b - a).cross(c - a).normalized()
		normals.append(normal)
		agreement += normal.dot(gear.normals[indices[i]] + gear.normals[indices[i + 1]] + gear.normals[indices[i + 2]])
	if agreement < 0.0:
		for i in normals.size():
			normals[i] = -normals[i]
	var shape := surface(faces)

	var skin := posed(body, skeleton)
	var colors: PackedColorArray = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	last_zones.clear()
	last_depths.clear()
	var through := PackedVector3Array()
	for i in skin.positions.size():
		var point: Vector3 = skin.positions[i]
		if not shown[i] or not bounds.has_point(point):
			continue
		var normal: Vector3 = skin.normals[i]
		if not _cast(shape, point + normal * 0.0005, normal, OUTWARD).is_empty():
			continue
		var into := _cast(shape, point - normal * 0.0005, -normal, INWARD)
		if not into.is_empty() and normals[into.face_index].dot(normal) > 0.0:
			through.append(point)
			last_zones.append(GearPiece.zone_names()[int(floor(colors[i].a * 16.0))])
			last_depths.append(point.distance_to(into.position))
	return through


## [param mesh_instance]'s first surface, with its blend shapes, skinned on
## the CPU in [param skeleton]'s current pose, in the skeleton's space:
## {"positions", "normals", "indices"}.
static func posed(mesh_instance: MeshInstance3D, skeleton: Skeleton3D) -> Dictionary:
	var mesh := mesh_instance.mesh
	if mesh is ArrayMesh and mesh.get_blend_shape_count() > 0:
		# A live, unbaked model: its current blend-shape mix.
		mesh = mesh_instance.bake_mesh_from_current_blend_shape_mix()
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var vertex_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	positions.resize(vertices.size())
	normals.resize(vertices.size())
	var skin := mesh_instance.skin
	if skin == null:
		# A rigid piece: placed by the bone its BoneAttachment3D follows, in
		# the skeleton's current pose (the attachment's own transform may
		# not have caught up with it yet).
		var placed := mesh_instance.transform
		var node := mesh_instance.get_parent()
		while node != null and not node is BoneAttachment3D:
			placed = node.transform * placed
			node = node.get_parent()
		if node == null:
			placed = skeleton.global_transform.affine_inverse() * mesh_instance.global_transform
		else:
			placed = skeleton.get_bone_global_pose(skeleton.find_bone(node.bone_name)) * placed
		for i in vertices.size():
			positions[i] = placed * vertices[i]
			normals[i] = (placed.basis * vertex_normals[i]).normalized()
		return {"positions": positions, "normals": normals, "indices": arrays[Mesh.ARRAY_INDEX]}
	var transforms: Array[Transform3D] = []
	for bind in skin.get_bind_count():
		var bone := skin.get_bind_bone(bind)
		if bone < 0:
			bone = skeleton.find_bone(skin.get_bind_name(bind))
		transforms.append(skeleton.get_bone_global_pose(bone) * skin.get_bind_pose(bind))
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / vertices.size()
	for i in vertices.size():
		var point := Vector3.ZERO
		var normal := Vector3.ZERO
		for k in per:
			var weight := weights[i * per + k]
			if weight > 0.0:
				var transform := transforms[bones[i * per + k]]
				point += transform * vertices[i] * weight
				normal += transform.basis * vertex_normals[i] * weight
		positions[i] = point
		normals[i] = normal.normalized()
	return {"positions": positions, "normals": normals, "indices": arrays[Mesh.ARRAY_INDEX]}


## The posed skin of [param skeleton]'s character: its Body, and of a baked one the
## Face beside it, which has the triangles that the expressions move (ExpressionBake).
## As [method posed], and "colors", the vertices' colours.
static func posed_skin(skeleton: Skeleton3D) -> Dictionary:
	var whole := {"positions": PackedVector3Array(), "normals": PackedVector3Array(), "indices": PackedInt32Array(),
			"colors": PackedColorArray()}
	for part: String in [ExpressionBake.BODY_MESH, ExpressionBake.FACE_MESH]:
		var mesh := skeleton.find_child(part, true, false) as MeshInstance3D
		if mesh == null:
			continue
		var skin := posed(mesh, skeleton)
		var first: int = whole.positions.size()
		whole.positions.append_array(skin.positions)
		whole.normals.append_array(skin.normals)
		whole.colors.append_array(mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR])
		for index: int in skin.indices:
			whole.indices.append(first + index)
	return whole


## Per Body vertex: whether it lies outside the zones the gear hides.
static func _shown_mask(model: Node) -> PackedByteArray:
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var body: MeshInstance3D = skeleton.find_child("Body", true, false)
	var colors: PackedColorArray = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var hidden := CharacterGear.zone_mask(CharacterGear.hidden_zones(model))
	var shown := PackedByteArray()
	shown.resize(colors.size())
	for i in colors.size():
		var zone := int(floor(colors[i].a * 16.0))
		shown[i] = 0 if zone < 16 and (hidden >> zone) & 1 else 1
	return shown


## [param faces] (three corners each, in metres) as a surface for
## [method cross]: scaled up by [constant SCALE].
static func surface(faces: PackedVector3Array) -> TriangleMesh:
	var scaled := PackedVector3Array()
	scaled.resize(faces.size())
	for i in faces.size():
		scaled[i] = faces[i] * SCALE
	var mesh := TriangleMesh.new()
	mesh.create_from_faces(scaled)
	return mesh


## Where the segment from [param from] to [param to] (metres) first crosses
## one of [param mesh]'s faces, from either side: {"position" (metres),
## "face_index" (the face's place in the faces [method surface] was made
## from)}, or {} if it crosses none.
static func cross(mesh: TriangleMesh, from: Vector3, to: Vector3) -> Dictionary:
	var hit := mesh.intersect_segment(from * SCALE, to * SCALE)
	if hit.is_empty():
		return {}
	return {"position": hit.position / SCALE, "face_index": hit.face_index}


## The piece's first face a ray from [param from] along [param direction]
## meets within [param length], as [method cross] reports it, or {}.
static func _cast(mesh: TriangleMesh, from: Vector3, direction: Vector3, length: float) -> Dictionary:
	return cross(mesh, from, from + direction * length)


## Where the weapon [param model] holds passes through its body, in the
## pose the skeleton is next drawn in: it awaits the skeleton's update, so
## the hand's WeaponHold is in the pose (await it; seek a paused clip
## before it, not from inside the update). Every edge of the weapon's mesh
## is cast against the posed body's faces outside [param skip_zones]. Returns zone -> how many edges cross it. The
## weapon's axis (grip to tip), its lowest point and its grip, in the
## skeleton's space, are left in last_weapon_axis, last_weapon_low and
## last_weapon_grip.
static func weapon_through(model: Node, skip_zones: PackedStringArray) -> Dictionary:
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var weapon := CharacterGear.piece_mesh(model, "weapon")
	await skeleton.skeleton_updated
	var skin := posed_skin(skeleton)
	var gear := posed(weapon, skeleton)
	var grip := weapon.get_parent() as Node3D
	var hand := skeleton.get_bone_global_pose(skeleton.find_bone(CharacterGear.HAND_BONE))
	last_weapon_axis = (hand.basis * grip.transform.basis * weapon.transform.basis.y).normalized()
	last_weapon_grip = hand * grip.transform.origin
	last_weapon_low = INF
	for point: Vector3 in gear.positions:
		last_weapon_low = minf(last_weapon_low, point.y)
	var colors: PackedColorArray = skin.colors
	var names := GearPiece.zone_names()
	var faces := PackedVector3Array()
	var face_zones := PackedStringArray()
	var indices: PackedInt32Array = skin.indices
	for i in range(0, indices.size(), 3):
		var zone := names[mini(int(floor(colors[indices[i]].a * 16.0)), names.size() - 1)]
		if zone in skip_zones:
			continue
		faces.append_array([skin.positions[indices[i]], skin.positions[indices[i + 1]], skin.positions[indices[i + 2]]])
		face_zones.append(zone)
	var shape := surface(faces)
	var hits := {}
	var edges: PackedInt32Array = gear.indices
	for i in range(0, edges.size(), 3):
		for k in 3:
			var from: Vector3 = gear.positions[edges[i + k]]
			var to: Vector3 = gear.positions[edges[i + (k + 1) % 3]]
			var hit := cross(shape, from, to)
			if not hit.is_empty():
				var zone := face_zones[hit.face_index]
				hits[zone] = hits.get(zone, 0) + 1
	return hits
