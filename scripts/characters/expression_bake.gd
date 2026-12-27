class_name ExpressionBake
extends RefCounted
## Bakes a mesh of the base body as CharacterAppearance.bake does, but keeps the
## expression shapes on it (docs/design/player-character.md, "Faces that move";
## #285), so a baked face still moves (CharacterFace).
##
## A blend shape costs 20 bytes a vertex, moved or not, in each character's own
## baked mesh. So a shape that moves no vertex of a part is left out of it, and the
## Body is split: the skin that any expression moves becomes a mesh of its own,
## [constant FACE_MESH], beside the Body, and only that carries the shapes. The two
## share the vertices along the cut, which no expression moves, so no gap opens.

## The expression shapes' names begin with this in the meshes
## (tools/blender/build_base_body.py).
const SHAPE_PREFIX := "ex_"
## The mesh that is split, and the part of it that moves.
const BODY_MESH := "Body"
const FACE_MESH := "Face"
## The other mesh that is split so: a dryad's head.
const SPLIT: Array[StringName] = [BODY_MESH, DryadBody.FACE_MESH]
## A shape moves a vertex when it moves it further than this, in metres, or turns
## its normal by more than this.
const LEAST_MOVE := 0.00002
const LEAST_TURN := 0.02

## Mesh -> its [_Source]: worked out once, as every character bakes the same meshes.
static var _sources := {}


## What the expression shapes do to one mesh, whatever the sliders do to it.
class _Source:
	## One per kept shape: its name, the vertices it moves, how far it moves each,
	## and how it turns each one's normal.
	var names: Array[StringName] = []
	var moved: Array[PackedInt32Array] = []
	var moves: Array[PackedVector3Array] = []
	var turns: Array[PackedVector3Array] = []
	## Only for a split mesh: the face's vertices in the whole mesh, its arrays that
	## the sliders leave alone, and both parts' triangles and levels of detail.
	var kept := PackedInt32Array()
	var fixed: Array = []
	var face_indices := PackedInt32Array()
	var face_lods := {}
	var rest_indices := PackedInt32Array()
	var rest_lods := {}


## Whether [param mesh] has expression shapes.
static func has_expressions(mesh: ArrayMesh) -> bool:
	for index in mesh.get_blend_shape_count():
		if is_expression(mesh.get_blend_shape_name(index)):
			return true
	return false


static func is_expression(shape: String) -> bool:
	return shape.begins_with(SHAPE_PREFIX)


## Replaces [param part]'s mesh, which has one surface, with a copy that has its sliders
## baked in and only expression shapes left, at rest. The Body gets
## [constant FACE_MESH] beside it.
static func bake(part: MeshInstance3D) -> void:
	var source := part.mesh as ArrayMesh
	var shapes := _source(source, part.name in SPLIT)
	for index in source.get_blend_shape_count():
		if is_expression(source.get_blend_shape_name(index)):
			part.set_blend_shape_value(index, 0.0)
	var arrays := part.bake_mesh_from_current_blend_shape_mix().surface_get_arrays(0)
	arrays[Mesh.ARRAY_CUSTOM0] = CharacterWetness.places(part, source, arrays)
	part.extra_cull_margin = 0.0
	if shapes.kept.is_empty():
		part.mesh = _mesh(source, arrays, shapes, CharacterAppearance._lods(source, 0))
		# The instance keeps its weights by number: the sliders' would be the expressions'.
		for index in part.mesh.get_blend_shape_count():
			part.set_blend_shape_value(index, 0.0)
		return

	var face := MeshInstance3D.new()
	face.name = FACE_MESH
	face.skin = part.skin
	face.skeleton = part.skeleton
	face.transform = part.transform
	face.layers = part.layers
	face.cast_shadow = part.cast_shadow
	face.visible = part.visible
	face.mesh = _mesh(source, _face_arrays(arrays, shapes), shapes, shapes.face_lods)
	part.add_sibling(face)
	for parameter: StringName in [CharacterAppearance.SKIN_TINT_PARAMETER, CharacterGear.HIDDEN_ZONES_PARAMETER] \
			+ CharacterSkin.PARAMETERS:
		var value: Variant = part.get_instance_shader_parameter(parameter)
		if value != null:
			face.set_instance_shader_parameter(parameter, value)
	arrays[Mesh.ARRAY_INDEX] = shapes.rest_indices
	part.mesh = _mesh(source, arrays, null, shapes.rest_lods)


## [param source]'s one surface with [param arrays] in place of its own, and the
## expression [param shapes] (null for none) on top of them.
static func _mesh(source: ArrayMesh, arrays: Array, shapes: _Source, lods: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var targets: Array[Array] = []
	if shapes != null:
		# As the import makes them: each shape holds positions and normals, not moves.
		mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
		for shape in shapes.names.size():
			mesh.add_blend_shape(shapes.names[shape])
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL].duplicate()
			var moved := shapes.moved[shape]
			var moves := shapes.moves[shape]
			var turns := shapes.turns[shape]
			for i in moved.size():
				points[moved[i]] += moves[i]
				normals[moved[i]] = (normals[moved[i]] + turns[i]).normalized()
			var target := []
			target.resize(Mesh.ARRAY_MAX)
			target[Mesh.ARRAY_VERTEX] = points
			target[Mesh.ARRAY_NORMAL] = normals
			target[Mesh.ARRAY_TANGENT] = arrays[Mesh.ARRAY_TANGENT]
			targets.append(target)
	var flags := 0
	if arrays[Mesh.ARRAY_WEIGHTS].size() == arrays[Mesh.ARRAY_VERTEX].size() * 8:
		flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	if arrays[Mesh.ARRAY_CUSTOM0] != null:
		flags |= CharacterWetness.PLACES_FORMAT
	mesh.add_surface_from_arrays(source.surface_get_primitive_type(0), arrays, targets, lods, flags)
	mesh.surface_set_material(0, source.surface_get_material(0))
	mesh.surface_set_name(0, source.surface_get_name(0))
	mesh.resource_name = source.resource_name
	return mesh


## The face's arrays, from the whole body's [param arrays] with the sliders baked in.
static func _face_arrays(arrays: Array, shapes: _Source) -> Array:
	var face := shapes.fixed.duplicate()
	for kind: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_CUSTOM0]:
		face[kind] = _picked(arrays[kind], shapes.kept, arrays[Mesh.ARRAY_VERTEX].size())
	face[Mesh.ARRAY_INDEX] = shapes.face_indices
	return face


## The elements of the vertices [param kept] in [param values], an array of a mesh
## with [param count] vertices (one or more elements each); null for null.
static func _picked(values: Variant, kept: PackedInt32Array, count: int) -> Variant:
	if values == null or values.size() == 0:
		return null
	var each: int = values.size() / count
	var picked: Variant = values.duplicate()
	picked.resize(kept.size() * each)
	for i in kept.size():
		for j in each:
			picked[i * each + j] = values[kept[i] * each + j]
	return picked


static func _source(mesh: ArrayMesh, split: bool) -> _Source:
	if _sources.has(mesh):
		return _sources[mesh]
	var source := _Source.new()
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var targets := mesh.surface_get_blend_shape_arrays(0)
	var moving := PackedByteArray()
	moving.resize(points.size())
	for index in mesh.get_blend_shape_count():
		var name := mesh.get_blend_shape_name(index)
		if not is_expression(name):
			continue
		var shaped: PackedVector3Array = targets[index][Mesh.ARRAY_VERTEX]
		var turned: Variant = targets[index][Mesh.ARRAY_NORMAL]
		var moved := PackedInt32Array()
		var moves := PackedVector3Array()
		var turns := PackedVector3Array()
		for i in points.size():
			var move := shaped[i] - points[i]
			var turn: Vector3 = turned[i] - normals[i] if turned != null else Vector3.ZERO
			if move.length_squared() > LEAST_MOVE * LEAST_MOVE or turn.length_squared() > LEAST_TURN * LEAST_TURN:
				moved.append(i)
				moves.append(move)
				turns.append(turn)
				moving[i] = 1
		if not moved.is_empty():
			source.names.append(name)
			source.moved.append(moved)
			source.moves.append(moves)
			source.turns.append(turns)
	if split:
		_split(source, mesh, arrays, moving)
	_sources[mesh] = source
	return source


## Parts [param mesh]'s triangles, at every level of detail, into those with a vertex
## that an expression moves ([param moving], 1 for each) and the rest.
static func _split(source: _Source, mesh: ArrayMesh, arrays: Array, moving: PackedByteArray) -> void:
	var lods := CharacterAppearance._lods(mesh, 0)
	var whole := {-1.0: arrays[Mesh.ARRAY_INDEX]}
	whole.merge(lods)
	var place := PackedInt32Array()
	place.resize(moving.size())
	place.fill(-1)
	for length: float in whole:
		var indices: PackedInt32Array = whole[length]
		var face := PackedInt32Array()
		var rest := PackedInt32Array()
		for i in range(0, indices.size(), 3):
			var corners := indices.slice(i, i + 3)
			if moving[corners[0]] + moving[corners[1]] + moving[corners[2]] == 0:
				rest.append_array(corners)
				continue
			for vertex in corners:
				if place[vertex] < 0:
					place[vertex] = source.kept.size()
					source.kept.append(vertex)
				face.append(place[vertex])
		if length < 0.0:
			source.face_indices = face
			source.rest_indices = rest
			continue
		if not face.is_empty():
			source.face_lods[length] = face
		if not rest.is_empty():
			source.rest_lods[length] = rest
	source.fixed.resize(Mesh.ARRAY_MAX)
	for kind in Mesh.ARRAY_MAX:
		if not kind in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_INDEX]:
			source.fixed[kind] = _picked(arrays[kind], source.kept, moving.size())
	# The shapes' vertices, as the face numbers them.
	for shape in source.moved.size():
		var moved := source.moved[shape]
		for i in moved.size():
			moved[i] = place[moved[i]]
		source.moved[shape] = moved
