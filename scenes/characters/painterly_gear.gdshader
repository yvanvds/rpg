// A painterly gear piece (docs/DESIGN.md, "Gear"): painterly.gdshader with
// up to three tints. tools/blender/fit_gear.py bakes each piece a light
// albedo and a tint mask (R, G and B where the primary, secondary and trim
// channels lie); the albedo is multiplied by the channel's tint there and
// left as it is where the mask is black. CharacterGear sets the tints per
// instance, so every character wearing a piece shares the one material.
// See painterly.gdshaderinc.
shader_type spatial;

#include "res://scenes/characters/painterly.gdshaderinc"

uniform sampler2D tint_mask : hint_default_black, filter_linear_mipmap;
instance uniform vec4 tint_primary : source_color = vec4(1.0);
instance uniform vec4 tint_secondary : source_color = vec4(1.0);
instance uniform vec4 tint_trim : source_color = vec4(1.0);

void fragment() {
	vec3 mask = texture(tint_mask, UV).rgb;
	vec3 tinted = mask.r * tint_primary.rgb + mask.g * tint_secondary.rgb + mask.b * tint_trim.rgb;
	vec3 dye = tinted + vec3(1.0 - min(mask.r + mask.g + mask.b, 1.0));
	ALBEDO = painterly_albedo(UV).rgb * dye;
	ROUGHNESS = 1.0;
}
