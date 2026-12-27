// A pane of thin glass in a prop (docs/design/art-direction.md, "The painterly prop material"): what is
// behind it shows through, and the sky and the lights mirror in it. With a flame behind it, as in a
// lantern, the flame and its glow are painted on the glass, where the eye sees them through it: they need
// no mesh, and `burning` (per instance) turns them up from nothing. The light the lamp gives its
// surroundings is a light in the scene.
//
// As in painterly_prop.gdshader, `wear` (per instance) goes from 0 (new) to 1 (battered): the glass gets
// dirty from its corners, where the condition mask has its cavities.
shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never;

#include "res://scenes/shaders/painterly_light.gdshaderinc"
#include "res://scenes/shaders/in_water.gdshaderinc"

uniform vec4 pane_color : source_color = vec4(0.62, 0.68, 0.66, 1.0);
// How much of what is behind it a pane hides, seen straight on and at its edges.
uniform float hides : hint_range(0.0, 1.0) = 0.1;
uniform float hides_edge : hint_range(0.0, 1.0) = 0.55;
uniform float roughness : hint_range(0.0, 1.0) = 0.08;
uniform float mirror : hint_range(0.0, 1.0) = 0.6;

uniform sampler2D condition_mask : hint_default_transparent, filter_linear_mipmap;
uniform vec4 dirt_color : source_color = vec4(0.2, 0.17, 0.12, 1.0);
uniform float dirt_strength : hint_range(0.0, 1.0) = 0.8;
instance uniform float wear : hint_range(0.0, 1.0), instance_index(0) = 0.0;

// The flame: where its wick is in the model, and how wide and high it is, in metres.
uniform vec3 flame_at = vec3(0.0);
uniform vec2 flame_size = vec2(0.02, 0.05);
uniform vec4 flame_color : source_color = vec4(1.0, 0.62, 0.25, 1.0);
// (Index 1 is the brightness of painterly_prop.gdshader, which can be on the same mesh.)
instance uniform float burning : hint_range(0.0, 20.0), instance_index(2) = 0.0;

varying vec3 at;
varying vec3 eye;
varying float mirrored;
varying vec3 sky_tint;

// How bright the flame and its glow are where the ray from the eye through this place passes it: the
// flame is a flat one that always faces the eye.
float seen_flame(vec3 ray) {
	vec3 facing = normalize(vec3(ray.x, 0.0, ray.z) + vec3(0.0, 0.0, 1e-4));
	float far = dot(flame_at - eye, facing) / max(dot(ray, facing), 0.05);
	vec3 hit = eye + ray * far - flame_at;
	vec2 place = vec2(dot(hit, vec3(facing.z, 0.0, -facing.x)) / (flame_size.x * 0.5), hit.y / flame_size.y);
	float up = clamp(place.y, 0.0, 1.0);
	// Round at the wick and pointed at the tip.
	float half_width = 1.7 * sqrt(up) * (1.0 - up) * (1.0 + 0.6 * up);
	float body = (1.0 - smoothstep(0.55, 1.0, abs(place.x) / max(half_width, 0.02))) * step(0.0, place.y) * step(place.y, 1.0);
	// Darker just above the wick, as flames are.
	body *= mix(0.35, 1.0, smoothstep(0.05, 0.35, up));
	vec2 from_heart = (place - vec2(0.0, 0.4)) * vec2(0.45, 0.8);
	return body * 5.0 + 0.55 * exp(-dot(from_heart, from_heart)) + 0.12;
}

void vertex() {
	at = VERTEX;
	sky_open = canopy_open((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
	vec3 through = in_water(VERTEX);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec4 mask = texture(condition_mask, UV, 1.5);
	float amount = clamp(wear, 0.0, 1.0) * mask.a;
	float dirt = dirt_strength * amount * mix(0.35, 1.0, smoothstep(0.0, 0.5, mask.r));
	float hidden = mix(mix(hides, hides_edge, edge), 1.0, dirt);
	ALPHA = hidden;
	// The colour comes multiplied with what the pane hides, so that what mirrors in it is as bright
	// where it is clear.
	ALBEDO = mix(pane_color.rgb, dirt_color.rgb, dirt) * hidden * through;
	EMISSION = water_light * (1.0 - through) * hidden;
	if (burning > 0.0) {
		EMISSION += flame_color.rgb * burning * seen_flame(normalize(at - eye)) * (1.0 - dirt) * through;
	}
	ROUGHNESS = mix(roughness, 0.8, dirt);
	mirrored = mirror * (1.0 - dirt);
	SPECULAR = mirrored;
	AO = sky_open;
	sky_tint = vec3(1.0);
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
