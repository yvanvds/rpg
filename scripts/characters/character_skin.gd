class_name CharacterSkin
extends RefCounted
## What shows on a character's skin beside its colour (docs/design/player-character.md, "The skin"; #301): the
## form of its muscles and bones, which follows the sliders, and the traces that the world leaves on it.
##
## Both are parameters of each instance of scenes/characters/painterly_skin.gdshader, on the Body and, once
## the character is baked, on its Face. CharacterAppearance sets the form.
##
## [codeblock]
## CharacterSkin.set_trace(model, CharacterSkin.WET, 1.0)   # just out of the water
## [/codeblock]

## The shader's parameters.
const FORM_PARAMETER := &"body_form"
const TRACES_PARAMETER := &"traces"
## The traces, by their place in the parameter. Each goes from 0 (none) to 1.
enum {WET, MUD, SUNBURN, COLD}
const TRACE_COUNT := 4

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
	var shows := form(looks.get_value("muscle"), looks.get_value("weight"))
	for mesh in _skins(model):
		mesh.set_instance_shader_parameter(FORM_PARAMETER, Vector4(shows.x, shows.y, 0.0, 0.0))


## Leaves [param amount] (0 to 1) of [param trace] ([constant WET], [constant MUD], [constant SUNBURN] or
## [constant COLD]) on the skin of [param model].
static func set_trace(model: Node, trace: int, amount: float) -> void:
	for mesh in _skins(model):
		var traces := _traces(mesh)
		traces[trace] = clampf(amount, 0.0, 1.0)
		mesh.set_instance_shader_parameter(TRACES_PARAMETER, traces)


## How much of [param trace] is on the skin of [param model].
static func get_trace(model: Node, trace: int) -> float:
	var skins := _skins(model)
	return _traces(skins[0])[trace] if not skins.is_empty() else 0.0


static func _traces(mesh: MeshInstance3D) -> Vector4:
	var traces: Variant = mesh.get_instance_shader_parameter(TRACES_PARAMETER)
	return traces if traces is Vector4 else Vector4.ZERO


## The meshes of [param model] that are skin: the Body, and the Face of a baked one.
static func _skins(model: Node) -> Array[MeshInstance3D]:
	var skins: Array[MeshInstance3D] = []
	for part: String in [CharacterAppearance.SKIN_MESH, ExpressionBake.FACE_MESH]:
		for mesh in model.find_children(part, "MeshInstance3D", true, false):
			skins.append(mesh)
	return skins
