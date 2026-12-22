// The painterly lighting (docs/DESIGN.md, "Art direction") that characters
// (scenes/characters/painterly.gdshaderinc) and props
// (scenes/world/painterly_prop.gdshader) share, so the two match:
//
// - Direct light falls off in a few soft bands instead of a smooth gradient,
//   and wraps a little past the terminator.
// - A soft rim light on the lit side picks out the silhouette, and a small,
//   hard-edged highlight reads as a painted catchlight.
//
// A shader's light() calls painterly_lit() for the diffuse light and
// painterly_highlights() for the specular, and adds anything of its own
// (the characters' skin scatter) around them:
//
//     float n_dot_l = dot(NORMAL, LIGHT);
//     vec3 light = painterly_light(LIGHT_COLOR, LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT);
//     DIFFUSE_LIGHT += light * painterly_lit(n_dot_l, ATTENUATION);
//     DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL);
//     SPECULAR_LIGHT += light * ATTENUATION * painterly_highlights(NORMAL, LIGHT, VIEW, n_dot_l);
//
// light() reads NORMAL after fragment() has applied its NORMAL_MAP, so a
// normal-mapped surface is banded by its mapped normal.

// Number of light bands and how soft their edges are (0 hard, 1 smooth).
uniform float bands : hint_range(1.0, 8.0) = 3.0;
uniform float band_softness : hint_range(0.0, 1.0) = 0.3;
// How far the light wraps round past the terminator (0 none).
uniform float wrap : hint_range(0.0, 1.0) = 0.3;
// The darkest a lit surface's shadow side gets, before ambient light.
uniform float shadow_floor : hint_range(0.0, 1.0) = 0.05;

uniform vec4 rim_color : source_color = vec4(1.0, 0.95, 0.85, 1.0);
uniform float rim_strength : hint_range(0.0, 2.0) = 0.35;
uniform float rim_width : hint_range(0.0, 1.0) = 0.35;

uniform float highlight_strength : hint_range(0.0, 2.0) = 0.0;
uniform float highlight_size : hint_range(0.0, 1.0) = 0.12;

// 1 while SDFGI lights the scene, else 0: GraphicsApplier sets it with the
// player's global illumination (project.godot has the default's).
global uniform float gi_fill;
// The fill light painterly_gi_fill() adds, for a sun of energy 1.
uniform vec4 gi_fill_color : source_color = vec4(0.72, 0.78, 0.86, 1.0);
uniform float gi_fill_strength : hint_range(0.0, 2.0) = 0.55;
// How much brighter than the sun the fill takes it to be when it is nearly
// black, and the brightness from which the fill takes the sun as it is:
// moonlight is far below it, the sun at dusk above it.
uniform float gi_fill_night : hint_range(0.0, 0.3) = 0.14;
uniform float gi_fill_night_end : hint_range(0.01, 1.0) = 0.6;

// The light's colour, for light() to work with: [color] is its LIGHT_COLOR.
// Black for the lights that fill the shade of every other material while
// SDFGI is on (GiFill1 to 3 in scenes/env/world_environment.tscn, #252):
// painterly_gi_fill() does that here. They are the directional lights without
// specular light, so a sun must have some.
vec3 painterly_light(vec3 color, bool directional, float specular) {
	return directional && specular <= 0.0 ? vec3(0.0) : color / PI;
}

float banded(float value) {
	float scaled = clamp(value, 0.0, 1.0) * bands;
	float base = floor(scaled);
	float edge = smoothstep(0.5 - band_softness * 0.5, 0.5 + band_softness * 0.5 + 0.0001, fract(scaled));
	return min((base + edge) / bands, 1.0);
}

// How lit the surface is (shadow_floor to 1), in bands, for the cosine
// n_dot_l between its normal and the light and the light's attenuation.
float painterly_lit(float n_dot_l, float attenuation) {
	float wrapped = (n_dot_l + wrap) / (1.0 + wrap);
	float lit = banded(wrapped * attenuation);
	return shadow_floor + (1.0 - shadow_floor) * lit;
}

// The rim light and the painted highlight, before the light's colour and
// attenuation.
vec3 painterly_highlights(vec3 normal, vec3 light_dir, vec3 view, float n_dot_l) {
	float facing = 1.0 - clamp(dot(normal, view), 0.0, 1.0);
	float rim = smoothstep(1.0 - rim_width, 1.0, facing) * smoothstep(-0.2, 0.4, n_dot_l);
	float shine = smoothstep(1.0 - highlight_size * 0.1, 1.0 - highlight_size * 0.08,
			dot(reflect(-light_dir, normal), view));
	return rim_color.rgb * rim * rim_strength + vec3(shine * highlight_strength);
}

// The soft, cool light from all round that fills the shade while SDFGI is on
// (#251), and nothing without it. SDFGI takes the place of the environment's
// ambient light, whose even blue-grey keeps skin and bark their own colour in
// shade; what it measures instead is much darker and has the ground's colour.
// A shader cannot read or weaken SDFGI's light, so this puts part of the
// ambient light back on top. [light] is the sun's (painterly_light()), and
// the fill dims with it; its shadows do not take it away. At night the sun
// (moonlight then) dims to a ninth and the ambient light only to 0.3, so the
// fill dims less than the sun: gi_fill_night (#254).
vec3 painterly_gi_fill(vec3 light, bool directional) {
	if (!directional) {
		return vec3(0.0);
	}
	// Not "brightness": painterly_prop has an instance uniform of that name,
	// which Godot reads instead of the local variable (#252).
	float luminance = dot(light, vec3(0.2126, 0.7152, 0.0722));
	if (luminance <= 0.0) {
		return vec3(0.0); // One of the fill lights, which painterly_light() blackens.
	}
	luminance += gi_fill_night * (1.0 - smoothstep(0.0, gi_fill_night_end, luminance));
	return gi_fill * gi_fill_strength * luminance * gi_fill_color.rgb;
}
