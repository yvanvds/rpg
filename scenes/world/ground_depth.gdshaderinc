// How high the ground is at a place, from Terrain3D's height maps, for the shaders of the
// water (#292): sea.gdshader and water.gdshader. BuiltWater.add_sea() (tools/worldgen/)
// sets the uniforms. Without them there is no ground: all is deep.
//
// The reading of the maps is that of Terrain3D 1.1.0: Copyright (c) 2023-2026 Cory
// Petkovsek, Roope Palmroos, and Contributors, MIT (addons/terrain_3d/LICENSE.txt).

group_uniforms ground;
uniform highp sampler2DArray ground_heights : repeat_disable, filter_nearest;
// For each place of a region, in a square of GROUND_MAP by GROUND_MAP: its layer in those
// maps plus 1, or 0 where there is none.
uniform int ground_regions[1024];
// Vertices along a region, and the metres between them.
uniform int ground_region_size = 256;
uniform float ground_spacing = 1.0;
group_uniforms;

const int GROUND_MAP = 32;
// Where there is no region the sea is deep (build_regions.py leaves those out).
const float NO_GROUND = -100.0;

float ground_vertex(ivec2 vertex) {
	ivec2 region = ivec2(floor(vec2(vertex) / float(ground_region_size)));
	ivec2 cell = region + GROUND_MAP / 2;
	if (min(cell.x, cell.y) < 0 || max(cell.x, cell.y) >= GROUND_MAP) {
		return NO_GROUND;
	}
	int layer = ground_regions[cell.y * GROUND_MAP + cell.x] - 1;
	if (layer < 0) {
		return NO_GROUND;
	}
	float height = texelFetch(ground_heights, ivec3(vertex - region * ground_region_size, layer), 0).r;
	return isnan(height) ? NO_GROUND : height;
}

// The height of the ground at [at] (x, z), in metres.
float ground_at(vec2 at) {
	at /= ground_spacing;
	ivec2 vertex = ivec2(floor(at));
	vec2 part = fract(at);
	return mix(mix(ground_vertex(vertex), ground_vertex(vertex + ivec2(1, 0)), part.x),
			mix(ground_vertex(vertex + ivec2(0, 1)), ground_vertex(vertex + ivec2(1, 1)), part.x), part.y);
}
