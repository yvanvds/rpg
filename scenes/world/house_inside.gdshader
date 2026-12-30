// What one sees in the rooms of a house (#492; docs/design/houses.md, "The light in the rooms"): its walls, floors, timbers and doors.
//
// COLOR.r is the root of how much of the light from outside comes to a vertex, and COLOR.g of how much light of the fires the walls throw back to it (tools/houses/house_light.gd); COLOR.b
// is how sooty it is. As the rock of a cave does (cave_rock.gdshader), it leaves out by those what knows nothing of a roof: the light from all round, and the quarter of the sun that its shadows
// let through. A probe over the whole house gives it the first (House), with SDFGI as without.
shader_type spatial;
render_mode cull_back, specular_disabled;

#include "res://scenes/world/house_surface.gdshaderinc"

// What one sees by where there is no light at all.
uniform vec3 least_light : source_color = vec3(0.2, 0.2, 0.21);
uniform vec3 fire_color = vec3(1.0, 0.5, 0.2);
uniform float fire_strength : hint_range(0.0, 8.0) = 1.6;
// How much of the sun its shadows leave (world_environment.tscn).
uniform float sun_in_shadow : hint_range(0.0, 1.0) = 0.25;
// How high the fires burn, with their flicker (House).
instance uniform float fire : hint_range(0.0, 2.0), instance_index(1) = 0.0;
// Of a door how far it is open: what was outside then is in the room.
instance uniform float swung : hint_range(0.0, 1.0), instance_index(2) = 0.0;

varying float comes_in;
varying float glow;
varying vec3 place;
varying vec3 facing;

void vertex() {
	comes_in = COLOR.r * COLOR.r;
	comes_in = mix(comes_in, min(comes_in, 0.4), swung);
	glow = COLOR.g * COLOR.g;
	place = VERTEX;
	facing = NORMAL;
}

void fragment() {
	// Not past what the corners say, as in house_outside.gdshader.
	vec4 piece = clamp(COLOR, 0.0, 1.0);
	vec2 own = clamp(UV2, 0.0, 1.0);
	float comes = clamp(comes_in, 0.0, 1.0);
	vec3 albedo = house_colour(UV, house_place(place, facing), own, piece, 0.0).rgb;
	albedo *= mix(1.0, 0.09, piece.b);
	ALBEDO = albedo;
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = bump;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	AO = comes * (1.0 - 0.3 * own.x);
	AO_LIGHT_AFFECT = 0.0;
	EMISSION = albedo * (least_light * (1.0 - comes) + fire_color * (clamp(glow, 0.0, 1.0) * fire * fire_strength));
}

void light() {
	float comes = ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		// The fill lights are the ones without specular light.
		float shadow = clamp((ATTENUATION - sun_in_shadow) / (1.0 - sun_in_shadow), 0.0, 1.0);
		comes = SPECULAR_AMOUNT <= 0.0 ? 0.0 : mix(shadow, ATTENUATION, clamp(comes_in * comes_in, 0.0, 1.0));
	}
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * comes * max(dot(NORMAL, LIGHT), 0.0);
}
