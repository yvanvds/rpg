#[versions]

trees = "#define TREES";
fallen = "#define FALLEN";

#[compute]
#version 450

#VERSION_DEFINES

// Which trees of the forests are drawn, and how (#408; docs/design/world-building.md, "The trees"): for
// scripts/world/tree_field.gd, each frame.
//
// All trees of the world are in one buffer, kind by kind, and every invocation is one of them. It writes the tree in the list
// of the level of detail that it has at its distance, or, farther away, in that of the pictures of trees
// (tree_far.gdshader), which all kinds share. Where one goes over into the next, a tree is in both for a while: the
// next is all there before the one before it goes. What the camera does not see is left out, but for its shadow.
//
// The version FALLEN is for the dead wood and the boulders between them (#400; scripts/world/fallen_field.gd), which lie any way round, and which
// have no pictures: from some distance on, by its size, one is gone.
layout(local_size_x = 64) in;

// As TreeField._numbers() fills it.
layout(set = 0, binding = 0, std140) uniform Field {
	vec4 planes[4];
	vec4 eye;
	// The way to the sun, and how far from the camera the last shadows are.
	vec4 sun;
	// How far each level of detail goes, for a tree of 22 m or higher; and how far the shadow of the last does, before a picture throws it.
	vec4 ends;
	// From where on there are fewer trees; the fewest, as a share of them.
	vec4 thin;
	// The ground as Terrain3D draws it (scenes/world/ground.gdshader): x and z of the middle of its mesh, how many vertices each level has to a side, and
	// how many metres those of the finest are apart; 0 without a ground.
	vec4 ground;
} field;

// Twelve numbers for each: x, y, z, turn; how wide and how high it is, how light its bark is, a chance; the colour of its leaves.
layout(set = 0, binding = 1, std430) restrict readonly buffer Trees {
	vec4 trees[];
};

// The heights of the ground, a layer for each region, and in which layer that is, from 1 on.
layout(set = 0, binding = 2) uniform sampler2DArray heights;
layout(set = 0, binding = 3, std430) restrict readonly buffer Regions {
	int regions[];
};

layout(push_constant, std430) uniform Kind {
	uint first;
	uint count;
	// Metres: how high it is, and how far it reaches from the middle of its height.
	float high;
	float reach;
#ifdef FALLEN
	// The share of them that is there.
	float share;
	uint surfaces;
	uint room;
	// More than 0 for the rocks (scripts/world/rock_field.gd): so many times farther than a tree of 22 m goes the largest to its next level. Of a rock
	// the last number is how much snow or sand it carries and how the ground slopes along x and z, in 8 bits each, and the one before it, where that is its moss, has
	// how many centimetres it is in the ground before the point.
	float large;
	// Its middle, against its size; and metres from the camera from which on it is gone, for one of size 1.
	vec3 middle;
	float gone;
#else
	// Its layer in the pictures; and how many of its surfaces each level has, four bits for each.
	uint number;
	uint surfaces;
	// How many the lists have room for: those of a level of detail in 16 bits each, the shadows, all pictures, and theirs.
	uint room;
	uint room_far;
	// Metres from the camera from which on it is gone, or 0 for one that is always there; and nothing.
	float gone;
	float none_0;
	float none_1;
	float none_2;
#endif
} kind;

struct Tree {
	vec4 rows[3];
	vec4 colour;
	vec4 custom;
};
#define LIST(N, D, M) layout(set = 1, binding = D, std430) restrict buffer Draws##N { uint draws##N[]; }; \
		layout(set = 1, binding = M, std430) restrict writeonly buffer Trees##N { Tree trees##N[]; };
#ifdef FALLEN
LIST(0, 0, 4)
LIST(1, 1, 5)
LIST(2, 2, 6)
LIST(3, 3, 7)
#else
LIST(0, 0, 6)
LIST(1, 1, 7)
LIST(2, 2, 8)
LIST(3, 3, 9)
LIST(4, 4, 10)
LIST(5, 5, 11)
#endif

// Of what one draws with, five numbers for each surface, the second says how many there are. Past the room there is, a list takes
// its count back.
#define PUT(N, ROOM, SURFACES, TREE) { \
	uint at = atomicAdd(draws##N[1], 1u); \
	if (at < ROOM) { \
		trees##N[at] = TREE; \
		for (uint s = 1u; s < SURFACES; s++) { atomicAdd(draws##N[5u * s + 1u], 1u); } \
	} else { \
		atomicAdd(draws##N[1], 0xffffffffu); \
	} \
}

// How much of its distance a tree takes to go over.
const float OVER = 0.07;
// The height from which on a tree has its levels as far as they go, and what the smallest has of that.
const float HIGH = 22.0;
const float LEAST = 0.42;
// And the height, in metres, from which on it has them farther still: one stands right below a giant (#412) while its crown is that far away. TreeField.TALL is the same.
const float TALL = 36.0;

bool is_hidden(vec3 middle, float margin) {
	for (int i = 0; i < 4; i++) {
		if (dot(field.planes[i].xyz, middle) - field.planes[i].w > margin) {
			return true;
		}
	}
	return false;
}

// Whether neither the tree nor its shadow, which reaches [far] metres, can be seen.
bool is_shadow_hidden(vec3 middle, float margin, float far) {
	vec3 other = middle - field.sun.xyz * far;
	for (int i = 0; i < 4; i++) {
		float one = dot(field.planes[i].xyz, middle) - field.planes[i].w;
		if (min(one, dot(field.planes[i].xyz, other) - field.planes[i].w) > margin) {
			return true;
		}
	}
	return false;
}

// -- The ground as it is drawn --------------------------------------------------

// The regions of the ground along each side of its map.
const int REGIONS = 32;
// A ridge is drawn up to so many metres lower or higher than it is.
const float MOST_OFF = 40.0;

// The height of a vertex of the ground, and whether there is one.
float height_at(ivec2 vertex, inout bool there) {
	int size = textureSize(heights, 0).x;
	ivec2 region = ivec2(floor(vec2(vertex) / float(size)));
	ivec2 at = region + REGIONS / 2;
	int layer = all(greaterThanEqual(at, ivec2(0))) && all(lessThan(at, ivec2(REGIONS))) ? regions[at.y * REGIONS + at.x] - 1 : -1;
	there = there && layer >= 0;
	return layer < 0 ? 0.0 : texelFetch(heights, ivec3(vertex - region * size, layer), 0).r;
}

// How much higher than it is the ground is drawn at [place] (x, z), less than 0 where it is drawn lower (#472). Farther away its mesh is coarser: a vertex every
// 32 m at 2 km. So a ridge between two of them lies up to 13 m lower there, and up to 28 m at 3 km, and what stands on it has to go down with it.
//
// It is worked out as the mesh is (void vertex() of ground.gdshader): each level goes over into the next as every second vertex moves on to its neighbour.
float raised_at(vec2 place) {
	float side = field.ground.z;
	vec2 off = abs(place - field.ground.xy);
	float away = max(off.x, off.y) / max(field.ground.w, 0.001);
	if (field.ground.w <= 0.0 || away <= side + 4.0) {
		return 0.0;
	}
	vec2 at = place / field.ground.w;
	bool there = true;
	ivec2 vertex = ivec2(floor(at));
	vec2 part = at - vec2(vertex);
	float is_at = mix(mix(height_at(vertex, there), height_at(vertex + ivec2(1, 0), there), part.x),
			mix(height_at(vertex + ivec2(0, 1), there), height_at(vertex + ivec2(1), there), part.x), part.y);
	// The finest level is close enough to the ground; it goes over into the second one.
	float finest = smoothstep(0.0, 1.0, (away - side - 4.0) / (side - 4.0));
	float level = max(ceil(log2(away / (2.0 * side))), 1.0);
	int every = 1 << int(level);
	float over = smoothstep(0.0, 1.0, (away / float(every) - side - 4.0) / (side - 4.0));
	// In a cell of the next level, from that corner of it whose vertices stay, to the one to which the vertices between them move.
	vec2 fine = at / float(every);
	ivec2 cell = ivec2(floor(fine / 2.0));
	ivec2 turned = cell & 1;
	ivec2 stays = 2 * (cell + turned);
	ivec2 way = 1 - 2 * turned;
	vec2 along = (fine - vec2(stays)) * vec2(way);
	float between = 1.0 + over;
	ivec2 first = ivec2(greaterThanEqual(along, vec2(between)));
	vec2 share = mix(along / between, (along - between) / max(1.0 - over, 0.001), vec2(first));
	float corners[4];
	for (int i = 0; i < 4; i++) {
		ivec2 from = first + ivec2(i & 1, i >> 1);
		ivec2 to = 2 * min(from, ivec2(1));
		corners[i] = mix(height_at((stays + way * from) * every, there), height_at((stays + way * to) * every, there), over);
	}
	// Its two triangles meet along the line from the first corner to the last, and in the cells beside it along the other one.
	float drawn = ((first.x ^ first.y) == 0)
			? (share.x > share.y ? corners[0] + share.x * (corners[1] - corners[0]) + share.y * (corners[3] - corners[1])
					: corners[0] + share.y * (corners[2] - corners[0]) + share.x * (corners[3] - corners[2]))
			: (share.x + share.y < 1.0 ? corners[0] + share.x * (corners[1] - corners[0]) + share.y * (corners[2] - corners[0])
					: corners[3] + (1.0 - share.x) * (corners[2] - corners[3]) + (1.0 - share.y) * (corners[1] - corners[3]));
	return there ? finest * (drawn - is_at) : 0.0;
}

// How much there is of a level that goes from [begin] to [end], this far away.
float shown(float away, float begin, float end) {
	float comes = begin <= 0.0 ? 1.0 : clamp((away - begin * (1.0 - OVER)) / (begin * OVER), 0.0, 1.0);
	float goes = clamp((end * (1.0 + OVER) - away) / (end * OVER), 0.0, 1.0);
	return min(comes, goes);
}

#ifdef FALLEN
// Of each: x, y, z, its size; how it is turned, a quaternion; how high it is against its size, how light, how mossy and how damp.
void main() {
	if (gl_GlobalInvocationID.x >= kind.count) {
		return;
	}
	uint i = 3u * (kind.first + gl_GlobalInvocationID.x);
	vec4 lies = trees[i];
	vec4 q = trees[i + 1u];
	vec4 looks = trees[i + 2u];
	float chance = fract(sin(dot(lies.xz, vec2(12.9898, 78.233))) * 43758.5453);
	// None with a share of 0: those that draw themselves.
	if (chance >= kind.share) {
		return;
	}
	mat3 turned = mat3(
			1.0 - 2.0 * (q.y * q.y + q.z * q.z), 2.0 * (q.x * q.y + q.w * q.z), 2.0 * (q.x * q.z - q.w * q.y),
			2.0 * (q.x * q.y - q.w * q.z), 1.0 - 2.0 * (q.x * q.x + q.z * q.z), 2.0 * (q.y * q.z + q.w * q.x),
			2.0 * (q.x * q.z + q.w * q.y), 2.0 * (q.y * q.z - q.w * q.x), 1.0 - 2.0 * (q.x * q.x + q.y * q.y));
	float gone = kind.gone * lies.w * mix(0.8, 1.0, chance);
	vec3 middle = lies.xyz + turned * (kind.middle * lies.w);
	if (!is_hidden(middle, kind.reach * lies.w + MOST_OFF)) {
		float raised = raised_at(lies.xz);
		lies.y += raised;
		middle.y += raised;
	}
	float away = distance(middle, field.eye.xyz);
	float stays = 1.0 - smoothstep(0.8 * gone, gone, away);
	if (stays <= 0.05) {
		return;
	}
	float reach = kind.reach * lies.w;
	float as_large = away / clamp(2.0 * reach / HIGH * max(kind.large, 1.0), LEAST, max(1.5 * kind.large, 1.0));
	mat3 sized = mat3(turned[0] * lies.w, turned[1] * (lies.w * looks.x), turned[2] * lies.w);
	// What gets thinner stays as long as it is.
	sized = mat3(sized[0] * mix(1.0, stays, 0.3), sized[1] * stays, sized[2] * stays);

	Tree piece;
	for (int row = 0; row < 3; row++) {
		piece.rows[row] = vec4(sized[0][row], sized[1][row], sized[2][row], lies[row]);
	}
	piece.colour = vec4(1.0);
	piece.custom = vec4(looks.yzw, chance);
	if (kind.large > 0.0) {
		vec4 packed = unpackUnorm4x8(floatBitsToUint(looks.w));
		piece.custom.z = packed.x;
		piece.custom.y = fract(looks.z);
		// Without an alpha: this is no colour (fallen.gdshader, whose mossy boulders lie among the rocks too).
		piece.colour = vec4(packed.yz, 0.01 * floor(looks.z), 0.0);
	}
	uint room = kind.room & 0xffffu;
	if (!is_hidden(middle, reach)) {
		if (as_large < field.ends.x * (1.0 + OVER)) { PUT(0, room, (kind.surfaces & 15u), piece) }
		if (as_large > field.ends.x && as_large < field.ends.y * (1.0 + OVER)) { PUT(1, room, (kind.surfaces >> 4 & 15u), piece) }
		if (as_large > field.ends.y) { PUT(2, room, (kind.surfaces >> 8 & 15u), piece) }
	}
	if (away < field.sun.w && field.sun.y > 0.0 && !is_shadow_hidden(middle, reach, min(2.0 * reach / max(field.sun.y, 0.08), 60.0))) {
		PUT(3, (kind.room >> 16), (kind.surfaces >> 4 & 15u), piece)
	}
}
#else
void main() {
	if (gl_GlobalInvocationID.x >= kind.count) {
		return;
	}
	uint i = 3u * (kind.first + gl_GlobalInvocationID.x);
	vec4 stands = trees[i];
	vec4 looks = trees[i + 1u];
	vec4 leaves = trees[i + 2u];
	if (kind.gone > 0.0) {
		// What is small shrinks away before it is a speck, each at a distance of its own.
		float gone = kind.gone * mix(0.7, 1.0, looks.w);
		float stays = 1.0 - smoothstep(0.75 * gone, gone, distance(stands.xyz, field.eye.xyz));
		if (stays <= 0.05) {
			return;
		}
		looks.xy *= stays;
	}
	float high = kind.high * looks.y;
	float reach = kind.reach * max(looks.x, looks.y);
	vec3 middle = stands.xyz + vec3(0.0, 0.5 * high, 0.0);
	if (!is_hidden(middle, reach + MOST_OFF)) {
		float raised = raised_at(stands.xz);
		stands.y += raised;
		middle.y += raised;
	}
	float away = distance(middle, field.eye.xyz);
	// As far away as a tall tree would have to be to look as large.
	float size = clamp(high / HIGH, LEAST, 1.0) * max(high / TALL, 1.0);
	float as_tall = away / size;
	bool seen = !is_hidden(middle, reach);
	float c = cos(stands.w);
	float s = sin(stands.w);

	Tree tree;
	tree.rows[0] = vec4(c * looks.x, 0.0, s * looks.x, stands.x);
	tree.rows[1] = vec4(0.0, looks.y, 0.0, stands.y);
	tree.rows[2] = vec4(-s * looks.x, 0.0, c * looks.x, stands.z);
	tree.colour = vec4(1.0);
	tree.custom = vec4(looks.z, leaves.rgb);
	vec4 ends = field.ends;
	if (seen && as_tall < ends.z * (1.0 + OVER)) {
		uint room = kind.room & 0xffffu;
		tree.colour.a = shown(as_tall, 0.0, ends.x);
		if (tree.colour.a > 0.0) { PUT(0, room, (kind.surfaces & 15u), tree) }
		tree.colour.a = shown(as_tall, ends.x, ends.y);
		if (tree.colour.a > 0.0) { PUT(1, room, (kind.surfaces >> 4 & 15u), tree) }
		tree.colour.a = shown(as_tall, ends.y, ends.z);
		if (tree.colour.a > 0.0) { PUT(2, room, (kind.surfaces >> 8 & 15u), tree) }
	}
	bool throws = away < field.sun.w && field.sun.y > 0.0 && !is_shadow_hidden(middle, reach, min(high / max(field.sun.y, 0.08), 160.0));
	if (throws && as_tall < ends.w * (1.0 + OVER)) {
		tree.colour.a = shown(as_tall, 0.0, ends.w);
		PUT(3, (kind.room >> 16), (kind.surfaces >> 8 & 15u), tree)
	}

	// The pictures: a place and a size, and which picture, how it is turned and how much of it there is.
	Tree far;
	far.rows[0] = vec4(looks.x, 0.0, 0.0, stands.x);
	far.rows[1] = vec4(0.0, looks.y, 0.0, stands.y);
	far.rows[2] = vec4(0.0, 0.0, looks.x, stands.z);
	far.custom = tree.custom;
	if (seen && as_tall > ends.z * (1.0 - OVER)) {
		// Farther away there are fewer, and those are wider. But each giant is one that one knows, and there are few of them: they all stay, as wide as they are (#472).
		float share = high > TALL ? 1.0 : clamp(field.thin.x / max(away, 1.0), field.thin.y, 1.0);
		float grown = clamp((share - looks.w) / 0.06 + 1.0, 0.0, 1.0);
		if (grown > 0.0) {
			float wider = inversesqrt(mix(1.0, share, 0.8));
			far.rows[0].x *= wider;
			far.rows[2].z *= wider;
			far.rows[1].y *= grown;
			far.colour = vec4(float(kind.number), stands.w, shown(as_tall, ends.z, 1e9), 0.0);
			PUT(4, kind.room_far, 1u, far)
		}
	}
	if (throws && as_tall > ends.w * (1.0 - OVER)) {
		far.rows[0] = vec4(looks.x, 0.0, 0.0, stands.x);
		far.rows[1] = vec4(0.0, looks.y, 0.0, stands.y);
		far.rows[2] = vec4(0.0, 0.0, looks.x, stands.z);
		far.colour = vec4(float(kind.number), stands.w, shown(as_tall, ends.w, 1e9), 0.0);
		PUT(5, min(kind.room_far, 8192u), 1u, far)
	}
}
#endif
