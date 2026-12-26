// How the ground varies over metres to kilometres (docs/design/world-building.md, "How a
// ground is mixed"): for the ground itself (ground.gdshader), and for the grass on it
// (grass.gdshader), which has to go over into its colours.

// Four fields of smooth noise.
uniform sampler2D variation : filter_linear_mipmap_anisotropic, repeat_enable;
// How much light and shade every ground gets over tens and over hundreds of metres.
uniform float vary_near : hint_range(0.0, 1.0) = 0.16;
uniform float vary_far : hint_range(0.0, 1.0) = 0.22;

vec2 turned_by(vec2 at, float angle) {
	return vec2(cos(angle) * at.x - sin(angle) * at.y, sin(angle) * at.x + cos(angle) * at.y);
}

// The noise as how far it is from its mean, 1 being usual.
vec4 noise_at(vec2 at) {
	return (texture(variation, at) - 0.5) * 5.0;
}

// The two largest noises, at angles to each other, so that nothing lines up where it repeats.
vec4 widest_noise(vec2 place) {
	return noise_at(turned_by(place, 2.1) / 2300.0);
}

vec4 wide_noise(vec2 place) {
	return noise_at(turned_by(place, 0.7) / 410.0);
}

// Where a noise is read in the [index]-th patch of unrepeated_noise(): each is turned, and shows another
// part of its tile.
vec2 part_of_tile(vec2 at, float index) {
	return turned_by(at, 2.4 * index) + fract(vec2(0.7549, 0.5698) * index);
}

// How strong the first of two parts is that go over into each other, and the second, so that
// both together are as strong as one.
vec2 parts_of(float step) {
	float t = smoothstep(0.25, 0.75, fract(step));
	return vec2(1.0 - t, t) / sqrt(1.0 - 2.0 * t + 2.0 * t * t);
}

// How dry the land is, 0 to 1, for how damp it is from -1 to 1: 0 where nothing makes it dry.
float dry_of(float moist) {
	return smoothstep(0.05, 0.8, -moist);
}

float shade_of(vec4 wide, vec4 widest) {
	return max(1.0 + 0.4 * (vary_near * wide.x + vary_far * widest.x), 0.3);
}

// The colour that a ground is multiplied with, for a hue from cool, below 0, to warm.
vec3 colour_of(float hue, vec3 cool, vec3 warm) {
	float turn = clamp(0.6 * hue, -1.0, 1.0);
	return turn < 0.0 ? mix(vec3(1.0), cool, -turn) : mix(vec3(1.0), warm, turn);
}
