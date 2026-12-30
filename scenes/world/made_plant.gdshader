// The plants of the resting places that are of a piece with their colours (#465; docs/design/trees-and-foliage.md, "The resting places"): the weathervane thistle and the kettle gourd, in the light that
// everything shares.
//
// COLOR.rgb is the colour of the place, as one sees it, and COLOR.a how much light comes through it from behind; UV what the grain goes by, in metres; UV2.x how many metres the place moves in a strong wind, and
// UV2.y how much sky it sees. Both sides are seen. It stands as a node of its own, and is not listed.
shader_type spatial;
render_mode cull_disabled;

#include "res://scenes/shaders/painterly_light.gdshaderinc"
#include "res://scenes/shaders/rain.gdshaderinc"

uniform sampler2D grain_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// How much darker and lighter the grain makes it, and how many times it goes in a metre.
uniform float grain : hint_range(0.0, 2.0) = 0.6;
uniform float grain_size = 2.6;
uniform float roughness : hint_range(0.0, 1.0) = 0.62;
uniform float mirror : hint_range(0.0, 1.0) = 0.3;
uniform vec4 backlight_color : source_color = vec4(1.0, 0.95, 0.6, 1.0);
uniform float backlight_strength : hint_range(0.0, 1.0) = 0.7;
uniform vec2 wind_way = vec2(0.86, 0.5);

global uniform float wind_bends;

varying float mirrored;
varying vec3 flat_side;
varying vec3 own;
varying float through;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sky_open = canopy_open(place);
	float slow = TIME * 1.3 - dot(root.xz, wind_way) * 0.3 + 1.7 * VERTEX.y;
	float sway = 0.3 + 0.5 * sin(slow) + 0.25 * sin(2.7 * slow + 9.0 * UV.x);
	vec2 bend = wind_way * sway * UV2.x * wind_bends;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(bend.x, -0.3 * length(bend), bend.y, 0.0)).xyz;
	own = pow(COLOR.rgb, vec3(2.2));
	through = COLOR.a;
}

void fragment() {
	float broad = texture(grain_texture, UV * 0.4 * grain_size).a - 0.5;
	float fine = texture(grain_texture, UV * 1.7 * grain_size + 0.37).a - 0.5;
	vec3 colour = own * (1.0 + grain * (0.9 * broad + 0.7 * fine));
	vec3 facing = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float wet = rain_state.x * smoothstep(-0.3, 0.4, facing.y);
	ALBEDO = colour * mix(1.0, 0.78, wet);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	vec3 side = cross(dFdx(VERTEX), dFdy(VERTEX));
	flat_side = side / max(length(side), 1e-9);
	ROUGHNESS = mix(roughness + 0.25 * fine, 0.32, wet);
	mirrored = mirror * mix(0.4, 1.0, UV2.y);
	SPECULAR = mirrored;
	AO = sky_open * mix(0.45, 1.0, UV2.y);
}

void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	vec3 light = painterly_light(LIGHT_COLOR, LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT);
	vec3 comes = light * painterly_shadow(ATTENUATION, LIGHT_IS_DIRECTIONAL, FRAGCOORD);
	DIFFUSE_LIGHT += comes * painterly_lit(n_dot_l, reach);
	DIFFUSE_LIGHT += mix(comes, light, 0.4) * backlight_color.rgb * backlight_strength * through * clamp(0.2 - n_dot_l, 0.0, 1.0);
	DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL);
	// Only when the light is on the side that one sees: or a petal against the sun is white.
	SPECULAR_LIGHT += smoothstep(0.0, 0.1, dot(flat_side, LIGHT) * dot(flat_side, VIEW)) * light * painterly_glint(ATTENUATION, LIGHT_IS_DIRECTIONAL)
			* painterly_highlight(NORMAL, LIGHT, VIEW, ROUGHNESS, vec3(0.16 * mirrored * mirrored));
}
