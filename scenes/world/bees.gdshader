// The bees of a hive (#498; docs/design/plots.md, "Bees"), scripts/world/bees.gd. Each is a card that turns to the camera, with its head the way it flies; all of them are one mesh, and each finds its own way here.
//
// UV is -1 to 1 over the card; UV2 are two numbers of chance. The mesh stands where the hole is, and +Z is the way out.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

global uniform float twilight;
global uniform float wind_bends;
instance uniform float share = 1.0;
// So many seconds one hive is ahead of another; which way most of them go, in radians from the way out; and how wide they fan out.
instance uniform vec3 ways = vec3(0.0, 0.0, 1.0);
// Metres that they go, and where they come home to, seen from the hole.
uniform float reach = 5.0;
uniform vec3 home = vec3(0.0);
// Metres from head to tail, half of that: a little larger than a bee, or nobody sees one.
uniform float large = 0.017;
// The share of them that hangs before the hive.
uniform float hangs = 0.42;

varying flat float lot;

float chance_of(float number) {
	return fract(sin(number * 127.1 + 3.7) * 43758.5453);
}

// Where one is, at a time.
vec3 place_at(float time, vec2 lots) {
	float pace = mix(0.8, 1.25, lots.y);
	if (chance_of(lots.x * 53.0) < hangs) {
		// To and fro, in loops that never close, its eyes on the door.
		float t = time * pace + 60.0 * lots.y;
		vec3 loop = vec3(0.34 * sin(1.9 * t) + 0.14 * sin(5.3 * t), 0.16 * sin(2.7 * t + 1.0) + 0.07 * sin(7.1 * t), 0.3 + 0.2 * sin(1.3 * t + 2.0) + 0.05 * sin(6.0 * t));
		vec3 before = home + loop * mix(0.6, 1.3, lots.x) * (length(home) > 0.1 ? vec3(1.1, 1.3, -1.0) : vec3(1.0));
		// Now and then it goes in, and comes out again.
		float in_out = smoothstep(0.0, 0.07, abs(fract(t * 0.045) - 0.5));
		return mix(home, before, in_out);
	}
	float turn = time / mix(7.0, 13.0, lots.y) + 17.0 * lots.y;
	float number = floor(turn) + 91.0 * lots.x;
	float p = fract(turn);
	float one = chance_of(number);
	float other = chance_of(number + 0.37);
	float far = sin(PI * p);
	far = 1.0 - (1.0 - far) * (1.0 - far);
	// Out on one side, and home on the other.
	float way = ways.y + ways.z * (mix(-1.15, 1.15, one) + (other > 0.5 ? 0.75 : -0.75) * (p - 0.5));
	vec3 out_ = vec3(sin(way), 0.0, cos(way)) * reach * mix(0.5, 1.0, other) * far;
	out_.y = mix(0.5, 2.1, one) * smoothstep(0.0, 0.6, far) - 0.25 * smoothstep(0.7, 1.0, far) * reach * 0.2;
	float wild = smoothstep(0.0, 0.4, far);
	float t = time * pace;
	out_ += wild * vec3(0.13 * sin(5.1 * t + 9.0 * one), 0.1 * sin(6.7 * t + 5.0 * other), 0.13 * sin(4.3 * t + 7.0 * one));
	return out_ + home * smoothstep(0.45, 0.95, p) + vec3(length(home) * 0.75 * sin(PI * smoothstep(0.5, 1.0, p)), 0.0, 0.0);
}

void vertex() {
	lot = UV2.y;
	vec3 here = (MODEL_MATRIX * vec4(place_at(TIME + ways.x, UV2), 1.0)).xyz;
	vec3 next = (MODEL_MATRIX * vec4(place_at(TIME + ways.x + 0.05, UV2), 1.0)).xyz;
	vec4 seen = VIEW_MATRIX * vec4(here, 1.0);
	vec2 ahead = (VIEW_MATRIX * vec4(next - here, 0.0)).xy;
	// One that comes straight at the camera, or hangs still, keeps its head up.
	ahead = normalize(ahead + vec2(0.0, 0.004));
	// Never smaller than about a pixel, or they flicker.
	float wide = max(large * mix(0.85, 1.2, UV2.y), 0.00085 * -seen.z);
	// One that goes in for good, or comes out, gets smaller or larger rather than gone at once.
	wide *= smoothstep(0.0, 0.03, share * 1.03 - UV2.x);
	seen.xy += (ahead * UV.x + vec2(-ahead.y, ahead.x) * UV.y) * wide;
	VERTEX = (inverse(MODELVIEW_MATRIX) * seen).xyz;
}

void fragment() {
	vec2 at = UV;
	// Belly, back and head, from the tail on.
	float belly = length((at - vec2(-0.38, 0.0)) / vec2(0.52, 0.33));
	float back = length((at - vec2(0.27, 0.0)) / vec2(0.27, 0.3));
	float head = length((at - vec2(0.62, 0.0)) / vec2(0.17, 0.22));
	// The wings are too fast to see: a grey blur on both sides.
	float beats = 0.75 + 0.25 * sin(TIME * 61.0 + 40.0 * lot);
	vec2 to_wing = vec2(at.x - 0.1 + 0.35 * abs(at.y), abs(at.y) - 0.5 * beats);
	float wing = length(to_wing / vec2(0.2, 0.46 * beats));
	vec3 colour = vec3(0.0);
	if (min(belly, min(back, head)) < 1.0) {
		float stripe = step(0.5, fract(at.x * 3.4 + 0.2));
		colour = belly < 1.0 ? mix(vec3(0.05, 0.03, 0.012), vec3(0.62, 0.34, 0.05), stripe) : (back < 1.0 ? vec3(0.4, 0.23, 0.07) : vec3(0.045, 0.03, 0.02));
	} else if (wing < 1.0 && fract(dot(floor(FRAGCOORD.xy), vec2(0.5, 0.25)) + 0.1) < 0.62) {
		colour = vec3(0.6, 0.6, 0.56);
	} else {
		discard;
	}
	ALBEDO = colour * mix(0.12, 1.0, twilight);
}
