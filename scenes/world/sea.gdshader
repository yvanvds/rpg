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
// Of the swell: 1 is 0.3 m at most.
uniform float swell : hint_range(0.0, 1.16) = 0.65;
// The part of it that is left at the beach, and the metres of depth where it is whole.
uniform float swell_at_shore : hint_range(0.0, 1.0) = 0.5;
uniform float swell_whole_at : hint_range(0.1, 20.0) = 4.0;
// Seconds that the swell has run. Not TIME, which no script can read: who swims goes up and
// down with it. scripts/world/water_level.gd sets it, and has the same waves (#295).
uniform float swell_time = 0.0;
uniform sampler2D ripples : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float ripple_strength : hint_range(0.0, 2.0) = 0.3;
uniform float smoothest : hint_range(0.0, 1.0) = 0.21;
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

// The swell: the way each wave runs (x, z), its length and its height, both in metres. The
// heights add up to 0.3.
const int WAVES = 6;
const vec4 WAVE[WAVES] = {
	vec4(0.80, 0.60, 47.0, 0.085), vec4(0.98, -0.20, 31.0, 0.07), vec4(0.28, 0.96, 23.0, 0.055),
	vec4(0.60, -0.80, 17.0, 0.04), vec4(-0.45, 0.89, 12.5, 0.03), vec4(0.91, 0.42, 9.3, 0.02)
};

varying vec3 place;
varying float calm;

// The swell at [at]: its slope in x and z, and its height. A wave shorter than a few times
// [grain] is left out.
vec3 swell_at(vec2 at, float grain) {
	// So that no crest is a straight line.
	at += 3.0 * sin(at.yx * 0.031 + vec2(0.0, 1.7)) + 1.3 * sin(at.yx * 0.083 + vec2(2.1, 0.4));
	vec3 sum = vec3(0.0);
	for (int i = 0; i < WAVES; i++) {
		float k = TAU / WAVE[i].z;
		// Long waves run faster than short ones.
		float phase = dot(at, WAVE[i].xy) * k - swell_time * sqrt(9.8 * k);
		float height = WAVE[i].w * smoothstep(0.5, 0.2, grain / WAVE[i].z);
		sum += height * vec3(WAVE[i].xy * k * cos(phase), sin(phase));
	}
	return sum * swell;
}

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

	calm = mix(swell_at_shore, 1.0, smoothstep(0.0, swell_whole_at, sea_level - ground_at(place.xz)));
	place.y = sea_level + calm * swell_at(place.xz, scale * (1.0 + vertex_lerp)).z;
	VERTEX = (VIEW_MATRIX * vec4(place, 1.0)).xyz;
}

// The slope of a copy of the ripples that covers [size] metres and drifts by [drift] m/s.
vec2 ripple(vec2 at, float size, vec2 drift) {
	return texture(ripples, (at - drift * TIME) / size).xy * 2.0 - 1.0;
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

	// The wind is not the same everywhere: broad patches with more and with fewer ripples.
	float gusts = clamp(0.5 + 1.2 * (texture(ripples, at / 410.0 + TIME * 0.002).x + texture(ripples, at.yx / 173.0 - TIME * 0.003).y - 1.0), 0.0, 1.0);
	float strength = ripple_strength * mix(0.6, 1.25, gusts);
	vec2 slope = 0.8 * (ripple(at, 23.0, vec2(1.1, 0.5)) + ripple(at.yx + 5.0, 17.0, vec2(-0.5, 0.9)).yx);
	slope += 0.7 * (ripple(at + 3.0, 6.1, vec2(0.7, 0.1)) + ripple(at.yx, 4.7, vec2(0.45, -0.4)).yx);
	slope += 0.5 * ripple(at, 1.7, vec2(0.3, 0.25));
	slope = slope * strength + calm * swell_at(at, grain).xy;

	// What a pixel cannot show of the ripples makes the water rougher.
	float lost = smoothstep(0.02, 1.2, grain);
	ROUGHNESS = sqrt(sqrt(pow(smoothest, 4.0) + 0.25 * strength * strength * lost));
	// Of waves seen from the side, one sees mostly the slopes that face the eye.
	vec3 normal = normalize(vec3(-slope.x, 1.0, -slope.y) + vec3(to_eye.x, 0.0, to_eye.z) * strength * 0.3 * smoothstep(0.3, 0.0, to_eye.y));
	// What it mirrors is the sky, never what is under the water.
	vec3 mirror = reflect(-to_eye, normal);
	mirror.y = max(mirror.y, 0.03);
	normal = normalize(normalize(mirror) + to_eye);
	NORMAL = normalize(mat3(VIEW_MATRIX) * normal);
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
	float lines = min(texture(foam_noise_texture, bottom.xz / 5.3 + TIME * vec2(0.021, 0.013)).r,
			texture(foam_noise_texture, bottom.zx / 4.1 - TIME * vec2(0.017, 0.019)).r);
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
