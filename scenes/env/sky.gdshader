// The sky (#379; docs/design/day-and-night.md): by day, through dusk and dawn, and at night with its
// stars and two moons. SunCycle tells it what time it is. Without one it is the sky by day, with its
// sun where the scene's own light comes from.
//
// - By day it is the engine's ProceduralSkyMaterial, to the number.
// - At night a gradient of its own takes over, lighter towards the horizon and where the moons shine more.
// - The moons are lit from where the sun is, so each has its phase. Their dark side hides the stars.
// - The sky that things mirror, and that lights them, has the moons but no stars: those are smaller than its pixels.
// - Clouds (#386; docs/design/sky-and-weather.md) float in a layer over the land and are not painted on a dome: each has a place in
//   the world, so one walks and flies under them, and their shade lies where they are. What one sees of them is added up in
//   steps along the line of sight, at half or a quarter of the resolution. SunCycle tells it how many steps; at 0 there are none.
shader_type sky;
render_mode use_debanding, use_half_res_pass, use_quarter_res_pass;

#include "res://scenes/shaders/cloud_cover.gdshaderinc"

group_uniforms day;
uniform vec4 sky_top_color : source_color = vec4(0.36, 0.55, 0.8, 1.0);
uniform vec4 sky_horizon_color : source_color = vec4(0.76, 0.82, 0.86, 1.0);
uniform float sky_curve : hint_range(0.01, 1.0) = 0.12;
uniform vec4 ground_bottom_color : source_color = vec4(0.32, 0.36, 0.28, 1.0);
uniform vec4 ground_horizon_color : source_color = vec4(0.76, 0.82, 0.86, 1.0);
uniform float ground_curve : hint_range(0.01, 1.0) = 0.02;
// Degrees round the sun that its glow reaches.
uniform float sun_angle_max : hint_range(0.0, 180.0) = 20.0;
uniform float sun_curve : hint_range(0.01, 1.0) = 0.15;
// The way to the sun, and its light. (0, 0, 0) is where the first light of the scene comes from.
uniform vec3 to_sun = vec3(0.0);
uniform vec3 sun_light = vec3(1.0);

// How much the sun has a colour that it seldom has (that of sun_light): then one sees its disc, and the sky takes some of it on.
uniform float strange : hint_range(0.0, 1.0) = 0.0;

group_uniforms dusk;
// How red the sky is where the sun goes down.
uniform float dusk : hint_range(0.0, 1.0) = 0.0;
uniform vec4 dusk_color : source_color = vec4(1.0, 0.5, 0.26, 1.0);

group_uniforms night;
// 0 by day, 1 when it is as dark as it gets.
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform vec4 night_top_color : source_color = vec4(0.05, 0.075, 0.17, 1.0);
uniform vec4 night_horizon_color : source_color = vec4(0.13, 0.18, 0.31, 1.0);
uniform float night_curve : hint_range(0.01, 1.0) = 0.21;
// From the turning sky to that of the stars.
uniform mat3 to_stars = mat3(1.0);
uniform float star_light : hint_range(0.0, 4.0) = 1.4;
uniform vec4 band_color : source_color = vec4(0.42, 0.48, 0.68, 1.0);
uniform float band_light : hint_range(0.0, 0.1) = 0.014;

group_uniforms moons;
// The large one and the small one: the way to each, and from it to the sun that lights it; the colour; the
// half of what it measures on the sky, in radians; the part of it that is lit; and its light on the disc.
uniform vec3 to_moon[2];
uniform vec3 moon_to_sun[2];
uniform vec4 moon_color[2] : source_color;
uniform vec2 moon_size = vec2(0.036, 0.019);
uniform vec2 moon_lit = vec2(0.0);
uniform float moon_light : hint_range(0.0, 4.0) = 1.5;
// What of that is left by day.
uniform float moon_by_day : hint_range(0.0, 1.0) = 0.28;
uniform float moon_halo : hint_range(0.0, 1.0) = 0.16;

group_uniforms clouds;
// Places along a line of sight, and from each of them towards the light. In the sky that things mirror a third.
uniform int cloud_steps = 0;
uniform int cloud_light_steps = 3;
// Whether they are drawn at half the resolution, and not at a quarter.
uniform bool cloud_fine = true;
// Their billows: 1 between them, 0 in the middle of one.
uniform sampler3D billows : repeat_enable, filter_linear;
// Where their light comes from, that light, and that of the sky round them.
uniform vec3 cloud_from = vec3(0.0, 1.0, 0.0);
uniform vec3 cloud_light = vec3(0.0);
uniform vec3 cloud_sky = vec3(0.0);
// How much they look like a forest over the land that was cleared, that land, and where in the world its picture lies (x, z, and
// its size).
uniform float remembers : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D cleared : repeat_disable, filter_linear;
uniform vec4 cleared_at = vec4(0.0, 0.0, 1.0, 1.0);
group_uniforms;

// Metres: how high the layer is, how far above who flies it stays, and how far along it one looks.
const float CLOUD_HIGH = 950.0;
const float CLOUD_ABOVE = 350.0;
const float CLOUD_LONG = 7000.0;
// The distance at which the haze has taken two thirds of a cloud.
const float CLOUD_HAZE = 17000.0;
// How much of the light a metre of thick cloud takes.
const float CLOUD_TAKES = 0.011;
// Metres after which the heights at which they end below are the same again: a third of CLOUD_TILE.
const float HANGS_TILE = 4000.0;
// The clouds of a forest: lower, over open land, and of trees so many metres apart.
const float TREES_BASE = 760.0;
const float TREES_HIGH = 760.0;
const float TREES_APART = 340.0;

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = smoothstep(vec3(0.0), vec3(1.0), p - cell);
	vec2 o = vec2(0.0, 1.0);
	return mix(mix(mix(hash(cell), hash(cell + o.yxx), f.x), mix(hash(cell + o.xyx), hash(cell + o.yyx), f.x), f.y),
			mix(mix(hash(cell + o.xxy), hash(cell + o.yxy), f.x), mix(hash(cell + o.xyy), hash(cell + o.yyy), f.x), f.y), f.z);
}

float clouds(vec3 p) {
	return 0.55 * noise(p) + 0.29 * noise(p * 2.1 + 7.0) + 0.16 * noise(p * 4.3 + 19.0);
}

// At most one star in each cell of a cube with [cells] to a side; a pixel is [pixel] radians.
vec3 stars(vec3 along, float cells, float share, float pixel) {
	vec3 size = abs(along);
	float side = max(size.x, max(size.y, size.z));
	vec3 on = size.x == side ? vec3(along.yz, sign(along.x)) : size.y == side ? vec3(along.zx, 3.0 * sign(along.y)) : vec3(along.xy, 5.0 * sign(along.z));
	vec2 at = (on.xy / side * 0.5 + 0.5) * cells;
	vec3 cell = vec3(floor(at), on.z + 7.0 + cells);
	if (hash(cell) > share) {
		return vec3(0.0);
	}
	vec2 place = 0.2 + 0.6 * vec2(hash(cell + 11.3), hash(cell + 23.7));
	// Few are bright, and those are larger.
	float bright = pow(hash(cell + 41.9), 5.0);
	float wide = max(pixel * 0.62, 0.00055) * (1.0 + 0.7 * bright);
	float off = length(fract(at) - place) * 2.0 / cells * side / wide;
	float kind = hash(cell + 57.1);
	vec3 colour = kind < 0.25 ? vec3(1.0, 0.78, 0.58) : kind < 0.6 ? vec3(1.0, 0.96, 0.9) : vec3(0.72, 0.84, 1.0);
	float twinkle = 1.0 + 0.3 * sin(TIME * (1.5 + 3.0 * kind) + 40.0 * hash(cell + 71.0));
	return colour * exp(-off * off) * (0.06 + 0.94 * bright) * twinkle;
}

// 1 between the billows and 0 in the middle of one. CLOUD_TILE is a multiple of all their sizes.
// [near] is whether one sees the finest of them, and not only their shade.
float billows_at(vec3 place, bool near) {
	place.xz -= cloud_state.xy;
	// They rise a little, so that a cloud does not keep its shape.
	vec3 rise = vec3(0.0, 0.35 * (cloud_state.x + cloud_state.y), 0.0);
	float broad = textureLod(billows, (place - rise) / 2000.0, 0.0).r;
	float small = textureLod(billows, (place - 2.0 * rise) / 750.0, 0.0).r;
	float fine = near ? textureLod(billows, (place - 3.0 * rise) / 240.0, 0.0).r : 0.5;
	return clamp((0.5 * broad + 0.32 * small + 0.18 * fine - 0.3) / 0.38, 0.0, 1.0);
}

float cleared_here(vec2 place) {
	vec2 at = (place - cleared_at.xy) / cleared_at.zw;
	return any(lessThan(at, vec2(0.0))) || any(greaterThan(at, vec2(1.0))) ? 0.0 : textureLod(cleared, at, 0.0).r;
}

// How dense the clouds are, 0 to 1, at a place whose height in the layer is [high] (0 to 1). The thicker they are
// over that place, the higher they reach, and the lower they hang. Below they end at another height from cloud to cloud and within one,
// and in rags.
float cloud_at(vec3 place, float high, bool near) {
	float over = cloud_over(place.xz);
	if (over <= 0.0) {
		return 0.0;
	}
	if (remembers > 0.0) {
		over *= 1.0 - remembers * cleared_here(place.xz);
	}
	float hangs = textureLod(cloud_map, (place.xz - cloud_state.xy) / HANGS_TILE + 0.61, 0.0).r;
	float from = 0.3 * hangs + 0.13 * (1.0 - over);
	float top = mix(0.22, 1.0, over);
	float body = over * smoothstep(from - 0.06, from + 0.24, high) * (1.0 - smoothstep(from + 0.35 * top * (1.0 - from), from + top * (1.0 - from), high));
	// Where nothing of it is left or taken by the billows, they need no look.
	if (body <= 0.0 || body >= 0.99) {
		return max(body, 0.0);
	}
	// A closed sky has no holes that the sun shines into.
	float closed = mix(1.0, 0.62, smoothstep(0.8, 1.0, cloud_state.z));
	float between = billows_at(place, near) * mix(mix(0.95, 0.74, over), 0.87, smoothstep(from, from + 0.3, high)) * closed;
	return clamp((body - between) / (1.0 - between), 0.0, 1.0);
}

// The same of the clouds that look like the treetops of a forest: the points of firs and the round heads of oaks, as uneven as
// any cloud, over rags of mist in which they end below. Here and there one is missing.
float tree_at(vec3 place, float high, bool near) {
	if (high <= 0.0 || high >= 1.0) {
		return 0.0;
	}
	// In woods with open sky between them, which end nowhere along the straight outline of that land.
	float patches = textureLod(cloud_map, place.xz / 6500.0 + 0.37, 0.0).r;
	float here = smoothstep(0.0, 0.5, cleared_here(place.xz) * mix(0.35, 1.0, remembers) - 0.95 * (1.0 - patches)) * remembers;
	if (here <= 0.0) {
		return 0.0;
	}
	float uneven = billows_at(place * 1.3, near);
	// Not in rows that one sees along.
	vec2 at = mat2(vec2(0.86, 0.51), vec2(-0.51, 0.86)) * place.xz / TREES_APART + 0.25 * (uneven - 0.5);
	vec2 first = floor(at - 0.5);
	// The mist that they stand in, thin and at another height from place to place.
	float mist = textureLod(cloud_map, place.xz / 2600.0, 0.0).r;
	float middle = 0.16 + 0.2 * mist;
	float body = 0.0;
	for (int i = 0; i < 4; i++) {
		vec2 cell = first + vec2(float(i & 1), float(i >> 1));
		vec3 chance = vec3(hash(vec3(cell * 3.17, 31.7)), hash(vec3(cell * 4.31, 57.3)), hash(vec3(cell * 5.77, 83.9)));
		float kind = fract(chance.z * 7.0);
		if (kind > 0.88) {
			continue;
		}
		float off = length((at - cell - 0.5 - 0.6 * (chance.xy - 0.5)) * TREES_APART);
		float up = high / mix(0.62, 1.0, chance.z);
		// A fir has storeys of branches; an oak is widest halfway up.
		float wide = kind < 0.55 ? 205.0 * pow(1.0 - up, 0.85) * mix(1.12, 0.72, fract(up * 5.0 + chance.x)) + 8.0
				: 175.0 * sqrt(max(1.0 - pow((up - 0.58) / 0.42, 2.0), 0.0));
		body = max(body, (1.0 - smoothstep(0.55 * wide, wide + 15.0, off)) * step(up, 1.0));
	}
	float between = mix(0.85 * uneven, 1.0, 0.75 * (1.0 - here));
	float dense = clamp((body - between) / max(1.0 - between, 0.2), 0.0, 1.0) * smoothstep(middle - 0.12, middle + 0.24, high);
	return max(dense, 0.16 * here * smoothstep(0.3, 0.9, mist) * (1.0 - smoothstep(0.02, 0.16, abs(high - middle))) * (1.0 - 0.6 * uneven));
}

// What one sees of the clouds between [low] and [low] + [tall] metres: their light, and in a the share of what is behind them that
// comes through.
vec4 clouds_along(vec3 eye, vec3 way, float low, float tall, bool trees, int steps, float chance) {
	float from = (low - eye.y) / way.y;
	float to = min((low + tall - eye.y) / way.y, from + CLOUD_LONG);
	if (from > 3.5 * CLOUD_HAZE) {
		return vec4(0.0, 0.0, 0.0, 1.0);
	}
	if (trees) {
		// Only over that land.
		vec2 one = (cleared_at.xy - eye.xz) / way.xz;
		vec2 other = (cleared_at.xy + cleared_at.zw - eye.xz) / way.xz;
		from = max(from, max(min(one.x, other.x), min(one.y, other.y)));
		to = min(to, min(max(one.x, other.x), max(one.y, other.y)));
		if (to <= from) {
			return vec4(0.0, 0.0, 0.0, 1.0);
		}
	}
	// Long steps where there is no cloud, and short ones where there may be.
	float stride = (to - from) / float(steps);
	float leap = trees ? stride : 2.0 * stride;
	stride = trees ? stride : 0.5 * stride;
	float toward = dot(way, cloud_from);
	// Most of the light goes on nearly straight, so that the edges before the sun shine.
	float ahead = 0.51 / pow(1.49 - 1.4 * toward, 1.5);
	float spread = 0.62 + 0.3 * ahead + 0.12 * (1.0 - toward);
	vec3 light = vec3(0.0);
	float left = 1.0;
	float t = from + stride * chance;
	float seen = t;
	bool in_one = trees;
	for (int i = 0; i < 2 * steps && t < to; i++) {
		if (!in_one) {
			vec2 below = eye.xz + way.xz * t;
			if (cloud_over(below) <= 0.0) {
				t += leap;
				continue;
			}
			// It began somewhere in the last step.
			in_one = true;
			t = max(t - leap + stride, seen);
		}
		vec3 place = eye + way * t;
		float high = (place.y - low) / tall;
		float dense = trees ? tree_at(place, high, true) : cloud_at(place, high, true);
		if (dense > 0.0) {
			float before = 0.0;
			float reach = 45.0;
			float gone = 0.0;
			for (int j = 0; j < cloud_light_steps; j++) {
				vec3 there = place + cloud_from * (gone + 0.5 * reach);
				float up = (there.y - low) / tall;
				before += (trees ? tree_at(there, up, j == 0) : cloud_at(there, up, j == 0)) * reach;
				gone += reach;
				reach *= 2.3;
				if (before * CLOUD_TAKES > 9.0) {
					// Hardly any light comes from there, whatever lies farther.
					break;
				}
			}
			before *= CLOUD_TAKES;
			// Light that went round in it many times comes farther than what comes straight.
			float comes = 0.75 * exp(-before) + 0.32 * exp(-0.22 * before);
			// A closed sky is not one grey: less comes through where it is thick.
			float thin = 1.0 - textureLod(cloud_map, (place.xz - cloud_state.xy) / CLOUD_TILE, 0.0).r;
			vec3 shines = cloud_light * comes * spread + cloud_sky * mix(0.55, 1.0, high) * mix(1.25, 0.7, dense) * mix(0.72, 1.45, trees ? 0.4 : thin);
			float hides = 1.0 - exp(-dense * CLOUD_TAKES * stride);
			light += shines * hides * left;
			left *= 1.0 - hides;
			if (left < 0.02) {
				left = 0.0;
				break;
			}
		} else if (!trees && cloud_over(place.xz) <= 0.0) {
			in_one = false;
		}
		t += stride;
		seen = t;
	}
	float clear = exp(-pow(from / CLOUD_HAZE, 1.5)) * smoothstep(0.012, 0.05, way.y);
	return vec4(light * clear, 1.0 - (1.0 - left) * clear);
}

void sky() {
	if (AT_HALF_RES_PASS || AT_QUARTER_RES_PASS) {
		vec4 found = vec4(0.0, 0.0, 0.0, 1.0);
		if (cloud_steps > 0 && EYEDIR.y > 0.012 && AT_HALF_RES_PASS == (cloud_fine || AT_CUBEMAP_PASS)) {
			int steps = AT_CUBEMAP_PASS ? max(cloud_steps / 3, 6) : cloud_steps;
			// Where the steps begin differs from pixel to pixel, or one would see them as bands.
			float chance = AT_CUBEMAP_PASS ? 0.5 : fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
			if (cloud_state.z > 0.0) {
				float low = max(CLOUD_BASE, POSITION.y + CLOUD_ABOVE);
				found = clouds_along(POSITION, EYEDIR, low, CLOUD_HIGH, false, steps, chance);
			}
			if (remembers > 0.0 && POSITION.y < TREES_BASE - 50.0) {
				vec4 trees = clouds_along(POSITION, EYEDIR, TREES_BASE, TREES_HIGH, true, 2 * steps, chance);
				found = vec4(trees.rgb + found.rgb * trees.a, found.a * trees.a);
			}
		}
		COLOR = found.rgb;
		ALPHA = found.a;
	} else {
		float up = clamp(EYEDIR.y, -1.0, 1.0);
		vec3 way = dot(to_sun, to_sun) > 0.0 ? to_sun : LIGHT0_DIRECTION;
		vec3 shine = dot(to_sun, to_sun) > 0.0 ? sun_light : LIGHT0_COLOR * LIGHT0_ENERGY;

		// By day, as ProceduralSkyMaterial has it.
		vec3 day = mix(sky_top_color.rgb, sky_horizon_color.rgb, clamp(pow(1.0 - up, 0.6 / sky_curve), 0.0, 1.0));
		vec3 below = mix(ground_bottom_color.rgb, ground_horizon_color.rgb, clamp(pow(1.0 + up, 0.6 / ground_curve), 0.0, 1.0));
		day = up >= 0.0 ? day : below;
		if (cloud_steps > 0) {
			// Under a closed sky the air is grey, also where the clouds are lost in the haze.
			float closed = smoothstep(0.55, 1.0, cloud_state.z);
			day = mix(day, vec3(dot(day, vec3(0.2126, 0.7152, 0.0722))) * vec3(0.72, 0.75, 0.79), 0.85 * closed);
			day *= mix(vec3(1.0), shine / max(max(shine.r, shine.g), max(shine.b, 1e-4)), 0.3 * strange);
		}

		vec3 dark = mix(night_top_color.rgb, night_horizon_color.rgb, pow(1.0 - max(up, 0.0), 0.6 / night_curve));
		vec3 seen = mix(day, dark, night);

		if (dusk > 0.0) {
			// Widest over the sun, and a thin line all round.
			float toward = 0.5 + 0.5 * dot(normalize(EYEDIR.xz + vec2(1e-5)), normalize(way.xz + vec2(1e-5)));
			float high = exp(-max(up, 0.0) / mix(0.05, 0.24, toward * toward));
			seen = mix(seen, dusk_color.rgb * mix(0.35, 1.0, toward), dusk * high * mix(0.12, 0.75, toward * toward * toward));
		}

		float covered = 0.0;
		vec3 disc = vec3(0.0);
		vec3 halo = vec3(0.0);
		float pixel = AT_CUBEMAP_PASS ? 0.006 : length(fwidth(EYEDIR)) * 0.7;
		for (int i = 0; i < 2; i++) {
			float along = dot(EYEDIR, to_moon[i]);
			// Its halo is gone by there, and by day it has none.
			if (to_moon[i].y < -0.05 || along < (night > 0.0 ? 0.6 : 0.998)) {
				continue;
			}
			vec3 colour = moon_color[i].rgb;
			float off = acos(min(along, 1.0));
			halo += colour * moon_lit[i] * moon_lit[i] * (exp(-off / (moon_size[i] * 1.1)) + 0.22 * exp(-off / (moon_size[i] * 5.0)));
			vec3 out_ = (EYEDIR - to_moon[i] * along) / sin(moon_size[i]);
			float from_middle = length(out_);
			float here = 1.0 - smoothstep(1.0 - 1.4 * pixel / moon_size[i], 1.0 + 1.4 * pixel / moon_size[i], from_middle);
			if (here <= 0.0) {
				continue;
			}
			vec3 ball = normalize(out_ - to_moon[i] * sqrt(max(1.0 - from_middle * from_middle, 0.0)));
			// Always the same side of it, upright in the south.
			vec3 east = normalize(cross(vec3(0.0, 0.8, -0.6), to_moon[i]));
			vec3 face = vec3(dot(ball, east), dot(ball, cross(to_moon[i], east)), dot(ball, to_moon[i])) + float(i) * vec3(4.7, 9.1, 2.3);
			float seas = smoothstep(0.4, 0.62, clouds(face * (i == 0 ? 1.7 : 2.6) + 3.7));
			float rough = clouds(face * (i == 0 ? 7.0 : 5.0));
			float lit = smoothstep(-0.04, 0.3, dot(ball, moon_to_sun[i]) + 0.12 * (rough - 0.5));
			float shade = mix(1.0, i == 0 ? 0.42 : 0.5, seas) * mix(0.82, 1.14, rough);
			vec3 own = colour * shade * (lit + 0.012);
			disc = mix(disc, own, here);
			covered = max(covered, here);
		}
		float risen = smoothstep(-0.02, 0.03, up);
		if (!AT_CUBEMAP_PASS && night > 0.0 && up > 0.0) {
			vec3 there = to_stars * EYEDIR;
			float band = exp(-pow(dot(there, vec3(0.48, 0.6, 0.64)) / 0.2, 2.0));
			float dust = band > 0.02 ? clouds(there * 4.0) : 0.0;
			// The air near the horizon hides them, and so does the light of the moons and of dusk.
			float clear = smoothstep(0.0, 0.3, up) * night * night * night * (1.0 - 0.45 * max(moon_lit.x * smoothstep(-0.05, 0.2, to_moon[0].y), 0.0));
			vec3 far = star_light * (stars(there, 46.0, 0.55, pixel) + 0.55 * stars(there.yzx, 95.0, 0.35 + 0.6 * band * dust, pixel));
			far += band_color.rgb * band_light * band * smoothstep(0.25, 0.8, dust);
			seen += far * clear * (1.0 - covered);
		}
		seen += halo * moon_halo * night * risen;
		seen = mix(seen, mix(seen + disc * moon_by_day * (1.0 - night), dark * 0.6 + disc * moon_light, night), covered * risen);

		if (LIGHT0_ENABLED || dot(to_sun, to_sun) > 0.0) {
			// Only a sun over the horizon: the light of the moons has a glow of its own.
			float sun_angle = dot(way, EYEDIR);
			float edge = cos(radians(sun_angle_max));
			if (up >= 0.0 && sun_angle > edge) {
				float c2 = (1.0 - sun_angle) / (1.0 - edge);
				seen = mix(seen, shine, clamp(pow(1.0 - c2, 1.6 / pow(sun_curve, 1.4)), 0.0, 1.0) * (1.0 - night));
				if (strange > 0.0) {
					float off = acos(min(sun_angle, 1.0));
					seen = mix(seen, shine * 1.5, strange * (1.0 - smoothstep(0.021 - pixel, 0.021 + pixel, off)));
				}
			}
		}
		if (cloud_steps > 0 && up > 0.0) {
			vec4 before = cloud_fine || AT_CUBEMAP_PASS ? HALF_RES_COLOR : QUARTER_RES_COLOR;
			seen = seen * before.a + before.rgb;
		}
		COLOR = seen;
	}
}
