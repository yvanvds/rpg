// What rain does to the ground, the water and what stands on them (#387; docs/design/sky-and-weather.md, "The weather"). Weather
// (scripts/world/weather.gd) says how much there is.

// How wet the ground is, and how hard it rains now, both 0 to 1.
global uniform vec4 rain_state;
// Where something keeps the rain off (#463), at most four places: of each x, z, how far it goes, in metres, and how dry it is there, 0 to 1. UmbrellaTree says it.
global uniform mat4 dry_spots;

// How much of the rain comes down at [at], x and z in the world: 1, and 0 where it stays dry.
float rain_reaches(vec2 at) {
	float reaches = 1.0;
	for (int i = 0; i < 4; i++) {
		vec4 spot = dry_spots[i];
		if (spot.w > 0.0) {
			reaches *= 1.0 - spot.w * smoothstep(spot.z, 0.72 * spot.z, distance(at, spot.xy) + 0.2 * sin(3.1 * at.x) * sin(2.7 * at.y));
		}
	}
	return reaches;
}

vec3 rain_lot(vec3 cell) {
	vec3 p = fract(cell * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// The slope of the rings that drops make on water at [at], in metres, where a pixel covers [grain] metres of it.
vec2 rain_rings(vec2 at, float grain) {
	vec2 slope = vec2(0.0);
	float seen = min(2.0 * rain_state.y, 1.0) * (1.0 - smoothstep(0.012, 0.05, grain));
	if (seen <= 0.0) {
		return slope;
	}
	for (int i = 0; i < 3; i++) {
		float size = 0.24 + 0.1 * float(i);
		vec2 here = (i == 1 ? at.yx : at) / size + 17.3 * float(i);
		vec2 cell = floor(here);
		float turn = 1.5 * TIME + rain_lot(vec3(cell, float(i))).x;
		vec3 lot = rain_lot(vec3(cell, mod(floor(turn), 61.0) + 7.0));
		float age = fract(turn);
		vec2 off = here - cell - mix(vec2(0.32), vec2(0.68), lot.xy);
		float far = length(off);
		// It reaches the edge of its square as it dies out.
		float front = (far - 0.32 * age) / 0.055;
		float ring = step(lot.z, 0.25 + 0.75 * rain_state.y) * sin(3.0 * front) * exp(-front * front) * (1.0 - age) * (1.0 - age);
		vec2 way = off / max(far, 0.01);
		slope += (i == 1 ? way.yx : way) * ring;
	}
	return 0.75 * slope * seen;
}

// How much water stands on level ground, 0 to 1: [low] is how low it lies there, 0 to 1.
float rain_puddle(float low, float level) {
	return smoothstep(0.0, 0.12, low - 1.0 + 0.36 * rain_state.x) * smoothstep(0.985, 0.996, level);
}
