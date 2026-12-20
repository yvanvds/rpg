// The hair prototypes' strands (#202; tools/render_proto_hair.gd): the game's
// hair shader (scenes/characters/painterly_hair.gdshader), cut out strand by
// strand. The vertex colour's green is the cover, the share of the strands
// that is there (tools/blender/proto_hair.py), and the albedo's alpha says
// which go first as it falls. So the hairline, the roots and the tips thin
// out into strands instead of ending in an edge, at no cost in triangles.
// Nothing is blended: the surface is opaque or cut away, its edges smoothed
// by MSAA. See painterly.gdshaderinc.
shader_type spatial;
render_mode cull_disabled, alpha_to_coverage;

#include "res://scenes/characters/painterly.gdshaderinc"

// The hair's mean linear luminance in albedo_texture.
uniform float shade : hint_range(0.001, 1.0) = 0.25;
// How much lighter than the hair colour the lightest strands may be.
uniform float lightest : hint_range(1.0, 4.0) = 1.6;
instance uniform vec4 hair_color : source_color = vec4(0.29, 0.2, 0.14, 1.0);

void fragment() {
	vec4 texel = painterly_albedo(UV);
	float light = dot(texel.rgb, vec3(0.2126, 0.7152, 0.0722)) / shade;
	ALBEDO = min(hair_color.rgb * clamp(light, 0.0, lightest), vec3(1.0));
	ROUGHNESS = 1.0;
	// A clump is an arch, open below: light its underside as its top, or it shows
	// as a black slit where the eye meets it edge on.
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	// Over half a texel's change on screen, so far away it thins out evenly.
	float kept = texel.a - (1.0 - COLOR.g);
	ALPHA = COLOR.g > 0.99 ? 1.0 : clamp(kept / max(fwidth(kept), 0.02) + 0.5, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(albedo_texture, 0));
}
