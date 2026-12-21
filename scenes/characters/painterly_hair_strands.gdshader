// A procedural hairstyle or beard, drawn strand by strand (docs/DESIGN.md,
// "Hair and beards"; #202, in the game since #203): painterly_hair.gdshader's
// colour, with the surface cut out where the hair thins. The vertex colour's
// green is the cover, the share of the strands that is there
// (tools/blender/hair_scalp.py), and the albedo's alpha says which go first
// as it falls. So the hairline, the roots and the tips thin out into strands
// instead of ending in an edge, at no cost in triangles. Nothing is blended:
// the surface is opaque or cut away, its edges smoothed by MSAA (the
// project's rendering/anti_aliasing/quality/msaa_3d) through alpha to
// coverage. HairStyle puts it on the styles whose sidecar says "strands",
// through assets/hair/hair_strands.tres. See painterly.gdshaderinc.
//
// Where the vertex colour's blue is 0 (elsewhere it repeats the red), the
// strands are short dots instead (#222): stubble, a buzz cut. The texture's
// strands run the whole repeat, so a thinner cover cut them into stripes;
// a dot is there or not by its own lot, and the skin shows between them.
shader_type spatial;
render_mode cull_disabled, alpha_to_coverage;

#define PAINTERLY_OWN_LIGHT
#include "res://scenes/characters/painterly.gdshaderinc"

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

// 1 on a clump's inner side (a back face), 0 on its outer side.
varying float inner;

// Three numbers from 0 to 1, the same every time for [cell].
vec3 lot(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yzz) * p.zyx);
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
	// A clump is an arch, open below: light its underside as its top, or it shows
	// as a black slit where the eye meets it edge on; but give it less of the
	// sky, which it does not face.
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	inner = FRONT_FACING ? 0.0 : 1.0;
	AO = mix(1.0, inner_ambient, inner);
	if (COLOR.b < 0.05) {
		// Dots (#222), each in its own tone, the painted occlusion over it.
		// Far off, where a dot is under a pixel, the pixels that meet one
		// keep it: the surface thins out as the dots do, at random, with no
		// rings where their cells would beat with the pixels.
		vec2 size = mix(dot_least, dot_most, COLOR.g * COLOR.g);
		float tone;
		float kept = in_dot(UV * dot_cells, COLOR.g, size, tone);
		ALPHA = clamp(kept / max(fwidth(kept), 0.001) + 0.5, 0.0, 1.0);
		light = (1.0 - dot_tones / 2.0 + dot_tones * tone) * mix(1.0, painted_ao, ao_strength);
	} else {
		// Over half a texel's change on screen, so far away it thins out evenly.
		float kept = texel.a - (1.0 - COLOR.g);
		ALPHA = COLOR.g > 0.99 ? 1.0 : clamp(kept / max(fwidth(kept), 0.02) + 0.5, 0.0, 1.0);
	}
	ALBEDO = min(hair_color.rgb * clamp(light, 0.0, lightest), vec3(1.0));
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(albedo_texture, 0));
}

// painterly.gdshaderinc's light, without the skin scatter (a hair material
// has none) and without the rim light on a clump's inner side: its normal,
// the outer side's, faces away from the eye, which the rim light takes for
// the very edge of the silhouette, so the whole inner side lit up pale. The
// rim light lights the hair's own colour instead of adding its own (#213):
// added, it was several times as bright as dark hair, and the top of the
// head, seen from the side or from above, showed a pale, flat wedge.
void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	vec3 light = LIGHT_COLOR / PI;
	vec3 rim = painterly_highlights(NORMAL, LIGHT, VIEW, n_dot_l) * ATTENUATION * (1.0 - inner);
	DIFFUSE_LIGHT += light * (painterly_lit(n_dot_l, ATTENUATION) + rim);
}
