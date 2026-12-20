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

// 1 on a clump's inner side (a back face), 0 on its outer side.
varying float inner;

void fragment() {
	vec4 texel = painterly_albedo(UV);
	float light = dot(texel.rgb, vec3(0.2126, 0.7152, 0.0722)) / shade;
	ALBEDO = min(hair_color.rgb * clamp(light, 0.0, lightest), vec3(1.0));
	ROUGHNESS = 1.0;
	// A clump is an arch, open below: light its underside as its top, or it shows
	// as a black slit where the eye meets it edge on; but give it less of the
	// sky, which it does not face.
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	inner = FRONT_FACING ? 0.0 : 1.0;
	AO = mix(1.0, inner_ambient, inner);
	// Over half a texel's change on screen, so far away it thins out evenly.
	float kept = texel.a - (1.0 - COLOR.g);
	ALPHA = COLOR.g > 0.99 ? 1.0 : clamp(kept / max(fwidth(kept), 0.02) + 0.5, 0.0, 1.0);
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
