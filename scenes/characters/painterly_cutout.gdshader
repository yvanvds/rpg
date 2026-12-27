// Eyebrows and eyelashes: cards with an alpha mask, blended over the skin, which keeps lines that are
// thinner than a pixel. See painterly.gdshaderinc.
shader_type spatial;
render_mode cull_disabled, depth_draw_never;

#include "res://scenes/characters/painterly.gdshaderinc"
#include "res://scenes/shaders/in_water.gdshaderinc"

// From a little way off a hair is thinner than a pixel and grows faint: this much thicker, it stays a line.
uniform float thicker : hint_range(1.0, 4.0) = 1.0;
varying float mirrored;
varying vec3 sky_tint;

void fragment() {
	vec4 albedo = painterly_albedo(UV);
	// The view under water leaves out what is see-through (#296).
	vec3 through = in_water(VERTEX);
	ALBEDO = albedo.rgb * through;
	EMISSION = water_light * (1.0 - through);
	ALPHA = min(albedo.a * thicker, 1.0);
	ROUGHNESS = 0.8;
	mirrored = 0.2;
	SPECULAR = mirrored;
	AO = sky_open;
	sky_tint = vec3(1.0);
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
