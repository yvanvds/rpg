// The look of props and tree bark (docs/design/art-direction.md, "The painterly prop material"): an
// albedo texture times a tint, a normal map, and how the material answers the light, which is the one
// everything shares (scenes/shaders/painterly_light.gdshaderinc). A texture that is not set changes
// nothing.
//
// - surface_texture says it best: R how open to the sky a place is, G its roughness, B its metal.
//   `matt`, `metal_roughness` and `metal_from` say what its 0 and 1 mean for this prop.
// - Without one, as with the props of tools/blender/cleanup_generated.py, the metal comes from the
//   condition mask, and what is painted darker is a little rougher.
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
// Grime and rust are matt, and no metal.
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
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;

uniform sampler2D surface_texture : hint_default_transparent, filter_linear_mipmap_anisotropic;
// What a surface_texture calls metal starts at metal_from.x and is wholly metal at metal_from.y.
uniform vec2 metal_from = vec2(0.35, 0.65);
// The roughness from 0 to 1 becomes these, for what is not metal and for metal.
uniform vec2 matt = vec2(0.6, 1.0);
uniform vec2 metal_roughness = vec2(0.25, 0.6);
// What the metal's albedo is multiplied with: it is painted darker, or in another colour, than metal is.
// And how much of a metal it is: at less than 1 it keeps some of its painted colour, where a real one
// would only mirror the sky.
uniform vec3 metal_tint = vec3(1.0);
uniform float metal_most : hint_range(0.0, 1.0) = 0.75;
// Under an open sky a metal would be as blue as that sky: this takes some of it away (painterly_sky_tint()).
uniform vec3 metal_warmth = vec3(1.5, 0.94, 0.52);
uniform float occlusion : hint_range(0.0, 1.0) = 0.7;
// 0.5 mirrors 4% of what falls straight on it, where it is not metal.
uniform float mirror : hint_range(0.0, 1.0) = 0.35;

// The condition mask the cleanup bakes: R cavities, G convex edges, B metal.
uniform sampler2D condition_mask : hint_default_transparent, filter_linear_mipmap;
// 0 new, 1 battered; per instance.
instance uniform float wear : hint_range(0.0, 1.0), instance_index(0) = 0.0;
// Times the albedo; per instance, or per MultiMesh copy (INSTANCE_CUSTOM.r). One mesh can have this
// shader and painterly_glass.gdshader, whose instance uniforms then share their places: hence the indices.
instance uniform float brightness : hint_range(0.0, 2.0), instance_index(1) = 1.0;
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

varying float mirrored;
varying vec3 sky_tint;

// How much of an effect a texel gets: none at wear 0; as wear rises, the
// texels where the mask is strongest first, spreading to weaker ones.
float worn(float mask, float amount) {
	// The square root spreads it early: half-worn already shows.
	float threshold = mix(1.0, wear_spread_floor, sqrt(amount));
	return smoothstep(threshold, threshold + wear_spread_softness, mask) * step(0.001, amount);
}

// Changes the albedo, and how rough and how much of a metal the place is.
void weather(inout vec3 color, inout float rough, inout float metallic, vec4 mask, float amount) {
	float luma = dot(color, vec3(0.299, 0.587, 0.114));
	color = mix(color, vec3(luma), wear_desaturation * amount);
	// Scuffs first and grime over them, so a worn edge in a cavity reads dirty.
	// A scuffed metal shows more of itself, and nothing else's colour.
	color = mix(color, mix(scuff_color.rgb * (0.5 + luma), color * 1.35, metallic), scuff_strength * worn(mask.g, amount));
	float grime = grime_strength * worn(mask.r, amount);
	color = mix(color, grime_color.rgb * (0.6 + 0.4 * luma), grime);
	// Rust gathers on the metal, first in its cavities and on its edges.
	float rust = rust_strength * mask.b * worn(clamp(mask.b * 0.6 + max(mask.r, mask.g) * 0.4, 0.0, 1.0), amount);
	color = mix(color, rust_color.rgb * (0.7 + 0.6 * luma), rust);
	float covered = max(grime, rust);
	rough = mix(rough, 0.95, covered);
	metallic *= 1.0 - covered;
}

void vertex() {
	copy_brightness = INSTANCE_CUSTOM.r > 0.0 ? INSTANCE_CUSTOM.r : brightness;
	sky_open = canopy_open((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec3 albedo = (texture(albedo_texture, UV) * tint).rgb * copy_brightness;
	vec4 mask = texture(condition_mask, UV, mask_blur);
	vec4 surface = texture(surface_texture, UV);
	// Without a texture that says it: open, metal by the condition mask, rougher where it is dark.
	surface.a = step(0.5, surface.a);
	float luma = dot(albedo, vec3(0.2126, 0.7152, 0.0722));
	float metallic = mix(texture(condition_mask, UV).b, smoothstep(metal_from.x, metal_from.y, surface.b), surface.a);
	float rough = mix(1.0 - sqrt(clamp(luma, 0.0, 1.0)), surface.g, surface.a);
	rough = mix(mix(matt.x, matt.y, rough), mix(metal_roughness.x, metal_roughness.y, rough), metallic);
	float open = mix(1.0, surface.r, occlusion * surface.a);
	albedo = min(albedo * mix(vec3(1.0), metal_tint, metallic), vec3(1.0)) * mix(1.0, open, 0.6);
	weather(albedo, rough, metallic, mask, clamp(wear, 0.0, 1.0) * mask.a);
	METALLIC = metallic * metal_most;
	sky_tint = painterly_sky_tint(METALLIC, metal_warmth, NORMAL, VIEW, INV_VIEW_MATRIX);
	ALBEDO = albedo * sky_tint;
	ROUGHNESS = rough;
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
	AO = open * sky_open;
	// The pits of a rough place shade each other: else dark bark in the shade is as blue as the sky.
	mirrored = mirror * (1.0 - 0.4 * rough);
	SPECULAR = mirrored;
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
