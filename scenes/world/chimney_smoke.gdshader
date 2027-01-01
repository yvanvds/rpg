// The smoke of a chimney (#492; House): puffs that come out of it, rise slowly, grow, go with the wind, and are gone. Each is a card that turns to the camera, as the steam of a kettle gourd is
// (steam.gdshader). What rises from a warm heap (#579; WarmHeap) is the same, lower and slower.
//
// UV is -1 to 1 over the card, the corners of which all lie where the smoke comes out; UV2.y a chance.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

global uniform float wind_bends;
global uniform float twilight;
uniform sampler2D noise_texture : repeat_enable, filter_linear_mipmap;
uniform vec4 colour : source_color = vec4(0.72, 0.74, 0.77, 1.0);
uniform vec4 at_night : source_color = vec4(0.09, 0.1, 0.14, 1.0);
uniform vec2 wind_way = vec2(0.86, 0.5);
// Metres that it rises before it is gone, and seconds that takes.
uniform float rises = 7.0;
uniform float lasts = 13.0;
// How wide a puff is when it comes out and when it goes, and how far the wind takes it.
uniform vec2 grows = vec2(0.22, 1.5);
uniform float drifts = 2.6;
uniform float thick : hint_range(0.0, 1.0) = 0.3;
instance uniform float smokes : hint_range(0.0, 1.0) = 1.0;

varying flat float strong;
varying flat float lot;
varying flat float age;

float chance_of(float number) {
	return fract(sin(number * 127.1 + 3.7) * 43758.5453);
}

void vertex() {
	float along = TIME / lasts + UV2.y;
	float turn = floor(along);
	age = fract(along);
	lot = chance_of(turn + 91.0 * UV2.y);
	vec3 place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	place.y += rises * (age * (1.3 - 0.3 * age)) * mix(0.8, 1.15, lot);
	place.xz += wind_way * (0.7 + 5.0 * wind_bends) * age * age * drifts + 0.45 * vec2(sin(5.0 * age + 0.2 * TIME + 6.0 * lot), cos(4.0 * age + 0.17 * TIME + 9.0 * lot)) * age;
	float wide = mix(grows.x, grows.y, pow(age, 0.8)) * mix(0.8, 1.25, lot);
	float spin = (lot - 0.5) * 1.5 * age + 6.3 * lot;
	vec2 on = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * UV;
	place += (INV_VIEW_MATRIX[0].xyz * on.x + INV_VIEW_MATRIX[1].xyz * on.y) * wide;
	strong = smokes * smoothstep(0.0, 0.06, age) * pow(1.0 - age, 1.4) * smoothstep(0.5, 2.5, distance(CAMERA_POSITION_WORLD, place));
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(place, 1.0);
	if (strong <= 0.0) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	}
}

void fragment() {
	float far = length(UV);
	float billows = texture(noise_texture, UV * 0.2 + vec2(7.0 * lot, 3.0 * lot - 0.03 * TIME)).r;
	float there = smoothstep(1.0, 0.1, far + 0.8 * (billows - 0.35));
	ALBEDO = mix(at_night.rgb, colour.rgb, twilight) * mix(0.88, 1.06, billows);
	ALPHA = clamp(there * strong * thick, 0.0, 1.0);
}
