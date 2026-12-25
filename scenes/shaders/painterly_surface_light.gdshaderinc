// light() of the opaque painterly surfaces (painterly_light.gdshaderinc): skin, eyes, brows, gear and
// props. A shader includes this at its end. In fragment() it sets ROUGHNESS, METALLIC and SPECULAR, and
// what light() cannot read, in varyings that it declares:
//
//     varying float mirrored;   // SPECULAR again.
//     varying vec3 sky_tint;    // What ALBEDO was multiplied with for the sky's light alone (1 for nothing).

// How warm the edge of the sun's shadow is, for skin.
uniform float shadow_warmth : hint_range(0.0, 1.0) = 0.0;
// The light at the edges of what is lit, and how narrow it is.
uniform vec4 sheen_color : source_color = vec4(1.0, 0.95, 0.88, 1.0);
uniform float sheen_strength : hint_range(0.0, 1.0) = 0.06;
uniform float sheen_power : hint_range(1.0, 8.0) = 4.0;
// The light that the down on skin scatters, as much on dark skin as on pale. By moonlight it is
// down_night times as much: dark skin was nearly black then (#317).
uniform float down_strength : hint_range(0.0, 0.1) = 0.0;
uniform float down_night : hint_range(1.0, 40.0) = 20.0;

void light() {
	vec3 light = painterly_light(LIGHT_COLOR, LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT) / sky_tint;
	// The fill lights of the other materials are black here.
	if (light.g > 0.0) {
		float n_dot_l = dot(NORMAL, LIGHT);
		vec3 shadow = vec3(ATTENUATION);
		if (LIGHT_IS_DIRECTIONAL) {
			// The sun's attenuation is its shadow alone: the edge of that is as warm as the terminator.
			float edge = smoothstep(0.25, 0.6, ATTENUATION) * (1.0 - smoothstep(0.6, 1.0, ATTENUATION));
			shadow += vec3(0.2, 0.0, -0.04) * edge * shadow_warmth;
		}
		float edge_on = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), sheen_power) * smoothstep(-0.2, 0.6, n_dot_l);
		vec3 sheen = sheen_color.rgb * sheen_strength * edge_on * (1.0 - METALLIC);
		DIFFUSE_LIGHT += light * shadow * (painterly_lit(n_dot_l, reach) + sheen);
		DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL);
		vec3 f0 = mix(vec3(0.16 * mirrored * mirrored), ALBEDO, METALLIC);
		SPECULAR_LIGHT += light * painterly_glint(ATTENUATION, LIGHT_IS_DIRECTIONAL)
				* painterly_highlight(NORMAL, LIGHT, VIEW, ROUGHNESS, f0);
		if (down_strength > 0.0) {
			float moonlit = LIGHT_IS_DIRECTIONAL ? 1.0 - smoothstep(0.0, gi_fill_night_end, dot(light, vec3(0.2126, 0.7152, 0.0722))) : 0.0;
			vec3 own = ALBEDO / max(max(ALBEDO.r, max(ALBEDO.g, ALBEDO.b)), 0.01);
			SPECULAR_LIGHT += light * shadow * mix(vec3(1.0), own, 0.6) * smoothstep(-0.8, 0.8, n_dot_l)
					* down_strength * mix(1.0, down_night, moonlit);
		}
	}
}
