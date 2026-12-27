// The stones of the steep brooks (#367; scripts/world/brook_stones.gd), in the rock of the ground's own
// textures. They are dark and shiny where the water wets them, and mossy on top in the woods.
//
// INSTANCE_CUSTOM: the level of the water beside it, how light it is, how mossy it is, and how much higher than others it is wet, in
// metres: in rapids the water splashes (#374).
shader_type spatial;
render_mode specular_schlick_ggx;

#include "res://scenes/shaders/rain.gdshaderinc"
#include "res://scenes/shaders/dust.gdshaderinc"

uniform sampler2D rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// Metres that the rock covers, and that the moss does.
uniform float rock_size = 1.7;
uniform float moss_size = 1.1;
uniform vec3 dark_tint : source_color = vec3(0.72, 0.7, 0.68);
uniform vec3 light_tint : source_color = vec3(1.0, 0.92, 0.8);
// Metres above the water up to where it is wet: by splashes, and unevenly.
uniform float wet_up_to = 0.1;

varying vec3 place;
varying vec3 facing;
varying flat vec4 own;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(mat3(MODEL_MATRIX) * (NORMAL / vec3(dot(MODEL_MATRIX[0], MODEL_MATRIX[0]), dot(MODEL_MATRIX[1], MODEL_MATRIX[1]), dot(MODEL_MATRIX[2], MODEL_MATRIX[2]))));
	own = INSTANCE_CUSTOM;
}

void fragment() {
	// Each stone is another piece of the rock.
	vec3 at = place / rock_size + own.y * vec3(7.3, 3.1, 5.7);
	vec3 sides = pow(abs(facing), vec3(5.0));
	sides /= sides.x + sides.y + sides.z;
	vec4 from_side = texture(rock, at.zy), from_above = texture(rock, at.xz), from_front = texture(rock, at.xy);
	vec4 stone = from_side * sides.x + from_above * sides.y + from_front * sides.z;
	vec2 bump_side = texture(rock_normal, at.zy).xy * 2.0 - 1.0, bump_above = texture(rock_normal, at.xz).xy * 2.0 - 1.0, bump_front = texture(rock_normal, at.xy).xy * 2.0 - 1.0;
	vec3 normal = normalize(facing + vec3(0.0, bump_side.y, bump_side.x) * sides.x + vec3(bump_above.x, 0.0, bump_above.y) * sides.y + vec3(bump_front.x, bump_front.y, 0.0) * sides.z);
	vec3 colour = stone.rgb * mix(dark_tint, light_tint, own.y);

	float grown = own.z * smoothstep(0.35, 0.8, normal.y + 0.7 * (stone.a - 0.5) + 0.5 * (own.y - 0.5));
	colour = mix(colour, texture(moss, place.xz / moss_size).rgb * 0.8, grown);

	float wet = 1.0 - smoothstep(0.2, 1.0, (place.y - own.x) / (wet_up_to + own.w) + 0.8 * (stone.a - 0.5));
	wet = max(wet, rain_state.x * smoothstep(-0.3, 0.3, normal.y));
	ALBEDO = colour * mix(1.0, 0.58, wet);
	ROUGHNESS = mix(0.92, 0.42, wet * (1.0 - 0.6 * grown));
	SPECULAR = 0.4;
	if (dust_lies > 0.0) {
		EMISSION = dust_glow(place.xz, length(fwidth(place.xz)), normal.y) * smoothstep(0.0, 0.1, place.y - own.x);
	}
	NORMAL = normalize(mat3(VIEW_MATRIX) * normal);
}
