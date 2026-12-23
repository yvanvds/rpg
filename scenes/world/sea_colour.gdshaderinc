// The colour of the sea's water, for the sea itself (sea.gdshader) and for the mouth of a
// river, whose water becomes the sea's (water.gdshader, #288).

group_uniforms sea_colour;
uniform vec3 sea_deep_color : source_color = vec3(0.06, 0.2, 0.3);
uniform vec3 sea_shallow_color : source_color = vec3(0.16, 0.46, 0.48);
// How much of the light a metre of water takes: red, green, blue.
uniform vec3 sea_absorbs = vec3(0.85, 0.36, 0.3);
// And how much of all of it the water scatters back.
uniform float sea_murk : hint_range(0.0, 2.0) = 0.12;
// Metres of depth where the colour is mostly the deep one.
uniform float sea_deep_at : hint_range(0.1, 40.0) = 7.0;
group_uniforms;

// The part of the light that comes up through [below] metres of water, to an eye in the
// direction [to_eye].
vec3 sea_through(float below, vec3 to_eye) {
	// The light goes down through water steeper than one looks along it.
	float down = sqrt(1.0 - (1.0 - to_eye.y * to_eye.y) / (1.33 * 1.33));
	return exp(-(sea_absorbs + sea_murk) * below / down);
}

// The colour of the water itself, over a bottom at [below] metres.
vec3 sea_water(float below) {
	return mix(sea_shallow_color, sea_deep_color, 1.0 - exp(-below / sea_deep_at));
}
