class_name HearthFire
extends Node3D
## The fire in a hearth of a [House] (#492; docs/design/houses.md): its flames, which are those of the burning bush made small, and the light that it throws into the room, which flickers without end
## and never twice alike, and moves a little, and with it the shadows. It stands on the floor of the hearth and looks into the room along +Z.

## Where its light comes from: over the logs and a little before them, or the hearth would throw a shadow over all the room.
const LIGHT_AT := Vector3(0.0, 0.55, 0.3)
const REACH := 11.0
const STRENGTH := 3.2
## How much of it comes and goes, and how many metres it moves.
const FLICKERS := 0.22
const MOVES := 0.035
## From so many metres it throws no shadows, and from so many it begins to go.
const SHADOWS := 30.0
const GONE := 90.0

## How large a fire it is: one for a small room is smaller.
@export var strength := 1.0
## From how far it lights nothing any more, and over how many metres it goes out before that. Till then it has its shadows, if that is not past [constant SHADOWS].
var gone := GONE * 1.4
var fades := GONE * 0.4

## How high it burns: 1 is a good fire, 0 is out.
var burns := 0.0:
	set(value):
		burns = value
		visible = burns > 0.0

var _light: OmniLight3D
var _flames: ShaderMaterial
var _noise := FastNoiseLite.new()
var _time := 0.0


func _ready() -> void:
	_noise.frequency = 1.0
	_noise.fractal_octaves = 3
	_noise.seed = hash(global_position.snappedf(0.1))
	_light = OmniLight3D.new()
	_light.name = "Light"
	_light.light_color = Color(1.0, 0.6, 0.29)
	_light.omni_range = REACH
	_light.omni_attenuation = 1.0
	_light.light_specular = 0.3
	_light.light_size = 0.12
	_light.shadow_enabled = true
	_light.shadow_bias = 0.05
	ListShadows.leave_out(_light)
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = gone - fades
	_light.distance_fade_length = fades
	_light.distance_fade_shadow = minf(gone, SHADOWS)
	_light.position = LIGHT_AT
	add_child(_light)
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Each house has its fires at its own hour.
		_flames = (mesh.mesh.surface_get_material(0) as ShaderMaterial).duplicate()
		mesh.material_override = _flames
	visible = burns > 0.0


## How much of its light there is just now, about 1.
func flickers() -> float:
	return 1.0 + FLICKERS * (1.4 * _noise.get_noise_1d(_time * 2.6) + 0.5 * _noise.get_noise_1d(200.0 + _time * 9.0))


func _process(delta: float) -> void:
	_time += delta
	if burns <= 0.0:
		return
	_light.light_energy = STRENGTH * strength * burns * flickers()
	_light.position = LIGHT_AT + MOVES * Vector3(_noise.get_noise_1d(50.0 + _time * 1.9), _noise.get_noise_1d(90.0 + _time * 2.3), _noise.get_noise_1d(130.0 + _time * 1.7))
	if _flames != null:
		_flames.set_shader_parameter(&"burns", 0.3 + 0.7 * burns)
