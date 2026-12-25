// The eyes in the trial of a smoother light (#284): painterly_eye.gdshader's colours, wet, so
// that they mirror the sky and the lamps, and darker towards the lids. See
// smooth_light.gdshaderinc.
shader_type spatial;

#define PAINTERLY_OWN_LIGHT
#include "res://scenes/characters/painterly.gdshaderinc"
#include "res://scenes/shaders/light_trial/smooth_light.gdshaderinc"

uniform sampler2D iris_mask : hint_default_black, filter_linear;
instance uniform vec4 eye_color : source_color = vec4(0.419608, 0.290196, 0.168627, 1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.12;
// The whites are not white: they lie in the shade of the lids.
uniform vec4 whites : source_color = vec4(0.86, 0.82, 0.79, 1.0);
varying float mirrored;

void fragment() {
	float iris = texture(iris_mask, UV).r;
	ALBEDO = painterly_albedo(UV).rgb * mix(whites.rgb, eye_color.rgb, iris);
	ROUGHNESS = roughness;
	mirrored = 0.5;
	// The lids and lashes keep most of the sky off them, but not a lamp's or the sun's spark.
	SPECULAR = 0.22;
}

#include "res://scenes/shaders/light_trial/surface_light.gdshaderinc"
