// The leaves and the flowers of the desert (#415; docs/design/trees-and-foliage.md, "Cacti and other plants of the desert"): the fronds of the palms, the twigs of the thorn
// trees, dry grass and what was scanned whole, cut out of a texture, in the light that everything shares, and moved by the wind.
//
// UV2.x is how many metres the place moves in a strong wind, and UV2.y a chance of its frond or its tuft. The copies are listed as those of rock.gdshaderinc are.
shader_type spatial;
render_mode cull_disabled;

#include "res://scenes/shaders/painterly_light.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;
uniform vec4 tint : source_color = vec4(1.0);
// What some of them are instead of the tint.
uniform vec4 tint_other : source_color = vec4(1.0);
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.42;
// Light through it, from behind.
uniform vec4 backlight_color : source_color = vec4(0.95, 1.0, 0.55, 1.0);
uniform float backlight_strength : hint_range(0.0, 1.0) = 0.45;
uniform float roughness : hint_range(0.0, 1.0) = 0.6;
uniform float mirror : hint_range(0.0, 1.0) = 0.28;
// Past so many halvings of the texture what lies beside a leaf there would show.
uniform float last_mip = 5.0;
uniform vec2 wind_way = vec2(0.86, 0.5);

global uniform float wind_bends;

varying flat vec4 copy;
varying flat float chance;
varying float mirrored;
// Which way the leaf itself faces, whatever its normals say.
varying vec3 flat_side;

void vertex() {
	copy = INSTANCE_CUSTOM.x > 0.0 ? INSTANCE_CUSTOM : vec4(0.95, 0.0, 0.0, 0.5);
	chance = UV2.y;
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sky_open = canopy_open(place);
	float slow = TIME * 1.1 - dot(root.xz, wind_way) * 0.3 + 6.283 * copy.w;
	float quick = TIME * 2.7 + 17.0 * chance + 6.283 * copy.w;
	float sway = 0.35 + 0.45 * sin(slow) + 0.2 * sin(2.3 * slow + 1.0) + 0.3 * sin(quick);
	vec2 bend = (wind_way * sway + 0.3 * vec2(-wind_way.y, wind_way.x) * sin(0.8 * quick)) * UV2.x * wind_bends * length(MODEL_MATRIX[0].xyz);
	VERTEX += (inverse(MODEL_MATRIX) * vec4(bend.x, -0.35 * length(bend) + 0.12 * UV2.x * wind_bends * sin(1.7 * quick), bend.y, 0.0)).xyz;
}

void fragment() {
	vec2 size = vec2(textureSize(albedo_texture, 0));
	vec2 texel = UV * size;
	float mip = 0.5 * log2(max(max(dot(dFdx(texel), dFdx(texel)), dot(dFdy(texel), dFdy(texel))), 1e-6));
	vec4 albedo = textureLod(albedo_texture, UV, clamp(mip - 0.4, 0.0, last_mip));
	vec3 colour = albedo.rgb * mix(tint.rgb, tint_other.rgb, copy.w) * copy.x * (0.84 + 0.32 * fract(chance * 7.3 + copy.w * 3.1));
	ALBEDO = colour;
	ALPHA = albedo.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
	// Both sides have the light of its outside.
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	flat_side = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	ROUGHNESS = roughness;
	mirrored = mirror;
	SPECULAR = mirrored;
	AO = sky_open;
}

void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	vec3 light = painterly_light(LIGHT_COLOR, LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT);
	vec3 comes = light * painterly_shadow(ATTENUATION, LIGHT_IS_DIRECTIONAL, FRAGCOORD);
	DIFFUSE_LIGHT += comes * painterly_lit(n_dot_l, reach);
	DIFFUSE_LIGHT += comes * backlight_color.rgb * backlight_strength * clamp(0.25 - n_dot_l, 0.0, 1.0);
	DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL);
	// Only when the light is on the side that one sees: or a leaf against the sun is white.
	SPECULAR_LIGHT += smoothstep(0.0, 0.1, dot(flat_side, LIGHT) * dot(flat_side, VIEW)) * light * painterly_glint(ATTENUATION, LIGHT_IS_DIRECTIONAL)
			* painterly_highlight(NORMAL, LIGHT, VIEW, ROUGHNESS, vec3(0.16 * mirrored * mirrored));
}
