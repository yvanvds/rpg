// The rooms of a house that are not there, as one sees them through its windows from afar (#493; TownHouse, tools/houses/house_parts.gd): as dark as house_pane.gdshader has them, and in the evening as light
// as their fires make them.
//
// COLOR.r is how much of the light of the fires the room has, 0 to 1.
shader_type spatial;
render_mode specular_disabled, cull_disabled;

#include "res://scenes/shaders/painterly_light.gdshaderinc"

// Darker than the panes, for less of the light from outside comes there.
uniform vec4 room_color : source_color = vec4(0.12, 0.105, 0.09, 1.0);
uniform vec3 fire_color = vec3(1.0, 0.47, 0.16);
uniform float fire_strength = 0.6;
instance uniform float fire : hint_range(0.0, 2.0), instance_index(1) = 0.0;

varying float mirrored;
varying vec3 sky_tint;
varying float glow;

void vertex() {
	sky_open = 0.4;
	glow = COLOR.r;
}

void fragment() {
	ALBEDO = room_color.rgb;
	EMISSION = fire_color * (clamp(glow, 0.0, 1.0) * fire * fire_strength);
	ROUGHNESS = 1.0;
	mirrored = 0.0;
	SPECULAR = mirrored;
	AO = sky_open;
	sky_tint = vec3(1.0);
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
