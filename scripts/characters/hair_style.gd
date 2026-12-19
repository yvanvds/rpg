class_name HairStyle
extends RefCounted
## One hairstyle's or beard's model and metadata (docs/DESIGN.md, "Hair and
## beards"), from assets/hair/: the sidecar <id>.json that
## tools/blender/fit_hair.py writes next to the style's <id>.glb.
##
## [codeblock]
## var style := HairStyle.find("hair_low_ponytail_3")
## CharacterHair.wear(model, style)
## [/codeblock]
##
## A [b]hairstyle[/b] (kind "hair") is rigid: in the neutral head's space,
## put on the head bone like a head piece. A [b]beard[/b] (kind "beard") is
## soft: skinned to the base body's rig and carrying the body's blend
## shapes, so it follows the jaw, chin and mouth sliders. Both take their
## colour from the character's hair colour (scenes/characters/
## painterly_hair.gdshader), and their albedo from the AI pipeline's model
## they were cut from. The styles are loaded once and shared.

const HAIR_DIR := "res://assets/hair/"
const KINDS: Array[String] = ["hair", "beard"]
const FITS := {"hair": "rigid", "beard": "soft"}
## The material every style starts from; the style's albedo and shade go
## into a copy of it.
const MATERIAL_PATH := "res://assets/hair/hair.tres"

static var _styles := {}

var id := ""
## What the creator shows.
var name := ""
## "hair" or "beard".
var kind := ""
## "rigid" (hair) or "soft" (beard).
var fit := ""
## The skeleton bone a hairstyle goes on (&"" for a beard).
var bone := &""
## The hair's mean linear luminance in its albedo (painterly_hair.gdshader).
var shade := 0.25
## The albedo texture's path.
var albedo := ""
var _mesh: Mesh
var _skin: Skin
var _path := ""


## The style [param style_id] from assets/hair/, or null (with an error)
## when it is missing or its sidecar is not valid. Loaded once.
static func find(style_id: String) -> HairStyle:
	if _styles.has(style_id):
		return _styles[style_id]
	var path := HAIR_DIR + style_id + ".json"
	if not FileAccess.file_exists(path):
		push_error("HairStyle: no hairstyle or beard \"%s\" (%s)" % [style_id, path])
		return null
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var style := from_dict(data, HAIR_DIR)
	if style == null:
		push_error("HairStyle: %s is not a valid style: %s" % [path, dict_problem(data)])
		return null
	_styles[style_id] = style
	return style


## Whether [param style_id] is a style of [param kind] ("hair" or "beard";
## either when "") in assets/hair/.
static func exists(style_id: String, kind := "") -> bool:
	return style_id in ids(kind)


## The styles of [param kind] ("hair" or "beard"; both when "") in
## assets/hair/, by id, in the order of their names.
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


## The style [param data] (a sidecar) describes, with its model in
## [param dir], or null when it is not valid ([method dict_problem]).
static func from_dict(data: Variant, dir := HAIR_DIR) -> HairStyle:
	if dict_problem(data) != "":
		return null
	var style := HairStyle.new()
	style.id = data.id
	style.name = data.name
	style.kind = data.kind
	style.fit = FITS[style.kind]
	style.shade = float(data.shade)
	style.albedo = data.albedo
	if data.has("bone"):
		var bone_map: BoneMap = load(GearPiece.BONE_MAP_PATH)
		var mapped := bone_map.find_profile_bone_name(data.bone)
		style.bone = mapped if mapped != &"" else StringName(data.bone)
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
	if data.get("fit", FITS[data.kind]) != FITS[data.kind]:
		return "a %s's fit is \"%s\"" % [data.kind, FITS[data.kind]]
	var shade_value: Variant = data.get("shade")
	if not (shade_value is float or shade_value is int) or shade_value <= 0.0 or shade_value > 1.0:
		return "\"shade\" must be a luminance above 0, up to 1"
	if data.kind == "hair" and not data.get("bone") is String:
		return "a hairstyle needs the \"bone\" it goes on"
	return ""


## The style's mesh with its material: a copy of [constant MATERIAL_PATH]
## with the style's albedo and shade. Shared by every character that wears
## it; null (with an error) if the model cannot be loaded.
func get_mesh() -> Mesh:
	if _mesh == null:
		_load_model()
	return _mesh


## A beard's skin, as its file has it (its bind names follow the base
## body's); null for a hairstyle.
func get_skin() -> Skin:
	if _mesh == null:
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
	var source: MeshInstance3D = found[0]
	_mesh = source.mesh.duplicate()
	_skin = source.skin
	root.free()
	var material: ShaderMaterial = load(MATERIAL_PATH).duplicate()
	material.set_shader_parameter(&"albedo_texture", load(albedo))
	material.set_shader_parameter(&"shade", shade)
	material.resource_name = id
	for surface in _mesh.get_surface_count():
		_mesh.surface_set_material(surface, material)
