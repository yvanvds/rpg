// The grass of the open world (#283, #330; docs/design/world-building.md, "The grass"): tufts of
// blades, and flowers and seed heads on stems. The meshes are those of
// scripts/world/grass_meshes.gd, which only say which part of which blade a vertex is, and
// the tufts are those of grass_tufts.glsl, which works out all that is the same for a tuft: this
// only bends the blades, and lights them.
shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, diffuse_burley, specular_schlick_ggx;

#include "res://scenes/shaders/cloud_cover.gdshaderinc"
#include "res://scenes/shaders/rain.gdshaderinc"
#include "res://scenes/shaders/dust.gdshaderinc"
#include "res://scenes/shaders/canopy.gdshaderinc"

// Seconds that a fair wind takes for as far as it has blown (Wind.blown).
uniform float wind_time = 0.0;
// The way the wind goes.
uniform vec2 wind_way = vec2(0.86, 0.5);

group_uniforms look;
uniform vec3 straw : source_color = vec3(0.66, 0.58, 0.34);
uniform vec3 seeds : source_color = vec3(0.6, 0.5, 0.36);
uniform vec3 flower_white : source_color = vec3(0.92, 0.9, 0.84);
uniform vec3 flower_yellow : source_color = vec3(0.9, 0.72, 0.16);
uniform vec3 flower_blue : source_color = vec3(0.45, 0.42, 0.75);
uniform vec3 flower_pink : source_color = vec3(0.74, 0.42, 0.58);
uniform vec3 flower_red : source_color = vec3(0.82, 0.15, 0.08);
uniform vec3 flower_violet : source_color = vec3(0.55, 0.32, 0.7);
// How much darker it is between the blades, and how much lighter at their tips.
uniform float foot = 0.42;
uniform float tip = 1.2;
group_uniforms;

// -- The light -------------------------------------------------------------------
// The engine's own, as on the ground, because the one must go over into the other: so not the painterly
// light of leaves and props, which matches it by day, at dusk and at night (#317).
uniform float shine : hint_range(0.0, 1.0) = 0.25;
uniform float shines_through : hint_range(0.0, 1.0) = 0.35;

varying vec3 v_colour;
// How far up it is (0 to 1), and how near by.
varying vec2 v_up_near;
// How much of the sky's light comes to it through the crowns of a forest.
varying float v_sky_open;
// The magic dust on it.
varying vec3 v_dust;

void fragment() {
	ALBEDO = v_colour;
	ROUGHNESS = mix(0.75, 0.62, rain_state.x);
	SPECULAR = shine * v_up_near.x * v_up_near.y * (1.0 - 0.5 * rain_state.x);
	BACKLIGHT = v_colour * shines_through * v_up_near.x;
	float between = mix(1.0, smoothstep(-0.35, 0.6, v_up_near.x), v_up_near.y);
	AO = between * v_sky_open;
	// It is dark between the blades in the sun too, and not under the crowns.
	AO_LIGHT_AFFECT = 0.7 * (1.0 - between) / max(1.0 - AO, 0.001);
	EMISSION = v_dust;
	// Both sides of a blade have the light of the side that is up.
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}

// --------------------------------------------------------------------------------

vec2 turned(float angle) {
	return vec2(cos(angle), sin(angle));
}

void vertex() {
	// The instance: as Tuft of grass_tufts.glsl.
	mat4 rows = transpose(MODEL_MATRIX);
	vec3 foot_at = rows[0].xyz;
	float high = rows[0].w;
	vec2 bend = rows[1].xy;
	float half_width = rows[1].z;
	float spread = rows[1].w;
	vec2 rises = rows[2].xy;
	float kind = rows[2].z;
	float chance = rows[2].w;
	float near = COLOR.a;
	vec4 plain = INSTANCE_CUSTOM;

	float t = VERTEX.y;
	float blade = CUSTOM0.w;
	float lean = CUSTOM0.y;
	bool weed = kind == 1.0;
	bool stem = kind >= 2.0;
	float stands = 1.0 - smoothstep(0.0, 0.1, blade - mix(0.45, 1.0, near));
	if (weed) {
		lean = 0.75 + 0.5 * lean;
		stands *= step(blade, 0.6);
	} else if (stem) {
		lean *= 0.45;
	}
	float own_high = high * CUSTOM0.z * stands;

	float angle = chance * TAU * 5.0;
	vec2 c = turned(angle);
	vec2 root = vec2(c.x * VERTEX.x - c.y * VERTEX.z, c.y * VERTEX.x + c.x * VERTEX.z) * spread;
	vec2 facing = turned(CUSTOM0.x + angle);

	// Every blade trembles in its own time, more in a gust, which bends it too.
	float gust = length(bend);
	float phase = chance * TAU + 2.0 * blade + dot(foot_at.xz, wind_way) * 0.9;
	float tremble = (0.6 * sin(wind_time * 5.1 - phase) + 0.4 * sin(wind_time * 8.3 - 1.7 * phase)) * (0.2 + 1.4 * gust) * near;
	float gives = mix(0.8, 1.2, blade) * (weed ? 0.35 : 1.0);
	bend = bend * gives + facing * lean * 0.62;
	if (kind < 0.0) {
		// One of a clump, which leans out of it.
		bend += turned(fract(-kind) * TAU / 0.99) * (floor(-kind) - 1.0) / 32.0;
	}
	bend += (0.1 * wind_way + 0.08 * vec2(-wind_way.y, wind_way.x)) * tremble * gives;
	// It keeps its length: what bends far comes down.
	float far = dot(bend, bend);
	bend *= inversesqrt(1.0 + 0.55 * far);
	float droop = inversesqrt(1.0 + 0.9 * far);
	float curve = t * mix(0.35, 1.0, t);
	vec3 along = vec3(bend.x * curve, t * mix(1.0, droop, t), bend.y * curve) * own_high;
	vec3 tangent = normalize(vec3(bend.x * (0.35 + 1.3 * t), mix(1.0, droop, t), bend.y * (0.35 + 1.3 * t)));
	vec3 at = foot_at + vec3(root.x, dot(root, rises) - 0.015, root.y) + along;

	// Turned to who looks at it, or many blades would be only a line.
	vec3 look_at = at - INV_VIEW_MATRIX[3].xyz;
	vec2 side = vec2(-facing.y, facing.x);
	vec2 across = normalize(vec2(-look_at.z, look_at.x) + vec2(1e-5));
	across *= dot(across, side) < 0.0 ? -1.0 : 1.0;
	side = normalize(mix(side, across, mix(0.75, 0.3, near)));
	at.xz += side * UV.x * half_width * stands;

	// Dark between the blades and lighter at their tips, more so in a gust, which shows as a wave.
	float dry = step(1.0 - plain.a, fract(blade * 7.31 + chance));
	vec3 own = mix(COLOR.rgb * mix(0.82, 1.18, blade), straw, 0.65 * dry);
	own *= mix(foot, tip, t) * (1.0 + 0.3 * gust * t);
	v_colour = mix(plain.rgb * (1.0 + 0.15 * gust), own, mix(0.35, 1.0, near));

	// The shade of the clouds, as on the ground, on the part of its light that is the sun's.
	float sun_part = 1.0 / (1.0 + 0.6 * cloud_state.w);
	v_colour *= mix(1.0, cloud_light_from_here(foot_at), sun_part);
	// Darker when it is wet, as the ground.
	v_colour *= rain_state.x > 0.0 ? 1.0 - 0.3 * rain_state.x * rain_reaches(foot_at.xz) : 1.0;
	// Dust lies on the tips of some blades.
	float dusted = fract(blade * 13.7 + 5.0 * chance);
	v_dust = dust_lies > 0.0 ? dust_shine(fract(dusted * 31.0)) * step(dusted, 0.3 * dust_lies) * smoothstep(0.65, 1.0, t) * 0.45 * near : vec3(0.0);

	if (stem && CUSTOM1 != vec4(0.0)) {
		// A head of petals, or of seeds, on the stem's end: on CUSTOM1.x out and .y aside of it, turned
		// by .z, the .w-th of them, and of the middle where that is below 0.
		vec4 head = CUSTOM1;
		bool middle = head.w < 0.0;
		vec2 out_ = turned(head.z + angle);
		vec2 aside = vec2(-out_.y, out_.x);
		float whole = min(stands, smoothstep(0.02, 0.1, high));
		if (kind >= 3.0) {
			// As Meadows.SMALL has them.
			int which = int(6.0 * (kind - 3.0));
			vec3 petals = which == 0 ? flower_white : which == 1 ? flower_yellow : which == 2 ? flower_pink : which == 3 ? flower_blue : which == 4 ? flower_red : flower_violet;
			float size = which == 0 ? 0.021 : which == 1 ? 0.013 : 0.015;
			size = max(size * mix(0.85, 1.2, blade), 1.3 * half_width) * whole;
			float cup = which == 0 ? 0.15 : which == 1 ? 0.5 : 0.8;
			at += (vec3(out_.x, cup, out_.y) * head.x + vec3(aside.x, 0.0, aside.y) * head.y) * size;
			v_colour = middle ? flower_yellow * 0.8 : petals * mix(0.75, 1.05, head.x);
		} else if (!middle) {
			// The petals lie along the stem, one above the other.
			at += tangent * (head.w * 0.1 + head.x * 0.035) * whole;
			at += vec3(out_.x, 0.0, out_.y) * (head.x * 0.008 + head.y * 0.012) * max(1.0, half_width / 0.004) * whole;
			v_colour = seeds * mix(0.8, 1.15, chance);
		}
	}

	// It faces mostly up as the ground does, so that the field is lit as one; near by the blades
	// have some light and shade of their own.
	vec3 up = normalize(vec3(-rises.x, 1.0, -rises.y));
	vec3 face = normalize(cross(tangent, vec3(side.x, 0.0, side.y)));
	face *= face.y < 0.0 ? -1.0 : 1.0;
	NORMAL = normalize(mat3(VIEW_MATRIX) * mix(up, face, 0.45 * near));
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	v_up_near = vec2(t, near);
	v_sky_open = canopy_open(foot_at);
}
