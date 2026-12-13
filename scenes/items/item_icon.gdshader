// An item icon with the item's tint: the icon (rendered with its tinted
// parts in white) is multiplied by the tint where its mask is white.
// A gear icon (three_channels) has a mask whose R, G and B mark the
// primary, secondary and trim channels, as the gear piece's own tint mask
// does (scenes/characters/painterly_gear.gdshader); each is multiplied by
// its own tint. See ItemVisuals.setup_icon().
shader_type canvas_item;

uniform sampler2D tint_mask : hint_default_black;
// The tint, and for a gear icon the primary channel's.
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 tint_secondary : source_color = vec4(1.0);
uniform vec4 tint_trim : source_color = vec4(1.0);
uniform bool three_channels = false;

void fragment() {
	// COLOR comes in as the icon's texel times the modulate colour.
	vec3 mask = texture(tint_mask, UV).rgb;
	if (three_channels) {
		vec3 tinted = mask.r * tint.rgb + mask.g * tint_secondary.rgb + mask.b * tint_trim.rgb;
		COLOR.rgb *= tinted + vec3(1.0 - min(mask.r + mask.g + mask.b, 1.0));
	} else {
		COLOR.rgb *= mix(vec3(1.0), tint.rgb, mask.r);
	}
}
