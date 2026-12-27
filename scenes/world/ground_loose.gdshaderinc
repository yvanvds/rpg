// What lies loose on the ground, snow and dry sand (#336; docs/design/world-building.md, "Glints, and what the wind
// blows"), for ground.gdshader: grains that glint, and the streaks in which the wind drives it over the ground.
// scripts/world/loose_ground.gd says where the light comes from and how the wind blows. It needs
// ground_variation.gdshaderinc.

group_uniforms loose;
// How strong the glints are, 0 for none, and metres from the eye where the last are.
uniform float glints : hint_range(0.0, 1.0) = 0.0;
uniform float glints_end = 14.0;
// The way to the sun, or to the moon.
uniform vec3 to_light = vec3(0.0, 1.0, 0.0);
// How much the wind drives over the ground here, 0 for nothing, 1 for a strong wind where it is open and high, and more
// in a storm.
uniform float drift_open : hint_range(0.0, 2.0) = 0.0;
// From which gust on it does, 0 to 1.
uniform float drift_from = 0.5;
// The way the wind goes, how fast, and for how many seconds: that of the grass (scripts/world/wind.gd).
uniform vec4 drift_wind = vec4(0.864, 0.503, 5.5, 0.0);
// Metres from the eye where the last streaks are.
uniform float drift_end = 90.0;
group_uniforms;

// The smallest square with a glint in it, in metres, and how many pixels long one is at least.
const float GLINT_CELL = 0.022;
const float GLINT_PIXELS = 3.5;
// How far the light may be beside a grain's own direction and still be mirrored: the share of the grains that glint is
// PI times this squared.
const float GLINT_WIDTH = 0.06;

vec4 random_of(ivec3 cell) {
	uvec4 v = uvec4(uvec3(cell), 77u) * 1664525u + 1013904223u;
	v.x += v.y * v.w;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	v.w += v.y * v.z;
	v ^= v >> uvec4(16u);
	v.x += v.y * v.w;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	v.w += v.y * v.z;
	return vec4(v & uvec4(0xffffffu)) / 16777216.0;
}

// One size of squares: each has a grain, that leans its own way.
float glint_in(vec2 place, int level, vec2 leans, mat2 to_pixels, float round_it) {
	float cell = GLINT_CELL * exp2(float(level));
	vec2 at = place / cell;
	vec4 chance = random_of(ivec3(ivec2(floor(at)), level));
	vec2 beside = abs(fract(leans - chance.zw + 0.5) - 0.5);
	float mirrors = 1.0 - smoothstep(0.35 * GLINT_WIDTH, GLINT_WIDTH, length(beside));
	if (mirrors <= 0.0) {
		return 0.0;
	}
	vec2 from = to_pixels * ((fract(at) - mix(vec2(0.28), vec2(0.72), chance.xy)) * cell);
	return mirrors * (1.0 - smoothstep(0.45 * round_it, 1.25 * round_it, length(from) / mix(0.8, 1.7, chance.w * chance.w)));
}

// How much of a glint there is at [place], 0 to 1. The grains lean evenly to all sides, so as the eye or the light moves
// some go out and others light up. A glint is a dot of about two pixels on the screen, never smaller, and the squares get
// larger with the distance, so that there are never many.
float glint_at(vec2 place, vec3 half_way, vec2 ddx, vec2 ddy) {
	mat2 pixels = mat2(ddx, ddy);
	if (abs(determinant(pixels)) < 1e-12) {
		return 0.0;
	}
	mat2 to_pixels = inverse(pixels);
	float longest = max(length(ddx), length(ddy));
	float level = max(log2(GLINT_PIXELS * longest / GLINT_CELL), 0.0);
	vec2 leans = half_way.xz / max(half_way.y, 0.2);
	float nearest = min(length(ddx), length(ddy));
	// As large as a grain near by, and else as a pixel.
	float round_it = clamp(0.0013 / nearest, 1.15, 3.0);
	float next = smoothstep(0.3, 0.7, fract(level));
	float glint = next < 1.0 ? (1.0 - next) * glint_in(place, int(level), leans, to_pixels, round_it) : 0.0;
	return max(glint, next > 0.0 ? next * glint_in(place, int(level) + 1, leans, to_pixels, round_it) : 0.0);
}

// How strongly the wind blows at [place], 0 to 1: the gusts that bend the grass (bent() in grass_tufts.glsl).
float gust_at(vec2 place, vec4 wind) {
	vec2 blown = place - wind.xy * wind.z * wind.w;
	float gust = (textureLod(variation, turned_by(blown, 0.5) * vec2(1.0, 0.6) / 130.0, 0.0).z - 0.5) * 5.0
			+ 0.45 * (textureLod(variation, turned_by(blown, 1.1) / 47.0, 0.0).x - 0.5) * 5.0;
	return smoothstep(-0.6, 2.0, gust);
}

// How much a gust drives along: nothing in most of them, but for a storm.
float drives(float gust) {
	return smoothstep(drift_from, drift_from + 0.35, gust);
}

// The streaks in which the wind drives snow and sand over the ground, at [place]: up to 1 in them, and a little below 0
// between them; in a storm more of them are at 1.
float streaks_at(vec2 place, vec2 ddx, vec2 ddy, float away) {
	float much = drift_open * drives(gust_at(place, drift_wind)) * (1.0 - smoothstep(0.4, 1.0, away / drift_end));
	if (much < 0.01) {
		return 0.0;
	}
	// Long the way the wind goes, and narrow; they run faster than the gust, and sway.
	mat2 with_wind = mat2(vec2(drift_wind.x, -drift_wind.y), vec2(drift_wind.y, drift_wind.x));
	vec2 at = with_wind * place;
	vec2 dx = with_wind * ddx;
	vec2 dy = with_wind * ddy;
	float gone = drift_wind.z * drift_wind.w;
	float sways = 0.55 * sin(0.45 * (at.x - 0.9 * gone)) + 0.25 * sin(1.1 * (at.x - 1.1 * gone) + 0.7 * at.y);
	const vec2 LONG = vec2(17.0, 2.1);
	const vec2 SHORT = vec2(7.3, 1.17);
	float broad = textureGrad(variation, vec2(at.x - 1.25 * gone, at.y + sways) / LONG, dx / LONG, dy / LONG).x;
	float fine = textureGrad(variation, vec2(at.x - 1.6 * gone, at.y + 0.7 * sways) / SHORT, dx / SHORT, dy / SHORT).y;
	float there = (broad - 0.5) * 5.0 + 0.6 * (fine - 0.5) * 5.0;
	return clamp(much * (smoothstep(0.0, 1.0, there) - smoothstep(0.1, 1.2, -there)), -1.0, 1.0);
}
