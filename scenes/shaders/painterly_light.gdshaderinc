// The painterly light (docs/design/art-direction.md, "The painterly light"), which skin, eyes, hair,
// gear, props and foliage share, so that they look like one world. The ground and the grass on it have
// the engine's own light, which this one meets on what is matt.
//
// - Direct light falls off smoothly. It reaches a little past the terminator, each colour as far as
//   `reach` says: red farther than blue makes the terminator warm, as on skin.
// - Materials answer it by their roughness and metal: a highlight with the shape of the standard one
//   (GGX), whose strength at a grazing angle rises as on real surfaces. Metal, and what is smooth, also
//   mirrors the sky: the engine does that, from METALLIC, ROUGHNESS and SPECULAR.
// - A weak sheen at the edges of what is lit, for skin and cloth.
//
// An opaque surface includes this, sets what painterly_surface_light.gdshaderinc asks for in
// fragment(), and includes that at its end for its light(). Hair and leaves have a light() of their
// own, of the same parts:
//
//     vec3 light = painterly_light(LIGHT_COLOR, LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT);
//     DIFFUSE_LIGHT += light * painterly_shadow(ATTENUATION, LIGHT_IS_DIRECTIONAL, FRAGCOORD) * painterly_lit(dot(NORMAL, LIGHT), reach);
//     DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL);

#include "res://scenes/shaders/canopy.gdshaderinc"
// How much of the sky's light comes to it through the crowns of a forest. Every shader that includes this sets it, in vertex():
//     sky_open = canopy_open((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
// and makes its AO that much less.
varying float sky_open;

// How far past the terminator the light reaches, for red, green and blue (0 not at all).
uniform vec3 reach = vec3(0.12, 0.08, 0.06);

// While SDFGI is on, 1, else 0 (GraphicsApplier, #251).
global uniform float gi_fill;
// How much of the day's sky is left while the sun's own light is gone or going: 1 by day, 0 at night
// (SunCycle, #379).
global uniform float twilight;
// The fill light painterly_gi_fill() adds, for a sun of energy 1.
uniform vec4 gi_fill_color : source_color = vec4(0.72, 0.78, 0.86, 1.0);
uniform float gi_fill_strength : hint_range(0.0, 2.0) = 0.55;
// How much brighter than the sun the fill takes it to be when it is nearly
// black, and the brightness from which the fill takes the sun as it is:
// moonlight is far below it, the sun at dusk above it.
uniform float gi_fill_night : hint_range(0.0, 1.0) = 0.36;
uniform float gi_fill_night_end : hint_range(0.01, 1.0) = 0.6;
// The fill's colour at night: that of the ambient light at night (SunCycle.night_ambient_color, #379).
// The same at dusk and dawn, when the sky still gives most of its light and the sun hardly any.
uniform float gi_fill_dusk : hint_range(0.0, 1.0) = 0.7;
uniform vec4 gi_fill_night_color : source_color = vec4(0.44, 0.6, 1.0, 1.0);

// The light's colour, for light() to work with: [color] is its LIGHT_COLOR.
// Black for the lights that fill the shade of every other material while
// SDFGI is on (GiFill1 to 3 in scenes/env/world_environment.tscn, #252):
// painterly_gi_fill() does that here. They are the directional lights without
// specular light, so a sun must have some.
vec3 painterly_light(vec3 color, bool directional, float specular) {
	return directional && specular <= 0.0 ? vec3(0.0) : color / PI;
}

// How much of a light is left in its shadow, and in that of a forest, at FRAGCOORD [at].
float painterly_shadow(float attenuation, bool is_sun, vec4 at) {
	return is_sun ? canopy_shadow(attenuation, sky_open, at) : attenuation;
}

// How lit a surface is, for the cosine n_dot_l between its normal and the light, when the light
// reaches [how_far] past the terminator.
vec3 painterly_lit(float n_dot_l, vec3 how_far) {
	vec3 wrapped = clamp((n_dot_l + how_far) / (1.0 + how_far), 0.0, 1.0);
	// Squared at the end where it goes out, so it goes out without an edge, and as much light in
	// all as without any reach.
	return wrapped * mix(wrapped, vec3(1.0), smoothstep(vec3(0.0), how_far * 2.0 + 0.001, wrapped));
}

// How much of a light's highlight is left where its attenuation is this. The sun of
// world_environment.tscn leaves a quarter of itself in its shadows (shadow_opacity 0.75), as light
// from all round. A glint of the sun there would be wrong.
float painterly_glint(float attenuation, bool is_sun) {
	return is_sun ? clamp((attenuation - 0.25) / 0.75, 0.0, 1.0) : attenuation;
}

// The highlight, times the light, for a surface that mirrors f0 of what falls straight on it.
vec3 painterly_highlight(vec3 normal, vec3 light_dir, vec3 view, float roughness, vec3 f0) {
	float n_dot_l = clamp(dot(normal, light_dir), 0.0, 1.0);
	float n_dot_v = max(dot(normal, view), 0.0001);
	vec3 halfway = normalize(light_dir + view);
	float n_dot_h = clamp(dot(normal, halfway), 0.0, 1.0);
	float l_dot_h = clamp(dot(light_dir, halfway), 0.0, 1.0);
	float a = max(roughness * roughness, 0.004);
	float d = n_dot_h * n_dot_h * (a * a - 1.0) + 1.0;
	float spread = a * a / (d * d);
	// Schlick-GGX, over 4 n_dot_l n_dot_v; the light's colour comes already divided by PI.
	float k = a * 0.5;
	float seen = 0.25 / ((n_dot_l * (1.0 - k) + k) * (n_dot_v * (1.0 - k) + k));
	vec3 fresnel = f0 + (1.0 - f0) * pow(1.0 - l_dot_h, 5.0);
	return fresnel * min(spread * seen, 60.0) * n_dot_l;
}

// What the albedo of a metal is multiplied with, so that it is not as blue as the sky that it mirrors:
// [warmth] where it mirrors the top of the sky, and a quarter of that where it mirrors the horizon,
// which is pale, or the ground. For fragment(); light() has to take it out again.
vec3 painterly_sky_tint(float metallic, vec3 warmth, vec3 normal, vec3 view, mat4 inv_view) {
	float up = (inv_view * vec4(reflect(-view, normal), 0.0)).y;
	return mix(vec3(1.0), warmth, metallic * mix(0.25, 1.0, smoothstep(-0.1, 0.7, up)));
}

// The soft, cool light from all round that fills the shade while SDFGI is on
// (#251), and nothing without it. SDFGI takes the place of the environment's
// ambient light, whose even blue-grey keeps skin and bark their own colour in
// shade; what it measures instead is much darker and has the ground's colour.
// A shader cannot read or weaken SDFGI's light, so this puts part of the
// ambient light back on top. [light] is the sun's (painterly_light()), and
// the fill dims with it; its shadows do not take it away. At night the sun
// (moonlight then) dims to a quarter or less, and with no moon up to nearly nothing, and the
// ambient light only to 0.3 or 0.4, so the fill dims less than the sun: gi_fill_night (#254).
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
	float by_night = 1.0 - smoothstep(0.0, gi_fill_night_end, luminance);
	luminance += mix(gi_fill_night, gi_fill_dusk, twilight) * by_night;
	return sky_open * gi_fill * gi_fill_strength * luminance * mix(gi_fill_color.rgb, gi_fill_night_color.rgb, by_night * (1.0 - twilight));
}
