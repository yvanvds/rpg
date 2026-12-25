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

#include "res://scenes/characters/painterly_hair_strands.gdshaderinc"

// painterly.gdshaderinc's light, without the skin scatter (a hair material
// has none) and without the rim light on a clump's inner side: its normal,
// the outer side's, faces away from the eye, which the rim light takes for
// the very edge of the silhouette, so the whole inner side lit up pale. The
// rim light lights the hair's own colour instead of adding its own (#213):
// added, it was several times as bright as dark hair, and the top of the
// head, seen from the side or from above, showed a pale, flat wedge.
void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	vec3 light = painterly_light(LIGHT_COLOR, LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT);
	vec3 rim = painterly_highlights(NORMAL, LIGHT, VIEW, n_dot_l) * ATTENUATION * (1.0 - inner);
	DIFFUSE_LIGHT += light * (painterly_lit(n_dot_l, ATTENUATION) + rim);
	DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL) * mix(1.0, inner_ambient, inner);
}
