// Hair in the trial of a smoother light (#284): the strands of painterly_hair_strands.gdshader,
// with a soft band of light across them instead of a rim, as light on a cylinder makes. See
// smooth_light.gdshaderinc.
shader_type spatial;
render_mode cull_disabled, alpha_to_coverage;

#define HAIR_FRAGMENT_END along = strand_direction(VERTEX, UV); own = ALBEDO;
varying vec3 along;
varying vec3 own;

// Which way a strand runs here, in view space: the way the texture's V goes over the surface.
vec3 strand_direction(vec3 at, vec2 uv) {
	vec3 across_x = dFdx(at);
	vec3 across_y = dFdy(at);
	vec2 uv_x = dFdx(uv);
	vec2 uv_y = dFdy(uv);
	vec3 way = (across_y * uv_x.x - across_x * uv_y.x) * sign(uv_x.x * uv_y.y - uv_y.x * uv_x.y);
	return way / max(length(way), 1e-9);
}

#include "res://scenes/characters/painterly_hair_strands.gdshaderinc"
#include "res://scenes/shaders/light_trial/smooth_light.gdshaderinc"

// The band of light: how strong, how narrow, and how much of it has the hair's own colour.
uniform float gloss : hint_range(0.0, 2.0) = 0.35;
uniform float gloss_power : hint_range(1.0, 200.0) = 28.0;
uniform float gloss_own : hint_range(0.0, 1.0) = 0.7;

void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	vec3 light = painterly_light(LIGHT_COLOR, LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT);
	DIFFUSE_LIGHT += light * ATTENUATION * smooth_lit(n_dot_l, reach);
	DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL) * mix(1.0, inner_ambient, inner);
	vec3 halfway = normalize(LIGHT + VIEW);
	float off = dot(normalize(along), halfway);
	float band = pow(max(1.0 - off * off, 0.0), gloss_power * 0.5) * smoothstep(-0.1, 0.5, n_dot_l) * (1.0 - inner);
	SPECULAR_LIGHT += light * glint(ATTENUATION, LIGHT_IS_DIRECTIONAL) * band * gloss * mix(vec3(0.08), own * 2.0, gloss_own);
}
