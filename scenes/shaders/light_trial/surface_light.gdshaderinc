// light() of the opaque materials of the trial: see smooth_light.gdshaderinc. A shader sets
// ROUGHNESS, METALLIC and SPECULAR in fragment(), and has a varying `mirrored`: SPECULAR again,
// which light() cannot read.
void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	vec3 light = painterly_light(LIGHT_COLOR, LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT);
	vec3 shadow = vec3(ATTENUATION);
	if (LIGHT_IS_DIRECTIONAL) {
		// The sun's attenuation is its shadow alone: the edge of that is as warm as the terminator.
		float edge = smoothstep(0.25, 0.6, ATTENUATION) * (1.0 - smoothstep(0.6, 1.0, ATTENUATION));
		shadow += vec3(0.2, 0.0, -0.04) * edge * shadow_warmth;
	}
	DIFFUSE_LIGHT += light * shadow * (smooth_lit(n_dot_l, reach) + smooth_sheen(NORMAL, VIEW, n_dot_l) * (1.0 - METALLIC));
	DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL);
	vec3 f0 = mix(vec3(0.16 * mirrored * mirrored), ALBEDO, METALLIC);
	SPECULAR_LIGHT += light * glint(ATTENUATION, LIGHT_IS_DIRECTIONAL) * smooth_highlight(NORMAL, LIGHT, VIEW, ROUGHNESS, f0);
}
