// The knot on top of a lamp tree (#458; docs/design/trees-and-foliage.md, "The trees that mages made"): smooth, pale wood by day, with a trace of light in it, and after dusk a warm and steady
// lamp. The light is within: strongest where one looks straight in, and held back by the grain that winds up it. scenes/world/lamp_halo.gdshader draws the shine round it.
//
// tools/render_tree_pictures.gd puts it in the pictures from afar, and tree_far.gdshader has it glow there.
shader_type spatial;

#include "res://scenes/shaders/painterly_light.gdshaderinc"
#include "res://scenes/world/lamp_light.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.45;
uniform float mirror : hint_range(0.0, 1.0) = 0.5;
uniform vec4 glow_color : source_color = vec4(1.0, 0.72, 0.36, 1.0);
uniform float glow_strength : hint_range(0.0, 20.0) = 4.0;
// How much of it is there by day.
uniform float trace : hint_range(0.0, 1.0) = 0.05;
// 1 for the one that got it the wrong way round (#466): it shines by day, and is dark at night.
uniform float by_day : hint_range(0.0, 1.0) = 0.0;

varying flat float lit;
varying float mirrored;
varying vec3 sky_tint;

void vertex() {
	sky_open = canopy_open((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
	float now = lamp_lit(MODEL_MATRIX[3].xz, twilight);
	lit = mix(trace, 1.0, mix(now, 1.0 - now, by_day));
}

void fragment() {
	// Along the furrows, which wind up it.
	vec2 at = vec2(UV.x + 0.3 * UV.y, UV.y);
	vec3 wood = texture(albedo_texture, at * vec2(1.0, 0.35)).rgb;
	ALBEDO = wood * tint.rgb;
	METALLIC = 0.0;
	ROUGHNESS = roughness;
	sky_tint = vec3(1.0);
	AO = sky_open;
	mirrored = mirror;
	SPECULAR = mirrored;
	float straight = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float grain = smoothstep(0.1, 0.75, dot(wood, vec3(0.333)));
	EMISSION = glow_color.rgb * mix(vec3(1.0), vec3(1.0, 0.8, 0.55), 1.0 - straight) * (glow_strength * lit * mix(0.45, 1.0, straight) * mix(0.55, 1.0, grain));
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
