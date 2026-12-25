// The chest and the lantern in the trial of a smoother light (#284), as
// tools/blender/build_light_trial.py makes them: an albedo, a fine normal map, and a texture for
// the light (R painted occlusion, G roughness, B metal). See smooth_light.gdshaderinc.
shader_type spatial;

#include "res://scenes/shaders/light_trial/smooth_light.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
// An approved prop's condition mask, for its metal (B).
uniform sampler2D condition_mask : hint_default_black, filter_linear_mipmap;
uniform sampler2D light_texture : hint_default_white, filter_linear_mipmap_anisotropic;
// What the scan calls metal starts at metal_from.x and is wholly metal at metal_from.y.
uniform vec2 metal_from = vec2(0.35, 0.65);
// The scan's roughness from 0 to 1 becomes these, for what is not metal and for metal.
uniform vec2 matt = vec2(0.55, 1.0);
uniform vec2 metal_roughness = vec2(0.2, 0.55);
// What the scan's metal is multiplied with: it is painted darker, or in another colour, than metal
// is. And how much of a metal it is: at less than 1 it keeps some of its painted colour, where
// a real one would only mirror a blue sky.
uniform vec3 metal_tint = vec3(1.0);
uniform float metal_most : hint_range(0.0, 1.0) = 0.7;
uniform float saturation : hint_range(0.0, 2.0) = 1.0;
uniform float occlusion : hint_range(0.0, 1.0) = 0.7;
// The glass: pale and without colour. Smooth, and it shines by itself while the lamp burns.
uniform float glass : hint_range(0.0, 1.0) = 0.0;
uniform vec4 pane_color : source_color = vec4(0.62, 0.68, 0.66, 1.0);
uniform vec4 flame : source_color = vec4(1.0, 0.62, 0.25, 1.0);
instance uniform float burning : hint_range(0.0, 20.0) = 0.0;
varying float mirrored;

void fragment() {
	vec3 albedo = texture(albedo_texture, UV).rgb;
	vec3 surface = texture(light_texture, UV).rgb;
	float grey = dot(albedo, vec3(0.2126, 0.7152, 0.0722));
	float most = max(albedo.r, max(albedo.g, albedo.b));
	float colourful = (most - min(albedo.r, min(albedo.g, albedo.b))) / max(most, 0.001);
	float pane = glass * smoothstep(0.3, 0.5, grey) * (1.0 - smoothstep(0.12, 0.3, colourful));
	float metallic = max(smoothstep(metal_from.x, metal_from.y, surface.b), texture(condition_mask, UV).b) * (1.0 - pane) * metal_most;
	albedo = max(mix(vec3(grey), albedo, saturation), vec3(0.0));
	float open = mix(1.0, surface.r, occlusion);
	ALBEDO = min(albedo * mix(vec3(1.0), metal_tint, metallic / metal_most) * mix(vec3(1.0), pane_color.rgb, pane), vec3(1.0)) * mix(1.0, open, 0.6);
	METALLIC = metallic;
	ROUGHNESS = mix(mix(mix(matt.x, matt.y, surface.g), mix(metal_roughness.x, metal_roughness.y, surface.g), metallic / metal_most), 0.08, pane);
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = normal_strength * (1.0 - pane * 0.7);
	AO = open;
	mirrored = mix(0.35, 0.5, pane);
	SPECULAR = mirrored;
	EMISSION = flame.rgb * burning * pane * (0.35 + pow(max(dot(NORMAL, VIEW), 0.0), 3.0));
}

#include "res://scenes/shaders/light_trial/surface_light.gdshaderinc"
