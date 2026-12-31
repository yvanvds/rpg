class_name FireLight
extends OmniLight3D
## The light that the burning bush throws round it (#459; docs/design/trees-and-foliage.md, "The trees that mages made"): it flickers without end and never twice alike, moves with its flames, and
## throws the shadows of who stands there. By day the sun leaves little of it.
##
## [member burns] has the flames and the light rise and sink together: for what the bush feels, once it talks (#462).

const FIRE := preload("res://scenes/world/bush_fire.gdshader")
const HALO := preload("res://scenes/world/halo.gdshader")
## The flames and their shine are drawn after the water, or the sea on the horizon hides what is before it; and before the low clouds.
const AFTER_WATER := 3
## Metres above its foot, how far it reaches, and how strong it is, for a bush of size 1.
const HIGH := 2.0
const REACH := 17.0
const STRENGTH := 5.0
## What is left of it by day.
const BY_DAY := 0.25
## Metres from the camera from which on it is less, and over how many of them; and between which its shadows go.
const LESS_FROM := 400.0
const LESS_OVER := 250.0
const SHADOWS := Vector2(70.0, 110.0)
## How much of it comes and goes, and how many metres it moves.
const FLICKERS := 0.3
const MOVES := 0.07

## How high it burns: 1 is as it is by itself, 0 is out.
var burns := 1.0:
	set(value):
		burns = value
		if _flames != null:
			_flames.set_shader_parameter(&"burns", burns)

var _flames: ShaderMaterial
var _noise := FastNoiseLite.new()
var _foot := Vector3.ZERO
var _size := 1.0
var _time := 0.0


## The light of a thing with that [param mesh], that stands at [param stands]; or null when there is no fire in it.
static func of(mesh: Mesh, stands := Transform3D.IDENTITY) -> FireLight:
	var flames: ShaderMaterial
	for surface in mesh.get_surface_count():
		var material := mesh.surface_get_material(surface) as ShaderMaterial
		if material != null and material.shader in [FIRE, HALO]:
			material.render_priority = AFTER_WATER
			if material.shader == FIRE:
				flames = material
	if flames == null:
		return null
	var light := FireLight.new()
	light._flames = flames
	light._foot = stands.origin
	light._size = stands.basis.get_scale().y
	light._set_up()
	return light


func _set_up() -> void:
	name = "FireLight"
	light_color = Color(1.0, 0.64, 0.3)
	omni_range = REACH * _size
	omni_attenuation = 1.1
	light_specular = 0.3
	light_size = 0.25
	shadow_enabled = true
	shadow_bias = 0.06
	ListShadows.have_near(self)
	distance_fade_enabled = true
	distance_fade_begin = LESS_FROM
	distance_fade_length = LESS_OVER
	# The shadows go by themselves (_fade_shadows): with this they would go over as many metres as the light does.
	distance_fade_shadow = LESS_FROM + LESS_OVER
	_noise.frequency = 1.0
	_noise.fractal_octaves = 3
	_process(0.0)


func _exit_tree() -> void:
	burns = 1.0


func _process(delta: float) -> void:
	_time += delta
	_fade_shadows()
	var flickers := 1.0 + FLICKERS * (1.4 * _noise.get_noise_1d(_time * 2.6) + 0.5 * _noise.get_noise_1d(200.0 + _time * 9.0))
	light_energy = STRENGTH * burns * flickers * lerpf(1.0, BY_DAY, SunCycle.shown_twilight)
	position = _foot + Vector3(_noise.get_noise_1d(50.0 + _time * 1.9), HIGH * lerpf(0.7, 1.0, minf(burns, 1.0)) + 1.5 * MOVES * _noise.get_noise_1d(90.0 + _time * 2.3), _noise.get_noise_1d(130.0 + _time * 1.7)) * Vector3(MOVES, 1.0, MOVES) * _size


## Shadows are dear: what stands near is drawn six times more for them, however little one sees of them (#522).
func _fade_shadows() -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return
	shadow_opacity = 1.0 - smoothstep(SHADOWS.x, SHADOWS.y, camera.global_position.distance_to(global_position))
	shadow_enabled = shadow_opacity > 0.0
