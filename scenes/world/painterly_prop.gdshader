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
shader_type spatial;

#include "res://scenes/shaders/painterly_light.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec4 tint : source_color = vec4(1.0);

// A tangent-space normal map (OpenGL convention, Y up), and how strongly it
// bends the mesh's normals (0 not at all, 1 as baked).
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.5;

void fragment() {
	ALBEDO = (texture(albedo_texture, UV) * tint).rgb;
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
	ROUGHNESS = 1.0;
}

void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	vec3 light = LIGHT_COLOR / PI;
	DIFFUSE_LIGHT += light * painterly_lit(n_dot_l, ATTENUATION);
	SPECULAR_LIGHT += light * ATTENUATION * painterly_highlights(NORMAL, LIGHT, VIEW, n_dot_l);
}
