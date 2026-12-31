// A pane in the window of a house that stands in the world (#493; docs/design/houses.md, "In the world"). Near by it is thin glass, as in painterly_glass.gdshader, through which one sees the room. From
// "clear_until" on one sees less and less through it, and from "dark_from" on nothing: the rooms are not there then (TownHouse). It is as dark as a room is, or in the evening as light as its fires make it.
//
// COLOR.r is how much of the light of the fires the room behind it has, 0 to 1.
shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never;

#include "res://scenes/shaders/painterly_light.gdshaderinc"

uniform vec4 pane_color : source_color = vec4(0.5, 0.56, 0.52, 1.0);
uniform float hides : hint_range(0.0, 1.0) = 0.1;
uniform float hides_edge : hint_range(0.0, 1.0) = 0.5;
uniform float roughness : hint_range(0.0, 1.0) = 0.12;
uniform float mirror : hint_range(0.0, 1.0) = 0.7;
// Metres from the eye.
uniform float clear_until = 17.0;
uniform float dark_from = 30.0;
// What a room looks like through a window by day, against what is outside, and by its fires.
uniform vec4 room_color : source_color = vec4(0.17, 0.15, 0.13, 1.0);
uniform vec3 fire_color = vec3(1.0, 0.47, 0.16);
uniform float fire_strength = 0.6;
// How high the fires burn, with their flicker.
instance uniform float fire : hint_range(0.0, 2.0), instance_index(1) = 0.0;

varying float mirrored;
varying vec3 sky_tint;
varying float glow;

void vertex() {
	sky_open = canopy_open((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
	glow = COLOR.r;
}

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float shut = smoothstep(clear_until, dark_from, length(VERTEX));
	float hidden = mix(hides, hides_edge, edge);
	ALPHA = mix(hidden, 1.0, shut);
	ALBEDO = mix(pane_color.rgb * hidden, room_color.rgb, shut);
	EMISSION = fire_color * (clamp(glow, 0.0, 1.0) * fire * fire_strength * shut);
	ROUGHNESS = roughness;
	mirrored = mirror;
	SPECULAR = mirrored;
	AO = sky_open;
	sky_tint = vec3(1.0);
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
