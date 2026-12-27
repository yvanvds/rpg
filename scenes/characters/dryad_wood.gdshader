// The wood, the moss and the fungi of a dryad (docs/design/dryads.md; #385). The bark's picture is grey: the kind
// of tree gives it its two tones, per instance (DryadBody). The vertex colour, from tools/blender/build_dryad.py: how
// much light comes there (r), which of the tones (g), moss (b), and 1 for wood, 0.5 for fungus (a).
shader_type spatial;
// One sees into the mouth and between the stems.
render_mode cull_disabled;

#include "res://scenes/shaders/painterly_light.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_depth : hint_range(0.0, 3.0) = 1.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.82;
uniform vec4 moss_light : source_color = vec4(0.42, 0.47, 0.15, 1.0);
uniform vec4 moss_dark : source_color = vec4(0.17, 0.23, 0.07, 1.0);
uniform vec4 fungus_light : source_color = vec4(0.80, 0.66, 0.46, 1.0);
uniform vec4 fungus_dark : source_color = vec4(0.52, 0.33, 0.18, 1.0);
// The branches have both materials, whose instance uniforms must not lie on each other.
instance uniform vec4 bark_light : source_color, instance_index(0) = vec4(0.56, 0.48, 0.38, 1.0);
instance uniform vec4 bark_dark : source_color, instance_index(1) = vec4(0.33, 0.26, 0.18, 1.0);
varying float mirrored;
varying vec3 sky_tint;

void vertex() {
	sky_open = canopy_open((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	float grey = texture(albedo_texture, UV).r;
	vec3 color = mix(bark_dark.rgb, bark_light.rgb, COLOR.g) * grey;
	float fungus = 1.0 - smoothstep(0.55, 0.95, COLOR.a);
	color = mix(color, mix(fungus_dark.rgb, fungus_light.rgb, COLOR.r), fungus);
	// Moss sits in the furrows first.
	float moss = smoothstep(0.35, 0.65, COLOR.b + (0.75 - grey) * 0.6) * (1.0 - fungus);
	color = mix(color, mix(moss_dark.rgb, moss_light.rgb, COLOR.g), moss);
	ALBEDO = color * COLOR.r * COLOR.r * (FRONT_FACING ? 1.0 : 0.25);
	AO = COLOR.r * sky_open;
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = normal_depth * (1.0 - 0.8 * moss);
	ROUGHNESS = mix(roughness, 1.0, moss);
	mirrored = 0.35 * COLOR.r * (1.0 - moss);
	SPECULAR = mirrored;
	sky_tint = vec3(1.0);
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
