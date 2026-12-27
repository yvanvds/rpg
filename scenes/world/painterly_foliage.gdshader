// The painterly foliage look (docs/design/trees-and-foliage.md): the leaf
// cards of the procedural trees and bushes (tools/generate_trees.gd, with
// Cosmo Tree Gen) in the light that everything shares
// (scenes/shaders/painterly_light.gdshaderinc).
//
// - Cut-out cards: the albedo is an RGBA image of a leaf clump, the stem at
//   the bottom; texels under alpha_cutoff are dropped (no blending, so the
//   cards sort and cast shadows like solid geometry).
// - Canopy normals: Cosmo Tree Gen bends each card's normals towards a
//   rounded shape round the whole crown (leaf_canopy_normals), so the light
//   falls off across the crown, not card by card. Both faces of a card keep that
//   normal; a flipped back face would light the far side of every card.
// - Inner shade: the generator darkens the cards deep in the crown through
//   the vertex colour's red (leaf_inner_ao); inner_shade is how much of it
//   is painted into the albedo.
// - Back light: light through the leaves when the sun is behind them.
// - Wind: each card sways along wind_direction, its tip more than its stem
//   (1 - UV.y), with a phase from its world position. MODEL_MATRIX includes
//   a MultiMesh instance's transform, so every copy Scatter draws
//   (scripts/world/scatter.gd) sways in its own phase. wind_strength is
//   that of a fair wind; wind_bends, from scripts/world/wind.gd, makes it
//   more or less.
//
// The wind wave, the two-faced normal and the mip clamp that keeps distant
// cards from thinning out are from Cosmo Tree Gen's leaves.gdshader
// (addons/cosmo_tree_gen/, MIT, Copyright (c) 2026 CosmonautFrog).
shader_type spatial;
render_mode cull_disabled;

#include "res://scenes/shaders/painterly_light.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_disable, hint_default_white;
uniform vec4 tint : source_color = vec4(1.0);
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.5;
// How much of the generator's inner-crown darkening (vertex colour red) is
// painted into the albedo: 0 none, 1 all of it.
uniform float inner_shade : hint_range(0.0, 1.0) = 1.0;
// Light through the leaves, from behind: its colour and strength.
uniform vec4 backlight_color : source_color = vec4(0.95, 1.0, 0.6, 1.0);
uniform float backlight_strength : hint_range(0.0, 1.0) = 0.35;
// Leaves are waxy: they shine a little in the sun and mirror a little of the sky, less so deep in the
// crown. 0.5 mirrors 4% of what falls straight on them.
uniform float roughness : hint_range(0.0, 1.0) = 0.6;
uniform float mirror : hint_range(0.0, 1.0) = 0.25;
varying float mirrored;

uniform vec3 wind_direction = vec3(1.0, 0.0, 0.3);
uniform float wind_strength : hint_range(0.0, 1.0, 0.01) = 0.1;
uniform float wind_speed : hint_range(0.0, 10.0, 0.01) = 1.0;
uniform float wind_phase_scale : hint_range(0.0, 10.0, 0.01) = 2.0;

global uniform float wind_bends;

float wind_wave(float t, float phase) {
	return 0.5 * sin(t + phase) + 0.3 * sin(2.0 * t + 1.3 * phase) + 0.2 * sin(5.0 * t + 1.5 * phase);
}

void vertex() {
	vec3 world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float phase = dot(world_position, vec3(1.0, 0.7, 1.3)) * wind_phase_scale;
	float sway = (1.0 - UV.y) * wind_strength * wind_bends * wind_wave(TIME * wind_speed, phase);
	VERTEX += normalize(wind_direction * mat3(MODEL_MATRIX)) * sway;
}

void fragment() {
	// Mipmapped, but never past an eighth of the texture: further down, the
	// alpha averages away and distant cards vanish.
	vec2 size = vec2(textureSize(albedo_texture, 0));
	vec2 texel = UV * size;
	float mip = 0.5 * log2(max(dot(dFdx(texel), dFdx(texel)), dot(dFdy(texel), dFdy(texel))));
	vec4 albedo = textureLod(albedo_texture, UV, clamp(mip, 0.0, log2(min(size.x, size.y)) - 3.0)) * tint;
	ALBEDO = albedo.rgb * mix(1.0, COLOR.r, inner_shade);
	ALPHA = albedo.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = roughness;
	mirrored = mirror * COLOR.r;
	SPECULAR = mirrored;
}

void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	vec3 light = painterly_light(LIGHT_COLOR, LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT);
	DIFFUSE_LIGHT += light * ATTENUATION * painterly_lit(n_dot_l, reach);
	DIFFUSE_LIGHT += light * ATTENUATION * backlight_color.rgb * backlight_strength
			* clamp(-n_dot_l, 0.0, 1.0);
	DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL);
	SPECULAR_LIGHT += light * painterly_glint(ATTENUATION, LIGHT_IS_DIRECTIONAL)
			* painterly_highlight(NORMAL, LIGHT, VIEW, ROUGHNESS, vec3(0.16 * mirrored * mirrored));
}
