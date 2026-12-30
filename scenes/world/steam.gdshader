// The steam of a kettle gourd (#465; docs/design/trees-and-foliage.md, "The resting places"): puffs that come out of its spout and from under its lid, rise, grow, go with the wind, and are gone. Each is a card
// that turns to the camera. scripts/world/kettle_gourd.gd says how much of it there is.
//
// UV is -1 to 1 over the card, the corners of which all lie where the steam comes out; NORMAL the way it is blown; UV2.x 0 from the spout and 1 from under the lid, UV2.y a chance.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

global uniform float wind_bends;
global uniform float twilight;
uniform sampler2D noise_texture : repeat_enable, filter_linear_mipmap;
uniform vec4 colour : source_color = vec4(0.93, 0.95, 0.97, 1.0);
uniform vec4 at_night : source_color = vec4(0.12, 0.13, 0.17, 1.0);
uniform vec2 wind_way = vec2(0.86, 0.5);
// How much comes from the spout, and how much from under the lid: 1 is a kettle that boils.
instance uniform vec2 boils = vec2(1.0, 0.0);

varying flat float strong;
varying flat float lot;
varying float age;

float chance_of(float number) {
	return fract(sin(number * 127.1 + 3.7) * 43758.5453);
}

void vertex() {
	float much = UV2.x < 0.5 ? boils.x : boils.y;
	float along = TIME * mix(0.32, 0.46, UV2.y) + 9.0 * UV2.y;
	float turn = floor(along);
	age = fract(along);
	lot = chance_of(turn + 91.0 * UV2.y);
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 from = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 way = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 place = from + way * 0.34 * size * (1.0 - exp(-3.5 * age)) * mix(0.8, 1.3, much * 0.5);
	place.y += (0.2 * age + 0.75 * age * age) * size * mix(0.85, 1.35, lot);
	place.xz += wind_way * wind_bends * 0.7 * age * age + 0.05 * vec2(sin(4.0 * age + 40.0 * lot), cos(5.0 * age + 23.0 * lot)) * age;
	float wide = mix(0.028, 0.24, pow(age, 0.75)) * mix(0.8, 1.25, lot) * size * mix(0.9, 1.3, clamp(much - 1.0, 0.0, 1.0));
	float spin = (lot - 0.5) * 2.0 * age + 6.3 * lot;
	vec2 on = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * UV;
	place += (INV_VIEW_MATRIX[0].xyz * on.x + INV_VIEW_MATRIX[1].xyz * on.y) * wide;
	float away = distance(CAMERA_POSITION_WORLD, place);
	// Fewer puffs when there is little of it.
	strong = step(chance_of(turn * 1.7 + 53.0 * UV2.y), clamp(much, 0.0, 1.0)) * smoothstep(0.0, 0.08, age) * pow(1.0 - age, 1.3) * smoothstep(0.3, 1.1, away) * min(0.6 + 0.4 * much, 1.3);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(place, 1.0);
	if (strong <= 0.0) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	}
}

void fragment() {
	float far = length(UV);
	float billows = texture(noise_texture, UV * 0.22 + vec2(7.0 * lot, 3.0 * lot - 0.12 * TIME)).r;
	float there = smoothstep(1.0, 0.15, far + 0.75 * (billows - 0.35));
	ALBEDO = mix(at_night.rgb, colour.rgb, twilight) * mix(0.9, 1.05, billows);
	ALPHA = clamp(there * strong * 0.42, 0.0, 1.0);
}
