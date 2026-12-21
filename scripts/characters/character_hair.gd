class_name CharacterHair
extends RefCounted
## Puts a hairstyle and a beard (HairStyle) on a base-body character
## (docs/DESIGN.md, "Hair and beards"), in the character's hair colour.
##
## [codeblock]
## CharacterHair.wear(model, HairStyle.find("hair_low_ponytail"))
## CharacterHair.set_color(model, Color("#8c8782"))
## CharacterHair.take_off(model, "beard")
## [/codeblock]
##
## CharacterAppearance.apply puts on the appearance's hair and beard and
## sets their colour, so most code never calls this directly.
##
## - A [b]rigid[/b] hairstyle (none in assets/hair/ since #221) goes on the head bone (a
##   BoneAttachment3D named [constant HAIR_NODE]), placed like a rigid head
##   piece (CharacterGear.head_transform): it follows the head joint, the
##   head-size bone scale and the way the body shapes grow or shrink the
##   cranium.
## - A [b]soft[/b] style (a beard, a procedural hairstyle) goes on the
##   skeleton with the body's skin (a MeshInstance3D named
##   [constant HAIR_NODE] or [constant BEARD_NODE]), so it bends with the
##   body: long hair is rigid on the head and follows the neck, shoulders and
##   chest below the chin. Its blend shapes take the weights
##   CharacterAppearance applies to the body, so it follows the sliders, and
##   CharacterAppearance.bake bakes it with the body. A beard takes the
##   body's fitted skin (CharacterAppearance moves the joints with the shapes
##   and redoes the bind poses, so a mesh does not move twice), and its
##   shapes carry the whole move. A style that rides the joints
##   (HairStyle.rides_joints: the procedural ones, #215) keeps the unshaped
##   body's skin instead ([constant CharacterAppearance.META_RIDES_JOINTS]),
##   so the moved joints carry it, and its shapes hold only the rest. A
##   style with levels of detail is a Node3D of that name holding one such
##   mesh per level ([constant LOD_NODES]), each drawn over its stretch of
##   distance from the camera (HairStyle.lod_range).
##
## A head piece that hides the hair (a cap, a helmet) hides the hairstyle;
## one that hides the face (a full helm) hides the beard too
## (CharacterGear). The colour is a per-instance shader parameter, kept on
## the skeleton, so a style put on later takes it.

const KINDS := HairStyle.KINDS
## The node each kind is put under the skeleton as. CharacterGear hides the
## nodes whose names begin with "Hair" when a head piece hides the hair.
const HAIR_NODE := "Hair"
const BEARD_NODE := "Beard"
const NODES := {"hair": HAIR_NODE, "beard": BEARD_NODE}
## The meshes of a style's levels of detail under its node, the finest
## first. A rigid hairstyle's one mesh is the first too.
const LOD_NODES: Array[String] = ["Piece", "Lod1", "Lod2"]
const COLOR_PARAMETER := &"hair_color"
## Meta on a style's node: its HairStyle. On the skeleton: the hair colour.
const META_STYLE := &"hair_style"
const META_COLOR := &"hair_color"


## Puts [param style] on [param model] (a base-body instance), in place of
## whatever style of its kind it had. Returns false (with an error) if the
## model has no skeleton, or the style no mesh or a skin that does not
## follow the body's.
static func wear(model: Node, style: HairStyle) -> bool:
	var skeleton := CharacterAppearance._skeleton(model)
	if skeleton == null or style == null:
		push_error("CharacterHair: nothing to wear, or %s has no Skeleton3D" % model)
		return false
	var mesh := style.get_mesh()
	if mesh == null:
		return false
	take_off(model, style.kind)
	var holder: Node3D
	var meshes: Array[MeshInstance3D] = []
	if style.fit == "soft":
		var body := skeleton.find_child(CharacterGear.ZONE_MESHES[0], true, false) as MeshInstance3D
		if body == null or not CharacterGear._same_binds(body.skin, style.get_skin()):
			push_error("CharacterHair: %s's skin does not follow %s's" % [style.id, model.name])
			return false
		var weights := CharacterAppearance.applied_weights(model)
		var skin := CharacterAppearance.original_skin(model) if style.rides_joints else body.skin
		if style.lod_count() == 1:
			holder = _soft_mesh(mesh, skin, style.rides_joints, weights, NodePath(".."))
			meshes.append(holder)
		else:
			holder = Node3D.new()
			for lod in style.lod_count():
				var level := _soft_mesh(style.get_lod_mesh(lod), skin, style.rides_joints, weights, NodePath("../.."))
				var span := style.lod_range(lod)
				level.name = LOD_NODES[lod]
				level.visibility_range_begin = span.x
				level.visibility_range_begin_margin = HairStyle.LOD_MARGIN if span.x > 0.0 else 0.0
				level.visibility_range_end = span.y
				level.visibility_range_end_margin = HairStyle.LOD_MARGIN if span.y > 0.0 else 0.0
				holder.add_child(level)
				meshes.append(level)
	else:
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.mesh = mesh
		mesh_instance.name = LOD_NODES[0]
		holder = BoneAttachment3D.new()
		(holder as BoneAttachment3D).bone_name = style.bone
		holder.add_child(mesh_instance)
		meshes.append(mesh_instance)
	holder.name = NODES[style.kind]
	holder.set_meta(META_STYLE, style)
	skeleton.add_child(holder)
	for mesh_instance in meshes:
		if style.fit == "soft" and CharacterAppearance.is_baked(model):
			CharacterAppearance.bake_mesh(mesh_instance)
		mesh_instance.set_instance_shader_parameter(COLOR_PARAMETER, get_color(model))
	refit(model)
	CharacterGear.update_hidden(model)
	return true


## A MeshInstance3D of [param mesh] (a soft style's) with [param skin], on
## the skeleton at [param skeleton_path] from it, its blend shapes at
## [param weights]. When it [param rides_joints], CharacterAppearance leaves
## its skin as it is when it fits the skeleton.
static func _soft_mesh(mesh: Mesh, skin: Skin, rides_joints: bool, weights: Dictionary,
		skeleton_path: NodePath) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = mesh
	mesh_instance.skin = skin
	if rides_joints:
		mesh_instance.set_meta(CharacterAppearance.META_RIDES_JOINTS, true)
	# A new MeshInstance3D names no skeleton, and without one it draws
	# unskinned, in the rest pose.
	mesh_instance.skeleton = skeleton_path
	for shape: String in weights:
		var index := mesh_instance.find_blend_shape_by_name(shape)
		if index >= 0:
			mesh_instance.set_blend_shape_value(index, weights[shape])
	mesh_instance.extra_cull_margin = CharacterAppearance.cull_margin(mesh, weights)
	return mesh_instance


## Takes [param model]'s style of [param kind] ("hair" or "beard") off, if
## any.
static func take_off(model: Node, kind: String) -> void:
	var node := style_node(model, kind)
	if node == null:
		return
	node.get_parent().remove_child(node)
	node.free()


## Puts on [param hair_id] and [param beard_id] ("" for none), each only
## if it is not what [param model] already wears, and colours them
## [param color]. Returns false (with an error) if a style is unknown or
## cannot be worn; the other is still put on.
static func dress(model: Node, hair_id: String, beard_id: String, color: Color) -> bool:
	var ok := true
	var skeleton := CharacterAppearance._skeleton(model)
	if skeleton != null:
		skeleton.set_meta(META_COLOR, color)
	for kind: String in KINDS:
		var wanted := hair_id if kind == "hair" else beard_id
		var current := worn(model).get(kind) as HairStyle
		if current != null and current.id == wanted:
			continue
		if wanted == "":
			take_off(model, kind)
			continue
		var style := HairStyle.find(wanted)
		if style == null or style.kind != kind:
			push_error("CharacterHair: \"%s\" is no %s" % [wanted, "hairstyle" if kind == "hair" else "beard"])
			take_off(model, kind)
			ok = false
		elif not wear(model, style):
			ok = false
	set_color(model, color)
	return ok


## Kind ("hair", "beard") -> the HairStyle [param model] wears.
static func worn(model: Node) -> Dictionary:
	var result := {}
	for kind: String in KINDS:
		var node := style_node(model, kind)
		if node != null:
			result[kind] = node.get_meta(META_STYLE)
	return result


## The node of [param model]'s style of [param kind]: a BoneAttachment3D
## for a rigid hairstyle, a MeshInstance3D for a soft style without levels of
## detail, a Node3D holding them for one with; or null.
static func style_node(model: Node, kind: String) -> Node3D:
	var skeleton := CharacterAppearance._skeleton(model)
	if skeleton == null or not NODES.has(kind):
		return null
	return skeleton.get_node_or_null(NODES[kind]) as Node3D


## The MeshInstance3D of [param model]'s style of [param kind] (its finest
## level of detail), or null.
static func style_mesh(model: Node, kind: String) -> MeshInstance3D:
	var meshes := style_meshes(model, kind)
	return meshes[0] if not meshes.is_empty() else null


## Every MeshInstance3D of [param model]'s style of [param kind], the finest
## level of detail first.
static func style_meshes(model: Node, kind: String) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	var node := style_node(model, kind)
	if node is MeshInstance3D:
		meshes.append(node)
	elif node != null:
		for child_name in LOD_NODES:
			var level := node.get_node_or_null(child_name) as MeshInstance3D
			if level != null:
				meshes.append(level)
	return meshes


## Colours [param model]'s hair and beard [param color], now and when a
## style is put on later.
static func set_color(model: Node, color: Color) -> void:
	var skeleton := CharacterAppearance._skeleton(model)
	if skeleton == null:
		return
	skeleton.set_meta(META_COLOR, color)
	for kind: String in KINDS:
		for mesh_instance in style_meshes(model, kind):
			mesh_instance.set_instance_shader_parameter(COLOR_PARAMETER, color)


## [param model]'s hair colour: what [method set_color] (or
## CharacterAppearance.apply) last set, or the default.
static func get_color(model: Node) -> Color:
	var skeleton := CharacterAppearance._skeleton(model)
	var fallback := Color.html(CharacterAppearance.DEFAULT_HAIR_COLOR)
	return skeleton.get_meta(META_COLOR, fallback) if skeleton != null else fallback


## Places [param model]'s hairstyle again for its current look
## (CharacterAppearance.apply calls it): a rigid one by the head fit, as a
## head piece. A soft one follows the body by its skin and shapes.
static func refit(model: Node) -> void:
	var node := style_node(model, "hair")
	var mesh_instance := style_mesh(model, "hair")
	if node is BoneAttachment3D and mesh_instance != null:
		mesh_instance.transform = CharacterGear.head_transform(model, CharacterAppearance.applied_weights(model))
