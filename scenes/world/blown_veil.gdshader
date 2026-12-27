// Snow or dry sand that the wind drives low over the ground, or off a ridge (#336; docs/design/world-building.md, "Glints,
// and what the wind blows"). The mesh is that of scripts/world/blown_veils.gd: a row of soft clouds, that runs along a
// path over the ground and turns to who looks at it. An instance has numbers for this in place of its matrix.
shader_type spatial;
render_mode cull_disabled, depth_draw_never, skip_vertex_transform, specular_disabled, shadows_disabled;

uniform float time = 0.0;
// The way the wind goes, and how fast.
uniform vec3 wind = vec3(0.864, 0.503, 5.5);
uniform sampler2D variation : filter_linear_mipmap, repeat_enable;
// How thick a cloud is at most.
uniform float thick : hint_range(0.0, 1.0) = 0.8;

varying flat vec3 v_colour;
varying float v_much;
varying vec2 v_grain;

float random(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

// How high the path is, 0 to 1 along it, by the first three of its heights and the last two.
float path_at(float along, vec3 first, vec2 last) {
	float at = clamp(along, 0.0, 1.0) * 4.0;
	float high = mix(first.x, first.y, min(at, 1.0));
	high = mix(high, first.z, clamp(at - 1.0, 0.0, 1.0));
	high = mix(high, last.x, clamp(at - 2.0, 0.0, 1.0));
	return mix(high, last.y, clamp(at - 3.0, 0.0, 1.0));
}

void vertex() {
	float aside_rises = MODEL_MATRIX[1].z;
	float path = MODEL_MATRIX[2].x;
	float high = MODEL_MATRIX[2].y;
	float wide = MODEL_MATRIX[2].z;
	vec3 from = MODEL_MATRIX[3].xyz;
	float age = time - INSTANCE_CUSTOM.x;
	float lives = INSTANCE_CUSTOM.y;
	float seed = INSTANCE_CUSTOM.z * 91.0 + UV2.y * 5.17;
	float grows = INSTANCE_CUSTOM.w;
	float life = age / lives;
	vec3 chance = vec3(random(seed), random(seed + 1.7), random(seed + 3.1));

	float row = path - wind.z * lives;
	float along = wind.z * age + row * clamp(UV2.x + 0.12 * (chance.x - 0.5), 0.0, 1.0);
	float aside = (chance.y - 0.5) * wide;
	// What blows off a ridge spreads.
	float size = mix(1.0, 0.25 + 1.1 * along / path, grows);
	float half_width = 0.5 * row * mix(0.3, 0.5, chance.z) * size;
	float tall = high * mix(0.6, 1.0, chance.x) * size;
	if (age < 0.0 || life >= 1.0) {
		half_width = 0.0;
		tall = 0.0;
	}
	vec2 across = vec2(-wind.y, wind.x);
	vec3 middle = from + vec3(wind.x * along + across.x * aside, 0.0, wind.y * along + across.y * aside);
	vec3 to_eye = INV_VIEW_MATRIX[3].xyz - middle;
	vec2 right = normalize(vec2(to_eye.z, -to_eye.x) + vec2(1e-5));
	// It lies on the ground all along its foot.
	vec2 foot = right * UV.x * half_width;
	float on = path_at((along + dot(foot, wind.xy)) / path, MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].xy) + (aside + dot(foot, across)) * aside_rises;
	vec3 at = vec3(middle.x + foot.x, from.y + on, middle.z + foot.y);
	at += normalize(vec3(0.0, 1.0, 0.0) + 0.7 * INV_VIEW_MATRIX[1].xyz) * UV.y * tall;
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	v_colour = COLOR.rgb;
	float away = length(to_eye);
	v_much = COLOR.a * thick * smoothstep(0.0, 0.3, life) * (1.0 - smoothstep(0.55, 1.0, life)) * smoothstep(0.8, 2.5, away);
	// Its own grain is drawn out along the wind, and runs through it.
	v_grain = vec2(dot(foot, wind.xy) + 0.35 * dot(foot, across), UV.y * tall) / vec2(9.0 + 2.0 * high, 1.2 + 2.0 * high) + chance.xy - vec2(0.09 * age, 0.0);
}

void fragment() {
	float shape = 1.0 - UV.x * UV.x;
	// It ends softly at the ground and above.
	shape *= shape * smoothstep(0.0, 0.3, UV.y) * (1.0 - smoothstep(0.3, 1.0, UV.y));
	float uneven = texture(variation, v_grain).r + 0.6 * texture(variation, 2.7 * v_grain).g;
	// Darker below, or snow is not seen on snow.
	ALBEDO = v_colour * mix(vec3(0.5, 0.57, 0.7), vec3(1.0), smoothstep(0.1, 0.65, UV.y));
	ALPHA = clamp(shape * v_much * clamp(3.0 * uneven - 1.7, 0.0, 1.6), 0.0, 1.0);
}

void light() {
	// Light goes through it: as light as the ground from most sides, and lighter towards the sun.
	float through = 0.5 + 0.5 * dot(-VIEW, LIGHT);
	DIFFUSE_LIGHT += (0.5 + 0.9 * through * through * through) * ATTENUATION * LIGHT_COLOR / PI;
}
