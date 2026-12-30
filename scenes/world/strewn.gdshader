// What lies on the ground (#337; docs/design/world-building.md, "What lies on the ground"): pebbles, shells, wood
// and weed. The meshes are those of scripts/world/strewn_meshes.gd, and where each lies is worked out by
// grass_tufts.glsl. All of it takes on some of the colour of the ground that it lies on, from the ground's own textures.
//
// COLOR of an instance: its colour, and up to which part of its height it is dusty. INSTANCE_CUSTOM: the ground's
// texture, and its chance. CUSTOM0: as StrewnMeshes has it.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://scenes/shaders/rain.gdshaderinc"
#include "res://scenes/shaders/dust.gdshaderinc"

uniform highp sampler2DArray ground_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D variation : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 v_place;
varying vec3 v_facing;
varying vec3 v_shape;
varying vec4 v_about;
varying flat vec2 v_own;
varying flat vec4 v_colour;

void vertex() {
	v_own = INSTANCE_CUSTOM.xy;
	v_colour = COLOR;
	v_about = CUSTOM0;
	v_shape = VERTEX;
	// No two pieces of wood are as crooked.
	VERTEX.z += 0.6 * CUSTOM0.z * (v_own.y - 0.5) * (VERTEX.x * VERTEX.x - 0.08);
	v_place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_facing = mat3(MODEL_MATRIX) * (NORMAL / vec3(dot(MODEL_MATRIX[0], MODEL_MATRIX[0]), dot(MODEL_MATRIX[1], MODEL_MATRIX[1]), dot(MODEL_MATRIX[2], MODEL_MATRIX[2])));
}

void fragment() {
	// With MSAA a pixel at an edge is taken beside the triangle, where these go far past what its corners have: black and white dots.
	vec4 about = clamp(v_about, 0.0, 1.0);
	vec3 facing = v_facing * inversesqrt(max(dot(v_facing, v_facing), 1e-12));
	// Both sides of a shell or of weed are lit, and of the rest one sees the outside.
	facing *= dot(facing, INV_VIEW_MATRIX[3].xyz - v_place) < 0.0 ? -1.0 : 1.0;
	vec3 colour = v_colour.rgb * mix(0.4, 1.6, about.x);
	// Along wood its grain, and on the rest only some spots.
	vec2 at = about.z > 0.0 ? vec2(0.35 * v_shape.x, 4.0 * (v_shape.y + v_shape.z)) : 0.9 * v_shape.xz;
	float grain = texture(variation, at + v_own.y * vec2(3.7, 9.1)).x - 0.5;
	colour *= clamp(1.0 + (about.z > 0.0 ? 2.4 : 0.9) * grain, 0.4, 1.6);
	// What lay there long has the ground on it, at its foot.
	colour = max(colour, vec3(0.005));
	vec3 ground = textureLod(ground_albedo, vec3(0.5, 0.5, v_own.x), 16.0).rgb;
	float dusty = 1.0 - smoothstep(0.35 * v_colour.a, v_colour.a + 0.01, about.w + 0.25 * grain);
	float wet = rain_state.x > 0.0 ? rain_state.x * rain_reaches(v_place.xz) : 0.0;
	ALBEDO = mix(colour, ground, 0.65 * dusty) * mix(1.0, 0.66, wet);
	// In the corner between it and the ground there is less light.
	AO = about.y * mix(0.5, 1.0, smoothstep(0.0, 0.35, about.w));
	AO_LIGHT_AFFECT = 0.6;
	ROUGHNESS = mix(0.85, 0.5, wet);
	SPECULAR = 0.3;
	if (dust_lies > 0.0) {
		EMISSION = dust_glow(v_place.xz, length(fwidth(v_place.xz)), facing.y);
	}
	NORMAL = normalize(mat3(VIEW_MATRIX) * facing);
}
