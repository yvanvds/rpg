#[compute]
#version 450
// Halves a piece of the map of the tracks (tracks.glsl) for its next mipmap, so that tracks far away don't flicker.

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 0, r16f) uniform restrict readonly image2D larger;
layout(set = 0, binding = 1, r16f) uniform restrict writeonly image2D smaller;

layout(push_constant, std430) uniform Work {
	// In texels of the smaller one, as in tracks.glsl.
	ivec2 from;
	ivec2 size;
} work;

void main() {
	ivec2 local = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(local, work.size))) {
		return;
	}
	ivec2 texel = (work.from + local) & (imageSize(smaller) - 1);
	ivec2 first = 2 * texel;
	float sum = imageLoad(larger, first).r + imageLoad(larger, first + ivec2(1, 0)).r
			+ imageLoad(larger, first + ivec2(0, 1)).r + imageLoad(larger, first + ivec2(1, 1)).r;
	imageStore(smaller, texel, vec4(0.25 * sum));
}
