// The rooms of a house that are not there, as one sees them through its windows from afar (#493; TownHouse, tools/houses/house_parts.gd): as dark as house_pane.gdshader has them, and in the evening as light
// as their fires make them.
//
// COLOR.r is how much of the light of the fires the room has, 0 to 1; COLOR.g is above 0 where one looks in without a pane, and how much of the light from outside the room has: one sees its pale walls then.
shader_type spatial;
render_mode specular_disabled, cull_disabled;

#include "res://scenes/shaders/painterly_light.gdshaderinc"

// Darker than the panes, for less of the light from outside comes there.
uniform vec4 room_color : source_color = vec4(0.12, 0.105, 0.09, 1.0);
uniform vec4 wall_color : source_color = vec4(0.95, 0.93, 0.86, 1.0);
uniform vec3 fire_color = vec3(1.0, 0.47, 0.16);
uniform float fire_strength = 0.6;
instance uniform float fire : hint_range(0.0, 2.0), instance_index(1) = 0.0;

varying float mirrored;
varying vec3 sky_tint;
varying float glow;
varying float bright;

void vertex() {
	sky_open = 0.4;
	glow = COLOR.r;
	bright = COLOR.g;
}

void fragment() {
	ALBEDO = mix(room_color.rgb, wall_color.rgb, clamp(bright, 0.0, 1.0));
	EMISSION = fire_color * (clamp(glow, 0.0, 1.0) * fire * fire_strength);
	ROUGHNESS = 1.0;
	mirrored = 0.0;
	SPECULAR = mirrored;
	AO = mix(sky_open, 1.0, clamp(bright, 0.0, 1.0));
	sky_tint = vec3(1.0);
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
