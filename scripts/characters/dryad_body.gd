class_name DryadBody
extends RefCounted
## The body of a dryad, grown from vines, moss and leaves (docs/design/dryads.md; #385), in place of the
## base body's skin.
##
## The race's "grown" (races.json) says who has one. [method CharacterAppearance.apply] calls [method dress] on
## the base body's model: the grown meshes come beside the skin, on the same skeleton and with the same shape
## names, so that the sliders, the animations and the faces work on them as on anyone. Baking ([method shed], then
## [method settle]) leaves only them, the face's mesh under the name of the skin's.
##
## A dryad's kind of tree ([member CharacterAppearance.tree], [constant KINDS_PATH]) says which body
## it has (its "wood", tools/blender/build_dryad.py), which bark and which leaves, through the year. The growth sliders
## (sliders.json, "growth") say the rest:
## - dryad_gnarl: from slender to gnarled, the shape [constant SLENDER];
## - dryad_leaves: from bare to leafy: a leaf shows when it is above the leaf's own number;
## - dryad_season: from spring through summer (0.5) to autumn;
## - dryad_branches: branches on the head, from none, the shape [constant SMALL].
##
## A dryad wears no gear and no underwear: the body is plain, and needs no cover (NpcBody).

const DIR := "res://assets/characters/dryad"
const KINDS_PATH := "res://data/characters/dryads.json"
const DEFAULT_TREE := "oak"
## The meshes in each body's file.
const FACE_MESH := "Dryad_face"
const WOOD_MESH := "Dryad_wood"
const LEAVES_MESH := "Dryad_leaves"
const BRANCHES_MESH := "Dryad_branches"
const MESHES: Array[String] = [FACE_MESH, WOOD_MESH, LEAVES_MESH, BRANCHES_MESH]
## What a person has that a dryad hasn't: gone as soon as it is dressed.
const NOT_GROWN: Array[String] = ["Eyebrows", "Eyelashes", "Mouth"]
const EYE_MATERIAL := DIR + "/eyes.tres"
const LEAF_MATERIAL := DIR + "/leaves.tres"
## The barks: each has a material, <id>.tres in [constant DIR].
const BARKS: Array[String] = ["bark_furrowed", "bark_smooth"]
const WOODS: Array[String] = ["oldwood", "withy"]
## The leaves on the leaves' picture, from left to right.
const LEAVES: Array[String] = ["oak", "beech", "birch", "willow"]
const SEASONS: Array[String] = ["spring", "summer", "autumn"]
const KIND_FIELDS: Array[String] = ["wood", "bark", "bark_light", "bark_dark", "leaf"]
const SLENDER := "dryad_slender"
const SMALL := "dryad_small"
## Below this the head has no branches at all.
const LEAST_BRANCHES := 0.05
## Meta on the skeleton: which wood its meshes are of.
const META_WOOD := &"dryad_wood"

static var _kinds := {}


## The kinds of tree, id -> what [constant KINDS_PATH] says of it.
static func kinds() -> Dictionary:
	if _kinds.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(KINDS_PATH))
		if data is Dictionary and data.get("trees") is Dictionary:
			_kinds = data.trees
	return _kinds


## Every fault in [constant KINDS_PATH].
static func problems() -> PackedStringArray:
	var found := PackedStringArray()
	var file := KINDS_PATH.get_file()
	if not kinds().has(DEFAULT_TREE):
		found.append("%s: no \"trees\", or \"%s\" is not one" % [file, DEFAULT_TREE])
	for id: String in kinds():
		var kind: Dictionary = kinds()[id]
		for field in KIND_FIELDS + SEASONS:
			if not kind.has(field):
				found.append("%s: tree \"%s\": missing \"%s\"" % [file, id, field])
			elif (field in SEASONS or field.begins_with("bark_")) and not Color.html_is_valid(str(kind[field])):
				found.append("%s: tree \"%s\": \"%s\" must be a colour" % [file, id, field])
		for choice: Array in [["wood", WOODS], ["bark", BARKS], ["leaf", LEAVES]]:
			if kind.has(choice[0]) and not kind[choice[0]] in choice[1]:
				found.append("%s: tree \"%s\": \"%s\" must be one of %s" % [file, id, choice[0], ", ".join(choice[1])])
	return found


## What the growth sliders of [param looks] do to the shapes of its body: shape -> weight.
static func shape_weights(looks: CharacterAppearance) -> Dictionary:
	return {SLENDER: 1.0 - looks.get_value("dryad_gnarl"), SMALL: 1.0 - looks.get_value("dryad_branches")}


## Whether [param model] has grown one.
static func is_grown(model: Node) -> bool:
	var skeleton := CharacterAppearance._skeleton(model)
	return skeleton != null and skeleton.has_meta(META_WOOD)


## Puts the body that [param looks] has on [param model], a base body that is not baked, and hides the skin; when
## it has it already, only its colours change. Nothing for a race that is not grown.
static func dress(model: Node, looks: CharacterAppearance) -> void:
	if not looks.is_grown():
		return
	var skeleton := CharacterAppearance._skeleton(model)
	var kind: Dictionary = kinds()[looks.tree]
	var skin := skeleton.get_node(CharacterAppearance.SKIN_MESH) as MeshInstance3D
	if skeleton.get_meta(META_WOOD, "") != kind.wood:
		for part in NOT_GROWN + MESHES:
			var old := skeleton.get_node_or_null(part)
			if old != null:
				skeleton.remove_child(old)
				old.free()
		var grown: Node = (load("%s/%s.glb" % [DIR, kind.wood]) as PackedScene).instantiate()
		for part in MESHES:
			var source := grown.find_child(part, true, false) as MeshInstance3D
			var mesh := MeshInstance3D.new()
			mesh.name = part
			mesh.mesh = source.mesh
			mesh.skin = skin.skin
			skeleton.add_child(mesh)
			mesh.skeleton = ^".."
		grown.free()
		skin.visible = false
		skeleton.set_meta(META_WOOD, kind.wood)
	_color(skeleton, looks, kind)


static func _color(skeleton: Skeleton3D, looks: CharacterAppearance, kind: Dictionary) -> void:
	var year := looks.get_value("dryad_season") * 2.0
	var from := int(minf(year, 1.0))
	var leaf := Color.html(kind[SEASONS[from]]).lerp(Color.html(kind[SEASONS[from + 1]]), year - from)
	var wood: Material = load("%s/%s.tres" % [DIR, kind.bark])
	for part in MESHES + [CharacterAppearance.SKIN_MESH, ExpressionBake.FACE_MESH]:
		var mesh := skeleton.get_node_or_null(part) as MeshInstance3D
		if mesh == null or (part == CharacterAppearance.SKIN_MESH and not mesh.visible):
			continue
		mesh.set_surface_override_material(0, load(LEAF_MATERIAL) if part == LEAVES_MESH else wood)
		if part == BRANCHES_MESH:
			mesh.set_surface_override_material(1, load(LEAF_MATERIAL))
			mesh.visible = looks.get_value("dryad_branches") >= LEAST_BRANCHES
		mesh.set_instance_shader_parameter(&"bark_light", Color.html(kind.bark_light))
		mesh.set_instance_shader_parameter(&"bark_dark", Color.html(kind.bark_dark))
		mesh.set_instance_shader_parameter(&"leaf_color", leaf)
		# Its shape on the picture, how leafy, and how far into autumn, when they turn one by one.
		mesh.set_instance_shader_parameter(&"leaf_growth", Vector3(LEAVES.find(kind.leaf), looks.get_value("dryad_leaves"),
				looks.get_value("dryad_season")))
	(skeleton.get_node(CharacterAppearance.EYE_MESH) as MeshInstance3D).material_override = load(EYE_MATERIAL)


## Takes the hidden skin off [param skeleton], and branches that don't show, just before it is baked.
static func shed(skeleton: Skeleton3D) -> void:
	if not skeleton.has_meta(META_WOOD):
		return
	var gone: Array[String] = [CharacterAppearance.SKIN_MESH]
	if not (skeleton.get_node(BRANCHES_MESH) as MeshInstance3D).visible:
		gone.append(BRANCHES_MESH)
	for part in gone:
		var mesh := skeleton.get_node(part)
		skeleton.remove_child(mesh)
		mesh.free()


## Gives the baked head's mesh the name of the skin's, which stands for the head wherever its height is asked, and
## colours the part of it that baking made a mesh of its own.
static func settle(skeleton: Skeleton3D, looks: CharacterAppearance) -> void:
	if skeleton.has_meta(META_WOOD):
		skeleton.get_node(FACE_MESH).name = CharacterAppearance.SKIN_MESH
		_color(skeleton, looks, kinds()[looks.tree])
