// A dryad's leaves (docs/design/dryads.md; #385), of any kind of tree, in any season, as DryadBody sets them per
// instance. The vertex colour, from tools/blender/build_dryad.py: how much light comes there (r), which tone (g), how
// leafy a dryad must be to have this leaf (b), and how far this end of it moves (a).
shader_type spatial;
render_mode cull_disabled;

#include "res://scenes/shaders/painterly_light.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
// The kinds beside each other in the picture.
uniform float kinds = 4.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.62;
uniform vec4 backlight_color : source_color = vec4(0.85, 1.0, 0.45, 1.0);
uniform float backlight_strength : hint_range(0.0, 1.0) = 0.35;
// How far the tip of a leaf goes, in metres, in a fair wind; a little of it is its own, as it lives.
uniform float sway : hint_range(0.0, 0.05) = 0.010;
instance uniform vec4 leaf_color : source_color, instance_index(2) = vec4(0.3, 0.45, 0.16, 1.0);
// Its place on the picture, how leafy the dryad is, and the season: 0 spring, 0.5 summer, 1 autumn.
instance uniform vec3 leaf_growth : instance_index(3) = vec3(0.0, 0.5, 0.5);
global uniform float wind_bends;
varying float mirrored;

void vertex() {
	if (COLOR.b > leaf_growth.y || leaf_growth.y <= 0.0) {
		// It has not grown: all of it in one point.
		VERTEX = vec3(0.0);
	} else {
		float own = COLOR.g * 40.0 + COLOR.b * 23.0;
		float at = TIME * 1.6 + own;
		vec3 way = vec3(sin(at) + 0.5 * sin(at * 2.7 + 1.0), 0.6 * sin(at * 1.4 + 2.0), cos(at * 0.8) + 0.4 * sin(at * 3.1));
		VERTEX += way * (sway * (0.35 + 0.65 * wind_bends) * COLOR.a);
	}
	UV.x = (UV.x + leaf_growth.x) / kinds;
	sky_open = canopy_open((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec4 texel = texture(albedo_texture, UV);
	ALPHA = texel.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	// They turn one by one: some are ahead of the season, some behind.
	vec3 color = leaf_color.rgb * mix(0.72, 1.28, COLOR.g);
	float turned = smoothstep(0.55, 1.0, leaf_growth.z) * smoothstep(0.35, 0.9, fract(COLOR.g * 7.0));
	color = mix(color, color.rgb * vec3(1.25, 0.62, 0.55), turned);
	ALBEDO = texel.rgb * color * (FRONT_FACING ? 1.0 : 0.86) * mix(0.55, 1.0, COLOR.r) * 1.25;
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = 0.7;
	ROUGHNESS = roughness;
	mirrored = 0.3 * COLOR.r;
	SPECULAR = mirrored;
	AO = sky_open;
}

void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	vec3 light = painterly_light(LIGHT_COLOR, LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT);
	DIFFUSE_LIGHT += light * painterly_shadow(ATTENUATION, LIGHT_IS_DIRECTIONAL, FRAGCOORD) * painterly_lit(n_dot_l, reach);
	DIFFUSE_LIGHT += light * painterly_shadow(ATTENUATION, LIGHT_IS_DIRECTIONAL, FRAGCOORD) * backlight_color.rgb * backlight_strength * clamp(-n_dot_l, 0.0, 1.0);
	DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL);
	SPECULAR_LIGHT += light * painterly_glint(ATTENUATION, LIGHT_IS_DIRECTIONAL)
			* painterly_highlight(NORMAL, LIGHT, VIEW, ROUGHNESS, vec3(0.16 * mirrored * mirrored));
}
