class_name CharacterHair
extends RefCounted
## Puts a hairstyle and a beard (HairStyle) on a base-body character
## (docs/DESIGN.md, "Hair and beards"), in the character's hair colour.
##
## [codeblock]
## CharacterHair.wear(model, HairStyle.find("hair_low_ponytail_3"))
## CharacterHair.set_color(model, Color("#8c8782"))
## CharacterHair.take_off(model, "beard")
## [/codeblock]
##
## CharacterAppearance.apply puts on the appearance's hair and beard and
## sets their colour, so most code never calls this directly.
##
## - A [b]hairstyle[/b] goes on the head bone (a BoneAttachment3D named
##   [constant HAIR_NODE]), placed like a rigid head piece
##   (CharacterGear.head_transform): it follows the head joint, the
##   head-size bone scale and the way the body shapes grow or shrink the
##   cranium.
## - A [b]beard[/b] goes on the skeleton with the body's skin (a
##   MeshInstance3D named [constant BEARD_NODE]), so it bends with the
##   body; its blend shapes take the weights CharacterAppearance applies to
##   the body, so it follows the jaw, chin and mouth sliders, and
##   CharacterAppearance.bake bakes it with the body.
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
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = mesh
	var holder: Node3D = mesh_instance
	if style.fit == "soft":
		var body := skeleton.find_child(CharacterGear.ZONE_MESHES[0], true, false) as MeshInstance3D
		if body == null or not CharacterGear._same_binds(body.skin, style.get_skin()):
			push_error("CharacterHair: %s's skin does not follow %s's" % [style.id, model.name])
			mesh_instance.free()
			return false
		mesh_instance.skin = body.skin
		# A new MeshInstance3D names no skeleton, and without one it draws
		# unskinned, in the rest pose.
		mesh_instance.skeleton = NodePath("..")
		var weights := CharacterAppearance.applied_weights(model)
		for shape: String in weights:
			var index := mesh_instance.find_blend_shape_by_name(shape)
			if index >= 0:
				mesh_instance.set_blend_shape_value(index, weights[shape])
		mesh_instance.extra_cull_margin = CharacterAppearance.cull_margin(mesh, weights)
	else:
		var attachment := BoneAttachment3D.new()
		attachment.bone_name = style.bone
		mesh_instance.name = "Piece"
		attachment.add_child(mesh_instance)
		holder = attachment
	holder.name = NODES[style.kind]
	holder.set_meta(META_STYLE, style)
	skeleton.add_child(holder)
	if style.fit == "soft" and CharacterAppearance.is_baked(model):
		CharacterAppearance.bake_mesh(mesh_instance)
	mesh_instance.set_instance_shader_parameter(COLOR_PARAMETER, get_color(model))
	refit(model)
	CharacterGear.update_hidden(model)
	return true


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


## The node of [param model]'s style of [param kind] (a BoneAttachment3D
## for a hairstyle, a MeshInstance3D for a beard), or null.
static func style_node(model: Node, kind: String) -> Node3D:
	var skeleton := CharacterAppearance._skeleton(model)
	if skeleton == null or not NODES.has(kind):
		return null
	return skeleton.get_node_or_null(NODES[kind]) as Node3D


## The MeshInstance3D of [param model]'s style of [param kind], or null.
static func style_mesh(model: Node, kind: String) -> MeshInstance3D:
	var node := style_node(model, kind)
	if node == null or node is MeshInstance3D:
		return node as MeshInstance3D
	return node.get_node_or_null("Piece") as MeshInstance3D


## Colours [param model]'s hair and beard [param color], now and when a
## style is put on later.
static func set_color(model: Node, color: Color) -> void:
	var skeleton := CharacterAppearance._skeleton(model)
	if skeleton == null:
		return
	skeleton.set_meta(META_COLOR, color)
	for kind: String in KINDS:
		var mesh_instance := style_mesh(model, kind)
		if mesh_instance != null:
			mesh_instance.set_instance_shader_parameter(COLOR_PARAMETER, color)


## [param model]'s hair colour: what [method set_color] (or
## CharacterAppearance.apply) last set, or the default.
static func get_color(model: Node) -> Color:
	var skeleton := CharacterAppearance._skeleton(model)
	var fallback := Color.html(CharacterAppearance.DEFAULT_HAIR_COLOR)
	return skeleton.get_meta(META_COLOR, fallback) if skeleton != null else fallback


## Places [param model]'s hairstyle again for its current look
## (CharacterAppearance.apply calls it): by the head fit, as a head piece.
static func refit(model: Node) -> void:
	var mesh_instance := style_mesh(model, "hair")
	if mesh_instance != null:
		mesh_instance.transform = CharacterGear.head_transform(model, CharacterAppearance.applied_weights(model))
