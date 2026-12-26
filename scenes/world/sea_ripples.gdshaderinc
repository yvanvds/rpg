// The ripples of the sea (#287), for the sea itself (sea.gdshader) and for the mouths of the rivers
// (water.gdshader, #304): seen from the side it is them that say how bright the water is, so
// the two have to have the same where they meet. TIME runs in both.

group_uniforms sea_ripples;
uniform float sea_ripple_strength : hint_range(0.0, 2.0) = 0.3;
uniform float sea_smoothest : hint_range(0.0, 1.0) = 0.21;
group_uniforms;

// The slope of a copy of the ripples that covers [size] metres and drifts by [drift] m/s.
vec2 sea_ripple(sampler2D noise, vec2 at, float size, vec2 drift) {
	return texture(noise, (at - drift * TIME) / size).xy * 2.0 - 1.0;
}

// The wind is not the same everywhere: broad patches with more and with fewer ripples, 0 to 1.
float sea_gusts(sampler2D noise, vec2 at) {
	return clamp(0.5 + 1.2 * (texture(noise, at / 410.0 + TIME * 0.002).x + texture(noise, at.yx / 173.0 - TIME * 0.003).y - 1.0), 0.0, 1.0);
}

float sea_strength(float gusts) {
	return sea_ripple_strength * mix(0.6, 1.25, gusts);
}

// The slope of the ripples at [at], where they have this [strength].
vec2 sea_ripples_at(sampler2D noise, vec2 at, float strength) {
	vec2 slope = 0.8 * (sea_ripple(noise, at, 23.0, vec2(1.1, 0.5)) + sea_ripple(noise, at.yx + 5.0, 17.0, vec2(-0.5, 0.9)).yx);
	slope += 0.7 * (sea_ripple(noise, at + 3.0, 6.1, vec2(0.7, 0.1)) + sea_ripple(noise, at.yx, 4.7, vec2(0.45, -0.4)).yx);
	slope += 0.5 * sea_ripple(noise, at, 1.7, vec2(0.3, 0.25));
	return slope * strength;
}

// What a pixel of [grain] metres of water cannot show of the ripples makes the water rougher.
float sea_roughness(float strength, float grain) {
	float lost = smoothstep(0.02, 1.2, grain);
	return sqrt(sqrt(pow(sea_smoothest, 4.0) + 0.25 * strength * strength * lost));
}

// The normal of water with this [slope], as one sees it from the way [to_eye].
vec3 sea_normal(vec2 slope, float strength, vec3 to_eye) {
	// Of waves seen from the side, one sees mostly the slopes that face the eye.
	vec3 normal = normalize(vec3(-slope.x, 1.0, -slope.y) + vec3(to_eye.x, 0.0, to_eye.z) * strength * 0.3 * smoothstep(0.3, 0.0, to_eye.y));
	// What it mirrors is the sky, never what is under the water.
	vec3 mirror = reflect(-to_eye, normal);
	mirror.y = max(mirror.y, 0.03);
	return normalize(normalize(mirror) + to_eye);
}
