class_name CharacterAppearance
extends RefCounted
## How one character looks (docs/design/player-character.md): a race
## (CharacterRaces), the body and face slider values (CharacterSliders), a
## skin colour, an eye colour, a hairstyle, a beard and a hair colour
## (HairStyle, CharacterHair), and the colour of its body hair. Age, freckles,
## moles, scars and body hair are sliders too (CharacterSkin).
##
## [codeblock]
## var looks := CharacterAppearance.from_dict(saved)
## looks.apply(model)   # live: blend-shape weights, joints, head size
## looks.bake(model)    # fixed: one plain skinned mesh, no blend shapes
## [/codeblock]
##
## [method apply] works on an instance of the base body
## (scenes/characters/base_body.tscn): it sets the blend-shape weights on
## every mesh, moves the skeleton's joints with the shapes (the build
## script's manifest says how far each shape moves each joint, so knees and
## elbows bend where the shaped body has them, and the eyes turn about their
## middles), sets the head bone's scale,
## tints the skin and the irises, and puts on the hairstyle and the beard in
## the hair colour. [method bake] then replaces each mesh with a copy
## that has the shapes baked in and no blend shapes (but the expression
## shapes, on the parts that have them: ExpressionBake), so outside the creator
## a unique character costs no more to draw than a stock one. A baked model
## keeps its skin and skeleton and animates as before, but can no longer be
## re-shaped: build a fresh instance for that.
##
## The slider values are checked against the race's ranges: a race is a
## preset, slider ranges and race extras on the one base body
## ([method preset], [method set_race]). No value within the race's range is
## refused or nudged towards a "nice" one: the creator has no guard rails.

const DEFAULT_RACE := CharacterRaces.DEFAULT_RACE
## The skin texture is light; the skin colour multiplies it, so these are
## multipliers, not skin tones.
const DEFAULT_SKIN_COLOR := "#ffffff"
const DEFAULT_EYE_COLOR := "#6b4a2b"
## Skin colours [method random] picks between, light to dark.
const SKIN_RANGE: Array[String] = ["#ffffff", "#e6e0dc", "#b8aca4", "#7d716b", "#524944"]
const EYE_COLORS: Array[String] = ["#6b4a2b", "#3b2a1c", "#4f7a9a", "#5d7f4a", "#8a8f96", "#9a7b3c"]
## The hair colour: the hairstyle's and the beard's.
const DEFAULT_HAIR_COLOR := "#4a3324"
## Hair colours [method random] picks between: black, browns, auburn, red,
## blond, flaxen and grey.
const HAIR_COLORS: Array[String] = ["#1e1915", "#3b2a1c", "#4a3324", "#6b4a2b", "#7a3b22", "#a8542c",
		"#b08a55", "#d8c08e", "#8c8782"]

## The blend shapes' manifest, written by tools/blender/build_base_body.py.
const MANIFEST_PATH := "res://assets/characters/base_body/blend_shapes.json"
## Maps the build script's (MPFB's) bone names to the skeleton's.
const BONE_MAP_PATH := "res://assets/characters/bone_maps/mpfb_game_engine.tres"
## The mesh whose instance tint is the skin colour.
const SKIN_MESH := "Body"
const SKIN_TINT_PARAMETER := &"instance_tint"
## The mesh whose eye colour (scenes/characters/painterly_eye.gdshader)
## colours the irises.
const EYE_MESH := "Eyes"
const EYE_COLOR_PARAMETER := &"eye_color"
const HIPS := &"Hips"
## Each leg's hip, knee and ankle joints: thigh from the first to the
## second, shin from the second to the third ([method leg_scales]).
const LEG_CHAINS: Array[Array] = [
	[&"LeftUpperLeg", &"LeftLowerLeg", &"LeftFoot"],
	[&"RightUpperLeg", &"RightLowerLeg", &"RightFoot"],
]
## Meta on the skeleton: its rests, skin and motion scale before the first
## apply, and whether the model is baked.
const META_ORIGINAL := &"character_appearance_original"
const META_BAKED := &"character_appearance_baked"
## Meta on the skeleton: [method leg_scales], set by [method apply].
const META_LEG_SCALES := &"character_appearance_leg_scales"
## Meta on the skeleton: [method leg_length_scale], set by [method apply].
const META_LEG_LENGTH_SCALE := &"character_appearance_leg_length_scale"
## Meta on the skeleton: the blend-shape weights [method apply] set, so gear
## put on later (CharacterGear) takes the same.
const META_WEIGHTS := &"character_appearance_weights"
## Meta on a skinned mesh that keeps the unshaped body's skin when the
## joints are fitted ([method _fit_skeleton]): the moved joints carry it,
## and its blend shapes hold only what is left of each shape's move once
## that is taken out (the procedural hair, #215).
const META_RIDES_JOINTS := &"character_appearance_rides_joints"
## Meta on a CollisionShape3D ([method fit_collision]): how high it was made.
const META_SHAPE_HEIGHT := &"shape_height"
## How far it reaches over the crown, in metres.
const OVER_CROWN := 0.05
## Meta on the skeleton: the race's size ([method size_of]), how much larger its head is
## ([method race_head_of]) and the skin of what
## rides the joints ([method riding_skin]), set by [method apply].
const META_SIZE := &"character_appearance_size"
const META_HEAD := &"character_appearance_head"
const META_RIDING_SKIN := &"character_appearance_riding_skin"
const HEAD := &"Head"
## The hair's own shape (tools/blender/build_hair.py) for a head this many times as large for its body: what
## hangs from the head on other bones goes with a gnome's.
const LARGE_HEAD_SHAPE := "head_large"
const LARGE_HEAD := 1.5

static var _manifest := {}
## Mesh -> {blend shape name: how far that shape moves the mesh's furthest
## vertex at weight 1}, for [method cull_margin]. Filled per mesh as needed.
static var _reaches := {}

## The race's id. Change it with [method set_race], which moves the
## sliders into the new race's ranges.
var race := DEFAULT_RACE
## Slider id -> value. A slider that is not here is at its default, moved
## into the race's range (CharacterRaces.default_value).
var sliders := {}
var skin_color := Color.html(DEFAULT_SKIN_COLOR)
var eye_color := Color.html(DEFAULT_EYE_COLOR)
## The hairstyle's id (HairStyle, kind "hair"); "" for none.
var hair := ""
## The beard's id (HairStyle, kind "beard"); "" for none.
var beard := ""
var hair_color := Color.html(DEFAULT_HAIR_COLOR)
## Whether the body hair has a colour of its own, [member body_hair_color].
## If not, it is as the hair ([method get_color]).
var own_body_hair_color := false
var body_hair_color := Color.html(DEFAULT_HAIR_COLOR)
## The kind of tree a dryad is of (DryadBody.kinds); it means nothing for another race.
var tree := DryadBody.DEFAULT_TREE
## The slider definitions this appearance is checked against.
var definitions: CharacterSliders
## The races this appearance is checked against.
var races: CharacterRaces


func _init(slider_definitions: CharacterSliders = null, race_definitions: CharacterRaces = null) -> void:
	definitions = slider_definitions if slider_definitions != null else CharacterSliders.get_default()
	races = race_definitions if race_definitions != null else CharacterRaces.get_default()


## An appearance at race [param race_id]'s preset, or null (with an error)
## for an unknown race.
static func preset(race_id: String, slider_definitions: CharacterSliders = null,
		race_definitions: CharacterRaces = null) -> CharacterAppearance:
	var looks := CharacterAppearance.new(slider_definitions, race_definitions)
	if not looks.races.has_race(race_id):
		push_error("CharacterAppearance: unknown race \"%s\"" % race_id)
		return null
	looks.race = race_id
	for id: String in looks.races.get_race(race_id).preset:
		looks.sliders[id] = looks.races.preset_value(race_id, id)
	looks.skin_color = looks.default_skin_color()
	return looks


## The value of slider [param id]: its own, or its default for the race.
func get_value(id: String) -> float:
	if sliders.has(id):
		return sliders[id]
	return races.default_value(race, id)


## Sets slider [param id] to [param value]. Returns why it cannot (an
## unknown slider, one the race does not have, a value outside the race's
## range), or "" when it did.
func set_value(id: String, value: float) -> String:
	var problem := value_problem(definitions, id, value, races, race)
	if problem == "":
		sliders[id] = value
	return problem


## Whether it has a body of vines and leaves instead of skin (CharacterRaces.is_grown).
func is_grown() -> bool:
	return races.is_grown(race)


## How large the whole body is next to the one that the sliders make (CharacterRaces.size_of).
func size() -> float:
	return races.size_of(race)


## The Head bone's scale: the head size slider's, on the race's own.
func head_scale() -> float:
	return get_value("head_size") * races.head_of(race)


## The skin colour that the race starts with.
func default_skin_color() -> Color:
	var skins := races.skins_of(race)
	return Color.html(skins[0] if not skins.is_empty() else DEFAULT_SKIN_COLOR)


## Changes the race to [param race_id], keeping as much of the look as the
## new race allows: each slider moves to the nearest value in the new
## race's range, and the race-only sliders the new race does not have go
## back to their defaults. The skin goes to the new race's default when either
## race has skin colours of its own: a goblin's green isn't an elf's. It is always one that
## the new race can have (CharacterRaces.skin_within). Returns why it cannot (an unknown race), or "".
func set_race(race_id: String) -> String:
	if not races.has_race(race_id):
		return "unknown race \"%s\" (expected one of %s)" % [race_id, ", ".join(races.ids())]
	var skins_differ := races.skins_of(race) != races.skins_of(race_id)
	race = race_id
	if skins_differ:
		skin_color = default_skin_color()
	set_color("skin", skin_color)
	for id: String in sliders.keys():
		if not races.applies(race, id):
			sliders.erase(id)
		else:
			var span := races.slider_range(race, id)
			sliders[id] = clampf(sliders[id], span[0], span[1])
	return ""


func to_dict() -> Dictionary:
	var values := {}
	for slider in definitions.sliders:
		if sliders.has(slider.id):
			values[slider.id] = sliders[slider.id]
	var data := {
		"race": race,
		"sliders": values,
		"skin_color": "#" + skin_color.to_html(false),
		"eye_color": "#" + eye_color.to_html(false),
		"hair": hair,
		"beard": beard,
		"hair_color": "#" + hair_color.to_html(false),
		"body_hair_color": "#" + body_hair_color.to_html(false) if own_body_hair_color else "",
	}
	if is_grown():
		data["tree"] = tree
	return data


## The appearance [param data] describes ([method to_dict]'s form), or null
## (with an error) when it is not valid; [method dict_problem] says why.
static func from_dict(data: Variant, slider_definitions: CharacterSliders = null,
		race_definitions: CharacterRaces = null) -> CharacterAppearance:
	var looks := CharacterAppearance.new(slider_definitions, race_definitions)
	var problem := dict_problem(data, looks.definitions, looks.races)
	if problem != "":
		push_error("CharacterAppearance: cannot read %s: %s" % [JSON.stringify(data), problem])
		return null
	looks.race = data.race
	for id: String in data.sliders:
		looks.sliders[id] = float(data.sliders[id])
	looks.set_color("skin", Color.html(data.get("skin_color", DEFAULT_SKIN_COLOR)))
	looks.tree = data.get("tree", DryadBody.DEFAULT_TREE)
	looks.eye_color = Color.html(data.eye_color)
	# A save or a character may name an old style that a newer one replaces
	# (HairStyle.canonical_id): it gets the new one, and saves it so.
	looks.hair = HairStyle.canonical_id(data.get("hair", ""))
	looks.beard = HairStyle.canonical_id(data.get("beard", ""))
	looks.hair_color = Color.html(data.get("hair_color", DEFAULT_HAIR_COLOR))
	if data.get("body_hair_color", "") != "":
		looks.set_color("body_hair", Color.html(data.body_hair_color))
	return looks


## Why [param data] is not a valid appearance, or "".
static func dict_problem(data: Variant, slider_definitions: CharacterSliders = null,
		race_definitions: CharacterRaces = null) -> String:
	var definitions := slider_definitions if slider_definitions != null else CharacterSliders.get_default()
	var races := race_definitions if race_definitions != null else CharacterRaces.get_default()
	if not data is Dictionary:
		return "not an object"
	if not data.get("race") is String or not races.has_race(data.race):
		return "unknown race %s (expected one of %s)" % [JSON.stringify(data.get("race")), ", ".join(races.ids())]
	if not data.get("sliders") is Dictionary:
		return "\"sliders\" must be an object"
	for id: Variant in data.sliders:
		var value: Variant = data.sliders[id]
		if not (value is int or value is float):
			return "slider \"%s\" must be a number" % id
		var problem := value_problem(definitions, str(id), value, races, data.race)
		if problem != "":
			return problem
	var grown := races.is_grown(data.race)
	for field in ["skin_color", "eye_color"]:
		if grown and field == "skin_color" and not data.has(field):
			continue
		if not data.get(field) is String or not Color.html_is_valid(data[field]):
			return "\"%s\" must be a colour such as \"#a8603e\"" % field
	for kind in HairStyle.KINDS:
		var style: Variant = data.get(kind, "")
		if not style is String or (style != "" and not HairStyle.exists(style, kind)):
			return "\"%s\" must be \"\" or one of %s" % [kind, ", ".join(HairStyle.ids(kind))]
		if grown and style != "":
			return "race \"%s\" grows leaves, and has no \"%s\"" % [data.race, kind]
	if data.has("tree"):
		if not grown:
			return "race \"%s\" has no \"tree\"" % data.race
		if not data.tree is String or not DryadBody.kinds().has(data.tree):
			return "\"tree\" must be one of %s" % ", ".join(DryadBody.kinds().keys())
	if data.has("hair_color") and (not data.hair_color is String or not Color.html_is_valid(data.hair_color)):
		return "\"hair_color\" must be a colour such as \"#4a3324\""
	var body_hair: Variant = data.get("body_hair_color", "")
	if not body_hair is String or (body_hair != "" and not Color.html_is_valid(body_hair)):
		return "\"body_hair_color\" must be \"\" (as the hair) or a colour such as \"#4a3324\""
	return ""


## Why slider [param id] cannot be [param value] for race [param race_id]
## (in [param race_definitions], the default races if null), or "".
static func value_problem(definitions: CharacterSliders, id: String, value: float,
		race_definitions: CharacterRaces = null, race_id := DEFAULT_RACE) -> String:
	var races := race_definitions if race_definitions != null else CharacterRaces.get_default()
	var slider := definitions.get_slider(id)
	if slider.is_empty():
		return "unknown slider \"%s\"" % id
	if not races.applies(race_id, id):
		if races.has_race(race_id) and is_finite(value) and value == float(slider.default):
			return ""
		return "slider \"%s\" is not one of race \"%s\"'s sliders" % [id, race_id]
	var span := races.slider_range(race_id, id)
	if not is_finite(value) or value < span[0] or value > span[1]:
		return "slider \"%s\" is %s, outside %s..%s" % [id, _number(value), _number(span[0]), _number(span[1])] \
				+ ("" if span == PackedFloat64Array([slider.min, slider.max]) else " for race \"%s\"" % race_id)
	return ""


static func _number(value: float) -> String:
	return str(int(value)) if value == floorf(value) else str(value)


## An appearance of race [param race_id] with every slider it has at a
## random value in the race's range ([method randomize_sliders]), and a random skin, eye and hair colour.
static func random(rng: RandomNumberGenerator, race_id := DEFAULT_RACE,
		slider_definitions: CharacterSliders = null, race_definitions: CharacterRaces = null) -> CharacterAppearance:
	var looks := CharacterAppearance.new(slider_definitions, race_definitions)
	looks.race = race_id
	looks.randomize_sliders(rng)
	looks.randomize_colors(rng)
	return looks


## Whether slider [param slider] (a definition) is in [param group]: its
## own group, or a sub-group of it ("face" holds "face/eyes"). "" holds
## every slider.
static func in_group(slider: Dictionary, group: String) -> bool:
	return group == "" or slider.group == group or slider.group.begins_with(group + "/")


## Sets every slider of [param group] (every slider when "") that the race
## has to a random value anywhere in the race's range. One with "odds" is
## more often at its lowest than not, or a little above it: not everyone has
## scars.
func randomize_sliders(rng: RandomNumberGenerator, group := "") -> void:
	for slider in definitions.sliders:
		if in_group(slider, group) and races.applies(race, slider.id):
			var span := races.slider_range(race, slider.id)
			var share := rng.randf()
			if slider.has("odds"):
				share = share * share if rng.randf() < slider.odds else 0.0
			sliders[slider.id] = lerpf(span[0], span[1], share)


## Puts every slider of [param group] (every slider when "") back at the
## race's preset.
func reset_sliders(group := "") -> void:
	var preset: Dictionary = races.get_race(race).get("preset", {})
	for slider in definitions.sliders:
		if in_group(slider, group):
			if preset.has(slider.id):
				sliders[slider.id] = races.preset_value(race, slider.id)
			else:
				sliders.erase(slider.id)


## Whether every slider is at the race's preset.
func is_preset() -> bool:
	for slider in definitions.sliders:
		if get_value(slider.id) != races.preset_value(race, slider.id):
			return false
	return true


## A random skin colour (between two shades next to each other in [method skin_colors]), eye
## colour ([constant EYE_COLORS]) and hair colour ([constant HAIR_COLORS]).
## The body hair is as the hair.
func randomize_colors(rng: RandomNumberGenerator) -> void:
	var skins := skin_colors()
	var shade := rng.randf() * (skins.size() - 1)
	var step := mini(int(shade), skins.size() - 2)
	set_color("skin", skins[step].lerp(skins[step + 1], shade - step))
	eye_color = Color.html(EYE_COLORS[rng.randi_range(0, EYE_COLORS.size() - 1)])
	hair_color = Color.html(HAIR_COLORS[rng.randi_range(0, HAIR_COLORS.size() - 1)])
	reset_body_hair_color()


## Colour [param kind]: "skin", "eye", "hair" or "body_hair", which is the
## hair's when it has none of its own.
func get_color(kind: String) -> Color:
	match kind:
		"skin":
			return skin_color
		"eye":
			return eye_color
		"hair":
			return hair_color
		"body_hair":
			return body_hair_color if own_body_hair_color else hair_color
	push_error("CharacterAppearance: unknown colour \"%s\"" % kind)
	return skin_color


## Sets colour [param kind] ("skin", "eye", "hair" or "body_hair") to [param color], at
## the precision a save keeps (8 bits a channel, no alpha), so the look a
## save gives back is this one exactly. A skin becomes the nearest colour that the race can
## have (CharacterRaces.skin_within): a goblin's is a green.
func set_color(kind: String, color: Color) -> void:
	if kind == "skin":
		color = races.skin_within(race, color)
	var kept := Color.html(color.to_html(false))
	match kind:
		"skin":
			skin_color = kept
		"eye":
			eye_color = kept
		"hair":
			hair_color = kept
		"body_hair":
			own_body_hair_color = true
			body_hair_color = kept
		_:
			push_error("CharacterAppearance: unknown colour \"%s\"" % kind)


## Gives the body hair the colour of the hair.
func reset_body_hair_color() -> void:
	own_body_hair_color = false
	body_hair_color = Color.html(DEFAULT_HAIR_COLOR)


## A random hairstyle, and a beard or none, each with even odds: the
## styles are the same for every race (the creator has no guard rails).
func randomize_hair(rng: RandomNumberGenerator) -> void:
	var styles := HairStyle.ids("hair")
	hair = styles[rng.randi_range(0, styles.size() - 1)] if not styles.is_empty() else ""
	var beards := HairStyle.ids("beard")
	beard = beards[rng.randi_range(0, beards.size() - 1)] if not beards.is_empty() and rng.randf() < 0.5 else ""


## No hairstyle and no beard.
func reset_hair() -> void:
	hair = ""
	beard = ""


## The race's default skin colour, the default eye and hair colours, and body hair as the hair.
func reset_colors() -> void:
	skin_color = default_skin_color()
	eye_color = Color.html(DEFAULT_EYE_COLOR)
	hair_color = Color.html(DEFAULT_HAIR_COLOR)
	reset_body_hair_color()


## The skin colours the creator offers for this race: its own, or the shades from light to dark.
func skin_colors() -> PackedColorArray:
	var colors := PackedColorArray()
	for hex in races.skins_of(race):
		colors.append(Color.html(hex))
	return colors if colors.size() > 1 else swatches("skin")


## The colours the creator offers for [param which] ("skin", "eye",
## "hair" or "body_hair"), as Colors.
static func swatches(which: String) -> PackedColorArray:
	var hexes: Array[String] = []
	match which:
		"skin":
			hexes = SKIN_RANGE
		"eye":
			hexes = EYE_COLORS
		"hair", "body_hair":
			hexes = HAIR_COLORS
	var colors := PackedColorArray()
	for hex in hexes:
		colors.append(Color.html(hex))
	return colors


## Blend shape name -> weight, for every shape the sliders drive. A nose that would go into the upper lip
## is held up (CharacterNose).
func shape_weights() -> Dictionary:
	var weights := {}
	for slider in definitions.sliders:
		var driven := CharacterSliders.shape_weights(slider, get_value(slider.id))
		for shape: String in driven:
			weights[shape] = weights.get(shape, 0.0) + driven[shape]
	var larger := races.head_of(race) - 1.0
	if larger > 0.0:
		weights[LARGE_HEAD_SHAPE] = larger / (LARGE_HEAD - 1.0)
	if is_grown():
		weights.merge(DryadBody.shape_weights(self))
	CharacterNose.hold_up(weights)
	return weights


## Shapes [param model] (a base body instance) to this appearance: the
## blend-shape weights, the joints (and the skeleton's ToeGround, which
## keeps the feet and the toes out of the ground, #159, #164, and smaller
## planted feet on it, #168), the head
## size, the skin colour, what shows on the skin (CharacterSkin) and the eye
## colour, and puts on the hairstyle and the beard
## (CharacterHair) in the hair colour: their blend shapes take the same
## weights. Gear it wears
## follows (CharacterGear): a soft piece's blend shapes take the same weights,
## and the head piece and weapon are refitted. The colours are per-instance
## shader parameters, so they cost no material of their own and survive [method bake].
## Returns false (with an error) if the model is baked or has no skeleton.
func apply(model: Node) -> bool:
	var skeleton := _skeleton(model)
	if skeleton == null:
		push_error("CharacterAppearance: %s has no Skeleton3D" % model.name)
		return false
	if skeleton.get_meta(META_BAKED, false):
		push_error("CharacterAppearance: %s is baked; shape a fresh instance instead" % model.name)
		return false
	var weights := shape_weights()
	skeleton.set_meta(META_SIZE, size())
	skeleton.set_meta(META_HEAD, races.head_of(race))
	CharacterHair.dress(model, hair, beard, hair_color)
	DryadBody.dress(model, self)
	var meshes := _meshes(skeleton)
	for mesh in meshes:
		for shape: String in weights:
			var index := mesh.find_blend_shape_by_name(shape)
			if index >= 0:
				mesh.set_blend_shape_value(index, weights[shape])
		if mesh.name == SKIN_MESH:
			mesh.set_instance_shader_parameter(SKIN_TINT_PARAMETER, skin_color)
		elif mesh.name == EYE_MESH:
			mesh.set_instance_shader_parameter(EYE_COLOR_PARAMETER, eye_color)
	CharacterSkin.set_form(skeleton, self)
	CharacterSkin.set_marks(skeleton, self)
	_fit_skeleton(skeleton, meshes, weights)
	_fit_toe_ground(skeleton, meshes, weights)
	var bone_scale := 1.0
	for slider in definitions.sliders:
		if slider.has("bone"):
			var bone := skeleton.find_bone(slider.bone)
			if bone >= 0:
				var value := get_value(slider.id) * (races.head_of(race) if slider.bone == HEAD else 1.0)
				skeleton.set_bone_pose_scale(bone, Vector3.ONE * value)
				bone_scale = maxf(bone_scale, value)
	for mesh in meshes:
		mesh.extra_cull_margin = cull_margin(mesh.mesh, weights) * bone_scale
	skeleton.set_meta(META_WEIGHTS, weights)
	CharacterGear.refit(model)
	CharacterFace.refresh(skeleton)
	return true


## Applies this appearance to [param model], then replaces each of its
## blend-shaped meshes with a baked copy: the same skinning, materials and
## levels of detail, no blend shapes but the expressions'. Returns false if it
## could not apply.
func bake(model: Node) -> bool:
	if not apply(model):
		return false
	var skeleton := _skeleton(model)
	DryadBody.shed(skeleton)
	for mesh_instance in _meshes(skeleton):
		bake_mesh(mesh_instance)
	DryadBody.settle(skeleton, self)
	skeleton.set_meta(META_BAKED, true)
	CharacterFace.refresh(skeleton)
	return true


## Whether [param model] is baked ([method bake]): its shapes are fixed.
static func is_baked(model: Node) -> bool:
	var skeleton := _skeleton(model)
	return skeleton != null and skeleton.get_meta(META_BAKED, false)


## The blend-shape weights the last [method apply] set on [param model]:
## shape name -> weight; {} if none was applied.
static func applied_weights(model: Node) -> Dictionary:
	var skeleton := _skeleton(model)
	return skeleton.get_meta(META_WEIGHTS, {}) if skeleton != null else {}


## How far, at most, blend-shape weights [param weights] (shape name ->
## weight) move any vertex of [param mesh] from where it is unshaped.
##
## The renderer culls a skinned mesh by its bones' bounds, which the mesh
## keeps for its unshaped vertices: blend shapes do not move them. A shape
## that moves a whole part, as height does the eyes, brows and lashes (#53),
## leaves that part's bounds behind, and close up the camera can see the
## part while its bounds are out of view, so it is culled. [method apply]
## grows each live mesh's cull box by this much (its extra_cull_margin);
## a baked mesh ([method bake_mesh]) has bounds for its shaped vertices and
## needs none. The bound is each shape's furthest move times its weight,
## summed, so it may be larger than the true move but never smaller.
static func cull_margin(mesh: Mesh, weights: Dictionary) -> float:
	var array_mesh := mesh as ArrayMesh
	if array_mesh == null or array_mesh.get_blend_shape_count() == 0:
		return 0.0
	var reaches := shape_reaches(array_mesh)
	var margin := 0.0
	for shape: String in weights:
		margin += absf(weights[shape]) * reaches.get(shape, 0.0)
	return margin


## Shape name -> how far that blend shape, at weight 1, moves [param mesh]'s
## furthest vertex (over all its surfaces). Worked out once per mesh.
static func shape_reaches(mesh: ArrayMesh) -> Dictionary:
	if _reaches.has(mesh):
		return _reaches[mesh]
	var reaches := {}
	for surface in mesh.get_surface_count():
		var base: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		var shapes := mesh.surface_get_blend_shape_arrays(surface)
		for index in shapes.size():
			if ExpressionBake.is_expression(mesh.get_blend_shape_name(index)):
				continue
			# The shapes hold positions, not offsets, in both blend-shape modes.
			var moved: PackedVector3Array = shapes[index][Mesh.ARRAY_VERTEX]
			var furthest := 0.0
			for i in mini(moved.size(), base.size()):
				furthest = maxf(furthest, moved[i].distance_squared_to(base[i]))
			var shape := String(mesh.get_blend_shape_name(index))
			reaches[shape] = maxf(reaches.get(shape, 0.0), sqrt(furthest))
	_reaches[mesh] = reaches
	return reaches


## Replaces [param mesh_instance]'s mesh with a copy that has its current
## blend-shape mix baked in and no blend shapes, keeping its skinning,
## materials and levels of detail. A mesh without blend shapes is left
## alone; one with expression shapes keeps those ([method ExpressionBake.bake]).
## The copy knows where its vertices are on someone who stands ([method CharacterWetness.places]).
## The copy's bounds fit its shaped vertices, so the cull margin [method apply]
## gave the mesh is dropped.
static func bake_mesh(mesh_instance: MeshInstance3D) -> void:
	var source := mesh_instance.mesh as ArrayMesh
	if source == null or source.get_blend_shape_count() == 0:
		return
	if ExpressionBake.has_expressions(source):
		ExpressionBake.bake(mesh_instance)
		return
	var blended := mesh_instance.bake_mesh_from_current_blend_shape_mix()
	var baked := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := blended.surface_get_arrays(surface)
		var flags := 0
		var weights: Variant = arrays[Mesh.ARRAY_WEIGHTS]
		if weights != null and weights.size() == arrays[Mesh.ARRAY_VERTEX].size() * 8:
			flags |= Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		arrays[Mesh.ARRAY_CUSTOM0] = CharacterWetness.places(mesh_instance, source, arrays)
		if arrays[Mesh.ARRAY_CUSTOM0] != null:
			flags |= CharacterWetness.PLACES_FORMAT
		baked.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays, [],
				_lods(source, surface), flags)
		baked.surface_set_material(surface, source.surface_get_material(surface))
		baked.surface_set_name(surface, source.surface_get_name(surface))
	baked.resource_name = source.resource_name
	mesh_instance.mesh = baked
	mesh_instance.extra_cull_margin = 0.0


## The levels of detail of [param mesh]'s [param surface], as
## add_surface_from_arrays takes them: {edge length: indices}. The shapes do
## not change the topology, so the base body's simplified index lists still
## fit a shaped one.
static func _lods(mesh: ArrayMesh, surface: int) -> Dictionary:
	var data := RenderingServer.mesh_get_surface(mesh.get_rid(), surface)
	var index_count: int = data.get("index_count", 0)
	if index_count == 0:
		return {}
	var wide: bool = data.index_data.size() / index_count == 4
	var lods := {}
	for lod: Dictionary in data.get("lods", []):
		var bytes: PackedByteArray = lod.index_data
		var indices := PackedInt32Array()
		if wide:
			indices = bytes.to_int32_array()
		else:
			indices.resize(bytes.size() / 2)
			for i in indices.size():
				indices[i] = bytes.decode_u16(i * 2)
		lods[lod.edge_length] = indices
	return lods


## Moves the skeleton's joints to where the shapes put them. The manifest
## gives each shape's joint offsets in the mesh's space; each bone's mesh to
## skeleton mapping (its global rest times its bind pose, which the import's
## rest fixer made more than a translation) carries them into the
## skeleton's space. The rests' rotations stay, so the animations still fit;
## the bind poses are redone so the shaped mesh sits on the moved joints
## (but a mesh that rides the joints, [constant META_RIDES_JOINTS], keeps
## the unshaped body's, so the joints' moves carry it). A race's size ([method size_of])
## goes into the joints' places and into the bind poses, so the skeleton is in metres
## as it is seen and no bone has a scale of its own, while every mesh and blend shape
## stays as large as the base body's; the motion scale
## follows the hips' height above their parent, so the feet stay on the
## ground; and the legs' scales ([method leg_scales] and
## [method leg_length_scale]) are kept for the clips' ground speeds and the
## body's movement speed.
static func _fit_skeleton(skeleton: Skeleton3D, meshes: Array[MeshInstance3D], weights: Dictionary) -> void:
	if not skeleton.has_meta(META_ORIGINAL):
		var rests: Array[Transform3D] = []
		for bone in skeleton.get_bone_count():
			rests.append(skeleton.get_bone_rest(bone))
		var first_skin: Skin = null
		var eye_skin: Skin = null
		for mesh in meshes:
			if mesh.name == EYE_MESH:
				eye_skin = mesh.skin
			elif first_skin == null and mesh.skin != null and not mesh.get_meta(META_RIDES_JOINTS, false):
				first_skin = mesh.skin
		skeleton.set_meta(META_ORIGINAL, {"rests": rests, "skin": first_skin, "eye_skin": eye_skin,
				"motion_scale": skeleton.motion_scale})
	var original: Dictionary = skeleton.get_meta(META_ORIGINAL)
	var skin: Skin = original.skin
	if skin == null:
		return
	# The eyes' own skin names their two bones, the body's all the others.
	var eye_skin: Skin = original.eye_skin
	var skins: Array[Skin] = [skin]
	if eye_skin != null:
		skins.append(eye_skin)
	var count := skeleton.get_bone_count()
	var order := _parents_first(skeleton)
	var rests: Array[Transform3D] = original.rests
	var global_rests: Array[Transform3D] = []
	global_rests.resize(count)
	for bone in order:
		var parent := skeleton.get_bone_parent(bone)
		global_rests[bone] = rests[bone] if parent < 0 else global_rests[parent] * rests[bone]

	# Each bone's mesh-to-skeleton mapping at rest.
	var mappings: Array[Transform3D] = global_rests.duplicate()
	for each in skins:
		for bind in each.get_bind_count():
			var bone := _bind_bone(skeleton, each, bind)
			if bone >= 0:
				mappings[bone] = global_rests[bone] * each.get_bind_pose(bind)

	var offsets := _joint_offsets(skeleton, weights)
	var origins: Array[Vector3] = []
	origins.resize(count)
	for bone in order:
		var parent := skeleton.get_bone_parent(bone)
		if parent < 0:
			origins[bone] = global_rests[bone].origin + mappings[bone].basis * offsets[bone]
		else:
			origins[bone] = origins[parent] + (global_rests[bone].origin - global_rests[parent].origin) \
					+ mappings[parent].basis * (offsets[bone] - offsets[parent])
	var size := size_of(skeleton)
	var fitted: Array[Transform3D] = []
	fitted.resize(count)
	for bone in count:
		fitted[bone] = Transform3D(global_rests[bone].basis, origins[bone] * size)

	var fitted_skins := {}
	for each in skins:
		var fitted_skin: Skin = each.duplicate()
		for bind in each.get_bind_count():
			var bone := _bind_bone(skeleton, each, bind)
			if bone < 0:
				continue
			# The bone's mesh point (its joint) has moved by its offset; the new
			# mapping takes the moved joint to the moved origin.
			var joint := mappings[bone].affine_inverse() * global_rests[bone].origin + offsets[bone]
			var mapping := Transform3D(mappings[bone].basis, origins[bone] - mappings[bone].basis * joint)
			fitted_skin.set_bind_pose(bind, fitted[bone].affine_inverse() * mapping.scaled(Vector3.ONE * size))
		fitted_skins[each] = fitted_skin
	var riding := skin
	if size != 1.0:
		riding = skin.duplicate()
		for bind in skin.get_bind_count():
			riding.set_bind_pose(bind, skin.get_bind_pose(bind).scaled(Vector3.ONE * size))
	skeleton.set_meta(META_RIDING_SKIN, riding)
	for mesh in meshes:
		if mesh.get_meta(META_RIDES_JOINTS, false):
			mesh.skin = riding
		elif mesh.skin != null:
			mesh.skin = fitted_skins[eye_skin if mesh.name == EYE_MESH else skin]

	for bone in order:
		var parent := skeleton.get_bone_parent(bone)
		var rest := fitted[bone] if parent < 0 else fitted[parent].affine_inverse() * fitted[bone]
		skeleton.set_bone_rest(bone, rest)
		skeleton.set_bone_pose_position(bone, rest.origin)
	var lengths := _leg_lengths(skeleton, global_rests, origins)
	var now: Vector2 = lengths[0] * size
	var before: Vector2 = lengths[1]
	var valid := before.x > 0.0 and before.y > 0.0
	skeleton.set_meta(META_LEG_SCALES, now / before if valid else Vector2.ONE)
	skeleton.set_meta(META_LEG_LENGTH_SCALE,
			(now.x + now.y) / (before.x + before.y) if valid else 1.0)
	# The clips' hips position track sets the hips' position in their
	# parent's (Root's) space, times the motion scale. Some shapes move Root
	# up (the dwarf's by about 3 cm), and the hips' rest with it; the hips'
	# height above Root, not above the ground, is what the track has to
	# reach, or the body stands Root's move above the ground (#156).
	var hips := skeleton.find_bone(HIPS)
	if hips >= 0 and rests[hips].origin.y > 0.0:
		skeleton.motion_scale = original.motion_scale * skeleton.get_bone_rest(hips).origin.y / rests[hips].origin.y


## Puts a ToeGround on [param skeleton] (once) and fits it to the feet and
## the toes of its body's mesh, as [param weights] shape them. It runs on
## every body: the clips' toe-off puts the toes in the ground on legs
## shorter than the base body's (#159) and on bigger feet (#155), and the
## clips' raised heel puts a bigger foot's ball in it (#164), and a
## smaller foot's ball above it (#168); on the others it finds nothing
## to turn.
static func _fit_toe_ground(skeleton: Skeleton3D, meshes: Array[MeshInstance3D], weights: Dictionary) -> void:
	var original: Dictionary = skeleton.get_meta(META_ORIGINAL, {})
	var skin: Skin = original.get("skin")
	var body: MeshInstance3D = null
	for mesh in meshes:
		if mesh.name == SKIN_MESH:
			body = mesh
	if skin == null or body == null or not body.mesh is ArrayMesh:
		return
	var toes := skeleton.get_node_or_null(ToeGround.NODE) as ToeGround
	if toes == null:
		toes = ToeGround.new()
		toes.name = ToeGround.NODE
		skeleton.add_child(toes)
	toes.fit(skeleton, ToeGround.sole_points(skeleton, body, skin, weights, size_of(skeleton)))
	toes.active = true


## How large [param model]'s whole body is next to its meshes and blend shapes
## (CharacterRaces.size_of), as [method apply] left it; 1.0 for a model no
## appearance was applied to. The skeleton's own places are in metres already.
static func size_of(model: Node) -> float:
	var skeleton := _skeleton(model)
	return skeleton.get_meta(META_SIZE, 1.0) if skeleton != null else 1.0


## How much larger than its body [param model]'s head is by its race (CharacterRaces.head_of), without
## the head size slider.
static func race_head_of(model: Node) -> float:
	var skeleton := _skeleton(model)
	return skeleton.get_meta(META_HEAD, 1.0) if skeleton != null else 1.0


## How large [param model]'s head is next to its meshes: [method size_of] times the
## Head bone's scale.
static func head_size_of(model: Node) -> float:
	var skeleton := _skeleton(model)
	var head := skeleton.find_bone(HEAD) if skeleton != null else -1
	return size_of(model) * skeleton.get_bone_pose_scale(head).x if head >= 0 else 1.0


## Where the Head bone carries a point of a mesh that hangs on it alone, at rest: from the mesh's
## space into the skeleton's. [param rides_joints] as [constant META_RIDES_JOINTS] says: the mesh
## is where the unshaped body has its head.
static func on_head(model: Node, rides_joints := false) -> Transform3D:
	var skeleton := _skeleton(model)
	var head := skeleton.find_bone(HEAD) if skeleton != null else -1
	if head < 0:
		return Transform3D.IDENTITY
	var joint := skeleton.get_bone_global_rest(head).origin
	var modelled := joint - joint_move(model, HEAD) if rides_joints else joint / size_of(model)
	var scale := head_size_of(model)
	return Transform3D(Basis.from_scale(Vector3.ONE * scale), joint - modelled * scale)


## How long [param model]'s thighs (x) and shins (y) are next to the base
## body's, averaged over both legs, as [method apply] left its joints. A
## clip's stride, and so its ground speed, follows them
## (CharacterAnimations.ground_speed_on). Vector2.ONE for a model no
## appearance was applied to, or one with no skeleton.
static func leg_scales(model: Node) -> Vector2:
	var skeleton := _skeleton(model) if model != null else null
	return skeleton.get_meta(META_LEG_SCALES, Vector2.ONE) if skeleton != null else Vector2.ONE


## How long [param model]'s legs, hip to ankle, are next to the base body's,
## averaged over both legs, as [method apply] left its joints. A body
## moves at a speed that follows it ([method speed_scale]). 1.0 for a model
## no appearance was applied to, or one with no skeleton.
static func leg_length_scale(model: Node) -> float:
	var skeleton := _skeleton(model) if model != null else null
	return skeleton.get_meta(META_LEG_LENGTH_SCALE, 1.0) if skeleton != null else 1.0


## How fast [param model] moves next to the base body (#51, #103): the
## square root of its leg length relative to the base body's
## ([method leg_length_scale]). Bodies of one build but another size then
## move with gaits that look alike (the Froude rule), so shorter legs walk
## and sprint slower, and still step a little faster. The player
## (Player.body_speed_scale) and the NPCs (Npc.body_speed_scale) move at
## their base speeds times this. 1.0 for a model no appearance was applied
## to, or null.
static func speed_scale(model: Node) -> float:
	return sqrt(leg_length_scale(model))


## Both legs' thigh (x) and shin (y) lengths summed, from the joints' fitted
## positions and from their original ones: [now, before].
static func _leg_lengths(skeleton: Skeleton3D, original: Array[Transform3D], fitted: Array[Vector3]) -> Array[Vector2]:
	var now := Vector2.ZERO
	var before := Vector2.ZERO
	for chain in LEG_CHAINS:
		var joints: Array[int] = []
		for name: StringName in chain:
			joints.append(skeleton.find_bone(name))
		if joints.has(-1):
			continue
		now += Vector2(fitted[joints[0]].distance_to(fitted[joints[1]]),
				fitted[joints[1]].distance_to(fitted[joints[2]]))
		before += Vector2(original[joints[0]].origin.distance_to(original[joints[1]].origin),
				original[joints[1]].origin.distance_to(original[joints[2]].origin))
	return [now, before]


## Each bone's joint offset (mesh space) for these shape weights.
static func _joint_offsets(skeleton: Skeleton3D, weights: Dictionary) -> Array[Vector3]:
	var offsets: Array[Vector3] = []
	offsets.resize(skeleton.get_bone_count())
	offsets.fill(Vector3.ZERO)
	var manifest := manifest_shapes()
	for shape: String in weights:
		var weight: float = weights[shape]
		if weight == 0.0 or not manifest.has(shape):
			continue
		var bones: Dictionary = manifest[shape].bones
		for name: StringName in bones:
			var bone := skeleton.find_bone(name)
			if bone >= 0:
				offsets[bone] += bones[name] * weight
	return offsets


## How [param weights] (shape name -> weight) scale and move the cranium,
## beyond the head joint's own move (the manifest's head fits): {"scale":
## the factor about the neutral head joint, "offset": a Vector3 in the
## mesh's space}. A helmet follows it (CharacterGear).
static func head_fit(weights: Dictionary) -> Dictionary:
	var scale := 1.0
	var offset := Vector3.ZERO
	var manifest := manifest_shapes()
	for shape: String in weights:
		if manifest.has(shape) and manifest[shape].has("head"):
			scale += manifest[shape].head.scale * weights[shape]
			offset += manifest[shape].head.offset * weights[shape]
	return {"scale": scale, "offset": offset}


## The skin [param model]'s meshes had before the first [method apply]
## (the unshaped body's bind poses), or the body mesh's skin if none was
## applied; null if it has none.
static func original_skin(model: Node) -> Skin:
	var skeleton := _skeleton(model)
	if skeleton == null:
		return null
	if skeleton.has_meta(META_ORIGINAL):
		return skeleton.get_meta(META_ORIGINAL).skin
	var body := skeleton.find_child(SKIN_MESH, true, false) as MeshInstance3D
	return body.skin if body != null else null


## How high the crown of [param model]'s bare head is, in metres above its feet: a baked model's, as the
## box of one with live blend shapes holds all that they could do.
static func crown_of(model: Node) -> float:
	var body := model.find_child("Body", true, false) as MeshInstance3D if model != null else null
	return (on_head(model) * body.get_aabb()).end.y if body != null else 0.0


## Makes the cylinder or capsule of [param collision], which stands on the ground, as low as [param model] when
## that is lower, so that a gnome fits through a gnome's door (#384). Its width stays.
static func fit_collision(collision: CollisionShape3D, model: Node) -> void:
	var shape := collision.shape
	if not collision.has_meta(META_SHAPE_HEIGHT):
		collision.set_meta(META_SHAPE_HEIGHT, shape.height)
		# Each body has its own.
		shape = shape.duplicate()
		collision.shape = shape
	var highest: float = collision.get_meta(META_SHAPE_HEIGHT)
	var crown := crown_of(model)
	shape.height = minf(highest, crown + OVER_CROWN) if crown > 0.0 else highest
	collision.position.y = shape.height / 2.0


## The skin of a mesh that rides [param model]'s joints ([constant META_RIDES_JOINTS]): the
## unshaped body's, at the race's size.
static func riding_skin(model: Node) -> Skin:
	var skeleton := _skeleton(model)
	return skeleton.get_meta(META_RIDING_SKIN) if skeleton != null and skeleton.has_meta(META_RIDING_SKIN) else original_skin(model)


## How far the joints [method apply] fitted have moved [param bone]'s joint
## at rest (the skeleton's space), from where the unshaped body has it;
## Vector3.ZERO before the first apply, or for an unknown bone. A mesh that
## rides the joints ([constant META_RIDES_JOINTS]) sits where its shapes put
## it in its own space, moved by the joints that carry it.
static func joint_move(model: Node, bone_name: StringName) -> Vector3:
	var skeleton := _skeleton(model)
	if skeleton == null or not skeleton.has_meta(META_ORIGINAL):
		return Vector3.ZERO
	var bone := skeleton.find_bone(bone_name)
	if bone < 0:
		return Vector3.ZERO
	var rests: Array[Transform3D] = skeleton.get_meta(META_ORIGINAL).rests
	var original := Transform3D.IDENTITY
	var chain := bone
	while chain >= 0:
		original = rests[chain] * original
		chain = skeleton.get_bone_parent(chain)
	return skeleton.get_bone_global_rest(bone).origin - original.origin


## The build script's blend-shape manifest: shape name -> {"group": "body",
## "face" or "expression", "bones": {skeleton bone name: joint offset}, when
## the shape changes the cranium, "head": {"scale": its share, "offset":
## Vector3}, and when it changes how far the eyes are open, "lids": by what
## share (CharacterFace)}. Loaded once.
static func manifest_shapes() -> Dictionary:
	if not _manifest.is_empty():
		return _manifest
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	if not data is Dictionary or not data.get("shapes") is Dictionary:
		push_error("CharacterAppearance: cannot read %s" % MANIFEST_PATH)
		return _manifest
	var bone_map: BoneMap = load(BONE_MAP_PATH)
	for shape: String in data.shapes:
		var bones := {}
		for source: String in data.shapes[shape].bones:
			var offset: Array = data.shapes[shape].bones[source]
			var name := bone_map.find_profile_bone_name(source)
			bones[name if name != &"" else StringName(source)] = Vector3(offset[0], offset[1], offset[2])
		_manifest[shape] = {"group": data.shapes[shape].group, "bones": bones}
		if data.shapes[shape].has("lids"):
			_manifest[shape].lids = float(data.shapes[shape].lids)
		var head: Variant = data.shapes[shape].get("head")
		if head is Dictionary:
			_manifest[shape].head = {"scale": float(head.scale),
					"offset": Vector3(head.offset[0], head.offset[1], head.offset[2])}
	return _manifest


static func _bind_bone(skeleton: Skeleton3D, skin: Skin, bind: int) -> int:
	var bone := skin.get_bind_bone(bind)
	return bone if bone >= 0 else skeleton.find_bone(skin.get_bind_name(bind))


static func _parents_first(skeleton: Skeleton3D) -> Array[int]:
	var order: Array[int] = []
	var queue: Array[int] = []
	for bone in skeleton.get_parentless_bones():
		queue.append(bone)
	while not queue.is_empty():
		var bone: int = queue.pop_front()
		order.append(bone)
		for child in skeleton.get_bone_children(bone):
			queue.append(child)
	return order


static func _skeleton(model: Node) -> Skeleton3D:
	if model == null:
		return null
	if model is Skeleton3D:
		return model
	var found := model.find_children("*", "Skeleton3D", true, false)
	return found[0] if not found.is_empty() else null


static func _meshes(skeleton: Skeleton3D) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	for node in skeleton.find_children("*", "MeshInstance3D", true, false):
		meshes.append(node)
	return meshes
