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

// How many metres down a metre through the water goes, to an eye in the direction [to_eye]:
// the light goes down through water steeper than one looks along it.
float sea_down(vec3 to_eye) {
	return sqrt(1.0 - (1.0 - to_eye.y * to_eye.y) / (1.33 * 1.33));
}

// The depth of the water, where the height maps say [mapped] metres and one sees something
// [path] metres on behind it. The ground is drawn in triangles, which lie some centimetres off
// the maps: enough to give the edge of the water steps. So where one sees the ground close
// behind the water, it is that ground that counts.
float sea_depth(float mapped, float path, vec3 to_eye) {
	return mapped + clamp(path * to_eye.y - mapped, -0.25, 0.25) * smoothstep(8.0, 2.0, path);
}

// The metres of water over what one sees through it (#292): over the bottom right below, which
// is [depth] deep. What one sees straight behind the water, [path] metres on, can be much
// farther out, and nearer than the bottom only where something stands in the water.
float sea_below(float depth, float path, vec3 to_eye) {
	return max(min(depth, path * sea_down(to_eye)), 0.0);
}

// The part of the light that comes up through [below] metres of water, to an eye in the
// direction [to_eye].
vec3 sea_through(float below, vec3 to_eye) {
	return exp(-(sea_absorbs + sea_murk) * below / sea_down(to_eye));
}

// The colour of the water itself, over a bottom at [below] metres.
vec3 sea_water(float below) {
	return mix(sea_shallow_color, sea_deep_color, 1.0 - exp(-below / sea_deep_at));
}
