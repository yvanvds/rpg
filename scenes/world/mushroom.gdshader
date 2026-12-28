// The look of the mushrooms (#419; docs/design/trees-and-foliage.md, "Mushrooms, crystals and ice"), from those of a hand to those as large as a tree: a cap with
// its fibres and its warts, gills below it, and a stem, in the light that everything shares. The sun comes a little through the cap; and some glow,
// most at night (WonderField).
//
// The mesh says where a place is: UV2.x is the part (0 the stem, 1 the cap from above, 2 its gills, 3 the ring), UV2.y how much sky it sees; UV is how far round it is, and
// how far from the middle of the cap or how high up the stem.
// The copies are listed as those of rock.gdshaderinc are: INSTANCE_CUSTOM is how light one is, how mossy, how much lies on it, and a chance; COLOR the slope of the ground, and how deep it stands in it.
shader_type spatial;
render_mode cull_disabled;

#define THIN_SKIN
#include "res://scenes/shaders/painterly_light.gdshaderinc"
#include "res://scenes/shaders/rain.gdshaderinc"

uniform vec4 cap_middle : source_color = vec4(0.5, 0.2, 0.1, 1.0);
uniform vec4 cap_outer : source_color = vec4(0.6, 0.3, 0.15, 1.0);
uniform vec4 cap_edge : source_color = vec4(0.75, 0.55, 0.35, 1.0);
uniform vec4 gill_colour : source_color = vec4(0.85, 0.78, 0.64, 1.0);
uniform vec4 stem_low : source_color = vec4(0.55, 0.48, 0.38, 1.0);
uniform vec4 stem_high : source_color = vec4(0.85, 0.8, 0.7, 1.0);
// Warts on the cap: how many over its width, 0 for none, and how large, 0 to 1.
uniform vec4 wart_colour : source_color = vec4(0.92, 0.88, 0.78, 1.0);
uniform float warts = 0.0;
uniform float wart_size : hint_range(0.0, 1.0) = 0.35;
uniform float gills = 40.0;
// The fine fibres of its skin, and how often that tile goes round the cap and the stem, and along them.
uniform sampler2D skin_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D skin_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 skin_tiles = vec4(6.0, 0.6, 3.0, 0.5);
uniform float skin_strength : hint_range(0.0, 1.0) = 0.5;
uniform sampler2D moss_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 moss_tint : source_color = vec4(0.62, 0.64, 0.45, 1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.62;
uniform float mirror : hint_range(0.0, 1.0) = 0.4;
// How much of the sun comes through the cap.
uniform float thin : hint_range(0.0, 4.0) = 1.0;
// What glows: the gills, the cap and the stem; and the share of it that there is by day.
uniform vec4 glow_colour : source_color = vec4(0.4, 1.0, 0.8, 1.0);
uniform vec3 glow = vec3(0.0);
uniform float glow_by_day : hint_range(0.0, 1.0) = 0.25;

varying flat vec4 copy;
varying vec3 place;
varying vec3 local;
varying float above;
varying float mirrored;
varying vec3 sky_tint;
varying float light_through;

void vertex() {
	bool listed = INSTANCE_CUSTOM.x > 0.0;
	copy = listed ? INSTANCE_CUSTOM : vec4(1.0, 0.0, 0.0, 0.5);
	vec2 slope = listed ? COLOR.rg * 4.0 - 2.0 : vec2(0.0);
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local = VERTEX;
	vec3 from = place - MODEL_MATRIX[3].xyz;
	above = from.y - dot(from.xz, slope) - (listed ? COLOR.b : 0.0);
	sky_open = canopy_open(place);
}

vec2 spot(vec2 cell) {
	return fract(sin(vec2(dot(cell, vec2(127.1, 311.7)), dot(cell, vec2(269.5, 183.3)))) * 43758.5453);
}

void fragment() {
	int part = int(UV2.x + 0.5);
	float grown = texture(moss_texture, place.xz / 1.3 + copy.w * 7.0).a;
	float patches = texture(moss_texture, local.xz * 0.21 + local.y * 0.13 + copy.w * 3.0).a;
	vec2 at = part == 0 || part == 3 ? UV * skin_tiles.zw : UV * skin_tiles.xy;
	float skin = dot(texture(skin_texture, at).rgb, vec3(0.2126, 0.7152, 0.0722)) / 0.3;
	float shines = roughness;
	vec3 colour;
	float glows;
	NORMAL_MAP = vec3(0.5, 0.5, 1.0);
	light_through = 0.0;
	if (part == 1) {
		float out_ = UV.y + 0.16 * (patches - 0.5);
		colour = mix(cap_middle.rgb, cap_outer.rgb, smoothstep(0.08, 0.72, out_));
		colour = mix(colour, cap_edge.rgb, smoothstep(0.74, 1.02, out_));
		colour *= mix(1.0, clamp(skin, 0.4, 1.7), skin_strength);
		NORMAL_MAP = mix(NORMAL_MAP, texture(skin_normal, at).rgb, skin_strength * smoothstep(0.05, 0.3, UV.y));
		if (warts > 0.0) {
			vec2 on = local.xz * warts + copy.w * 11.0;
			float near = 9.0;
			for (int i = 0; i < 9; i++) {
				vec2 cell = floor(on) + vec2(float(i % 3) - 1.0, float(i / 3) - 1.0);
				vec2 lot = spot(cell);
				near = min(near, length(on - cell - 0.15 - 0.7 * lot) / mix(0.35, 1.0, fract(lot.x * 7.3 + lot.y * 3.1)));
			}
			float wart = 1.0 - smoothstep(0.75 * wart_size, wart_size, near + 0.12 * (skin - 1.0));
			colour = mix(colour, wart_colour.rgb * mix(0.8, 1.05, skin), wart);
			shines = mix(shines, 0.95, wart);
		}
		glows = glow.y * mix(0.35, 1.0, smoothstep(0.2, 1.0, UV.y));
		light_through = 0.35 * thin * smoothstep(0.3, 1.0, UV.y);
	} else if (part == 2) {
		// Lines from the stem to the edge, which go over in their mean where they are finer than a pixel.
		float line = UV.x * gills;
		float fine = fwidth(line);
		float between = mix(0.5 + 0.5 * cos(6.283 * line), 0.55, smoothstep(0.25, 0.7, fine));
		colour = gill_colour.rgb * mix(0.5, 1.08, between);
		glows = glow.x * mix(0.35, 1.0, between) * mix(1.0, 0.55, UV.y);
		light_through = thin;
		shines = 0.9;
	} else {
		colour = mix(stem_low.rgb, stem_high.rgb, part == 3 ? 1.0 : smoothstep(0.0, 1.0, UV2.y));
		colour *= mix(1.0, clamp(skin, 0.45, 1.6), skin_strength);
		NORMAL_MAP = mix(NORMAL_MAP, texture(skin_normal, at).rgb, skin_strength);
		glows = glow.z * smoothstep(0.35, 0.75, patches + 0.25 * grown);
		light_through = part == 3 ? 0.6 * thin : 0.0;
	}
	colour *= copy.x;
	vec3 facing = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	// Moss climbs up its foot, and lies on the cap of an old one.
	float mossy = copy.y * smoothstep(0.35, 0.75, patches + 0.5 * grown + (part == 1 ? 0.35 * facing.y - 0.55 : 0.75 - 1.1 * above));
	colour = mix(colour, texture(moss_texture, place.xz / 1.3 + place.y * 0.4).rgb * moss_tint.rgb, mossy);
	float low = 1.0 - smoothstep(0.0, 0.1, above);
	colour = mix(colour, vec3(0.05, 0.035, 0.022) * (0.6 + 0.8 * grown), 0.6 * low);

	float wet = rain_state.x * smoothstep(-0.3, 0.4, facing.y);
	ALBEDO = colour * mix(1.0, 0.72, wet);
	ROUGHNESS = mix(mix(shines, 1.0, mossy), 0.3, wet * (1.0 - 0.6 * mossy));
	METALLIC = 0.0;
	sky_tint = vec3(1.0);
	NORMAL_MAP_DEPTH = 0.8;
	float sky = part == 0 ? mix(0.55, 1.0, UV2.y) * mix(0.55, 1.0, smoothstep(0.0, 0.3, above)) : UV2.y;
	AO = sky_open * sky;
	mirrored = mirror * (1.0 - 0.7 * mossy) * mix(0.4, 1.0, sky);
	SPECULAR = mirrored;
	light_through *= 1.0 - mossy;

	// It breathes, slowly, each in a time of its own.
	float breathes = 0.84 + 0.16 * sin(0.7 * TIME + 40.0 * copy.w);
	// As much in the shade of a wood as at dusk.
	float dark = max(1.0 - twilight, 0.6 * smoothstep(0.75, 0.45, sky_open));
	EMISSION = glow_colour.rgb * glows * breathes * mix(glow_by_day, 1.0, dark) * (1.0 - mossy);
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
