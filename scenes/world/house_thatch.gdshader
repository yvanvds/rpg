// The thatch of a house (#492; docs/design/houses.md, "The roof"): reed that lies down the slope, whichever way that looks, so that it meets in a sharp line in the valley between two roofs.
//
// COLOR.r is the root of how open a vertex is to the sky, and COLOR.b how much of the cut ends one sees there; UV2.y is how old the reed looks, 0 to 1.
shader_type spatial;

#include "res://scenes/shaders/painterly_light.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
// And when it is new.
uniform vec4 fresh : source_color = vec4(1.22, 1.1, 0.8, 1.0);
uniform float bump : hint_range(0.0, 3.0) = 1.4;
// Metres that the texture is wide.
uniform float tile = 2.5;
// Reed gets grey where the sun and the rain come, and mossy where it stays wet.
uniform vec4 weathered : source_color = vec4(0.62, 0.6, 0.55, 1.0);
uniform vec4 moss : source_color = vec4(0.42, 0.43, 0.24, 1.0);
uniform float mossy : hint_range(0.0, 1.0) = 0.3;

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
	// Not past what the corners say, as in house_outside.gdshader.
	float opens = clamp(open, 0.0, 1.0);
	vec3 up = normalize(facing);
	bool aside = abs(up.x) > abs(up.z);
	// Along the eaves, and down the slope.
	float slope = aside ? up.x : up.z;
	float along = aside ? place.z : place.x;
	float down = (aside ? place.x : place.z) * sign(slope) / max(abs(up.y), 0.35);
	if (abs(up.y) < 0.35) {
		down = -place.y;
	}
	vec2 at = vec2(along + (slope > 0.0 ? 0.0 : 1.37), down) / tile;
	vec4 reed = texture(albedo_texture, at);
	vec3 other = texture(albedo_texture, vec2(at.x * 0.73 + 0.4, at.y * 0.61 + 0.2)).rgb;
	float large = textureLod(albedo_texture, place.xz * 0.05 + 0.2, 4.0).g / textureLod(albedo_texture, vec2(0.5), 16.0).g;
	float larger = textureLod(albedo_texture, place.zx * 0.021 + vec2(0.13, 0.6), 5.0).g / textureLod(albedo_texture, vec2(0.5), 16.0).g;
	float age = clamp(clamp(UV2.y, 0.0, 1.0) + 0.25 * (larger - 1.0), 0.0, 1.0);
	vec3 albedo = mix(reed.rgb, other, 0.35) * mix(fresh.rgb, tint.rgb, smoothstep(0.0, 0.6, age));
	// Courses, where one layer ends over the next.
	float row = down / 0.95 + 0.12 * (large - 1.0) * 6.0 + 0.05 * sin(along * 2.3) + 0.03 * sin(along * 7.1);
	float course = fract(row);
	albedo *= mix(1.0, 0.72, smoothstep(0.82, 0.98, course) * (1.0 - smoothstep(0.98, 1.0, course)) * step(0.35, up.y));
	float grey = dot(albedo, vec3(0.333));
	albedo = mix(albedo, grey * weathered.rgb * 1.7, clamp(mix(0.0, 0.62, age) + 2.2 * age * (larger - 1.0), 0.0, 0.85) * step(0.3, up.y));
	float grows = mossy * smoothstep(0.15, 1.0, age) * smoothstep(1.12 - 0.22 * age, 1.22 - 0.2 * age, large) * smoothstep(0.35, 0.6, up.y) * smoothstep(0.35, 0.6, reed.g / max(grey, 0.01) * 0.5);
	albedo = mix(albedo, moss.rgb * (0.4 + grey), grows);
	albedo *= mix(1.0, 0.55, clamp(COLOR.b, 0.0, 1.0));
	ALBEDO = albedo * mix(0.65, 1.0, opens);

	vec2 lean = (texture(normal_texture, at).xy * 2.0 - 1.0) * bump;
	vec3 across = aside ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
	across = normalize(across - up * dot(across, up));
	vec3 below = cross(across, up);
	below *= below.y > 0.0 ? -1.0 : 1.0;
	NORMAL = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * (up + across * lean.x - below * lean.y));
	ROUGHNESS = 1.0;
	sky_tint = vec3(1.0);
	mirrored = 0.1;
	SPECULAR = mirrored;
	AO = opens * clamp(sky_open, 0.0, 1.0);
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
