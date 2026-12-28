// The look of the cacti (#415; docs/design/trees-and-foliage.md, "Cacti and other plants of the desert"): a waxy skin that is darker between its ribs, paler and corky at its
// foot, with a pale cushion of spines at each step along a rib, and the spines, the flowers and the fruit, in the light that everything shares.
//
// The mesh says where a place is: UV2.x is the part (0 the skin, 1 a spine, 2 a petal, 3 a fruit), UV2.y how much sky it sees. Of the skin UV is on which rib it is, a whole
// number on its crest, and how many metres up; of a petal UV.x is how far from the middle of the flower.
// The copies are listed as those of rock.gdshaderinc are: INSTANCE_CUSTOM is how light one is, how mossy, how much lies on it, and a chance; COLOR the slope of the ground, and how deep it stands in it.
shader_type spatial;
render_mode cull_disabled;

#include "res://scenes/shaders/painterly_light.gdshaderinc"
#include "res://scenes/shaders/rain.gdshaderinc"

uniform vec4 skin : source_color = vec4(0.36, 0.47, 0.25, 1.0);
// What some of them are instead, and the colour where they grow.
uniform vec4 skin_other : source_color = vec4(0.42, 0.49, 0.32, 1.0);
uniform vec4 skin_top : source_color = vec4(0.55, 0.63, 0.32, 1.0);
uniform vec4 cork : source_color = vec4(0.46, 0.38, 0.28, 1.0);
// Up to how many metres above the ground the cork goes.
uniform float cork_up_to = 0.8;
// How much darker it is between the ribs.
uniform float ribbed : hint_range(0.0, 1.0) = 0.55;
// Metres from one cushion of spines to the next along a rib, and from rib to rib; and how large a cushion is.
uniform float step_along = 0.16;
uniform float step_across = 0.1;
uniform float cushion = 0.013;
uniform vec4 spine : source_color = vec4(0.86, 0.79, 0.6, 1.0);
uniform vec4 petal : source_color = vec4(0.93, 0.35, 0.55, 1.0);
uniform vec4 petal_other : source_color = vec4(0.96, 0.72, 0.2, 1.0);
uniform vec4 heart : source_color = vec4(0.98, 0.85, 0.35, 1.0);
uniform vec4 fruit : source_color = vec4(0.68, 0.09, 0.13, 1.0);
uniform sampler2D noise_texture : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float roughness : hint_range(0.0, 1.0) = 0.58;
uniform float mirror : hint_range(0.0, 1.0) = 0.42;

varying flat vec4 copy;
varying vec3 local;
varying float above;
varying float mirrored;
varying vec3 sky_tint;

void vertex() {
	bool listed = INSTANCE_CUSTOM.x > 0.0;
	copy = listed ? INSTANCE_CUSTOM : vec4(0.95, 0.0, 0.0, 0.5);
	vec2 slope = listed ? COLOR.rg * 4.0 - 2.0 : vec2(0.0);
	vec3 place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local = VERTEX * length(MODEL_MATRIX[0].xyz) + 7.0 * copy.w;
	vec3 from = place - MODEL_MATRIX[3].xyz;
	above = from.y - dot(from.xz, slope) - (listed ? COLOR.b : 0.0);
	sky_open = canopy_open(place);
}

void fragment() {
	int part = int(UV2.x + 0.5);
	float broad = texture(noise_texture, local.xz * 0.31 + local.y * 0.23).a;
	float fine = texture(noise_texture, local.xy * 1.7 + local.z * 1.3).a;
	vec3 colour;
	float shines = roughness;
	float sky = UV2.y;
	mirrored = mirror;
	if (part == 0) {
		float across = UV.x;
		float seen_across = fwidth(across);
		// Its mean where the ribs are finer than a pixel.
		float crest = mix(0.5 + 0.5 * cos(6.2832 * across), 0.55, smoothstep(0.3, 0.8, seen_across));
		colour = mix(skin.rgb, skin_other.rgb, smoothstep(0.25, 0.75, copy.w + 0.5 * (broad - 0.5)));
		colour = mix(colour, skin_top.rgb, 0.55 * smoothstep(0.3, 1.0, UV2.y) * smoothstep(0.35, 0.8, broad));
		colour *= mix(1.0 - ribbed, 1.08, crest) * mix(0.84, 1.16, fine);
		// Old skin has scars, most near the ground.
		float corky = smoothstep(0.45, 0.8, 1.15 * (1.0 - above / cork_up_to) + 0.55 * (broad - 0.5) + 0.35 * (fine - 0.5));
		colour = mix(colour, cork.rgb * mix(0.65, 1.2, fine), 0.85 * corky);
		shines = mix(shines, 0.95, corky);
		mirrored *= 1.0 - 0.8 * corky;
		// The cushions stand on the crests, on one rib between those of the next.
		float rib = floor(across + 0.5);
		vec2 to = vec2((across - rib) * step_across, (fract(UV.y / step_along + 0.5 * mod(rib, 2.0)) - 0.5) * step_along);
		float seen = fwidth(UV.y) + seen_across * step_across;
		float spot = 1.0 - smoothstep(0.6, 1.25, length(to) / cushion);
		float mean = clamp(3.1416 * cushion * cushion / (step_across * step_along), 0.0, 1.0);
		spot = mix(spot, mean, smoothstep(0.8 * cushion, 3.0 * cushion, seen));
		colour = mix(colour, spine.rgb * 0.8, spot);
		shines = mix(shines, 0.95, spot);
		sky *= mix(1.0 - 0.5 * ribbed, 1.0, crest);
	} else if (part == 1) {
		colour = spine.rgb * mix(0.75, 1.1, UV.x);
		mirrored *= 0.5;
	} else if (part == 2) {
		colour = mix(petal.rgb, petal_other.rgb, step(0.62, copy.w)) * mix(0.72, 1.12, UV.x);
		colour = mix(heart.rgb, colour, smoothstep(0.16, 0.34, UV.x));
		shines = 0.8;
		mirrored *= 0.4;
	} else {
		colour = fruit.rgb * mix(0.75, 1.25, fine);
		shines = 0.42;
	}
	colour *= copy.x;
	vec3 facing = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	// The sand that is blown against it.
	float low = 1.0 - smoothstep(0.0, 0.09, above + 0.08 * (broad - 0.5));
	colour = mix(colour, vec3(0.47, 0.27, 0.12) * mix(0.8, 1.15, fine), 0.7 * low);
	float wet = rain_state.x * smoothstep(-0.3, 0.4, facing.y);
	ALBEDO = colour * mix(1.0, 0.75, wet);
	ROUGHNESS = mix(shines, 0.3, wet);
	METALLIC = 0.0;
	sky_tint = vec3(1.0);
	AO = sky_open * mix(0.5, 1.0, sky);
	mirrored *= mix(0.4, 1.0, sky);
	SPECULAR = mirrored;
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
