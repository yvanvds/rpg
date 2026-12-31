#[versions]

grass = "#define OF_GRASS";
strewn = "#define OF_STREWN";
plants = "#define OF_PLANTS";
water = "#define OF_WATER";
meadow = "#define OF_MEADOW";

#[compute]
#version 450

#VERSION_DEFINES

// Which tufts of grass there are round the camera (#283, #330; docs/design/world-building.md, "The
// grass"): for scripts/world/grass_field.gd, each frame. grass.gdshader draws them. And in the version "strewn" what lies
// on the ground (#337; "What lies on the ground"): for scripts/world/strewn_field.gd, in the same way and from the same maps;
// strewn.gdshader draws that. In the version "plants" it is the undergrowth of the woods (#409; "The undergrowth"): for
// scripts/world/plant_field.gd, and plant.gdshader draws it. And in the version "water" it is what grows in and by slow water (#418; "The
// water plants"): for scripts/world/water_plant_field.gd, and water_plant.gdshader draws it. The version "meadow" has the flowers of the open land (#416; "The
// meadows"): for scripts/world/meadow_field.gd, and plant.gdshader draws them.
//
// Every invocation is a cell of a grid that lies still in the world. All the rest follows from the
// number of its cell: where in it the tuft stands, how high it is, its kind and its colour. So the
// same grass is there whenever one comes back, and nothing repeats. Whether there is grass, and how
// tall it is and how damp the land, comes from the maps of scripts/world/grass_map.gd; its colour from the
// noises of the ground below. Where it is dry it stands short, thin and yellow, and where it is damp high,
// dense and green, as the ground below it goes by the same damp (#365). What the camera does not see is left out, so that the blades of the
// others, which are what costs time, can be many.
//
// Farther away the tufts thin out, cell by cell, as they sink into the ground, and the blades
// that are left get wider, so that none is much narrower than a pixel.
//
// Where grass covers the ground, a cell is a tuft at its own place. On other grounds with grass the
// 64 cells of a square of 56 cm (one of the coarsest grid, three of the next, and so on) all go to one
// clump, if there is one, with bare ground round it. So a clump has blades enough at any
// distance, and the last of them stand as far away as the last of the sward. By the water such clumps stand
// in the sward too, and take a part of its cells.
layout(local_size_x = 8, local_size_y = 8) in;

// As GrassField fills them. The colours are linear.
layout(set = 0, binding = 0, std140) uniform Field {
	vec4 planes[4];
	// The camera, and the seconds that the wind has blown.
	vec4 eye;
	// How far away the last tufts of each grid stand.
	vec4 ends;
	vec4 green;
	// The same where the land is dry.
	vec4 dry;
	// In .w how hard the wind blows on between its gusts, 0 for as in a fair and a strong one.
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
	// Where the map of the town near by begins (x and z), and how many metres it is on a side: 0 without one.
	vec4 town;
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
// Which two grounds are painted at a vertex, how much there is of the second, and whether either
// has clumps: bytes, not to be mixed.
layout(set = 0, binding = 4) uniform sampler2D grounds;

// The place across the water, 1 at its edge, how much more turf the causes lay there, the place across a road and metres from
// its middle to its edge, or 0 (GrassMap.lies).
layout(set = 0, binding = 6) uniform sampler2D lies;

// How high the grass may be in the town near by, 1 as elsewhere and 0 on a path (TownGrass).
layout(set = 0, binding = 10) uniform sampler2D town_grass;

#ifdef OF_GRASS
// Of each ground that has grass in clumps, as GroundMix.tufts() fills them. The colours are linear.
struct Ground {
	vec4 amount;  // The share of the squares that has a clump, below 0 for those in a sward by the water, that where the ground is not green, and as Field.more.w and the finest noise.
	vec4 turf_sizes;
	vec4 turf_field;
	vec4 sizes;   // Metres: the lowest and highest, and the narrowest and widest clump, from its middle.
	vec4 fresh;   // The colour of a fresh one, and how wide its blades are.
	vec4 old;     // That of an old one, and the share of its blades that is dry.
	vec4 afar;    // The colour of the ground from afar, and how much of it that has.
	vec4 habit;   // How far it leans out, how much it gives to the wind, the share with seed heads, and how full it is.
};
layout(set = 0, binding = 5, std140) uniform Grounds {
	Ground kinds[32];
	// Of each part of the open land its small flowers, as Meadows.small() has them, and first where there is none: how many times as many there are,
	// and up to where each of the first five colours goes; and how high the grass is, against elsewhere.
	vec4 small[2 * 160];
};
#endif
#ifdef OF_STREWN
// A kind of thing that lies on a ground, as StrewnField.numbers() fills them. The colours are linear.
struct Thing {
	vec4 amount;  // How many lie on a square metre of a patch, the share of them elsewhere, above which noise those patches are, and which field of that.
	vec4 size;    // Metres: the smallest and largest; how flat, from and to.
	vec4 lies;    // How deep it sinks in, as a part of its height, from and to; how far it leans, and how much it lies along the slope.
	vec4 one;     // A colour, and the first of its meshes.
	vec4 other;   // The colour it goes over into, and how many meshes it has.
	vec4 causes;  // How much more there is where stones lie, and how steep it can be.
	vec4 line;    // Its line along the sea: how high, how wide and how strong; and metres above the sea from which on there are none, or 0.
	vec4 look;    // Its grid; how many lie upside down; up to where it is dusty.
};
const int SHAPES = 7;
layout(set = 0, binding = 5, std140) uniform Strewn {
	// The level of the sea, how many times its size away a thing is gone, and how many there are.
	vec4 about;
	// How far away the last of each grid lie.
	vec4 reaches;
	// Of each mesh how high it is, and for how many there is room.
	vec4 shapes[SHAPES];
	// Of each ground its first thing, how many it has, and its texture.
	vec4 on_ground[32];
	Thing things[48];
} strewn;

#endif
#ifdef OF_PLANTS
// A kind of plant, as PlantField.numbers() fills them. The colours are linear.
struct Plant {
	vec4 size;    // The smallest and the largest, against its mesh; how large its patches are, 0 to 1; and its grid.
	vec4 causes;  // How much more there is where it is damp, and how steep it can be; how much its flowers differ; its first mesh.
	vec4 one;     // What its colour is times, and which field of noise its patches go by.
	vec4 other;   // What that colour goes over into.
};
// The same plant in one part of a forest or one kind of glade, or where there is none.
struct Here {
	vec4 amount;  // How many stand on a square metre of a patch, the share of them elsewhere, above which noise those patches are, and how many times larger they are.
	vec4 roof;    // The least and the most of the sky that the crowns over it cover, and those of the wood round it.
};
const int PLANTS = 16;
const int SHAPES = 32;
layout(set = 0, binding = 5, std140) uniform Undergrowth {
	// How many times its size away a plant is gone, and has the lighter mesh; how many there are; and the number of the first kind of glade.
	vec4 about;
	// How far away the last of each grid stand; and how many kinds there are.
	vec4 reaches;
	// Where the map of the roof lies: x, z, and 1 / metres across.
	vec4 roof_lies;
	// How much the leaves differ in tone.
	vec4 tones;
	// Of each mesh how large it is, for how many there is room, and how many times farther than others it is seen.
	vec4 shapes[SHAPES];
	// Of each ground how much of all this grows on it.
	vec4 on_ground[32];
	// Of each part all plants, and first of no part; and then of each kind of glade.
	Here in_part[96 * PLANTS];
	Plant plants[PLANTS];
} undergrowth;

#endif
#ifdef OF_MEADOW
// A kind of flower, as MeadowField.numbers() fills them. As Plant in the version "plants", and:
struct Plant {
	vec4 size;
	vec4 causes;
	vec4 one;
	vec4 other;
	vec4 how;     // From and up to how many metres beside a road it grows, or twice the same for everywhere.
};
// One of the flowers of a part of the open land.
struct Here {
	vec4 amount;  // As in the version "plants".
	vec4 which;   // Its number, or below 0 for none; whether the part has a sharp edge; and how much of it grows on ground that bears nothing else.
};
const int PLANTS = 24;
const int SHAPES = 48;
const int IN_ONE_PART = 8;
layout(set = 0, binding = 5, std140) uniform Undergrowth {
	vec4 about;
	vec4 reaches;
	vec4 roof_lies;
	vec4 tones;
	vec4 shapes[SHAPES];
	vec4 on_ground[32];
	// Of each part its flowers, and first of no part.
	Here in_part[160 * IN_ONE_PART];
	Plant plants[PLANTS];
} undergrowth;
#endif
#if defined(OF_PLANTS) || defined(OF_MEADOW)
// How much of the sky the crowns of the trees cover (TreeField.canopy).
layout(set = 0, binding = 8) uniform sampler2D roof;
#endif
#ifdef OF_WATER
// A kind of plant, as WaterPlantField.numbers() fills them. The colours are linear.
struct Plant {
	vec4 size;    // The smallest and the largest, against its mesh; how large its patches are, 0 to 1; and its grid.
	vec4 causes;  // How fast the water may run, and how steep the bed can be; how much its flowers differ; its first mesh.
	vec4 one;     // What its colour is times, and which field of noise its patches go by.
	vec4 other;   // What that colour goes over into, and the mesh of a whole stand of them, or below 0.
	vec4 how;     // Whether it floats; how many metres it is higher for each that the water is deep; and how gradually its patches end.
};
// The same plant along one kind of shore.
struct Here {
	vec4 amount;  // How many stand on a square metre of a patch, the share of them elsewhere, above which noise those patches are, and how many times larger they are.
	vec4 deep;    // The least and the most water over its foot, below 0 for how high over the water it stands; how many there are on marshy land, against those, and above which noise.
};
const int PLANTS = 7;
const int SHAPES = 16;
layout(set = 0, binding = 5, std140) uniform WaterPlants {
	// How many times its size away a plant is gone, and has the lighter mesh; how many there are; and metres between the places of the wide map.
	vec4 about;
	// How far away the last of each grid stand: the last grid is that of the whole stands.
	vec4 reaches;
	// Of each mesh how large it is, for how many there is room, and how high.
	vec4 shapes[SHAPES];
	// Of each ground how much of all this grows on it, out of the water.
	vec4 on_ground[32];
	// Of each kind of shore all plants; none of the first.
	Here on_shore[16 * PLANTS];
	Plant plants[PLANTS];
} undergrowth;

// What GrassMap.waters has of each vertex: how deep the water is (two bytes), how fast it runs, and the number of the kind of shore. Not to be mixed.
layout(set = 0, binding = 8) uniform sampler2D waters;
// The same farther away, for each place of ShoreMap: the height of the ground, how deep the water is, how fast, and the number.
layout(set = 0, binding = 9) uniform sampler2D wide_waters;
#endif
// Where something may lie, how many stones the ground has there, where something may grow in the woods, and the number of the
// part of a forest or the kind of glade, or from OPEN_LAND on that of a part of the open land, which is not to be mixed (GrassMap.gathers).
layout(set = 0, binding = 7) uniform sampler2D gathers;
// The number before the first part of the open land: GrassMap.OPEN_LAND.
const int OPEN_LAND = 95;

// What one draws with: indices, instances, and where they begin.
struct Draw {
	uint indices;
	uint instances;
	uint first_index;
	int vertex_offset;
	uint first_instance;
};
#ifndef OF_GRASS
// An instance of a MultiMesh: three rows of a matrix, a colour and four numbers, as strewn.gdshader and plant.gdshader take them.
struct Lying {
	vec4 rows[3];
	vec4 colour;
	vec4 custom;
};
#define LIST(N, M) layout(set = 1, binding = N, std430) restrict buffer Draws##N { Draw draws##N; }; \
		layout(set = 1, binding = M, std430) restrict writeonly buffer Lies##N { Lying lies##N[]; };
#endif
#ifdef OF_STREWN
LIST(0, 7)
LIST(1, 8)
LIST(2, 9)
LIST(3, 10)
LIST(4, 11)
LIST(5, 12)
LIST(6, 13)
#endif
#ifdef OF_PLANTS
LIST(0, 32)
LIST(1, 33)
LIST(2, 34)
LIST(3, 35)
LIST(4, 36)
LIST(5, 37)
LIST(6, 38)
LIST(7, 39)
LIST(8, 40)
LIST(9, 41)
LIST(10, 42)
LIST(11, 43)
LIST(12, 44)
LIST(13, 45)
LIST(14, 46)
LIST(15, 47)
LIST(16, 48)
LIST(17, 49)
LIST(18, 50)
LIST(19, 51)
LIST(20, 52)
LIST(21, 53)
LIST(22, 54)
LIST(23, 55)
LIST(24, 56)
LIST(25, 57)
LIST(26, 58)
LIST(27, 59)
LIST(28, 60)
LIST(29, 61)
LIST(30, 62)
LIST(31, 63)
#endif
#ifdef OF_MEADOW
LIST(0, 48)
LIST(1, 49)
LIST(2, 50)
LIST(3, 51)
LIST(4, 52)
LIST(5, 53)
LIST(6, 54)
LIST(7, 55)
LIST(8, 56)
LIST(9, 57)
LIST(10, 58)
LIST(11, 59)
LIST(12, 60)
LIST(13, 61)
LIST(14, 62)
LIST(15, 63)
LIST(16, 64)
LIST(17, 65)
LIST(18, 66)
LIST(19, 67)
LIST(20, 68)
LIST(21, 69)
LIST(22, 70)
LIST(23, 71)
LIST(24, 72)
LIST(25, 73)
LIST(26, 74)
LIST(27, 75)
LIST(28, 76)
LIST(29, 77)
LIST(30, 78)
LIST(31, 79)
LIST(32, 80)
LIST(33, 81)
LIST(34, 82)
LIST(35, 83)
LIST(36, 84)
LIST(37, 85)
LIST(38, 86)
LIST(39, 87)
LIST(40, 88)
LIST(41, 89)
LIST(42, 90)
LIST(43, 91)
LIST(44, 92)
LIST(45, 93)
LIST(46, 94)
LIST(47, 95)
#endif
#ifdef OF_WATER
LIST(0, 16)
LIST(1, 17)
LIST(2, 18)
LIST(3, 19)
LIST(4, 20)
LIST(5, 21)
LIST(6, 22)
LIST(7, 23)
LIST(8, 24)
LIST(9, 25)
LIST(10, 26)
LIST(11, 27)
LIST(12, 28)
LIST(13, 29)
LIST(14, 30)
LIST(15, 31)
#endif

#ifdef OF_GRASS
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
#endif

const float TAU = 6.283185307;
// Its kind: a tuft of grass, a weed, a flower (plus 0 to 1 for which), or a seed head.
const float GRASS = 0.0;
const float WEED = 1.0;
const float SEEDS = 2.0;
const float FLOWER = 3.0;
// One of a clump: -1 and less, for how far it leans out of that, in steps of 1/32, and which way, as the
// part after the point.
const float CLUMP = -1.0;
// A square with room for a clump is 1 << FINEST_CELLS cells of the finest grid wide, and one of the coarsest.
const int FINEST_CELLS = 3;
// The side of that square, in metres: GrassField.PITCH times 8.
const float SQUARE = 0.56;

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

vec2 part_of_tile(vec2 at, float index) {
	return turned_by(at, 2.4 * index) + fract(vec2(0.7549, 0.5698) * index);
}

vec2 parts_of(float step) {
	float t = smoothstep(0.25, 0.75, fract(step));
	return vec2(1.0 - t, t) / sqrt(1.0 - 2.0 * t + 2.0 * t * t);
}

float dry_of(float moist) {
	return smoothstep(0.05, 0.8, -moist);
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

// As in ground.gdshader.
vec4 unrepeated_noise(vec2 at, float wide) {
	vec2 much = parts_of(0.8 * wide);
	float index = floor(0.8 * wide);
	return noise_at(part_of_tile(at, index)) * much.x + noise_at(part_of_tile(at, index + 1.0)) * much.y;
}

// All the noises of the ground at a place.
struct Noises {
	vec4 widest;
	vec4 wide;
	vec4 noise3;
	vec4 noise2;
	vec4 noise1;
	vec4 noise0;
};

Noises noises_at(vec2 place) {
	Noises n;
	n.widest = widest_noise(place);
	n.wide = wide_noise(place);
	n.noise3 = noise_at(place / 97.0);
	n.noise2 = unrepeated_noise(turned_by(place, 1.3) / 29.0, n.wide.w);
	n.noise1 = unrepeated_noise(turned_by(place, 2.6) / 7.3, 2.0 * n.wide.w);
	n.noise0 = 0.7071 * (noise_at(turned_by(place, 0.4) / 2.3) + noise_at(turned_by(place, 1.9) / 3.1).yzwx);
	return n;
}

// The noises as the layers of the ground take them, as in ground.gdshader.
mat4 fields_of(Noises n) {
	return mat4(n.noise0, n.noise1.yzwx, n.noise2.wxyz, n.noise3.zwxy);
}

float across_water(vec2 place) {
	return abs(textureLod(lies, map_at(place), 0.0).x);
}

// How much of what grows by itself people leave there: all of it outside a town.
float left_in_town(vec2 place) {
	vec2 at = (place - field.town.xy) / max(field.town.z, 1.0);
	return field.town.z > 0.0 && all(greaterThan(at, vec2(0.0))) && all(lessThan(at, vec2(1.0))) ? textureLod(town_grass, at, 0.0).r : 1.0;
}

// The ground, and how much of the grass is allowed there: none in the water, and less right beside it.
vec4 land_at(vec2 place) {
	vec4 found = textureLod(land, map_at(place), 0.0);
	found.w *= left_in_town(place);
	found.w *= smoothstep(1.0, 1.7, across_water(place));
	return found;
}

// How far beside its place the ground reads what is painted there. Not by the water.
vec2 beside(Noises n, vec2 place) {
	return 2.0 * mix(0.12, 1.0, smoothstep(1.2, 5.0, across_water(place))) * (1.3 * n.noise3.xy + 0.75 * n.noise2.zw + 0.45 * n.noise1.xy + 0.25 * n.noise0.xy);
}

// From cool to warm, which the damp turns as it does that of the ground.
float hue_of(Noises n, float moist) {
	return 0.45 * n.wide.y + 0.6 * n.widest.y + 0.35 * n.noise3.y + 0.3 * n.noise2.y + 0.2 * n.noise1.y + 0.15 * n.noise0.y - 0.7 * moist;
}

#ifdef OF_GRASS
float seasoned_of(Noises n) {
	return 0.5 + 0.5 * clamp(0.45 * n.noise1.z + 0.35 * n.noise2.x + 0.35 * n.noise0.y, -1.0, 1.0);
}

#endif

// Whether the camera can't see it there, to within [margin] metres.
bool is_hidden(vec3 root, float margin) {
	for (int i = 0; i < 4; i++) {
		if (dot(field.planes[i].xyz, root) - field.planes[i].w > margin) {
			return true;
		}
	}
	return false;
}

#ifdef OF_GRASS
// How far a tuft bends: gusts cross the field, and feet that stand there push it aside, and down.
vec2 bent(vec2 place, float height, float gives) {
	vec2 way = field.wind.xy;
	vec2 blown = place - way * field.wind.z * field.eye.w;
	float gust = noise_at(turned_by(blown, 0.5) * vec2(1.0, 0.6) / 130.0).z + 0.45 * noise_at(turned_by(blown, 1.1) / 47.0).x;
	// In a storm it hardly drops between the gusts.
	gust = smoothstep(-0.6, 2.0, gust + field.cool.w);
	vec2 bend = way * field.wind.w * (0.16 + gust) * gives;
	vec2 aside = place - field.feet.xz;
	float pressed = 1.0 - smoothstep(0.15, 1.0, length(aside) / field.feet.w);
	pressed *= 1.0 - smoothstep(0.3, 0.6, abs(height - field.feet.y));
	return bend + aside / max(length(aside), 0.01) * 1.3 * pressed;
}

void draw(Tuft tuft, float away) {
	int list = grid.level == 4 ? 3 : away < 0.75 * field.ends.y * 0.5 ? 0 : away < field.ends.y ? 1 : 2;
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

// The number of the part of the open land there, or 0.
int small_at(vec2 place) {
	int side = textureSize(gathers, 0).x;
	ivec2 vertex = ivec2(floor(place / field.more.z + 0.5));
	return max(int(255.0 * texelFetch(gathers, (vertex + 65536 * side) % side, 0).w + 0.5) - OPEN_LAND, 0);
}

// A cell of the sward. Returns whether the ground there is all covered by it, so that there is no
// room for clumps, or has its tuft.
bool sward(ivec2 cell, vec4 chance, vec4 chance2, vec2 place, vec3 root, vec4 ground, float away, float gone) {
	bool stems = grid.level == 4;
	vec4 ends = field.ends;
	// The noises that mix the ground, so that grass is thin where that is bare.
	Noises n = noises_at(place);
	float turf = dot(field.turf_sizes, field.turf_field * fields_of(n)) + 0.35 * dot(field.turf_field, n.wide) - field.more.w;
	vec2 painted_at = map_at(place + beside(n, place));
	turf = smoothstep(-1.1, 0.5, turf + textureLod(lies, painted_at, 0.0).y);
	vec4 grown = textureLod(growth, painted_at, 0.0);
	if (grown.x < 0.02) {
		return false;
	}
	// Towards another ground it thins out, in patches, and gets shorter and drier.
	float covers = smoothstep(0.2, 0.85, grown.x + (0.3 * n.noise0.w + 0.25 * n.noise1.y) * grown.x * (1.0 - grown.x) * 2.0);
	float tall = smoothstep(0.3, 0.7, grown.y + 0.14 * n.noise1.w + 0.1 * n.noise0.w + 0.3 * (chance2.w - 0.5));
	// The part of the open land, which goes over into the next by chance.
	vec2 aside_for_part = random(cell, 10 * grid.level + 3).xy - 0.5;
	int part = small_at(place + 40.0 * aside_for_part);
	int right_here = small_at(place);
	if (right_here != 0 && small[2 * right_here + 1].w > 1.5) {
		// A field ends where it ends, but not in steps as wide as the map is fine.
		part = small_at(place + 3.4 * aside_for_part);
		part = part == 0 ? right_here : part;
	} else if (part == 0 || small[2 * part + 1].w > 0.5 || small[2 * right_here + 1].w > 0.5) {
		part = right_here;
	}
	float lower = small[2 * part + 1].z;
	tall *= clamp(4.0 * lower - 3.0, 0.0, 1.0);
	float moist = 2.0 * grown.z - 1.0;
	float dry = dry_of(moist);
	// Dry grass is not all as dry: some patches are green still, and others bleached.
	float parched = clamp(dry * (1.0 + 0.45 * n.noise1.x + 0.35 * n.noise2.w + 0.3 * n.noise0.z), 0.0, 1.0);
	// Nor is it as lush all over where it is damp.
	float lush = clamp(smoothstep(0.1, 0.9, moist) * (0.85 + 0.4 * n.noise2.w + 0.35 * n.noise1.x), 0.0, 1.0);
	float much = ground.w * covers * mix(mix(mix(0.82, 0.2, dry), 1.0 - 0.15 * dry, turf), 1.0, tall);

	// -- Its kind and its height. --
	float kind = GRASS;
	if (stems) {
		// Seed heads where it is tall or dry, and flowers here and there.
		if (chance2.x < (0.85 * grown.w * (1.0 - 0.75 * tall) + 0.012) * small[2 * part].x) {
			// In the colours that the part of the land has.
			float which = min(fract(0.5 + 0.35 * n.noise2.y + 0.25 * n.noise1.w + 0.35 * chance.x), 0.99);
			vec4 upto = small[2 * part];
			int colour = which < upto.y ? 0 : which < upto.z ? 1 : which < upto.w ? 2 : which < small[2 * part + 1].x ? 3 : which < small[2 * part + 1].y ? 4 : 5;
			kind = FLOWER + (float(colour) + 0.5) / 6.0;
		} else {
			kind = SEEDS;
			much *= 0.5 * max(tall, 0.6 * dry) * smoothstep(-0.6, 0.9, n.noise1.z + 0.5 * n.noise2.z);
		}
	} else if (tall < 0.5 && random(cell, 10 * grid.level + 2).x < 0.03 + 0.09 * smoothstep(0.4, 1.6, n.noise1.x + 0.4 * n.noise0.z)) {
		// Here and there a weed with a few broad leaves that lie low.
		kind = WEED;
	}
	float there = (1.0 - smoothstep(0.75 * gone, gone, away)) * smoothstep(0.0, 0.12, much - chance.w);
	if (there < 0.03) {
		return covers > 0.99;
	}
	// Farther away the blades differ less from each other and from the ground, and are never thinner
	// than a few pixels: or they flicker.
	float near = 1.0 - smoothstep(0.15 * ends.y, 0.55 * ends.z, away);
	float seasoned = seasoned_of(n);
	float high = mix(field.heights.x, field.heights.y, clamp(0.65 * seasoned + 0.35 * chance2.y + 0.1 * lush, 0.0, 1.0)) * mix(0.5 + 0.2 * dry, 1.0, turf);
	high *= mix(1.0, 0.5, mix(dry, parched, 0.5)) * mix(1.0, 1.35, lush);
	high = mix(high, mix(field.heights.z, field.heights.w, clamp(0.55 * chance2.y + 0.45 * seasoned, 0.0, 1.0)) * mix(1.0, 1.1, lush), tall);
	high *= mix(0.75, 1.0, covers) * lower;
	float blade = field.widths.x * mix(0.8, 1.25, chance2.z) * mix(1.0, 1.35, tall) * mix(1.0, 0.75, dry) * mix(1.0, 1.15, lush);
	float spread = field.widths.y * mix(0.8, 1.3, chance2.z);
	float pixel = field.widths.z * away;
	if (stems) {
		high = kind == SEEDS ? high * mix(1.0, 1.22, chance2.y) + 0.12 * dry * chance2.z : high + mix(0.03, 0.12, chance2.y);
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

	// -- The colour. --
	float shade = shade_of(n.wide, n.widest);
	// About as light as the ground makes it, from the soil and the turf below it.
	vec3 plain = 0.68 * mix(field.green.rgb, field.dry.rgb, dry) * shade * colour_of(hue_of(n, moist), field.cool.rgb, field.warm.rgb);
	vec3 own = mix(vec3(0.6, 0.92, 0.5), vec3(1.0, 1.02, 0.62), clamp(0.5 + 0.5 * (seasoned - 0.5) + 0.7 * (chance2.z - 0.5) - 0.3 * moist, 0.0, 1.0));
	own = 1.35 * plain * mix(own, vec3(1.0, 0.95, 0.75), 0.7 * parched);
	if (kind == WEED) {
		own *= vec3(0.75, 1.05, 0.8);
	}
	float straw = 0.07 + 0.2 * tall * seasoned + parched * mix(0.25, 0.75, seasoned) + 0.3 * (1.0 - covers);
	draw(Tuft(vec4(root, high), vec4(bent(place, ground.x, mix(0.75, 1.0, tall)), blade, spread), vec4(ground.yz, kind, chance.x),
			vec4(own, near), vec4(plain, straw)), away);
	return true;
}

// A cell of the clump in the square where it is, if there is one: of a ground that has them, or, with [in_sward], one of
// those that stand in the sward by the water. Returns whether the cell is part of one.
bool clump(ivec2 cell, vec4 chance, vec4 chance2, float gone, bool in_sward) {
	bool stems = grid.level == 4;
	ivec2 square = stems ? ivec2(floor((vec2(cell) + 0.5) * grid.pitch / SQUARE)) : cell >> (FINEST_CELLS - grid.level);
	vec4 one = random(square, 100);
	vec4 two = random(square, 101);
	vec4 three = random(square, 102);
	vec2 middle = (vec2(square) + one.xy) * SQUARE;
	Noises n = noises_at(middle);

	// The ground it is on: that of one of the four vertices round it, by chance, as near as each is.
	vec2 on = (middle + beside(n, middle)) / field.more.z;
	ivec2 vertex = ivec2(floor(on)) + ivec2(greaterThan(fract(on), two.xy));
	int side = textureSize(grounds, 0).x;
	// Never the remainder of a number below 0, which a GPU may take as it likes.
	vec4 painted = texelFetch(grounds, (vertex + 65536 * side) % side, 0);
	if (painted.w == 0.0) {
		return false;
	}
	int first = int(255.0 * painted.x + 0.5);
	int second = int(255.0 * painted.y + 0.5);
	vec4 map = textureLod(growth, map_at(middle), 0.0);
	vec2 lies_there = textureLod(lies, map_at(middle), 0.0).xy;
	float moist = 2.0 * map.z - 1.0;
	float shows;
	Ground kind;
	if (in_sward) {
		// Where it is wet and near the water's edge, in groups, with gaps through which one gets to it.
		kind = kinds[kinds[first].amount.x < 0.0 ? first : second];
		shows = kind.amount.x < 0.0 ? smoothstep(0.3, 0.8, moist) * (1.0 - smoothstep(2.0, 4.2, abs(lies_there.x))) : 0.0;
		shows *= smoothstep(0.0, 1.1, n.noise2.y + 0.6 * n.noise1.x);
	} else {
		// Of the two that are painted there one of those with clumps, by chance too. Where there is less of those
		// than of something else, it is that which shows: no clumps on the sand of a beach by a wood.
		vec2 parts = vec2(1.0 - painted.z, painted.z) * step(1e-4, vec2(kinds[first].amount.x, kinds[second].amount.x));
		shows = smoothstep(0.45, 0.85, parts.x + parts.y);
		kind = kinds[two.z * (parts.x + parts.y) < parts.y ? second : first];
	}
	if (shows <= 0.0) {
		return false;
	}
	// How green the ground is there: as ground.gdshader lays the layer that is.
	vec4 finest = (textureLod(variation, turned_by(middle, 1.0) / 1.3, 0.0) + textureLod(variation, turned_by(middle, 2.3) / 1.7, 0.0).wxyz - 1.0) * 3.5355;
	float strength_finest = clamp(1.0 + 0.4 * n.noise2.x + 0.3 * n.noise3.z, 0.25, 1.75);
	vec4 strength = vec4(clamp(1.0 + 0.45 * n.noise3.w, 0.3, 1.7), clamp(1.0 + 0.35 * n.wide.w, 0.4, 1.6), 1.0, 1.0);
	float green = dot(kind.turf_sizes * strength, kind.turf_field * fields_of(n))
			+ dot(kind.turf_field, kind.amount.w * strength_finest * finest + 0.35 * n.wide) - kind.amount.z;
	green = in_sward ? 1.0 : smoothstep(-0.5, 0.4, green + lies_there.y);
	vec4 land_there = land_at(middle);
	if (one.z >= abs(kind.amount.x) * mix(kind.amount.y, 1.0, green) * shows * land_there.w || (stems && three.z >= kind.habit.z)) {
		return false;
	}

	// Many are small and few are large, and where the ground is not green they are small.
	float large = pow(two.w, 1.6) * mix(0.35, 1.0, green);
	float wide = mix(kind.sizes.z, kind.sizes.w, large);
	float full = clamp(kind.habit.w * mix(0.35, 1.0, large), 0.0, 1.0);
	// The one that is left far away always stands there.
	if (grid.level < 3 && chance.w > full) {
		return false;
	}
	float angle = TAU * chance.x;
	float out_ = pow(chance.y, 0.6);
	vec2 aside = vec2(cos(angle), sin(angle)) * out_;
	vec2 place = middle + aside * wide * (1.0 + 0.3 * sin(2.0 * angle + TAU * three.x) + 0.2 * sin(5.0 * angle + TAU * three.w));
	vec4 ground = land_at(place);
	vec3 root = vec3(place.x, ground.x, place.y);
	float away = distance(root, field.eye.xyz);
	if (away > gone || ground.w <= 0.0 || is_hidden(root, 0.7)) {
		return true;
	}
	float there = 1.0 - smoothstep(0.75 * gone, gone, away);
	if (there < 0.03) {
		return true;
	}
	float near = 1.0 - smoothstep(0.15 * field.ends.y, 0.55 * field.ends.z, away);
	float seasoned = seasoned_of(n);

	// The highest in the middle.
	float high = mix(kind.sizes.x, kind.sizes.y, clamp(0.45 * large + 0.4 * three.x + 0.2 * moist, 0.0, 1.0));
	high *= mix(1.0, 0.6, out_ * out_) * mix(0.75, 1.2, chance2.y) * there;
	float blade = field.widths.x * kind.fresh.w * mix(0.8, 1.25, chance2.z);
	float pixel = field.widths.z * away;
	float spread = 0.45 * wide * mix(0.7, 1.2, chance2.z);
	float what = CLUMP - floor(32.0 * clamp(kind.habit.x * out_, 0.0, 1.9)) - 0.99 * chance.x;
	if (stems) {
		what = SEEDS;
		high *= mix(1.15, 1.4, chance2.y);
		blade = 0.0022;
	}
	blade = max(blade, (stems ? 0.7 : 1.7) * pixel);

	// Each clump has its own age, and in it the blades differ a little.
	vec3 varied = shade_of(n.wide, n.widest) * colour_of(hue_of(n, moist), field.cool.rgb, field.warm.rgb);
	float age = clamp(0.5 + 0.9 * (three.y - 0.5) + 0.5 * (seasoned - 0.5) + 0.35 * (chance2.z - 0.5) - 0.35 * (green - 0.5) - 0.35 * moist, 0.0, 1.0);
	vec3 own = 0.9 * varied * mix(kind.fresh.rgb, kind.old.rgb, age);
	vec3 plain = mix(own * 0.8, 0.68 * varied * kind.afar.rgb, 0.8 * kind.afar.w);
	draw(Tuft(vec4(root, high), vec4(bent(place, ground.x, kind.habit.y), blade, spread), vec4(ground.yz, what, stems ? chance2.x : chance.z),
			vec4(own, near), vec4(plain, kind.old.w * mix(0.6, 1.4, age))), away);
	return true;
}

void main() {
	ivec2 cell = grid.first + ivec2(gl_GlobalInvocationID.xy);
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
	vec4 ground = land_at(place);
	vec3 root = vec3(place.x, ground.x, place.y);
	float away = distance(root, field.eye.xyz);
	// A clump is never farther than this from its cells.
	const float ROUND = 1.0;
	if (away > gone + ROUND || is_hidden(root, 0.7 + ROUND)) {
		return;
	}
	// Far enough from the water that the whole square is.
	if (across_water(place) < 5.5 && clump(cell, chance, chance2, gone, true)) {
		return;
	}
	if (away <= gone && ground.w > 0.0 && !is_hidden(root, 0.7) && sward(cell, chance, chance2, place, root, ground, away, gone)) {
		return;
	}
	clump(cell, chance, chance2, gone, false);
}
#endif

#ifndef OF_GRASS
// The texel of a map with what is at a vertex. Never the remainder of a number below 0, which a GPU may take as it likes.
ivec2 texel(ivec2 vertex) {
	int side = textureSize(grounds, 0).x;
	return (vertex + 65536 * side) % side;
}

// Metres to the edge of the nearest road, below 0 on it, as GroundMix.across_road() has it.
float beside_road(ivec2 corner, vec2 part) {
	vec4 across;
	float half_wide = 0.0;
	for (int i = 0; i < 4; i++) {
		vec4 found = texelFetch(lies, texel(corner + ivec2(i & 1, i >> 1)), 0);
		across[i] = found.z;
		half_wide = max(half_wide, found.w);
	}
	if (half_wide <= 0.0) {
		return 100.0;
	}
	float most = max(max(across.x, across.y), max(across.z, across.w));
	float least = min(min(across.x, across.y), min(across.z, across.w));
	if (most > 0.0 && least < 0.0 && most - least > 1.6 * field.more.z / half_wide) {
		across = abs(across);
	}
	return (abs(mix(mix(across.x, across.y, part.x), mix(across.z, across.w, part.x), part.y)) - 1.0) * half_wide;
}

// The triangle of the ground's mesh at a place, and not the mean of the vertices: small things would float. How much it rises to the
// east and to the south in a metre, and how high it is.
vec3 triangle_at(vec2 place) {
	vec2 at = place / field.more.z;
	ivec2 corner = ivec2(floor(at));
	vec2 part = fract(at);
	float low = texelFetch(land, texel(corner), 0).x;
	float high = texelFetch(land, texel(corner + ivec2(1, 1)), 0).x;
	float other = texelFetch(land, texel(corner + (part.x > part.y ? ivec2(1, 0) : ivec2(0, 1))), 0).x;
	vec2 rises = part.x > part.y ? vec2(other - low, high - other) : vec2(high - other, other - low);
	return vec3(rises / field.more.z, low + dot(rises, part));
}
#endif

#ifdef OF_STREWN
void lay(int shape, Lying it) {
	uint most = uint(strewn.shapes[shape].y);
	uint at;
	// Past the room there is, it takes its count back.
#define PUT(N) case N: at = atomicAdd(draws##N.instances, 1u); if (at < most) { lies##N[at] = it; } else { atomicAdd(draws##N.instances, 0xffffffffu); } break;
	switch (shape) {
		PUT(0)
		PUT(1)
		PUT(2)
		PUT(3)
		PUT(4)
		PUT(5)
		PUT(6)
	}
}

void main() {
	ivec2 cell = grid.first + ivec2(gl_GlobalInvocationID.xy);
	vec4 chance = random(cell, 200 + 10 * grid.level);
	vec2 place = (vec2(cell) + chance.xy) * grid.pitch;
	float reach = strewn.reaches[grid.level];
	vec4 around = textureLod(land, map_at(place), 0.0);
	if (distance(vec3(place.x, around.x, place.y), field.eye.xyz) > reach || is_hidden(vec3(place.x, around.x, place.y), 1.0)) {
		return;
	}
	vec4 gathered = textureLod(gathers, map_at(place), 0.0);
	float open = smoothstep(0.55, 0.95, gathered.x) * smoothstep(1.1, 1.6, across_water(place)) * smoothstep(0.5, 0.95, left_in_town(place));
	if (open <= 0.0) {
		return;
	}

	// The ground it is on: that of one of the four vertices round it, by chance, as near as each is.
	Noises n = noises_at(place);
	vec4 chance2 = random(cell, 201 + 10 * grid.level);
	vec4 chance3 = random(cell, 202 + 10 * grid.level);
	vec4 chance4 = random(cell, 203 + 10 * grid.level);
	vec2 on = (place + beside(n, place)) / field.more.z;
	vec4 painted = texelFetch(grounds, texel(ivec2(floor(on)) + ivec2(greaterThan(fract(on), chance4.xy))), 0);
	vec4 ground = strewn.on_ground[int(255.0 * (chance4.z < painted.z ? painted.y : painted.x) + 0.5)];

	vec3 lies_on = triangle_at(place);
	vec2 rises = lies_on.xy;
	vec3 root = vec3(place.x, lies_on.z, place.y);
	float steep = length(rises);
	float above = root.y - strewn.about.x;
	mat4 fields = fields_of(n);

	// Which of the things of that ground lies here, if any.
	float left = chance.z;
	Thing thing;
	bool found = false;
	for (int i = int(ground.x); i < int(ground.x + ground.y); i++) {
		thing = strewn.things[i];
		if (int(thing.look.x) != grid.level || steep > thing.causes.y) {
			continue;
		}
		// In groups, in patches of half a metre to ten metres, more where the causes put it.
		vec4 mine = vec4(equal(ivec4(int(thing.amount.w)), ivec4(0, 1, 2, 3)));
		float there = dot(mine, fields * vec4(0.62, 0.62, 0.42, 0.24)) + thing.causes.x * (2.0 * gathered.y - 1.0) - thing.amount.z;
		float much = mix(thing.amount.y, 1.0, smoothstep(-0.35, 0.45, there));
		// The line that the ground's shader has too: where the sea left it.
		float from_line = (above - thing.line.x - 0.25 * n.wide.z - 0.2 * n.noise3.z - 0.1 * n.noise2.z) / thing.line.y;
		much *= mix(1.0, exp(-from_line * from_line), thing.line.z);
		much *= thing.line.w > 0.0 ? 1.0 - smoothstep(0.75 * thing.line.w, thing.line.w, above) : 1.0;
		left -= thing.amount.x * strewn.about.z * grid.pitch * grid.pitch * much * open * (1.0 - smoothstep(0.8 * thing.causes.y, thing.causes.y, steep));
		if (left < 0.0) {
			found = true;
			break;
		}
	}
	if (!found) {
		return;
	}

	// Many are small and few are large.
	float size = thing.size.x * pow(thing.size.y / thing.size.x, pow(chance2.x, 2.2));
	float away = distance(root, field.eye.xyz);
	float gone = min(size * strewn.about.y, reach * mix(0.6, 1.0, chance2.y));
	float stays = 1.0 - smoothstep(0.7 * gone, gone, away);
	// All of it lies beside the road.
	if (stays < 0.05 || beside_road(ivec2(floor(place / field.more.z)), fract(place / field.more.z)) < 0.1 + 0.5 * size) {
		return;
	}
	int shape = int(thing.one.w) + min(int(chance2.z * thing.other.w), int(thing.other.w) - 1);
	size *= stays;
	vec3 scale = size * vec3(1.0, mix(thing.size.z, thing.size.w, chance2.w), mix(0.8, 1.2, chance3.w));

	// It lies on the slope and leans a little, and what was washed up lies along it.
	float lean = TAU * chance4.w;
	vec3 up = normalize(vec3(-rises.x, 1.0, -rises.y) + thing.lies.z * chance3.y * vec3(cos(lean), 0.0, sin(lean)));
	float turned = TAU * chance3.x;
	if (thing.lies.w > 0.0 && steep > 0.005) {
		turned = atan(rises.x, -rises.y) + (chance3.x - 0.5) * (0.5 * TAU) * (1.0 - thing.lies.w) + (chance2.y < 0.5 ? 0.0 : 0.5 * TAU);
	}
	vec3 ahead = normalize(cross(vec3(-sin(turned), 0.0, cos(turned)), up)) * -1.0;
	float tall = strewn.shapes[shape].x * scale.y;
	root += up * -mix(thing.lies.x, thing.lies.y, chance3.z) * tall;
	if (chance4.x < thing.look.y) {
		root += up * tall;
		up = -up;
	}
	vec3 aside = cross(ahead, up);
	mat3 turn = mat3(ahead * scale.x, up * scale.y, aside * scale.z);

	vec3 colour = mix(thing.one.rgb, thing.other.rgb, chance4.y) * mix(0.8, 1.2, chance4.z) * shade_of(n.wide, n.widest);
	Lying it;
	for (int i = 0; i < 3; i++) {
		it.rows[i] = vec4(turn[0][i], turn[1][i], turn[2][i], root[i]);
	}
	it.colour = vec4(colour, thing.look.z);
	it.custom = vec4(ground.z, chance3.w, 0.0, 0.0);
	lay(shape, it);
}
#endif

#if defined(OF_PLANTS) || defined(OF_WATER) || defined(OF_MEADOW)
void plant(int shape, Lying it) {
	uint most = uint(undergrowth.shapes[shape].y);
	uint at;
	// Past the room there is, it takes its count back.
#define PUT(N) case N: at = atomicAdd(draws##N.instances, 1u); if (at < most) { lies##N[at] = it; } else { atomicAdd(draws##N.instances, 0xffffffffu); } break;
	switch (shape) {
		PUT(0)
		PUT(1)
		PUT(2)
		PUT(3)
		PUT(4)
		PUT(5)
		PUT(6)
		PUT(7)
		PUT(8)
		PUT(9)
		PUT(10)
		PUT(11)
		PUT(12)
		PUT(13)
		PUT(14)
		PUT(15)
#if defined(OF_PLANTS) || defined(OF_MEADOW)
		PUT(16)
		PUT(17)
		PUT(18)
		PUT(19)
		PUT(20)
		PUT(21)
		PUT(22)
		PUT(23)
		PUT(24)
		PUT(25)
		PUT(26)
		PUT(27)
		PUT(28)
		PUT(29)
		PUT(30)
		PUT(31)
#endif
#ifdef OF_MEADOW
		PUT(32)
		PUT(33)
		PUT(34)
		PUT(35)
		PUT(36)
		PUT(37)
		PUT(38)
		PUT(39)
		PUT(40)
		PUT(41)
		PUT(42)
		PUT(43)
		PUT(44)
		PUT(45)
		PUT(46)
		PUT(47)
#endif
	}
}

// So many times its size away a plant begins to have fewer beside it, down to this share.
const float THINS = 30.0;
#ifdef OF_MEADOW
const float FEWEST = 0.25;
#else
const float FEWEST = 0.4;
#endif
#endif

#if defined(OF_PLANTS) || defined(OF_MEADOW)
// Metres from a plant up to which the place lies whose part of the forest, or of the open land, it goes by: stands.BORDER_OF_PLANTS.
const float BORDER = 30.0;
// How much the tone of the leaves goes by the soil and by the plant itself, and the share of the plants that are drying up: as in scripts/world/plot.gd.
const vec2 TONES = vec2(0.6, 0.55);
const float DRY = 0.05;

// The tone of the leaves, as plant.gdshader has it: most of it by the soil, which neighbours share, and a little of its own, both -1 to 1; and now and then one is
// drying up. All of it by [param much], which is 0 for none.
float tone_of(float soil, float own, float dries, float much) {
	if (dries < DRY * much) {
		return 1.0 + much * mix(0.4, 1.0, dries / (DRY * much));
	}
	return much * clamp(TONES.x * soil + TONES.y * own, -1.0, 1.0);
}

// How much of the sky the crowns cover over a place; none outside the forests.
float roof_at(vec2 place) {
	vec2 at = (place - undergrowth.roof_lies.xy) * undergrowth.roof_lies.zw;
	return any(lessThan(at, vec2(0.0))) || any(greaterThan(at, vec2(1.0))) ? 0.0 : textureLod(roof, at, 0.0).r;
}

// The number of the part of the forest or of the kind of glade there; in the version "meadow" that of the part of the open land.
int part_at(vec2 place) {
	int found = int(255.0 * texelFetch(gathers, texel(ivec2(floor(place / field.more.z + 0.5))), 0).w + 0.5);
#ifdef OF_MEADOW
	return max(found - OPEN_LAND, 0);
#else
	return found > OPEN_LAND ? 0 : found;
#endif
}

// Whether that much is between the first and the second, with soft borders. From 0 or up to 1 there is no border.
float between(float much, vec2 ends, float soft) {
	return (ends.x <= 0.0 ? 1.0 : smoothstep(ends.x - soft, ends.x + soft, much)) * (ends.y >= 1.0 ? 1.0 : 1.0 - smoothstep(ends.y - soft, ends.y + soft, much));
}

void main() {
	ivec2 cell = grid.first + ivec2(gl_GlobalInvocationID.xy);
	vec4 chance = random(cell, 300 + 10 * grid.level);
	vec2 place = (vec2(cell) + chance.xy) * grid.pitch;
	float far = undergrowth.reaches[grid.level];
	vec4 around = textureLod(land, map_at(place), 0.0);
	if (distance(vec3(place.x, around.x, place.y), field.eye.xyz) > far || is_hidden(vec3(place.x, around.x + 0.5, place.y), 1.6)) {
		return;
	}
	vec4 gathered = textureLod(gathers, map_at(place), 0.0);
	float open = smoothstep(0.55, 0.95, min(gathered.x, gathered.z)) * smoothstep(1.15, 1.6, across_water(place)) * smoothstep(0.5, 0.95, left_in_town(place));
	if (open <= 0.0) {
		return;
	}
	// The part of the forest that it goes by, some metres away by chance: so they go over into each other. A glade has a sharper edge.
	vec4 chance5 = random(cell, 304 + 10 * grid.level);
	vec2 aside_by = BORDER * sqrt(chance5.x) * vec2(cos(TAU * chance5.y), sin(TAU * chance5.y));
	int part = part_at(place + aside_by);
#ifdef OF_MEADOW
	int right_here = part_at(place);
	if (part == 0 || undergrowth.in_part[part * IN_ONE_PART].which.y > 0.5 || undergrowth.in_part[right_here * IN_ONE_PART].which.y > 0.5) {
		part = right_here;
	}
	if (part == 0) {
		return;
	}
	open *= 1.0 - 0.9 * smoothstep(0.3, 0.75, roof_at(place));
	float from_road = beside_road(ivec2(floor(place / field.more.z)), fract(place / field.more.z));
#else
	// How much wood there is round it, some 15 m each way.
	float over = roof_at(place);
	float wood = 0.2 * over;
	for (int i = 0; i < 8; i++) {
		float turn = TAU * float(i) / 8.0;
		wood += 0.1 * roof_at(place + vec2(cos(turn), sin(turn)) * ((i & 1) == 0 ? 9.0 : 17.0));
	}
	int right_here = part_at(place + 0.1 * aside_by);
	if (max(part, right_here) >= int(undergrowth.about.w)) {
		part = right_here;
	}
	// Nothing grows far from any tree, but in the middle of a large glade.
	if (wood < 0.02 && part < int(undergrowth.about.w)) {
		return;
	}
#endif

	Noises n = noises_at(place);
	vec4 chance2 = random(cell, 301 + 10 * grid.level);
	vec4 chance3 = random(cell, 302 + 10 * grid.level);
	vec4 chance4 = random(cell, 303 + 10 * grid.level);
	// The ground it is on: that of one of the four vertices round it, by chance, as near as each is.
	vec2 on = (place + beside(n, place)) / field.more.z;
	vec4 painted = texelFetch(grounds, texel(ivec2(floor(on)) + ivec2(greaterThan(fract(on), chance4.xy))), 0);
	float bears = undergrowth.on_ground[int(255.0 * (chance4.z < painted.z ? painted.y : painted.x) + 0.5)].x;
	float moist = 2.0 * textureLod(growth, map_at(place), 0.0).z - 1.0;
	vec3 lies_on = triangle_at(place);
	vec2 rises = lies_on.xy;
	float steep = length(rises);
	mat4 fields = fields_of(n);

	// Which of the plants of that grid stands here, if any.
	float left = chance.z;
	Plant kind;
	Here here;
	bool found = false;
#ifdef OF_MEADOW
	for (int i = 0; i < IN_ONE_PART; i++) {
		here = undergrowth.in_part[part * IN_ONE_PART + i];
		if (here.which.x < 0.0) {
			break;
		}
		kind = undergrowth.plants[int(here.which.x)];
#else
	for (int i = 0; i < int(undergrowth.reaches.w); i++) {
		kind = undergrowth.plants[i];
		here = undergrowth.in_part[part * PLANTS + i];
#endif
		if (int(kind.size.w) != grid.level || here.amount.x <= 0.0 || steep > kind.causes.y) {
			continue;
		}
		// In groups of a few metres, or in drifts of tens of metres.
		vec4 mine = vec4(equal(ivec4(int(kind.one.w)), ivec4(0, 1, 2, 3)));
		vec4 sizes = mix(vec4(0.45, 0.72, 0.45, 0.28), vec4(0.2, 0.42, 0.75, 0.48), kind.size.z);
		float there = dot(mine, fields * sizes) + kind.causes.x * moist - here.amount.z;
		float much = mix(here.amount.y, 1.0, smoothstep(-0.2, 0.35, there));
#ifdef OF_MEADOW
		if (kind.how.y > kind.how.x) {
			much *= smoothstep(kind.how.x, kind.how.x + 0.4, from_road) * (1.0 - smoothstep(0.35 * kind.how.y, kind.how.y, from_road));
		}
		much *= max(bears, here.which.z);
#else
		much *= bears * between(over, here.roof.xy, 0.12) * between(wood, here.roof.zw, 0.08);
#endif
		left -= here.amount.x * undergrowth.about.z * grid.pitch * grid.pitch * much * open * (1.0 - smoothstep(0.75 * kind.causes.y, kind.causes.y, steep));
		if (left < 0.0) {
			found = true;
			// Those in the middle of a group are the largest.
			chance2.x = mix(chance2.x, smoothstep(-0.4, 1.2, there), 0.4);
			break;
		}
	}
	if (!found) {
		return;
	}

	int shape = int(kind.causes.w);
	float size = mix(kind.size.x, kind.size.y, pow(chance2.x, 1.3)) * here.amount.w;
	float large = size * undergrowth.shapes[shape].x;
	vec3 root = vec3(place.x, lies_on.z, place.y);
	float away = distance(root, field.eye.xyz);
	float gone = min(large * undergrowth.about.x * undergrowth.shapes[shape].z, far * mix(0.65, 1.0, chance2.y));
	float stays = 1.0 - smoothstep(0.72 * gone, gone, away);
	// Farther away there are fewer, and those are larger, so that a carpet stays one.
	float share = clamp(THINS * large / away, FEWEST, 1.0);
	stays *= clamp((share - chance4.z) / 0.1 + 1.0, 0.0, 1.0) * inversesqrt(share);
#ifndef OF_MEADOW
	float from_road = beside_road(ivec2(floor(place / field.more.z)), fract(place / field.more.z));
#endif
	if (stays < 0.05 || from_road < 0.15 + 0.3 * large) {
		return;
	}
	size *= stays;
	if (away > large * undergrowth.about.y * mix(0.85, 1.15, chance3.w)) {
		shape += 1;
	}

	// It grows up, and a little away from the slope.
	float lean = TAU * chance4.w;
	vec3 up = normalize(vec3(-0.35 * rises.x, 1.0, -0.35 * rises.y) + 0.09 * vec3(cos(lean), 0.0, sin(lean)));
	float turned = TAU * chance3.x;
	vec3 aside = normalize(cross(vec3(cos(turned), 0.0, sin(turned)), up));
	vec3 ahead = cross(up, aside);
	mat3 turn = mat3(ahead * size, up * size * mix(0.88, 1.14, chance2.w), aside * size);
	root += up * -0.03 * size;

	vec3 colour = mix(kind.one.rgb, kind.other.rgb, clamp(chance3.y * 0.6 + 0.2 + 0.25 * n.noise1.x - 0.2 * moist, 0.0, 1.0)) * mix(0.85, 1.15, chance3.z);
	// Where it is damp they are darker, and where it is dry yellower.
	// All of it from numbers that are needed here anyway.
	float soil = clamp(0.4 * n.noise2.y + 0.3 * n.noise1.x - 0.35 * moist, -1.0, 1.0);
	float tone = tone_of(soil, 2.0 * fract(97.0 * chance4.x) - 1.0, fract(89.0 * chance2.z), undergrowth.tones.x);
	Lying it;
	for (int i = 0; i < 3; i++) {
		it.rows[i] = vec4(turn[0][i], turn[1][i], turn[2][i], root[i]);
	}
	it.colour = vec4(colour, 1.0);
	it.custom = vec4(clamp((chance4.x * 2.0 - 1.0 + 0.4 * n.noise2.y) * kind.causes.z, -1.0, 1.0), mix(0.6, 1.0, chance2.z), chance3.w, tone);
	plant(shape, it);
}
#endif

#ifdef OF_WATER
// Metres from a plant up to which the place lies whose kind of shore it goes by.
const float BORDER = 7.0;
// How deep the water is where there is none near.
const float NO_DEPTH = -100.0;
// The grid of the whole stands.
const int STANDS = 3;

// Metres of water at a vertex, or NO_DEPTH.
float depth_of(vec4 found) {
	float code = 255.0 * (found.x + 256.0 * found.y);
	return code < 0.5 ? NO_DEPTH : (code - 1.0) / 4000.0;
}

// The level of the water at a place, or by the nearest of it within some 3 m, as the vertices there have it; how fast it runs, and the number of its
// kind of shore; with .x nothing if there is none.
bool water_near(vec2 place, out float level, out float runs, out int shore) {
	ivec2 corner = ivec2(floor(place / field.more.z));
	vec2 part = fract(place / field.more.z);
	float all = 0.0;
	float nearest = 1e6;
	level = 0.0;
	runs = 0.0;
	shore = 0;
	for (int i = 0; i < 16; i++) {
		ivec2 off = ivec2(i & 3, i >> 2) - 1;
		vec4 found = texelFetch(waters, texel(corner + off), 0);
		float depth = depth_of(found);
		if (depth < 0.0) {
			continue;
		}
		vec2 away = vec2(off) - part;
		float far = dot(away, away);
		// Those round the place, and others only where none of those has any.
		float counts = (far < 2.0 ? 1.0 : 0.001) / (0.02 + far * far);
		level += counts * (texelFetch(land, texel(corner + off), 0).x + depth);
		runs += counts * found.z * 2.55;
		all += counts;
		if (far < nearest) {
			nearest = far;
			shore = int(255.0 * found.w + 0.5);
		}
	}
	level /= max(all, 1e-9);
	runs /= max(all, 1e-9);
	return all > 0.0;
}

float within(float much, vec2 ends, float soft) {
	return smoothstep(ends.x - soft, ends.x + soft, much) * (1.0 - smoothstep(ends.y - soft, ends.y + soft, much));
}

void main() {
	ivec2 cell = grid.first + ivec2(gl_GlobalInvocationID.xy);
	bool stands = grid.level == STANDS;
	vec4 chance = random(cell, 400 + 10 * grid.level);
	vec2 place = (vec2(cell) + chance.xy) * grid.pitch;
	float far = undergrowth.reaches[grid.level];
	float depth = NO_DEPTH;
	float runs = 0.0;
	int shore = 0;
	bool marsh = false;
	float open = 1.0;
	vec3 lies_on;
	vec4 chance5 = random(cell, 404 + 10 * grid.level);
	vec2 aside_by = BORDER * sqrt(chance5.x) * vec2(cos(TAU * chance5.y), sin(TAU * chance5.y));
	if (stands) {
		int side = textureSize(wide_waters, 0).x;
		ivec2 there = ivec2(floor(place / undergrowth.about.w));
		vec4 found = texelFetch(wide_waters, (there + 65536 * side) % side, 0);
		if (found.w < 0.5 || distance(vec3(place.x, found.x, place.y), field.eye.xyz) > far || is_hidden(vec3(place.x, found.x + 1.0, place.y), 4.0)) {
			return;
		}
		lies_on = vec3(0.0, 0.0, found.x);
		depth = found.y;
		runs = found.z;
		shore = int(found.w + 0.5);
		marsh = depth < 0.0;
	} else {
		vec4 around = textureLod(land, map_at(place), 0.0);
		if (distance(vec3(place.x, around.x, place.y), field.eye.xyz) > far || is_hidden(vec3(place.x, around.x + 1.0, place.y), 3.0)) {
			return;
		}
		lies_on = triangle_at(place);
		float level;
		vec4 here_ = texelFetch(waters, texel(ivec2(floor(place / field.more.z + 0.5))), 0);
		marsh = here_.w > 0.0 && depth_of(here_) < 0.0;
		if (water_near(place, level, runs, shore)) {
			depth = level - lies_on.z;
		} else if (!marsh) {
			return;
		}
		// The kind of shore some metres away by chance: so they go over into each other.
		int beside_ = int(255.0 * texelFetch(waters, texel(ivec2(floor((place + aside_by) / field.more.z + 0.5))), 0).w + 0.5);
		shore = beside_ > 0 ? beside_ : shore > 0 ? shore : int(255.0 * here_.w + 0.5);
		open = smoothstep(0.55, 0.95, textureLod(gathers, map_at(place), 0.0).z) * smoothstep(0.5, 0.95, left_in_town(place));
	}
	if (shore == 0 || open <= 0.0) {
		return;
	}

	Noises n = noises_at(place);
	vec4 chance2 = random(cell, 401 + 10 * grid.level);
	vec4 chance3 = random(cell, 402 + 10 * grid.level);
	vec4 chance4 = random(cell, 403 + 10 * grid.level);
	float moist = 0.5;
	float on_land = 1.0;
	if (!stands) {
		moist = 2.0 * textureLod(growth, map_at(place), 0.0).z - 1.0;
		vec2 on = (place + beside(n, place)) / field.more.z;
		vec4 painted = texelFetch(grounds, texel(ivec2(floor(on)) + ivec2(greaterThan(fract(on), chance4.xy))), 0);
		on_land = undergrowth.on_ground[int(255.0 * (chance4.z < painted.z ? painted.y : painted.x) + 0.5)].x;
	}
	float steep = length(lies_on.xy);
	mat4 fields = fields_of(n);

	// Which of the plants of that grid stands here, if any.
	float left = chance.z;
	Plant kind;
	Here here;
	bool found = false;
	for (int i = 0; i < PLANTS; i++) {
		kind = undergrowth.plants[i];
		here = undergrowth.on_shore[shore * PLANTS + i];
		if ((stands ? kind.other.w < 0.0 : int(kind.size.w) != grid.level) || here.amount.x <= 0.0 || steep > kind.causes.y) {
			continue;
		}
		// In groups of a few metres, or in belts of tens of metres with gaps between them.
		vec4 mine = vec4(equal(ivec4(int(kind.one.w)), ivec4(0, 1, 2, 3)));
		vec4 sizes = mix(vec4(0.45, 0.72, 0.45, 0.28), vec4(0.2, 0.42, 0.75, 0.48), kind.size.z);
		float noise = dot(mine, fields * sizes);
		float there = noise - here.amount.z;
		float much = mix(here.amount.y, 1.0, smoothstep(-0.2 * kind.how.z, 0.35 * kind.how.z, there)) * within(depth, here.deep.xy, 0.12);
		much *= depth > 0.0 ? 1.0 - smoothstep(0.75 * kind.causes.x, kind.causes.x, runs) : on_land;
		if (marsh && depth < here.deep.x + 0.12) {
			// On wet land without any water over it, in the damp hollows.
			float hollow = noise + 0.9 * (moist - 0.5) - here.deep.w;
			much = max(much, here.deep.z * smoothstep(-0.2 * kind.how.z, 0.35 * kind.how.z, hollow) * on_land);
			there = max(there, hollow);
		}
		float each = stands ? 1.0 : here.amount.x * undergrowth.about.z * grid.pitch * grid.pitch;
		left -= each * much * open * (1.0 - smoothstep(0.75 * kind.causes.y, kind.causes.y, steep));
		if (left < 0.0) {
			found = true;
			// Those in the middle of a group are the largest.
			chance2.x = mix(chance2.x, smoothstep(-0.3, 0.8, there), 0.55);
			break;
		}
	}
	if (!found) {
		return;
	}

	int shape = int(stands ? kind.other.w : kind.causes.w);
	bool floats = kind.how.x > 0.5;
	float size = mix(kind.size.x, kind.size.y, pow(chance2.x, 1.3)) * here.amount.w;
	float large = size * undergrowth.shapes[shape].x;
	vec3 root = vec3(place.x, floats ? lies_on.z + depth : lies_on.z, place.y);
	float away = distance(root, field.eye.xyz);
	float gone = min(large * undergrowth.about.x, far * mix(0.75, 1.0, chance2.y));
	float stays = 1.0 - smoothstep(0.72 * gone, gone, away);
	if (stands) {
		// They come up where the single ones go.
		float over = undergrowth.reaches[0] * mix(0.62, 0.86, chance2.y);
		stays *= smoothstep(over, over * 1.18, away);
	} else {
		// Farther away there are fewer, and those are larger, so that a belt stays closed.
		float share = clamp(THINS * large / away, FEWEST, 1.0);
		stays *= clamp((share - chance4.z) / 0.1 + 1.0, 0.0, 1.0) * inversesqrt(share);
		if (beside_road(ivec2(floor(place / field.more.z)), fract(place / field.more.z)) < 0.15 + 0.3 * large) {
			return;
		}
	}
	if (stays < 0.05) {
		return;
	}
	if (!stands && away > large * undergrowth.about.y * mix(0.85, 1.15, chance3.w)) {
		shape += 1;
	}
	// In deeper water it is higher, but no leaf of a lily is thicker.
	float taller = 1.0 + kind.how.y * max(depth, 0.0) / max(undergrowth.shapes[shape].z * size, 0.1);
	size *= stays;

	float lean = TAU * chance4.w;
	vec3 up = floats ? vec3(0.0, 1.0, 0.0) : normalize(vec3(0.0, 1.0, 0.0) + 0.06 * vec3(cos(lean), 0.0, sin(lean)));
	float turned = TAU * chance3.x;
	vec3 aside = normalize(cross(vec3(cos(turned), 0.0, sin(turned)), up));
	vec3 ahead = cross(up, aside);
	mat3 turn = mat3(ahead * size, up * size * taller * (floats ? 1.0 : mix(0.88, 1.14, chance2.w)), aside * size);
	root += floats ? vec3(0.0) : up * -0.04 * size;

	vec3 colour = mix(kind.one.rgb, kind.other.rgb, clamp(chance3.y * 0.5 + 0.25 + 0.25 * n.noise1.x + 0.2 * n.noise3.y, 0.0, 1.0)) * mix(0.87, 1.13, chance3.z);
	Lying it;
	for (int i = 0; i < 3; i++) {
		it.rows[i] = vec4(turn[0][i], turn[1][i], turn[2][i], root[i]);
	}
	it.colour = vec4(colour, 1.0);
	it.custom = vec4(clamp((chance4.x * 2.0 - 1.0 + 0.4 * n.noise2.y) * kind.causes.z, -1.0, 1.0), mix(0.6, 1.0, chance2.z), chance3.w, max(depth, 0.0));
	plant(shape, it);
}
#endif
