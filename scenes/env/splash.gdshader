// Where drops hit the ground, a stone or a roof near the eye (#387; docs/design/sky-and-weather.md, "What falls"): a small crown of
// water, there for a moment, and then another one elsewhere. On water it is small: that has rings (rain.gdshaderinc).
//
// UV: the corner. UV2: its chance.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, skip_vertex_transform, shadows_disabled;

uniform float reach = 11.0;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 light = vec3(1.0);
uniform float thick : hint_range(0.0, 1.0) = 0.5;
uniform float time = 0.0;
uniform highp sampler2D tops : repeat_enable, filter_nearest;

const float LASTS = 0.22;

varying flat float v_much;
varying flat float v_age;
varying flat float v_lot;

vec3 lot(vec3 cell) {
	vec3 p = fract(cell * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

vec2 top(vec2 cell) {
	return texelFetch(tops, ivec2(mod(cell, 64.0)), 0).rg;
}

void vertex() {
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	float turn = time / LASTS + UV2.y * 7.0;
	vec3 chance = lot(vec3(1000.0 * UV2, mod(floor(turn), 997.0)));
	v_age = fract(turn);
	v_lot = chance.z;
	vec2 from_eye = mod(chance.xy * 2.0 * reach - eye.xz + reach, 2.0 * reach) - reach;
	vec2 at = eye.xz + from_eye;
	// Between the places that are known: at an edge there is none.
	vec2 corner = floor(at - 0.5);
	vec2 part = at - 0.5 - corner;
	vec2 a = top(corner), b = top(corner + vec2(1.0, 0.0)), c = top(corner + vec2(0.0, 1.0)), d = top(corner + vec2(1.0, 1.0));
	float high = mix(mix(a.x, b.x, part.x), mix(c.x, d.x, part.x), part.y);
	float uneven = max(max(a.x, b.x), max(c.x, d.x)) - min(min(a.x, b.x), min(c.x, d.x));
	float away = length(vec3(at.x, high, at.y) - eye);
	bool there = UV2.x < amount && uneven < 1.2 && high > -5000.0;
	v_much = there ? thick * (1.0 - smoothstep(0.6 * reach, reach, away)) * (1.0 - v_age) : 0.0;
	float size = v_much > 0.0 ? mix(0.03, 0.055, chance.z) * mix(1.0, 0.6, a.y) : 0.0;
	vec3 place = vec3(at.x, high, at.y) + INV_VIEW_MATRIX[0].xyz * UV.x * size + vec3(0.0, 1.0, 0.0) * (0.5 + 0.5 * UV.y) * 1.3 * size;
	VERTEX = (VIEW_MATRIX * vec4(place, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 at = vec2(UV.x, 0.5 + 0.5 * UV.y);
	float front = (length(at) - mix(0.25, 0.85, v_age)) / 0.16;
	float parts = 0.55 + 0.45 * sin(9.0 * atan(at.x, at.y) + 40.0 * v_lot);
	ALBEDO = light;
	ALPHA = v_much * exp(-front * front) * parts;
}
