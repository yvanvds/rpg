// The plants in and by slow water (#418; docs/design/trees-and-foliage.md, "The water plants"): reeds, bulrushes, lilies, irises and
// starmallow, in the light that everything shares (scenes/shaders/painterly_light.gdshaderinc). The meshes are those of
// tools/generate_water_plants.gd, which says what a vertex has, and scenes/world/grass_tufts.glsl works out where each stands.
//
// COLOR: the vertex's, times that of the plant. INSTANCE_CUSTOM: how much paler or deeper its flowers are than their kind's, -1 to 1;
// how many of its stalks and leaves it has, 0 to 1; its chance; and how deep the water is there.
//
// It is close to plant.gdshader, but these are higher than a person: they bend far, in gusts that run over a whole belt, and
// they part between the camera and the player, who would not be seen in a reed bed. And lilies lie on the water.
shader_type spatial;
render_mode cull_disabled;

#include "res://scenes/shaders/painterly_light.gdshaderinc"

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_disable, hint_default_white;
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.42;
// Light through the leaves and petals, from behind.
uniform float backlight_strength : hint_range(0.0, 1.0) = 0.5;
uniform float roughness : hint_range(0.0, 1.0) = 0.55;
uniform float mirror : hint_range(0.0, 1.0) = 0.25;
uniform vec2 wind_way = vec2(0.86, 0.5);
// Who goes through them: where their feet are, and the camera that looks at them. WaterPlantField sets both.
uniform vec3 feet = vec3(0.0, -10000.0, 0.0);
uniform vec3 eye = vec3(0.0, -10000.0, 0.0);
// Metres beside the line from the one to the other within which stalks go aside.
uniform float parts_by = 0.75;

global uniform float wind_bends;

varying float flowers;
varying float mirrored;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float chance = INSTANCE_CUSTOM.z;
	float high = length(MODEL_MATRIX[1].xyz);
	bool floats = UV2.x < -0.5;
	// Of the stalk of a lily, how far up from the bed it is.
	float hangs = UV2.x < -1.5 ? 1.0 + VERTEX.y : 1.0;
	if (UV2.x < -1.5) {
		// Its foot is on the bed.
		VERTEX.y *= INSTANCE_CUSTOM.w / high;
	}
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sky_open = canopy_open(at);
	// Where the foot of its stalk is, or the middle of its leaf on the water: that whole part goes aside at once.
	vec2 stands = (MODEL_MATRIX * vec4(CUSTOM0.x, 0.0, CUSTOM0.y, 1.0)).xz;
	vec2 aside = stands - feet.xz;
	vec2 away = aside / max(length(aside), 0.05);
	vec3 moved = vec3(0.0);
	if (floats) {
		// It rides on the small waves, and whoever swims there shoves it aside.
		if (UV2.x > -1.5) {
			moved.y = 0.007 * sin(1.1 * TIME + 1.3 * at.x + 0.9 * at.z) + 0.005 * sin(1.7 * TIME - 1.9 * at.x + 1.6 * at.z) + 0.006;
		}
		float near = (1.0 - smoothstep(0.2, 0.95, length(aside))) * step(abs(root.y - feet.y), 2.5);
		moved.xz = 0.05 * vec2(sin(0.5 * TIME + 6.283 * chance), cos(0.37 * TIME + 9.0 * chance)) + away * 0.5 * near * hangs;
		moved.y -= 0.03 * near * step(-1.5, UV2.x);
	} else {
		float moves = UV2.x * high;
		// Gusts run over the belt, each plant sways in its own time over that, and each leaf quivers.
		float gust = 0.5 + 0.5 * sin(TIME * 0.75 - dot(root.xz, wind_way) * 0.13 + 1.5 * sin(root.x * 0.05 - root.z * 0.07));
		float slow = TIME * 1.5 - dot(root.xz, wind_way) * 0.35 + 3.0 * chance;
		float quick = TIME * 3.3 + 21.0 * UV2.y + 6.283 * chance;
		float sway = 0.45 * sin(slow) + 0.2 * sin(2.3 * slow + 1.0 + 4.0 * UV2.y);
		vec2 bend = (wind_way * (0.25 + 0.75 * gust + sway) + 0.3 * vec2(-wind_way.y, wind_way.x) * sin(slow * 0.8 + 2.0)) * 0.055 * wind_bends;
		bend += vec2(sin(quick), cos(quick * 0.83)) * 0.009 * wind_bends;
		moved = vec3(bend.x, -0.25 * length(bend), bend.y) * moves;
		// Someone who goes through it pushes each stalk aside that is in their way, from the knees up.
		float up = at.y - root.y;
		float near = (1.0 - smoothstep(0.1, 0.75, length(aside))) * step(feet.y - 1.2, root.y) * step(root.y, feet.y + 1.0);
		float gives = min(up, 2.0) * smoothstep(0.0, 1.0, up);
		moved.xz += away * 0.42 * near * gives;
		moved.y -= 0.09 * near * gives;
		// And so does the look at them: what stands between them and the camera.
		vec2 to = feet.xz - eye.xz;
		float along = dot(stands - eye.xz, to) / max(dot(to, to), 0.01);
		vec2 off = stands - eye.xz - to * clamp(along, 0.0, 1.0);
		float before = (1.0 - smoothstep(0.35 * parts_by, parts_by, length(off))) * step(dot(to, to), 100.0) * smoothstep(1.05, 0.8, along);
		vec2 beside = vec2(-to.y, to.x) / max(length(to), 0.01);
		moved.xz += beside * (dot(off, beside) >= 0.0 ? 1.0 : -1.0) * 0.34 * before * gives;
		moved.y -= 0.07 * before * gives;
		// Right before the camera there are none.
		float there = smoothstep(0.55, 1.15, length(stands - eye.xz));
		moved = mix(vec3(stands.x, root.y, stands.y) - at, moved, there);
	}
	VERTEX += (inverse(MODEL_MATRIX) * vec4(moved, 0.0)).xyz;
	if (UV2.y > INSTANCE_CUSTOM.y) {
		VERTEX = vec3(0.0);
	}
	flowers = step(0.5, COLOR.a);
	float pale = INSTANCE_CUSTOM.x;
	COLOR.rgb = mix(COLOR.rgb, pale > 0.0 ? mix(COLOR.rgb, vec3(0.88, 0.85, 0.82), pale) : COLOR.rgb * (1.0 + 0.6 * pale), flowers);
	mirrored = mirror * mix(floats ? 1.6 : 1.0, 0.4, flowers);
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
	// Capped: against a low sun all leaves of a belt would glint at once, and it would be white.
	SPECULAR_LIGHT += light * painterly_glint(ATTENUATION, LIGHT_IS_DIRECTIONAL)
			* min(painterly_highlight(NORMAL, LIGHT, VIEW, ROUGHNESS, vec3(0.16 * mirrored * mirrored)), vec3(0.25 * mirrored));
}
