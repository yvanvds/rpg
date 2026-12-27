// A procedural hairstyle or beard, drawn strand by strand (docs/design/hair.md;
// #202, in the game since #203; since #228 the only hair material). The strand
// texture is painted in neutral greys, and the style's sidecar gives its mean
// linear luminance over the hair (its "shade"): the albedo's light and dark,
// divided by that, times the character's hair colour, is the colour, so the
// strands keep their painted shading and the hair as a whole is the colour the
// character chose. HairStyle sets the albedo and the shade on each style's
// material; CharacterHair sets the colour per instance, so every character with
// a style shares its one material. The surface is cut out where the hair thins.
// The vertex colour's green is the cover, the share of the strands that is
// there (tools/blender/hair_scalp.py), and the albedo's alpha says which go
// first as it falls. So the hairline, the roots and the tips thin out into
// strands instead of ending in an edge, at no cost in triangles. Nothing is
// blended: the surface is opaque or cut away, its edges smoothed by MSAA
// through alpha to coverage. HairStyle puts it on every style (each sidecar
// says "strands"), through assets/hair/hair_strands.tres. See
// painterly.gdshaderinc.
//
// Where the vertex colour's blue is 0 (elsewhere it repeats the red), the
// strands are short dots instead (#222): stubble, a buzz cut. The texture's
// strands run the whole repeat, so a thinner cover cut them into stripes;
// a dot is there or not by its own lot, and the skin shows between them.
//
// MSAA is a player setting (#212), and alpha to coverage needs it: without
// MSAA it cut the strands' edges thin and ragged. So with msaa_samples at 1
// the hair falls back to a plain cut at half cover (an alpha scissor), whose
// clean edges the screen-space filters (FXAA, SMAA) can smooth. A dithered
// cut was tried: the filters left its dots.
shader_type spatial;
render_mode cull_disabled, alpha_to_coverage;

#define GETS_WET
#include "res://scenes/characters/painterly.gdshaderinc"
#include "res://scenes/shaders/in_water.gdshaderinc"

// The samples of the game's MSAA, 1 without it: GraphicsApplier sets it with
// the player's anti-aliasing (project.godot has the default's).
global uniform int msaa_samples;

// The hair's mean linear luminance in albedo_texture.
uniform float shade : hint_range(0.001, 1.0) = 0.25;
// How much lighter than the hair colour the lightest strands may be.
uniform float lightest : hint_range(1.0, 4.0) = 1.6;
// How much of the sky's light reaches a clump's inner side, which faces the
// hair under it: lit as fully as its top, it showed pale and bluish.
uniform float inner_ambient : hint_range(0.0, 1.0) = 0.45;
instance uniform vec4 hair_color : source_color = vec4(0.29, 0.2, 0.14, 1.0);
// The dots (#222): how many to one repeat of the texture, across the strands
// and along them, and each one's half width and half length (a share of its
// cell) where the cover is least and where it is full.
uniform vec2 dot_cells = vec2(48.0, 48.0);
uniform vec2 dot_least = vec2(0.16, 0.3);
uniform vec2 dot_most = vec2(0.75, 1.1);
// How much lighter or darker one dot may be than the hair.
uniform float dot_tones : hint_range(0.0, 1.0) = 0.6;
// Far off (#226), from where a cell is dot_far[0] of a pixel wide to where it
// is dot_far[1], the dots give way to an even film of the hair over the skin,
// as much of it as they cover. Under a pixel, a dot was there in some frames
// and not in others as the head moved: the stubble twinkled.
uniform vec2 dot_far = vec2(0.35, 0.6);
// How many times their own share of the skin the dots cover there: each a
// few hairs that stand off the skin, seen from afar they shade more of it
// than their tips do up close, and drawn at their own share, the stubble all
// but went.
uniform float dot_far_cover : hint_range(1.0, 4.0) = 2.0;

// The band of light across the strands: how strong, how narrow, and how much of it has the hair's own
// colour.
uniform float gloss : hint_range(0.0, 2.0) = 0.35;
uniform float gloss_power : hint_range(1.0, 200.0) = 28.0;
uniform float gloss_own : hint_range(0.0, 1.0) = 0.7;

group_uniforms wet;
// Wet hair (#361): how dark it gets, how much stronger and narrower its band of light, and how far
// neighbouring strands run together into one (levels of the texture's mipmaps).
uniform float wet_dark : hint_range(0.0, 1.0) = 0.30;
uniform float wet_gloss : hint_range(1.0, 10.0) = 4.0;
uniform float wet_gloss_power : hint_range(1.0, 10.0) = 3.0;
uniform float wet_together : hint_range(0.0, 6.0) = 1.6;
// How much of it parts between those.
uniform float wet_parts : hint_range(0.0, 1.0) = 0.35;
group_uniforms;

// 1 on a clump's inner side (a back face), 0 on its outer side.
varying float inner;
// Which way the strand runs, in view space, and the hair's colour, for light().
varying vec3 along;
varying vec3 own;
varying float soaked;

// The way the texture's V goes over the surface at [at], in view space.
vec3 strand_direction(vec3 at, vec2 uv) {
	vec3 across_x = dFdx(at);
	vec3 across_y = dFdy(at);
	vec2 uv_x = dFdx(uv);
	vec2 uv_y = dFdy(uv);
	vec3 way = (across_y * uv_x.x - across_x * uv_y.x) * sign(uv_x.x * uv_y.y - uv_y.x * uv_x.y);
	return way / max(length(way), 1e-9);
}

// Three numbers from 0 to 1, the same every time for [cell].
vec3 lot(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yzz) * p.zyx);
}

// The ALPHA that leaves [share] of a 2x2 block of pixels covered, on the
// whole, whatever the surface under it does (#226): the engine sharpens a
// material's alpha with alpha antialiasing on (scene_forward_aa_inc.glsl's
// compute_alpha_antialiasing_edge(): (alpha - edge) / fwidth(alpha) + 0.5,
// with edge 0.5 here and ALPHA_TEXTURE_COORDINATE still, so that the mip level
// is 0), so an even alpha would come out 0 or 1. Over the block, that alpha
// steps by FAR_STEP across and down, so fwidth() is twice that, and its
// pixels come out t, t + 0.5, t + 0.5 and t + 1 of the way covered: alpha to
// coverage and MSAA draw the share between whole pixels, steady from one
// frame to the next.
const float FAR_STEP = 0.1;
float far_alpha(float share, vec2 pixel) {
	float t = share < 0.125 ? 4.0 * share - 1.0 : (share < 0.875 ? (4.0 * share - 2.0) / 3.0 : 4.0 * share - 3.0);
	// Which corner of each block is the most covered, at random, so the
	// blocks do not line up into a grid.
	vec2 corner = mod(floor(pixel), 2.0);
	corner = abs(corner - step(0.5, lot(floor(pixel / 2.0) + 71.0).xz));
	return 0.5 + 2.0 * FAR_STEP * (t - 0.5) + FAR_STEP * (corner.x + corner.y);
}

// How far into the nearest dot [at] (in cells) lies, positive inside it, in
// shares of its [size] (half width and half length, in cells), or how far
// short of being there that dot is, and its [tone] (0 to 1). Each dot is a
// short stroke along the strands, somewhere about the middle of its cell,
// and may reach into the cells round it; each column of cells is shifted
// along by its own amount, so that the dots do not line up across. A dot is
// there where its lot is under the square root of the [cover].
float in_dot(vec2 at, float cover, vec2 size, out float tone) {
	float nearest = -1000.0;
	tone = 0.5;
	for (int i = -1; i <= 1; i++) {
		float column = floor(at.x) + float(i);
		float shift = lot(vec2(column, 17.0)).x;
		float row = floor(at.y + shift);
		for (int j = -1; j <= 1; j++) {
			vec2 cell = vec2(column, row + float(j));
			vec3 r = lot(cell);
			vec2 centre = cell + vec2(0.5, 0.5 - shift) + (r.xy - 0.5) * 0.8;
			float inside = 1.0 - length((at - centre) / size);
			float here = min(inside * 0.5, sqrt(cover) - r.z);
			if (here > nearest) {
				nearest = here;
				tone = lot(cell + 0.5).x;
			}
		}
	}
	return nearest;
}

void fragment() {
	vec4 texel = painterly_albedo(UV);
	float light = dot(texel.rgb, vec3(0.2126, 0.7152, 0.0722)) / shade;
	ROUGHNESS = 1.0;
	soaked = wetness();
	float cover = COLOR.g;
	if (soaked > 0.0) {
		// Its strands stick together in fewer and heavier ones, smooth, with dark gaps between.
		vec3 heavy = texture(albedo_texture, UV, wet_together).rgb;
		float strand = dot(heavy, vec3(0.2126, 0.7152, 0.0722)) / shade;
		float together = strand * strand * strand * mix(1.0, painted_ao, ao_strength);
		light = mix(light, together, soaked * 0.6) * mix(1.0, wet_dark, soaked);
		cover *= 1.0 - soaked * wet_parts * smoothstep(1.0, 0.7, strand) * smoothstep(1.0, 0.6, COLOR.g);
	}
	// A clump is an arch, open below: light its underside as its top, or it shows
	// as a black slit where the eye meets it edge on; but give it less of the
	// sky, which it does not face.
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	inner = FRONT_FACING ? 0.0 : 1.0;
	AO = mix(1.0, inner_ambient, inner) * sky_open;
	float edge = 0.3;
	float scissor = 0.5;
	vec2 coordinate = UV * vec2(textureSize(albedo_texture, 0));
	if (COLOR.b < 0.05) {
		// Dots (#222), each in its own tone, the painted occlusion over it.
		vec2 size = mix(dot_least, dot_most, COLOR.g * COLOR.g);
		vec2 cells = UV * dot_cells;
		float tone;
		float kept = in_dot(cells, COLOR.g, size, tone);
		ALPHA = clamp(kept / max(fwidth(kept), 0.001) + 0.5, 0.0, 1.0);
		// Far off (#226), where a cell is under dot_far of a pixel, a 2x2
		// block of pixels at a time (at random, as the cells grow smaller)
		// shows the dots' share of the skin instead (far_alpha()), in their
		// mean tone.
		float wide = 1.0 / max(max(length(dFdx(cells)), length(dFdy(cells))), 1e-6);
		float far = 1.0 - smoothstep(dot_far.x, dot_far.y, wide);
		if (far > lot(floor(FRAGCOORD.xy / 2.0)).y) {
			float share = 1.0 - exp(-dot_far_cover * sqrt(COLOR.g) * PI * size.x * size.y);
			// Without MSAA, that share of the pixels, at random but the same
			// ones every frame.
			ALPHA = msaa_samples < 2 ? step(lot(floor(FRAGCOORD.xy) + 31.0).x, share) : far_alpha(share, FRAGCOORD.xy);
			tone = 0.5;
			edge = 0.5;
			scissor = 0.0;
			coordinate = vec2(0.0);
		}
		light = (1.0 - dot_tones / 2.0 + dot_tones * tone) * mix(1.0, painted_ao, ao_strength) * mix(1.0, wet_dark, soaked);
	} else {
		// Over half a texel's change on screen, so far away it thins out evenly.
		float kept = texel.a - (1.0 - cover);
		ALPHA = cover > 0.99 ? 1.0 : clamp(kept / max(fwidth(kept), 0.02) + 0.5, 0.0, 1.0);
	}
	if (msaa_samples < 2) {
		// The fallback: there or not, at half cover. The edge below 0 makes
		// the engine's sharpened alpha 1 wherever the surface is kept, so
		// alpha to coverage takes nothing more away.
		ALPHA = step(0.5, ALPHA);
		edge = -0.5;
		scissor = 0.5;
		coordinate = vec2(0.0);
	}
	// To the renderer the strands are see-through, so the view under water leaves them out (#296).
	vec3 through = in_water(VERTEX);
	ALBEDO = min(hair_color.rgb * clamp(light, 0.0, lightest), vec3(1.0)) * through;
	EMISSION = water_light * (1.0 - through) + dust_on_them(NORMAL, VERTEX, INV_VIEW_MATRIX);
	ALPHA_SCISSOR_THRESHOLD = scissor;
	ALPHA_ANTIALIASING_EDGE = edge;
	ALPHA_TEXTURE_COORDINATE = coordinate;
	along = strand_direction(VERTEX, UV);
	own = ALBEDO;
}

// Hair is no smooth surface but a bundle of cylinders: a light makes a soft band across it, where the
// strands lie between the eye and the light, not on a clump's inner side.
void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	vec3 light = painterly_light(LIGHT_COLOR, LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT);
	DIFFUSE_LIGHT += light * painterly_shadow(ATTENUATION, LIGHT_IS_DIRECTIONAL, FRAGCOORD) * painterly_lit(n_dot_l, reach);
	DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL) * mix(1.0, inner_ambient, inner);
	// The strand's way is one for each triangle. A wet band is clear enough to show that, so it follows the
	// surface, which is smooth.
	vec3 way = normalize(along);
	way = normalize(way - NORMAL * dot(way, NORMAL) * soaked);
	float off = dot(way, normalize(LIGHT + VIEW));
	float band = pow(max(1.0 - off * off, 0.0), gloss_power * mix(1.0, wet_gloss_power, soaked) * 0.5) * smoothstep(-0.1, 0.5, n_dot_l) * (1.0 - inner);
	SPECULAR_LIGHT += light * painterly_glint(ATTENUATION, LIGHT_IS_DIRECTIONAL) * band * gloss * mix(1.0, wet_gloss, soaked) * mix(vec3(0.08), own * 2.0, gloss_own);
}
