// Rain and snow farther away than one tells the drops apart (#387; docs/design/sky-and-weather.md, "What falls"): sheets with many of them
// each, that go along as falling.gdshader has it. The wind drives them in curtains.
//
// VERTEX: its place in the box, 0 to 1. UV: the corner. UV2: its chance.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, skip_vertex_transform, shadows_disabled;

uniform vec3 box = vec3(100.0, 30.0, 100.0);
uniform vec3 fallen = vec3(0.0);
uniform vec3 fallen_fast = vec3(0.0);
// How far the wind has taken the curtains (x, z).
uniform vec2 blown = vec2(0.0);
uniform vec3 way = vec3(0.0, -8.0, 0.0);
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 light = vec3(1.0);
uniform float thick : hint_range(0.0, 1.0) = 0.2;
// How much the wind gathers it in curtains.
uniform float curtains : hint_range(0.0, 1.0) = 1.0;
// Metres wide and high of a sheet, and of the squares in it that have a drop each.
uniform float sheet = 8.0;
uniform vec2 cell = vec2(0.12, 0.9);
// How much of its square a drop takes, from its middle.
uniform vec2 drop = vec2(0.15, 0.35);
uniform highp sampler2D tops : repeat_enable, filter_nearest;

varying flat float v_much;
varying flat float v_lot;
varying vec3 v_at;

float lot(vec2 at) {
	vec3 p = fract(vec3(at.xyx) * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float lumps(vec2 at) {
	vec2 corner = floor(at);
	vec2 part = smoothstep(0.0, 1.0, at - corner);
	return mix(mix(lot(corner), lot(corner + vec2(1.0, 0.0)), part.x), mix(lot(corner + vec2(0.0, 1.0)), lot(corner + vec2(1.0, 1.0)), part.x), part.y);
}

void vertex() {
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 went = UV2.y < 0.5 ? fallen : fallen_fast;
	vec3 from_eye = mod(VERTEX * box + went - eye + 0.5 * box, box) - 0.5 * box;
	vec3 at = eye + from_eye;
	float away = length(from_eye);
	vec3 axis = normalize(way);
	vec3 aside = normalize(cross(axis, from_eye) + vec3(1e-5, 0.0, 0.0));
	vec3 edge = abs(from_eye) / box;
	float curtain = smoothstep(0.25, 0.75, lumps((at.xz - blown) / 19.0));
	v_much = thick * mix(1.0, mix(0.35, 1.0, curtain), curtains) * (1.0 - smoothstep(0.34, 0.5, max(edge.x, max(edge.y, edge.z)))) * smoothstep(8.0, 16.0, away) * step(UV2.x, amount);
	v_lot = UV2.y;
	at += (aside * UV.x - axis * UV.y) * 0.5 * sheet * step(1e-4, v_much);
	v_at = at;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 at = 0.5 * UV * sheet / cell + 91.0 * v_lot;
	float drops = 0.0;
	for (int i = 0; i < 3; i++) {
		// Each column has its own height, and each square its own place for the drop, or none.
		at.y += 7.7 * lot(vec2(floor(at.x), float(i) + 100.0 * v_lot));
		vec2 square = floor(at);
		vec2 chance = vec2(lot(square + 3.1), lot(square.yx + 7.9));
		vec2 round_it = drop * mix(0.7, 1.3, chance.y);
		// Never narrower than a pixel, but thinner then.
		vec2 shown = max(round_it, 0.8 * fwidth(0.5 * UV * sheet / cell));
		vec2 off = (at - square - mix(shown, 1.0 - shown, chance)) / shown;
		drops += smoothstep(1.0, 0.2, dot(off, off)) * step(0.45, lot(square + 11.7)) * (round_it.x * round_it.y) / (shown.x * shown.y);
		at = vec2(at.x * 1.31 + 5.3, at.y * 1.17 + 2.9);
	}
	// What is under a roof near by is left out here too.
	vec2 away = abs(v_at.xz - INV_VIEW_MATRIX[3].xz);
	float open = max(away.x, away.y) > 30.0 ? 1.0 : step(texelFetch(tops, ivec2(mod(floor(v_at.xz), 64.0)), 0).r, v_at.y);
	ALBEDO = light;
	ALPHA = v_much * open * min(drops, 1.0) * (1.0 - smoothstep(0.1, 1.0, dot(UV, UV)));
}
