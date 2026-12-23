// The ground of the trial of three grounds (#277; docs/design/world-building.md, "The
// trial of three grounds"), in place of Terrain3D's own shader: beach sand, grassland
// soil and mountain rock, each mixed from three textures made of scans
// (tools/generate_ground_trial.py). Cobble, forest floor and snow stay as they were.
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

// Four fields of smooth noise, and the level of the sea.
uniform sampler2D variation : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float sea_level = 0.0;

group_uniforms look;
// How much light and shade the ground gets over tens and over hundreds of metres.
uniform float vary_near : hint_range(0.0, 1.0) = 0.20;
uniform float vary_far : hint_range(0.0, 1.0) = 0.26;
// The colours that each ground goes over into, on both sides of its own.
uniform vec3 sand_pale = vec3(1.08, 1.06, 1.04);
uniform vec3 sand_gold = vec3(1.02, 0.93, 0.80);
uniform vec3 soil_dark = vec3(0.84, 0.86, 0.90);
uniform vec3 soil_warm = vec3(1.12, 1.04, 0.90);
uniform vec3 rock_cool = vec3(0.92, 0.95, 0.99);
uniform vec3 rock_warm = vec3(1.18, 1.07, 0.92);
uniform vec3 wet = vec3(0.60, 0.57, 0.54);
group_uniforms;

// The numbers of the textures in trial_textures.tres. The first eight are those of
// ground_textures.tres, by which the ground is painted.
const int MEADOW = 0;
const int DRY_GRASS = 1;
const int EARTH = 3;
const int ROCK = 5;
const int SAND = 6;
const int SAND_FIRM = 8;
const int SAND_RIPPLES = 9;
const int SAND_SHELLS = 10;
const int SOIL_CRUMBS = 11;
const int SOIL_FIRM = 12;
const int SOIL_TURF = 13;
const int ROCK_FACE = 14;
const int ROCK_CLIFF = 15;
const int ROCK_SCREE = 16;

varying vec3 v_vertex;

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

void vertex() {
	v_vertex = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	// Geomorph vertex across clipmap LODs, set end and start for linear height interpolate
	float scale = MODEL_MATRIX[0][0];
	float inv_scale = 1.0 / scale;
	float max_xz = max(abs(v_vertex.x - _target_pos.x), abs(v_vertex.z - _target_pos.z));
	float vertex_lerp = smoothstep(0.0, 1.0, (max_xz * inv_scale - _mesh_size - 4.0) / (_mesh_size - 4.0));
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
	// Show holes to all cameras except mouse camera (on exactly 1 layer)
	if (!(CAMERA_VISIBLE_LAYERS == _mouse_layer) && (hole || (_background_mode == 0u && is_none_bg(UV)))) {
		v_vertex.x = 0. / 0.;
	} else if (scale < _vertex_spacing) {
		v_vertex.y = interpolated_height(UV);
	} else {
		v_vertex.y = mix(texelFetch(_height_maps, get_index_coord(start_pos), 0).r,
				texelFetch(_height_maps, get_index_coord(end_pos), 0).r, vertex_lerp);
	}
	VERTEX = (VIEW_MATRIX * vec4(v_vertex, 1.0)).xyz;
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// The slope of the ground at a vertex, as Terrain3D counts it: (-dh/dx, -dh/dz).
vec2 slope_at(vec2 place) {
	float here = texelFetch(_height_maps, get_index_coord(place), 0).r;
	return vec2(here - texelFetch(_height_maps, get_index_coord(place + vec2(1.0, 0.0)), 0).r,
			here - texelFetch(_height_maps, get_index_coord(place + vec2(0.0, 1.0)), 0).r) * _vertex_density;
}

// -- Textures --------------------------------------------------------------------

// What a texture gives at a place: its bump is where the normal leans in the world.
struct Layer {
	vec3 albedo;
	float height;
	vec3 bump;
	float rough;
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
	if (max(dot(ddx, ddx), dot(ddy, ddy)) > 0.25) {
		// So far away that all of the tile is in one pixel.
		colour = textureGrad(_texture_array_albedo, vec3(uv, float(id)), ddx, ddy);
		normal = vec4(0.0, 0.0, 1.0, textureGrad(_texture_array_normal, vec3(uv, float(id)), ddx, ddy).a);
		return;
	}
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
		if (weights[i] < 0.02) {
			continue;
		}
		vec3 chance = random(cells[i]);
		float angle = (chance.z - 0.5) * TAU * turn;
		mat2 turned = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
		vec3 at = vec3(turned * uv + chance.xy, float(id));
		vec4 a = textureGrad(_texture_array_albedo, at, turned * ddx, turned * ddy);
		vec4 n = textureGrad(_texture_array_normal, at, turned * ddx, turned * ddy);
		n.xy = (n.xy * 2.0 - 1.0) * turned;
		float weight = weights[i] * (0.15 + a.a * a.a);
		colour += a * weight;
		normal += n * weight;
		total += weight;
	}
	colour /= total;
	normal /= total;
}

// A texture seen from above.
Layer from_above(int id, vec3 place, vec3 ddx, vec3 ddy, float size, float turn) {
	float scale = _texture_uv_scale_array[id];
	vec4 colour, normal;
	lay(id, place.xz * scale, ddx.xz * scale, ddy.xz * scale, size, turn, colour, normal);
	return Layer(colour.rgb, colour.a, vec3(normal.x, 0.0, -normal.y), normal.a);
}

// A texture on ground of any steepness: from above, from the side and from the front,
// as much of each as the ground faces that way.
Layer from_all_sides(int id, vec3 place, vec3 ddx, vec3 ddy, vec3 faces, float size, float turn) {
	float scale = _texture_uv_scale_array[id];
	Layer found = Layer(vec3(0.0), 0.0, vec3(0.0), 0.0);
	vec4 colour, normal;
	if (faces.y > 0.0) {
		lay(id, place.xz * scale, ddx.xz * scale, ddy.xz * scale, size, turn, colour, normal);
		found = Layer(colour.rgb * faces.y, colour.a * faces.y, vec3(normal.x, 0.0, -normal.y) * faces.y, normal.a * faces.y);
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

// [top] over [base], on this [share] of the ground: near by, what stands out of either
// shows, so that stones stick out of the sand round them; where [blur] is 1, too far away
// for that, it is just the mix.
Layer over(Layer base, Layer top, float share, float blur) {
	float at = share + (top.height - base.height) * 2.0 * share * (1.0 - share);
	float edge = mix(0.10, 0.5, blur);
	float t = smoothstep(0.5 - edge, 0.5 + edge, at);
	return Layer(mix(base.albedo, top.albedo, t), mix(base.height, top.height, t), mix(base.bump, top.bump, t),
			mix(base.rough, top.rough, t));
}

// How much lighter or darker than its mean a large texture is, to lay it over a fine one.
vec3 relief(int id, vec3 albedo) {
	return albedo / textureLod(_texture_array_albedo, vec3(0.5, 0.5, float(id)), 16.0).rgb;
}

vec2 turned_by(vec2 at, float angle) {
	return vec2(cos(angle) * at.x - sin(angle) * at.y, sin(angle) * at.x + cos(angle) * at.y);
}

void fragment() {
	vec3 ddx = dFdxCoarse(v_vertex);
	vec3 ddy = dFdyCoarse(v_vertex);
	// Noise over single metres, tens and hundreds of metres; at angles to each other, so that
	// nothing lines up where it repeats.
	vec4 fine = texture(variation, turned_by(v_vertex.xz, 1.3) / 23.0);
	vec4 small = texture(variation, v_vertex.xz / 97.0);
	vec4 middle = texture(variation, turned_by(v_vertex.xz, 0.7) / 410.0);
	vec4 large = texture(variation, turned_by(v_vertex.xz, 2.1) / 2300.0);

	// The ground between its vertices.
	vec2 corner = floor(UV);
	vec2 part = min(fract(UV), 1.0 - 1e-7);
	const vec2 next = vec2(0.0, 1.0);
	vec2 slope = mix(mix(slope_at(corner), slope_at(corner + next.yx), part.x),
			mix(slope_at(corner + next.xy), slope_at(corner + next.yy), part.x), part.y);
	vec3 up = normalize(vec3(slope.x, 1.0, slope.y));

	// What is painted there; read a little beside it, so that the edges don't follow the
	// grid of the vertices.
	vec2 beside = UV + (small.rg - 0.5) * 7.0;
	corner = floor(beside);
	part = min(fract(beside), 1.0 - 1e-7);
	vec4 shares = vec4((1.0 - part.x) * (1.0 - part.y), part.x * (1.0 - part.y), (1.0 - part.x) * part.y, part.x * part.y);
	vec4 tint = vec4(0.0);
	float painted[8] = {0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0};
	for (int i = 0; i < 4; i++) {
		ivec3 index = get_index_coord(corner + vec2(float(i & 1), float(i >> 1)));
		if (index.z < 0) {
			painted[SAND] += shares[i];
			tint += COLOR_MAP * shares[i];
			continue;
		}
		uint control = floatBitsToUint(texelFetch(_control_maps, index, 0).r);
		float over = float(control >> 14u & 0xFFu) / 255.0;
		painted[min(control >> 27u & 0x1Fu, 7u)] += shares[i] * (1.0 - over);
		painted[min(control >> 22u & 0x1Fu, 7u)] += shares[i] * over;
		tint += texelFetch(_color_maps, index, 0) * shares[i];
	}
	float soil = painted[MEADOW] + painted[DRY_GRASS] + painted[EARTH];
	soil *= 0.5 + 0.5 * small.b + 0.5 * fine.b;

	float shade = 1.0 + vary_near * (2.0 * middle.r - 1.0) + vary_far * (2.0 * large.r - 1.0);
	float hue = clamp(0.5 + (middle.g - 0.5) + 1.2 * (large.g - 0.5), 0.0, 1.0);

	float blur = smoothstep(0.02, 0.12, max(length(ddx), length(ddy)));
	float away = length(v_vertex - INV_VIEW_MATRIX[3].xyz);
	// The large textures are blurred close by, so there they show less.
	float near_far = mix(0.35, 1.0, smoothstep(2.0, 15.0, away));
	Layer sum = Layer(vec3(0.0), 0.0, vec3(0.0), 1.0);
	float total = 0.0;

	if (painted[SAND] > 0.01) {
		float above = v_vertex.y - sea_level;
		Layer sand = from_above(SAND_FIRM, v_vertex, ddx, ddy, 0.7, 1.0);
		// Sand is soft: its hollows are hardly in the shade.
		sand.height = mix(0.4, sand.height, 0.3);
		// The wind's ripples lie over it, more in some places than in others, and hardly
		// where it is wet.
		float rippled = mix(0.3, 1.0, smoothstep(0.35, 0.62, 0.6 * middle.b + 0.4 * small.b)) * smoothstep(0.3, 1.2, above);
		Layer ripples = from_above(SAND_RIPPLES, v_vertex, ddx, ddy, 0.8, 0.06);
		sand.albedo *= mix(vec3(1.0), relief(SAND_RIPPLES, ripples.albedo), rippled * near_far);
		sand.bump = sand.bump * (1.0 - 0.5 * rippled) + ripples.bump * 1.3 * rippled;
		// Shells and small stones, where the waves leave them, and here and there.
		float line = above - 0.9 - 1.1 * (middle.a - 0.5) - 0.9 * (small.a - 0.5);
		float shells = 0.8 * exp(-line * line * 30.0) * smoothstep(0.35, 0.65, 0.5 * small.b + 0.5 * fine.b)
				+ 0.7 * smoothstep(0.60, 0.80, 0.5 * small.g + 0.25 * middle.g + 0.25 * fine.g);
		if (shells > 0.02) {
			sand = over(sand, from_above(SAND_SHELLS, v_vertex, ddx, ddy, 0.7, 1.0), min(shells, 0.8), blur);
		}
		sand.albedo *= shade * mix(sand_pale, sand_gold, hue);
		float wetness = 1.0 - smoothstep(0.1, 0.75, above + 0.8 * (middle.r - 0.5) + 0.5 * (small.r - 0.5));
		sand.albedo *= mix(vec3(1.0), wet, wetness);
		sand.rough = mix(sand.rough, 0.6, wetness);
		sand.bump *= 1.0 - 0.6 * wetness;
		sum = sand;
		total = painted[SAND];
	}
	if (soil > 0.01) {
		// Moss and short turf grow on part of the meadow, less on dry ground, and hardly on
		// bare earth.
		float bare = (painted[EARTH] + 0.45 * painted[DRY_GRASS]) / (painted[MEADOW] + painted[DRY_GRASS] + painted[EARTH]);
		float turf = smoothstep(0.32, 0.68, 0.25 * middle.b + 0.35 * small.r + 0.3 * fine.r + 0.1 * large.b
				- 0.25 * bare - 0.2 * (1.0 - up.y));
		float crumbs = smoothstep(0.36, 0.64, 0.4 * small.b + 0.3 * middle.a + 0.3 * fine.b + 0.1 * bare);
		Layer ground;
		if (crumbs < 0.98) {
			ground = from_above(SOIL_FIRM, v_vertex, ddx, ddy, 0.7, 1.0);
		}
		if (crumbs > 0.02) {
			Layer loose = from_above(SOIL_CRUMBS, v_vertex, ddx, ddy, 0.8, 1.0);
			ground = crumbs < 0.98 ? over(ground, loose, crumbs, blur) : loose;
		}
		if (turf > 0.02) {
			ground = over(ground, from_above(SOIL_TURF, v_vertex, ddx, ddy, 0.7, 1.0), turf, blur);
		}
		ground.albedo *= shade * mix(soil_dark, soil_warm, hue);
		sum = over(sum, ground, soil / (total + soil), blur);
		total += soil;
	}
	if (painted[ROCK] > 0.01) {
		vec3 faces = pow(abs(up), vec3(9.0));
		faces = max(faces / (faces.x + faces.y + faces.z) - 0.05, 0.0);
		faces /= faces.x + faces.y + faces.z;
		Layer rock = from_all_sides(ROCK_FACE, v_vertex, ddx, ddy, faces, 0.9, 1.0);
		// The large cracks and ledges of a cliff, over the fine surface of the stone.
		Layer cliff = from_all_sides(ROCK_CLIFF, v_vertex, ddx, ddy, faces, 0.9, 0.15);
		rock.albedo *= pow(relief(ROCK_CLIFF, cliff.albedo), vec3(near_far));
		// And the same again five times as large, for a whole mountainside.
		if (away > 25.0) {
			Layer side = from_all_sides(ROCK_CLIFF, v_vertex * 0.2, ddx * 0.2, ddy * 0.2, faces, 0.9, 0.15);
			float seen = smoothstep(25.0, 150.0, away);
			rock.albedo *= pow(relief(ROCK_CLIFF, side.albedo), vec3(0.9 * seen));
			cliff.bump += side.bump * seen;
		}
		rock.bump = 1.1 * rock.bump + 1.2 * cliff.bump;
		rock.height = 0.5 * rock.height + 0.5 * cliff.height;
		// Loose stones where they stay lying.
		float loose = 0.85 * smoothstep(0.86, 1.0, up.y + 0.35 * (small.g - 0.5) + 0.35 * (fine.g - 0.5));
		if (loose > 0.02) {
			rock = over(rock, from_above(ROCK_SCREE, v_vertex, ddx, ddy, 0.8, 1.0), loose, blur);
		}
		rock.albedo *= shade * mix(rock_cool, rock_warm, hue);
		float share = painted[ROCK] * (0.6 + 0.8 * fine.a);
		sum = over(sum, rock, share / (total + share), blur);
		total += share;
	}
	// The grounds that are not in the trial, as they were.
	for (int id = 2; id < 8; id++) {
		if (id != EARTH && id != ROCK && id != SAND && painted[id] > 0.01) {
			sum = over(sum, from_above(id, v_vertex, ddx, ddy, 0.8, 0.1), painted[id] / (total + painted[id]), blur);
			total += painted[id];
		}
	}

	vec3 bump = sum.bump - up * dot(sum.bump, up);
	NORMAL = normalize(mat3(VIEW_MATRIX) * normalize(up + bump));
	ALBEDO = sum.albedo * tint.rgb;
	ROUGHNESS = sum.rough;
	SPECULAR = 0.3;
	AO = mix(0.65, 1.0, smoothstep(0.0, 0.45, sum.height));
	AO_LIGHT_AFFECT = 0.25;
}
