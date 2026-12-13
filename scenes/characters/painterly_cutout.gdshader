// A cut-out painterly character surface, for cards with an alpha mask:
// eyebrows and eyelashes. See painterly.gdshaderinc.
shader_type spatial;
render_mode cull_disabled;

#include "res://scenes/characters/painterly.gdshaderinc"

uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.35;

void fragment() {
	vec4 albedo = painterly_albedo(UV);
	ALBEDO = albedo.rgb;
	ALPHA = albedo.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
	ROUGHNESS = 1.0;
}
