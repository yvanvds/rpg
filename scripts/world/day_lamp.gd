class_name DayLamp
extends RestPlant
## The lamp tree of the Nearly Garden (#466; docs/design/trees-and-foliage.md, "The Nearly Garden"): it is as those by the roads are, but its knot shines by day and is dark at night. On its trunk hangs a lantern, for the
## night. It has a light of its own, because [EmberLights] and [LampGlow] know only what comes on at dusk.

const KIND := "failed_lamp"
const HALO := preload("res://scenes/world/lamp_halo.gdshader")
const WARM := Color(1.0, 0.74, 0.4)
## How far its light reaches and how strong it is, by day: against the sun it needs to be far stronger than that of the others.
const LIGHT := Vector2(7.0, 26.0)
## How strong the shine round its knot is, how wide, in metres, and where that is gone.
const SHINE := 1.5
const WIDE := 1.25
const ENDS := Vector2(140.0, 200.0)

var _light: OmniLight3D


func _begin(_how: Dictionary) -> void:
	var knot: Vector3 = _shape.get_meta(&"knot")
	_light = OmniLight3D.new()
	_light.light_color = WARM
	_light.position = knot
	_light.omni_range = LIGHT.x
	_light.omni_attenuation = 1.3
	_light.shadow_enabled = false
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 50.0
	_light.distance_fade_length = 20.0
	add_child(_light)
	var material := ShaderMaterial.new()
	material.shader = HALO
	material.set_shader_parameter(&"by_day", 1.0)
	material.set_shader_parameter(&"strength", SHINE)
	material.set_shader_parameter(&"wide", WIDE)
	material.set_shader_parameter(&"ends", ENDS)
	var quad := QuadMesh.new()
	quad.material = material
	var glow := MeshInstance3D.new()
	glow.name = "Shine"
	glow.mesh = quad
	glow.position = knot
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	glow.custom_aabb = AABB(-Vector3.ONE * 2.0, Vector3.ONE * 4.0)
	add_child(glow)
	_process(0.0)


## How much it is lit now, 0 to 1.
func lit() -> float:
	return 1.0 - LampGlow.lit(position, SunCycle.shown_twilight)


func _process(_delta: float) -> void:
	_light.light_energy = LIGHT.y * lit()
	_light.visible = _light.light_energy > 0.01
