// Snow or dry sand that a foot kicks up (#335; docs/design/world-building.md, "Tracks in snow and sand"): soft clouds
// that spread and sink, and grains that fly and fall. The mesh is that of scripts/world/foot_puffs.gd, and each puff
// moves by itself from when it began.
shader_type spatial;
render_mode cull_disabled, depth_draw_never, skip_vertex_transform, specular_disabled, shadows_disabled;

uniform float time = 0.0;
uniform sampler2D variation : filter_linear_mipmap, repeat_enable;
// How thick a cloud is at most.
uniform float thick : hint_range(0.0, 1.0) = 0.95;

varying flat vec3 v_colour;
varying flat float v_much;
varying flat float v_grain;
varying flat vec2 v_part;
varying float v_above;

float random(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void vertex() {
	float age = time - INSTANCE_CUSTOM.x;
	float seed = INSTANCE_CUSTOM.y * 97.0 + UV2.y * 7.31;
	float hangs = INSTANCE_CUSTOM.z;
	float speed = INSTANCE_CUSTOM.w;
	float much = COLOR.a;
	vec3 chance = vec3(random(seed), random(seed + 1.7), random(seed + 3.1));
	float grain = UV2.x;
	float lasts = hangs * mix(mix(0.55, 1.0, chance.x), 0.7, grain);
	float life = age / lasts;
	float round_it = TAU * random(seed + 5.3);
	// Away from the foot, and with who runs more of it back, as the foot pushes off.
	vec3 out_to = vec3(sin(round_it), 0.0, cos(round_it) * 1.3 - 0.12 * speed);
	vec3 at;
	float wide;
	if (grain > 0.5) {
		float go = mix(0.3, 1.0, chance.y) * mix(0.5, 1.0, min(much, 1.5));
		at = vec3(0.05 * sin(round_it), 0.0, 0.12 * cos(round_it)) + out_to * go * age * 0.75;
		at.y = (0.5 + 1.1 * chance.z) * go * 1.35 * age - 4.9 * age * age;
		wide = hangs * hangs * mix(0.0025, 0.009, chance.x * chance.x) * step(0.0, at.y) * step(chance.z, 0.35 + 0.65 * much);
	} else {
		float spread = 1.0 - exp(-3.2 * age);
		at = vec3(0.04 * sin(round_it), 0.0, 0.1 * cos(round_it)) + out_to * spread * mix(0.08, 0.26, chance.y) * (0.5 + 0.7 * much);
		at.y = 0.02 + spread * mix(0.04, 0.34, chance.z) * (0.3 + 0.8 * much) - 0.05 * life * life;
		wide = mix(0.06, 0.13, chance.x) * (0.5 + 0.7 * much) * (0.6 + 1.6 * spread);
	}
	if (age < 0.0 || life >= 1.0) {
		wide = 0.0;
	}
	vec3 middle = (MODEL_MATRIX * vec4(at, 1.0)).xyz;
	vec3 seen = (VIEW_MATRIX * vec4(middle, 1.0)).xyz;
	// A grain is never thinner than a pixel, or it flickers.
	float pixel = -seen.z / (PROJECTION_MATRIX[1][1] * 0.5 * VIEWPORT_SIZE.y);
	float grown = grain > 0.5 && wide > 0.0 ? max(wide, 0.75 * pixel) : wide;
	v_much = grain > 0.5 ? (wide / max(grown, 0.0001)) * min(4.0 * (1.0 - life), 1.0)
			: thick * min(much, 1.2) * pow(1.0 - life, 1.4) * smoothstep(0.0, 0.05, age);
	float turned = TAU * chance.y + (chance.z - 0.5) * age;
	vec2 corner = mat2(vec2(cos(turned), sin(turned)), vec2(-sin(turned), cos(turned))) * UV * grown;
	VERTEX = seen + vec3(corner, 0.0);
	v_above = ((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - MODEL_MATRIX[3].xyz).y;
	NORMAL = vec3(0.0, 0.0, 1.0);
	v_colour = COLOR.rgb;
	v_grain = grain;
	v_part = chance.xz;
}

void fragment() {
	float away = length(UV);
	float alpha;
	if (v_grain > 0.5) {
		// A crumb, not a ball.
		float round_it = atan(UV.y, UV.x);
		float uneven = 1.3 + 0.3 * sin(2.0 * round_it + TAU * v_part.x) + 0.2 * sin(3.0 * round_it + TAU * v_part.y);
		alpha = 1.0 - smoothstep(0.75, 1.0, away * uneven);
	} else {
		float uneven = texture(variation, 0.05 * UV + v_part).r + 0.5 * texture(variation, 0.13 * UV + v_part.yx).g;
		alpha = (1.0 - smoothstep(0.0, 1.0, away)) * clamp(2.2 * uneven - 0.9, 0.0, 1.4);
		// It ends softly where it meets the ground.
		alpha *= smoothstep(-0.03, 0.07, v_above);
	}
	// Lit as what lies on the ground. Said here, for before this it is turned round on the side that faces away.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	// Darker below, or snow is not seen on snow.
	ALBEDO = v_colour * mix(0.62, 1.0, smoothstep(0.0, 0.3, v_above));
	SPECULAR = 0.0;
	ALPHA = clamp(alpha * v_much, 0.0, 1.0);
}
