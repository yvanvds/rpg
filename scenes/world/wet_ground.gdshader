// The dark spot that spilt water leaves on the ground below the tap of a water tree (#459; docs/design/trees-and-foliage.md, "The trees that mages made"): a box in which what lies there, sand, a stone
// or the foot of a trunk, is darker, uneven at its edge. So it follows the ground, however that lies.
//
// UV and UV2.x say where in the box a corner is, from -1 to 1 but for its height, which is in metres, and UV2.y how wide it is to each side.
shader_type spatial;
render_mode unshaded, blend_mul, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D noise_texture : repeat_enable, filter_linear_mipmap;
// What the ground is multiplied with where it is wettest.
uniform vec4 wet : source_color = vec4(0.62, 0.55, 0.5, 1.0);
// Metres from the camera from which on one sees less of it, and nothing.
uniform vec2 gone = vec2(35.0, 60.0);

varying flat vec3 middle;
varying flat float wide;
varying flat float shows;

void vertex() {
	middle = (MODEL_MATRIX * vec4(VERTEX - vec3(UV.x * UV2.y, UV2.x, UV.y * UV2.y), 1.0)).xyz;
	wide = UV2.y * length(MODEL_MATRIX[0].xyz);
	shows = 1.0 - smoothstep(gone.x, gone.y, length(CAMERA_POSITION_WORLD - middle));
}

void fragment() {
	vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth_texture, SCREEN_UV, 0.0).r, 1.0);
	vec3 off = (INV_VIEW_MATRIX * vec4(seen.xyz / seen.w, 1.0)).xyz - middle;
	vec3 noise = textureLod(noise_texture, (middle.xz + off.xz) * 0.29, 0.0).rgb;
	float dark = 1.0 - smoothstep(0.35, 0.95, length(off.xz) / wide + 0.5 * (noise.r - 0.5) + 0.16 * (noise.g - 0.5));
	// Only what lies on the ground: who stands in it keeps dry knees.
	dark *= smoothstep(-0.45, -0.3, off.y) * (1.0 - smoothstep(0.05, 0.28, off.y));
	ALBEDO = mix(vec3(1.0), wet.rgb, dark * shows);
}
