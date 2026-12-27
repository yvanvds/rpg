// The inside of the Mouth, cut away in the body zones the character's gear hides. The skin has
// painterly_skin.gdshader. See painterly.gdshaderinc.
shader_type spatial;

#include "res://scenes/characters/painterly.gdshaderinc"

uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform sampler2D roughness_texture : hint_default_white, filter_linear_mipmap_anisotropic;
uniform float roughness : hint_range(0.0, 1.0) = 1.0;
// 0.5 mirrors 4% of what falls straight on it; skin does a little less.
uniform float mirror : hint_range(0.0, 1.0) = 0.36;
// How far the light spreads under the skin (a screen effect of the engine).
uniform float under_skin : hint_range(0.0, 1.0) = 0.2;
varying float mirrored;
varying vec3 sky_tint;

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
	AO = sky_open;
	SSS_STRENGTH = under_skin;
	sky_tint = vec3(1.0);
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
