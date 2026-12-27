// The top of the cloud that fills the valleys on some mornings (#386; docs/design/sky-and-weather.md), on one mesh over the
// whole land, which stands as high as the valley under it is full. It hides the ground the more, the deeper that lies under
// it, so its shore has no line. Who is in it sees nothing of it: LowClouds has mist round them instead.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

// How high it stands (r), and how much of a cloud there is (g), at places of [land] (x, z, and its size).
uniform sampler2D levels : filter_linear, repeat_disable;
uniform vec4 land;
uniform sampler3D billows : filter_linear, repeat_enable;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform float much : hint_range(0.0, 1.0) = 0.0;
uniform float inside : hint_range(0.0, 1.0) = 0.0;
uniform vec2 drifted = vec2(0.0);
uniform vec3 light = vec3(1.0);
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_light = vec3(0.0);
// Metres of cloud that hide two thirds of what is under them.
uniform float hides = 13.0;

varying vec3 v_place;
varying float v_much;

// How high its billows are, in metres round its level.
float billow(vec2 at) {
	at -= 0.12 * drifted;
	return 9.0 - 20.0 * textureLod(billows, vec3(at.x, 0.05 * (drifted.x + drifted.y), at.y) / 900.0, 0.0).r
			- 9.0 * textureLod(billows, vec3(at.x, 0.1 * (drifted.x + drifted.y), at.y) / 260.0, 0.0).r;
}

void vertex() {
	v_place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 there = textureLod(levels, (v_place.xz - land.xy) / land.zw, 0.0).rg;
	v_place.y = there.r;
	v_much = there.g;
	VERTEX = (VIEW_MATRIX * vec4(v_place, 1.0)).xyz;
}

void fragment() {
	float whole = v_much * much;
	if (whole < 0.01) {
		discard;
	}
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, max(textureLod(depth_texture, SCREEN_UV, 0.0).r, 1e-7), 1.0);
	float path = length(behind.xyz / behind.w) - length(VERTEX);
	vec3 way = normalize(v_place - INV_VIEW_MATRIX[3].xyz);
	float here = billow(v_place.xz);
	// As if its surface were higher or lower there.
	path += here / max(-way.y, 0.12) - 14.0 * (1.0 - whole) / max(-way.y, 0.12);
	float seen = 1.0 - exp(-max(path, 0.0) / hides);
	vec2 rises = vec2(billow(v_place.xz + vec2(30.0, 0.0)) - here, billow(v_place.xz + vec2(0.0, 30.0)) - here) / 30.0;
	vec3 up = normalize(vec3(-rises.x * 2.0, 1.0, -rises.y * 2.0));
	float ahead = pow(max(dot(way, to_sun), 0.0), 6.0);
	ALBEDO = light * (0.86 + 0.012 * here) + sun_light * (0.32 * (dot(up, to_sun) - to_sun.y) + 0.35 * ahead);
	ALPHA = seen * smoothstep(0.02, 0.35, whole) * (1.0 - inside) * smoothstep(5.0, 60.0, length(VERTEX));
}
