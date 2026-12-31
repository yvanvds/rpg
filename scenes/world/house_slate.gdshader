// The slates on a roof (#494; docs/design/houses.md, "What of, and in what shape"): split stone in rows down the slope, each a little over the ones below it. No two are as wide or
// of the same blue.
//
// UV is where it is in those rows, in metres: along the eaves, and down from the ridge (tools/houses/house_roof.gd). Not from how steep it is there, or a wave in the roof breaks them. COLOR.r is the root of how open a vertex is to the sky; UV2.y is how old the roof looks, 0 to 1.
shader_type spatial;

#include "res://scenes/shaders/painterly_light.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(0.36, 0.37, 0.385, 1.0);
uniform vec4 tint_other : source_color = vec4(0.36, 0.345, 0.32, 1.0);
uniform vec4 lichen : source_color = vec4(0.5, 0.5, 0.34, 1.0);
// Metres: how wide a slate is and how high the row of it that one sees.
uniform vec2 slate = vec2(0.3, 0.23);

varying float mirrored;
varying vec3 sky_tint;
varying float open;
varying vec3 place;
varying vec3 facing;

float chance(vec2 at) {
	return fract(sin(dot(at, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	sky_open = canopy_open((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
	open = COLOR.r * COLOR.r;
	place = VERTEX;
	facing = NORMAL;
}

void fragment() {
	// Not past what the corners say, as in house_outside.gdshader: or it twinkles from afar.
	float opens = clamp(open, 0.0, 1.0);
	float age = clamp(UV2.y, 0.0, 1.0);
	vec3 up = normalize(facing);
	float along = UV.x;
	float down = UV.y;
	// Not quite in line: they were laid by hand.
	down += 0.02 * sin(along * 1.9 + 0.7) + 0.012 * sin(along * 5.3);
	float row = floor(down / slate.y);
	float in_row = fract(down / slate.y);
	float s = along / slate.x + 0.5 * mod(row, 2.0) + 0.35 * chance(vec2(row, 3.0));
	float number = floor(s);
	float in_slate = fract(s);
	float own = chance(vec2(number, row));
	float other = chance(vec2(row, number + 17.0));
	// Its lower edge is where it was split.
	float low = 1.0 - 0.14 * other - 0.05 * sin(in_slate * 7.0 + own * 6.0);
	float pixel = max(fwidth(along / slate.x), fwidth(down / slate.y));
	float far = clamp(1.0 - pixel * 1.4, 0.0, 1.0);
	float gap = (1.0 - smoothstep(0.025, 0.05 + pixel, min(in_slate, 1.0 - in_slate))) * step(in_row, low);
	float under = smoothstep(low - pixel - 0.02, low, in_row);
	vec4 stone = texture(albedo_texture, vec2(along, down) / 1.1 + vec2(own, other));
	float light = dot(stone.rgb, vec3(0.333)) / max(dot(textureLod(albedo_texture, vec2(0.5), 16.0).rgb, vec3(0.333)), 0.01);
	vec3 albedo = mix(tint.rgb, tint_other.rgb, other) * mix(0.72, 1.28, mix(0.5, own, far)) * mix(1.0, light, 0.55);
	float large = textureLod(albedo_texture, place.xz * 0.11 + 0.2, 4.0).g / textureLod(albedo_texture, vec2(0.5), 16.0).g;
	albedo = mix(albedo, lichen.rgb * light, 0.55 * smoothstep(1.0, 1.25, large + 0.3 * (light - 1.0)) * age);
	albedo *= 1.0 - far * max(0.62 * gap, 0.68 * under);
	// A shadow at the top of each row, under the one over it.
	albedo *= mix(1.0, 0.8 + 0.2 * smoothstep(0.0, 0.3, in_row), far);
	albedo *= mix(1.0, 0.5, clamp(COLOR.b, 0.0, 1.0));
	ALBEDO = albedo * mix(0.65, 1.0, opens);
	vec2 lean = (texture(normal_texture, vec2(along, down) / 1.1 + vec2(own, other)).xy * 2.0 - 1.0) * 0.5 + far * vec2(0.13 * (own - 0.5), 0.1 * (other - 0.5));
	vec3 across = abs(up.x) > abs(up.z) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
	across = normalize(across - up * dot(across, up));
	vec3 below = cross(across, up);
	below *= below.y > 0.0 ? -1.0 : 1.0;
	NORMAL = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * (up + across * lean.x - below * lean.y));
	ROUGHNESS = 0.62;
	sky_tint = vec3(1.0);
	mirrored = 0.35;
	SPECULAR = mirrored;
	AO = opens * clamp(sky_open, 0.0, 1.0);
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
