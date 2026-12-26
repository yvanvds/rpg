// The swell of the sea (#287), for the sea itself (sea.gdshader), for the mouths of the rivers
// (water.gdshader, #304) and for the surface seen from below (underwater.gdshader, #296).
// scripts/world/water_level.gd has the same waves for who swims in them; a test compares the two.

group_uniforms swell;
// Of the swell: 1 is 0.3 m at most.
uniform float swell : hint_range(0.0, 1.16) = 0.65;
// Seconds that the swell has run. Not TIME, which no script can read: who swims goes up and
// down with it. scripts/world/water_level.gd sets it, and has the same waves (#295).
uniform float swell_time = 0.0;
// The part of it that is left at the beach, and the metres of depth where it is whole.
uniform float swell_at_shore : hint_range(0.0, 1.0) = 0.5;
uniform float swell_whole_at : hint_range(0.1, 20.0) = 4.0;
group_uniforms;

// The swell: the way each wave runs (x, z), its length and its height, both in metres. The
// heights add up to 0.3.
const int WAVES = 6;
const vec4 WAVE[WAVES] = {
	vec4(0.80, 0.60, 47.0, 0.085), vec4(0.98, -0.20, 31.0, 0.07), vec4(0.28, 0.96, 23.0, 0.055),
	vec4(0.60, -0.80, 17.0, 0.04), vec4(-0.45, 0.89, 12.5, 0.03), vec4(0.91, 0.42, 9.3, 0.02)
};

// The part of the swell that there is over a bottom at [depth] metres.
float swell_over(float depth) {
	return mix(swell_at_shore, 1.0, smoothstep(0.0, swell_whole_at, depth));
}

// The swell at [at]: its slope in x and z, and its height. A wave shorter than a few times
// [grain] is left out.
vec3 swell_at(vec2 at, float grain) {
	// So that no crest is a straight line.
	at += 3.0 * sin(at.yx * 0.031 + vec2(0.0, 1.7)) + 1.3 * sin(at.yx * 0.083 + vec2(2.1, 0.4));
	vec3 sum = vec3(0.0);
	for (int i = 0; i < WAVES; i++) {
		float k = TAU / WAVE[i].z;
		// Long waves run faster than short ones.
		float phase = dot(at, WAVE[i].xy) * k - swell_time * sqrt(9.8 * k);
		float height = WAVE[i].w * smoothstep(0.5, 0.2, grain / WAVE[i].z);
		sum += height * vec3(WAVE[i].xy * k * cos(phase), sin(phase));
	}
	return sum * swell;
}
