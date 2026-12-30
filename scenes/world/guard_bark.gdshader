// The bark of the guard trees (#460; docs/design/trees-and-foliage.md, "The guard trees"): an albedo and a normal map in the light that everything shares, moss where the mesh says that it can grow, and bare
// wood where the bark is beaten off. The limbs move, so all of it goes by the texture's own places and not by where in the world it is.
//
// COLOR.r says how mossy it can be, COLOR.g how much light comes there, and COLOR.b how far the bark is gone.
shader_type spatial;

#include "res://scenes/shaders/painterly_light.gdshaderinc"
#include "res://scenes/shaders/rain.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float normal_strength : hint_range(0.0, 3.0) = 1.4;
uniform float roughness : hint_range(0.0, 1.0) = 0.9;
uniform float mirror : hint_range(0.0, 1.0) = 0.3;
uniform sampler2D moss_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 moss_tint : source_color = vec4(0.75, 0.78, 0.55, 1.0);
uniform float moss : hint_range(0.0, 1.0) = 0.7;
// The wood under the bark, and the earth that stays on it.
uniform vec4 wood : source_color = vec4(0.6, 0.5, 0.37, 1.0);
uniform vec4 earth : source_color = vec4(0.3, 0.22, 0.14, 1.0);

varying float mirrored;
varying vec3 sky_tint;

void vertex() {
	sky_open = canopy_open((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec3 bark = texture(albedo_texture, UV).rgb * tint.rgb;
	float light = dot(bark, vec3(0.2126, 0.7152, 0.0722));
	vec4 grown = texture(moss_texture, UV);
	float broad = texture(moss_texture, UV * vec2(1.0, 0.37) + 0.31).a - 0.5;
	// It stays in the furrows where the bark is going.
	float gone = smoothstep(0.35, 0.6, COLOR.b + 0.9 * (light - 0.16) + 0.5 * broad);
	vec3 bare = wood.rgb * mix(0.62, 1.2, smoothstep(0.04, 0.34, light));
	bare = mix(bare, earth.rgb, 0.65 * smoothstep(0.05, 0.4, broad + 0.35 * COLOR.b));
	vec3 colour = mix(bark, bare, gone);
	// More of it on the side that faces up.
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float mossy = moss * (1.0 - gone) * smoothstep(0.62, 0.92, COLOR.r + 0.9 * broad + 0.16 * up);
	colour = mix(colour, grown.rgb * moss_tint.rgb, mossy);
	float wet = rain_state.x * smoothstep(-0.3, 0.4, up);
	ALBEDO = colour * mix(0.55, 1.0, COLOR.g) * mix(1.0, 0.62, wet);
	METALLIC = 0.0;
	ROUGHNESS = mix(mix(roughness, 1.0, mossy), 0.5, wet);
	sky_tint = vec3(1.0);
	NORMAL_MAP = mix(texture(normal_texture, UV).rgb, vec3(0.5, 0.5, 1.0), max(0.7 * mossy, 0.3 * gone));
	NORMAL_MAP_DEPTH = normal_strength;
	AO = sky_open * mix(0.3, 1.0, COLOR.g);
	mirrored = mirror * (1.0 - 0.8 * mossy);
	SPECULAR = mirrored;
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
