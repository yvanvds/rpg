#[compute]
#version 450
// The map of the tracks in snow and sand (#335; docs/design/world-building.md, "Tracks in snow and sand"): how
// much lower or higher the ground is where feet have been, in metres. scripts/world/ground_tracks.gd says what
// to do, a piece of the map at a time, and scenes/world/ground_tracks.gdshaderinc draws it.
//
// The map is a torus: a place always has the same texel, so nothing moves when the window does.

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 0, r16f) uniform restrict image2D map;
// How fast it fills up again, in metres a second: a number for each CELL by CELL texels.
layout(set = 0, binding = 1, r16f) uniform restrict image2D rates;

const int CLEAR = 0;
const int FILL = 1;
const int PRESS = 2;
const int HURRY = 3;
const int CELL = 8;

layout(push_constant, std430) uniform Work {
	// The first texel, and how many there are. Counted from the middle of the world, so they may be below 0.
	ivec2 from;
	ivec2 size;
	// The middle of the foot from the corner of that first texel, in metres, and the way its toes point.
	vec2 middle;
	vec2 way;
	int what;
	// Metres of a texel.
	float texel;
	// Seconds since it was last done (FILL), or how fast this fills up again (PRESS, HURRY).
	float time;
	float seed;
	// Metres: half its length and half its width, how deep it is, and how high the ground is pushed up round it.
	vec4 foot;
	// How wide its walls are, how ragged its edge is, and how far the toes drag, in metres; and how clearly it is
	// that of a bare foot with its toes, from 0 to 1.
	vec4 edge;
	// 1 for a left foot and -1 for a right one, how much deeper the toes push than the heel, and 2 to spare.
	vec4 side;
} work;

float random(ivec2 at) {
	uvec2 v = uvec2(at) * uvec2(1664525u, 1013904223u) + uint(work.seed);
	v.x += v.y * 1664525u;
	v.y ^= v.x >> 15u;
	v.x ^= v.y * 1013904223u;
	v.x ^= v.x >> 13u;
	return float(v.x & 0xffffffu) / 16777216.0;
}

// From -1 to 1, in lumps of [size] metres.
float lumps(vec2 at, float size) {
	at /= size;
	ivec2 cell = ivec2(floor(at));
	vec2 part = smoothstep(0.0, 1.0, fract(at));
	return 2.0 * mix(mix(random(cell), random(cell + ivec2(1, 0)), part.x),
			mix(random(cell + ivec2(0, 1)), random(cell + ivec2(1, 1)), part.x), part.y) - 1.0;
}

float line_to(vec2 at, vec2 from, vec2 to) {
	vec2 along = to - from;
	return length(at - from - along * clamp(dot(at - from, along) / dot(along, along), 0.0, 1.0));
}

// The two together, with a round corner between them.
float joined(float a, float b, float by) {
	float h = max(by - abs(a - b), 0.0) / by;
	return min(a, b) - 0.25 * by * h * h;
}

// Metres from the edge of a foot whose middle is at 0 and whose toes point along x: below 0 in it. The outer side is
// along y. A plain long hole, or a bare foot, by how clear it is.
float sole(vec2 at) {
	float clear = work.edge.w;
	float wide = work.foot.y * mix(0.85, 1.0, smoothstep(-0.5, 0.3, at.x / work.foot.x));
	float round_by = 0.85 * work.foot.y;
	vec2 out_of = vec2(abs(at.x) - work.foot.x, abs(at.y) - wide) + round_by;
	float plain = length(max(out_of, 0.0)) + min(max(out_of.x, out_of.y), 0.0) - round_by;
	if (clear <= 0.0) {
		return plain;
	}
	// In lengths of the foot.
	float size = 2.0 * work.foot.x;
	at /= size;
	float bare = length(at - vec2(-0.365, 0.0)) - 0.125;
	bare = joined(bare, line_to(at, vec2(-0.3, 0.035), vec2(0.08, 0.095)) - 0.062, 0.08);
	bare = joined(bare, line_to(at, vec2(0.19, -0.075), vec2(0.1, 0.085)) - 0.1, 0.08);
	bare = min(bare, length((at - vec2(0.4, -0.1)) * vec2(0.85, 1.0)) - 0.062);
	const vec3 TOES[4] = vec3[4](vec3(0.425, -0.01, 0.041), vec3(0.4, 0.058, 0.037), vec3(0.358, 0.115, 0.034), vec3(0.3, 0.16, 0.032));
	for (int i = 0; i < 4; i++) {
		bare = min(bare, length(at - TOES[i].xy) - TOES[i].z);
	}
	return mix(plain, bare * size, clear);
}

void main() {
	ivec2 local = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(local, work.size))) {
		return;
	}
	ivec2 around = imageSize(map) - 1;
	ivec2 at = work.from + local;
	ivec2 texel = at & around;
	ivec2 cell = texel / CELL;
	if (work.what == CLEAR) {
		imageStore(map, texel, vec4(0.0));
		return;
	}
	if (work.what == HURRY) {
		imageStore(rates, cell, vec4(work.time));
		return;
	}
	float high = imageLoad(map, texel).r;
	if (work.what == FILL) {
		if (high != 0.0) {
			// By as much everywhere: first what was pushed up is gone, then the shallow parts, and the deepest last.
			float left = max(abs(high) - imageLoad(rates, cell).r * work.time, 0.0);
			imageStore(map, texel, vec4(high < 0.0 ? -left : left));
		}
		return;
	}

	vec2 place = (vec2(local) + 0.5) * work.texel;
	vec2 from = place - work.middle;
	vec2 foot = vec2(dot(from, work.way), dot(from, vec2(work.way.y, -work.way.x)) * work.side.x);
	float ragged = 0.65 * lumps(place, 0.045) + 0.35 * lumps(place, 0.018);
	float wall = work.edge.x;
	float beside = sole(foot) + work.edge.y * ragged;
	float along = clamp(foot.x / work.foot.x, -1.0, 1.0);
	float deep = work.foot.z * (1.0 + work.side.y * along);
	float pressed = deep * (1.0 - smoothstep(-wall, 0.25 * wall, beside));
	// Where the toes drag as the foot is lifted, and the heel as it comes down: ever less deep.
	if (work.edge.z > 0.0) {
		float ahead = clamp(foot.x, -work.foot.x - 0.5 * work.edge.z, work.foot.x + work.edge.z);
		float far = max(ahead - work.foot.x, 2.0 * (-work.foot.x - ahead)) / work.edge.z;
		float off = length(foot - vec2(ahead, 0.0)) - 0.6 * work.foot.y + work.edge.y * ragged;
		pressed = max(pressed, 0.6 * work.foot.z * (1.0 - clamp(far, 0.0, 1.0)) * (1.0 - smoothstep(-0.7 * wall, 0.5 * wall, off)));
	}
	float inside = clamp(pressed / (0.5 * work.foot.z), 0.0, 1.0);
	// What the foot pushes out lies round it, more of it behind who runs, and in lumps.
	float out_by = (beside - 0.75 * wall) / (0.45 * wall + 0.008);
	float rim = work.foot.w * exp(-out_by * out_by) * (1.0 - inside) * (1.0 - 1.4 * work.side.y * along);
	rim *= 1.0 + 0.9 * clamp(work.edge.y / 0.01, 0.0, 1.0) * ragged;
	if (pressed + rim < 0.0002) {
		return;
	}
	// A foot in an older print goes as deep as in new ground, and what it pushes up half fills the one beside it.
	float now = mix(high, min(0.35 * high, 0.0) - pressed, inside) + rim * (1.0 - 0.5 * clamp(-high / work.foot.z, 0.0, 1.0));
	now = mix(now, min(now, high), step(high, now) * inside);
	imageStore(map, texel, vec4(clamp(now, -0.12, 0.05)));
	imageStore(rates, cell, vec4(work.time));
}
