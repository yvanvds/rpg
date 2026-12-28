// The look of what lies in the woods (#400; docs/design/trees-and-foliage.md, "Dead wood and boulders"): fallen trunks, stumps, roots and
// boulders. As painterly_prop.gdshader has it, an albedo and a normal map in the light that everything shares, and on top of that what makes
// it belong to the place where it lies: moss on what faces up, earth at its foot, and rain that wets it.
//
// FallenField lists the copies, and gives each in INSTANCE_CUSTOM: how light it is, how mossy it is, 0 to 1, how damp it is, and a chance.
// COLOR is what the texture is multiplied with, such as the dark inside of a hollow.
shader_type spatial;

#include "res://scenes/shaders/painterly_light.gdshaderinc"
#include "res://scenes/shaders/rain.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.9;
uniform float mirror : hint_range(0.0, 1.0) = 0.3;
// The ground's own moss, and metres that a tile of it covers.
uniform sampler2D moss_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float moss_size = 1.3;
uniform vec4 moss_tint : source_color = vec4(0.78, 0.8, 0.66, 1.0);
// How much of the moss there can be on this material, 0 to 1.
uniform float moss_takes : hint_range(0.0, 1.0) = 1.0;
// A finer structure over a texture that is coarse, or none, and metres that a tile of it covers.
uniform sampler2D detail_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform float detail_size = 0.9;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.0;
// The earth and the leaves at its foot, and up to how many metres.
uniform vec4 earth : source_color = vec4(0.2, 0.15, 0.1, 1.0);
uniform float earth_up_to = 0.16;

varying flat vec4 copy;
varying vec3 place;
varying vec3 facing;
varying float above;
varying float mirrored;
varying vec3 sky_tint;

void vertex() {
	// One that is not in a list, as in a picture for review.
	copy = INSTANCE_CUSTOM.x > 0.0 ? INSTANCE_CUSTOM : vec4(0.9, 0.35, 0.3, 0.5);
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(mat3(MODEL_MATRIX) * (NORMAL / vec3(dot(MODEL_MATRIX[0], MODEL_MATRIX[0]), dot(MODEL_MATRIX[1], MODEL_MATRIX[1]), dot(MODEL_MATRIX[2], MODEL_MATRIX[2]))));
	// It lies with its own level on the ground.
	above = VERTEX.y * length(MODEL_MATRIX[1].xyz);
	sky_open = canopy_open(place);
	if (COLOR.a < 0.5) {
		// Of RockField: how the ground lies there, and no colour.
		COLOR = vec4(1.0);
	}
}

void fragment() {
	vec3 colour = texture(albedo_texture, UV).rgb * tint.rgb * COLOR.rgb * copy.x;
	vec3 sides = pow(abs(facing), vec3(4.0));
	sides /= sides.x + sides.y + sides.z;
	if (detail_strength > 0.0) {
		vec3 at = place / detail_size;
		vec3 detail = texture(detail_texture, at.zy).rgb * sides.x + texture(detail_texture, at.xz).rgb * sides.y + texture(detail_texture, at.xy).rgb * sides.z;
		colour *= mix(1.0, clamp(dot(detail, vec3(0.2126, 0.7152, 0.0722)) / 0.13, 0.35, 1.9), detail_strength);
	}
	// Two sizes of it, so that no tile shows.
	vec4 grown = texture(moss_texture, place.xz / moss_size + copy.w * 7.0);
	float patches = texture(moss_texture, place.xz / (moss_size * 3.7) + place.y * 0.11 + copy.w * 3.0).a;
	float broad = texture(moss_texture, place.zx / (moss_size * 1.9) + place.y * 0.23 - copy.w * 5.0).a;
	float up = facing.y + 0.9 * (patches - 0.5) + 0.8 * (broad - 0.5) + 0.4 * (grown.a - 0.5);
	float mossy = moss_takes * smoothstep(1.02 - 1.5 * copy.y, 1.32 - 1.5 * copy.y, up) * smoothstep(0.0, 0.12, copy.y);
	// On the walls it hangs down from the top, and is the texture seen from aside.
	vec3 moss = mix(texture(moss_texture, place.zy / moss_size).rgb * sides.x + texture(moss_texture, place.xy / moss_size).rgb * sides.z, grown.rgb, smoothstep(0.2, 0.7, sides.y));
	colour = mix(colour, moss * moss_tint.rgb, mossy);
	float low = 1.0 - smoothstep(0.0, earth_up_to, above + 0.1 * (patches - 0.5) + 0.08 * (grown.a - 0.5));
	colour = mix(colour, earth.rgb * (0.6 + 0.8 * grown.a), 0.75 * low);

	float wet = max(0.35 * copy.z * (1.0 - smoothstep(0.1, 0.7, above)), rain_state.x * smoothstep(-0.3, 0.4, facing.y));
	ALBEDO = colour * mix(1.0, 0.6, wet);
	ROUGHNESS = mix(mix(roughness, 1.0, mossy), 0.45, wet * (1.0 - 0.6 * mossy));
	METALLIC = 0.0;
	sky_tint = vec3(1.0);
	NORMAL_MAP = mix(texture(normal_texture, UV).rgb, vec3(0.5, 0.5, 1.0), 0.8 * mossy);
	NORMAL_MAP_DEPTH = normal_strength;
	// Between it and the ground hardly any light of the sky comes.
	AO = sky_open * mix(0.45, 1.0, smoothstep(-0.02, 0.3, above));
	mirrored = mirror * (1.0 - 0.8 * mossy);
	SPECULAR = mirrored;
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
