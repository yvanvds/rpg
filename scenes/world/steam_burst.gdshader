// Steam, or mud, that is blown out once (#501; docs/design/plots.md, "The Punctual"): puffs that come out of one place, one after the other, slow down, grow, go with the wind, and are gone. Each is a card that turns to
// the camera. scripts/world/walking_leg.gd says how long ago that began.
//
// UV is -1 to 1 over the card, the corners of which all lie where it comes out; NORMAL the way it is blown; UV2.x when it comes, as a share of how long it blows, and UV2.y a chance.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

global uniform float wind_bends;
global uniform float twilight;
uniform sampler2D noise_texture : repeat_enable, filter_linear_mipmap;
uniform vec4 colour : source_color = vec4(0.93, 0.95, 0.97, 1.0);
uniform vec4 at_night : source_color = vec4(0.12, 0.13, 0.17, 1.0);
uniform vec2 wind_way = vec2(0.86, 0.5);
// Seconds that it blows, and that a puff is there.
uniform float blows = 2.4;
uniform float stays = 3.2;
// Metres that it is blown, that it has risen when it goes (or fallen), and that it is wide by then.
uniform float goes = 2.2;
uniform float rises = 2.6;
uniform float grows = 1.1;
uniform float strong = 0.5;
// Seconds since it began.
instance uniform float since = 1000.0;

varying float age;
varying flat float lot;

void vertex() {
	lot = UV2.y;
	float own = stays * mix(0.65, 1.0, fract(lot * 7.31));
	age = (since - UV2.x * blows) / own;
	vec3 from = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 way = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float t = clamp(age, 0.0, 1.0);
	vec3 place = from + way * goes * (1.0 - exp(-4.0 * t)) * mix(0.7, 1.15, lot);
	place.y += rises * (0.25 * t + 0.75 * t * t) * mix(0.8, 1.25, fract(lot * 3.7));
	place.xz += wind_way * wind_bends * 2.2 * t * t;
	float wide = mix(0.1, grows, pow(t, 0.6)) * mix(0.75, 1.25, fract(lot * 5.3));
	float spin = (lot - 0.5) * 2.4 * t + 6.3 * lot;
	vec2 on = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * UV;
	place += (INV_VIEW_MATRIX[0].xyz * on.x + INV_VIEW_MATRIX[1].xyz * on.y) * wide;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(place, 1.0);
	if (age <= 0.0 || age >= 1.0) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	}
}

void fragment() {
	float billows = texture(noise_texture, UV * 0.2 + vec2(7.0 * lot, 3.0 * lot - 0.1 * age)).r;
	float there = smoothstep(1.0, 0.1, length(UV) + 0.8 * (billows - 0.35));
	ALBEDO = mix(at_night.rgb, colour.rgb, twilight) * mix(0.88, 1.06, billows);
	ALPHA = clamp(there * strong * smoothstep(0.0, 0.06, age) * pow(1.0 - age, 1.25), 0.0, 1.0);
}
