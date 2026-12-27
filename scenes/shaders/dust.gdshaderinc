// The magic dust that lies on what is under the sky (#388; docs/design/sky-and-weather.md, "Magical weather"): grains that glow, gold and
// pale green, each in its own time. Weather (scripts/world/weather.gd) says how much there is.
//
// What includes painterly_light.gdshaderinc has "twilight" from there, and defines KNOWS_TWILIGHT.

// 0 to 1.
global uniform float dust_lies;
#ifndef KNOWS_TWILIGHT
global uniform float twilight;
#endif

const vec3 DUST_GOLD = vec3(1.0, 0.68, 0.24);
const vec3 DUST_GREEN = vec3(0.5, 1.0, 0.42);

vec3 dust_lot(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// The colour of a grain with this [chance], and how bright it is now. By day it has to be brighter to be seen.
vec3 dust_shine(float chance) {
	return mix(DUST_GOLD, DUST_GREEN, smoothstep(0.45, 0.95, chance)) * (0.65 + 0.35 * sin(TIME * mix(0.6, 1.7, chance) + 40.0 * chance)) * mix(0.5, 1.3, twilight);
}

// The light of the dust at [at], in metres on the surface, where a pixel covers [grain] metres and the surface faces [up], 1 for level.
vec3 dust_glow(vec2 at, float grain, float up) {
	vec3 glow = vec3(0.0);
	// The larger ones, of which there are few, are what one sees from farther off.
	for (int i = 0; i < 3; i++) {
		float size = i == 0 ? 0.62 : i == 1 ? 0.15 : 0.047;
		vec2 here = at / size + 13.7 * float(i);
		vec2 cell = floor(here);
		vec3 lot = dust_lot(cell);
		float wide = i == 0 ? 0.034 : i == 1 ? 0.075 : 0.13;
		float far = length(here - cell - mix(vec2(0.3), vec2(0.7), lot.xy));
		float share = 0.55 * dust_lies;
		// A grain, and a little light round it.
		float point = (smoothstep(wide, 0.3 * wide, far) + 0.09 * smoothstep(0.3, 0.0, far)) * step(lot.z, share);
		// Where a pixel has many, all of them together.
		float together = share * (PI * wide * wide * 0.5 + 0.009) * 1.6;
		vec3 shine = mix(dust_shine(fract(lot.z * 57.0)), 0.5 * (DUST_GOLD + DUST_GREEN) * 0.65 * mix(0.5, 1.3, twilight), smoothstep(0.12 * size, 0.5 * size, grain));
		glow += shine * mix(point, together, smoothstep(0.12 * size, 0.5 * size, grain));
	}
	return glow * smoothstep(0.35, 0.8, up);
}
