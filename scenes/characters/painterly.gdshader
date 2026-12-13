// An opaque painterly character surface: skin and underwear, cut away in the
// body zones the character's gear hides. See painterly.gdshaderinc.
shader_type spatial;

#include "res://scenes/characters/painterly.gdshaderinc"

void fragment() {
	if (painterly_hidden()) {
		discard;
	}
	ALBEDO = painterly_albedo(UV).rgb;
	ROUGHNESS = 1.0;
}
