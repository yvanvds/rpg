// What shimmers in the arch of a gatetree at night (#455; docs/design/trees-and-foliage.md, "The trees that aren't of this earth"): faint threads of light along the wood and sparks that drift up between them.
// One sees it only from near by. UV says how far a place is from the wood, in metres, and how high it is.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

global uniform float twilight;
uniform vec4 colour : source_color = vec4(0.5, 0.72, 1.0, 1.0);
uniform vec4 colour_deep : source_color = vec4(0.72, 0.55, 1.0, 1.0);
uniform float strength : hint_range(0.0, 4.0) = 0.8;
// Metres from the wood to where hardly anything is left of it.
uniform float reach = 0.75;
// Metres from the camera within which one sees all of it, and none from.
uniform vec2 near = vec2(9.0, 20.0);

varying flat float shows;
varying float away;

void vertex() {
	vec3 place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	away = length(CAMERA_POSITION_WORLD - place);
	shows = (1.0 - smoothstep(0.05, 0.6, twilight)) * (1.0 - smoothstep(near.x, near.y, length(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz - vec3(0.0, 1.5, 0.0))));
	if (shows <= 0.002) {
		VERTEX = vec3(0.0);
	}
}

float wave(vec2 at) {
	return sin(at.x) * 0.5 + sin(at.x * 0.6 + at.y * 1.3 + 1.7) * 0.3 + sin(at.y * 2.1 - at.x * 1.7) * 0.2;
}

// Sparks in squares of [size] metres that drift up, each with a time of its own.
float sparks(vec2 at, float size) {
	at = at / size + vec2(0.35 * sin(TIME * 0.3 + at.y * 2.0), -TIME * 0.35);
	vec2 square = floor(at);
	vec3 chance = fract(sin(vec3(dot(square, vec2(127.1, 311.7)), dot(square, vec2(269.5, 183.3)), dot(square, vec2(419.2, 371.9)))) * 43758.5453);
	float far = length(fract(at) - 0.2 - 0.6 * chance.xy);
	return smoothstep(0.2, 0.0, far) * pow(max(sin(TIME * (0.7 + chance.z) + chance.x * 40.0), 0.0), 3.0) * step(0.45, chance.y);
}

void fragment() {
	float bends = wave(vec2(UV.y * 1.9 + TIME * 0.21, TIME * 0.17)) + 0.4 * wave(vec2(UV.y * 4.3 - TIME * 0.33, UV.x * 5.0));
	// Threads that come and go along their length, so that nowhere there is a sheet to see.
	float thread = pow(0.5 + 0.5 * sin(UV.x * 24.0 - TIME * 0.7 + 3.0 * bends), 14.0) * smoothstep(0.0, 0.7, wave(vec2(UV.y * 2.3 - TIME * 0.45, UV.x * 4.0 + 2.0)));
	float along = smoothstep(0.0, 0.14, UV.x) * exp(-UV.x * 2.4 / reach);
	float through = smoothstep(0.4, 1.8, away);
	float light = 0.55 * thread + 1.6 * sparks(UV, 0.13) + 1.2 * sparks(UV + 7.3, 0.21) + 0.035;
	ALBEDO = mix(colour.rgb, colour_deep.rgb, clamp(0.5 + 0.5 * bends, 0.0, 1.0)) * strength * shows * through * along * light * smoothstep(-0.05, 0.3, UV.y);
}
