// The leaves of a bed bush (#465): cards, cut out of a texture, with the light of the round bush and not of each card; bed_bush.gdshaderinc moves them.
// UV2.x is how many metres one moves in a strong wind, and UV2.y a chance.
shader_type spatial;
render_mode cull_disabled;

#include "res://scenes/shaders/painterly_light.gdshaderinc"
#include "res://scenes/shaders/rain.gdshaderinc"
#include "res://scenes/world/bed_bush.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;
uniform vec4 tint : source_color = vec4(0.8, 0.95, 0.7, 1.0);
uniform vec4 tint_other : source_color = vec4(0.95, 1.0, 0.8, 1.0);
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.42;
uniform vec4 backlight_color : source_color = vec4(0.95, 1.0, 0.6, 1.0);
uniform float backlight_strength : hint_range(0.0, 1.0) = 0.4;
uniform float roughness : hint_range(0.0, 1.0) = 0.8;
uniform float mirror : hint_range(0.0, 1.0) = 0.18;
uniform float last_mip = 4.0;
uniform vec2 wind_way = vec2(0.86, 0.5);

global uniform float wind_bends;

varying float mirrored;

void vertex() {
	VERTEX = bed_place(VERTEX, COLOR, MODEL_MATRIX);
	vec3 place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sky_open = canopy_open(place);
	float slow = TIME * 1.1 - dot(place.xz, wind_way) * 0.8;
	float quick = TIME * 2.9 + 17.0 * UV2.y;
	vec2 bend = (wind_way * (0.4 + 0.5 * sin(slow)) + 0.3 * vec2(-wind_way.y, wind_way.x) * sin(quick)) * UV2.x * wind_bends;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(bend.x, 0.3 * UV2.x * wind_bends * sin(quick * 1.3), bend.y, 0.0)).xyz;
}

void fragment() {
	if (bed_is_gone(length(VERTEX), FRAGCOORD.xy)) {
		discard;
	}
	vec2 size = vec2(textureSize(albedo_texture, 0));
	vec2 texel = UV * size;
	float mip = 0.5 * log2(max(max(dot(dFdx(texel), dFdx(texel)), dot(dFdy(texel), dFdy(texel))), 1e-6));
	vec4 albedo = textureLod(albedo_texture, UV, clamp(mip - 0.4, 0.0, last_mip));
	ALBEDO = albedo.rgb * mix(tint.rgb, tint_other.rgb, UV2.y) * mix(0.42, 1.0, COLOR.r) * (0.86 + 0.28 * fract(UV2.y * 7.3)) * mix(1.0, 0.8, rain_state.x);
	ALPHA = albedo.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = mix(roughness, 0.45, rain_state.x);
	mirrored = mirror;
	SPECULAR = mirrored;
	AO = sky_open * mix(0.5, 1.0, COLOR.r);
}

void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	vec3 light = painterly_light(LIGHT_COLOR, LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT);
	vec3 comes = light * painterly_shadow(ATTENUATION, LIGHT_IS_DIRECTIONAL, FRAGCOORD);
	DIFFUSE_LIGHT += comes * painterly_lit(n_dot_l, reach);
	DIFFUSE_LIGHT += comes * backlight_color.rgb * backlight_strength * clamp(0.25 - n_dot_l, 0.0, 1.0);
	DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL);
	SPECULAR_LIGHT += light * painterly_glint(ATTENUATION, LIGHT_IS_DIRECTIONAL) * painterly_highlight(NORMAL, LIGHT, VIEW, ROUGHNESS, vec3(0.16 * mirrored * mirrored));
}
