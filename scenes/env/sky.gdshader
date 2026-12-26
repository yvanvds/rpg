// The sky (#379; docs/design/day-and-night.md): by day, through dusk and dawn, and at night with its
// stars and two moons. SunCycle tells it what time it is. Without one it is the sky by day, with its
// sun where the scene's own light comes from.
//
// - By day it is the engine's ProceduralSkyMaterial, to the number.
// - At night a gradient of its own takes over, lighter towards the horizon and where the moons shine more.
// - The moons are lit from where the sun is, so each has its phase. Their dark side hides the stars.
// - The sky that things mirror, and that lights them, has the moons but no stars: those are smaller than its pixels.
shader_type sky;
render_mode use_debanding;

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

void sky() {
	float up = clamp(EYEDIR.y, -1.0, 1.0);
	vec3 way = dot(to_sun, to_sun) > 0.0 ? to_sun : LIGHT0_DIRECTION;
	vec3 shine = dot(to_sun, to_sun) > 0.0 ? sun_light : LIGHT0_COLOR * LIGHT0_ENERGY;

	// By day, as ProceduralSkyMaterial has it.
	vec3 day = mix(sky_top_color.rgb, sky_horizon_color.rgb, clamp(pow(1.0 - up, 0.6 / sky_curve), 0.0, 1.0));
	vec3 below = mix(ground_bottom_color.rgb, ground_horizon_color.rgb, clamp(pow(1.0 + up, 0.6 / ground_curve), 0.0, 1.0));
	day = up >= 0.0 ? day : below;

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
		}
	}
	COLOR = seen;
}
