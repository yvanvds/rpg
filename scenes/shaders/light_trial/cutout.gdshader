// Brows and lashes in the trial of a smoother light (#284): painterly_cutout.gdshader in the
// smooth light, their edges smoothed by MSAA as the hair's are. See smooth_light.gdshaderinc.
shader_type spatial;
render_mode cull_disabled, alpha_to_coverage;

#define PAINTERLY_OWN_LIGHT
#include "res://scenes/characters/painterly.gdshaderinc"
#include "res://scenes/shaders/light_trial/smooth_light.gdshaderinc"

uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.35;
varying float mirrored;
// 1 without MSAA: then the edges are cut hard, as they were.
global uniform int msaa_samples;

void fragment() {
	vec4 albedo = painterly_albedo(UV);
	ALBEDO = albedo.rgb;
	// A lash is thinner than a pixel from a little way off: drawn a little thicker, it stays a
	// line and does not break up into dots.
	ALPHA = min(albedo.a * 1.8, 1.0);
	ALPHA_SCISSOR_THRESHOLD = msaa_samples < 2 ? alpha_cutoff : 0.1;
	ALPHA_ANTIALIASING_EDGE = msaa_samples < 2 ? -0.5 : alpha_cutoff;
	ALPHA_TEXTURE_COORDINATE = vec2(0.0);
	ROUGHNESS = 0.8;
	mirrored = 0.2;
	SPECULAR = mirrored;
}

#include "res://scenes/shaders/light_trial/surface_light.gdshaderinc"
