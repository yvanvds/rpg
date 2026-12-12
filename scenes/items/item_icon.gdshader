// An item icon with the item's tint: the icon (rendered with its tinted
// parts in white) is multiplied by the tint where its mask is white.
// See ItemVisuals.setup_icon().
shader_type canvas_item;

uniform sampler2D tint_mask : hint_default_black;
uniform vec4 tint : source_color = vec4(1.0);

void fragment() {
	// COLOR comes in as the icon's texel times the modulate colour.
	float mask = texture(tint_mask, UV).r;
	COLOR.rgb *= mix(vec3(1.0), tint.rgb, mask);
}
