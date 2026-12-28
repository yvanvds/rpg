// The bark of the lantern oak (#413; docs/design/trees-and-foliage.md, "The trees of the Southwood"): as mossy_bark.gdshader has it, but its moss
// begins in the furrows, which the albedo's alpha has, swells over the ridges where it is thick, and glows, the most where it is thickest. The glow
// breathes slowly, a piece of the trunk at a time. By day one sees only green moss.
//
// tools/render_tree_pictures.gd draws it with FOR_PICTURE defined, for the tree from afar: 1 how light a place is and how much it glows, 2 the way it faces.
shader_type spatial;

#include "res://scenes/shaders/painterly_light.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.9;
uniform float mirror : hint_range(0.0, 1.0) = 0.3;
// Metres that a tile of the moss covers.
uniform sampler2D moss_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float moss_size = 0.7;
uniform vec4 moss_tint : source_color = vec4(0.82, 0.9, 0.55, 1.0);
// How thick it is at the foot, and up to how many metres that goes on; on what faces up; and everywhere.
uniform float moss_at_foot : hint_range(0.0, 1.0) = 0.6;
uniform float moss_up_to = 5.0;
uniform float moss_on_top : hint_range(0.0, 1.0) = 0.5;
uniform float moss_anywhere : hint_range(0.0, 1.0) = 0.15;
// Where the moss is thickest it is nearer the second colour.
uniform vec4 glow_color : source_color = vec4(0.4, 1.0, 0.4, 1.0);
uniform vec4 glow_deep : source_color = vec4(0.85, 1.0, 0.45, 1.0);
uniform float glow_strength : hint_range(0.0, 10.0) = 1.0;
// How much less there is of it at its lowest.
uniform float glow_sinks : hint_range(0.0, 1.0) = 0.35;
// How much of it there is by day, when nobody could see it.
uniform float glow_by_day : hint_range(0.0, 1.0) = 0.1;

instance uniform float brightness : hint_range(0.0, 2.0), instance_index(1) = 1.0;
varying flat float copy_brightness;
varying vec3 place;
varying vec3 facing;
varying float above;
varying float glows;
varying float mirrored;
varying vec3 sky_tint;

void vertex() {
	copy_brightness = INSTANCE_CUSTOM.r > 0.0 ? INSTANCE_CUSTOM.r : brightness;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(mat3(MODEL_MATRIX) * (NORMAL / vec3(dot(MODEL_MATRIX[0], MODEL_MATRIX[0]), dot(MODEL_MATRIX[1], MODEL_MATRIX[1]), dot(MODEL_MATRIX[2], MODEL_MATRIX[2]))));
	above = VERTEX.y * length(MODEL_MATRIX[1].xyz);
	sky_open = canopy_open(place);
	float wave = 0.5 + 0.3 * sin(TIME * 0.42 + dot(place, vec3(0.5, 0.6, 0.4))) + 0.2 * sin(TIME * 0.9 - dot(place, vec3(0.8, 0.3, -0.6)));
	glows = mix(1.0 - glow_sinks, 1.0, wave);
}

void fragment() {
	vec4 bark = texture(albedo_texture, UV);
	vec3 colour = bark.rgb * tint.rgb * copy_brightness;
	vec3 sides = pow(abs(facing), vec3(4.0));
	sides /= sides.x + sides.y + sides.z;
	vec3 at = place / moss_size;
	vec4 moss = texture(moss_texture, at.zy) * sides.x + texture(moss_texture, at.xz) * sides.y + texture(moss_texture, at.xy) * sides.z;
	// Clouds of it, larger than any tile.
	float to_x = sides.x / max(sides.x + sides.z, 1e-4);
	float patches = mix(texture(moss_texture, at.xy * 0.17).a, texture(moss_texture, at.zy * 0.17).a, to_x) - 0.5;
	float broad = mix(texture(moss_texture, at.xy * vec2(0.05, 0.03) + 0.3).a, texture(moss_texture, at.zy * vec2(0.05, 0.03) + 0.3).a, to_x) - 0.5;
	float thick = moss_anywhere + moss_at_foot * (1.0 - smoothstep(0.0, moss_up_to, above)) + moss_on_top * smoothstep(0.1, 0.8, facing.y) + 0.9 * patches + 0.9 * broad;
	// On a ridge of the bark it is thin, and shows what is below.
	float mossy = smoothstep(0.5, 1.15, thick + 0.75 * bark.a + 0.5 * (moss.a - 0.5));
	float shines = mossy * mix(0.3, 1.0, smoothstep(0.1, 0.9, thick));
	colour = mix(colour, moss.rgb * moss_tint.rgb * mix(0.55, 1.15, moss.a) * mix(0.8, 1.0, bark.a), mossy);
	METALLIC = 0.0;
	ROUGHNESS = mix(roughness, 1.0, mossy);
	sky_tint = vec3(1.0);
	AO = sky_open * mix(0.6, 1.0, smoothstep(-0.1, 0.8, above));
	mirrored = mirror * (1.0 - 0.8 * mossy);
	SPECULAR = mirrored;
#ifdef FOR_PICTURE
	ALBEDO = FOR_PICTURE == 1 ? vec3(3.0 * dot(colour, vec3(0.2126, 0.7152, 0.0722)), shines, 1.0) : NORMAL * 0.5 + 0.5;
#else
	ALBEDO = colour;
	NORMAL_MAP = mix(texture(normal_texture, UV).rgb, vec3(0.5, 0.5, 1.0), 0.6 * mossy);
	NORMAL_MAP_DEPTH = normal_strength;
	// The moss is no lamp: its tufts are lighter than what lies between them.
	EMISSION = mix(glow_color.rgb, glow_deep.rgb, shines * shines) * (shines * glow_strength * glows * mix(0.3, 1.5, moss.a) * mix(1.0, glow_by_day, twilight));
#endif
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
