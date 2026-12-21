class_name HairStyle
extends RefCounted
## One hairstyle's or beard's model and metadata (docs/DESIGN.md, "Hair and
## beards"), from assets/hair/: the sidecar <id>.json written next to the
## style's <id>.glb, by tools/blender/build_hair.py (the procedural styles).
## The hairstyles cut from AI busts were retired in #206, and what only they
## used (a rigid fit on the head bone, a material without strands) in #228.
##
## [codeblock]
## var style := HairStyle.find("hair_low_ponytail")
## CharacterHair.wear(model, style)
## [/codeblock]
##
## Every style is [b]soft[/b] (its sidecar says "fit": "soft"): skinned to
## the base body's rig, it carries the body's blend shapes. A beard follows
## the jaw, chin and mouth sliders, and a hairstyle is rigid on the head
## above the chin and follows the neck, shoulders and chest below it. All
## take their colour from the character's hair colour.
##
## Every style is drawn in strands (its sidecar says "strands": true: the
## hairline, the roots and the tips thin out, scenes/characters/
## painterly_hair_strands.gdshader) and may have levels of detail (its "lods"),
## each drawn over its stretch of [constant LOD_DISTANCES]. It may name the
## old ids it "replaces": a character or a save that names one gets it. The
## styles are loaded once and shared.
##
## A style that "rides_joints" (the procedural ones, #215) keeps the
## unshaped body's skin when worn, so the joints the body shapes move carry
## it; its blend shapes hold only what is left of each shape's move once
## that is taken out (CharacterHair). The others take the body's fitted
## skin, and their shapes carry the whole move.

const HAIR_DIR := "res://assets/hair/"
const KINDS: Array[String] = ["hair", "beard"]
## The material every style starts from; the style's albedo and shade go
## into a copy of it.
const MATERIAL_PATH := "res://assets/hair/hair_strands.tres"
## Where each level of detail hands over to the next (metres from the
## camera): LOD0 is drawn up to the first, LOD1 from there to the second,
## and so on; the last has no end. The player's camera stands 3.5 m from the
## player, so LOD0 is for close-ups (the character creator, a conversation).
const LOD_DISTANCES: Array[float] = [3.0, 12.0]
## How far past a hand-over the one level stays drawn while the other comes
## in, so a character on the line does not flicker between them.
const LOD_MARGIN := 0.25

static var _styles := {}
## Old id -> the id of the style that replaces it, from the sidecars'
## "replaces"; null until first needed.
static var _replaced: Variant = null

var id := ""
## What the creator shows.
var name := ""
## "hair" or "beard".
var kind := ""
## The hair's mean linear luminance in its albedo
## (painterly_hair_strands.gdshader).
var shade := 0.25
## The albedo texture's path.
var albedo := ""
## Whether the style rides the joints the body shapes move (#215): it
## keeps the unshaped body's skin, and its shapes hold only what the joints
## do not carry.
var rides_joints := false
## Its triangle count at each level of detail (one entry when it has none).
var lods := PackedInt32Array()
## The old ids it takes the place of.
var replaces := PackedStringArray()
var _meshes: Array[Mesh] = []
var _skin: Skin
var _path := ""


## The style [param style_id] from assets/hair/, or the style that replaces
## it, or null (with an error) when there is none or its sidecar is not
## valid. Loaded once.
static func find(style_id: String) -> HairStyle:
	var style := _lookup(style_id)
	if style == null and not _styles.has(style_id):
		push_error("HairStyle: no hairstyle or beard \"%s\" (%s%s.json)" % [style_id, HAIR_DIR, style_id])
	return style


## The id of the style [param style_id] names: itself, or the style that
## replaces it (an old id a save may still hold); "" when there is none.
static func canonical_id(style_id: String) -> String:
	if style_id == "":
		return ""
	var style := _lookup(style_id)
	return style.id if style != null else ""


## Whether [param style_id] names a style of [param kind] ("hair" or
## "beard"; either when "") in assets/hair/, itself or through the style that
## replaces it.
static func exists(style_id: String, kind := "") -> bool:
	var style := _lookup(style_id)
	return style != null and (kind == "" or style.kind == kind)


## The styles of [param kind] ("hair" or "beard"; both when "") in
## assets/hair/, by id, in the order of their names. Old ids that a style
## replaces are not among them.
static func ids(kind := "") -> PackedStringArray:
	var by_name := []
	for file in DirAccess.get_files_at(HAIR_DIR):
		if not file.ends_with(".json"):
			continue
		var style := find(file.get_basename())
		if style != null and (kind == "" or style.kind == kind):
			by_name.append([style.name, style.id])
	by_name.sort()
	var found := PackedStringArray()
	for entry: Array in by_name:
		found.append(entry[1])
	return found


static func _lookup(style_id: String) -> HairStyle:
	if _styles.has(style_id):
		return _styles[style_id]
	var path := HAIR_DIR + style_id + ".json"
	if FileAccess.file_exists(path):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		var style := from_dict(data, HAIR_DIR)
		if style == null:
			push_error("HairStyle: %s is not a valid style: %s" % [path, dict_problem(data)])
		_styles[style_id] = style
		return style
	var by: String = _replacements().get(style_id, "")
	if by == "" or by == style_id:
		return null
	var replacing := _lookup(by)
	if replacing != null:
		_styles[style_id] = replacing
	return replacing


## Old id -> the id of the style in assets/hair/ that replaces it.
static func _replacements() -> Dictionary:
	if _replaced is Dictionary:
		return _replaced
	var found := {}
	for file in DirAccess.get_files_at(HAIR_DIR):
		if not file.ends_with(".json"):
			continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(HAIR_DIR + file))
		if data is Dictionary and data.get("replaces") is Array:
			for old: Variant in data.replaces:
				if old is String and not FileAccess.file_exists(HAIR_DIR + old + ".json"):
					found[old] = file.get_basename()
	_replaced = found
	return found


## The style [param data] (a sidecar) describes, with its model in
## [param dir], or null when it is not valid ([method dict_problem]).
static func from_dict(data: Variant, dir := HAIR_DIR) -> HairStyle:
	if dict_problem(data) != "":
		return null
	var style := HairStyle.new()
	style.id = data.id
	style.name = data.name
	style.kind = data.kind
	style.shade = float(data.shade)
	style.albedo = data.albedo
	style.rides_joints = data.get("rides_joints", false)
	for count: Variant in data.get("lods", []):
		style.lods.append(int(count))
	for old: Variant in data.get("replaces", []):
		style.replaces.append(old)
	style._path = dir
	return style


## Why [param data] is not a valid sidecar, or "".
static func dict_problem(data: Variant) -> String:
	if not data is Dictionary:
		return "not an object"
	for field in ["id", "name", "kind", "mesh", "albedo"]:
		if not data.get(field) is String or data[field] == "":
			return "\"%s\" must be a non-empty string" % field
	if not data.kind in KINDS:
		return "unknown kind \"%s\" (expected one of %s)" % [data.kind, ", ".join(KINDS)]
	# The only fit and the only way of drawing since #228: the rigid fit and
	# the material without strands were the bust cuts' (#206).
	if not data.get("fit") is String or data.fit != "soft":
		return "\"fit\" must be \"soft\""
	if not data.get("strands") is bool or not data.strands:
		return "\"strands\" must be true"
	var shade_value: Variant = data.get("shade")
	if not (shade_value is float or shade_value is int) or shade_value <= 0.0 or shade_value > 1.0:
		return "\"shade\" must be a luminance above 0, up to 1"
	if not data.get("rides_joints", false) is bool:
		return "\"rides_joints\" must be true or false"
	var counts: Variant = data.get("lods", [])
	if not counts is Array or not counts.all(func(n: Variant) -> bool: return (n is int or n is float) and n > 0):
		return "\"lods\" must be the triangle counts of its levels of detail"
	if counts.size() > LOD_DISTANCES.size() + 1:
		return "\"lods\" names more levels of detail than LOD_DISTANCES places"
	var old: Variant = data.get("replaces", [])
	if not old is Array or not old.all(func(o: Variant) -> bool: return o is String and o != ""):
		return "\"replaces\" must be a list of old ids"
	return ""


## The style's mesh (its LOD0) with its material: a copy of
## [constant MATERIAL_PATH] with the style's albedo and shade. Shared by
## every character that wears it; null (with an error) if the model cannot
## be loaded.
func get_mesh() -> Mesh:
	return get_lod_mesh(0)


## The mesh of level of detail [param lod] (0 is the finest), with its
## material, or null when the style has no such level or cannot be loaded.
func get_lod_mesh(lod: int) -> Mesh:
	if _meshes.is_empty():
		_load_model()
	return _meshes[lod] if lod >= 0 and lod < _meshes.size() else null


## How many levels of detail the style has (1 when it has none).
func lod_count() -> int:
	return maxi(lods.size(), 1)


## Where level of detail [param lod] is drawn, as (begin, end) metres from
## the camera; an end of 0 has no end.
func lod_range(lod: int) -> Vector2:
	var begin := LOD_DISTANCES[lod - 1] if lod > 0 else 0.0
	var end := LOD_DISTANCES[lod] if lod < lod_count() - 1 else 0.0
	return Vector2(begin, end)


## The style's skin, as its file has it (its bind names follow the base
## body's).
func get_skin() -> Skin:
	if _meshes.is_empty():
		_load_model()
	return _skin


func _load_model() -> void:
	var scene: PackedScene = load(_path + id + ".glb")
	if scene == null:
		push_error("HairStyle: cannot load %s%s.glb" % [_path, id])
		return
	var root := scene.instantiate()
	var found := root.find_children("*", "MeshInstance3D", true, false)
	if found.is_empty():
		push_error("HairStyle: %s%s.glb has no mesh" % [_path, id])
		root.free()
		return
	var by_name := {}
	for mesh_instance: MeshInstance3D in found:
		by_name[String(mesh_instance.name)] = mesh_instance
	var sources: Array[MeshInstance3D] = []
	if lods.is_empty():
		sources.append(found[0])
	else:
		for lod in lods.size():
			var wanted := id if lod == 0 else "%s_lod%d" % [id, lod]
			if not by_name.has(wanted):
				push_error("HairStyle: %s%s.glb has no mesh %s" % [_path, id, wanted])
				root.free()
				return
			sources.append(by_name[wanted])
	_skin = sources[0].skin
	var base: ShaderMaterial = load(MATERIAL_PATH)
	var material: ShaderMaterial = base.duplicate()
	material.set_shader_parameter(&"albedo_texture", load(albedo))
	material.set_shader_parameter(&"shade", shade)
	material.resource_name = id
	for source in sources:
		var mesh: Mesh = source.mesh.duplicate()
		for surface in mesh.get_surface_count():
			mesh.surface_set_material(surface, material)
		_meshes.append(mesh)
	root.free()
