// A painterly hairstyle or beard (docs/DESIGN.md, "Hair and beards"):
// painterly.gdshader in the character's hair colour.
// A style drawn with it has hair painted in neutral greys, and its sidecar
// gives its albedo's mean linear luminance over the hair (its "shade"); the
// hairstyles cut from AI busts were (until #206), and no style in
// assets/hair/ is now: the procedural ones are drawn in strands
// (painterly_hair_strands.gdshader). Here the albedo's
// light and dark, divided by that, times the hair colour, is the colour:
// the strands keep their painted shading, and the hair as a whole is the
// colour the character chose. HairStyle sets the albedo and the shade on
// each style's material; CharacterHair sets the colour per instance, so
// every character with a style shares its one material. Both faces are
// drawn: the cut leaves the shell open at the hairline and the nape.
// See painterly.gdshaderinc.
shader_type spatial;
render_mode cull_disabled;

#include "res://scenes/characters/painterly.gdshaderinc"

// The hair's mean linear luminance in albedo_texture.
uniform float shade : hint_range(0.001, 1.0) = 0.25;
// How much lighter than the hair colour the lightest strands may be.
uniform float lightest : hint_range(1.0, 4.0) = 1.6;
instance uniform vec4 hair_color : source_color = vec4(0.29, 0.2, 0.14, 1.0);

void fragment() {
	vec3 texel = painterly_albedo(UV).rgb;
	float light = dot(texel, vec3(0.2126, 0.7152, 0.0722)) / shade;
	ALBEDO = min(hair_color.rgb * clamp(light, 0.0, lightest), vec3(1.0));
	ROUGHNESS = 1.0;
}
