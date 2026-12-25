// The light of the trial of a smoother light (#284; docs/design/art-direction.md, "The trial
// of a smoother light"), beside the banded one (scenes/shaders/painterly_light.gdshaderinc).
// Only the walk on the continent uses it, with --trial light.
//
// - Direct light falls off smoothly. It reaches a little past the terminator, each colour as
//   far as `reach` says: red farther than blue makes the terminator warm.
// - Materials answer it by their roughness and metal: a highlight with the shape of the
//   standard one (GGX), whose strength at a grazing angle rises as on real surfaces.
//   Metal, and what is smooth, also mirrors the sky: the engine does that, from METALLIC,
//   ROUGHNESS and SPECULAR.
// - A sheen at the edges, much weaker than the banded light's rim, for skin and cloth.
//
// The fill of the shade while SDFGI is on is the banded light's own, so that a character in the
// one light stands as bright in the shade as one in the other.

#include "res://scenes/shaders/painterly_light.gdshaderinc"

// How far past the terminator the light reaches, for red, green and blue (0 not at all).
uniform vec3 reach = vec3(0.12, 0.08, 0.06);
// How warm the edge of the sun's shadow is, for skin.
uniform float shadow_warmth : hint_range(0.0, 1.0) = 0.0;
// The light at the edges of what is lit, and how narrow it is.
uniform vec4 sheen_color : source_color = vec4(1.0, 0.95, 0.88, 1.0);
uniform float sheen_strength : hint_range(0.0, 1.0) = 0.06;
uniform float sheen_power : hint_range(1.0, 8.0) = 4.0;

// How lit a surface is, for the cosine n_dot_l between its normal and the light.
vec3 smooth_lit(float n_dot_l, vec3 how_far) {
	vec3 wrapped = clamp((n_dot_l + how_far) / (1.0 + how_far), 0.0, 1.0);
	// Squared at the end where it goes out, so it goes out without an edge, and as much light in
	// all as without any reach.
	return wrapped * mix(wrapped, vec3(1.0), smoothstep(vec3(0.0), how_far * 2.0 + 0.001, wrapped));
}

// How much of a light's highlight is left where its attenuation is this. The sun of
// world_environment.tscn leaves a quarter of itself in its shadows (shadow_opacity 0.75), as light
// from all round. A glint of the sun there would be wrong.
float glint(float attenuation, bool is_sun) {
	return is_sun ? clamp((attenuation - 0.25) / 0.75, 0.0, 1.0) : attenuation;
}

// The highlight, times the light, for a surface that mirrors f0 of what falls straight on it.
vec3 smooth_highlight(vec3 normal, vec3 light_dir, vec3 view, float roughness, vec3 f0) {
	float n_dot_l = clamp(dot(normal, light_dir), 0.0, 1.0);
	float n_dot_v = max(dot(normal, view), 0.0001);
	vec3 halfway = normalize(light_dir + view);
	float n_dot_h = clamp(dot(normal, halfway), 0.0, 1.0);
	float l_dot_h = clamp(dot(light_dir, halfway), 0.0, 1.0);
	float a = max(roughness * roughness, 0.004);
	float d = n_dot_h * n_dot_h * (a * a - 1.0) + 1.0;
	float spread = a * a / (d * d);
	// Schlick-GGX, over 4 n_dot_l n_dot_v; the light's colour comes already divided by PI.
	float k = a * 0.5;
	float seen = 0.25 / ((n_dot_l * (1.0 - k) + k) * (n_dot_v * (1.0 - k) + k));
	vec3 fresnel = f0 + (1.0 - f0) * pow(1.0 - l_dot_h, 5.0);
	return fresnel * min(spread * seen, 60.0) * n_dot_l;
}

vec3 smooth_sheen(vec3 normal, vec3 view, float n_dot_l) {
	float edge = pow(1.0 - clamp(dot(normal, view), 0.0, 1.0), sheen_power);
	return sheen_color.rgb * sheen_strength * edge * smoothstep(-0.2, 0.6, n_dot_l);
}
