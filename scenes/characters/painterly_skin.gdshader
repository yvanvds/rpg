// The skin of the Body and the Face (docs/design/art-direction.md, "Painterly character materials"), cut
// away in the body zones the character's gear hides. See painterly.gdshaderinc. The textures are made by
// tools/blender/build_skin.py, which says what each holds.
//
// - The form: muscles and bones that show, as much of each as body_form says. CharacterSkin sets it from the
//   character's sliders, and each is laid down in the texture, so nothing moves over the skin when it changes.
// - From near: pores and furrows. Farther off than a pixel can show them, and with the setting "Skin detail"
//   on low (skin_detail), they are not drawn at all.
// - Light comes through where it is thin: ears and fingers.
// - What one character has and another has not: freckles, moles, scars, body hair and age. Each has its place in
//   the textures, and the character's parameters say how much of it shows. Who has none pays for none.
// - Water, up to where it came (wet.gdshaderinc). CharacterWetness sets it.
// - traces: what else the world leaves on it, each 0 to 1. CharacterSkin sets them.
shader_type spatial;

#define THIN_SKIN
#define GETS_WET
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
// Red: the freckles, each as high as its rank. Green: how high the moles and the scars are.
uniform sampler2D marks_texture : filter_linear_mipmap_anisotropic;
// Red: the hairs of the body, each as high as its rank.
uniform sampler2D hair_texture : filter_linear_mipmap_anisotropic;
// Numbers: red the rank of the mole that is near, green the scar's, blue where hair grows (1 chest, 2 arms, 3 legs),
// or the face (4).
uniform sampler2D where_texture : filter_nearest;
// The head of someone old: the slopes of the lines (red, green), how light they are (blue), and spots (alpha).
uniform sampler2D age_texture : filter_linear_mipmap_anisotropic;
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

group_uniforms marks;
uniform vec3 freckle_color = vec3(0.66, 0.47, 0.36);
uniform vec3 mole_color = vec3(0.30, 0.19, 0.15);
// A scar that has just healed, and one that has faded: the skin is multiplied with it.
uniform vec3 scar_fresh = vec3(1.02, 0.60, 0.55);
uniform vec3 scar_faded = vec3(1.30, 1.10, 1.06);
uniform float scar_depth = 0.45;
uniform vec2 marks_until = vec2(14.0, 20.0);
// Up to the first of these distances hairs are drawn one by one, and past the second as a shade.
uniform vec2 hair_until = vec2(2.0, 5.0);
uniform float hair_cover : hint_range(0.0, 1.0) = 0.66;
// The part of the texture that hair_texture shows: HAIR_PART in tools/blender/build_skin.py.
uniform vec4 hair_part = vec4(0.0, 0.10, 0.66, 1.0);

group_uniforms age;
uniform float age_strength : hint_range(0.0, 2.0) = 1.0;
uniform float age_shade : hint_range(0.0, 1.0) = 0.42;
uniform vec3 age_color = vec3(0.985, 0.94, 0.89);
uniform vec3 age_spot_color = vec3(0.80, 0.66, 0.54);
// The part of the texture that age_texture shows: AGE_PART in tools/blender/build_skin.py.
uniform vec4 age_part = vec4(0.63, 0.16, 1.0, 0.86);

group_uniforms through;
// Light comes through up to between these distances (metres): farther off the shadow map no longer holds
// a head's shadow on its own ear, which would glow.
uniform vec2 through_until = vec2(2.0, 4.0);

group_uniforms traces;
uniform vec4 mud_color : source_color = vec4(0.23, 0.165, 0.105, 1.0);
uniform vec3 sunburn_color = vec3(1.0, 0.60, 0.56);
uniform vec3 cold_color = vec3(1.0, 0.62, 0.64);
group_uniforms;

// How much of the muscles (x) and of the bones (y) shows, and of age (z).
instance uniform vec4 body_form = vec4(0.3, 0.3, 0.0, 0.0);
// Freckles on the face (x) and the body (y), how many moles (z), and which of them come first (w).
instance uniform vec4 skin_marks = vec4(0.0);
// How clear each scar is: 4 bits for each, 7 to a number.
instance uniform ivec2 skin_scars = ivec2(0);
// Hair on the chest (x), the arms (y) and the legs (z).
instance uniform vec4 body_hair = vec4(0.0);
instance uniform vec4 body_hair_color : source_color = vec4(0.07, 0.03, 0.02, 1.0);
// Muddy, burnt by the sun, red with cold.
instance uniform vec3 traces = vec3(0.0);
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

	float age = body_form.z * form;
	if (age > 0.0) {
		vec2 on_head = (UV - age_part.xy) / (age_part.zw - age_part.xy);
		if (all(greaterThan(on_head, vec2(0.0))) && all(lessThan(on_head, vec2(1.0)))) {
			vec4 old = texture(age_texture, on_head);
			// The deep folds come first, the fine lines later.
			slope += (old.rg * 2.0 - 1.0) * FORM_STEEPEST * age_strength * age;
			float shade = 1.0 + (old.b * 2.0 - 1.0) * age_shade * age;
			ALBEDO *= vec3(mix(1.0, shade, 0.75), shade, shade);
			ALBEDO *= mix(vec3(1.0), age_spot_color, old.a * smoothstep(0.35, 1.0, age));
		}
		// Paler and yellower, in patches.
		ALBEDO *= mix(vec3(1.0), age_color * mix(vec3(1.0), vec3(0.97, 0.90, 0.86), smoothstep(0.55, 0.85, surface.a)), age);
	}

	float marks_far = mix(0.5, 1.0, skin_detail);
	float marks = 1.0 - smoothstep(marks_until.x * marks_far, marks_until.y * marks_far, far);
	float smoother = 0.0;
	bool marked = any(greaterThan(skin_marks.xyz, vec3(0.0))) || skin_scars != ivec2(0);
	bool hairy = any(greaterThan(body_hair.xyz, vec3(0.0)));
	if ((marked && marks > 0.0) || (hairy && form > 0.0)) {
		ivec3 where = ivec3(round(texture(where_texture, UV).rgb * 255.0));
		if (marked && marks > 0.0) {
			vec2 drawn = texture(marks_texture, UV).rg;
			// One freckle after the other comes up, grows and gets darker.
			float some = where.b == 4 ? skin_marks.x : skin_marks.y;
			some *= 2.0 - some;
			float freckle = smoothstep(1.0 - some, 1.35 - some * 0.85, drawn.r) * (0.35 + 0.65 * drawn.r) * step(0.001, some);
			ALBEDO *= mix(vec3(1.0), freckle_color, freckle * marks);
			float shows = 0.0;
			vec3 mark = vec3(1.0);
			if (where.r > 0 && skin_marks.z > 0.0) {
				// Each mole has its turn, counted from skin_marks.w on. A whole mole more at a time would jump.
				float turn = fract(float(where.r) / 255.0 - skin_marks.w);
				shows = clamp((skin_marks.z * 0.6 - turn) * 25.0, 0.0, 1.0);
				mark = mix(vec3(1.0), mole_color, smoothstep(0.1, 0.7, drawn.g) * (0.55 + 0.45 * fract(float(where.r) * 0.37)) * shows);
				shows *= 0.35;
			} else if (where.g > 0) {
				int number = where.g - 1;
				int packed = number < 7 ? skin_scars.x : skin_scars.y;
				float clear = float((packed >> (4 * (number % 7))) & 15) / 15.0;
				shows = clear;
				// Red at its edge, and paler and smooth in its middle.
				vec3 skin = mix(scar_faded, scar_fresh, min(1.0, clear * mix(1.2, 0.35, drawn.g)));
				mark = mix(vec3(1.0), skin, smoothstep(0.05, 0.6, drawn.g) * min(1.0, 0.4 + clear));
				smoother = drawn.g * clear;
			}
			if (shows > 0.0) {
				ALBEDO *= mix(vec3(1.0), mark, marks);
				vec2 pixel = 1.2 / vec2(textureSize(marks_texture, 0));
				vec2 rises = vec2(texture(marks_texture, UV + vec2(pixel.x, 0.0)).g - texture(marks_texture, UV - vec2(pixel.x, 0.0)).g,
						texture(marks_texture, UV - vec2(0.0, pixel.y)).g - texture(marks_texture, UV + vec2(0.0, pixel.y)).g);
				// Moles stand out and scars are sunk.
				slope += rises * scar_depth * shows * marks * (where.r > 0 && skin_marks.z > 0.0 ? -1.0 : 1.0);
				rough = mix(rough, rough * 0.78, smoother * marks);
			}
		}
		if (hairy && where.b > 0 && where.b < 4) {
			float some = body_hair[where.b - 1];
			if (some > 0.0) {
				some *= 2.0 - some;
				float hair = texture(hair_texture, (UV - hair_part.xy) / (hair_part.zw - hair_part.xy)).r;
				float each = smoothstep(1.0 - some, 1.30 - some * 0.65, hair) * step(0.001, some);
				float cover = mix(hair * some * 0.9, each, 1.0 - smoothstep(hair_until.x, hair_until.y, far)) * hair_cover * form;
				// Fair hair lets the light through: on darker skin it shows less.
				cover *= 1.0 - 0.6 * smoothstep(0.0, 0.25, dot(body_hair_color.rgb - ALBEDO, vec3(0.2126, 0.7152, 0.0722)));
				ALBEDO = mix(ALBEDO, body_hair_color.rgb, cover);
				rough = mix(rough, 0.62, cover);
			}
		}
	}

	float near = (1.0 - smoothstep(detail_until.x, detail_until.y, far)) * skin_detail;
	float patches = surface.a;
	bool traced = any(greaterThan(traces, vec3(0.0)));
	float wet = wetness();
	bool head = UV.x > 0.635 && UV.y < 0.86;
	vec2 at = UV * (head ? detail_repeats.x : detail_repeats.y);
	if (near > 0.0) {
		vec4 detail = texture(detail_texture, at);
		float pores = surface.r * near * (1.0 - 0.7 * wet) * (1.0 + 0.7 * age) * (1.0 - 0.8 * smoother);
		slope += (detail.rg * 2.0 - 1.0) * detail_strength * pores;
		ALBEDO *= 1.0 - (1.0 - detail.b) * detail_shade * pores;
		rough += (1.0 - detail.b) * 0.10 * pores;
	}

	if (traced) {
		ALBEDO *= mix(vec3(1.0), cold_color, traces.z * mask.b);
		ALBEDO *= mix(vec3(1.0), sunburn_color, traces.y * surface.b * (0.8 + 0.4 * patches));
	}
	if (wet > 0.0) {
		// Water fills the furrows, darkens the skin a little and mirrors the sky.
		ALBEDO = mix(ALBEDO, ALBEDO * ALBEDO * 0.35 + ALBEDO * 0.62, wet * 0.8);
		// It stands on it in beads, some large and some small, and not as a film, which would look oiled.
		vec2 beads = texture(detail_texture, at * 0.31).rg * 2.0 - 1.0 + (texture(detail_texture, at.yx * 0.13 + 0.4).rg * 2.0 - 1.0) * 0.8;
		slope += beads * 0.13 * wet;
		rough = mix(rough, 0.31 + 0.16 * patches, wet);
	}
	if (traces.x > 0.0) {
		float mud = smoothstep(0.75 - patches, 1.0 - patches, traces.x * 0.95);
		ALBEDO = mix(ALBEDO, mud_color.rgb * (0.75 + 0.5 * patches), mud * 0.92);
		rough = mix(rough, mix(0.9, 0.45, wet), mud);
		light_through *= 1.0 - mud;
	}

	NORMAL_MAP = vec3(slope / sqrt(1.0 + dot(slope, slope)) * 0.5 + 0.5, 1.0);
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = clamp(rough, 0.1, 1.0);
	// A crease mirrors less of the sky.
	mirrored = mirror * mix(0.4, 1.0, open) * mix(1.0, 1.1, wet);
	SPECULAR = mirrored;
	AO = sky_open;
	SSS_STRENGTH = under_skin;
	sky_tint = vec3(1.0);
	EMISSION = dust_on_them(NORMAL, VERTEX, INV_VIEW_MATRIX);
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
