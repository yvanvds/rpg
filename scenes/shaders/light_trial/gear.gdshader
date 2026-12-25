// Gear and underwear in the trial of a smoother light (#284): painterly_gear.gdshader's colours,
// with a roughness and metal of its own for each of the three channels of the tint mask, and for
// what lies outside it. See smooth_light.gdshaderinc.
shader_type spatial;

#define PAINTERLY_OWN_LIGHT
#include "res://scenes/characters/painterly.gdshaderinc"
#include "res://scenes/shaders/light_trial/smooth_light.gdshaderinc"

uniform sampler2D tint_mask : hint_default_black, filter_linear_mipmap;
instance uniform vec4 tint_primary : source_color = vec4(1.0);
instance uniform vec4 tint_secondary : source_color = vec4(1.0);
instance uniform vec4 tint_trim : source_color = vec4(1.0);
// For the primary, secondary and trim channels, and for the rest.
uniform vec4 roughness = vec4(0.85);
uniform vec4 metal = vec4(0.0);
// The painted light and dark is wear and dirt too: how much rougher a dark place is.
uniform float roughness_painted : hint_range(0.0, 1.0) = 0.3;
uniform vec3 metal_warmth = vec3(1.1, 1.0, 0.82);
varying float mirrored;

void fragment() {
	if (painterly_hidden()) {
		discard;
	}
	vec4 mask = vec4(texture(tint_mask, UV).rgb, 0.0);
	mask.a = 1.0 - min(mask.r + mask.g + mask.b, 1.0);
	mask /= max(mask.r + mask.g + mask.b + mask.a, 0.001);
	vec3 dye = mask.r * tint_primary.rgb + mask.g * tint_secondary.rgb + mask.b * tint_trim.rgb + vec3(mask.a);
	vec4 painted = painterly_albedo(UV);
	ALBEDO = painted.rgb * dye;
	float dark = 1.0 - dot(painted.rgb, vec3(0.2126, 0.7152, 0.0722));
	// Metal under an open sky is a little less blue than that sky.
	ALBEDO *= mix(vec3(1.0), metal_warmth, dot(metal, mask));
	ROUGHNESS = clamp(dot(roughness, mask) + (dark - 0.5) * roughness_painted, 0.12, 1.0);
	METALLIC = dot(metal, mask);
	mirrored = 0.4;
	SPECULAR = mirrored;
}

#include "res://scenes/shaders/light_trial/surface_light.gdshaderinc"
