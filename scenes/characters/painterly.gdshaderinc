// The painterly character look (docs/DESIGN.md, "Art direction"), shared by
// painterly.gdshader, painterly_cutout.gdshader, painterly_eye.gdshader and
// painterly_gear.gdshader. The materials in assets/characters/base_body/
// and assets/gear/ set the uniforms.
//
// - Albedo: a texture (painted by tools/blender/build_base_body.py) times a
//   tint (the material's) and an instance tint (one character's, such as
//   its skin colour: CharacterAppearance sets it), darkened by the ambient
//   occlusion the build script stores in the vertex colour, so the
//   occlusion reads as painted in.
// - The banded light, the rim light and the painted highlight are the
//   painterly lighting props share (scenes/shaders/painterly_light.gdshaderinc).
//   On top of it, the terminator gets a warm tint, as if light scattered
//   under the skin.
// - Body zones: the build script stores each body vertex's zone in its
//   vertex colour's alpha, as (index + 0.5) / 16 (assets/characters/
//   base_body/zones.json); CharacterGear sets the zones a character's gear
//   covers as a bit mask, per instance, and the surface is cut away there
//   (painterly_hidden() is true). An alpha of 1 is no zone.
//
// The skin scatter, the vertex-colour occlusion and the body zones are the
// characters' alone.

#include "res://scenes/shaders/painterly_light.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec4 tint : source_color = vec4(1.0);
instance uniform vec4 instance_tint : source_color = vec4(1.0);
// How much of the vertex-colour occlusion is painted into the albedo.
uniform float ao_strength : hint_range(0.0, 1.0) = 0.6;

// The warm tint in the terminator, and how strong it is.
uniform vec4 scatter_color : source_color = vec4(0.85, 0.3, 0.2, 1.0);
uniform float scatter_strength : hint_range(0.0, 1.0) = 0.35;

// The body zones the character's gear covers: bit i hides zone i.
instance uniform int hidden_zones = 0;
const float ZONE_LEVELS = 16.0;

varying float painted_ao;
varying float zone_hidden;

void vertex() {
	painted_ao = COLOR.r;
	int zone = int(floor(COLOR.a * ZONE_LEVELS));
	zone_hidden = zone < int(ZONE_LEVELS) && ((hidden_zones >> zone) & 1) != 0 ? 1.0 : 0.0;
}

// Whether this fragment lies in a hidden body zone. Where a triangle spans a
// hidden and a shown zone, the cut runs through its middle.
bool painterly_hidden() {
	return zone_hidden > 0.5;
}

// The albedo (rgb) and alpha (a) at uv.
vec4 painterly_albedo(vec2 uv) {
	vec4 texel = texture(albedo_texture, uv) * tint * instance_tint;
	texel.rgb *= mix(1.0, painted_ao, ao_strength);
	return texel;
}

// A shader that lights its surface in its own way (painterly_hair_strands)
// defines PAINTERLY_OWN_LIGHT before it includes this file.
#ifndef PAINTERLY_OWN_LIGHT
void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	vec3 light = painterly_light(LIGHT_COLOR, LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT);

	// The terminator: where the light grazes the surface.
	float terminator = smoothstep(-0.25, 0.1, n_dot_l) * (1.0 - smoothstep(0.1, 0.55, n_dot_l));
	vec3 scatter = scatter_color.rgb * scatter_strength * terminator * ATTENUATION;
	DIFFUSE_LIGHT += light * (painterly_lit(n_dot_l, ATTENUATION) + scatter);
	DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL);
	SPECULAR_LIGHT += light * ATTENUATION * painterly_highlights(NORMAL, LIGHT, VIEW, n_dot_l);
}
#endif
