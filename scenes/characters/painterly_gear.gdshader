// A gear piece (docs/design/gear.md), and the underwear: up to three tints, each with a roughness and a
// metal of its own. tools/blender/fit_gear.py bakes each piece a light albedo and a tint mask (R, G and
// B where the primary, secondary and trim channels lie); the albedo is multiplied by the channel's tint
// there and left as it is where the mask is black. CharacterGear sets the tints per instance, so every
// character wearing a piece shares the one material. See painterly.gdshaderinc.
shader_type spatial;

#include "res://scenes/characters/painterly.gdshaderinc"

uniform sampler2D tint_mask : hint_default_black, filter_linear_mipmap;
instance uniform vec4 tint_primary : source_color = vec4(1.0);
instance uniform vec4 tint_secondary : source_color = vec4(1.0);
instance uniform vec4 tint_trim : source_color = vec4(1.0);
// For the primary, secondary and trim channels, and for the rest.
uniform vec4 roughness = vec4(0.85);
uniform vec4 metal = vec4(0.0);
// How much rougher a place is that is painted dark.
uniform float roughness_painted : hint_range(0.0, 1.0) = 0.1;
// 0.5 mirrors 4% of what falls straight on it, where it is not metal.
uniform float mirror : hint_range(0.0, 1.0) = 0.35;
// Under an open sky a metal would be as blue as that sky: this takes some of it away (painterly_sky_tint()).
uniform vec3 metal_warmth = vec3(1.5, 0.94, 0.52);
varying float mirrored;
varying vec3 sky_tint;

void fragment() {
	if (painterly_hidden()) {
		discard;
	}
	vec4 mask = vec4(texture(tint_mask, UV).rgb, 0.0);
	mask.a = 1.0 - min(mask.r + mask.g + mask.b, 1.0);
	vec3 dye = mask.r * tint_primary.rgb + mask.g * tint_secondary.rgb + mask.b * tint_trim.rgb + vec3(mask.a);
	mask /= mask.r + mask.g + mask.b + mask.a;
	vec3 painted = painterly_albedo(UV).rgb;
	METALLIC = dot(metal, mask);
	sky_tint = painterly_sky_tint(METALLIC, metal_warmth, NORMAL, VIEW, INV_VIEW_MATRIX);
	ALBEDO = painted * dye * sky_tint;
	float dark = 1.0 - dot(painted, vec3(0.2126, 0.7152, 0.0722));
	ROUGHNESS = clamp(dot(roughness, mask) + (dark - 0.5) * roughness_painted, 0.12, 1.0);
	mirrored = mirror;
	SPECULAR = mirrored;
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
