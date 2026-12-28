// The look of the crystals (#419; docs/design/trees-and-foliage.md, "Mushrooms, crystals and ice"): prisms with flat faces, in which one sees some way: what is in them lies deeper than
// the face that one looks through. They glow from their foot, most at night. For the light that they throw round them there is WonderField.
//
// UV2.x is how far up its prism a place is, 0 to 1, and UV2.y a chance of that prism. The copies are listed as those of rock.gdshaderinc are.
shader_type spatial;

#include "res://scenes/shaders/painterly_light.gdshaderinc"
#include "res://scenes/shaders/rain.gdshaderinc"

uniform vec4 deep : source_color = vec4(0.2, 0.03, 0.0, 1.0);
uniform vec4 colour : source_color = vec4(0.9, 0.3, 0.08, 1.0);
uniform vec4 tip : source_color = vec4(1.0, 0.7, 0.4, 1.0);
// White cracks in clear ice, and how many metres that tile covers.
uniform sampler2D cracks_texture : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float cracks_size = 0.8;
uniform vec4 glow_colour : source_color = vec4(1.0, 0.35, 0.08, 1.0);
uniform float glow = 1.0;
uniform float glow_by_day : hint_range(0.0, 1.0) = 0.3;
// How much of it is in the tips as well: 0 only at the foot, 1 all over.
uniform float glow_up : hint_range(0.0, 1.0) = 0.25;
// 1 for one in a cave, where it is dark by day too.
instance uniform float in_the_dark = 0.0;

varying flat vec4 copy;
varying vec3 local;
varying vec3 eye;
varying vec3 facing;
varying float mirrored;
varying vec3 sky_tint;

void vertex() {
	copy = INSTANCE_CUSTOM.x > 0.0 ? INSTANCE_CUSTOM : vec4(1.0, 0.0, 0.0, 0.5);
	vec3 place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	mat3 back = transpose(mat3(MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].xyz, MODEL_MATRIX[2].xyz) / size);
	local = VERTEX * size;
	eye = back * (place - CAMERA_POSITION_WORLD);
	facing = NORMAL;
	sky_open = canopy_open(place);
}

float cracks(vec3 at, vec3 sides) {
	at = at / cracks_size + copy.w * 5.0;
	return texture(cracks_texture, at.zy).r * sides.x + texture(cracks_texture, at.xz).r * sides.y + texture(cracks_texture, at.xy).r * sides.z;
}

void fragment() {
	vec3 n = normalize(facing);
	vec3 v = normalize(eye);
	vec3 sides = pow(abs(n), vec3(5.0));
	sides /= sides.x + sides.y + sides.z;
	// Where one looks through the face, a hand and two hands farther on.
	vec3 into = refract(v, n, 0.62);
	float near = cracks(local + into * 0.05, sides);
	float middle = cracks(local * 0.7 + into * 0.16 + 3.1, sides);
	float far = cracks(local * 0.45 + into * 0.4 + 7.7, sides);
	float inside = 0.3 * near + 0.4 * middle + 0.3 * far;
	float up = clamp(UV2.x, 0.0, 1.0);
	float edge_on = pow(1.0 - clamp(-dot(v, n), 0.0, 1.0), 3.0);
	// Each face, and each prism, is a little lighter or darker.
	float own_light = 0.7 + 0.6 * fract(UV2.y * 17.0 + dot(n, vec3(1.7, 2.3, 3.1)));
	vec3 seen = mix(deep.rgb, colour.rgb, smoothstep(0.15, 0.75, inside + 0.25 * up));
	seen = mix(seen, tip.rgb, smoothstep(0.45, 1.1, up + 0.5 * (near - 0.4)) * 0.75);
	ALBEDO = seen * own_light * mix(copy.x, 1.0, 0.5);
	float wet = rain_state.x;
	ROUGHNESS = mix(0.1 + 0.3 * near, 0.08, wet);
	METALLIC = 0.0;
	sky_tint = vec3(1.0);
	AO = sky_open * mix(0.5, 1.0, up);
	mirrored = 0.6;
	SPECULAR = mirrored;
	float breathes = 0.86 + 0.14 * sin(0.5 * TIME + 40.0 * copy.w + 6.0 * UV2.y);
	float dark = max(max(1.0 - twilight, in_the_dark), 0.6 * smoothstep(0.75, 0.45, sky_open));
	float heart = mix(pow(1.0 - up, 1.6), 1.0, glow_up) * mix(0.25, 1.5, smoothstep(0.2, 0.85, 0.5 * middle + 0.5 * far)) + 0.25 * edge_on;
	EMISSION = glow_colour.rgb * glow * heart * own_light * breathes * mix(glow_by_day, 1.0, dark);
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
