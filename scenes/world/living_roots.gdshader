// The wood of the bridges that mages grew out of roots (#464; docs/design/trees-and-foliage.md, "The bridges of roots"): bark with the ground's own moss on it, as mossy_bark.gdshader has it, and
// bare, pale wood where people walk and where their hands go, by the red of the vertex colour. Its green says how much moss can grow there: none under water, less in the wind.
shader_type spatial;

#include "res://scenes/shaders/painterly_light.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.9;
uniform float mirror : hint_range(0.0, 1.0) = 0.3;
// The wood below the bark, which feet have laid bare, and how smooth they made it.
uniform sampler2D worn_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 worn_tint : source_color = vec4(0.62, 0.5, 0.37, 1.0);
uniform float worn_roughness : hint_range(0.0, 1.0) = 0.6;
// Metres that a tile of the moss covers.
uniform sampler2D moss_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float moss_size = 1.1;
uniform vec4 moss_tint : source_color = vec4(0.62, 0.78, 0.6, 1.0);
uniform float moss_everywhere : hint_range(0.0, 1.0) = 0.3;
uniform float moss_on_top : hint_range(0.0, 1.0) = 0.6;

instance uniform float brightness : hint_range(0.0, 2.0), instance_index(1) = 1.0;
varying vec3 place;
varying vec3 facing;
varying float mirrored;
varying vec3 sky_tint;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(mat3(MODEL_MATRIX) * NORMAL);
	sky_open = canopy_open(place);
}

void fragment() {
	vec3 colour = texture(albedo_texture, UV).rgb * tint.rgb * brightness;
	vec3 sides = pow(abs(facing), vec3(4.0));
	sides /= sides.x + sides.y + sides.z;
	vec3 at = place / moss_size;
	vec4 moss = texture(moss_texture, at.zy) * sides.x + texture(moss_texture, at.xz) * sides.y + texture(moss_texture, at.xy) * sides.z;
	// Clouds of it, larger than any tile.
	float patches = texture(moss_texture, vec2(at.x + at.z, at.y) * 0.23).a - 0.5;
	float broad = texture(moss_texture, vec2(at.x - at.z, at.y * 0.6) * 0.07 + 0.3).a - 0.5;
	float worn = smoothstep(0.3, 0.72, COLOR.r + 0.45 * patches + 0.3 * (moss.a - 0.5));
	float grown = (moss_everywhere + moss_on_top * smoothstep(0.0, 0.7, facing.y)) * COLOR.g * (1.0 - worn);
	float mossy = smoothstep(0.4, 0.72, grown + 1.4 * patches + 1.1 * broad + 0.35 * (moss.a - 0.5)) * step(0.02, grown);
	vec3 bare = texture(worn_texture, UV * vec2(1.0, 0.8)).rgb * worn_tint.rgb;
	// Dirt stays in what the bark leaves low.
	bare *= mix(0.72, 1.0, smoothstep(0.05, 0.28, dot(colour, vec3(0.2126, 0.7152, 0.0722))));
	colour = mix(colour, bare, worn);
	colour = mix(colour, moss.rgb * moss_tint.rgb, mossy);
	ALBEDO = colour;
	METALLIC = 0.0;
	ROUGHNESS = mix(mix(roughness, worn_roughness, worn), 1.0, mossy);
	sky_tint = vec3(1.0);
	NORMAL_MAP = mix(texture(normal_texture, UV).rgb, vec3(0.5, 0.5, 1.0), max(0.6 * mossy, 0.75 * worn));
	NORMAL_MAP_DEPTH = normal_strength;
	// Little light of the sky comes between the roots and below them.
	AO = sky_open * COLOR.b;
	mirrored = mirror * (1.0 - 0.8 * mossy);
	SPECULAR = mirrored;
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
