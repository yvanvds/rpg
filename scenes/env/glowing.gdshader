// What falls and gives light of its own (#388; docs/design/sky-and-weather.md, "Magical weather"): the motes of a dust fall and the sparks of
// ember rain, one square for each. As falling.gdshader each has a place in a box that goes along with the eye, and those under a roof or
// below water, which "tops" has (OpenSky), are left out. scripts/world/falling_weather.gd makes the mesh.
//
// VERTEX: its place in the box, 0 to 1. UV: the corner. UV2: its chance.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, skip_vertex_transform, shadows_disabled;

uniform vec3 box = vec3(18.0, 12.0, 18.0);
uniform vec3 fallen = vec3(0.0);
uniform vec3 fallen_fast = vec3(0.0);
// The same for those that warm air carries up, and the share of all that these are.
uniform vec3 risen = vec3(0.0);
uniform float rises : hint_range(0.0, 1.0) = 0.0;
// The way it goes, in m/s, and for how many seconds of that way one is drawn out.
uniform vec3 way = vec3(0.0, -0.2, 0.0);
uniform vec3 way_up = vec3(0.0, 0.8, 0.0);
uniform float drawn_out = 0.0;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
// How bright they are.
uniform vec3 light = vec3(1.0);
uniform vec3 colour : source_color = vec3(1.0, 0.8, 0.5);
uniform vec3 other_colour : source_color = vec3(1.0, 0.8, 0.5);
// Metres that one is wide, from its middle, and how many times as wide the light round it is.
uniform vec2 size = vec2(0.006, 0.0);
uniform float halo = 6.0;
// Metres that they go to and fro, and how fast.
uniform float sways = 0.5;
uniform float sways_fast = 0.4;
// 0 for a light that swells and fades slowly, to 1 for one that flickers, and goes out on the way.
uniform float flickers : hint_range(0.0, 1.0) = 0.0;
// Nearer to the eye than this they are left out: the smaller ones are there.
uniform float from = 0.4;
uniform float time = 0.0;
uniform highp sampler2D tops : repeat_enable, filter_nearest;

varying flat vec3 v_light;
varying flat float v_core;
varying flat float v_long;

void vertex() {
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	bool up = fract(UV2.y * 17.0) < rises;
	vec3 went = up ? risen : (UV2.y < 0.5 ? fallen : fallen_fast);
	vec3 from_eye = mod(VERTEX * box + went - eye + 0.5 * box, box) - 0.5 * box;
	vec3 at = eye + from_eye;
	float chance = fract(UV2.x * 57.0);
	float phase = UV2.y * 43.0;
	float pace = sways_fast * mix(0.7, 1.4, chance);
	// Two slow turns through each other: now and then one hangs still, or goes up a little.
	at += sways * vec3(sin(pace * time + phase) + 0.5 * sin(2.3 * pace * time + 1.7 * phase), 0.45 * sin(1.4 * pace * time + 2.9 * phase),
			cos(1.2 * pace * time + 1.9 * phase) + 0.5 * cos(1.9 * pace * time + 0.6 * phase));
	float away = length(at - eye);
	vec3 off = abs(at - eye);
	// Farther away than it knows the tops, they are over the ground as it is there.
	float top = max(off.x, off.z) < 31.0 ? texelFetch(tops, ivec2(mod(floor(at.xz), 64.0)), 0).r : -1e5;

	float slow = 0.6 + 0.4 * sin(time * mix(0.5, 1.4, chance) + phase);
	float quick = 0.55 + 0.45 * sin(time * mix(9.0, 23.0, chance) + phase);
	// A spark lives for a moment, and another comes elsewhere.
	float lives = fract(time * mix(0.45, 1.0, chance) + phase);
	quick *= smoothstep(0.0, 0.08, lives) * (1.0 - smoothstep(0.35, 0.8, lives));
	// Never narrower than a pixel, but fainter then.
	float pixel = 2.0 * away / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float wide = size.x * mix(0.6, 1.5, chance * chance);
	float shown = max(wide, 0.7 * pixel);
	vec3 edge = abs(from_eye) / box;
	float seen = min(wide * wide / (shown * shown), 1.0) * (1.0 - smoothstep(0.36, 0.5, max(edge.x, max(edge.y, edge.z)))) * smoothstep(from, 2.0 * from + 0.6, away);
	// It lights up as it touches the ground, and goes out.
	seen *= smoothstep(top - 0.02, top + 0.12, at.y);
	if (UV2.x > amount || at.y < top) {
		seen = 0.0;
	}
	// A spark is brightest as it comes, and red as it goes out.
	float which = mix(smoothstep(0.4, 0.9, fract(UV2.y * 91.0)), 1.0 - smoothstep(0.05, 0.6, lives), flickers);
	v_light = light * mix(colour, other_colour, which) * mix(slow, quick, flickers) * seen;
	v_core = 1.0 / halo;
	vec3 view = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	float round_it = shown * halo;
	vec3 goes = (up ? way_up : way) + sways * sways_fast * vec3(cos(pace * time + phase), 0.0, -sin(1.2 * pace * time + 1.9 * phase));
	vec2 along = (VIEW_MATRIX * vec4(goes, 0.0)).xy * drawn_out * 0.5;
	v_long = length(along) / round_it;
	along = v_long > 1e-3 ? normalize(along) : vec2(0.0, 1.0);
	view.xy += (vec2(along.y, -along.x) * UV.x + along * UV.y * (1.0 + v_long)) * round_it * step(1e-5, seen);
	VERTEX = view;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float far = length(vec2(UV.x, max(abs(UV.y) * (1.0 + v_long) - v_long, 0.0)));
	// What is drawn out is thin and faint behind, and brightest before.
	float before = mix(1.0, smoothstep(-1.0, 0.9, UV.y), clamp(v_long, 0.0, 1.0));
	float thin = v_core * mix(0.3, 1.0, before);
	float core = smoothstep(1.4 * thin, 0.5 * thin, far) * mix(0.15, 1.0, before * before);
	float round_it = max(1.0 - far, 0.0);
	round_it *= round_it * round_it * before;
	// Nearly white in the middle, and its colour in the light round it.
	vec3 middle = mix(v_light, vec3(max(v_light.r, max(v_light.g, v_light.b))), 0.2 * (1.0 - 0.8 * flickers));
	ALBEDO = middle * core + v_light * round_it * 0.16;
	// Before a bright sky or snow it can't add much: there its middle covers what is behind it.
	ALPHA = 0.6 * core * min(max(v_light.r, v_light.g), 1.0);
	PREMUL_ALPHA_FACTOR = 1.0;
}
