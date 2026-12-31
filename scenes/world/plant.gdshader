// The small plants of the woods (#409; docs/design/trees-and-foliage.md, "The undergrowth"): ferns, nettles and flowers, in the
// light that everything shares (scenes/shaders/painterly_light.gdshaderinc). The meshes are those of tools/generate_plants.gd, which
// says what a vertex has, and scenes/world/grass_tufts.glsl works out where each stands.
//
// COLOR: the vertex's, times that of the plant. INSTANCE_CUSTOM: how much paler or deeper its flowers are than their kind's, -1 to 1;
// how many of its fronds and stalks it has, 0 to 1; its chance; and the tone of its leaves: 0 as its kind's, up to 1 lighter and yellower,
// down to -1 darker and bluer, and from 1 to 2 drying up. grass_tufts.glsl, crops.glsl and scripts/world/plot.gd say it.
shader_type spatial;
render_mode cull_disabled;

#include "res://scenes/shaders/painterly_light.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_disable, hint_default_white;
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.45;
// Light through the leaves and petals, from behind.
uniform float backlight_strength : hint_range(0.0, 1.0) = 0.5;
uniform float roughness : hint_range(0.0, 1.0) = 0.62;
uniform float mirror : hint_range(0.0, 1.0) = 0.22;
uniform vec2 wind_way = vec2(0.86, 0.5);
// The feet that push it aside: where they are. PlantField sets it.
uniform vec3 feet = vec3(0.0, -10000.0, 0.0);

global uniform float wind_bends;

varying float flowers;
varying float mirrored;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sky_open = canopy_open(at);
	float chance = INSTANCE_CUSTOM.z;
	float moves = UV2.x;
	float high = length(MODEL_MATRIX[1].xyz);
	// Each frond in its own time, over the slower sway of the whole.
	float slow = TIME * 1.3 - dot(root.xz, wind_way) * 0.35 + 6.283 * chance;
	float quick = TIME * 3.1 + 21.0 * UV2.y + 6.283 * chance;
	float sway = 0.6 * sin(slow) + 0.25 * sin(2.3 * slow + 1.0) + 0.3 * sin(quick);
	vec2 bend = (wind_way * (0.35 + sway) + 0.35 * vec2(-wind_way.y, wind_way.x) * sin(quick * 0.8)) * 0.055 * wind_bends;
	// Someone who walks through it pushes it aside, and down.
	vec2 aside = at.xz - feet.xz;
	float near = (1.0 - smoothstep(0.15, 0.75, length(aside))) * (1.0 - smoothstep(0.9, 1.5, abs(root.y - feet.y)));
	bend += aside / max(length(aside), 0.05) * 0.3 * near;
	vec3 moved = vec3(bend.x, -0.5 * length(bend) - 0.12 * near, bend.y) * moves * high;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(moved, 0.0)).xyz;
	if (UV2.y > INSTANCE_CUSTOM.y) {
		VERTEX = vec3(0.0);
	}
	flowers = step(0.5, COLOR.a);
	float pale = INSTANCE_CUSTOM.x;
	COLOR.rgb = mix(COLOR.rgb, pale > 0.0 ? mix(COLOR.rgb, vec3(0.86, 0.82, 0.8), pale) : COLOR.rgb * (1.0 + pale), flowers);
	float tone = INSTANCE_CUSTOM.w;
	float much = clamp(tone, -1.0, 1.0);
	vec3 leaves = 1.0 + much * vec3(0.5, 0.12, -0.17) + 0.7 * abs(much) * (fract(7.31 * chance) - 0.5);
	leaves *= mix(vec3(1.0), vec3(1.55, 0.86, 0.5), clamp(tone - 1.0, 0.0, 1.0));
	COLOR.rgb *= mix(leaves, vec3(1.0), flowers);
	mirrored = mirror * mix(1.0, 0.4, flowers) * smoothstep(0.0, 0.3, VERTEX.y);
}

void fragment() {
	vec2 size = vec2(textureSize(albedo_texture, 0));
	vec2 texel = UV * size;
	float mip = 0.5 * log2(max(max(dot(dFdx(texel), dFdx(texel)), dot(dFdy(texel), dFdy(texel))), 1e-6));
	// Further down, what lies beside it in the texture would show.
	vec4 albedo = textureLod(albedo_texture, UV, clamp(mip - 0.4, 0.0, 4.5));
	ALBEDO = albedo.rgb * COLOR.rgb;
	ALPHA = albedo.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cutoff;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	// As with the leaves of trees, both sides have the light of the plant's outside.
	NORMAL = dot(NORMAL, mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0)) < -0.2 ? -NORMAL : NORMAL;
	ROUGHNESS = roughness;
	SPECULAR = mirrored;
	AO = sky_open;
}

void light() {
	float n_dot_l = dot(NORMAL, LIGHT);
	vec3 light = painterly_light(LIGHT_COLOR, LIGHT_IS_DIRECTIONAL, SPECULAR_AMOUNT);
	vec3 comes = light * painterly_shadow(ATTENUATION, LIGHT_IS_DIRECTIONAL, FRAGCOORD);
	DIFFUSE_LIGHT += comes * painterly_lit(n_dot_l, reach);
	DIFFUSE_LIGHT += comes * mix(vec3(0.95, 1.0, 0.6), vec3(1.0), flowers) * backlight_strength * clamp(0.3 - n_dot_l, 0.0, 1.0);
	DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL);
	SPECULAR_LIGHT += light * painterly_glint(ATTENUATION, LIGHT_IS_DIRECTIONAL)
			* painterly_highlight(NORMAL, LIGHT, VIEW, ROUGHNESS, vec3(0.16 * mirrored * mirrored));
}
