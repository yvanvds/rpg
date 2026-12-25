#[compute]
#version 450
// Which tufts of grass there are round the camera (#283; docs/design/world-building.md, "The
// grass"): for scripts/world/grass_field.gd, each frame. grass.gdshader draws them.
//
// Every invocation is a cell of a grid that lies still in the world. All the rest follows from the
// number of its cell: where in it the tuft stands, how high it is, its kind and its colour. So the
// same grass is there whenever one comes back, and nothing repeats. Whether there is grass, and how
// tall and damp it is, comes from the maps of scripts/world/grass_map.gd; its colour from the
// noises of the ground below. What the camera does not see is left out, so that the blades of the
// others, which are what costs time, can be many.
//
// Farther away the tufts thin out, cell by cell, as they sink into the ground, and the blades
// that are left get wider, so that none is much narrower than a pixel.
layout(local_size_x = 8, local_size_y = 8) in;

// As GrassField fills them. The colours are linear.
layout(set = 0, binding = 0, std140) uniform Field {
	vec4 planes[4];
	// The camera, and the seconds that the wind has blown.
	vec4 eye;
	// How far away the last tufts of each grid stand.
	vec4 ends;
	vec4 green;
	vec4 cool;
	vec4 warm;
	// Where the ground has turf: how much of each noise, and which of its fields; from where on is
	// in more.w.
	vec4 turf_sizes;
	vec4 turf_field;
	// The feet that push the grass aside, and how far round them.
	vec4 feet;
	// The way the wind goes, its speed, and how far its gusts bend the grass.
	vec4 wind;
	// Metres: the lowest and highest of the short and of the tall grass.
	vec4 heights;
	// How wide a blade is, a tuft, a pixel one metre away, and the map.
	vec4 widths;
	// How much the ground varies over tens and over hundreds of metres; metres from vertex to
	// vertex of the map; where the turf begins.
	vec4 more;
	// How many tufts each list has room for.
	uvec4 room;
} field;

layout(push_constant, std430) uniform Grid {
	// The first cell, counted from the middle of the world.
	ivec2 first;
	float pitch;
	// 0 to 3, or 4 for the stems.
	int level;
	int random_seed;
} grid;

layout(set = 0, binding = 1) uniform sampler2D land;
layout(set = 0, binding = 2) uniform sampler2D growth;
layout(set = 0, binding = 3) uniform sampler2D variation;

// What one draws with: indices, instances, and where they begin.
struct Draw {
	uint indices;
	uint instances;
	uint first_index;
	int vertex_offset;
	uint first_instance;
};
// An instance of a MultiMesh: three rows of a matrix, a colour and four numbers. Here they mean
// what grass.gdshader takes them for.
struct Tuft {
	vec4 stands;  // Where it stands (x, y, z), and how high it is.
	vec4 leans;   // How far the wind bends it (x, z); how wide its blades are, and the tuft.
	vec4 slope;   // How much the ground rises to the east and the south, its kind, and its chance.
	vec4 colour;  // Its own, and how near it is (0 to 1).
	vec4 plain;   // That of the ground from afar, and how many of its blades are dry.
};
layout(set = 1, binding = 0, std430) restrict buffer Draws0 { Draw draws0; };
layout(set = 1, binding = 1, std430) restrict buffer Draws1 { Draw draws1; };
layout(set = 1, binding = 2, std430) restrict buffer Draws2 { Draw draws2; };
layout(set = 1, binding = 3, std430) restrict buffer Draws3 { Draw draws3; };
layout(set = 1, binding = 4, std430) restrict writeonly buffer Tufts0 { Tuft tufts0[]; };
layout(set = 1, binding = 5, std430) restrict writeonly buffer Tufts1 { Tuft tufts1[]; };
layout(set = 1, binding = 6, std430) restrict writeonly buffer Tufts2 { Tuft tufts2[]; };
layout(set = 1, binding = 7, std430) restrict writeonly buffer Tufts3 { Tuft tufts3[]; };

const float TAU = 6.283185307;
// Its kind: a tuft of grass, a weed, a flower (plus 0 to 1 for which), or a seed head.
const float GRASS = 0.0;
const float WEED = 1.0;
const float SEEDS = 2.0;
const float FLOWER = 3.0;

// -- As in ground_variation.gdshaderinc, line for line ---------------------------

vec2 turned_by(vec2 at, float angle) {
	return vec2(cos(angle) * at.x - sin(angle) * at.y, sin(angle) * at.x + cos(angle) * at.y);
}

vec4 noise_at(vec2 at) {
	return (textureLod(variation, at, 0.0) - 0.5) * 5.0;
}

vec4 widest_noise(vec2 place) {
	return noise_at(turned_by(place, 2.1) / 2300.0);
}

vec4 wide_noise(vec2 place) {
	return noise_at(turned_by(place, 0.7) / 410.0);
}

float shade_of(vec4 wide, vec4 widest) {
	return max(1.0 + 0.4 * (field.more.x * wide.x + field.more.y * widest.x), 0.3);
}

vec3 colour_of(float hue, vec3 cool, vec3 warm) {
	float turn = clamp(0.6 * hue, -1.0, 1.0);
	return turn < 0.0 ? mix(vec3(1.0), cool, -turn) : mix(vec3(1.0), warm, turn);
}

// --------------------------------------------------------------------------------

vec4 random(ivec2 cell, int which) {
	uvec4 v = uvec4(uvec2(cell), uint(grid.random_seed), uint(which)) * 1664525u + 1013904223u;
	v.x += v.y * v.w;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	v.w += v.y * v.z;
	v ^= v >> 16u;
	v.x += v.y * v.w;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	v.w += v.y * v.z;
	return vec4(v & uvec4(0xffffffu)) / 16777216.0;
}

vec2 map_at(vec2 place) {
	return (place + 0.5 * field.more.z) / field.widths.w;
}

void main() {
	ivec2 cell = grid.first + ivec2(gl_GlobalInvocationID.xy);
	bool stems = grid.level == 4;
	// A cell that is in the next grid too is done there.
	if (grid.level < 3 && ((cell.x | cell.y) & 1) == 0) {
		return;
	}
	vec4 chance = random(cell, 10 * grid.level);
	vec4 chance2 = random(cell, 10 * grid.level + 1);
	vec2 place = (vec2(cell) + chance.xy) * grid.pitch;

	// Each tuft has a distance of its own at which it is gone.
	vec4 ends = field.ends;
	float from = grid.level == 0 ? 0.35 * ends.x : grid.level == 1 ? 0.8 * ends.x : grid.level == 2 ? 0.8 * ends.y : grid.level == 3 ? 0.7 * ends.z : 0.3 * ends.z;
	float to = grid.level == 0 ? ends.x : grid.level == 1 ? ends.y : grid.level == 3 ? ends.w : ends.z;
	float gone = max(mix(from, to, chance.z), 0.01);
	vec4 ground = textureLod(land, map_at(place), 0.0);
	vec3 root = vec3(place.x, ground.x, place.y);
	float away = distance(root, field.eye.xyz);
	if (away > gone || ground.w <= 0.0) {
		return;
	}
	for (int i = 0; i < 4; i++) {
		if (dot(field.planes[i].xyz, root) - field.planes[i].w > 0.7) {
			return;
		}
	}

	// The noises that mix the ground, so that grass is thin where that is bare.
	vec4 widest = widest_noise(place);
	vec4 wide = wide_noise(place);
	vec4 noise3 = noise_at(place / 97.0);
	vec4 noise2 = noise_at(turned_by(place, 1.3) / 29.0);
	vec4 noise1 = noise_at(turned_by(place, 2.6) / 7.3);
	vec4 noise0 = 0.7071 * (noise_at(turned_by(place, 0.4) / 2.3) + noise_at(turned_by(place, 1.9) / 3.1).yzwx);
	float turf = dot(field.turf_sizes, field.turf_field * mat4(noise0, noise1.yzwx, noise2.wxyz, noise3.zwxy))
			+ 0.35 * dot(field.turf_field, wide) - field.more.w;
	turf = smoothstep(-1.1, 0.5, turf);
	// Read as far beside its place as the ground reads what is painted there.
	vec2 beside = 2.0 * (1.3 * noise3.xy + 0.75 * noise2.zw + 0.45 * noise1.xy + 0.25 * noise0.xy);
	vec4 grown = textureLod(growth, map_at(place + beside), 0.0);
	float tall = smoothstep(0.3, 0.7, grown.y + 0.14 * noise1.w + 0.1 * noise0.w + 0.3 * (chance2.w - 0.5));
	float damp = grown.z;
	float much = ground.w * smoothstep(0.35, 0.65, grown.x) * mix(mix(0.82, 1.0, turf), 1.0, tall);

	// -- Its kind and its height. --
	float kind = GRASS;
	if (stems) {
		// Seed heads where it is tall, and flowers here and there.
		if (chance2.x < 0.85 * grown.w * (1.0 - 0.75 * tall) + 0.012) {
			kind = FLOWER + min(fract(0.5 + 0.35 * noise2.y + 0.25 * noise1.w + 0.35 * chance.x), 0.99);
		} else {
			kind = SEEDS;
			much *= 0.5 * tall * smoothstep(-0.6, 0.9, noise1.z + 0.5 * noise2.z);
		}
	} else if (tall < 0.5 && random(cell, 10 * grid.level + 2).x < 0.03 + 0.09 * smoothstep(0.4, 1.6, noise1.x + 0.4 * noise0.z)) {
		// Here and there a weed with a few broad leaves that lie low.
		kind = WEED;
	}
	float there = (1.0 - smoothstep(0.75 * gone, gone, away)) * smoothstep(0.0, 0.12, much - chance.w);
	if (there < 0.03) {
		return;
	}
	// Farther away the blades differ less from each other and from the ground, and are never thinner
	// than a few pixels: or they flicker.
	float near = 1.0 - smoothstep(0.15 * ends.y, 0.55 * ends.z, away);
	float seasoned = 0.5 + 0.5 * clamp(0.45 * noise1.z + 0.35 * noise2.x + 0.35 * noise0.y, -1.0, 1.0);
	float high = mix(field.heights.x, field.heights.y, clamp(0.65 * seasoned + 0.35 * chance2.y + 0.15 * (damp - 0.4), 0.0, 1.0)) * mix(0.5, 1.0, turf);
	high = mix(high, mix(field.heights.z, field.heights.w, clamp(0.55 * chance2.y + 0.45 * seasoned, 0.0, 1.0)), tall);
	float blade = field.widths.x * mix(0.8, 1.25, chance2.z) * mix(1.0, 1.35, tall);
	float spread = field.widths.y * mix(0.8, 1.3, chance2.z);
	float pixel = field.widths.z * away;
	if (stems) {
		high = kind == SEEDS ? high * mix(1.0, 1.22, chance2.y) : high + mix(0.03, 0.12, chance2.y);
		blade = max(0.0022, 0.7 * pixel);
		spread *= 1.5;
	} else {
		if (kind == WEED) {
			high *= 0.62;
			blade *= 4.2;
			spread *= 0.25;
		}
		blade = max(blade, 1.7 * pixel);
	}
	high *= there;

	// -- The wind: gusts cross the field. --
	vec2 way = field.wind.xy;
	vec2 blown = place - way * field.wind.z * field.eye.w;
	float gust = noise_at(turned_by(blown, 0.5) * vec2(1.0, 0.6) / 130.0).z + 0.45 * noise_at(turned_by(blown, 1.1) / 47.0).x;
	gust = smoothstep(-0.6, 2.0, gust);
	vec2 bend = way * (0.1 + field.wind.w * gust) * mix(0.75, 1.0, tall);
	// Aside for the feet that stand there, and down.
	vec2 aside = place - field.feet.xz;
	float pressed = 1.0 - smoothstep(0.15, 1.0, length(aside) / field.feet.w);
	pressed *= 1.0 - smoothstep(0.3, 0.6, abs(ground.x - field.feet.y));
	bend += aside / max(length(aside), 0.01) * 1.3 * pressed;

	// -- The colour. --
	float hue = 0.45 * wide.y + 0.6 * widest.y + 0.35 * noise3.y + 0.3 * noise2.y + 0.2 * noise1.y + 0.15 * noise0.y;
	float shade = shade_of(wide, widest);
	// About as light as the ground makes it, from the soil and the turf below it.
	vec3 plain = 0.68 * field.green.rgb * shade * colour_of(hue, field.cool.rgb, field.warm.rgb);
	vec3 own = 1.35 * plain * mix(vec3(0.6, 0.92, 0.5), vec3(1.0, 1.02, 0.62), clamp(0.5 + 0.5 * (seasoned - 0.5) + 0.7 * (chance2.z - 0.5) - 0.5 * (damp - 0.42), 0.0, 1.0));
	if (kind == WEED) {
		own *= vec3(0.75, 1.05, 0.8);
	}
	float dry = 0.07 + 0.2 * tall * seasoned + 0.2 * smoothstep(0.4, 0.05, damp);

	Tuft tuft = Tuft(vec4(root, high), vec4(bend, blade, spread), vec4(ground.yz, kind, chance.x), vec4(own, near), vec4(plain, dry));
	int list = stems ? 3 : away < 0.75 * ends.y * 0.5 ? 0 : away < ends.y ? 1 : 2;
	uint at;
	// Past the room there is, it takes its count back.
	if (list == 0) {
		at = atomicAdd(draws0.instances, 1u);
		if (at < field.room.x) { tufts0[at] = tuft; } else { atomicAdd(draws0.instances, 0xffffffffu); }
	} else if (list == 1) {
		at = atomicAdd(draws1.instances, 1u);
		if (at < field.room.y) { tufts1[at] = tuft; } else { atomicAdd(draws1.instances, 0xffffffffu); }
	} else if (list == 2) {
		at = atomicAdd(draws2.instances, 1u);
		if (at < field.room.z) { tufts2[at] = tuft; } else { atomicAdd(draws2.instances, 0xffffffffu); }
	} else {
		at = atomicAdd(draws3.instances, 1u);
		if (at < field.room.w) { tufts3[at] = tuft; } else { atomicAdd(draws3.instances, 0xffffffffu); }
	}
}
