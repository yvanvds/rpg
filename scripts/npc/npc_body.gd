class_name NpcBody
extends RefCounted
## Builds an NPC's model (docs/design/npcs.md, "NPCs in the village"), for Npc
## and for the portraits (tools/render_npc_portraits.gd).
##
## [codeblock]
## var model := NpcBody.build(sheet, equipment, $Visual)
## [/codeblock]
##
## An NPC whose sheet has a "body" (data/npcs/, WorldData) is on the
## player's base-body system: a fresh base body
## (CharacterAnimations.BASE_BODY_SCENE) wearing the gear of its equipment
## (CharacterGear, in each item's colours), shaped to the body's
## CharacterAppearance and baked with its gear (CharacterAppearance.bake). It always
## has underwear on: the plain set where its equipment has none, the top only if it has a bust ([method wears_top]).
## A dryad (a "grown" race, DryadBody) wears nothing: no gear and no underwear (#385).
## An NPC without one (or whose body cannot be read) gets the KayKit
## Adventurers stand-in its "model" names, with the weapons and shields the
## model comes holding hidden. A base-body NPC carries a weapon only when
## its equipment fills the weapon slot (#69).

## Where the NPC "model" names point (the KayKit Adventurers bodies).
const MODEL_DIR := "res://assets/kaykit_adventurers"
## The model used when the sheet names none.
const DEFAULT_MODEL := "Knight"
## The name of the built model, under its parent.
const MODEL_NAME := "Model"
## From this age on an NPC, of whatever race, is an adult.
const ADULT_AGE := 18


## Whether [param sheet] puts its NPC on the base body: it has a "body".
static func has_body(sheet: Dictionary) -> bool:
	return sheet.get("body") is Dictionary


## How the NPC of [param sheet] looks on the base body: its "body" as a
## CharacterAppearance (the "equipment" key aside), or null when it has no
## body or the body cannot be read (with an error).
static func appearance(sheet: Dictionary) -> CharacterAppearance:
	if not has_body(sheet):
		return null
	return CharacterAppearance.from_dict(sheet.body)


## Whether the NPC of [param sheet] has a top on where its sheet names none: when its body, shaped to [param looks]
## (its [method appearance]), has a bust (CharacterBust), and always when it is not an adult or cannot be read (#373).
static func wears_top(sheet: Dictionary, looks: CharacterAppearance) -> bool:
	return looks == null or float(sheet.get("age", 0)) < ADULT_AGE or CharacterBust.has_bust(looks)


## The equipment of [param sheet]'s body, its items from [param world]: only
## underwear when it has none. Nothing at all for a dryad.
static func equipment(sheet: Dictionary, world: Object) -> Equipment:
	var looks := appearance(sheet)
	if looks != null and looks.is_grown():
		return Equipment.new(world)
	var slots: Variant = sheet.body.get("equipment", {}) if has_body(sheet) else {}
	return Equipment.from_entries(world, slots if slots is Dictionary else {}, wears_top(sheet, looks))


## The KayKit model file of [param sheet]'s "model" (or the default).
static func kaykit_path(sheet: Dictionary) -> String:
	var path := "%s/%s.glb" % [MODEL_DIR, str(sheet.get("model", DEFAULT_MODEL))]
	if not ResourceLoader.exists(path):
		push_error("NpcBody: no model %s" % path)
		path = "%s/%s.glb" % [MODEL_DIR, DEFAULT_MODEL]
	return path


## Builds the model of [param sheet]'s NPC as a child of [param parent],
## named [constant MODEL_NAME], and returns it: the base body shaped to its
## appearance and wearing [param worn] (null: underwear alone), baked; or, without
## a body, the KayKit model.
static func build(sheet: Dictionary, worn: Equipment, parent: Node) -> Node3D:
	var looks := appearance(sheet)
	if looks != null:
		var model: Node3D = load(CharacterAnimations.BASE_BODY_SCENE).instantiate()
		model.name = MODEL_NAME
		parent.add_child(model)
		if not looks.is_grown():
			if worn != null:
				_wear(model, worn)
			CharacterGear.wear_underwear(model, wears_top(sheet, looks))
		if looks.bake(model):
			return model
		model.free()
	var kaykit: Node3D = load(kaykit_path(sheet)).instantiate()
	kaykit.name = MODEL_NAME
	parent.add_child(kaykit)
	# The models come holding every weapon and shield of their class.
	for slot in kaykit.find_children("handslot*", "", true, false):
		for item in slot.get_children():
			if item is Node3D:
				item.visible = false
	return kaykit


## Whether [param model] is a base body (rather than a KayKit model).
static func is_base_body(model: Node) -> bool:
	return model != null and model.scene_file_path == CharacterAnimations.BASE_BODY_SCENE


## How high the top of [param model] (a baked base body) stands, in metres
## above its feet: the top of its body mesh, or of its head piece or
## hairstyle (CharacterHair). What is held does not count: a weapon is measured
## in the rest pose, where the hand may hold it high, but it is carried
## pointing down. Nor does what is hidden (hair under a cap). The body and the hair are
## measured where the head joint carries them (CharacterAppearance.on_head). The pieces on
## a bone are moved to it first: a BoneAttachment3D only follows its bone
## once the skeleton updates, a frame after the model is built.
static func top(model: Node3D) -> float:
	var height := 0.0
	var held := CharacterGear.HOLDS.keys().map(func(slot: String) -> Node3D: return CharacterGear.piece_node(model, slot))
	for attachment: BoneAttachment3D in model.find_children("*", "BoneAttachment3D", true, false):
		attachment.on_skeleton_update()
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if held.any(func(node: Node3D) -> bool: return node != null and node.is_ancestor_of(mesh)) or not mesh.is_visible_in_tree():
			continue
		var to_model := model.global_transform.affine_inverse() * mesh.global_transform
		if mesh.skin != null:
			# What is highest is on the head, which carries it (and is larger on some, #384).
			to_model *= CharacterAppearance.on_head(model, mesh.get_meta(CharacterAppearance.META_RIDES_JOINTS, false))
		var box := to_model * mesh.get_aabb()
		height = maxf(height, box.end.y)
	return height


## Puts each item of [param worn] on [param model], as its gear piece in
## the item's colours.
static func _wear(model: Node3D, worn: Equipment) -> void:
	for slot in Equipment.SLOTS:
		var item := worn.get_item(slot)
		var piece := ItemVisuals.gear_piece(item, worn.world) if item != null else null
		if piece != null:
			CharacterGear.wear(model, piece, piece.tints_from(item.gear_tints()))
