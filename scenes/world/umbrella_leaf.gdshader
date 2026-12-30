// The leaves of an umbrella tree (#463; docs/design/trees-and-foliage.md, "The trees by the roads"): each a fan with folds that turns where it hangs on the trunk. While it is dry they hang down along the
// trunk, folded; when it rains they come up and spread to a roof, each at its own moment. scripts/world/umbrella_tree.gd says how far they are.
//
// UV is where a corner is on its leaf, from side to side (-1 to 1) and outwards (0 to 1); CUSTOM0 where the leaf turns and which way it grows, as an angle; CUSTOM1 how long it is, how far it goes to each side,
// as an angle, a chance, and how far it droops.
shader_type spatial;
render_mode cull_disabled;

#include "res://scenes/shaders/painterly_light.gdshaderinc"
#include "res://scenes/shaders/rain.gdshaderinc"

uniform vec4 above_colour : source_color = vec4(0.2, 0.33, 0.13, 1.0);
uniform vec4 below_colour : source_color = vec4(0.36, 0.46, 0.22, 1.0);
uniform vec4 vein : source_color = vec4(0.62, 0.62, 0.34, 1.0);
uniform vec4 edge : source_color = vec4(0.5, 0.33, 0.14, 1.0);
// Light through it, from behind.
uniform vec4 backlight_color : source_color = vec4(0.75, 0.95, 0.35, 1.0);
uniform float backlight_strength : hint_range(0.0, 1.0) = 0.6;
uniform sampler2D grain_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float folds = 4.0;
uniform vec2 wind_way = vec2(0.86, 0.5);

// How far the tree is open, 0 to 1.
instance uniform float open : hint_range(0.0, 1.0) = 0.0;
global uniform float wind_bends;

varying flat vec4 leaf;
varying float spread;
varying float mirrored;
// Which way the leaf itself faces, whatever its normals say.
varying vec3 flat_side;

// How far that leaf turned up, and how far it is spread: it comes up first.
vec2 opened(float chance) {
	float done = clamp((open - 0.3 * chance) / 0.7, 0.0, 1.0);
	return vec2(smoothstep(0.0, 0.8, done), smoothstep(0.3, 1.0, done));
}

vec3 place_of(vec2 at, vec4 hinge, vec4 about, vec2 much, vec3 sway) {
	float v = at.y;
	// How it hangs, and how it lies in the roof: outwards and up.
	vec2 hangs = about.x * vec2(0.05 * smoothstep(0.0, 0.05, v) + 0.045 * sin(3.1416 * min(v * 1.15, 1.0)), -v);
	vec2 lies = about.x * vec2(v, 0.3 * v - 0.72 * about.w * v * v);
	float from = atan(hangs.y, hangs.x);
	float to = atan(lies.y, max(lies.x, 1e-4));
	float turn = mix(from, to, much.x);
	vec2 along = mix(length(hangs), length(lies), much.x) * vec2(cos(turn), sin(turn));
	float half_wide = about.y * mix(0.16, 1.0, much.y);
	float aside = at.x * half_wide;
	// Its edge is scalloped, with its middle the farthest.
	float shape = 1.0 - (0.10 * at.x * at.x + 0.03 * abs(sin(at.x * folds * 3.1416))) * smoothstep(0.5, 1.0, v);
	float far = length(along) * shape;
	vec3 out_ = vec3(cos(hinge.w), 0.0, sin(hinge.w));
	vec3 side = vec3(-out_.z, 0.0, out_.x);
	vec3 ahead = out_ * cos(turn) + vec3(0.0, sin(turn), 0.0);
	vec3 up = out_ * -sin(turn) + vec3(0.0, cos(turn), 0.0);
	float fold = abs(fract(0.5 * at.x * folds + 0.25) * 2.0 - 1.0) * 2.0 - 1.0;
	float deep = about.x * mix(0.035, 0.02, much.y) * smoothstep(0.02, 0.4, v) * fold;
	vec3 found = hinge.xyz + (ahead * cos(aside) + side * sin(aside)) * far + up * (deep - 0.045 * about.x * at.x * at.x * v * much.y);
	return found + sway * v * v;
}

void vertex() {
	leaf = CUSTOM1;
	vec2 much = opened(CUSTOM1.z);
	spread = much.y;
	vec3 root = MODEL_MATRIX[3].xyz;
	float slow = TIME * 1.2 - dot(root.xz, wind_way) * 0.3 + 5.0 * CUSTOM1.z;
	float quick = TIME * 3.1 + 17.0 * CUSTOM1.z;
	float strong = wind_bends * 0.13;
	vec3 sway = vec3(wind_way.x, 0.0, wind_way.y) * strong * (0.4 + 0.5 * sin(slow) + 0.2 * sin(quick)) * (1.0 - 0.7 * much.x) + vec3(0.0, strong * much.x * (0.7 * sin(slow + 2.0 * UV.x) + 0.35 * sin(quick + 3.0 * UV.x)), 0.0);
	sway = (inverse(MODEL_MATRIX) * vec4(sway, 0.0)).xyz;
	// It trembles while it goes.
	sway.y += 0.05 * sin(TIME * 9.0 + 20.0 * CUSTOM1.z) * much.x * (1.0 - much.x) * 4.0;
	VERTEX = place_of(UV, CUSTOM0, CUSTOM1, much, sway);
	vec2 at = vec2(UV.x, max(UV.y, 0.03));
	vec3 along = place_of(at + vec2(0.0, 0.04), CUSTOM0, CUSTOM1, much, sway) - place_of(at - vec2(0.0, 0.02), CUSTOM0, CUSTOM1, much, sway);
	// The light goes by its folds, but softly.
	vec3 across = mix(place_of(at + vec2(0.08, 0.0), CUSTOM0, CUSTOM1, much, sway) - place_of(at - vec2(0.08, 0.0), CUSTOM0, CUSTOM1, much, sway),
			0.32 * (place_of(at + vec2(0.25, 0.0), CUSTOM0, CUSTOM1, much, sway) - place_of(at - vec2(0.25, 0.0), CUSTOM0, CUSTOM1, much, sway)), 0.45);
	NORMAL = normalize(cross(across, along));
	// What is up when it is open is outside when it hangs.
	sky_open = canopy_open((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	float fold = abs(fract(0.5 * UV.x * folds + 0.25) * 2.0 - 1.0);
	float grain = texture(grain_texture, vec2(UV.x * 0.8 + leaf.z * 7.0, UV.y * 1.7)).a - 0.5;
	float small = texture(grain_texture, vec2(UV.x * 2.5, UV.y * 5.0 + leaf.z * 3.0)).a - 0.5;
	float width = fwidth(UV.x * folds) + 0.05;
	float ribs = smoothstep(width + 0.05, 0.02, min(fold, 1.0 - fold) * 1.0) * smoothstep(1.0, 0.8, UV.y);
	// Fine veins, from each rib outwards.
	float fine = sin((UV.y * 34.0 - 5.0 * abs(fold - 0.5)) * 3.1416);
	float seen = 1.0 - smoothstep(0.15, 0.6, fwidth(UV.y * 34.0));
	vec3 colour = FRONT_FACING ? above_colour.rgb : below_colour.rgb;
	colour *= 1.0 + 0.5 * grain + 0.3 * small + 0.1 * fine * seen + 0.25 * (leaf.z - 0.5);
	colour = mix(colour, vein.rgb * (FRONT_FACING ? 0.55 : 0.85), 0.6 * ribs);
	colour = mix(colour, edge.rgb, 0.7 * smoothstep(0.93 + 0.1 * grain, 1.0, UV.y));
	float wet = rain_state.x * spread * (FRONT_FACING ? 1.0 : 0.0);
	ALBEDO = colour * mix(1.0, 0.75, wet);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	flat_side = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	ROUGHNESS = mix(0.62, 0.3, wet);
	mirrored = 0.35;
	SPECULAR = mirrored;
	AO = sky_open * mix(0.62, 1.0, smoothstep(0.0, 0.5, UV.y));
}

void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	vec3 light = painterly_light(LIGHT_COLOR, LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT);
	vec3 comes = light * painterly_shadow(ATTENUATION, LIGHT_IS_DIRECTIONAL, FRAGCOORD);
	DIFFUSE_LIGHT += comes * painterly_lit(n_dot_l, reach);
	// Through one leaf the sun shines, though it throws a shadow: so not by that shadow.
	DIFFUSE_LIGHT += mix(comes, light, 0.55) * backlight_color.rgb * backlight_strength * clamp(0.1 - n_dot_l, 0.0, 1.0);
	DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL);
	// Only when the light is on the side that one sees: or a leaf against the sun is white.
	SPECULAR_LIGHT += smoothstep(0.0, 0.1, dot(flat_side, LIGHT) * dot(flat_side, VIEW)) * light * painterly_glint(ATTENUATION, LIGHT_IS_DIRECTIONAL)
			* painterly_highlight(NORMAL, LIGHT, VIEW, ROUGHNESS, vec3(0.16 * mirrored * mirrored));
}
