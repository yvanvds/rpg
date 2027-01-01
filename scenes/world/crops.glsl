#[compute]
#version 450

// What grows on the fields round a town, round the camera (#496; docs/design/world-building.md, "The farmland"): for scripts/world/crop_field.gd, each frame.
// plant.gdshader draws it. It works as grass_tufts.glsl does, whose Field it takes: every invocation is a cell of a grid that lies still in the world.
//
// But what is sown stands in rows, and those of each field lie its own way. So a cell finds the field that it is in, and of that the nearest place of a row; and it has
// what stands there when that place lies in the cell itself, so that each has one cell. That holds as long as a cell is smaller than what is between two of them.
//
// Which field a place is in, and how much room there is for a plant (metres to the edge, to a path, a trunk or a haystack), comes from a map of tools/worldgen/build_fields.py. Those maps
// reach over all fields of the town, so that these are there as far as one sees them: near by each tuft, farther away pieces of the field, and far away large ones.
layout(local_size_x = 8, local_size_y = 8) in;

// As GrassField fills it; what is not used here has no name of its own.
layout(set = 0, binding = 0, std140) uniform Field {
	vec4 planes[4];
	vec4 eye;
	vec4 rest[3];
	vec4 cool;
	vec4 others[4];
	vec4 wind;
	vec4 more[2];
	vec4 varies;
} field;

layout(push_constant, std430) uniform Grid {
	ivec2 first;
	float pitch;
	// 0 for the tufts, 1 for the pieces of the field, and 2 for the large ones.
	int level;
	int random_seed;
} grid;

// Of each place the number of its field, not to be mixed, and how many tenths of a metre of room there is.
layout(set = 0, binding = 1) uniform sampler2D fields;
layout(set = 0, binding = 2) uniform sampler2D ground;
layout(set = 0, binding = 3) uniform sampler2D variation;

const int CROPS = 5;
const int DETAILS = 4;
const int FIELDS = 256;
// As CropField.numbers() fills them. The colours are linear.
struct Crop {
	vec4 stands;  // Metres from row to row, and from one to the next in it; how far from its place one can stand, against that; and metres of room that it needs.
	vec4 size;    // The smallest and the largest, against its mesh; how high it is, in metres; and how much of it is missing here and there.
	vec4 one;     // What its colour is times, and which that goes over into.
	vec4 other;   // In w: how far it bends in the wind, against the grass.
};
layout(set = 0, binding = 5, std140) uniform Crops {
	// Where the map of the fields begins, metres from place to place, and how many there are along it; and the same of the ground.
	vec4 map;
	vec4 land;
	// How far away the last of each level are; and from where on a tuft is the lighter mesh.
	vec4 reaches;
	// Metres that the pieces of the last two levels are wide; how many of the tufts there are, against all; and how much the leaves differ in tone.
	vec4 pieces;
	Crop crops[CROPS];
	// For how many of each mesh there is room.
	vec4 room[CROPS * DETAILS];
	// Of each field its crop, or -1; the angle of its rows; how high it stands, against what is usual; and a number of its own.
	vec4 of_field[FIELDS];
} sown;

struct Draw {
	uint indices;
	uint instances;
	uint first_index;
	int vertex_offset;
	uint first_instance;
};
struct Lying {
	vec4 rows[3];
	vec4 colour;
	vec4 custom;
};
#define LIST(N, M) layout(set = 1, binding = N, std430) restrict buffer Draws##N { Draw draws##N; }; \
		layout(set = 1, binding = M, std430) restrict writeonly buffer Lies##N { Lying lies##N[]; };
LIST(0, 20)
LIST(1, 21)
LIST(2, 22)
LIST(3, 23)
LIST(4, 24)
LIST(5, 25)
LIST(6, 26)
LIST(7, 27)
LIST(8, 28)
LIST(9, 29)
LIST(10, 30)
LIST(11, 31)
LIST(12, 32)
LIST(13, 33)
LIST(14, 34)
LIST(15, 35)
LIST(16, 36)
LIST(17, 37)
LIST(18, 38)
LIST(19, 39)

const float TAU = 6.283185307;
// How much the tone of the leaves goes by the soil and by the plant itself, and the share of the plants that are drying up: as in scripts/world/plot.gd.
const vec2 TONES = vec2(0.6, 0.55);
const float DRY = 0.05;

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

vec4 noise_at(vec2 at) {
	return (textureLod(variation, at, 0.0) - 0.5) * 5.0;
}

vec2 turned_by(vec2 at, float angle) {
	return vec2(cos(angle) * at.x - sin(angle) * at.y, sin(angle) * at.x + cos(angle) * at.y);
}

// How far the wind presses what was sown down at [place], 0 to 1 (#503): in its gusts, which are those of the grass, go waves over the field, some steps long the way [way] of the wind, and many
// more across it. It went [blown] metres, and [more] is how hard it blows between its gusts. crops.glsl and ground.gdshader have it in the same words, as a wave goes on from what stands there to
// the ground that takes its place.
float crop_wave(vec2 place, vec2 way, float blown, float more) {
	vec2 gone = place - way * blown;
	float gust = noise_at(turned_by(gone, 0.5) * vec2(1.0, 0.6) / 130.0).z + 0.45 * noise_at(turned_by(gone, 1.1) / 47.0).x;
	gust = smoothstep(-0.6, 2.0, gust + more);
	// A wave is slower than the wind, and none is straight.
	vec2 at = vec2(dot(place, way) - 0.8 * blown, dot(place, vec2(-way.y, way.x)));
	at.x += 2.2 * noise_at(at / 190.0).y;
	float wave = noise_at(at / vec2(96.0, 330.0)).x + 0.5 * noise_at(at / vec2(52.0, 150.0) + 0.31).y;
	return gust * smoothstep(-1.1, 1.3, wave);
}

bool is_hidden(vec3 root, float margin) {
	for (int i = 0; i < 4; i++) {
		if (dot(field.planes[i].xyz, root) - field.planes[i].w > margin) {
			return true;
		}
	}
	return false;
}

// The number of the field at a place, or 0.
int field_at(vec2 place) {
	ivec2 at = ivec2(floor((place - sown.map.xy) / sown.map.z + 0.5));
	int side = int(sown.map.w);
	if (any(lessThan(at, ivec2(0))) || any(greaterThanEqual(at, ivec2(side)))) {
		return 0;
	}
	return int(255.0 * texelFetch(fields, at, 0).x + 0.5);
}

float room_at(vec2 place) {
	return 25.5 * textureLod(fields, ((place - sown.map.xy) / sown.map.z + 0.5) / sown.map.w, 0.0).y;
}

float height_at(vec2 place) {
	return textureLod(ground, ((place - sown.land.xy) / sown.land.z + 0.5) / sown.land.w, 0.0).x;
}

void add(int list, Lying it) {
	uint at;
	switch (list) {
#define ADD(N) case N: at = atomicAdd(draws##N.instances, 1u); if (at < uint(sown.room[N].x)) { lies##N[at] = it; } else { atomicAdd(draws##N.instances, 0xffffffffu); } break;
		ADD(0)
		ADD(1)
		ADD(2)
		ADD(3)
		ADD(4)
		ADD(5)
		ADD(6)
		ADD(7)
		ADD(8)
		ADD(9)
		ADD(10)
		ADD(11)
		ADD(12)
		ADD(13)
		ADD(14)
		ADD(15)
		ADD(16)
		ADD(17)
		ADD(18)
		ADD(19)
	}
}

// The tone of the leaves, as plant.gdshader has it: most of it by the soil, which neighbours share, and a little of its own, both -1 to 1; and now and then one is
// drying up. All of it by [param much], which is 0 for none.
float tone_of(float soil, float own, float dries, float much) {
	if (dries < DRY * much) {
		return 1.0 + much * mix(0.4, 1.0, dries / (DRY * much));
	}
	return much * clamp(TONES.x * soil + TONES.y * own, -1.0, 1.0);
}

void main() {
	ivec2 cell = grid.first + ivec2(gl_GlobalInvocationID.xy);
	vec2 middle = (vec2(cell) + 0.5) * grid.pitch;
	int number = field_at(middle);
	if (number == 0 || distance(middle, field.eye.xz) > sown.reaches[grid.level] + 2.0) {
		return;
	}
	vec4 here = sown.of_field[number];
	if (here.x < 0.0) {
		return;
	}
	Crop crop = sown.crops[int(here.x)];
	vec2 along = vec2(cos(here.y), sin(here.y));
	mat2 to_rows = mat2(along.x, -along.y, along.y, along.x);
	vec2 apart = grid.level == 0 ? crop.stands.xy : vec2(sown.pieces[grid.level - 1]);
	ivec2 sowed = ivec2(floor((to_rows * middle) / apart + 0.5));
	vec2 place = transpose(to_rows) * (vec2(sowed) * apart);
	if (any(notEqual(ivec2(floor(place / grid.pitch)), cell))) {
		return;
	}
	int of_grid = 1000 * number + 10 * grid.level;
	vec4 chance = random(sowed, of_grid);
	vec4 chance2 = random(sowed, of_grid + 1);
	// A row wavers, as the man behind the plough did.
	vec4 wide = noise_at(place / 41.0 + here.w * 0.37);
	vec4 near = noise_at(place / 9.7 + here.w * 0.71);
	place += transpose(to_rows) * (vec2(chance.x - 0.5, chance.y - 0.5) * apart * (grid.level == 0 ? crop.stands.z : 0.2) + vec2(0.0, grid.level == 0 ? 0.1 * near.x : 0.0));
	if (field_at(place) != number) {
		return;
	}
	float room = room_at(place) - crop.stands.w + 0.22 * near.y;
	float half_wide = grid.level == 0 ? 0.0 : 0.3 * apart.x;
	if (room < half_wide) {
		return;
	}
	vec3 root = vec3(place.x, height_at(place), place.y);
	float away = distance(root, field.eye.xyz);
	float reach = sown.reaches[grid.level];
	float gone = reach * mix(0.78, 1.0, chance.z);
	if (away > gone || is_hidden(root + vec3(0.0, 0.5 * here.z * crop.size.z, 0.0), 0.6 + 0.4 * here.z * crop.size.z + 0.75 * apart.x)) {
		return;
	}
	float stays = 1.0 - smoothstep(0.9 * gone, gone, away);
	if (grid.level > 0) {
		// They come up between those of the level before, where these go.
		float over = sown.reaches[grid.level - 1] * mix(0.6, 0.82, chance.z);
		stays *= smoothstep(over, over * 1.12, away);
	}
	// Here and there it came up badly, and by the edge it stands lower.
	float poor = smoothstep(0.7, 1.7, near.z + 0.7 * wide.z);
	if (grid.level == 0 && chance2.w < crop.size.w * poor + (1.0 - sown.pieces.z)) {
		return;
	}
	float high = mix(crop.size.x, crop.size.y, clamp(0.5 + 0.22 * wide.x + 0.2 * near.w + 0.35 * (chance.w - 0.5), 0.0, 1.0)) * (1.0 - 0.3 * poor * crop.size.w);
	high *= mix(0.72, 1.0, smoothstep(0.0, 1.3, room)) * here.z;
	if (stays < 0.05) {
		return;
	}
	float broad = grid.level == 0 ? mix(high, 1.0, 0.5) * mix(1.0, 1.35, smoothstep(sown.reaches.w, reach, away)) : 1.0;
	float turned = TAU * chance2.x;
	if (grid.level > 0) {
		// Along the rows or across them.
		turned = here.y + (chance2.x - 0.5) * 0.7;
	}
	// The way that the wind had it lean, all of a piece of the field alike.
	vec2 lean = 0.09 * vec2(near.x, near.y) * float(grid.level == 0) + 0.05 * (chance2.yz - 0.5);
	vec3 up = normalize(vec3(lean.x, 1.0, lean.y));
	vec3 aside = normalize(cross(vec3(cos(turned), 0.0, sin(turned)), up));
	vec3 ahead = cross(up, aside);
	// The wind presses it down, and a wave of that goes over the field: its top goes along with the wind, and lower.
	float wave = crop_wave(place, field.wind.xy, field.wind.z * field.eye.w, field.cool.w);
	float bends = 1.05 * (1.0 - exp(-field.wind.w * crop.other.w * (0.08 + wave)));
	up = normalize(cos(bends) * up + sin(bends) * vec3(field.wind.x, 0.0, field.wind.y));
	mat3 turn = mat3(ahead * broad, up * high * stays, aside * broad);
	if (grid.level > 0) {
		// A piece lies as the ground does, from its one side to the other.
		float half_ = 0.5 * apart.x;
		float east = (height_at(place + vec2(half_, 0.0)) - height_at(place - vec2(half_, 0.0))) / apart.x;
		float south = (height_at(place + vec2(0.0, half_)) - height_at(place - vec2(0.0, half_))) / apart.x;
		turn[0].y = turn[0].x * east + turn[0].z * south;
		turn[2].y = turn[2].x * east + turn[2].z * south;
	}
	root.y -= 0.03;

	// Over hundreds of metres it goes lighter and darker, and riper, as the ground does that takes its place far away.
	vec4 widest = noise_at(turned_by(place, 2.1) / 2300.0);
	vec4 wider = noise_at(turned_by(place, 0.7) / 410.0);
	vec3 colour = mix(crop.one.rgb, crop.other.rgb, clamp(0.5 + 0.2 * wide.y + 0.16 * near.w + 0.16 * wider.y + 0.3 * (chance2.y - 0.5) + 0.3 * (fract(here.w * 7.31) - 0.5), 0.0, 1.0)) * mix(0.93, 1.07, chance2.z);
	colour *= max(1.0 + 0.4 * (field.varies.x * wider.x + field.varies.y * widest.x), 0.3);
	// What leans shows the light side of its leaves and ears.
	colour *= 1.0 + 0.5 * min(field.wind.w * crop.other.w, 1.0) * (wave - 0.3);
	// A piece is many plants, so it has the tone of the soil, and hardly one of its own.
	float soil = clamp(0.4 * wide.w + 0.35 * near.z, -1.0, 1.0);
	float tone = tone_of(soil, (2.0 * fract(97.0 * chance.w) - 1.0) * (grid.level == 0 ? 1.0 : 0.25), grid.level == 0 ? fract(89.0 * chance2.y) : 1.0, sown.pieces.w);
	Lying it;
	for (int i = 0; i < 3; i++) {
		it.rows[i] = vec4(turn[0][i], turn[1][i], turn[2][i], root[i]);
	}
	it.colour = vec4(colour, 1.0);
	it.custom = vec4(chance.w - 0.5, grid.level == 0 ? mix(0.75, 1.0, chance2.y) : 1.0, chance.z, tone);
	int detail = grid.level > 0 ? grid.level + 1 : away > sown.reaches.w * mix(0.85, 1.15, chance.w) ? 1 : 0;
	add(int(here.x) * DETAILS + detail, it);
}
