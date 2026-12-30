class_name GearPiece
extends RefCounted
## One gear piece's model and metadata (docs/design/gear.md), from
## assets/gear/: the sidecar <id>.json that tools/blender/fit_gear.py
## writes next to the piece's <id>.glb, albedo and tint mask.
##
## [codeblock]
## var piece := GearPiece.find("leather_jerkin")
## CharacterGear.wear(model, piece)
## [/codeblock]
##
## A piece is one of four kinds, by its slot: [b]soft[/b] (chest, and the
## underwear's two: [constant UNDER_SLOTS]), skinned to the base body's rig and carrying the body's blend shapes; [b]rigid[/b]
## (head), in the neutral head's space, put on the head bone;
## [b]weapon[/b], with its grip at the origin and its long axis along +Y
## from the grip to the tip (the widest direction across it along ±Z); and
## [b]hung[/b] (off_hand), a lantern, which hangs from the left hand ([Lantern]). That one is a prop from elsewhere, with the
## materials it has: its sidecar is written by hand and names the "model". The
## pieces are loaded once and shared.

const GEAR_DIR := "res://assets/gear/"
const SLOTS: Array[String] = ["chest", "head", "weapon", "off_hand", "under_top", "under_bottom"]
const KINDS := {"chest": "soft", "head": "rigid", "weapon": "weapon", "off_hand": "hung", "under_top": "soft", "under_bottom": "soft"}
## The slots of the underwear (docs/design/gear.md, "Underwear"): worn under the rest, which hides it.
const UNDER_SLOTS: Array[String] = ["under_top", "under_bottom"]
## What a head piece may hide besides body zones.
const HIDES: Array[String] = ["hair", "ears", "face"]
const CHANNELS: Array[String] = ["primary", "secondary", "trim"]
## The game material each finish starts from; the piece's albedo and tint
## mask go into a copy of it.
const FINISHES := {
	"cloth": "res://assets/gear/gear_cloth.tres",
	"metal": "res://assets/gear/gear_metal.tres",
	"linen": "res://assets/gear/gear_linen.tres",
	"cotton": "res://assets/gear/gear_cotton.tres",
	"wool": "res://assets/gear/gear_wool.tres",
	"silk": "res://assets/gear/gear_silk.tres",
}
## The body zones' names, in the order of their index, written by
## tools/blender/build_base_body.py.
const ZONES_PATH := "res://assets/characters/base_body/zones.json"
## A weapon's carry when its sidecar gives none (degrees below the
## horizontal).
const DEFAULT_CARRY_DOWN := 50.0
## What a weapon's "carry" may hold, one of them: "down" (pointing down
## along the leg) or "upright" (like a walking staff).
const CARRIES: Array[String] = ["down", "upright"]
## What a finish is made of, a key of CharacterWetness.MATERIALS, and the pieces that are made of something else.
const FINISH_MATERIALS := {"cloth": &"cloth", "metal": &"iron", "linen": &"linen", "cotton": &"cotton",
		"wool": &"wool", "silk": &"silk"}
const OTHER_MATERIALS := {"leather_jerkin": &"leather", "staff": &"wood"}
## The bone each kind goes on, as the build scripts name it (MPFB's rig);
## [member bone] is the skeleton's name for it.
const BONE_MAP_PATH := "res://assets/characters/bone_maps/mpfb_game_engine.tres"

static var _pieces := {}
static var _zones := PackedStringArray()

var id := ""
var name := ""
## One of [constant SLOTS].
var slot := ""
## "soft", "rigid", "weapon" or "hung" (from the slot).
var kind := ""
## The body zones the piece hides (zone_names()).
var zones := PackedStringArray()
## For a head piece: which of hair, ears and face it hides.
var hides := PackedStringArray()
## One of [constant FINISHES]: the game material it starts from.
var finish := "cloth"
## What it is made of, which says how it gets wet: a key of CharacterWetness.MATERIALS.
var material := &"cloth"
## The file of its own normal map ("" for none), and how many metres of cloth one unit of its texture coordinates
## is, for a finish with a weave (0 for none).
var normal := ""
var uv_metres := 0.0
## The default tints: channel ("primary", "secondary", "trim") -> Color.
var tints := {}
## The skeleton bone a rigid piece or a weapon goes on ("" for a soft
## piece).
var bone := &""
## A weapon's grip: how far it lies from the weapon's grip end, and the
## weapon's length (metres).
var grip_from_end := 0.0
var length := 0.0
## How a weapon is carried when the hand is not fighting with it: pointing
## forwards, this far below the horizontal (degrees; the sidecar's
## "carry": {"down": ...}, or DEFAULT_CARRY_DOWN; see
## CharacterGear.carry_direction).
var carry_down := 0.0
## Or, for a weapon as tall as its bearer (a staff), carried upright like a
## walking staff (#70): its head this far forwards of the vertical
## (degrees; the sidecar's "carry": {"upright": ...}). carry_down is then 0.
var carry_upright := false
var carry_lean := 0.0
## How far the handle runs from the grip end (metres): the sidecar gives it
## for a weapon carried upright, whose hand slides along it to the height
## of the hold (CharacterGear). 0 when not given.
var handle_length := 0.0
## A hung piece's: where the hand holds its handle, which runs along x there, and where its flame is, in the model's
## space (metres); and how large it is in the hand of the base body, next to its model.
var hangs_at := Vector3.ZERO
var flame := Vector3.ZERO
var size := 1.0
## The shared mesh, with the piece's material ([method get_mesh]).
var _mesh: Mesh
var _skin: Skin
var _handle_radius := -1.0
var _path := ""
## The scene that a hung piece is taken from, as it is; "" for the others.
var _model := ""


## The piece [param piece_id] from assets/gear/, or null (with an error)
## when it is missing or its sidecar is not valid. Loaded once.
static func find(piece_id: String) -> GearPiece:
	if _pieces.has(piece_id):
		return _pieces[piece_id]
	var path := GEAR_DIR + piece_id + ".json"
	if not FileAccess.file_exists(path):
		push_error("GearPiece: no gear piece \"%s\" (%s)" % [piece_id, path])
		return null
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var piece := from_dict(data, GEAR_DIR)
	if piece == null:
		push_error("GearPiece: %s is not a valid gear piece: %s" % [path, dict_problem(data)])
		return null
	_pieces[piece_id] = piece
	return piece


## Every piece in assets/gear/, by id, sorted.
static func ids() -> PackedStringArray:
	var found := PackedStringArray()
	for file in DirAccess.get_files_at(GEAR_DIR):
		if file.ends_with(".json"):
			found.append(file.get_basename())
	found.sort()
	return found


## The body zones' names, in the order of their index (the bit each has in
## the shader's hidden_zones).
static func zone_names() -> PackedStringArray:
	if _zones.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(ZONES_PATH))
		if data is Dictionary and data.get("zones") is Array:
			_zones = PackedStringArray(data.zones)
		else:
			push_error("GearPiece: cannot read %s" % ZONES_PATH)
	return _zones


## The piece [param data] (a sidecar) describes, with its files in
## [param dir], or null when it is not valid ([method dict_problem]).
static func from_dict(data: Variant, dir := GEAR_DIR) -> GearPiece:
	if dict_problem(data) != "":
		return null
	var piece := GearPiece.new()
	piece.id = data.id
	piece.name = data.name
	piece.slot = data.slot
	piece.kind = KINDS[piece.slot]
	piece.zones = PackedStringArray(data.get("zones", []))
	piece.hides = PackedStringArray(data.get("hides", []))
	piece.finish = data.get("finish", "cloth")
	piece.material = OTHER_MATERIALS.get(piece.id, FINISH_MATERIALS[piece.finish])
	piece.normal = data.get("normal", "")
	piece.uv_metres = float(data.get("uv_metres", 0.0))
	for channel in CHANNELS:
		piece.tints[channel] = Color.html(data.get("tints", {}).get(channel, "#ffffff"))
	if data.has("bone"):
		var bone_map: BoneMap = load(BONE_MAP_PATH)
		var mapped := bone_map.find_profile_bone_name(data.bone)
		piece.bone = mapped if mapped != &"" else StringName(data.bone)
	piece.grip_from_end = float(data.get("grip_from_end", 0.0))
	piece.length = float(data.get("length", 0.0))
	if piece.kind == "weapon":
		var carry: Dictionary = data.get("carry", {})
		piece.carry_upright = carry.has("upright")
		if piece.carry_upright:
			piece.carry_lean = float(carry.upright)
		else:
			piece.carry_down = float(carry.get("down", DEFAULT_CARRY_DOWN))
	piece.handle_length = float(data.get("handle_length", 0.0))
	if piece.kind == "hung":
		piece._model = data.model
		piece.hangs_at = _vector(data.hangs_at)
		piece.flame = _vector(data.flame)
		piece.size = float(data.get("size", 1.0))
	piece._path = dir
	return piece


## Why [param data] is not a valid sidecar, or "".
static func dict_problem(data: Variant) -> String:
	if not data is Dictionary:
		return "not an object"
	var hung: bool = KINDS.get(data.get("slot")) == "hung"
	for field in ["id", "name", "slot", "model"] if hung else ["id", "name", "slot", "mesh", "albedo", "mask"]:
		if not data.get(field) is String or data[field] == "":
			return "\"%s\" must be a non-empty string" % field
	if not data.slot in SLOTS:
		return "unknown slot \"%s\" (expected one of %s)" % [data.slot, ", ".join(SLOTS)]
	if hung:
		for field in ["hangs_at", "flame"]:
			var at: Variant = data.get(field)
			if not at is Array or at.size() != 3 or not at.all(func(part: Variant) -> bool: return part is float or part is int):
				return "\"%s\" must be a place in the model, three numbers" % field
		var size: Variant = data.get("size", 1.0)
		if not (size is float or size is int) or size <= 0.0:
			return "\"size\" must be more than 0"
	var zone_list := zone_names()
	for zone: Variant in data.get("zones", []):
		if not zone in zone_list:
			return "unknown body zone %s (expected one of %s)" % [JSON.stringify(zone), ", ".join(zone_list)]
	for hidden: Variant in data.get("hides", []):
		if not hidden in HIDES:
			return "\"hides\" may hold %s, not %s" % [", ".join(HIDES), JSON.stringify(hidden)]
	if not data.get("finish", "cloth") in FINISHES:
		return "unknown finish %s" % JSON.stringify(data.get("finish"))
	if not data.get("normal", "") is String:
		return "\"normal\" must be a file name"
	var metres: Variant = data.get("uv_metres", 0.0)
	if not (metres is float or metres is int) or metres < 0.0:
		return "\"uv_metres\" must be a length (metres)"
	var tint_data: Variant = data.get("tints", {})
	if not tint_data is Dictionary:
		return "\"tints\" must be an object"
	for channel: Variant in tint_data:
		if not channel in CHANNELS or not tint_data[channel] is String or not Color.html_is_valid(tint_data[channel]):
			return "tint %s must be one of %s, as a colour such as \"#a8603e\"" % [JSON.stringify(channel),
					", ".join(CHANNELS)]
	if KINDS[data.slot] != "soft" and not data.get("bone") is String:
		return "a %s piece needs the \"bone\" it goes on" % data.slot
	if data.has("carry"):
		if data.slot != "weapon" or not data.carry is Dictionary:
			return "only a weapon has a \"carry\", an object"
		for key: Variant in data.carry:
			var angle: Variant = data.carry[key]
			if not key in CARRIES or not (angle is float or angle is int) or absf(angle) > 90.0:
				return "\"carry\" may hold one of %s, an angle from -90 to 90 (degrees)" % ", ".join(CARRIES)
		if data.carry.size() != 1:
			return "\"carry\" holds one of %s" % ", ".join(CARRIES)
	var handle: Variant = data.get("handle_length", 0.0)
	if not (handle is float or handle is int) or handle < 0.0:
		return "\"handle_length\" must be a length (metres)"
	return ""


static func _vector(numbers: Array) -> Vector3:
	return Vector3(numbers[0], numbers[1], numbers[2])


## The file of the piece's tint mask, or "" for a hung piece, which takes no tints.
func mask_path() -> String:
	return "" if kind == "hung" else _path + id + "_mask.png"


## The tints [param colors] gives, by channel, with the piece's own
## defaults for any it leaves out: an Array of up to three Colors (primary,
## secondary, trim) or a Dictionary by channel name.
func tints_from(colors: Variant) -> Dictionary:
	var result := tints.duplicate()
	if colors is Array:
		for i in mini(colors.size(), CHANNELS.size()):
			result[CHANNELS[i]] = colors[i]
	elif colors is Dictionary:
		for channel: String in colors:
			if channel in CHANNELS:
				result[channel] = colors[channel]
	return result


## The piece's mesh with its material: a copy of the finish's material
## with the piece's albedo and tint mask. Shared by every character that
## wears it; null (with an error) if the model cannot be loaded.
func get_mesh() -> Mesh:
	if _mesh == null:
		_load_model()
	return _mesh


## A weapon's handle radius (metres): how far its surface reaches from the
## long axis where it crosses the grip (the plane y = 0). Measured once.
func handle_radius() -> float:
	if _handle_radius < 0.0:
		_handle_radius = handle_radius_at(0.0)
	return _handle_radius


## How far a weapon's surface reaches from its long axis where it crosses
## the plane y = [param at] (metres along the axis from the grip).
func handle_radius_at(at: float) -> float:
	var radius := 0.0
	var mesh := get_mesh()
	if mesh != null:
		var arrays := mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, indices.size(), 3):
			for k in 3:
				var a := vertices[indices[i + k]]
				var b := vertices[indices[i + (k + 1) % 3]]
				if (a.y < at) != (b.y < at):
					var cut := a.lerp(b, (at - a.y) / (b.y - a.y))
					radius = maxf(radius, Vector2(cut.x, cut.z).length())
	return radius


## A soft piece's skin, as its file has it (its bind names follow the base
## body's); null for the other kinds.
func get_skin() -> Skin:
	if _mesh == null:
		_load_model()
	return _skin


func _load_model() -> void:
	var file := _model if _model != "" else _path + id + ".glb"
	var scene: PackedScene = load(file)
	if scene == null:
		push_error("GearPiece: cannot load %s" % file)
		return
	var root := scene.instantiate()
	var found := root.find_children("*", "MeshInstance3D", true, false)
	if found.is_empty():
		push_error("GearPiece: %s has no mesh" % file)
		root.free()
		return
	var source: MeshInstance3D = found[0]
	if _model != "":
		_mesh = source.mesh
		root.free()
		return
	_mesh = source.mesh.duplicate()
	_skin = source.skin
	root.free()
	var look: ShaderMaterial = load(FINISHES[finish]).duplicate()
	look.set_shader_parameter(&"albedo_texture", load(_path + id + "_albedo.png"))
	look.set_shader_parameter(&"tint_mask", load(mask_path()))
	if normal != "":
		look.set_shader_parameter(&"normal_texture", load(_path + normal))
	if uv_metres > 0.0:
		look.set_shader_parameter(&"uv_metres", uv_metres)
	var wets: Dictionary = CharacterWetness.MATERIALS[material]
	look.set_shader_parameter(&"soaks", Vector4(wets.soaks, wets.get("straps", wets.soaks), wets.get("clasps", wets.soaks),
			wets.soaks))
	look.set_shader_parameter(&"wet_roughness", wets.roughness)
	look.resource_name = id
	for surface in _mesh.get_surface_count():
		_mesh.surface_set_material(surface, look)
