// What somebody wrote by hand (#546; docs/design/plots.md, "What is written"), on the mesh of scripts/world/hand_words.gd: a square for each letter, cut from a sheet of them.
//
// - No letter is twice the same: each is pulled out of shape a little by where on the board it stands.
// - A slate was written on before, and wiped: a square without a letter, under the others.
// - Chalk takes only on the high grains of a slate, more where the hand pressed, and leaves dust round each stroke. Paint has the streaks of the brush, and has come off here and there. Ink runs thin.
// - From afar all of that is smaller than a pixel, and then only its mean is left, or it would glitter; and the strokes get more than their share there, or one couldn't read them.
shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_back, diffuse_lambert, specular_schlick_ggx;

// How much of a pixel the letter takes, in alpha.
uniform sampler2D sheet : filter_linear_mipmap_anisotropic, repeat_disable;
// 0 chalk, 1 paint, 2 ink.
uniform int stuff = 0;

varying flat vec4 within;

float chance(vec2 at) {
	vec3 p = fract(vec3(at.xyx) * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise(vec2 at) {
	vec2 cell = floor(at);
	vec2 in_cell = smoothstep(0.0, 1.0, fract(at));
	return mix(mix(chance(cell), chance(cell + vec2(1.0, 0.0)), in_cell.x), mix(chance(cell + vec2(0.0, 1.0)), chance(cell + vec2(1.0, 1.0)), in_cell.x), in_cell.y);
}

void vertex() {
	within = CUSTOM0;
}

void fragment() {
	if (within.z == 0.0) {
		// Where a slate was wiped before, with a sleeve.
		vec2 edge = smoothstep(0.0, 0.3, 0.5 - abs(UV - 0.5));
		float wiped = noise(vec2(UV2.x * 9.0 + UV2.y * 14.0, UV2.y * 60.0 - UV2.x * 12.0)) * 0.6 + noise(UV2 * 11.0) * 0.6;
		ALBEDO = pow(COLOR.rgb, vec3(2.2));
		ALPHA = 0.15 * edge.x * edge.y * smoothstep(0.25, 1.0, wiped);
		SPECULAR = 0.1;
		ROUGHNESS = 1.0;
	} else {
		vec2 pixels = vec2(textureSize(sheet, 0));
		// Metres of the board in a pixel of the screen, and pixels of the sheet.
		float wide = max(length(dFdx(UV2)), length(dFdy(UV2)));
		float lod = max(log2(max(length(dFdx(UV * pixels)), length(dFdy(UV * pixels)))), 0.0);
		vec2 pulled = vec2(noise(UV2 * 34.0), noise(UV2 * 34.0 + 17.3)) - 0.5;
		// An edge that isn't smooth, as long as one sees it.
		float near = 1.0 - smoothstep(0.0007, 0.0022, wide);
		vec2 frays = (vec2(noise(UV2 * 420.0), noise(UV2 * 420.0 + 9.1)) - 0.5) * near;
		vec2 at = clamp(UV + (pulled * 5.5 + frays * (stuff == 0 ? 5.0 : 2.6)) / pixels, within.xy + 1.0 / pixels, within.zw - 1.0 / pixels);
		float stroke = texture(sheet, at).a;
		// What lies round it, which is none at the edge of its square, or one would see that.
		vec2 to_edge = min(UV - within.xy, within.zw - UV) * pixels;
		float round_it = textureLod(sheet, at, max(lod, 3.0)).a * smoothstep(0.0, 11.0, min(to_edge.x, to_edge.y));
		float pressed = noise(UV2 * 21.0 + 4.0);
		float covers;
		float rough = 1.0;
		vec3 tone = pow(COLOR.rgb, vec3(2.2));
		if (stuff == 0) {
			float grain = noise(UV2 * 560.0) * 0.55 + noise(UV2 * 240.0 + 3.7) * 0.45;
			float takes = smoothstep(0.33, 0.55, grain + 0.3 * (pressed - 0.3) + 0.3 * (round_it - 0.45));
			takes = mix(0.84, mix(0.22, 1.0, takes), 1.0 - smoothstep(0.0011, 0.003, wide));
			covers = max(stroke * takes * mix(0.8, 1.0, pressed), 0.16 * round_it * (0.4 + 1.1 * pressed));
			tone *= mix(0.9, 1.04, pressed);
		} else if (stuff == 1) {
			float streaks = noise(vec2(UV2.x * 60.0, UV2.y * 620.0));
			float off_it = noise(UV2 * 75.0 + 40.0) * 0.6 + noise(UV2 * 260.0) * 0.4;
			covers = stroke * (1.0 - 0.85 * near * smoothstep(0.69, 0.79, off_it));
			tone *= 1.0 + near * 0.22 * (streaks - 0.5) + 0.16 * (pressed - 0.5);
			rough = 0.72;
		} else {
			covers = stroke * mix(0.66, 1.0, smoothstep(0.1, 0.6, pressed));
		}
		ALBEDO = tone;
		ALPHA = clamp(covers * (1.0 + 0.28 * min(lod, 3.0)), 0.0, 1.0) * COLOR.a;
		ROUGHNESS = rough;
		SPECULAR = stuff == 1 ? 0.35 : 0.1;
	}
}
