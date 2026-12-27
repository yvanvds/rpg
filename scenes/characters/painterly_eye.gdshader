// The eyes: wet, so that they mirror the sky and the lamps, with the irises coloured. The eye texture's
// irises are grey (tools/blender/build_base_body.py), and the iris mask (white on the irises) lets the
// character's eye colour multiply them alone, not the whites. CharacterAppearance sets the eye colour
// per instance, so every character shares the one material. See painterly.gdshaderinc.
shader_type spatial;

#include "res://scenes/characters/painterly.gdshaderinc"

uniform sampler2D iris_mask : hint_default_black, filter_linear;
// The eye colour; the default is CharacterAppearance.DEFAULT_EYE_COLOR.
instance uniform vec4 eye_color : source_color = vec4(0.419608, 0.290196, 0.168627, 1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.12;
// How much of their own light the irises have: a dryad's glow a little.
uniform float glow : hint_range(0.0, 2.0) = 0.0;
// The whites are not white: they lie in the shade of the lids.
uniform vec4 whites : source_color = vec4(0.86, 0.82, 0.79, 1.0);
varying float mirrored;
varying vec3 sky_tint;

void fragment() {
	float iris = texture(iris_mask, UV).r;
	ALBEDO = painterly_albedo(UV).rgb * mix(whites.rgb, eye_color.rgb, iris);
	EMISSION = eye_color.rgb * iris * painterly_albedo(UV).rgb * glow;
	ROUGHNESS = roughness;
	mirrored = 0.5;
	// The lids and lashes keep most of the sky off them, but not a lamp's or the sun's spark.
	SPECULAR = 0.22;
	sky_tint = vec3(1.0);
	AO = 0.6 * sky_open;
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
