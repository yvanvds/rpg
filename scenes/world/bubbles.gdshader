// What comes out of the tap of the water tree of the Nearly Garden (#466; docs/design/trees-and-foliage.md, "The Nearly Garden"): bubbles, that swell at its mouth, let go, wobble up through the crown and are gone. Each is
// a card that turns to the camera.
//
// UV is -1 to 1 over the card, the corners of which all lie at the mouth of the tap; UV2.y a chance.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

global uniform float wind_bends;
global uniform float twilight;
uniform vec2 wind_way = vec2(0.86, 0.5);
// Seconds that one lives, how high it gets then, in metres, and how large they are, to one side.
uniform float lives = 7.5;
uniform float rises = 4.6;
uniform vec2 sizes = vec2(0.028, 0.12);
uniform vec4 sky : source_color = vec4(0.8, 0.9, 1.0, 1.0);
uniform vec4 at_night : source_color = vec4(0.12, 0.15, 0.22, 1.0);

varying flat float lot;
varying flat float strong;

float chance_of(float number) {
	return fract(sin(number * 127.1 + 3.7) * 43758.5453);
}

void vertex() {
	float along = TIME / lives * mix(0.85, 1.2, UV2.y) + 19.0 * UV2.y;
	float turn = floor(along);
	float age = fract(along);
	lot = chance_of(turn + 91.0 * UV2.y);
	float other = chance_of(turn + 37.0 * UV2.y + 5.0);
	// At first it hangs on the tap, and grows.
	float grown = smoothstep(0.0, 0.09, age);
	float free = max(age - 0.09, 0.0) / 0.91;
	float wide = mix(sizes.x, sizes.y, lot * lot) * (0.15 + 0.85 * grown);
	vec3 place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	place.y -= wide * (1.0 - smoothstep(0.0, 0.05, free));
	place.y += rises * (free - 0.03 * (1.0 - exp(-12.0 * free))) * mix(0.75, 1.1, other);
	float bends = 6.0 * free + 40.0 * lot;
	// Away from the trunk, or they would go into it.
	vec3 ahead = normalize((MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
	vec3 aside = vec3(ahead.z, 0.0, -ahead.x);
	place += ahead * (0.5 * sqrt(free) * mix(0.3, 1.3, other) + 0.06 * sin(1.7 * bends)) + aside * ((lot - 0.5) * 1.3 * free + 0.07 * sin(bends));
	place.xz += wind_way * wind_bends * 0.9 * free * free;
	// And each bursts somewhere on the way.
	strong = (1.0 - step(mix(0.45, 0.98, other), age)) * step(0.004, age);
	float wobble = 0.07 * sin(TIME * 7.0 + 30.0 * lot) * smoothstep(0.0, 0.1, free);
	place += (INV_VIEW_MATRIX[0].xyz * UV.x * (1.0 + wobble) + INV_VIEW_MATRIX[1].xyz * UV.y * (1.0 - wobble)) * wide;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(place, 1.0);
	if (strong <= 0.0) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	}
}

void fragment() {
	float far = length(UV);
	float inside = smoothstep(1.0, 0.94, far);
	float rim = pow(clamp(far, 0.0, 1.0), 3.5);
	// Colours that swim over it, as on soap.
	float film = 5.0 * far + 2.0 * UV.y + 1.4 * sin(2.0 * UV.x + TIME * 0.8 + 20.0 * lot) + TIME * 0.35;
	vec3 colours = 0.55 + 0.45 * cos(film * vec3(1.0, 1.0, 1.0) + vec3(0.0, 2.1, 4.2));
	// The sky in it, above, and once more small and upside down below.
	float window = smoothstep(0.34, 0.16, length((UV - vec2(-0.38, 0.45)) * vec2(1.0, 1.5)));
	float below = 0.45 * smoothstep(0.2, 0.08, length((UV - vec2(0.42, -0.5)) * vec2(1.0, 1.4)));
	vec3 light = mix(at_night.rgb, sky.rgb, twilight);
	ALBEDO = light * mix(colours * 1.15, vec3(1.25), clamp(window + below, 0.0, 1.0));
	ALPHA = inside * clamp(0.07 + 0.62 * rim + 0.85 * window + 0.6 * below, 0.0, 1.0);
}
