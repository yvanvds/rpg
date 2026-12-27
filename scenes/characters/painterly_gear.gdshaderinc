// A gear piece (docs/design/gear.md): up to three tints, each with a roughness and a
// metal of its own. tools/blender/fit_gear.py bakes each piece a light albedo and a tint mask (R, G and
// B where the primary, secondary and trim channels lie); the albedo is multiplied by the channel's tint
// there and left as it is where the mask is black. CharacterGear sets the tints per instance, so every
// character wearing a piece shares the one material. See painterly.gdshaderinc.
// painterly_gear.gdshader is this; painterly_woven_gear.gdshader adds a normal map and a weave (WOVEN).

#define GETS_WET
#include "res://scenes/characters/painterly.gdshaderinc"

uniform sampler2D tint_mask : hint_default_black, filter_linear_mipmap;
instance uniform vec4 tint_primary : source_color = vec4(1.0);
instance uniform vec4 tint_secondary : source_color = vec4(1.0);
instance uniform vec4 tint_trim : source_color = vec4(1.0);
// For the primary, secondary and trim channels, and for the rest.
uniform vec4 roughness = vec4(0.85);
uniform vec4 metal = vec4(0.0);
// How much rougher a place is that is painted dark.
uniform float roughness_painted : hint_range(0.0, 1.0) = 0.1;
// 0.5 mirrors 4% of what falls straight on it, where it is not metal.
uniform float mirror : hint_range(0.0, 1.0) = 0.35;
// Under an open sky a metal would be as blue as that sky: this takes some of it away (painterly_sky_tint()).
uniform vec3 metal_warmth = vec3(1.5, 0.94, 0.52);
// Wet: how much water each channel takes, 0 to 1, and gets dark by; on what takes none it stands in drops. And
// how rough it is then. CharacterWetness says it for each material (GearPiece).
uniform vec4 soaks = vec4(1.0);
uniform float wet_roughness : hint_range(0.0, 1.0) = 0.6;
#ifdef WOVEN
// The piece's own folds, hems and seams, and the weave of its cloth, a texture that repeats: one unit of UV is
// uv_metres of cloth, and the texture shows weave_metres of it.
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform sampler2D weave_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float weave_metres = 0.0224;
uniform float weave_strength : hint_range(0.0, 2.0) = 0.6;
// The threads each way in the texture: where a pixel is about as wide as a thread, the weave is gone, or it would
// show as a coarse grid of its own.
uniform float weave_threads = 32.0;
uniform float uv_metres = 0.7;
#endif
varying float mirrored;
varying vec3 sky_tint;

void fragment() {
	if (painterly_hidden()) {
		discard;
	}
	vec4 mask = vec4(texture(tint_mask, UV).rgb, 0.0);
	mask.a = 1.0 - min(mask.r + mask.g + mask.b, 1.0);
	vec3 dye = mask.r * tint_primary.rgb + mask.g * tint_secondary.rgb + mask.b * tint_trim.rgb + vec3(mask.a);
	mask /= mask.r + mask.g + mask.b + mask.a;
	vec3 painted = painterly_albedo(UV).rgb;
	METALLIC = dot(metal, mask);
	sky_tint = painterly_sky_tint(METALLIC, metal_warmth, NORMAL, VIEW, INV_VIEW_MATRIX);
	vec3 color = painted * dye;
	float dark = 1.0 - dot(painted, vec3(0.2126, 0.7152, 0.0722));
	ROUGHNESS = clamp(dot(roughness, mask) + (dark - 0.5) * roughness_painted, 0.12, 1.0);
	mirrored = mirror;
	float wet = wetness();
	float soaked = 0.0;
	// Not by how wet it is here: the drops ask the pixels beside this one.
	if (wet_amounts.x > 0.0) {
		float takes = dot(soaks, mask);
		soaked = wet * takes;
		// Water between the threads: darker, and its colour richer. It stays opaque.
		color = mix(color, color * (0.30 + 0.34 * color), soaked);
		ROUGHNESS = mix(ROUGHNESS, wet_roughness, soaked);
		mirrored = mix(mirrored, 0.42, soaked);
		if (soaks != vec4(1.0)) {
			vec4 drops = wet_drops(wet) * (1.0 - takes);
			NORMAL = wet_bump(NORMAL, VERTEX, drops.xyz);
			float drop = drops.w;
			ROUGHNESS = mix(ROUGHNESS, 0.12, drop * 0.85);
			// From farther off the drops only make it glisten a little.
			ROUGHNESS *= 1.0 - 0.22 * wet * (1.0 - takes) * (1.0 - drop);
			color *= 1.0 - 0.12 * wet * (1.0 - takes);
		}
	}
	ALBEDO = color * sky_tint;
#ifdef WOVEN
	vec2 folds = texture(normal_texture, UV).rg * 2.0 - 1.0;
	vec2 cloth = UV * uv_metres / weave_metres;
	vec2 weave = texture(weave_texture, cloth).rg * 2.0 - 1.0;
	float threads_in_pixel = max(length(dFdx(cloth)), length(dFdy(cloth))) * weave_threads;
	weave *= weave_strength * (1.0 - 0.45 * soaked) * (1.0 - smoothstep(0.25, 0.6, threads_in_pixel));
	NORMAL_MAP = vec3((folds * normal_strength + weave) * 0.5 + 0.5, 1.0);
#endif
	SPECULAR = mirrored;
	EMISSION = dust_on_them(NORMAL, VERTEX, INV_VIEW_MATRIX);
}
