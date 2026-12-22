// The painterly prop look (docs/DESIGN.md, "Art direction"): an albedo
// texture times a tint, an optional normal map, and the banded light,
// rim light and painted highlight characters use too
// (scenes/shaders/painterly_light.gdshaderinc), so props and characters
// match. It is made for the props of the AI asset pipeline: a low-poly mesh
// with an albedo and a normal map baked from the dense raw model
// (tools/blender/cleanup_generated.py).
//
// The characters' skin scatter, vertex-colour occlusion and body zones are
// left out: a warm glow at the terminator would look wrong on wood or metal,
// and a prop's vertex colours mean nothing.
//
// The normal map is for broad forms only (plank edges, bevels, a barrel's
// bulge), and subtle: normal_strength defaults to 0.5.
// - With only a few light bands, fine normal detail makes the band edges
//   zigzag, which reads as noise, not as painted steps.
// - The albedo already has its shading painted in, so a strong normal map
//   would shade the surface twice.
// Without a normal map (normal_texture unset), the surface keeps the
// mesh's own normals.
//
// Wear (#89): how worn a prop looks is a property of each instance, not of
// the mesh. The instance uniform `wear` goes from 0 (new) to 1 (battered),
// so every instance of a prop shares one material; set it with
// PropCondition.set_wear() (scripts/world/prop_condition.gd). The cleanup
// bakes a condition mask beside each model (R cavities, G convex edges,
// B metal), and as wear rises:
// - the cavities darken and gather grime;
// - the edges get lighter, scuffed;
// - the metal takes on rust;
// - the whole surface loses a little saturation.
// Each effect spreads from where its mask is strongest as wear rises,
// instead of fading in everywhere at once, so it keeps the mask's broad,
// painted shapes. Without a condition mask (condition_mask unset) there is
// no wear at all: the default is transparent, and the mask's alpha gates
// every effect.
//
// Brightness (#201): the instance uniform `brightness` multiplies the albedo,
// so one tree's bark can be darker than the next one's in the same material
// (scripts/world/procedural_tree.gd). The copies in a MultiMesh share their
// instance uniforms, so there it comes from the copy's custom data (red;
// none is 0 and changes nothing).
shader_type spatial;

#include "res://scenes/shaders/painterly_light.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec4 tint : source_color = vec4(1.0);

// A tangent-space normal map (OpenGL convention, Y up), and how strongly it
// bends the mesh's normals (0 not at all, 1 as baked).
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.5;

// The condition mask the cleanup bakes: R cavities, G convex edges, B metal.
uniform sampler2D condition_mask : hint_default_transparent, filter_linear_mipmap;
// 0 new, 1 battered; per instance.
instance uniform float wear : hint_range(0.0, 1.0) = 0.0;
// Times the albedo; per instance, or per MultiMesh copy (INSTANCE_CUSTOM.r).
instance uniform float brightness : hint_range(0.0, 2.0) = 1.0;
varying flat float copy_brightness;

// Grime in the cavities, scuffs on the edges and rust on the metal: each
// colour, and how far it covers its area at full wear.
uniform vec4 grime_color : source_color = vec4(0.16, 0.12, 0.08, 1.0);
uniform float grime_strength : hint_range(0.0, 1.0) = 0.8;
uniform vec4 scuff_color : source_color = vec4(0.78, 0.72, 0.6, 1.0);
uniform float scuff_strength : hint_range(0.0, 1.0) = 0.5;
uniform vec4 rust_color : source_color = vec4(0.45, 0.2, 0.08, 1.0);
uniform float rust_strength : hint_range(0.0, 1.0) = 0.85;
// How much saturation the whole surface loses at full wear.
uniform float wear_desaturation : hint_range(0.0, 1.0) = 0.3;
// How far an effect spreads at full wear: down to texels whose mask value
// is this (lower spreads further, into the mask's faint noise), and how
// soft the edge of the spread is, in mask values.
uniform float wear_spread_floor : hint_range(0.0, 1.0) = 0.2;
uniform float wear_spread_softness : hint_range(0.01, 1.0) = 0.3;
// The mask is read this many mip levels blurrier than the albedo, so the
// effects come in broad strokes, not speckles.
uniform float mask_blur : hint_range(0.0, 4.0) = 1.5;

// How much of an effect a texel gets: none at wear 0; as wear rises, the
// texels where the mask is strongest first, spreading to weaker ones.
float worn(float mask, float amount) {
	// The square root spreads it early: half-worn already shows.
	float threshold = mix(1.0, wear_spread_floor, sqrt(amount));
	return smoothstep(threshold, threshold + wear_spread_softness, mask) * step(0.001, amount);
}

vec3 weathered(vec3 albedo, vec4 mask, float amount) {
	vec3 color = albedo;
	float luma = dot(color, vec3(0.299, 0.587, 0.114));
	color = mix(color, vec3(luma), wear_desaturation * amount);
	// Scuffs first and grime over them, so a worn edge in a cavity reads dirty.
	color = mix(color, scuff_color.rgb * (0.5 + luma), scuff_strength * worn(mask.g, amount));
	color = mix(color, grime_color.rgb * (0.6 + 0.4 * luma), grime_strength * worn(mask.r, amount));
	// Rust gathers on the metal, first in its cavities and on its edges.
	float rust = mask.b * worn(clamp(mask.b * 0.6 + max(mask.r, mask.g) * 0.4, 0.0, 1.0), amount);
	color = mix(color, rust_color.rgb * (0.7 + 0.6 * luma), rust_strength * rust);
	return color;
}

void vertex() {
	copy_brightness = INSTANCE_CUSTOM.r > 0.0 ? INSTANCE_CUSTOM.r : brightness;
}

void fragment() {
	vec3 albedo = (texture(albedo_texture, UV) * tint).rgb * copy_brightness;
	vec4 mask = texture(condition_mask, UV, mask_blur);
	ALBEDO = weathered(albedo, mask, clamp(wear, 0.0, 1.0) * mask.a);
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
	ROUGHNESS = 1.0;
}

void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	vec3 light = painterly_light(LIGHT_COLOR, LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT);
	DIFFUSE_LIGHT += light * painterly_lit(n_dot_l, ATTENUATION);
	DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL);
	SPECULAR_LIGHT += light * ATTENUATION * painterly_highlights(NORMAL, LIGHT, VIEW, n_dot_l);
}
