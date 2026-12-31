// The water in a trough or a barrel (#495; docs/design/plots.md): dark, still, and with the sky in it.
shader_type spatial;

#include "res://scenes/shaders/painterly_light.gdshaderinc"
#include "res://scenes/shaders/rain.gdshaderinc"

uniform sampler2D ripple_texture : filter_linear_mipmap, repeat_enable;
uniform vec4 deep : source_color = vec4(0.09, 0.11, 0.08, 1.0);

varying float mirrored;
varying vec3 sky_tint;
varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sky_open = canopy_open(place);
}

void fragment() {
	vec2 lean = 0.035 * (texture(ripple_texture, place.xz * 0.5 + 0.02 * TIME).rg + texture(ripple_texture, place.zx * 0.8 - 0.015 * TIME).ba - 1.0);
	lean += rain_rings(place.xz, length(fwidth(place.xz)));
	NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(lean.x, 1.0, lean.y));
	ALBEDO = deep.rgb;
	ROUGHNESS = 0.06;
	sky_tint = vec3(1.0);
	mirrored = 0.6;
	SPECULAR = mirrored;
	AO = sky_open;
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
