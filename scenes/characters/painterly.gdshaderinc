// The painterly character look (docs/DESIGN.md, "Art direction"), shared by
// painterly.gdshader and painterly_cutout.gdshader. The materials in
// assets/characters/base_body/ set the uniforms.
//
// - Albedo: a texture (painted by tools/blender/build_base_body.py) times a
//   tint (the material's) and an instance tint (one character's, such as
//   its skin colour: CharacterAppearance sets it), darkened by the ambient
//   occlusion the build script stores in the vertex colour, so the
//   occlusion reads as painted in.
// - Direct light falls off in a few soft bands instead of a smooth gradient,
//   wraps a little past the terminator, and the terminator itself gets a warm
//   tint, as if light scattered under the skin.
// - Body zones: the build script stores each body vertex's zone in its
//   vertex colour's alpha, as (index + 0.5) / 16 (assets/characters/
//   base_body/zones.json); CharacterGear sets the zones a character's gear
//   covers as a bit mask, per instance, and the surface is cut away there
//   (painterly_hidden() is true). An alpha of 1 is no zone.
// - A soft rim light on the lit side picks out the silhouette, and a small,
//   hard-edged highlight reads as a painted catchlight.

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec4 tint : source_color = vec4(1.0);
instance uniform vec4 instance_tint : source_color = vec4(1.0);
// How much of the vertex-colour occlusion is painted into the albedo.
uniform float ao_strength : hint_range(0.0, 1.0) = 0.6;

// Number of light bands and how soft their edges are (0 hard, 1 smooth).
uniform float bands : hint_range(1.0, 8.0) = 3.0;
uniform float band_softness : hint_range(0.0, 1.0) = 0.3;
// How far the light wraps round past the terminator (0 none).
uniform float wrap : hint_range(0.0, 1.0) = 0.3;
// The darkest a lit surface's shadow side gets, before ambient light.
uniform float shadow_floor : hint_range(0.0, 1.0) = 0.05;

// The warm tint in the terminator, and how strong it is.
uniform vec4 scatter_color : source_color = vec4(0.85, 0.3, 0.2, 1.0);
uniform float scatter_strength : hint_range(0.0, 1.0) = 0.35;

uniform vec4 rim_color : source_color = vec4(1.0, 0.95, 0.85, 1.0);
uniform float rim_strength : hint_range(0.0, 2.0) = 0.35;
uniform float rim_width : hint_range(0.0, 1.0) = 0.35;

uniform float highlight_strength : hint_range(0.0, 2.0) = 0.0;
uniform float highlight_size : hint_range(0.0, 1.0) = 0.12;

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

float banded(float value) {
	float scaled = clamp(value, 0.0, 1.0) * bands;
	float base = floor(scaled);
	float edge = smoothstep(0.5 - band_softness * 0.5, 0.5 + band_softness * 0.5 + 0.0001, fract(scaled));
	return min((base + edge) / bands, 1.0);
}

// The albedo (rgb) and alpha (a) at uv.
vec4 painterly_albedo(vec2 uv) {
	vec4 texel = texture(albedo_texture, uv) * tint * instance_tint;
	texel.rgb *= mix(1.0, painted_ao, ao_strength);
	return texel;
}

void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	float wrapped = (n_dot_l + wrap) / (1.0 + wrap);
	float lit = banded(wrapped * ATTENUATION);
	lit = shadow_floor + (1.0 - shadow_floor) * lit;
	vec3 light = LIGHT_COLOR / PI;

	// The terminator: where the light grazes the surface.
	float terminator = smoothstep(-0.25, 0.1, n_dot_l) * (1.0 - smoothstep(0.1, 0.55, n_dot_l));
	vec3 scatter = scatter_color.rgb * scatter_strength * terminator * ATTENUATION;
	DIFFUSE_LIGHT += light * (lit + scatter);

	float facing = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = smoothstep(1.0 - rim_width, 1.0, facing) * smoothstep(-0.2, 0.4, n_dot_l);
	float shine = smoothstep(1.0 - highlight_size * 0.1, 1.0 - highlight_size * 0.08,
			dot(reflect(-LIGHT, NORMAL), VIEW));
	SPECULAR_LIGHT += light * ATTENUATION * (rim_color.rgb * rim * rim_strength + vec3(shine * highlight_strength));
}
