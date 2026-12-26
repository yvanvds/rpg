class_name CharacterSkin
extends RefCounted
## What shows on a character's skin beside its colour (docs/design/player-character.md, "The skin"; #301, #360): the
## form of its muscles and bones, which follows the sliders, its age, freckles, moles, scars and body hair, which are
## sliders of their own, and the traces that the world leaves on it. Water is not one of them: that is on the hair and
## the gear too ([CharacterWetness]).
##
## All are parameters of each instance of scenes/characters/painterly_skin.gdshader, on the Body and, once
## the character is baked, on its Face. CharacterAppearance sets the form and the marks.
##
## [codeblock]
## CharacterSkin.set_trace(model, CharacterSkin.COLD, 1.0)
## [/codeblock]

## The shader's parameters.
const FORM_PARAMETER := &"body_form"
const TRACES_PARAMETER := &"traces"
const MARKS_PARAMETER := &"skin_marks"
const SCARS_PARAMETER := &"skin_scars"
const HAIR_PARAMETER := &"body_hair"
const HAIR_COLOR_PARAMETER := &"body_hair_color"
## All of them: a face that is split off its body takes them along (ExpressionBake).
const PARAMETERS: Array[StringName] = [FORM_PARAMETER, TRACES_PARAMETER, MARKS_PARAMETER, SCARS_PARAMETER,
		HAIR_PARAMETER, HAIR_COLOR_PARAMETER]
## The traces, by their place in the parameter. Each goes from 0 (none) to 1.
enum {MUD, SUNBURN, COLD}

## The sliders of data/characters/sliders.json that show on the skin, beside [constant SCARS]. The first
## goes into the form's parameter, the next four are the marks and the last three the hair, in the order of
## the shader's numbers.
const AGE := "age"
const MARKS: Array[String] = ["freckles_face", "freckles_body", "moles", "moles_where"]
const BODY_HAIR: Array[String] = ["body_hair_chest", "body_hair_arms", "body_hair_legs"]
## The scars, by their number in skin_where.png, from 1 on: SCARS in tools/blender/skin_marks.py. Each slider
## says how clear the scar is.
const SCARS: Array[String] = ["scar_brow", "scar_nose", "scar_cheek", "scar_lip", "scar_throat", "scar_shoulder",
		"scar_side", "scar_back", "scar_forearm", "scar_hand", "scar_shin"]
## The shader gets this many scars in one number, in this many steps each.
const SCARS_PACKED := 7
const SCAR_STEPS := 15
## How much more of the bones, sinews and veins shows on someone old and not heavy.
const BONE_OLD := 0.30

## How much of the muscles shows on the base body, and on one with the muscle slider at 1 and at -1.
const MUSCLE := 0.30
const MUSCLE_STRONG := 1.0
const MUSCLE_WEAK := 0.08
## How much more of them shows on a body as thin as can be, and how much less on one as heavy.
const MUSCLE_LEAN := 0.25
const MUSCLE_HEAVY := 0.85
## The same for the bones.
const BONE := 0.32
const BONE_LEAN := 1.0
const BONE_HEAVY := 0.0
## How much less of the bones shows under all the muscles there can be.
const BONE_UNDER_MUSCLE := 0.3


## How much of the muscles (x) and of the bones (y) shows at these values of the muscle and the weight slider.
static func form(muscle: float, weight: float) -> Vector2:
	var strong := lerpf(MUSCLE, MUSCLE_STRONG if muscle > 0.0 else MUSCLE_WEAK, minf(absf(muscle), 1.0))
	strong *= 1.0 - MUSCLE_HEAVY * smoothstep(0.0, 1.0, weight) + MUSCLE_LEAN * clampf(-weight, 0.0, 1.0)
	var bones := lerpf(BONE, BONE_HEAVY if weight > 0.0 else BONE_LEAN, minf(absf(weight), 1.0))
	bones *= 1.0 - BONE_UNDER_MUSCLE * clampf(muscle, 0.0, 1.0)
	return Vector2(minf(strong, 1.0), bones)


## Shows the form of [param looks] on [param model].
static func set_form(model: Node, looks: CharacterAppearance) -> void:
	var weight := looks.get_value("weight")
	var age := looks.get_value(AGE)
	var shows := form(looks.get_value("muscle"), weight)
	shows.y = minf(shows.y + BONE_OLD * age * (1.0 - clampf(weight, 0.0, 1.0)), 1.0)
	for mesh in _skins(model):
		mesh.set_instance_shader_parameter(FORM_PARAMETER, Vector4(shows.x, shows.y, age, 0.0))


## Shows the freckles, moles, scars and body hair of [param looks] on [param model].
static func set_marks(model: Node, looks: CharacterAppearance) -> void:
	var marks := Vector4.ZERO
	for i in MARKS.size():
		marks[i] = looks.get_value(MARKS[i])
	var hair := Vector4.ZERO
	for i in BODY_HAIR.size():
		hair[i] = looks.get_value(BODY_HAIR[i])
	var amounts := PackedFloat64Array()
	for scar in SCARS:
		amounts.append(looks.get_value(scar))
	var scars := pack_scars(amounts)
	for mesh in _skins(model):
		mesh.set_instance_shader_parameter(MARKS_PARAMETER, marks)
		mesh.set_instance_shader_parameter(SCARS_PARAMETER, scars)
		mesh.set_instance_shader_parameter(HAIR_PARAMETER, hair)
		mesh.set_instance_shader_parameter(HAIR_COLOR_PARAMETER, looks.get_color("body_hair"))


## How clear each scar is, 0 to 1 in the order of [constant SCARS], as the shader reads it: 4 bits for each,
## [constant SCARS_PACKED] to a number. The least amount above 0 still shows.
static func pack_scars(amounts: PackedFloat64Array) -> Vector2i:
	var packed := Vector2i.ZERO
	for i in amounts.size():
		packed[i / SCARS_PACKED] |= ceili(clampf(amounts[i], 0.0, 1.0) * SCAR_STEPS) << (4 * (i % SCARS_PACKED))
	return packed


## Leaves [param amount] (0 to 1) of [param trace] ([constant MUD], [constant SUNBURN] or [constant COLD]) on the skin of [param model].
static func set_trace(model: Node, trace: int, amount: float) -> void:
	for mesh in _skins(model):
		var traces := _traces(mesh)
		traces[trace] = clampf(amount, 0.0, 1.0)
		mesh.set_instance_shader_parameter(TRACES_PARAMETER, traces)


## How much of [param trace] is on the skin of [param model].
static func get_trace(model: Node, trace: int) -> float:
	var skins := _skins(model)
	return _traces(skins[0])[trace] if not skins.is_empty() else 0.0


static func _traces(mesh: MeshInstance3D) -> Vector3:
	var traces: Variant = mesh.get_instance_shader_parameter(TRACES_PARAMETER)
	return traces if traces is Vector3 else Vector3.ZERO


## The meshes of [param model] that are skin: the Body, and the Face of a baked one.
static func _skins(model: Node) -> Array[MeshInstance3D]:
	var skins: Array[MeshInstance3D] = []
	for part: String in [CharacterAppearance.SKIN_MESH, ExpressionBake.FACE_MESH]:
		for mesh in model.find_children(part, "MeshInstance3D", true, false):
			skins.append(mesh)
	return skins
