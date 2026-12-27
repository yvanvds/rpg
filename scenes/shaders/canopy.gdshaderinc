// The roof of a forest (#408; docs/design/trees-and-foliage.md, "Under the trees"): how much of the sky's light comes
// through the crowns to a place. The engine's light from the sky is the same everywhere, so without this the
// ground, the trunks and the undersides of the crowns in a wood are as light as in the open, most of all at dusk. The crowns
// throw shadows of their own, but those reach only so far: beyond them this takes the sun too, deep under the roof.

// Of each place in the forests how much of the sky the crowns there cover, 0 to 1, and how high above the sea they reach.
global uniform sampler2D canopy : repeat_disable, filter_linear;
// Where it begins (x, z), and 1 / metres across along x and z: 0 without a forest. TreeField sets both.
global uniform vec4 canopy_lies;
// Metres from the camera up to which the sun throws shadows. TreeField sets it.
global uniform float canopy_shades_from;

// The most that a whole roof takes, and so many metres under its top.
const float CANOPY_TAKES = 0.6;
const float CANOPY_DEEP = 13.0;

// The share of the sky's light that comes to [place].
float canopy_open(vec3 place) {
	vec2 at = (place.xz - canopy_lies.xy) * canopy_lies.zw;
	if (canopy_lies.z <= 0.0 || any(lessThan(at, vec2(0.0))) || any(greaterThan(at, vec2(1.0)))) {
		return 1.0;
	}
	vec2 roof = textureLod(canopy, at, 0.0).rg;
	return 1.0 - CANOPY_TAKES * roof.r * smoothstep(0.0, CANOPY_DEEP, roof.g - place.y);
}

// What is left of the sun where its shadow leaves so much of it, at FRAGCOORD [at]: the quarter that is in every shadow stands for
// light from all round. Where the sun's own shadows end, as those fade.
float canopy_shadow(float attenuation, float open, vec4 at) {
	float beyond = smoothstep(0.8 * canopy_shades_from, canopy_shades_from + 0.01, 1.0 / at.w);
	float under = smoothstep(0.3, 0.8, (1.0 - open) / CANOPY_TAKES);
	attenuation = min(attenuation, 1.0 - 0.75 * beyond * under);
	return attenuation * mix(open, 1.0, clamp((attenuation - 0.25) / 0.75, 0.0, 1.0));
}
