// What every painterly character surface shares (docs/design/art-direction.md, "The painterly
// character material"): painterly_skin.gdshader, painterly (the mouth), painterly_eye, painterly_cutout, painterly_gear and
// painterly_hair_strands. The materials in assets/characters/base_body/, assets/gear/ and assets/hair/
// set the uniforms.
//
// - Albedo: a texture times a tint (the material's) and an instance tint (one character's, such as its
//   skin colour: CharacterAppearance sets it), darkened by the ambient occlusion the build script
//   stores in the vertex colour.
// - Body zones: the build script stores each body vertex's zone in its vertex colour's alpha, as
//   (index + 0.5) / 16 (assets/characters/base_body/zones.json); CharacterGear sets the zones a
//   character's gear covers as a bit mask, per instance, and the surface is cut away there
//   (painterly_hidden() is true). An alpha of 1 is no zone.
// - Water: with GETS_WET defined, what was under water is wet (wet.gdshaderinc).
// - The light is the one everything shares: scenes/shaders/painterly_light.gdshaderinc.

#include "res://scenes/shaders/painterly_light.gdshaderinc"
#ifdef GETS_WET
#include "res://scenes/characters/wet.gdshaderinc"
#endif

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec4 tint : source_color = vec4(1.0);
instance uniform vec4 instance_tint : source_color = vec4(1.0);
// How much of the vertex-colour occlusion is painted into the albedo.
uniform float ao_strength : hint_range(0.0, 1.0) = 0.6;

// The body zones the character's gear covers: bit i hides zone i.
instance uniform int hidden_zones = 0;
const float ZONE_LEVELS = 16.0;

varying float painted_ao;
varying float zone_hidden;

void vertex() {
	painted_ao = COLOR.r;
	sky_open = canopy_open((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
	int zone = int(floor(COLOR.a * ZONE_LEVELS));
	zone_hidden = zone < int(ZONE_LEVELS) && ((hidden_zones >> zone) & 1) != 0 ? 1.0 : 0.0;
#ifdef GETS_WET
	wet_place = wet_place_of(VERTEX, CUSTOM0.xyz);
#endif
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
