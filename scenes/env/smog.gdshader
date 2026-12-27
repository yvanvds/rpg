// The brass-coloured smog over Gearhaven (#386; docs/design/sky-and-weather.md): a haze in a box over the town, thick low down
// and in the middle, added up in steps along the line of sight to what is behind it. One can stand in it.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled;

// Half its width, its height, and half its width again, in metres.
uniform vec3 size = vec3(1000.0, 400.0, 1000.0);
uniform sampler3D billows : filter_linear, repeat_enable;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform int steps = 14;
// How thick it is, 0 to 1.
uniform float much : hint_range(0.0, 1.0) = 0.5;
uniform vec2 drifted = vec2(0.0);
uniform vec3 light = vec3(1.0);
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_light = vec3(0.0);
uniform vec3 brass : source_color = vec3(0.8, 0.6, 0.34);
// How much a metre of it hides where it is thickest.
uniform float hides = 0.0032;

varying vec3 v_place;
varying flat vec3 v_middle;

void vertex() {
	v_place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_middle = MODEL_MATRIX[3].xyz;
}

float thick(vec3 at) {
	float high = at.y / size.y + 0.5;
	// The wind takes its top along.
	at.xz -= vec2(0.864, 0.503) * 260.0 * high * high;
	float off = length(at.xz) / size.x;
	float body = (1.0 - smoothstep(0.1, 0.85, off)) * pow(smoothstep(1.0, 0.0, high), 1.5);
	if (body <= 0.0) {
		return 0.0;
	}
	vec3 place = at + v_middle;
	place.xz -= 0.35 * drifted;
	place.y -= 0.12 * (drifted.x + drifted.y);
	float between = 0.65 * textureLod(billows, place / 800.0, 0.0).r + 0.35 * textureLod(billows, place / 270.0, 0.0).r;
	return body * clamp(1.75 - 2.0 * between, 0.0, 1.6);
}

void fragment() {
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 way = normalize(v_place - eye);
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, max(textureLod(depth_texture, SCREEN_UV, 0.0).r, 1e-7), 1.0);
	float far = length(behind.xyz / behind.w);
	vec3 half_size = vec3(size.x, size.y * 0.5, size.z);
	vec3 one = (v_middle - half_size - eye) / way;
	vec3 other = (v_middle + half_size - eye) / way;
	vec3 enters = min(one, other);
	vec3 leaves = max(one, other);
	float from = max(max(enters.x, max(enters.y, enters.z)), 0.0);
	float to = min(min(leaves.x, min(leaves.y, leaves.z)), far);
	if (to <= from) {
		discard;
	}
	float stride = (to - from) / float(steps);
	float chance = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float sum = 0.0;
	for (int i = 0; i < steps; i++) {
		sum += thick(eye + way * (from + stride * (float(i) + chance)) - v_middle);
	}
	float seen = 1.0 - exp(-sum * stride * hides * much);
	float ahead = pow(max(dot(way, to_sun), 0.0), 8.0);
	ALBEDO = brass * (light + 0.6 * ahead * sun_light);
	ALPHA = seen;
}
