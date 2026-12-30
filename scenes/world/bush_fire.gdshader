// The flames and the sparks of the burning bush (#459; docs/design/trees-and-foliage.md, "The trees that mages made"): each is a card that turns to the camera round the upright, and noise that goes
// up through it eats a tongue out of it. Each has its own place in the noise, and takes from three clouds of it at speeds that never come together again: so nothing repeats that one sees.
//
// UV is how many metres a corner is to the side of the middle of its card, and 0 below and 1 above; UV2.x how high the flame is, in metres, or below 0 that it is a spark; UV2.y a chance.
// [burns] is how high they are: the bush can let them rise and sink with it, and FireLight its light (scripts/world/fire_light.gd sets both).
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

global uniform float wind_bends;
global uniform float twilight;
uniform sampler2D noise_texture : repeat_enable, filter_linear_mipmap;
uniform float burns : hint_range(0.0, 2.0) = 1.0;
uniform float strength : hint_range(0.0, 20.0) = 1.7;
// Where it is hottest, in between, and where it goes out.
uniform vec4 hot : source_color = vec4(1.0, 0.8, 0.4, 1.0);
uniform vec4 flame : source_color = vec4(1.0, 0.45, 0.08, 1.0);
uniform vec4 cool : source_color = vec4(0.85, 0.16, 0.02, 1.0);
uniform vec2 wind_way = vec2(0.86, 0.5);

varying flat float chance;
varying flat float high;
varying flat float shows;
varying vec2 on;
varying flat float half_wide;

float chance_of(float number) {
	return fract(sin(number * 127.1 + 3.7) * 43758.5453);
}

void vertex() {
	chance = UV2.y;
	float size = length(MODEL_MATRIX[0].xyz);
	bool spark = UV2.x < 0.0;
	high = abs(UV2.x) * size * burns;
	half_wide = abs(UV.x) * size;
	vec3 foot = (MODEL_MATRIX * vec4(VERTEX - vec3(0.0, UV.y * (spark ? 1.9 : UV2.x), 0.0), 1.0)).xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD - foot;
	float away = length(to_eye);
	vec3 right = normalize(vec3(to_eye.z, 0.0, -to_eye.x));
	shows = smoothstep(0.25, 0.9, away);
	vec3 place;
	if (spark) {
		// It goes up, wavers, and is gone; the next time from another place, and some times there is none.
		float along = TIME * mix(0.3, 0.5, chance) + 13.0 * chance;
		float turn = floor(along);
		along = fract(along);
		vec3 own = vec3(chance_of(turn + 91.0 * chance), chance_of(turn * 1.7 + 53.0 * chance), chance_of(turn * 2.3 + 17.0 * chance));
		place = foot + vec3(own.x - 0.5, 0.0, own.y - 0.5) * 0.7 * size;
		place.y += along * (1.1 + 1.5 * own.z) * burns * size;
		place.xz += wind_way * (0.25 + wind_bends) * along * along * 0.8 + 0.1 * vec2(sin(TIME * 3.1 + 40.0 * own.x), cos(TIME * 2.3 + 40.0 * own.y)) * along;
		shows *= step(own.z, 0.55) * (1.0 - along) * smoothstep(0.0, 0.1, along);
		// Never less than about a pixel.
		half_wide = max(half_wide, 0.0011 * away) * (1.0 - 0.6 * along);
		place += right * sign(UV.x) * half_wide + INV_VIEW_MATRIX[1].xyz * (UV.y * 2.0 - 1.0) * half_wide;
	} else {
		place = foot + right * UV.x * size + vec3(0.0, UV.y * high, 0.0);
		place.xz += wind_way * wind_bends * 0.45 * high * UV.y * UV.y;
		// One that looks down on it sees them stand up less.
		place += normalize(to_eye) * 0.12 * size;
	}
	on = vec2(sign(UV.x), UV.y);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(place, 1.0);
}

void fragment() {
	float far = length(vec2(on.x, on.y * 2.0 - 1.0));
	if (UV2.x < 0.0) {
		float glows = shows * smoothstep(1.0, 0.2, far);
		ALBEDO = flame.rgb * (strength * 2.5 * glows);
		ALPHA = 0.0;
	} else {
		// In metres, so that small flames are as fine as large ones.
		vec2 at = vec2(on.x * half_wide, on.y * high);
		float up = on.y;
		float own = 17.0 * chance;
		float t = TIME;
		// It sways from its foot up, slowly, and shivers.
		float sways = textureLod(noise_texture, vec2(own, 0.23 * at.y - 0.31 * t), 0.0).r - 0.5;
		float shivers = textureLod(noise_texture, vec2(0.5 * at.x - own, 0.7 * at.y - 0.83 * t), 0.0).g - 0.5;
		at.x += (0.62 * sways * up + 0.3 * shivers * sqrt(up)) * half_wide * 1.7;
		// How high it reaches just now.
		float reaches = mix(0.55, 1.0, textureLod(noise_texture, vec2(own + 0.37, 0.29 * t + own), 0.0).r);
		float to_top = up / reaches;
		float narrow = half_wide * 0.82 * pow(max(1.0 - to_top, 0.0), 0.62) * smoothstep(-0.12, 0.16, up);
		float body = 1.0 - abs(at.x) / max(narrow, 0.002);
		float billows = texture(noise_texture, vec2(1.15 * at.x + own, 0.62 * at.y - 0.97 * t)).r;
		float threads = texture(noise_texture, vec2(2.3 * at.x - own, 0.9 * at.y - 1.43 * t)).b;
		float eaten = mix(billows, threads, 0.42);
		float heat = clamp(body, -1.0, 1.0) + 0.62 - 0.75 * to_top - 1.25 * eaten * mix(0.45, 1.0, to_top);
		float there = smoothstep(0.0, 0.32, heat) * smoothstep(0.0, 0.1, up) * shows;
		vec3 colour = mix(cool.rgb, flame.rgb, smoothstep(0.02, 0.38, heat));
		colour = mix(colour, hot.rgb, smoothstep(0.35, 0.95, heat));
		// Against the sun it has to be brighter to be seen, and it covers a little of what is behind it.
		ALBEDO = colour * there * strength * mix(0.75, 1.5, twilight) * mix(0.45, 1.0, smoothstep(0.0, 0.7, heat));
		ALPHA = there * 0.5;
	}
}
