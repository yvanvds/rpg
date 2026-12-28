// The thorns of the glassthorn (#415; docs/design/trees-and-foliage.md, "Cacti and other plants of the desert"): amber that one sees into. With the sun behind them they
// light up; at night they are dark.
//
// UV.x is how far up its thorn a place is, 0 to 1, and UV.y a chance of that thorn. The copies are listed as those of rock.gdshaderinc are.
shader_type spatial;

#include "res://scenes/shaders/painterly_light.gdshaderinc"
#include "res://scenes/shaders/rain.gdshaderinc"

uniform vec4 deep : source_color = vec4(0.40, 0.17, 0.04, 1.0);
uniform vec4 colour : source_color = vec4(0.80, 0.47, 0.02, 1.0);
uniform vec4 tip : source_color = vec4(1.0, 0.76, 0.12, 1.0);
// What of the sun comes through, and how strongly: all round, and straight towards it.
uniform vec4 through : source_color = vec4(1.0, 0.74, 0.10, 1.0);
uniform float through_all_round = 0.9;
uniform float through_ahead = 5.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.16;

varying flat vec4 copy;
varying float up;
varying float mirrored;

void vertex() {
	copy = INSTANCE_CUSTOM.x > 0.0 ? INSTANCE_CUSTOM : vec4(0.95, 0.0, 0.0, 0.5);
	up = UV.x;
	sky_open = canopy_open((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	float edge_on = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 seen = mix(deep.rgb, colour.rgb, smoothstep(0.0, 0.5, up + 0.25 * edge_on));
	seen = mix(seen, tip.rgb, smoothstep(0.55, 1.0, up));
	ALBEDO = seen * (0.8 + 0.4 * fract(UV.y * 13.7 + copy.w)) * copy.x;
	METALLIC = 0.0;
	ROUGHNESS = mix(roughness, 0.08, rain_state.x);
	AO = sky_open;
	mirrored = 0.62;
	SPECULAR = mirrored;
}

void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	vec3 light = painterly_light(LIGHT_COLOR, LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT);
	float shadow = painterly_shadow(ATTENUATION, LIGHT_IS_DIRECTIONAL, FRAGCOORD);
	DIFFUSE_LIGHT += light * shadow * painterly_lit(n_dot_l, reach);
	// It is in its own shadow with the sun behind it, but the light goes through.
	float ahead = pow(clamp(-dot(VIEW, LIGHT), 0.0, 1.0), 4.0);
	DIFFUSE_LIGHT += light * mix(1.0, shadow, 0.35) * through.rgb * (0.45 + 0.75 * up) * (through_all_round * clamp(0.4 - 0.6 * n_dot_l, 0.0, 1.0) + through_ahead * ahead);
	DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL);
	SPECULAR_LIGHT += light * painterly_glint(ATTENUATION, LIGHT_IS_DIRECTIONAL) * painterly_highlight(NORMAL, LIGHT, VIEW, ROUGHNESS, vec3(0.16 * mirrored * mirrored));
}
