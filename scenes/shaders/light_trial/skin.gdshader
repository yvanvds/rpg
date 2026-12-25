// Skin in the trial of a smoother light (#284): the Body, the Face and the inside of the Mouth.
// Everything a character sets on painterly.gdshader (its tint, the zones its gear hides) works
// on this one too. See smooth_light.gdshaderinc.
shader_type spatial;

#define PAINTERLY_OWN_LIGHT
#include "res://scenes/characters/painterly.gdshaderinc"
#include "res://scenes/shaders/light_trial/smooth_light.gdshaderinc"

uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform sampler2D roughness_texture : hint_default_white, filter_linear_mipmap_anisotropic;
uniform float roughness : hint_range(0.0, 1.0) = 1.0;
// 0.5 mirrors 4% of what falls straight on it, as skin about does.
uniform float mirror : hint_range(0.0, 1.0) = 0.3;
// How far the light spreads under the skin (a screen effect of the engine).
uniform float under_skin : hint_range(0.0, 1.0) = 0.2;
varying float mirrored;

void fragment() {
	if (painterly_hidden()) {
		discard;
	}
	ALBEDO = painterly_albedo(UV).rgb;
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
	ROUGHNESS = texture(roughness_texture, UV).g * roughness;
	// A crease mirrors less of the sky.
	mirrored = mirror * mix(0.4, 1.0, painted_ao);
	SPECULAR = mirrored;
	SSS_STRENGTH = under_skin;
}

#include "res://scenes/shaders/light_trial/surface_light.gdshaderinc"
