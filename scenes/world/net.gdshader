// A net that hangs somewhere (#500; docs/design/plots.md, "Over the water"): cord knotted into squares that stand on a corner. One sees through it. From farther off, where a cord is thinner than a pixel, it is a
// veil that is as dense as they were together, so nothing of it flickers.
//
// COLOR.rgb is its colour, as one sees it; UV where on the net it is, in metres; UV2.x how many metres the place moves in a strong wind.
shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled, specular_disabled;

#include "res://scenes/shaders/painterly_light.gdshaderinc"

// Metres from knot to knot, and how thick the cord is against that.
uniform float mesh = 0.055;
uniform float cord : hint_range(0.0, 1.0) = 0.22;
uniform vec2 wind_way = vec2(0.86, 0.5);

global uniform float wind_bends;

varying vec3 own;

void vertex() {
	vec3 place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sky_open = canopy_open(place);
	float slow = TIME * 1.1 - dot(place.xz, wind_way) * 0.5;
	vec2 bend = wind_way * (0.3 + 0.5 * sin(slow) + 0.2 * sin(2.3 * slow + 1.7 * VERTEX.y)) * UV2.x * wind_bends;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(bend.x, 0.0, bend.y, 0.0)).xyz;
	own = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	vec2 on = vec2(UV.x + UV.y, UV.x - UV.y) / (1.414 * mesh);
	vec2 wide = max(fwidth(on), 1e-4);
	vec2 away = 0.5 - abs(fract(on) - 0.5);
	// How much of the pixel each of the two cords covers.
	vec2 covers = clamp((cord * 0.5 + wide * 0.5 - away) / wide, 0.0, 1.0) * min(vec2(1.0), cord / wide + 0.5);
	covers = mix(covers, vec2(cord), smoothstep(0.45, 1.0, wide));
	ALBEDO = own;
	ALPHA = 1.0 - (1.0 - covers.x) * (1.0 - covers.y);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = 1.0;
	AO = sky_open;
}

void light() {
	vec3 light = painterly_light(LIGHT_COLOR, LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT);
	// Round cord is lit from whichever side the light comes.
	DIFFUSE_LIGHT += light * painterly_shadow(ATTENUATION, LIGHT_IS_DIRECTIONAL, FRAGCOORD) * (0.35 + 0.3 * abs(dot(NORMAL, LIGHT)));
	DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL);
}
