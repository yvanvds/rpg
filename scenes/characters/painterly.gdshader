// An opaque painterly character surface: skin, eyes, cloth. See
// painterly.gdshaderinc.
shader_type spatial;

#include "res://scenes/characters/painterly.gdshaderinc"

void fragment() {
	ALBEDO = painterly_albedo(UV).rgb;
	ROUGHNESS = 1.0;
}
