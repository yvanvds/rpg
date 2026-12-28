// The painterly foliage look (docs/design/trees-and-foliage.md): the leaf
// cards of the procedural trees and bushes (tools/generate_trees.gd, with
// Cosmo Tree Gen) in the light that everything shares
// (scenes/shaders/painterly_light.gdshaderinc).
//
// - Cut-out cards: the albedo is an RGBA image of a leaf clump, the stem at
//   the bottom; texels under alpha_cutoff are dropped (no blending, so the
//   cards sort and cast shadows like solid geometry).
// - A texture can hold several clumps, `clumps` across and as many down: a card
//   shows one of them, or its mirror image, by the chance that is its own
//   (vertex colour green, from tools/generate_trees.gd). The large cards of a
//   further LOD (vertex colour blue 1) show all of them, so that the leaves
//   stay as small.
// - A card that is seen nearly from its edge squeezes its leaves into streaks:
//   they are left out there, leaf after leaf (leaf_map), up to edge_on.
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
// - Leaf colour (#406): a tree can have leaves of another colour than its
//   texture's, the one that its forest's palette has for its place
//   (scripts/world/leaf_palette.gd). The texture then only says how light or
//   dark a place on the leaf is, by leaf_light. It
//   comes per instance (`leaf_color`) or per MultiMesh copy
//   (INSTANCE_CUSTOM.gba), linear; black, which is none, leaves the leaves as
//   they are.
//   Ivy keeps its own colour on any tree (keeps_own_colour).
// - No two leaves of a tree are quite alike in that colour: each is a little
//   less ripe, which is further round the colour circle from red to yellow and
//   green, or riper, back towards red and darker. That goes by branch, by card
//   (vertex colour green, a chance that tools/generate_trees.gd gives each) and
//   by leaf (leaf_map, a grey for each leaf in albedo_texture). A species'
//   material sets how much.
//
// - The leaves of some are of another colour below (under_color, #412).
// - A tree of a forest that goes over into its next level of detail
//   (scenes/world/trees.glsl) has cards that come or go one after another: the
//   alpha of its colour says how many there are.
//
// The wind wave, the two-faced normal and the mip clamp that keeps distant
// cards from thinning out are from Cosmo Tree Gen's leaves.gdshader
// (addons/cosmo_tree_gen/, MIT, Copyright (c) 2026 CosmonautFrog).
shader_type spatial;
render_mode cull_disabled;

#include "res://scenes/shaders/painterly_light.gdshaderinc"
#include "res://scenes/world/leaf_colour.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_disable, hint_default_white;
uniform vec4 tint : source_color = vec4(1.0);
uniform int clumps : hint_range(1, 8) = 1;
// From which angle to a card its last leaves show, as a share of a right angle's sine; 0 always shows them.
uniform float edge_on : hint_range(0.0, 1.0) = 0.0;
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

// The mean luminance, linear, of the leaves in albedo_texture times tint: a place that is as light as this gets
// just the tree's own leaf colour. tools/generate_trees.gd checks it.
uniform float leaf_light : hint_range(0.01, 1.0) = 0.2;
// Which leaf of albedo_texture a place is on; without one a card's leaves are alike.
uniform sampler2D leaf_map : filter_linear_mipmap, repeat_disable, hint_default_black;
// How much riper or less ripe a leaf is by its branch, by its card and by itself, and how dark or light its place on the
// leaf makes it. Together 1 is as ripe as they get.
uniform float ripe_by_branch : hint_range(0.0, 1.0) = 0.55;
uniform float ripe_by_card : hint_range(0.0, 1.0) = 0.5;
uniform float ripe_by_leaf : hint_range(0.0, 1.0) = 0.6;
uniform float ripe_by_shade : hint_range(0.0, 1.0) = 0.2;
// The bark is on the same meshes, with painterly_prop.gdshader, which has the first two places.
instance uniform vec3 leaf_color : instance_index(2) = vec3(0.0);
varying flat vec3 own_color;
varying float branch_ripe;
varying flat float card_chance;
varying vec3 through;

// Leaves that no palette colours: what grows on a tree but is not of it (#409).
uniform bool keeps_own_colour = false;

// Buds that glow (#410), where the green of leaf_map says so.
uniform vec4 glow_color : source_color = vec4(1.0, 0.5, 0.15, 1.0);
uniform float glow_strength : hint_range(0.0, 10.0) = 0.0;
// How much of that there is by day.
uniform float glow_by_day : hint_range(0.0, 1.0) = 1.0;

// The crown of a tree whose trunk glows (#413) is lit from within at night: in which colour and how strongly, and how high over its foot that light is, in metres.
// tree_far.gdshader does the same.
uniform vec4 lamp_color : source_color = vec4(0.6, 1.0, 0.45, 1.0);
uniform float lamp_strength : hint_range(0.0, 10.0) = 0.0;
uniform float lamp_height = 3.0;
varying float lamp;

// Leaves with another colour below (#412), and how much of it: one sees it where the under side of a card faces the camera.
uniform vec4 under_color : source_color = vec4(0.62, 0.7, 0.7, 1.0);
uniform float under_strength : hint_range(0.0, 1.0) = 0.0;

uniform vec3 wind_direction = vec3(1.0, 0.0, 0.3);
uniform float wind_strength : hint_range(0.0, 1.0, 0.01) = 0.1;
uniform float wind_speed : hint_range(0.0, 10.0, 0.01) = 1.0;
uniform float wind_phase_scale : hint_range(0.0, 10.0, 0.01) = 2.0;

global uniform float wind_bends;

float wind_wave(float t, float phase) {
	return 0.5 * sin(t + phase) + 0.3 * sin(2.0 * t + 1.3 * phase) + 0.2 * sin(5.0 * t + 1.5 * phase);
}

float chance(vec3 at) {
	at = fract(at * vec3(0.1031, 0.1030, 0.0973));
	at += dot(at, at.yxz + 33.33);
	return fract((at.x + at.y) * at.z);
}

// Clouds of chance, 0 to 1, about 1 across.
float cloud(vec3 at) {
	vec3 corner = floor(at);
	vec3 way = smoothstep(0.0, 1.0, at - corner);
	vec4 low = vec4(chance(corner), chance(corner + vec3(1, 0, 0)), chance(corner + vec3(0, 0, 1)), chance(corner + vec3(1, 0, 1)));
	corner.y += 1.0;
	vec4 high = vec4(chance(corner), chance(corner + vec3(1, 0, 0)), chance(corner + vec3(0, 0, 1)), chance(corner + vec3(1, 0, 1)));
	vec4 layer = mix(low, high, way.y);
	return mix(mix(layer.x, layer.y, way.x), mix(layer.z, layer.w, way.x), way.z);
}

void vertex() {
	vec3 world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sky_open = canopy_open(world_position);
	float phase = dot(world_position, vec3(1.0, 0.7, 1.3)) * wind_phase_scale;
	float sway = (1.0 - UV.y) * wind_strength * wind_bends * wind_wave(TIME * wind_speed, phase);
	VERTEX += normalize(wind_direction * mat3(MODEL_MATRIX)) * sway;
	lamp = 0.0;
	if (lamp_strength > 0.0) {
		float away = length(mat3(MODEL_MATRIX) * (VERTEX - vec3(0.0, lamp_height, 0.0))) / 4.0;
		lamp = lamp_strength / (1.0 + away * away);
	}
	if (COLOR.a < 1.0 && fract(COLOR.g * 13.7) >= COLOR.a) {
		VERTEX = vec3(0.0);
	}
	if (clumps > 1 && COLOR.b < 1.0) {
		float pick = fract(COLOR.g * 7.0) * float(clumps * clumps);
		vec2 clump = vec2(mod(floor(pick), float(clumps)), floor(pick / float(clumps)));
		UV = (clump + vec2(fract(pick * 5.0) < 0.5 ? UV.x : 1.0 - UV.x, UV.y)) / float(clumps);
	}
	own_color = dot(INSTANCE_CUSTOM.gba, vec3(1.0)) > 0.0 ? INSTANCE_CUSTOM.gba : leaf_color;
	if (keeps_own_colour) {
		own_color = vec3(0.0);
	}
	branch_ripe = 0.0;
	card_chance = 0.0;
	if (dot(own_color, vec3(1.0)) > 0.0) {
		branch_ripe = cloud(world_position / 1.8) * 2.0 - 1.0;
		// Trees of one kind have the same cards: their colours, which differ, tell them apart.
		card_chance = fract(COLOR.g + dot(own_color, vec3(17.3, 31.7, 53.1)));
	}
}

void fragment() {
	// Mipmapped, but never past eight texels for a clump: further down, the
	// alpha averages away and distant cards vanish.
	vec2 size = vec2(textureSize(albedo_texture, 0));
	vec2 texel = UV * size;
	float mip = 0.5 * log2(max(dot(dFdx(texel), dFdx(texel)), dot(dFdy(texel), dFdy(texel))));
	vec4 albedo = textureLod(albedo_texture, UV, clamp(mip, 0.0, log2(min(size.x, size.y) / float(clumps)) - 3.0)) * tint;
	vec2 on_map = texture(leaf_map, UV).rg;
	float of_leaf = on_map.x;
	vec3 card = cross(dFdx(VERTEX), dFdy(VERTEX));
	float faces_us = abs(dot(card, VIEW)) / max(length(card), 1e-9);
	albedo.a *= step(edge_on * (0.3 + 0.7 * of_leaf), faces_us);
	through = backlight_color.rgb;
#ifdef FOR_PICTURE
	vec2 looks = vec2(0.0);
#endif
	float strongest = max(own_color.r, max(own_color.g, own_color.b));
	if (strongest > 0.0) {
		float light = dot(albedo.rgb, vec3(0.2126, 0.7152, 0.0722)) / leaf_light;
		float leaf_chance = fract(of_leaf + card_chance * 7.0);
		float ripe = ripe_by_branch * branch_ripe + ripe_by_card * (card_chance * 2.0 - 1.0)
				+ ripe_by_leaf * (leaf_chance * 2.0 - 1.0) + ripe_by_shade * (1.0 - light);
		ripe = clamp(ripe, -1.0, 1.0);
		albedo.rgb = leaf_colour(own_color, light, ripe);
#ifdef FOR_PICTURE
		looks = vec2(light, ripe);
#endif
		// The light that comes through them has their own colour, and not a green one's.
		through = mix(vec3(1.0), own_color / strongest, 0.5);
	}
	if (under_strength > 0.0) {
		vec3 to_us = card * sign(dot(card, VIEW)) / max(length(card), 1e-9);
		float below = smoothstep(0.05, 0.45, -(INV_VIEW_MATRIX * vec4(to_us, 0.0)).y + 0.5 * (of_leaf - 0.5));
		float light = dot(albedo.rgb, vec3(0.2126, 0.7152, 0.0722));
		albedo.rgb = mix(albedo.rgb, under_color.rgb * light * 2.4, under_strength * below);
	}
	ALBEDO = albedo.rgb * mix(1.0, COLOR.r, inner_shade);
	ALPHA = albedo.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = roughness;
	mirrored = mirror * COLOR.r;
	SPECULAR = mirrored;
	AO = sky_open;
	if (glow_strength > 0.0) {
		EMISSION = glow_color.rgb * (glow_strength * on_map.y * dot(albedo.rgb, vec3(1.2, 0.8, 0.0)) * mix(1.0, glow_by_day, twilight));
	}
	if (lamp > 0.0) {
		EMISSION += lamp_color.rgb * ALBEDO * (lamp * (1.0 - twilight));
	}
#ifdef FOR_PICTURE
	// For tools/render_tree_pictures.gd: 1 how light and how ripe the leaf is, 2 the way it faces.
	ALBEDO = FOR_PICTURE == 1 ? vec3(looks.x * pow(mix(1.0, COLOR.r, inner_shade), 1.0 / leaf_contrast), looks.y * 0.5 + 0.5, 0.0) : NORMAL * 0.5 + 0.5;
#endif
}

void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	vec3 light = painterly_light(LIGHT_COLOR, LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT);
	DIFFUSE_LIGHT += light * painterly_shadow(ATTENUATION, LIGHT_IS_DIRECTIONAL, FRAGCOORD) * painterly_lit(n_dot_l, reach);
	DIFFUSE_LIGHT += light * painterly_shadow(ATTENUATION, LIGHT_IS_DIRECTIONAL, FRAGCOORD) * through * backlight_strength
			* clamp(-n_dot_l, 0.0, 1.0);
	DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL);
	SPECULAR_LIGHT += light * painterly_glint(ATTENUATION, LIGHT_IS_DIRECTIONAL)
			* painterly_highlight(NORMAL, LIGHT, VIEW, ROUGHNESS, vec3(0.16 * mirrored * mirrored));
}
