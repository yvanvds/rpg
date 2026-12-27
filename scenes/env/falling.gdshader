// Rain and snow round the eye (#387; docs/design/sky-and-weather.md, "What falls"), one square for each drop or flake.
// scripts/world/falling_weather.gd makes the mesh and says what falls, how fast and how much.
//
// Each has a place in a box that goes along with the eye, and comes back in at the other side: so it stays in the world as one
// walks. Those below what is solid or wet, which "tops" has (OpenSky), are left out.
//
// VERTEX: its place in the box, 0 to 1. UV: the corner. UV2: its chance.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, skip_vertex_transform, shadows_disabled;

uniform vec3 box = vec3(18.0, 12.0, 18.0);
// How far it has come down and gone with the wind, in metres, and the faster ones.
uniform vec3 fallen = vec3(0.0);
uniform vec3 fallen_fast = vec3(0.0);
// The way it goes, in m/s.
uniform vec3 way = vec3(0.0, -8.0, 0.0);
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 light = vec3(1.0);
uniform float thick : hint_range(0.0, 1.0) = 0.4;
// Metres wide and long.
uniform vec2 size = vec2(0.004, 0.3);
// Metres that it sways aside, and the seconds for that.
uniform float sways = 0.0;
uniform float time = 0.0;
uniform highp sampler2D tops : repeat_enable, filter_nearest;

varying float v_much;
varying flat float v_shine;

void vertex() {
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 from_eye = mod(VERTEX * box + (UV2.y < 0.5 ? fallen : fallen_fast) - eye + 0.5 * box, box) - 0.5 * box;
	vec3 at = eye + from_eye;
	float phase = UV2.y * 43.0;
	at.xz += sways * vec2(sin(1.3 * time + phase), cos(1.7 * time + 1.9 * phase));
	float away = length(at - eye);
	float top = texelFetch(tops, ivec2(mod(floor(at.xz), 64.0)), 0).r;

	vec3 axis = normalize(way);
	vec3 aside = normalize(cross(axis, at - eye) + vec3(1e-5, 0.0, 0.0));
	// Never narrower than a pixel, but thinner then.
	float pixel = 2.0 * away / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float wide = size.x * mix(0.6, 1.4, fract(UV2.x * 57.0));
	float shown = max(wide, 0.75 * pixel);
	vec3 edge = abs(from_eye) / box;
	v_much = thick * min(wide / shown, 1.0) * (1.0 - smoothstep(0.36, 0.5, max(edge.x, max(edge.y, edge.z)))) * smoothstep(0.7, 2.6, away);
	// Some are darker than what is behind them, and others lighter.
	v_shine = mix(0.6, 1.15, fract(UV2.y * 91.0));
	if (UV2.x > amount || at.y < top) {
		shown = 0.0;
		v_much = 0.0;
	}
	// Flakes face the eye, and drops lie along their way.
	vec3 along = size.y > size.x ? axis : normalize(cross(aside, at - eye));
	at += aside * UV.x * shown + along * UV.y * (0.5 * size.y * step(1e-6, shown) + shown);
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	ALBEDO = light * v_shine;
	ALPHA = v_much * smoothstep(1.0, 0.35, dot(UV, UV));
}
