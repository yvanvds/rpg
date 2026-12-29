// The bark of the trees of a wet forest (#412; docs/design/trees-and-foliage.md, "The trees of the Gloamwood"): as painterly_prop.gdshader has it, an
// albedo and a normal map in the light that everything shares, with the ground's own moss on what faces up, and climbing from the ground.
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
uniform float moss_size = 1.1;
uniform vec4 moss_tint : source_color = vec4(0.62, 0.78, 0.6, 1.0);
// How much of it there is at the foot, and up to how many metres it climbs.
uniform float moss_at_foot : hint_range(0.0, 1.0) = 0.8;
uniform float moss_up_to = 6.0;
// How much lies on what faces up.
uniform float moss_on_top : hint_range(0.0, 1.0) = 0.8;
// How green the bark is below the metal in it (#456), where the red of its colour says that verdigris ran down.
uniform float verdigris : hint_range(0.0, 1.0) = 0.0;
uniform vec4 verdigris_color : source_color = vec4(0.55, 0.68, 0.57, 1.0);

instance uniform float brightness : hint_range(0.0, 2.0), instance_index(1) = 1.0;
varying flat float copy_brightness;
varying vec3 place;
varying vec3 facing;
varying float above;
varying float mirrored;
varying vec3 sky_tint;

void vertex() {
	copy_brightness = INSTANCE_CUSTOM.r > 0.0 ? INSTANCE_CUSTOM.r : brightness;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(mat3(MODEL_MATRIX) * (NORMAL / vec3(dot(MODEL_MATRIX[0], MODEL_MATRIX[0]), dot(MODEL_MATRIX[1], MODEL_MATRIX[1]), dot(MODEL_MATRIX[2], MODEL_MATRIX[2]))));
	above = VERTEX.y * length(MODEL_MATRIX[1].xyz);
	sky_open = canopy_open(place);
}

void fragment() {
	vec3 colour = texture(albedo_texture, UV).rgb * tint.rgb * copy_brightness;
	vec3 sides = pow(abs(facing), vec3(4.0));
	sides /= sides.x + sides.y + sides.z;
	vec3 at = place / moss_size;
	vec4 moss = texture(moss_texture, at.zy) * sides.x + texture(moss_texture, at.xz) * sides.y + texture(moss_texture, at.xy) * sides.z;
	// Clouds of it, larger than any tile.
	float patches = texture(moss_texture, vec2(at.x + at.z, at.y) * 0.23).a - 0.5;
	float broad = texture(moss_texture, vec2(at.x - at.z, at.y * 0.6) * 0.07 + 0.3).a - 0.5;
	float grown = moss_at_foot * (1.0 - smoothstep(0.0, moss_up_to, above)) + moss_on_top * smoothstep(0.1, 0.7, facing.y);
	float mossy = smoothstep(0.45, 0.75, grown + 1.4 * patches + 1.3 * broad + 0.35 * (moss.a - 0.5)) * step(0.01, grown);
	colour = mix(colour, moss.rgb * moss_tint.rgb, mossy);
	if (verdigris > 0.0) {
		// In runs, narrow and long, thinner on the ridges.
		float runs = texture(moss_texture, vec2((at.x - at.z) * 0.9, at.y * 0.09)).a - 0.5;
		float stain = verdigris * smoothstep(0.35, 1.0, COLOR.r * 0.75 + 1.8 * runs * step(0.01, COLOR.r));
		colour = mix(colour, verdigris_color.rgb * (0.35 + 1.6 * dot(colour, vec3(0.2126, 0.7152, 0.0722))), stain);
	}
	ALBEDO = colour;
	METALLIC = 0.0;
	ROUGHNESS = mix(roughness, 1.0, mossy);
	sky_tint = vec3(1.0);
	NORMAL_MAP = mix(texture(normal_texture, UV).rgb, vec3(0.5, 0.5, 1.0), 0.6 * mossy);
	NORMAL_MAP_DEPTH = normal_strength;
	// Little light of the sky comes in the corners between its roots.
	AO = sky_open * mix(0.55, 1.0, smoothstep(-0.1, 0.9, above));
	mirrored = mirror * (1.0 - 0.8 * mossy);
	SPECULAR = mirrored;
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
