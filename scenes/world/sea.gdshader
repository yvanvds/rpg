// The sea round the continent (#287; docs/design/world-building.md, "The sea"), on
// Terrain3D's ocean mesh, in place of its example shader, whose waves had sharp creases.
//
// - The swell is a sum of round waves, which also moves the mesh. It is 0.2 m high at most;
//   tools/worldgen/build_water.py counts on no more than 0.35 m (WAVES). The ripples on it
//   are noise, in sizes that drift across each other, and only tilt the light.
// - What is smaller than a pixel makes the water rougher instead. So the sun is a glitter
//   nearby and a soft gleam far away, and nothing flickers.
// - One sees the bottom through it, less the deeper it is, and red goes first. Sunlight
//   gathers in lines on the bottom of the shallows. How deep it is comes from the ground's
//   height maps, right below the water. What lies behind it on the screen is tens of
//   metres farther out at a flat angle, and jumps from one wave to the next (#292).
// - It gets colder towards the north (#294): sea_colour.gdshaderinc.
// - Where it gets shallow there is foam: a lace that closes into a line at the edge (#278).
//
// It is drawn before the rivers and lakes (water.gdshader), so they are not in what one
// sees through it.
//
// The first part of vertex() is that of Terrain3D 1.1.0's example, which any shader on its
// ocean mesh needs: Copyright (c) 2023-2026 Cory Petkovsek, Roope Palmroos, and
// Contributors, MIT (addons/terrain_3d/LICENSE.txt).
shader_type spatial;
render_mode cull_back, depth_draw_always, diffuse_burley, specular_schlick_ggx, shadows_disabled, skip_vertex_transform;

#include "res://scenes/world/sea_colour.gdshaderinc"
#include "res://scenes/world/ground_depth.gdshaderinc"
#include "res://scenes/world/sea_swell.gdshaderinc"
#include "res://scenes/world/sea_ripples.gdshaderinc"
#include "res://scenes/world/light_on_bed.gdshaderinc"
#include "res://scenes/shaders/rain.gdshaderinc"

uniform float sea_level = 0.0;

group_uniforms bottom;
// Metres that the bottom seems to move, for a slope of 1 in the water above it.
uniform float refraction : hint_range(0.0, 4.0) = 0.8;
uniform float caustics : hint_range(0.0, 2.0) = 0.5;
// What stands for the bottom where what one sees behind the water is much farther out, or
// is the sky: that has nothing to do with the bottom right here. It goes over into it from
// so many metres of water on, and all of it is that at the other number.
uniform vec3 sand_color : source_color = vec3(0.61, 0.51, 0.355);
uniform float beyond_from : hint_range(1.0, 1000.0) = 40.0;
uniform float beyond_at : hint_range(1.0, 1000.0) = 160.0;
group_uniforms;

group_uniforms waves;
uniform sampler2D ripples : filter_linear_mipmap_anisotropic, repeat_enable;
group_uniforms;

group_uniforms foam;
uniform vec3 foam_color : source_color = vec3(0.9, 0.94, 0.95);
uniform sampler2D foam_noise_texture : filter_linear_mipmap_anisotropic, repeat_enable;
// Metres that a copy of the noise covers.
uniform float foam_size : hint_range(0.5, 64.0) = 4.5;
// Metres of depth where the line at the edge begins, and the lace before it.
uniform float foam_edge : hint_range(0.01, 1.0) = 0.07;
uniform float foam_depth : hint_range(0.01, 2.0) = 0.18;
// The noise times how shallow it is times this, less foam_height, is how white it is.
uniform float foam_shore_intensity : hint_range(0.1, 20.0) = 3.2;
uniform float foam_height : hint_range(0.0, 5.0) = 1.0;
group_uniforms;

// Terrain3D sets these.
group_uniforms private;
uniform float _mesh_size = 32.0;
uniform float _subdiv = 1.0;
uniform float _vertex_spacing = 1.0;
uniform vec3 _target_pos = vec3(0.0);
group_uniforms;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;

varying vec3 place;
varying float calm;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Each ring of the mesh goes over into the next, coarser one.
	float scale = MODEL_MATRIX[0][0];
	float inv_scale = 1.0 / scale;
	float max_xz = max(abs(place.x - _target_pos.x), abs(place.z - _target_pos.z));
	float vertex_lerp = smoothstep(0.0, 1.0, (max_xz * inv_scale - _mesh_size - 4.0) / (_mesh_size - 4.0));
	vec2 vertex_fract = fract(VERTEX.xz * 0.5) * 2.0;
	vec2 shift = (scale < _vertex_spacing / _subdiv + 1e-6) ?
		mix(vertex_fract, vec2(vertex_fract.x, -vertex_fract.y),
			round(fract(round(mod(place.z * inv_scale, 4.0)) *
			round(mod(place.x * inv_scale, 4.0)) * 0.25))) :
		vertex_fract * round((fract(place.xz * 0.25 * inv_scale) - 0.5) * 4.0);
	place.xz -= shift * scale * vertex_lerp;

	calm = swell_over(sea_level - ground_at(place.xz));
	place.y = sea_level + calm * swell_at(place.xz, scale * (1.0 + vertex_lerp)).z;
	VERTEX = (VIEW_MATRIX * vec4(place, 1.0)).xyz;
}

// Where what is behind the water at [uv] on the screen is, from the eye.
vec3 behind(vec2 uv, mat4 to_view) {
	// Not quite endless where there is nothing.
	float depth = max(textureLod(depth_texture, uv, 0.0).r, 1e-7);
	vec4 seen = to_view * vec4(uv * 2.0 - 1.0, depth, 1.0);
	return seen.xyz / seen.w;
}

void fragment() {
	vec2 at = place.xz;
	// Metres of water in a pixel, along its longer side.
	float grain = max(length(dFdx(at)), length(dFdy(at)));
	float away = length(VERTEX);
	vec3 to_eye = mat3(INV_VIEW_MATRIX) * VIEW;

	float gusts = sea_gusts(ripples, at);
	float strength = sea_strength(gusts);
	vec2 slope = sea_ripples_at(ripples, at, strength) + calm * swell_at(at, grain).xy + rain_rings(at, grain);
	ROUGHNESS = max(sea_roughness(strength, grain), 0.32 * rain_state.y * smoothstep(0.01, 0.06, grain));
	NORMAL = normalize(mat3(VIEW_MATRIX) * sea_normal(slope, strength, to_eye));
	float mirrored = 0.02 + 0.98 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);

	// The bottom, straight behind the water and where the ripples bend the view to.
	mat3 to_world = mat3(INV_VIEW_MATRIX);
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 straight = to_world * behind(SCREEN_UV, INV_PROJECTION_MATRIX);
	float path = max(length(straight) - away, 0.0);
	float depth = sea_depth(place.y - ground_at(at), path, to_eye);
	float below = sea_below(depth, path, to_eye);
	vec2 bend = (mat3(VIEW_MATRIX) * vec3(slope.x, 0.0, slope.y)).xy * refraction * min(below, 1.0) / max(away, 1.0);
	vec2 bent = clamp(SCREEN_UV + bend, vec2(0.001), vec2(0.999));
	vec3 found = to_world * behind(bent, INV_PROJECTION_MATRIX);
	// Not what stands in front of the water, out of it, or in it nearer than the bottom.
	if (found.y + eye.y > place.y || length(found) < 0.93 * length(straight)) {
		found = straight;
		bent = SCREEN_UV;
	}
	vec3 bottom = eye + found;
	float cold = sea_cold(at);
	vec3 through = sea_through(below, to_eye, cold);
	vec3 ground = textureLod(screen_texture, bent, 0.0).rgb;
	float lines = light_on_bed(foam_noise_texture, bottom.xz);
	ground *= 1.0 + caustics * (lines - 0.4) * smoothstep(0.05, 0.6, below);

	float shore_mask = max(1.0 - smoothstep(0.0, foam_edge, depth),
			mix(0.35, 0.8, texture(foam_noise_texture, at / 31.0 + TIME * 0.004).r) * (1.0 - smoothstep(0.0, foam_depth, depth)));
	// None on a leg that stands in the water: the bottom there is a wall.
	shore_mask *= smoothstep(0.1, 0.4, abs(normalize(cross(dFdx(straight), dFdy(straight))).y));
	float foam_noise = texture(foam_noise_texture, (at + slope * 1.5 - vec2(0.11, 0.07) * TIME) / foam_size).r;
	float foam = clamp(shore_mask * foam_shore_intensity * foam_noise * 1.5 - foam_height, 0.0, 1.0);

	vec3 water = sea_water(below, cold) * mix(0.85, 1.15, gusts);
	float beyond = smoothstep(beyond_from, beyond_at, path);
	ALBEDO = mix(water * (1.0 - through) + sand_color * through * beyond * (1.0 - mirrored), foam_color, foam);
	EMISSION = ground * through * (1.0 - beyond) * (1.0 - mirrored) * (1.0 - foam);
	ROUGHNESS = mix(ROUGHNESS, 0.9, foam);
	// 2% of the light, straight down.
	SPECULAR = mix(0.35, 0.1, foam);
	ALPHA = smoothstep(0.0, 0.03, below);
}
