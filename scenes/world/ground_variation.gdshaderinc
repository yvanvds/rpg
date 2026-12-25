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

float shade_of(vec4 wide, vec4 widest) {
	return max(1.0 + 0.4 * (vary_near * wide.x + vary_far * widest.x), 0.3);
}

// The colour that a ground is multiplied with, for a hue from cool, below 0, to warm.
vec3 colour_of(float hue, vec3 cool, vec3 warm) {
	float turn = clamp(0.6 * hue, -1.0, 1.0);
	return turn < 0.0 ? mix(vec3(1.0), cool, -turn) : mix(vec3(1.0), warm, turn);
}
