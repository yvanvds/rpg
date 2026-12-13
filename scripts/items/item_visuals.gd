class_name ItemVisuals
extends RefCounted
## How an Item looks: its stock model and icon, tinted with its colour
## (docs/DESIGN.md, "Items").
##
## A material is drawn with its own model and icon (data/items/materials.json);
## an item with its base type's (data/items/base_types.json). Item models
## have surfaces whose material is named "tint" (white), which the tint
## replaces; a model without any (the Kenney hammer and pickaxe) is tinted
## all over, by multiplying. An icon comes with a tint mask (white where the
## tint goes), and is tinted in a shader (scenes/items/item_icon.gdshader).
##
## An item of a worn base type (one with a "slot" and a "gear" piece,
## docs/DESIGN.md, "Gear") is drawn as its gear piece (GearPiece), in up to
## three tints (Item.gear_tints; the piece's own colours fill the rest). Its
## icon's mask has the three channels in R, G and B.

const ICON_SHADER := preload("res://scenes/items/item_icon.gdshader")
## The material name of the tinted surfaces of an item model.
const TINT_MATERIAL := "tint"
## Drawn for an item whose base type is unknown.
const FALLBACK_BASE_TYPE := "trinket"


## The material's or base type's data an item is drawn from ({} when
## neither is known).
static func visual_data(item: Item, world: Object) -> Dictionary:
	var data: Dictionary = {}
	if item.kind == Item.KIND_MATERIAL:
		data = world.get_material(item.id)
	else:
		data = world.get_base_type(item.base_type)
	if data.is_empty():
		data = world.get_base_type(FALLBACK_BASE_TYPE)
	return data


## The gear piece an item of a worn base type is drawn and worn as, or null.
static func gear_piece(item: Item, world: Object) -> GearPiece:
	if item == null or item.kind != Item.KIND_ITEM:
		return null
	var gear := str(world.get_base_type(item.base_type).get("gear", ""))
	return GearPiece.find(gear) if gear != "" else null


## The slot an item is worn in ("chest", "head" or "weapon"), or "" when it
## is not worn.
static func slot_of(item: Item, world: Object) -> String:
	if item == null or item.kind != Item.KIND_ITEM:
		return ""
	return str(world.get_base_type(item.base_type).get("slot", ""))


## The colours [param item] shows on its gear piece, by channel: its own,
## and the piece's for the channels it leaves out. {} when it is not gear.
static func gear_colours(item: Item, world: Object) -> Dictionary:
	var piece := gear_piece(item, world)
	return piece.tints_from(item.gear_tints()) if piece != null else {}


## The model scene's path, or "".
static func mesh_path(item: Item, world: Object) -> String:
	return str(visual_data(item, world).get("mesh", ""))


## The icon's path, or "".
static func icon_path(item: Item, world: Object) -> String:
	return str(visual_data(item, world).get("icon", ""))


## The item's model, tinted, as a new Node3D. With [param size] above 0 it
## is scaled so its largest side is that many metres, centred over the
## origin, standing on y = 0. Null when the model cannot be loaded.
static func make_model(item: Item, world: Object, size := 0.0) -> Node3D:
	var model: Node3D
	var piece := gear_piece(item, world)
	if piece != null and piece.get_mesh() != null:
		var instance := MeshInstance3D.new()
		instance.name = "Piece"
		instance.mesh = piece.get_mesh()
		var colours := piece.tints_from(item.gear_tints())
		for channel: String in colours:
			instance.set_instance_shader_parameter(CharacterGear.TINT_PARAMETERS[channel], colours[channel])
		model = instance
	else:
		var path := mesh_path(item, world)
		if path == "" or not ResourceLoader.exists(path):
			push_error("ItemVisuals: no model for \"%s\"" % item.id)
			return null
		model = load(path).instantiate()
		apply_tint(model, item.tint)
	var holder := Node3D.new()
	holder.name = "ItemModel"
	holder.add_child(model)
	if size > 0.0:
		var box := local_aabb(holder)
		var longest := maxf(box.size.x, maxf(box.size.y, box.size.z))
		if longest > 0.0:
			var s := size / longest
			model.scale = model.scale * s
			var centre := box.get_center() * s
			model.position += Vector3(-centre.x, -box.position.y * s, -centre.z)
	return holder


## Tints [param model]: its "tint" surfaces become [param tint]; a model
## without any is multiplied by it all over.
static func apply_tint(model: Node, tint: Color) -> void:
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		meshes.append(model)
	var has_tint_surface := false
	for instance: MeshInstance3D in meshes:
		for i in instance.mesh.get_surface_count():
			var material := instance.mesh.surface_get_material(i)
			if material != null and material.resource_name == TINT_MATERIAL:
				has_tint_surface = true
	for instance: MeshInstance3D in meshes:
		for i in instance.mesh.get_surface_count():
			var material := instance.mesh.surface_get_material(i) as BaseMaterial3D
			if material == null:
				continue
			if has_tint_surface and material.resource_name != TINT_MATERIAL:
				continue
			var tinted := material.duplicate() as BaseMaterial3D
			tinted.albedo_color = tint if has_tint_surface else material.albedo_color * tint
			instance.set_surface_override_material(i, tinted)


## Shows the item's icon in [param rect], tinted: a gear item's in its
## three channels.
static func setup_icon(rect: TextureRect, item: Item, world: Object) -> void:
	var path := icon_path(item, world)
	if path == "" or not ResourceLoader.exists(path):
		rect.texture = null
		return
	rect.texture = load(path)
	var shader_material := ShaderMaterial.new()
	shader_material.shader = ICON_SHADER
	var mask_path: String = world.icon_mask_path(path)
	if ResourceLoader.exists(mask_path):
		shader_material.set_shader_parameter(&"tint_mask", load(mask_path))
	var colours := gear_colours(item, world)
	if colours.is_empty():
		shader_material.set_shader_parameter(&"tint", item.tint)
	else:
		shader_material.set_shader_parameter(&"three_channels", true)
		shader_material.set_shader_parameter(&"tint", colours.primary)
		shader_material.set_shader_parameter(&"tint_secondary", colours.secondary)
		shader_material.set_shader_parameter(&"tint_trim", colours.trim)
	rect.material = shader_material


## The bounding box of every visual under [param root], in [param root]'s
## own space (it need not be in the tree).
static func local_aabb(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for node in root.find_children("*", "VisualInstance3D", true, false):
		var visual := node as VisualInstance3D
		var to_root := Transform3D()
		var n: Node = visual
		while n != root and n is Node3D:
			to_root = (n as Node3D).transform * to_root
			n = n.get_parent()
		var part := to_root * visual.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box
