// The outside of a house (#492; docs/design/houses.md): its walls, timbers, stones and chimney, in the painterly light.
//
// COLOR.r is the root of how open a vertex is to the sky (tools/houses/house_light.gd), so it is dim under the eaves and in the porch. The rest is in house_surface.gdshaderinc.
shader_type spatial;

#include "res://scenes/shaders/painterly_light.gdshaderinc"
#include "res://scenes/world/house_surface.gdshaderinc"

// What splashes up from the ground: its colour, and how high it comes.
uniform vec4 damp : source_color = vec4(0.42, 0.38, 0.26, 1.0);
uniform float damp_high = 0.0;
// Moss, on what looks up and near the ground.
uniform vec4 moss : source_color = vec4(0.3, 0.33, 0.14, 1.0);
uniform float mossy : hint_range(0.0, 1.0) = 0.0;

// Of the outer side of a door how far it is open: then it is in the room (HouseDoor).
instance uniform float swung : hint_range(0.0, 1.0), instance_index(2) = 0.0;

varying float mirrored;
varying vec3 sky_tint;
varying float open;
varying vec3 place;
varying vec3 facing;

void vertex() {
	sky_open = canopy_open((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
	open = COLOR.r * COLOR.r;
	place = VERTEX;
	facing = NORMAL;
}

void fragment() {
	// At the edge of a triangle the middle of the pixel can be outside it, and there what the corners say goes on past them: far past, for the thin ones of a house from afar. Unchecked that gave
	// bright and black specks, which twinkled as one walked (#493).
	vec4 piece = clamp(COLOR, 0.0, 1.0);
	vec2 own = clamp(UV2, 0.0, 1.0);
	float opens = clamp(open, 0.0, 1.0);
	opens = mix(opens, min(opens, 0.3), swung);
	vec2 at = house_place(place, facing);
	vec4 colour = house_colour(UV, at, own, piece, 1.0);
	vec3 albedo = colour.rgb;
	vec4 near = texture(stain_texture, at / 0.8);
	if (damp_high > 0.0) {
		float wet = 1.0 - smoothstep(0.0, damp_high, place.y - 0.25 + 0.9 * (near.r - 0.5));
		albedo *= mix(vec3(1.0), damp.rgb, 0.8 * wet);
	}
	if (mossy > 0.0) {
		float grows = 0.75 * smoothstep(0.25, 0.9, facing.y) + 0.55 * (1.0 - smoothstep(0.1, 1.0, place.y)) + 0.35 * own.x + 1.1 * (near.g - 0.5) + 0.8 * (texture(stain_texture, at / 4.0).a - 0.5);
		albedo = mix(albedo, moss.rgb * (0.5 + near.b), mossy * smoothstep(0.1, 0.7, own.y) * smoothstep(0.62, 0.95, grows));
	}
	albedo *= mix(1.0, 0.12, piece.b);
	ALBEDO = albedo * mix(0.68, 1.0, opens) * (1.0 - 0.3 * swung);
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = bump;
	ROUGHNESS = mix(0.7, 1.0, colour.a);
	sky_tint = vec3(1.0);
	mirrored = 0.2;
	SPECULAR = mirrored;
	AO = opens * clamp(sky_open, 0.0, 1.0) * (1.0 - 0.35 * own.x);
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
