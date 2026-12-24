// The view under water (#296; docs/design/world-building.md, "Under water"): of the sea, a lake
// or a river, on one quad that covers the screen. scripts/world/underwater_view.gd shows it
// while the camera is under water, and tells it what water that is.
//
// It is drawn over the finished opaque picture, before anything see-through, and in place of
// the water's own meshes, which the camera doesn't draw meanwhile. For each pixel it goes from
// the eye through the water to what is seen there, or to the water's surface when that comes
// first. The surface is a plane, with the sea's own swell on it, so there is no mesh with an
// edge.
//
// - Water takes light away, red first, and scatters its own colour into it. Near things stay
//   clear and far ones fade. It gets darker with depth: what one sees lies deeper as one looks
//   down, so that way it is darker than up.
// - From below, the surface shows what is above it where one looks up steeply, and mirrors
//   the water at a flat angle. Ripples break the edge between the two.
// - Lines of light play on the bed, the same ones that one sees from above, and soft beams
//   stand in the water, towards the sun.
//
// No light of the scene falls on it: with SDFGI, see-through things have the light of whatever
// is behind them (#297). The script gives it the light of the sky and the sun, so that it looks
// the same with any settings, and gets dark at night. What is see-through itself, as hair is,
// has in_water.gdshaderinc for the water before it.
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, depth_test_disabled, depth_draw_never, cull_disabled;

#include "res://scenes/world/sea_swell.gdshaderinc"
#include "res://scenes/world/light_on_bed.gdshaderinc"

group_uniforms light;
uniform float lines_on_bed : hint_range(0.0, 2.0) = 0.9;
// Metres of depth where hardly any of those lines are left.
uniform float lines_until : hint_range(1.0, 40.0) = 9.0;
uniform float beams : hint_range(0.0, 4.0) = 2.0;
// Metres from the eye up to where there are beams.
uniform float beams_until : hint_range(1.0, 60.0) = 16.0;
group_uniforms;

group_uniforms surface;
// How much a ray bends as it leaves the water. Real water has 1.33, but then one only sees out
// of it looking up more than 41 degrees.
uniform float bends : hint_range(1.0, 1.4) = 1.2;
uniform float ripple_strength : hint_range(0.0, 2.0) = 0.3;
// How far the ripples shift what one sees through the surface.
uniform float refraction : hint_range(0.0, 2.0) = 0.5;
// How much brighter the sky is through the water, and how much the waves shade it.
uniform float sky_bright : hint_range(0.0, 4.0) = 1.25;
uniform float shading : hint_range(0.0, 4.0) = 1.3;
uniform sampler2D ripples : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cells : filter_linear_mipmap_anisotropic, repeat_enable;
group_uniforms;

// The water that the eye is in, from the script: the colour that it scatters, and what a metre
// of it takes of the light.
group_uniforms water;
uniform vec3 colour = vec3(0.05, 0.15, 0.2);
uniform vec3 takes = vec3(0.3, 0.1, 0.1);
// How much darker it gets with each metre down, as a part of that.
uniform float darker_down = 0.32;
// Metres from the eye straight up to the surface, how that lies there, and how much of the
// sea's swell it has.
uniform float to_surface = 1.0;
uniform vec3 surface_normal = vec3(0.0, 1.0, 0.0);
uniform float waves = 0.0;
// Where the current has taken the ripples, in metres.
uniform vec2 drift = vec2(0.0);
// The light of the sky, and that of the sun and the way to it.
uniform vec3 sky_light = vec3(1.0);
uniform vec3 sun_light = vec3(1.0);
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
// The places along a line of sight where beams are looked for: 0 for none.
uniform int beam_steps : hint_range(0, 32) = 8;
group_uniforms;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

vec2 ripple(vec2 at, float size, vec2 run) {
	return texture(ripples, (at - drift - run * TIME) / size).xy * 2.0 - 1.0;
}

// What is on the screen at [uv], from the eye.
vec3 seen_at(vec2 uv, mat4 to_view) {
	// Not quite endless where there is nothing.
	float depth = max(textureLod(depth_texture, uv, 0.0).r, 1e-7);
	vec4 seen = to_view * vec4(uv * 2.0 - 1.0, depth, 1.0);
	return seen.xyz / seen.w;
}

// The part of the light that is left [down] metres below the surface.
vec3 light_down(float down) {
	return exp(-takes * darker_down * max(down, 0.0));
}

// The light that [far] metres of water scatter to the eye, looking in the direction [along], from
// [down] metres below the surface on. All the way it gets darker or lighter with the depth.
vec3 scattered(float down, vec3 along, float far) {
	vec3 fades = takes * (1.0 - darker_down * along.y);
	return light_down(down) * takes / fades * (1.0 - exp(-fades * far));
}

void fragment() {
	mat3 to_world = mat3(INV_VIEW_MATRIX);
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 behind = to_world * seen_at(SCREEN_UV, INV_PROJECTION_MATRIX);
	float far = length(behind);
	vec3 along = behind / far;

	vec3 daylight = sky_light + sun_light * max(to_sun.y, 0.0);
	// As it goes on under water.
	vec3 beam = -refract(-to_sun, vec3(0.0, 1.0, 0.0), 1.0 / 1.33);

	// Where the line of sight comes to the surface, if it does.
	float rise = dot(along, surface_normal);
	float out_at = rise > 0.001 ? to_surface * surface_normal.y / rise : 1e6;
	vec2 slope = vec2(0.0);
	if (waves > 0.0 && out_at < 200.0) {
		float here = waves * swell_at(eye.xz, 0.0).z;
		for (int i = 0; i < 2; i++) {
			float higher = waves * swell_at(eye.xz + along.xz * out_at, 0.0).z - here;
			out_at = max(to_surface + higher, 0.02) / rise;
		}
		slope = waves * swell_at(eye.xz + along.xz * out_at, 0.0).xy;
	}
	vec3 place = eye + along * min(out_at, 500.0);
	slope += ripple_strength * (ripple(place.xz, 5.3, vec2(0.5, 0.2)) + 0.8 * ripple(place.zx + 3.0, 3.1, vec2(-0.3, 0.45)).yx + 0.25 * ripple(place.xz, 1.3, vec2(0.25, -0.2)));
	bool overhead = out_at < far;

	vec3 seen;
	if (overhead) {
		vec3 up = normalize(surface_normal + vec3(-slope.x, 0.0, -slope.y));
		float steep = clamp(dot(along, up), 0.0, 1.0);
		// How steeply the ray leaves the water: none of it does where this is less than nothing.
		// The edge is softer than in real water, or the ripples would make it a noise.
		float leaves = 1.0 - bends * bends * (1.0 - steep * steep);
		float window = 0.98 * smoothstep(-0.12, 0.42, leaves);

		vec3 bent = mat3(VIEW_MATRIX) * normalize(along - refraction * vec3(slope.x, 0.0, slope.y));
		vec4 on_screen = PROJECTION_MATRIX * vec4(bent, 1.0);
		vec2 uv = clamp(on_screen.xy / on_screen.w * 0.5 + 0.5, vec2(0.001), vec2(0.999));
		// Not something under water, that stands before the surface.
		vec3 found = to_world * seen_at(uv, INV_PROJECTION_MATRIX);
		if (dot(found, surface_normal) < to_surface * surface_normal.y) {
			uv = SCREEN_UV;
		}
		vec3 above = textureLod(screen_texture, uv, 0.0).rgb;
		// The sun is wide and soft from below.
		vec3 leaving = refract(along, -up, bends);
		float facing = dot(slope, vec2(to_sun.x, to_sun.z) + 0.4 * along.xz);
		above *= sky_bright * max(1.0 + shading * facing, 0.3);
		above += sun_light * 1.5 * pow(max(dot(leaving, to_sun), 0.0), 60.0);

		vec3 mirrored = reflect(along, -up);
		mirrored.y = min(mirrored.y, -0.02);
		mirrored = normalize(mirrored);
		vec3 mirror = colour * daylight * scattered(0.0, mirrored, 1000.0) * max(1.0 + shading * facing, 0.3);
		seen = mix(mirror, above, window);
		far = out_at;
	} else {
		vec3 thing = textureLod(screen_texture, SCREEN_UV, 0.0).rgb;
		float down = to_surface - dot(behind, surface_normal) / surface_normal.y;
		// The lines are where the beams come down.
		vec2 lit_from = (eye + behind).xz + beam.xz / max(beam.y, 0.2) * max(down, 0.0);
		float line = min(pow(light_on_bed(cells, lit_from) / 0.45, 3.5), 4.0) - 1.0;
		float sunny = sun_light.g * to_sun.y / max(daylight.g, 0.001);
		thing *= 1.0 + lines_on_bed * line * sunny * smoothstep(0.05, 0.6, down) * exp(-2.0 * down / lines_until);
		seen = thing * light_down(down);
	}

	vec3 light = colour * daylight * scattered(to_surface, along, far);
	if (beam_steps > 0 && beams > 0.0) {
		float reach = min(far, beams_until);
		// Each pixel looks at places of its own, so the steps don't show.
		float shift = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		vec3 sum = vec3(0.0);
		for (int i = 0; i < beam_steps; i++) {
			float gone = reach * (float(i) + shift) / float(beam_steps);
			vec3 at = along * gone;
			float down = max(to_surface - at.y, 0.0);
			vec2 from = (eye + at).xz + beam.xz / max(beam.y, 0.2) * down;
			float open = textureLod(cells, (from - drift * 0.2) / 7.0 + TIME * vec2(0.011, 0.007), 2.0).r * textureLod(cells, from.yx / 11.0 - TIME * vec2(0.006, 0.009), 2.0).r;
			sum += (smoothstep(0.1, 0.5, open) - 0.4) * exp(-takes * gone) * light_down(down) * smoothstep(0.0, 2.0, gone);
		}
		// Brightest towards the sun.
		float toward = 0.35 + pow(max(dot(along, beam), 0.0), 4.0);
		light += beams * colour * sun_light * takes * toward * sum * reach / float(beam_steps);
	}
	ALBEDO = max(seen * exp(-takes * far) + light, vec3(0.0));
}
