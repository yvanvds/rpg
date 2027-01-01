// The ground of the continent (#277, #282, #305; docs/design/world-building.md, "How a ground
// is mixed"), in place of Terrain3D's own shader.
//
// It knows no ground by name. Each number that is painted belongs to a family, and a family
// is a list of layers of textures, one over the other. How much of the ground each layer
// covers, in patches of which sizes and on which slopes, its colours and all the rest are
// settings: data/world/ground_mix.json, which scripts/world/ground_mix.gd puts in the
// arrays below.
//
// The vertex part, and the reading of the maps, is that of Terrain3D 1.1.0:
// Copyright (c) 2023-2026 Cory Petkovsek, Roope Palmroos, and Contributors, MIT
// (addons/terrain_3d/LICENSE.txt), without its background, displacement and debug views.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx, skip_vertex_transform;

#define MAX_REGIONS 1024
#define COLOR_MAP vec4(1.0, 1.0, 1.0, 0.5)

// Terrain3D sets these.
group_uniforms private;
uniform vec3 _target_pos = vec3(0.f);
uniform float _mesh_size = 48.f;
uniform uint _background_mode = 1u;
uniform uint _mouse_layer = 0x80000000u;
uniform float _vertex_spacing = 1.0;
uniform float _vertex_density = 1.0;
uniform float _subdiv = 1.0;
uniform float _region_size = 1024.0;
uniform float _region_texel_size = 0.0009765625;
uniform int _region_map_size = 32;
uniform int _region_map[1024];
uniform vec2 _region_locations[MAX_REGIONS];
uniform float _texture_uv_scale_array[32];
uniform highp sampler2DArray _height_maps : repeat_disable;
uniform highp sampler2DArray _control_maps : repeat_disable;
uniform highp sampler2DArray _color_maps : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform highp sampler2DArray _texture_array_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform highp sampler2DArray _texture_array_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
group_uniforms;

#include "res://scenes/world/ground_variation.gdshaderinc"
#include "res://scenes/world/ground_tracks.gdshaderinc"
#include "res://scenes/world/ground_loose.gdshaderinc"
#include "res://scenes/shaders/cloud_cover.gdshaderinc"
#include "res://scenes/shaders/rain.gdshaderinc"
#include "res://scenes/shaders/canopy.gdshaderinc"
#include "res://scenes/shaders/dust.gdshaderinc"
uniform float sea_level = 0.0;
// What the colour of rock is multiplied with in each region (#417), half of it, so that the ground is of the rock that lies on it; and where that map begins (x, z), and
// 1 / metres across along x and z: 0 without one. RockField sets both.
global uniform sampler2D rock_tones : repeat_disable, filter_linear;
global uniform vec4 rock_tones_lie;
// The crops of the fields from afar (#503), where the ground takes their place. Of each place, times how much of it they take up: the light of their colour, with that share in w; and how high they
// stand, against CROP_HIGHEST, and how far they bend. Then where those maps begin (x, z), 1 / metres across them, 0 without any, and how many metres away the last crops stand that are
// there themselves; and how many metres the wind went, how far its gusts bend the grass, how hard it blows on between them, and its way as an angle. CropField sets them.
global uniform sampler2D crop_tones : repeat_disable, filter_linear_mipmap_anisotropic;
global uniform sampler2D crop_heights : repeat_disable, filter_linear_mipmap;
global uniform vec4 crop_lies;
global uniform vec4 crop_wind;

// From scripts/world/ground_mix.gd, where the sizes of these arrays are too.
group_uniforms mix;
const int MAX_PAINTED = 32;
const int MAX_FAMILIES = 25;
const int MAX_LAYERS = 128;
const int MAX_LAYERS_EACH = 12;
// Of each number that is painted: its family, how bare it is, how much of its colour from afar
// it takes on, and more than 0 where grass covers it; and that colour. In its w: more than 0 for what
// lies only in the water of a river or a lake (tools/worldgen/beds.py).
uniform vec4 painted_as[MAX_PAINTED];
uniform vec4 painted_afar[MAX_PAINTED];
// Its colour from afar where the land is dry. Of a road, half of its width in w, more than 0, and before that where it is
// worn: how far from its middle, as a part of that half, how wide, and how many metres deep.
uniform vec4 painted_dry[MAX_PAINTED];
// What lies loose on it: how much of it glints, and how much the wind takes along.
uniform vec4 painted_loose[MAX_PAINTED];
// Of each family: its first layer, how many it has, how much its colours lie in bands (as
// in rock) and how many metres thick those are.
uniform vec4 family_layers[MAX_FAMILIES];
// The colours into which it goes over on both sides of its own. In w: how wet it gets by
// the sea, and how dark where it is damp.
uniform vec4 family_cool[MAX_FAMILIES];
uniform vec4 family_warm[MAX_FAMILIES];
// How much lighter and darker it gets in patches of each of the four sizes (NOISE_SIZE), and
// in x of the other of the finest (FINEST). In y of that: how far its colour goes by the rock of the region.
uniform vec4 family_tone[MAX_FAMILIES];
uniform vec4 family_finest[MAX_FAMILIES];
// Of each layer: the number of its texture, how often that repeats in a metre against its
// real width, the size of the hexagons it is laid in and how far those are turned.
uniform vec4 layer_texture[MAX_LAYERS];
// Above which noise it lies there, how soft its edge is, how much of its relief counts, and
// what it is: 1 when it is laid on from all sides, plus 2 when it only shades what is below.
uniform vec4 layer_cover[MAX_LAYERS];
// How much of each of the four sizes is in its patches, and in x of the other of the finest. In y of that: how far it keeps its own colour where the rest goes by the rock of the region.
uniform vec4 layer_sizes[MAX_LAYERS];
uniform vec4 layer_finest[MAX_LAYERS];
// The slopes on which it lies: the cosines where it ends and where it is all there. Then
// how much more of it there is on bare ground, and where the sea wets it.
uniform vec4 layer_place[MAX_LAYERS];
// How much more of it there is where the land is damp, where loose soil and leaves gathered, and
// where stones lie (tools/worldgen/causes.py). In w: how much of a footprint it takes.
uniform vec4 layer_land[MAX_LAYERS];
// Its line above the sea: how high, how wide and how strong; and how strong its bumps are.
uniform vec4 layer_line[MAX_LAYERS];
// Its colour, times that of its texture. In w: from how many metres away it shows.
uniform vec4 layer_tint[MAX_LAYERS];
group_uniforms;

group_uniforms look;
uniform vec3 wet = vec3(0.52, 0.48, 0.45);
// From where to where the ground takes on its colour from afar, in metres.
uniform vec2 afar = vec2(18.0, 130.0);
// The same for the grounds that grass covers (GrassField): nearer, for it ends sooner. In z how
// much of that colour shines through between its blades, from the very start; less where it is dry, for
// there it stands thin.
uniform vec3 afar_with_grass = vec3(18.0, 130.0, 0.0);
group_uniforms;

// How far it is from patch to patch in each of the noises that mix the layers, in metres. A
// patch is about half as wide.
const vec4 NOISE_SIZE = vec4(0.5, 1.6, 6.5, 22.0);
const float FINEST = 0.3;
// How sharp the edge of a bed is, across the water as across_at() has it.
const float BED_EDGE = 3.2;
// The same of a road, and where there is none near, as across_at() has it.
const float ROAD_EDGE = 3.4;
const float NO_ROAD = 4.0;

// How much of the light it mirrors straight on, as the engine's SPECULAR has it.
const float SHINE = 0.3;
// How bright a glint is, as a share of the sun's light.
const float GLINT = 0.4;
// As Farmland.HIGHEST.
const float CROP_HIGHEST = 2.0;
// What the colour of a crop is times as it goes from unripe to ripe, less 1: that of wheat, as data/world/farmland.json has it.
const vec3 CROP_RIPENS = vec3(-0.23, -0.49, -1.08);

varying vec3 v_vertex;
// How much of a glint there is, for light().
varying float v_glint;
// How much more or less of the sun the clouds leave here than where the camera is.
varying float v_sun_here;
// How much of the sky's light comes to it through the crowns of a forest.
varying float v_sky_open;
// How much of it is a crop, and how far that bends in the wind.
varying float v_crop;
varying float v_bends;

// -- Terrain3D's maps and mesh ---------------------------------------------------

// Takes in world space XZ (UV) coordinates
// Returns ivec3 with:
// XY: (0 to _region_size - 1) coordinates within a region
// Z: layer index used for texturearrays, -1 if not in a region
ivec3 get_index_coord(const vec2 uv) {
	vec2 r_uv = round(uv);
	ivec2 pos = ivec2(floor(r_uv * _region_texel_size)) + (_region_map_size / 2);
	int bounds = int(uint(pos.x | pos.y) < uint(_region_map_size));
	int map_val = _region_map[pos.y * _region_map_size + pos.x];
	int raw_index = map_val - 1;
	// Real regions limited by max_regions
	int is_region = bounds * int(raw_index >= 0) * int(raw_index < MAX_REGIONS);
	// Editor dummies are negative; keep them != -1 so the shader still sees a region
	int is_dummy = bounds * int(map_val < 0);
	int layer_index = is_region * raw_index
	               + is_dummy * (map_val - 1)
	               - (1 - is_region - is_dummy);
	return ivec3(ivec2(mod(r_uv, _region_size)), layer_index);
}

// Takes in world space XZ (UV) and returns if the coordinate should be part of the NONE background.
bool is_none_bg(const vec2 uv) {
	ivec4 regions = ivec4(
		get_index_coord(uv - vec2(0.5, 0.0)).z,
		get_index_coord(uv - vec2(0.0, 0.5)).z,
		get_index_coord(uv + vec2(1.0, 0.0)).z,
		get_index_coord(uv + vec2(0.0, 1.0)).z);
	return any(equal(regions, ivec4(-1)));
}

float interpolated_height(vec2 pos) {
	const vec2 offsets = vec2(0, 1);
	vec2 index_id = floor(pos);
	ivec3 index[4];
	index[0] = get_index_coord(index_id + offsets.xy);
	index[1] = get_index_coord(index_id + offsets.yy);
	index[2] = get_index_coord(index_id + offsets.yx);
	index[3] = get_index_coord(index_id + offsets.xx);
	float h0 = texelFetch(_height_maps, index[0], 0).r;
	float h1 = texelFetch(_height_maps, index[1], 0).r;
	float h2 = texelFetch(_height_maps, index[2], 0).r;
	float h3 = texelFetch(_height_maps, index[3], 0).r;
	vec2 f = fract(pos);
	vec2 i = 1.0 - f;
	vec4 w = vec4(i.x * f.y, f.x * f.y, f.x * i.y, i.x * i.y);
	float h = h0 * w[0] + h1 * w[1] + h2 * w[2] + h3 * w[3];
	return h;
}

// How high its vertices are is worked out once more in raised_at() of trees.glsl, for what stands on it far away (#472): change both.
void vertex() {
	v_vertex = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	// Geomorph vertex across clipmap LODs, set end and start for linear height interpolate
	float scale = MODEL_MATRIX[0][0];
	float inv_scale = 1.0 / scale;
	float max_xz = max(abs(v_vertex.x - _target_pos.x), abs(v_vertex.z - _target_pos.z));
	float vertex_lerp = smoothstep(0.0, 1.0, (max_xz * inv_scale - _mesh_size - 4.0) / (_mesh_size - 4.0));
	// What was put back beside a cellar (#510; scripts/world/cellar_ground.gd) is a mesh of its own, as large as it is: nothing of it moves.
	bool is_beside = scale < 0.75 * _vertex_spacing / _subdiv;
	vertex_lerp *= float(!is_beside);
	vec2 vertex_fract = fract(VERTEX.xz * 0.5) * 2.0;
	// For LOD0 morph from a regular grid to an alternating grid to align with LOD1+
	vec2 shift = (scale < _vertex_spacing / _subdiv + 1e-6) ? // LOD0 or not
		// Shift from regular to symmetric
		mix(vertex_fract, vec2(vertex_fract.x, -vertex_fract.y),
			round(fract(round(mod(v_vertex.z * inv_scale, 4.0)) *
			round(mod(v_vertex.x * inv_scale, 4.0)) * 0.25))) :
		// Symmetric shift
		vertex_fract * round((fract(v_vertex.xz * 0.25 * inv_scale) - 0.5) * 4.0);
	vec2 start_pos = v_vertex.xz * _vertex_density;
	vec2 end_pos = (v_vertex.xz - shift * scale) * _vertex_density;
	v_vertex.xz -= shift * scale * vertex_lerp;
	UV = v_vertex.xz * _vertex_density;

	uint control = floatBitsToUint(texelFetch(_control_maps, get_index_coord(start_pos), 0).r);
	bool hole = bool(control >> 2u & 0x1u);
	// One for a cellar (bit 3) is there near by only, where what lies beside it is drawn as well. In the coarser rings it would be far wider than the house.
	if (bool(control >> 3u & 0x1u)) {
		hole = !is_beside && scale < 1.5 * _vertex_spacing / _subdiv && vertex_lerp == 0.0;
	}
	// Show holes to all cameras except mouse camera (on exactly 1 layer)
	if (!(CAMERA_VISIBLE_LAYERS == _mouse_layer) && (hole || (_background_mode == 0u && is_none_bg(UV)))) {
		v_vertex.x = 0. / 0.;
	} else if (scale < _vertex_spacing) {
		v_vertex.y = interpolated_height(UV);
	} else {
		v_vertex.y = mix(texelFetch(_height_maps, get_index_coord(start_pos), 0).r,
				texelFetch(_height_maps, get_index_coord(end_pos), 0).r, vertex_lerp);
	}
	v_bends = 0.0;
	if (crop_lies.z > 0.0) {
		// It comes up to where the tops of the crops are, before the last of those go.
		vec2 at = (v_vertex.xz - crop_lies.xy) * crop_lies.z;
		float comes = smoothstep(0.62 * crop_lies.w, 0.85 * crop_lies.w, length(v_vertex.xz - _target_pos.xz));
		if (comes > 0.0 && all(greaterThan(at, vec2(0.0))) && all(lessThan(at, vec2(1.0)))) {
			vec2 grows = textureLod(crop_heights, at, log2(max(scale * crop_lies.z * float(textureSize(crop_heights, 0).x), 1.0))).xy;
			v_vertex.y += 0.92 * CROP_HIGHEST * comes * grows.x;
			v_bends = grows.y;
		}
	}
	VERTEX = (VIEW_MATRIX * vec4(v_vertex, 1.0)).xyz;
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_sky_open = canopy_open(v_vertex);
}

// The slope of the ground at a vertex, as Terrain3D counts it: (-dh/dx, -dh/dz).
vec2 slope_at(vec2 place) {
	float here = texelFetch(_height_maps, get_index_coord(place), 0).r;
	return vec2(here - texelFetch(_height_maps, get_index_coord(place + vec2(1.0, 0.0)), 0).r,
			here - texelFetch(_height_maps, get_index_coord(place + vec2(0.0, 1.0)), 0).r) * _vertex_density;
}

// The blue of the colour map as the place across the water: 0 in the middle of a brook and 1 at the
// edge of any water, below 0 to one side of a brook, and 6 where there is none near (beds.py). In the same way its red
// is the place across a road (paint.py), up to 4. The rest of that map is a colour, so they come as light, and back they go:
// those of four vertices at once.
vec4 across_at(vec4 light, float most) {
	return 2.0 * most * mix(1.055 * pow(light, vec4(1.0 / 2.4)) - 0.055, 12.92 * light, lessThanEqual(light, vec4(0.0031308))) - most;
}

// Half the width of the road that is painted at a vertex, or 0.
float road_at(ivec3 index) {
	uint control = floatBitsToUint(texelFetch(_control_maps, index, 0).r);
	return max(painted_dry[control >> 27u & 0x1Fu].w, painted_dry[control >> 22u & 0x1Fu].w);
}

// -- Textures --------------------------------------------------------------------

// What a texture gives at a place: its bump is where the normal leans in the world.
struct Layer {
	vec3 albedo;
	float height;
	vec3 bump;
	float rough;
	// How much of a footprint it takes.
	float holds;
};

vec3 random(vec2 cell) {
	uvec3 v = uvec3(uvec2(ivec2(cell)), 1u) * 1664525u + 1013904223u;
	v.x += v.y * v.z;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	v ^= v >> uvec3(16u);
	v.x += v.y * v.z;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	return vec3(v & uvec3(0xffffffu)) / 16777216.0;
}

// A texture without its tiles: the ground is cut in hexagons as large as [size] tiles,
// each shows another part of the texture, turned by up to [turn] of a circle, and they
// go over into each other by their heights. [colour] has the height, [normal] leans in
// xy and has the roughness in w.
void lay(int id, vec2 uv, vec2 ddx, vec2 ddy, float size, float turn, out vec4 colour, out vec4 normal) {
	// How much of a tile is in a pixel. Where a tile is only a few pixels just its mean is left,
	// or it would show as a grid, and before that its bumps are too small to see.
	float inside = sqrt(max(dot(ddx, ddx), dot(ddy, ddy)));
	if (inside > 0.15) {
		colour = textureLod(_texture_array_albedo, vec3(0.5, 0.5, float(id)), 16.0);
		normal = vec4(0.0, 0.0, 1.0, 0.9);
		return;
	}
	float bumps = 1.0 - smoothstep(0.015, 0.04, inside);
	vec2 skewed = mat2(vec2(1.0, 0.0), vec2(-0.57735027, 1.15470054)) * uv / size;
	vec2 cell = floor(skewed);
	vec3 part = vec3(fract(skewed), 0.0);
	part.z = 1.0 - part.x - part.y;
	float s = step(0.0, -part.z);
	float s2 = 2.0 * s - 1.0;
	vec3 weights = vec3(-part.z * s2, s - part.y * s2, s - part.x * s2);
	vec2 cells[3] = vec2[3](cell + vec2(s), cell + vec2(s, 1.0 - s), cell + vec2(1.0 - s, s));
	weights = pow(max(weights, 0.0), vec3(6.0));
	weights /= weights.x + weights.y + weights.z;
	colour = vec4(0.0);
	normal = vec4(0.0);
	float total = 0.0;
	for (int i = 0; i < 3; i++) {
		if (weights[i] < 0.06) {
			continue;
		}
		vec3 chance = random(cells[i]);
		float angle = (chance.z - 0.5) * TAU * turn;
		mat2 turned = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
		vec3 at = vec3(turned * uv + chance.xy, float(id));
		vec4 a = textureGrad(_texture_array_albedo, at, turned * ddx, turned * ddy);
		vec4 n = vec4(0.0, 0.0, 1.0, 0.9);
		if (bumps > 0.0) {
			vec4 found = textureGrad(_texture_array_normal, at, turned * ddx, turned * ddy);
			n = vec4((found.xy * 2.0 - 1.0) * turned * bumps, 1.0, mix(0.9, found.a, bumps));
		}
		float weight = weights[i] * (0.15 + a.a * a.a);
		colour += a * weight;
		normal += n * weight;
		total += weight;
	}
	colour /= total;
	normal /= total;
}

// A texture on ground of any steepness: from above, from the side and from the front,
// as much of each as the ground faces that way.
Layer from_all_sides(int id, vec3 place, vec3 ddx, vec3 ddy, vec3 faces, float size, float turn) {
	float scale = _texture_uv_scale_array[id];
	Layer found = Layer(vec3(0.0), 0.0, vec3(0.0), 0.0, 0.0);
	vec4 colour, normal;
	if (faces.y > 0.0) {
		lay(id, place.xz * scale, ddx.xz * scale, ddy.xz * scale, size, turn, colour, normal);
		found = Layer(colour.rgb * faces.y, colour.a * faces.y, vec3(normal.x, 0.0, -normal.y) * faces.y, normal.a * faces.y, 0.0);
	}
	if (faces.x > 0.0) {
		const vec2 down = vec2(1.0, -1.0);
		lay(id, place.zy * down * scale, ddx.zy * down * scale, ddy.zy * down * scale, size, turn, colour, normal);
		found.albedo += colour.rgb * faces.x;
		found.height += colour.a * faces.x;
		found.bump += vec3(0.0, normal.y, normal.x) * faces.x;
		found.rough += normal.a * faces.x;
	}
	if (faces.z > 0.0) {
		const vec2 down = vec2(1.0, -1.0);
		lay(id, place.xy * down * scale, ddx.xy * down * scale, ddy.xy * down * scale, size, turn, colour, normal);
		found.albedo += colour.rgb * faces.z;
		found.height += colour.a * faces.z;
		found.bump += vec3(normal.x, normal.y, 0.0) * faces.z;
		found.rough += normal.a * faces.z;
	}
	return found;
}

// A layer over the ground, from above or from all sides, with a relief of its own. It is [blurred] so many times where
// a foot has been, if it is one that takes a footprint.
Layer texture_of(int i, vec3 place, vec3 ddx, vec3 ddy, vec3 faces, float blurred) {
	vec4 how = layer_texture[i];
	blurred = mix(1.0, blurred, layer_land[i].w);
	ddx *= blurred;
	ddy *= blurred;
	place *= how.y;
	ddx *= how.y;
	ddy *= how.y;
	if ((int(layer_cover[i].w) & 1) == 0) {
		faces = vec3(0.0, 1.0, 0.0);
	}
	Layer found = from_all_sides(int(how.x), place, ddx, ddy, faces, how.z, how.w);
	found.albedo *= layer_tint[i].rgb;
	found.height = mix(0.5, found.height, layer_cover[i].z);
	found.bump *= layer_line[i].w;
	found.holds = layer_land[i].w;
	return found;
}

// How much the heights of two layers count against how much there is of either, and how
// sharp the edge between them is.
const float STANDS = 1.3;
const float EDGE = 0.16;

// How much of what makes an edge is finer than a pixel: 0 is all of it larger, 1 all finer.
// [soft] is how gradually there is more of the layer (squared), [inside] what the noises do
// within a pixel and [uneven] what the heights do. An edge gets as much wider as it moves
// about within the pixel: narrower it flickers, and wider it is a fade that turns into an edge
// as one comes nearer.
float blur_of(float soft, float inside, float uneven) {
	return sqrt((inside + soft * uneven) / (soft + inside));
}

float edge_of(float stands, float blur) {
	float wide = (1.0 + stands) * blur;
	return min(sqrt(EDGE * EDGE + wide * wide), 1.0);
}

// The share of the ground below which nothing of a layer shows in over(), unless its heights
// are much higher than those below it, which they hardly ever are. Above 1 minus that, nothing
// shows of what is below it. Far away it is where a layer would add less than 4 %.
float least_share(float blur) {
	float stands = STANDS * (1.0 - blur);
	return max(0.5 * (1.0 + 0.35 * stands - edge_of(stands, blur)) / (1.0 + stands), 0.12);
}

// [top] over [base], on this [share] of the ground. Near by, what stands out of either
// shows: stones stick out of the sand round them, and soil lies in the cracks of rock.
// Where [blur] is 1, too far away for that, it is just the mix.
Layer over(Layer base, Layer top, float share, float blur) {
	float stands = STANDS * (1.0 - blur);
	float at = (2.0 * share - 1.0) * (1.0 + stands) + (top.height - base.height) * stands;
	float edge = edge_of(stands, blur);
	float t = smoothstep(-edge, edge, at);
	return Layer(mix(base.albedo, top.albedo, t), mix(base.height, top.height, t), mix(base.bump, top.bump, t),
			mix(base.rough, top.rough, t), mix(base.holds, top.holds, t));
}

// How much lighter or darker than its mean a texture is, to lay it over another.
vec3 relief(int id, vec3 albedo) {
	return albedo / textureLod(_texture_array_albedo, vec3(0.5, 0.5, float(id)), 16.0).rgb;
}

const vec4 FIRST = vec4(1.0, 0.0, 0.0, 0.0);
const vec4 SECOND = vec4(0.0, 1.0, 0.0, 0.0);
const vec4 THIRD = vec4(0.0, 0.0, 1.0, 0.0);
const vec4 FOURTH = vec4(0.0, 0.0, 0.0, 1.0);

// values[index % 4], without an index.
float one_of(vec4 values, int index) {
	return dot(values, vec4(equal(ivec4(index & 3), ivec4(0, 1, 2, 3))));
}

// A noise whose tiles would show from the air as a grid: every ten metres or so, as [wide] goes up and
// down, it goes over into another part of its tile, turned.
vec4 unrepeated_noise(vec2 at, float wide) {
	vec2 much = parts_of(0.8 * wide);
	float index = floor(0.8 * wide);
	vec2 ddx = dFdx(at);
	vec2 ddy = dFdy(at);
	vec4 found = vec4(0.0);
	for (int i = 0; i < 2; i++) {
		if (much[i] > 0.0) {
			float angle = 2.4 * index;
			found += (textureGrad(variation, part_of_tile(at, index), turned_by(ddx, angle), turned_by(ddy, angle)) - 0.5) * 5.0 * much[i];
		}
		index += 1.0;
	}
	return found;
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

// How much of a normal spread lies above [value]: 1 far above it, 0 far below.
float share_above(float value, float spread) {
	return smoothstep(-2.2, 2.2, value / spread);
}

void fragment() {
	vec3 ddx = dFdxCoarse(v_vertex);
	vec3 ddy = dFdyCoarse(v_vertex);
	float pixel = max(length(ddx), length(ddy));
	float away = length(v_vertex - INV_VIEW_MATRIX[3].xyz);
	// How much each noise, and the heights of the textures, go up and down within a pixel, all
	// squared: for blur_of(). Of the layers all together, as if each size counts as much in
	// them: for each on its own it looks the same and takes 0.4 ms more.
	vec4 within = min(4.0 * pixel / NOISE_SIZE, vec4(1.0));
	within *= within;
	float within_finest = min(4.0 * pixel / FINEST, 1.0);
	within_finest *= within_finest;
	float inside = 0.2 * (dot(within, vec4(1.0)) + within_finest);
	float uneven = 0.4 * clamp(log2(pixel / 0.002) / 3.5, 0.0, 1.0);
	uneven *= uneven;
	// The same between two families, where the noises also move what is painted (below).
	float between = dot(within, vec4(0.2, 0.55, 1.4, 4.2)) + 0.07 * within_finest;
	float blur_between = sqrt((between + 0.03 * uneven) / (0.16 + between));

	// Noise in five sizes that mix the layers, and in two larger ones that vary the whole. At
	// angles to each other, so that nothing lines up where it repeats.
	vec2 place = v_vertex.xz;
	vec4 widest = widest_noise(place);
	vec4 wide = wide_noise(place);
	vec4 noise3 = noise_at(place / 97.0);
	vec4 noise2 = unrepeated_noise(turned_by(place, 1.3) / 29.0, wide.w);
	vec4 noise1 = unrepeated_noise(turned_by(place, 2.6) / 7.3, 2.0 * wide.w);
	vec4 noise0 = 0.7071 * (noise_at(turned_by(place, 0.4) / 2.3) + noise_at(turned_by(place, 1.9) / 3.1).yzwx);
	// What is finer than a pixel is no longer in them. It still counts for how much of a layer
	// there is, or the ground would change with the distance. Not sooner than that: a pixel far
	// away is long but narrow, and patches that go too soon come up as one walks to them.
	vec4 lost = smoothstep(0.27 * NOISE_SIZE, 1.67 * NOISE_SIZE, vec4(pixel));
	noise0 *= 1.0 - lost.x;
	noise1 *= 1.0 - lost.y;
	noise2 *= 1.0 - lost.z;
	noise3 *= 1.0 - lost.w;
	// The finest, for tufts, crumbs and pebbles: only where it is not lost.
	vec4 finest = vec4(0.0);
	float lost_finest = smoothstep(0.27 * FINEST, 1.67 * FINEST, pixel);
	if (lost_finest < 1.0) {
		vec2 at = turned_by(place, 1.0) / 1.3;
		vec2 other = turned_by(place, 2.3) / 1.7;
		finest = (textureGrad(variation, at, turned_by(ddx.xz, 1.0) / 1.3, turned_by(ddy.xz, 1.0) / 1.3)
				+ textureGrad(variation, other, turned_by(ddx.xz, 2.3) / 1.7, turned_by(ddy.xz, 2.3) / 1.7).wxyz - 1.0) * 3.5355;
		finest *= 1.0 - lost_finest;
	}
	float strength_finest = clamp(1.0 + 0.4 * noise2.x + 0.3 * noise3.z, 0.25, 1.75);
	// The finest are strong in some places and weak in others.
	vec4 strength = vec4(clamp(1.0 + 0.45 * noise3.w, 0.3, 1.7), clamp(1.0 + 0.35 * wide.w, 0.4, 1.6), 1.0, 1.0);

	// The ground between its vertices.
	vec2 corner = floor(UV);
	vec2 part = min(fract(UV), 1.0 - 1e-7);
	const vec2 next = vec2(0.0, 1.0);
	vec2 slope = mix(mix(slope_at(corner), slope_at(corner + next.yx), part.x),
			mix(slope_at(corner + next.xy), slope_at(corner + next.yy), part.x), part.y);
	vec3 up = normalize(vec3(slope.x, 1.0, slope.y));
	vec3 faces = pow(abs(up), vec3(10.0));
	faces = max(faces / (faces.x + faces.y + faces.z) - 0.08, 0.0);
	faces /= faces.x + faces.y + faces.z;

	// Where feet have been, and how much of the grain of the ground is gone there.
	Track track = track_on(v_vertex, INV_VIEW_MATRIX[3].xyz, up, away, pixel, ddx.xz, ddy.xz);
	float blurred = max(1.0, TRACK_BLUR * track.trodden / pixel);

	// How far the water is. It is right between the vertices too, so a brook can be narrower than they
	// are apart.
	vec4 to_water = vec4(1.0);
	vec4 to_road = vec4(1.0);
	for (int i = 0; i < 4; i++) {
		ivec3 index = get_index_coord(corner + vec2(float(i & 1), float(i >> 1)));
		if (index.z >= 0) {
			vec2 found = texelFetch(_color_maps, index, 0).rb;
			to_road[i] = found.x;
			to_water[i] = found.y;
		}
	}
	to_water = across_at(to_water, 6.0);
	float across = abs(mix(mix(to_water.x, to_water.y, part.x), mix(to_water.z, to_water.w, part.x), part.y));

	// The same for a road: how far its middle is, 1 being its edge, and which way that gets more.
	float road = NO_ROAD;
	vec2 from_road = vec2(0.0);
	vec2 on_road = vec2(1.0, 0.0);
	bool by_road = min(min(to_road.x, to_road.y), min(to_road.z, to_road.w)) < 0.95;
	if (by_road) {
		to_road = across_at(to_road, NO_ROAD);
		float most = max(max(to_road.x, to_road.y), max(to_road.z, to_road.w));
		float least = min(min(to_road.x, to_road.y), min(to_road.z, to_road.w));
		if (most > 0.0 && least < 0.0) {
			float half_wide = 0.1;
			for (int i = 0; i < 4; i++) {
				ivec3 index = get_index_coord(corner + vec2(float(i & 1), float(i >> 1)));
				half_wide = index.z < 0 ? half_wide : max(half_wide, road_at(index));
			}
			// Two sides of one road are no farther apart than that: these are of two roads, with land between them.
			if (most - least > 3.2 / (_vertex_density * 2.0 * half_wide)) {
				to_road = abs(to_road);
			}
		}
		road = mix(mix(to_road.x, to_road.y, part.x), mix(to_road.z, to_road.w, part.x), part.y);
		from_road = vec2(mix(to_road.y - to_road.x, to_road.w - to_road.z, part.y),
				mix(to_road.z - to_road.x, to_road.w - to_road.y, part.x)) * _vertex_density * sign(road);
		road = abs(road);
		// Of a road there is all within its sides, and of the others all beside it. Its sides are worn: grass grows into it here, and
		// there people walk beside it. Farther away than a pixel shows of that, its edge is as wide as the pixel.
		float worn_to = road + 0.1 * finest.y + 0.13 * noise0.w + 0.13 * noise1.y + 0.08 * noise2.z;
		float road_edge = (1.0 - worn_to) / sqrt(1.0 / (ROAD_EDGE * ROAD_EDGE) + pixel * pixel * dot(from_road, from_road));
		on_road = min(exp(vec2(-2.0, 2.0) * clamp(road_edge, -2.6, 2.6)), 1.0);
	}

	// What is painted there; read a little beside it, so that the edges don't follow the
	// grid of the vertices. Not by the water, whose bed has to lie below it, nor by a road.
	float beside_much = mix(0.12, 1.0, smoothstep(1.2, 5.0, across) * smoothstep(1.3, 3.2, road));
	vec2 beside = UV + beside_much * (1.3 * noise3.xy + 0.75 * noise2.zw + 0.45 * noise1.xy + 0.25 * noise0.xy + 0.12 * finest.xy) * _vertex_density * 2.0;
	// Of a bed there is all in the water and nothing beside it, and of the others the other way round:
	// both are painted there. Its edge is ragged.
	float bed = BED_EDGE * (1.0 - across + 0.16 * finest.w + 0.2 * noise0.y + 0.18 * noise1.z);
	bed = clamp(bed, -2.6, 2.6);
	vec2 in_water = min(exp(vec2(-2.0, 2.0) * bed), 1.0);
	// What there is of a road, and where that is worn.
	vec4 of_road = vec4(0.0);
	vec4 worn = vec4(0.0);
	corner = floor(beside);
	part = min(fract(beside), 1.0 - 1e-7);
	vec4 shares = vec4((1.0 - part.x) * (1.0 - part.y), part.x * (1.0 - part.y), (1.0 - part.x) * part.y, part.x * part.y);
	vec4 tint = vec4(0.0);
	// The first four families there, how much there is of each, how bare it is, and its colour
	// from afar. Vectors, because arrays that are written by an index are slow on a GPU.
	ivec4 family = ivec4(-1);
	vec4 painted = vec4(0.0);
	vec4 bare = vec4(0.0);
	// How much loose soil and leaves gathered here, and how many stones: -1 to 1, and 0 where nothing says so.
	vec2 land = vec2(0.0);
	// How much of it glints, and how much the wind takes along.
	vec2 loose = vec2(0.0);
	mat4 far_colour = mat4(0.0);
	vec2 seen_afar = vec2(smoothstep(afar.x, afar.y, away), smoothstep(afar_with_grass.x, afar_with_grass.y, away));
	for (int i = 0; i < 4; i++) {
		ivec3 index = get_index_coord(corner + vec2(float(i & 1), float(i >> 1)));
		if (index.z < 0) {
			// Past the last region: what is painted right here goes on.
			index = get_index_coord(floor(UV));
		}
		if (index.z < 0) {
			tint += COLOR_MAP * shares[i];
			continue;
		}
		vec4 look = texelFetch(_color_maps, index, 0);
		tint += look * shares[i];
		float dry = dry_of(2.0 * look.a - 1.0);
		float between_blades = mix(afar_with_grass.z * (1.0 - 0.7 * dry), 1.0, seen_afar.y);
		uint control = floatBitsToUint(texelFetch(_control_maps, index, 0).r);
		float upper = float(control >> 14u & 0xFFu) / 255.0;
		uvec2 ids = uvec2(control >> 27u & 0x1Fu, control >> 22u & 0x1Fu);
		vec2 parts = shares[i] * vec2(1.0 - upper, upper);
		for (int j = 0; j < 2; j++) {
			if (parts[j] < 0.004) {
				continue;
			}
			vec4 as = painted_as[ids[j]];
			vec4 here = vec4(equal(family, ivec4(int(as.x))));
			if (here == vec4(0.0)) {
				here = family.x < 0 ? FIRST : family.y < 0 ? SECOND : family.z < 0 ? THIRD : family.w < 0 ? FOURTH : vec4(0.0);
				family = ivec4(mix(vec4(family), vec4(as.x), here));
			}
			here *= parts[j] * (painted_afar[ids[j]].w > 0.0 ? in_water.y : in_water.x);
			vec4 far_or_road = painted_dry[ids[j]];
			if (by_road) {
				here *= far_or_road.w > 0.0 ? on_road.y : on_road.x;
				of_road += far_or_road.w > 0.0 ? here : vec4(0.0);
				worn = far_or_road.w > 0.0 ? far_or_road : worn;
			}
			painted += here;
			loose += dot(here, vec4(1.0)) * painted_loose[ids[j]].xy;
			bare += here * as.y;
			float strength = as.z * (as.w > 0.0 ? between_blades : seen_afar.x);
			vec3 colour = mix(painted_afar[ids[j]].rgb, far_or_road.rgb, dry) * strength;
			far_colour += mat4(here * colour.r, here * colour.g, here * colour.b, here * strength);
		}
		// Two numbers of five bits with a sign.
		land += vec2(ivec2(int(control << 18u) >> 27, int(control << 23u) >> 27)) * shares[i] / 15.0;
	}
	// Only the green is a colour: the shade. Some parts are a little warmer than others.
	tint.rgb = tint.g * vec3(1.0 + 0.02 * widest.w, 1.0, 1.0 - 0.02 * widest.w);
	float all_painted = max(painted.x + painted.y + painted.z + painted.w, 0.0001);
	painted /= all_painted;
	loose /= all_painted;
	// Its ruts, or its middle, where nothing grows: how deep, and how that changes away from the middle.
	vec2 rut = vec2(0.0);
	if (worn.w > 0.0) {
		float aside = (road + 0.05 * noise1.x + 0.04 * noise0.x - worn.x) / worn.y;
		float deep = exp(-aside * aside);
		bare -= of_road * (1.0 - deep);
		rut = vec2(1.0, -2.0 * aside / worn.y) * deep * worn.z * dot(of_road, vec4(1.0)) / all_painted;
	}
	// From dry, -1, to soaked, 1.
	float moist = 2.0 * tint.a - 1.0;

	float shade = shade_of(wide, widest);
	// From cool, below 0, to warm.
	float hue = 0.45 * wide.y + 0.6 * widest.y + 0.35 * noise3.y + 0.3 * noise2.y + 0.2 * noise1.y + 0.15 * noise0.y + 0.15 * finest.y;
	float above = v_vertex.y - sea_level;
	float shore = 1.0 - smoothstep(0.1, 0.75, above + 0.16 * wide.x + 0.12 * noise3.x + 0.06 * noise2.x + 0.03 * noise1.x);
	// Wet at the water's edge, as far as it splashes.
	float water_edge = 1.0 - smoothstep(1.0, 1.9, across + 0.3 * noise1.w + 0.2 * noise0.z);
	// The noises as the layers take them: a column for each size, a row for each layer in turn.
	mat4 fields = mat4(noise0, noise1.yzwx, noise2.wxyz, noise3.zwxy);

	Layer sum = Layer(vec3(0.0), 0.5, vec3(0.0), 1.0, 0.0);
	vec3 rock_here = vec3(1.0);
	if (rock_tones_lie.z > 0.0) {
		rock_here = 2.0 * textureLod(rock_tones, (v_vertex.xz - rock_tones_lie.xy) * rock_tones_lie.zw, 0.0).rgb;
	}
	float total = 0.0;
	// How much of the rain it soaks up: snow none.
	float soaks = 0.0;
	for (int k = 0; k < 4; k++) {
		vec4 here = k == 0 ? FIRST : k == 1 ? SECOND : k == 2 ? THIRD : FOURTH;
		float much = dot(painted, here);
		if (much < 0.004) {
			continue;
		}
		int f = int(dot(vec4(family), here));
		float bareness = dot(bare, here) / (much * all_painted);
		soaks += much * min(1.6 * family_warm[f].w, 1.0);
		// Tongues of each ground reach into the other. The total is of these shares too: which
		// family comes first changes from one square of the grid to the next, and must not show.
		float share = much * exp(0.32 * strength_finest * one_of(finest, f + 3) + 0.39 * strength.x * one_of(noise0, f) + 0.39 * one_of(noise1, f + 1) + 0.25 * one_of(noise2, f + 2));
		total += share;
		share /= total;
		// Worked out here and not once above the loop, which was slower (0.2 ms, NVIDIA).
		if (share < least_share(blur_between)) {
			continue;
		}

		// First how much there is of each layer, and which is the lowest that shows.
		vec4 layers = family_layers[f];
		int lowest = int(layers.x);
		int end = int(layers.x + layers.y);
		vec4 amounts0 = vec4(0.0);
		vec4 amounts1 = vec4(0.0);
		vec4 amounts2 = vec4(0.0);
		for (int i = lowest + 1; i < end; i++) {
			// How far the noise there is above what this layer needs. Each layer takes other
			// fields of it, so they don't all lie in the same places.
			vec4 sizes = layer_sizes[i] * strength;
			float fine = layer_finest[i].x * strength_finest;
			int field = i - int(layers.x);
			vec4 mine = vec4(equal(ivec4(field & 3), ivec4(0, 1, 2, 3)));
			float there = dot(sizes, mine * fields) + dot(mine, fine * finest + 0.35 * wide);
			vec4 where = layer_place[i];
			there += where.z * bareness + where.w * shore + dot(layer_land[i].xyz, vec3(moist, land));
			there -= 5.0 * (1.0 - smoothstep(0.0, 1.0, (up.y - where.x) / (where.y - where.x)));
			vec4 line = layer_line[i];
			float from_line = (above - line.x - 0.25 * wide.z - 0.2 * noise3.z - 0.1 * noise2.z) / line.y;
			there += line.z * exp(-from_line * from_line);
			vec4 cover = layer_cover[i];
			float soft = cover.y * cover.y;
			float least = least_share(blur_of(soft, inside, uneven));
			float amount = share_above(there - cover.x, sqrt(soft + inside));
			float from = layer_tint[i].w;
			amount *= from > 0.0 ? smoothstep(from, 6.0 * from, away) : 1.0;
			amount = cover.w < 2.0 && amount < least ? 0.0 : amount;
			vec4 there_only = mine * amount;
			amounts0 += field < 4 ? there_only : vec4(0.0);
			amounts1 += field >= 4 && field < 8 ? there_only : vec4(0.0);
			amounts2 += field >= 8 ? there_only : vec4(0.0);
			if (cover.w < 2.0 && amount > 1.0 - least) {
				lowest = i;
			}
		}
		Layer ground = texture_of(lowest, v_vertex, ddx, ddy, faces, blurred);
		// All of it takes the colour of the rock of the region below, but not what has its own, as the snow on a path.
		vec3 rock = mix(vec3(1.0), rock_here, family_finest[f].y);
		ground.albedo /= mix(vec3(1.0), rock, layer_finest[lowest].y);
		for (int i = lowest + 1; i < end; i++) {
			int field = i - int(layers.x);
			float amount = one_of(field < 4 ? amounts0 : field < 8 ? amounts1 : amounts2, field);
			vec4 cover = layer_cover[i];
			bool shades = cover.w >= 2.0;
			if (amount < (shades ? 0.05 : 0.0001)) {
				continue;
			}
			Layer top = texture_of(i, v_vertex, ddx, ddy, faces, blurred);
			if (!shades) {
				top.albedo /= mix(vec3(1.0), rock, layer_finest[i].y);
				ground = over(ground, top, amount, blur_of(cover.y * cover.y, inside, uneven));
				continue;
			}
			// It only shades what is below it, and less where one is so close that it is blurred.
			int id = int(layer_texture[i].x);
			float texel = 1.0 / (1024.0 * _texture_uv_scale_array[id] * layer_texture[i].y);
			amount *= mix(0.3, 1.0, smoothstep(0.1, 0.6, pixel / texel)) * (1.0 - track.trodden);
			ground.albedo *= pow(relief(id, top.albedo), vec3(amount * cover.z));
			ground.height += (top.height - 0.5) * amount;
			ground.bump = ground.bump * (1.0 - 0.4 * amount) + top.bump * amount;
		}

		// Its colours, with bands in rock, and the sides that face the sun warmer.
		float turn = hue - 0.7 * moist;
		float light = 1.0 + 0.4 * (dot(family_tone[f] * strength, vec4(noise0.z, noise1.z, noise2.z, noise3.z))
				+ family_finest[f].x * strength_finest * finest.z);
		if (layers.z > 0.0) {
			float level = v_vertex.y + 1.2 * noise3.x + 0.35 * noise2.x + 0.1 * noise1.x;
			vec4 band = noise_at(vec2(level / (8.0 * layers.w), dot(place, vec2(0.6, 0.8)) / 1900.0));
			turn += layers.z * (1.3 * band.x + 1.5 * dot(up.xz, vec2(0.5, 0.86)));
			light *= 1.0 + 0.13 * layers.z * band.y;
		}
		vec3 varied = colour_of(turn, family_cool[f].rgb, family_warm[f].rgb);
		ground.albedo *= shade * max(light, 0.3) * varied * rock;
		// Damp where the land is, and in hollows here and there, and wet by the sea.
		float damp = share_above(0.6 * noise1.w + 0.6 * noise2.w + 0.5 * noise3.w - 1.0 + 1.9 * moist + 1.2 * (0.5 - ground.height), 0.45);
		damp = max(max(damp, water_edge) * family_warm[f].w, shore * family_cool[f].w);
		ground.albedo *= mix(vec3(1.0), wet, damp);
		ground.rough = mix(ground.rough, 0.6, 0.8 * damp);
		ground.bump *= 1.0 - 0.6 * shore * family_cool[f].w;
		// Its colour from afar: that of what grows on it, with the light and shade it had.
		vec4 grown = here * far_colour / (much * all_painted);
		if (grown.a > 0.0) {
			vec3 green = grown.rgb / grown.a;
			const vec3 bright = vec3(0.2126, 0.7152, 0.0722);
			float lit = sqrt(dot(ground.albedo, bright) / dot(green, bright));
			ground.albedo = mix(ground.albedo, green * lit * varied, grown.a);
		}
		sum = over(sum, ground, share, blur_between);
	}

	// The sides of a rut lean to it, and it is a bit darker, for it is trodden and holds the water.
	sum.bump.xz += rut.y * from_road;
	sum.albedo *= 1.0 - clamp(2.4 * rut.x, 0.0, 0.4);
	// Rain darkens it and makes it smoother, and stands in the low places where nothing grows (#387).
	float puddle = 0.0;
	if (rain_state.x > 0.0) {
		float wetted = rain_state.x * soaks * rain_reaches(place);
		sum.albedo *= mix(vec3(1.0), vec3(0.66, 0.64, 0.62), wetted);
		sum.rough = mix(sum.rough, 0.5, 0.75 * wetted);
		if (away < 90.0) {
			float open_ground = clamp((bare.x + bare.y + bare.z + bare.w) / all_painted + 0.6 * dot(of_road, vec4(1.0)) / all_painted, 0.0, 1.0);
			float low = 0.5 + 0.17 * noise2.w + 0.13 * noise1.z + 0.05 * noise0.x + 0.35 * (0.5 - sum.height) + 3.0 * rut.x;
			puddle = rain_puddle(low, up.y) * wetted * smoothstep(0.25, 0.7, open_ground) * (1.0 - smoothstep(60.0, 90.0, away));
		}
	}
	// Black water stands all year where the land says that there are fewer stones than none (#412): the pools of a swamp. It is level, whatever lies under it.
	float stands = 0.0;
	if (land.y < -0.3) {
		stands = smoothstep(0.55, 0.7, -land.y + 0.1 * noise2.w + 0.08 * noise1.z + 0.03 * noise0.x - 0.12 * sum.height) * smoothstep(0.96, 0.985, up.y);
		puddle = max(puddle, stands);
	}
	// Where feet have been: trodden firm, so less light comes in, and wet sand gets darker and smoother.
	float open = 1.0;
	float holds = sum.holds * track.near;
	if (holds > 0.0) {
		float firm = holds * clamp(-track.high / TRACK_DEEP, 0.0, 1.0);
		float pressed_wet = shore * smoothstep(0.05, 0.35, firm);
		sum.bump -= holds * vec3(track.rises.x, 0.0, track.rises.y);
		sum.albedo *= 1.0 - 0.14 * firm - 0.26 * pressed_wet;
		// In snow the light goes round in it, and what comes out is blue.
		sum.albedo = pow(sum.albedo, vec3(1.0 + 0.8 * firm * smoothstep(0.45, 0.7, sum.albedo.b)));
		sum.rough = mix(sum.rough, 0.45, 0.6 * pressed_wet);
		open = 1.0 - 0.5 * firm;
	}
	// What the wind takes along is dry, and so is what glints.
	loose *= sum.holds * (1.0 - shore) * (1.0 - water_edge);
	float blown = 0.0;
	if (loose.y * drift_open > 0.01) {
		blown = loose.y * streaks_at(place, ddx.xz, ddy.xz, away);
		// It hides the grain of the ground, and is lighter; between the streaks it throws a little shade.
		vec3 light_one = min(1.12 * sum.albedo + 0.05, vec3(0.95));
		// On snow, which can hardly be lighter, that shade is what one sees, and it is blue.
		vec3 shade_one = mix(vec3(0.8), vec3(0.42, 0.55, 0.77), smoothstep(0.45, 0.7, sum.albedo.b));
		sum.albedo = mix(sum.albedo, light_one, max(blown, 0.0)) * mix(vec3(1.0), shade_one, max(-blown, 0.0));
		sum.bump *= 1.0 - 0.85 * max(blown, 0.0);
	}
	if (puddle > 0.0) {
		vec2 rings = rain_rings(place, pixel);
		sum.bump = mix(sum.bump, -vec3(rings.x, 0.0, rings.y), puddle);
		sum.albedo *= mix(1.0, 0.5, puddle);
		sum.rough = mix(sum.rough, 0.06, puddle);
		sum.albedo *= mix(vec3(1.0), vec3(0.3, 0.32, 0.3), stands);
		up = normalize(mix(up, vec3(0.0, 1.0, 0.0), stands));
	}
	v_crop = 0.0;
	if (crop_lies.z > 0.0 && away > 0.45 * crop_lies.w) {
		vec2 at = (place - crop_lies.xy) * crop_lies.z;
		vec4 crop = all(greaterThan(at, vec2(0.0))) && all(lessThan(at, vec2(1.0))) ? textureGrad(crop_tones, at, ddx.xz * crop_lies.z, ddy.xz * crop_lies.z) : vec4(0.0);
		if (crop.a > 0.004) {
			v_crop = crop.a * smoothstep(0.45 * crop_lies.w, 0.8 * crop_lies.w, away);
			// As crops.glsl has them.
			vec4 wide_one = noise_at(place / 41.0);
			vec4 near_one = noise_at(place / 9.7);
			vec2 way = vec2(cos(crop_wind.w), sin(crop_wind.w));
			float wave = crop_wave(place, way, crop_wind.x, crop_wind.z);
			vec3 colour = crop.rgb / crop.a * shade * (1.0 + (0.2 * wide_one.y + 0.16 * near_one.w + 0.16 * wide.y) * CROP_RIPENS);
			colour *= 1.0 + clamp(0.4 * wide_one.w + 0.35 * near_one.z, -1.0, 1.0) * vec3(0.16, 0.04, -0.05);
			colour *= 1.0 + 0.5 * min(crop_wind.y * v_bends, 1.0) * (wave - 0.3);
			// Its ears and what is dark between them, and single plots that stand a little better.
			colour *= 1.0 + 0.1 * noise_at(place / 2.7).x + 0.07 * noise_at(place / 15.0).z;
			sum.albedo = mix(sum.albedo, max(colour, vec3(0.0)), v_crop);
			sum.bump *= 1.0 - v_crop;
			sum.rough = mix(sum.rough, 1.0, v_crop);
			sum.height = mix(sum.height, 0.5, v_crop);
			puddle *= 1.0 - v_crop;
			float bends = 1.05 * (1.0 - exp(-crop_wind.y * v_bends * (0.08 + wave)));
			up = normalize(up + 0.8 * v_crop * sin(bends) * vec3(way.x, 0.0, way.y));
		}
	}
	vec3 bump = sum.bump - up * dot(sum.bump, up);
	NORMAL = normalize(mat3(VIEW_MATRIX) * normalize(up + bump));
	ALBEDO = sum.albedo * tint.rgb;
	ROUGHNESS = sum.rough;
	SPECULAR = mix(SHINE, 0.5, puddle) * (1.0 - 0.5 * stands);
	float pits = open * mix(0.6, 1.0, smoothstep(0.0, 0.45, sum.height));
	// Crowns stand round a pool, so it mirrors less of the sky than there is above it.
	AO = mix(pits, 0.62, stands) * v_sky_open;
	// The pits take some of the sun too, and the crowns do not.
	AO_LIGHT_AFFECT = 0.35 * (1.0 - pits) * (1.0 - stands) / max(1.0 - AO, 0.001);
	if (dust_lies > 0.0 && away < 140.0) {
		EMISSION = dust_glow(place, pixel, up.y) * (1.0 - puddle) * (1.0 - smoothstep(60.0, 140.0, away));
	}
	v_sun_here = cloud_light_from_here(v_vertex);
	v_glint = 0.0;
	if (loose.x * glints > 0.01 && away < glints_end) {
		vec3 to_eye = normalize(INV_VIEW_MATRIX[3].xyz - v_vertex);
		v_glint = loose.x * glint_at(place, normalize(to_eye + to_light), ddx.xz, ddy.xz)
				* (1.0 - smoothstep(0.55, 1.0, away / glints_end)) * (1.0 - track.trodden);
	}
}

float schlick(float cosine) {
	float left = 1.0 - cosine;
	return left * left * left * left * left;
}

// How lit a crop is whose field faces the light by this cosine: as plant.gdshader lights the pieces of it, whose leaves lean out to all sides, and let some light through.
vec3 crop_lit(float cosine) {
	float straight = 0.87 * cosine;
	float aside = 0.43 * sqrt(max(1.0 - cosine * cosine, 0.0));
	const vec3 REACH = vec3(0.12, 0.08, 0.06);
	vec3 lit = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		vec3 wrapped = clamp((straight + (i == 0 ? aside : i == 1 ? -aside : 0.0) + REACH) / (1.0 + REACH), 0.0, 1.0);
		lit += 0.25 * wrapped * mix(wrapped, vec3(1.0), smoothstep(vec3(0.0), REACH * 2.0 + 0.001, wrapped));
	}
	return lit + vec3(0.95, 1.0, 0.6) * 0.35 * clamp(0.3 - straight, 0.0, 1.0);
}

// The engine's own light (diffuse_burley and specular_schlick_ggx), and the glints on top. They are here, and not a
// smoothness in fragment(), because only here one knows what is in the shade: a shadow lets through a quarter of the
// sun, in which a glint would still be the brightest there is.
void light() {
	vec3 half_way = normalize(VIEW + LIGHT);
	float to_sun = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float to_eye = max(dot(NORMAL, VIEW), 1e-4);
	float light_half = clamp(dot(LIGHT, half_way), 0.0, 1.0);
	float normal_half = clamp(dot(NORMAL, half_way), 0.0, 1.0);
	float grazing = 2.0 * light_half * light_half * ROUGHNESS - 0.5;
	// The lights that fill the shade have no SPECULAR_AMOUNT, and come from no sun.
	vec3 light = LIGHT_COLOR * canopy_shadow(ATTENUATION, LIGHT_IS_DIRECTIONAL ? v_sky_open : 1.0, FRAGCOORD) * (LIGHT_IS_DIRECTIONAL && SPECULAR_AMOUNT > 0.0 ? v_sun_here : 1.0);
	vec3 lit = vec3(to_sun * (1.0 + grazing * schlick(to_eye)) * (1.0 + grazing * schlick(to_sun)));
	if (v_crop > 0.0) {
		lit = mix(lit, crop_lit(dot(NORMAL, LIGHT)), v_crop);
	}
	DIFFUSE_LIGHT += light / PI * lit;
	float alpha = ROUGHNESS * ROUGHNESS;
	float a = normal_half * alpha;
	float k = alpha / (1.0 - normal_half * normal_half + a * a);
	float spread = k * k / PI;
	float seen = 0.5 / mix(2.0 * to_sun * to_eye, to_sun + to_eye, alpha);
	const float STRAIGHT = 0.16 * SHINE * SHINE;
	const float FLAT = min(50.0 * STRAIGHT, 1.0);
	float mirrored = to_sun * spread * seen * mix(STRAIGHT, FLAT, schlick(light_half));
	if (LIGHT_IS_DIRECTIONAL && v_glint > 0.0) {
		mirrored += GLINT * glints * v_glint * v_glint * v_glint * smoothstep(0.4, 0.9, ATTENUATION);
	}
	SPECULAR_LIGHT += light * SPECULAR_AMOUNT * mirrored;
}
