// The skin of the Body and the Face (docs/design/art-direction.md, "Painterly character materials"), cut
// away in the body zones the character's gear hides. See painterly.gdshaderinc. The textures are made by
// tools/blender/build_skin.py, which says what each holds.
//
// - The form: muscles and bones that show, as much of each as body_form says. CharacterSkin sets it from the
//   character's sliders, and each is laid down in the texture, so nothing moves over the skin when it changes.
// - From near: pores and furrows. Farther off than a pixel can show them, and with the setting "Skin detail"
//   on low (skin_detail), they are not drawn at all.
// - Light comes through where it is thin: ears and fingers.
// - traces: what the world leaves on it, each 0 to 1. CharacterSkin sets them.
shader_type spatial;

#define THIN_SKIN
#include "res://scenes/characters/painterly.gdshaderinc"

uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
// Red: how much its pores show. Green: roughness. Blue: how much the sun reaches it. Alpha: the
// patches in which water and mud leave it.
uniform sampler2D surface_texture : hint_default_white, filter_linear_mipmap_anisotropic;
// The slopes of the muscles (red, green) and the bones (blue, alpha).
uniform sampler2D form_texture : filter_linear_mipmap_anisotropic;
// How light it is for the muscles (red) and the bones (green), blood (blue), and how thin it is (alpha).
uniform sampler2D mask_texture : filter_linear_mipmap;
// From very near, a tile that repeats: its slope (red, green), and how open it is (blue).
uniform sampler2D detail_texture : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float roughness : hint_range(0.0, 1.0) = 1.0;
// 0.5 mirrors 4% of what falls straight on it; skin does a little less.
uniform float mirror : hint_range(0.0, 1.0) = 0.36;
// How far the light spreads under the skin (a screen effect of the engine).
uniform float under_skin : hint_range(0.0, 1.0) = 0.2;

group_uniforms form;
// How strongly the muscles and the bones show when body_form is 1, and how much darker their grooves are.
uniform vec2 form_strength = vec2(1.0, 1.0);
uniform vec2 form_shade = vec2(0.30, 0.26);
// It fades out between these two distances from the eye (metres).
uniform vec2 form_until = vec2(20.0, 30.0);

group_uniforms detail;
uniform float detail_strength : hint_range(0.0, 2.0) = 0.6;
uniform float detail_shade : hint_range(0.0, 1.0) = 0.16;
// How often the tile repeats over the texture, on the head and on the rest: the head is larger there.
uniform vec2 detail_repeats = vec2(30.0, 58.0);
uniform vec2 detail_until = vec2(1.8, 3.2);

group_uniforms through;
// Light comes through up to between these distances (metres): farther off the shadow map no longer holds
// a head's shadow on its own ear, which would glow.
uniform vec2 through_until = vec2(2.0, 4.0);

group_uniforms traces;
uniform vec4 mud_color : source_color = vec4(0.23, 0.165, 0.105, 1.0);
uniform vec3 sunburn_color = vec3(1.0, 0.60, 0.56);
uniform vec3 cold_color = vec3(1.0, 0.62, 0.64);
group_uniforms;

// How much of the muscles (x) and of the bones (y) shows.
instance uniform vec4 body_form = vec4(0.3, 0.3, 0.0, 0.0);
// Wet, muddy, burnt by the sun, red with cold.
instance uniform vec4 traces = vec4(0.0);
// The graphics setting: 0 without pores and without light through ears and fingers, 1 with.
global uniform float skin_detail;

// The steepest slope in form_texture (FORM_STEEPEST in tools/blender/build_skin.py).
const float FORM_STEEPEST = 0.6;

varying float mirrored;
varying vec3 sky_tint;
varying float light_through;

void fragment() {
	if (painterly_hidden()) {
		discard;
	}
	float far = length(VERTEX);
	ALBEDO = painterly_albedo(UV).rgb;
	vec4 surface = texture(surface_texture, UV);
	vec3 fine = texture(normal_texture, UV).rgb * 2.0 - 1.0;
	vec2 slope = fine.rg * normal_strength;
	float rough = surface.g * roughness;
	float open = painted_ao;
	light_through = 0.0;

	float form = 1.0 - smoothstep(form_until.x, form_until.y, far);
	vec4 mask = vec4(0.5, 0.5, 0.0, 0.0);
	if (form > 0.0) {
		mask = texture(mask_texture, UV);
		vec4 slopes = (texture(form_texture, UV) * 2.0 - 1.0) * FORM_STEEPEST;
		vec2 shows = body_form.xy * form_strength * form;
		slope += slopes.xy * shows.x + slopes.zw * shows.y;
		vec2 lighter = (mask.rg * 2.0 - 1.0) * form_shade * shows;
		float shade = 1.0 + lighter.x + lighter.y;
		// In a groove the light has been through more skin: it gets redder, and not only darker.
		ALBEDO *= vec3(mix(1.0, shade, 0.75), shade, shade);
		light_through = mask.a * skin_detail * (1.0 - smoothstep(through_until.x, through_until.y, far));
	}

	float near = (1.0 - smoothstep(detail_until.x, detail_until.y, far)) * skin_detail;
	float patches = surface.a;
	bool traced = any(greaterThan(traces, vec4(0.0)));
	bool head = UV.x > 0.635 && UV.y < 0.86;
	vec2 at = UV * (head ? detail_repeats.x : detail_repeats.y);
	if (near > 0.0) {
		vec4 detail = texture(detail_texture, at);
		float pores = surface.r * near * (1.0 - 0.7 * traces.x);
		slope += (detail.rg * 2.0 - 1.0) * detail_strength * pores;
		ALBEDO *= 1.0 - (1.0 - detail.b) * detail_shade * pores;
		rough += (1.0 - detail.b) * 0.10 * pores;
	}

	if (traced) {
		ALBEDO *= mix(vec3(1.0), cold_color, traces.w * mask.b);
		ALBEDO *= mix(vec3(1.0), sunburn_color, traces.z * surface.b * (0.8 + 0.4 * patches));
		// It dries in patches. Water fills the furrows, darkens the skin a little and mirrors the sky.
		float wet = smoothstep(patches * 0.6, patches * 0.6 + 0.4, traces.x);
		ALBEDO = mix(ALBEDO, ALBEDO * ALBEDO * 0.35 + ALBEDO * 0.62, wet * 0.8);
		// It stands on it in beads, some large and some small, and not as a film, which would look oiled.
		vec2 beads = texture(detail_texture, at * 0.31).rg * 2.0 - 1.0 + (texture(detail_texture, at.yx * 0.13 + 0.4).rg * 2.0 - 1.0) * 0.8;
		slope += beads * 0.13 * wet;
		rough = mix(rough, 0.31 + 0.16 * patches, wet);
		float mud = smoothstep(0.75 - patches, 1.0 - patches, traces.y * 0.95) * step(0.001, traces.y);
		ALBEDO = mix(ALBEDO, mud_color.rgb * (0.75 + 0.5 * patches), mud * 0.92);
		rough = mix(rough, mix(0.9, 0.45, wet), mud);
		light_through *= 1.0 - mud;
	}

	NORMAL_MAP = vec3(slope / sqrt(1.0 + dot(slope, slope)) * 0.5 + 0.5, 1.0);
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = clamp(rough, 0.1, 1.0);
	// A crease mirrors less of the sky.
	mirrored = mirror * mix(0.4, 1.0, open) * mix(1.0, 1.1, traces.x);
	SPECULAR = mirrored;
	SSS_STRENGTH = under_skin;
	sky_tint = vec3(1.0);
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
