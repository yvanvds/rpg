// What is under the leaves of a bed bush, and what it is lined with (#465): dark twigs and moss outside, and in the hollow a thick, pale down that catches the light at its edges. bed_bush.gdshaderinc moves it.
shader_type spatial;
render_mode cull_disabled;

#include "res://scenes/shaders/painterly_light.gdshaderinc"
#include "res://scenes/shaders/rain.gdshaderinc"
#include "res://scenes/world/bed_bush.gdshaderinc"

uniform sampler2D moss_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float moss_size = 0.55;
uniform vec4 outside : source_color = vec4(0.95, 1.05, 1.15, 1.0);
uniform vec4 down : source_color = vec4(0.97, 0.9, 0.62, 1.0);
// The light in the down at its edges.
uniform float down_sheen : hint_range(0.0, 1.0) = 0.35;

varying vec3 local;
varying vec3 own_facing;
varying float mirrored;

void vertex() {
	local = VERTEX;
	own_facing = NORMAL;
	VERTEX = bed_place(VERTEX, COLOR, MODEL_MATRIX);
	sky_open = canopy_open((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	if (bed_is_gone(length(VERTEX), FRAGCOORD.xy)) {
		discard;
	}
	vec3 sides = pow(abs(normalize(own_facing)), vec3(4.0));
	sides /= sides.x + sides.y + sides.z;
	vec3 at = local / moss_size;
	vec4 moss = texture(moss_texture, at.zy) * sides.x + texture(moss_texture, at.xz) * sides.y + texture(moss_texture, at.xy) * sides.z;
	float broad = texture(moss_texture, local.xz * 0.45 + local.y * 0.3).a - 0.5;
	float lining = smoothstep(0.35, 0.65, COLOR.g + 0.5 * broad + 0.3 * (moss.a - 0.5));
	float light_ = dot(moss.rgb, vec3(0.2126, 0.7152, 0.0722));
	// The down has the lie of the moss, and a colour of its own.
	vec3 soft = down.rgb * mix(0.62, 1.12, smoothstep(0.02, 0.2, light_)) * (1.0 + 0.35 * broad);
	ALBEDO = mix(moss.rgb * outside.rgb, soft, lining) * mix(0.55, 1.0, COLOR.r) * mix(1.0, 0.85, rain_state.x);
	vec3 bumps = texture(moss_normal, at.xz).rgb * 2.0 - 1.0;
	vec3 n = normalize(own_facing + 0.7 * vec3(bumps.x, 0.0, -bumps.y));
	n = FRONT_FACING ? n : -n;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 1.0;
	mirrored = 0.1;
	SPECULAR = mirrored;
	AO = sky_open * mix(0.4, 1.0, COLOR.r);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO *= 1.0 + down_sheen * rim * lining;
}

void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	vec3 light = painterly_light(LIGHT_COLOR, LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT);
	vec3 comes = light * painterly_shadow(ATTENUATION, LIGHT_IS_DIRECTIONAL, FRAGCOORD);
	DIFFUSE_LIGHT += comes * painterly_lit(n_dot_l, reach);
	DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL);
}
