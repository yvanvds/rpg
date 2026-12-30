// What flies up where the club of a guard tree comes down (#460; docs/design/trees-and-foliage.md, "The guard trees"): dust that rolls outward and hangs, crumbs of earth and leaves that whirl. The mesh
// is that of scripts/world/guard_dust.gd, and each part of it moves by itself.
shader_type spatial;
render_mode cull_disabled, depth_draw_never, skip_vertex_transform, specular_disabled, shadows_disabled, vertex_lighting;

// How many seconds ago it began, a chance, how large it is, and 1 for bark that only falls down.
instance uniform vec4 how = vec4(0.0, 0.5, 1.0, 0.0);
uniform sampler2D variation : filter_linear_mipmap, repeat_enable;
uniform vec4 dust : source_color = vec4(0.62, 0.52, 0.39, 1.0);
uniform vec4 earth : source_color = vec4(0.24, 0.17, 0.11, 1.0);
uniform vec4 leaf : source_color = vec4(0.46, 0.33, 0.13, 1.0);
uniform float thick : hint_range(0.0, 1.0) = 0.55;

varying flat vec3 v_colour;
varying flat float v_much;
varying flat float v_kind;
varying flat vec3 v_part;
varying float v_above;

float random(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void vertex() {
	float age = how.x;
	float size = how.z;
	float seed = how.y * 97.0 + UV2.y * 7.31;
	vec3 chance = vec3(random(seed), random(seed + 1.7), random(seed + 3.1));
	float turn = TAU * random(seed + 5.3);
	vec3 out_to = vec3(sin(turn), 0.0, cos(turn));
	vec3 at;
	vec2 corner = UV;
	float wide;
	float much;
	if (UV2.x < 0.5) {
		// Dust: fast outward along the ground, slower and slower; some of it goes up.
		float life = age / mix(0.8, 2.3, chance.x);
		float spread = 1.0 - exp(-4.2 * age);
		float up = chance.z * chance.z;
		at = out_to * (0.35 + spread * mix(0.5, 2.5, chance.y) * (1.0 - 0.55 * up)) + vec3(0.0, 0.12 + spread * (0.25 + 1.5 * up) + 0.12 * age, 0.0);
		at.xz += vec2(0.86, 0.5) * 0.28 * age * age * 0.4;
		wide = mix(0.3, 0.62, chance.x) * (0.55 + 1.5 * spread + 0.25 * age);
		much = thick * pow(max(1.0 - life, 0.0), 1.5) * smoothstep(0.0, 0.06, age) * (1.0 - how.w * 0.6);
		if (how.w > 0.5) {
			at = out_to * 0.5 * chance.y + vec3(0.0, -0.6 * age * (0.5 + chance.z), 0.0);
			wide *= 0.6;
		}
	} else if (UV2.x < 1.5) {
		float go = mix(0.5, 1.0, chance.y);
		at = out_to * (0.3 + go * mix(0.6, 2.4, chance.x) * age) + vec3(0.0, mix(1.6, 5.2, chance.z * chance.z) * go * age - 4.9 * age * age, 0.0);
		if (how.w > 0.5) {
			at = out_to * chance.y * 1.2 + vec3(0.0, -4.9 * age * age * 2.8, 0.0);
		}
		wide = mix(0.012, 0.055, chance.x * chance.x * chance.x) * (how.w > 0.5 ? 1.6 : 1.0);
		much = how.w > 0.5 ? step(age, 1.0) : step(-0.03, at.y);
	} else {
		// A leaf goes up with the dust and sails down.
		float life = age / mix(1.9, 3.1, chance.x);
		float spread = 1.0 - exp(-2.6 * age);
		float up = mix(0.7, 2.3, chance.z);
		at = out_to * (0.4 + spread * mix(0.7, 2.6, chance.y)) + vec3(0.0, up * sin(PI * min(pow(life, 0.55), 1.0)), 0.0);
		at.xz += 0.16 * vec2(sin(3.1 * age + 9.0 * chance.x), cos(2.7 * age + 9.0 * chance.y));
		wide = mix(0.035, 0.065, chance.y);
		much = step(life, 1.0) * (1.0 - how.w * step(0.4, chance.x));
		corner.y *= 0.6 * abs(cos(7.0 * age + 6.0 * chance.z)) + 0.12;
	}
	at *= size;
	if (UV2.x < 0.5) {
		wide *= size;
	}
	float turned = TAU * chance.y + (UV2.x < 0.5 ? (chance.z - 0.5) * 0.7 : 5.0 * (chance.z - 0.5)) * age;
	vec3 seen = (VIEW_MATRIX * MODEL_MATRIX * vec4(at, 1.0)).xyz;
	v_much = age < 0.0 ? 0.0 : much;
	wide = v_much <= 0.0 ? 0.0 : wide;
	VERTEX = seen + vec3(mat2(vec2(cos(turned), sin(turned)), vec2(-sin(turned), cos(turned))) * corner * wide, 0.0);
	v_above = ((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - MODEL_MATRIX[3].xyz).y + 100.0 * how.w;
	NORMAL = vec3(0.0, 0.0, 1.0);
	v_kind = UV2.x;
	v_colour = UV2.x < 0.5 ? dust.rgb * mix(0.85, 1.1, chance.z) : UV2.x < 1.5 ? earth.rgb * mix(0.7, 1.5, chance.y) : leaf.rgb * mix(vec3(0.7, 0.8, 0.8), vec3(1.35, 1.0, 0.8), chance.y);
	v_part = chance;
}

void fragment() {
	float away = length(UV);
	float alpha;
	if (v_kind < 0.5) {
		float uneven = texture(variation, 0.13 * UV + v_part.xz).r + 0.5 * texture(variation, 0.33 * UV + v_part.zx).g;
		alpha = (1.0 - smoothstep(0.1, 1.0, away)) * clamp(2.2 * uneven - 0.9, 0.0, 1.3);
		// Softly where it meets the ground.
		alpha *= smoothstep(-0.05, 0.3, v_above);
	} else if (v_kind < 1.5) {
		float turn = atan(UV.y, UV.x);
		alpha = 1.0 - smoothstep(0.8, 1.0, away * (1.25 + 0.3 * sin(2.0 * turn + TAU * v_part.x) + 0.2 * sin(3.0 * turn + TAU * v_part.y)));
	} else {
		// Pointed at both ends.
		alpha = 1.0 - smoothstep(0.85, 1.0, abs(UV.y) + UV.x * UV.x);
	}
	// Lit as what lies on the ground.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = v_colour;
	SPECULAR = 0.0;
	ALPHA = clamp(alpha * v_much, 0.0, 1.0);
}
