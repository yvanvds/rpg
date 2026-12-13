// The painterly eyes: painterly.gdshader with the irises coloured. The eye
// texture's irises are grey (tools/blender/build_base_body.py), and the iris
// mask (white on the irises) lets the character's eye colour multiply them
// alone, not the whites. CharacterAppearance sets the eye colour per
// instance, so every character shares the one material. See
// painterly.gdshaderinc.
shader_type spatial;

#include "res://scenes/characters/painterly.gdshaderinc"

uniform sampler2D iris_mask : hint_default_black, filter_linear;
// The eye colour; the default is CharacterAppearance.DEFAULT_EYE_COLOR.
instance uniform vec4 eye_color : source_color = vec4(0.419608, 0.290196, 0.168627, 1.0);

void fragment() {
	float iris = texture(iris_mask, UV).r;
	ALBEDO = painterly_albedo(UV).rgb * mix(vec3(1.0), eye_color.rgb, iris);
	ROUGHNESS = 1.0;
}
