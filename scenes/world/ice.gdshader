// The look of the ice in the high Frostspine (#419; docs/design/trees-and-foliage.md, "Mushrooms, crystals and ice"): blue where it is thick, white where it is thin or
// frosted, with cracks that lie some way in it, light that comes through from behind, and snow on top. The mesh and the copies are those of rock.gdshaderinc: UV is how much
// sky a place sees and how much it is an edge.
shader_type spatial;

#define THIN_SKIN
#include "res://scenes/shaders/painterly_light.gdshaderinc"
#include "res://scenes/shaders/rain.gdshaderinc"

uniform vec4 deep : source_color = vec4(0.2, 0.48, 0.6, 1.0);
uniform vec4 pale : source_color = vec4(0.62, 0.83, 0.9, 1.0);
uniform vec4 frost : source_color = vec4(0.9, 0.95, 0.98, 1.0);
// White cracks in clear ice, its bumps, and how many metres that tile covers.
uniform sampler2D ice_texture : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ice_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float ice_size = 2.2;
uniform sampler2D cover_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 cover_tint : source_color = vec4(1.0);
// Older snow in it, in level streaks: how much they show, and metres from one to the next.
uniform float streaks : hint_range(0.0, 1.0) = 0.0;
uniform float band_metres = 0.8;
// How much the frost covers of it.
uniform float frosted : hint_range(0.0, 1.0) = 0.35;

varying flat vec4 copy;
varying vec3 place;
varying vec3 local;
varying vec3 eye;
varying vec3 own_facing;
varying vec3 facing;
varying flat mat3 turned;
varying float above;
varying float mirrored;
varying vec3 sky_tint;
varying float light_through;

void vertex() {
	bool listed = INSTANCE_CUSTOM.x > 0.0;
	copy = listed ? INSTANCE_CUSTOM : vec4(1.0, 0.0, 0.7, 0.5);
	vec2 slope = listed ? COLOR.rg * 4.0 - 2.0 : vec2(0.0);
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 sizes = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	turned = mat3(MODEL_MATRIX[0].xyz / sizes.x, MODEL_MATRIX[1].xyz / sizes.y, MODEL_MATRIX[2].xyz / sizes.z);
	local = VERTEX * sizes;
	own_facing = NORMAL;
	facing = normalize(mat3(MODEL_MATRIX) * (NORMAL / (sizes * sizes)));
	eye = transpose(turned) * (place - CAMERA_POSITION_WORLD);
	vec3 from = place - MODEL_MATRIX[3].xyz;
	above = from.y - dot(from.xz, slope) - (listed ? COLOR.b : 0.0);
	sky_open = canopy_open(place);
}

float sided(vec3 at, vec3 sides) {
	at = at / ice_size + copy.w * 5.0;
	return texture(ice_texture, at.zy).r * sides.x + texture(ice_texture, at.xz).r * sides.y + texture(ice_texture, at.xy).r * sides.z;
}

void fragment() {
	vec3 n = normalize(own_facing);
	vec3 v = normalize(eye);
	vec3 sides = pow(abs(n), vec3(4.0));
	sides /= sides.x + sides.y + sides.z;
	vec3 into = refract(v, n, 0.76);
	float on_top = sided(local, sides);
	float within_ = sided(local * 0.8 + into * 0.3 + 1.7, sides);
	float far = sided(local * 0.4 + into * 0.9 + 4.3, sides);
	float sky = UV.x;
	float edge = UV.y;
	float broad = texture(cover_texture, place.xz * 0.13 + place.y * 0.09).r;
	// The thinner it is, the paler.
	float thin = clamp(0.25 + 0.9 * smoothstep(0.3, 0.95, edge) + 0.55 * (within_ - 0.45) + 0.5 * (far - 0.45), 0.0, 1.0);
	vec3 colour = mix(deep.rgb, pale.rgb, thin);
	if (streaks > 0.0) {
		float level = local.y / band_metres + 0.6 * far + copy.w * 9.0;
		float band = smoothstep(0.5, 0.9, 0.5 + 0.32 * sin(6.283 * level) + 0.2 * sin(2.7 * 6.283 * level + 1.0));
		colour = mix(colour, mix(deep.rgb * 0.7, frost.rgb, step(0.5, fract(level * 0.5))), 0.55 * streaks * band);
	}
	float white = smoothstep(1.05 - 1.1 * frosted, 1.75 - frosted, on_top + 0.55 * edge + 0.4 * (broad - 0.5));
	colour = mix(colour, frost.rgb, 0.85 * white);
	colour *= mix(0.6, 1.0, sky) * copy.x;

	float covered = smoothstep(0.62, 0.8, facing.y + 0.3 * (on_top - 0.5)) * smoothstep(0.3, 0.7, sky + 0.25);
	covered = max(covered, 1.0 - smoothstep(0.05, 0.35, above - 0.25 * broad));
	covered *= smoothstep(0.0, 0.15, copy.z);
	colour = mix(colour, texture(cover_texture, place.xz / 2.4).rgb * cover_tint.rgb, covered);

	ALBEDO = colour;
	ROUGHNESS = mix(mix(0.13, 0.55, white), 1.0, covered);
	METALLIC = 0.0;
	sky_tint = vec3(1.0);
	vec3 at = local / ice_size + copy.w * 5.0;
	vec2 a = texture(ice_normal, at.zy).rg * 2.0 - 1.0;
	vec2 b = texture(ice_normal, at.xz).rg * 2.0 - 1.0;
	vec2 c = texture(ice_normal, at.xy).rg * 2.0 - 1.0;
	vec3 bumps = vec3(0.0, a.y, a.x) * sides.x + vec3(b.x, 0.0, -b.y) * sides.y + vec3(c.x, c.y, 0.0) * sides.z;
	bumps -= n * dot(bumps, n);
	n = normalize(n + 0.6 * bumps * (1.0 - covered));
	NORMAL = normalize((VIEW_MATRIX * vec4(turned * n, 0.0)).xyz);
	AO = sky_open * mix(0.45, 1.0, sky) * mix(0.7, 1.0, smoothstep(0.0, 0.4, above));
	mirrored = mix(0.62, 0.15, covered);
	SPECULAR = mirrored;
	light_through = (0.35 + 1.1 * thin) * (1.0 - covered);
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
