// How much the lamp tree that stands at [place] is lit, 0 to 1 (#458): each comes on at dusk at a moment of its own, over some minutes, and goes out at dawn. By day a trace is left, which the
// knot itself adds. LampGlow.lit() (scripts/world/lamp_glow.gd) is the same for the lights.
float lamp_lit(vec2 place, float day) {
	float own = 0.5 + 0.5 * sin(0.13 * place.x + 0.17 * place.y);
	return 1.0 - smoothstep(0.55 + 0.2 * own, 0.8 + 0.2 * own, day);
}
