// The bark of the emberroot (#410; docs/design/trees-and-foliage.md, "The rare trees"): black, and deep in its cracks it glows, as embers
// do. As painterly_prop.gdshader has it, an albedo and a normal map in the light that everything shares. The albedo's alpha says where it
// glows. The glow comes and goes slowly, a piece of the trunk at a time: it is nothing that burns.
//
// tools/render_tree_pictures.gd takes the glow along in the pictures from afar, when a material has a glow_strength.
shader_type spatial;

#include "res://scenes/shaders/painterly_light.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.85;
uniform float mirror : hint_range(0.0, 1.0) = 0.3;
// Where the crack is deepest it is nearer the second colour.
uniform vec4 glow_color : source_color = vec4(1.0, 0.36, 0.06, 1.0);
uniform vec4 glow_deep : source_color = vec4(1.0, 0.62, 0.2, 1.0);
uniform float glow_strength : hint_range(0.0, 10.0) = 1.6;
// How much less there is of it at its lowest.
uniform float glow_sinks : hint_range(0.0, 1.0) = 0.5;

instance uniform float brightness : hint_range(0.0, 2.0), instance_index(1) = 1.0;
varying flat float copy_brightness;
varying float glows;
varying float mirrored;
varying vec3 sky_tint;

void vertex() {
	copy_brightness = INSTANCE_CUSTOM.r > 0.0 ? INSTANCE_CUSTOM.r : brightness;
	vec3 place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sky_open = canopy_open(place);
	float wave = 0.5 + 0.3 * sin(TIME * 0.55 + dot(place, vec3(0.9, 1.1, 0.7))) + 0.2 * sin(TIME * 1.3 - dot(place, vec3(1.7, 0.6, -1.3)));
	// Nearest to the ground, where it comes from, it is strongest; in the twigs there is none.
	float up = length(MODEL_MATRIX[1].xyz) * VERTEX.y;
	glows = mix(1.0 - glow_sinks, 1.0, wave) * mix(1.0, 0.3, smoothstep(1.0, 7.0, up));
}

void fragment() {
	vec4 bark = texture(albedo_texture, UV);
	ALBEDO = bark.rgb * tint.rgb * copy_brightness;
	METALLIC = 0.0;
	ROUGHNESS = roughness;
	sky_tint = vec3(1.0);
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
	AO = sky_open;
	mirrored = mirror;
	SPECULAR = mirrored;
	EMISSION = mix(glow_color.rgb, glow_deep.rgb, bark.a * bark.a) * (bark.a * glow_strength * glows);
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
