// The look of the rocks (#417; docs/design/trees-and-foliage.md, "Rocks"), for rock.gdshader and rock_scanned.gdshader: the stone of its family in the
// light that everything shares, and on top of that what makes a rock belong to the place where it is: snow or sand that lies on it and is
// blown against its foot, moss and lichen, the dark and the weed that the sea leaves, and rain.
//
// RockField lists the copies, and gives each in INSTANCE_CUSTOM how light it is, how mossy it is and how much snow or sand it carries, 0 to 1, and a chance;
// and in COLOR how the ground slopes there, along x and z, from -2 to 2, and how many metres of it are in the ground.
//
// With SCANNED defined it has the skin of a scanned stone, in UV. Else the family's tile is seen from three sides, and UV is how much sky a place sees, and how much it
// is an edge.

#include "res://scenes/shaders/painterly_light.gdshaderinc"
#include "res://scenes/shaders/rain.gdshaderinc"

#ifdef SCANNED
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
#endif
// The tile of its family, and metres that it covers.
uniform sampler2D stone_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float stone_size = 2.6;
// How light the tile is on average, in linear light.
uniform float stone_light = 0.16;
uniform float stone_strength : hint_range(0.0, 2.0) = 1.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.88;
uniform float mirror : hint_range(0.0, 1.0) = 0.3;
// Beds of another colour, how much they show, and how many metres they are apart.
uniform vec4 bed_tint : source_color = vec4(1.0);
uniform float beds : hint_range(0.0, 1.0) = 0.0;
uniform float bed_metres = 1.4;
// How much lighter its worn edges are.
uniform float worn : hint_range(0.0, 1.0) = 0.25;
// What grows on it.
uniform sampler2D moss_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float moss_size = 1.3;
uniform vec4 moss_tint : source_color = vec4(0.78, 0.8, 0.66, 1.0);
// The snow or the sand that lies on it.
uniform sampler2D cover_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float cover_size = 2.4;
uniform vec4 cover_tint : source_color = vec4(1.0);
// How steep it can lie, as the upwards part of the normal, and how many metres it is blown up against the foot.
uniform float cover_steep : hint_range(0.0, 1.0) = 0.62;
uniform float cover_foot = 0.3;
// The earth and the grit at its foot, and up to how many metres.
uniform vec4 earth : source_color = vec4(0.22, 0.19, 0.16, 1.0);
uniform float earth_up_to = 0.2;
// Metres above the sea up to which it is wet, and up to which weed grows on it; 0 away from the sea.
uniform float wet_up_to = 0.0;
uniform vec4 weed : source_color = vec4(0.17, 0.19, 0.09, 1.0);

varying flat vec4 copy;
varying vec3 place;
varying vec3 metres;
varying vec3 facing;
varying vec3 own_facing;
varying flat mat3 turned;
varying float above;
varying float mirrored;
varying vec3 sky_tint;

void vertex() {
	// One that is not in a list, as in a picture for review.
	bool listed = INSTANCE_CUSTOM.x > 0.0;
	copy = listed ? INSTANCE_CUSTOM : vec4(0.95, 0.1, 0.0, 0.5);
	vec2 slope = listed ? COLOR.rg * 4.0 - 2.0 : vec2(0.0);
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 sizes = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	// Each copy has another part of the tile.
	metres = VERTEX * sizes + vec3(7.3, 0.0, 3.1) * floor(copy.w * 16.0);
	own_facing = NORMAL;
	turned = mat3(MODEL_MATRIX[0].xyz / sizes.x, MODEL_MATRIX[1].xyz / sizes.y, MODEL_MATRIX[2].xyz / sizes.z);
	facing = normalize(mat3(MODEL_MATRIX) * (NORMAL / (sizes * sizes)));
	vec3 from = place - MODEL_MATRIX[3].xyz;
	above = from.y - dot(from.xz, slope) - (listed ? COLOR.b : 0.0);
	sky_open = canopy_open(place);
}

vec3 sided(sampler2D tile, vec3 at, vec3 sides) {
	return texture(tile, at.zy).rgb * sides.x + texture(tile, at.xz).rgb * sides.y + texture(tile, at.xy).rgb * sides.z;
}

void fragment() {
	vec3 sides = pow(abs(own_facing), vec3(5.0));
	sides /= sides.x + sides.y + sides.z;
	// Downwards on the picture is downwards on the rock.
	vec3 at = metres * vec3(1.0, -1.0, 1.0) / stone_size;
	vec3 stone = sided(stone_texture, at, sides);
	const vec3 GREY = vec3(0.2126, 0.7152, 0.0722);
	// The same tile much larger, so that it does not repeat on a wall, and a cliff has light and dark parts.
	vec3 far_at = at * 0.19 + vec3(0.37, 0.11, 0.73);
	float broad = dot(sided(stone_texture, far_at, sides), GREY) / stone_light;
	float sky = 1.0;
	float edge = 0.3;
#ifdef SCANNED
	vec3 colour = texture(albedo_texture, UV).rgb * mix(1.0, clamp(dot(stone, GREY) / stone_light, 0.4, 1.8), 0.35);
#else
	vec3 colour = stone * mix(1.0, clamp(broad, 0.4, 1.9), 0.7);
	sky = UV.x;
	edge = UV.y;
	colour *= mix(0.62, 1.0, sky) * (1.0 + worn * (edge - 0.3));
#endif
	if (beds > 0.0) {
		float level = metres.y / bed_metres + 0.5 * broad + copy.w * 9.0;
		float bed = 0.5 + 0.3 * sin(6.283 * level) + 0.2 * sin(2.63 * 6.283 * level + 1.0);
		colour = mix(colour, colour * bed_tint.rgb, beds * smoothstep(0.35, 0.75, bed));
	}
	colour *= tint.rgb * copy.x;

	vec4 grown = texture(moss_texture, place.xz / moss_size + copy.w * 7.0);
	float patches = texture(moss_texture, place.xz / (moss_size * 3.7) + place.y * 0.11 + copy.w * 3.0).a;
	float broken = 0.9 * (patches - 0.5) + 0.7 * (texture(moss_texture, place.zx / (moss_size * 1.9) + place.y * 0.23).a - 0.5);
	float up = facing.y + broken + 0.4 * (grown.a - 0.5);
	float mossy = smoothstep(1.02 - 1.5 * copy.y, 1.32 - 1.5 * copy.y, up) * smoothstep(0.0, 0.12, copy.y);
	vec3 moss = mix(texture(moss_texture, place.zy / moss_size).rgb * abs(facing.x) + texture(moss_texture, place.xy / moss_size).rgb * abs(facing.z), grown.rgb, smoothstep(0.35, 0.8, facing.y));
	colour = mix(colour, moss * moss_tint.rgb, mossy);

	float low = 1.0 - smoothstep(0.0, earth_up_to, above + 0.12 * broken);
	colour = mix(colour, earth.rgb * (0.6 + 0.8 * grown.a), 0.7 * low);

	// What lies on it, and what is blown against it.
	float steep = mix(1.05, cover_steep, copy.z);
	float covered = smoothstep(steep - 0.05, steep + 0.12, facing.y + 0.25 * broken) * mix(1.0, smoothstep(0.35, 0.75, sky + 0.3), 0.7);
	covered = max(covered, (1.0 - smoothstep(0.5, 1.0, above / (cover_foot * (0.4 + 1.6 * patches)))) * smoothstep(-0.3, 0.3, facing.y + 0.2));
	covered *= smoothstep(0.0, 0.1, copy.z);
	colour = mix(colour, texture(cover_texture, place.xz / cover_size).rgb * cover_tint.rgb, covered);

	float wet = rain_state.x * smoothstep(-0.3, 0.4, facing.y);
	if (wet_up_to > 0.0) {
		float height = place.y + 0.9 * broken;
		float weedy = (1.0 - smoothstep(0.1 * wet_up_to, 0.45 * wet_up_to, height)) * smoothstep(-0.5, 0.3, facing.y + broken);
		colour = mix(colour, weed.rgb * (0.4 + 1.2 * grown.a), 0.8 * weedy);
		wet = max(wet, 1.0 - smoothstep(0.55 * wet_up_to, wet_up_to, height));
	}
	wet *= 1.0 - covered;
	ALBEDO = colour * mix(1.0, 0.58, wet);
	ROUGHNESS = mix(mix(roughness, 1.0, max(mossy, 0.6 * covered)), 0.42, wet * (1.0 - 0.6 * mossy));
	METALLIC = 0.0;
	sky_tint = vec3(1.0);
	float soft = max(0.8 * mossy, covered);
#ifdef SCANNED
	NORMAL_MAP = mix(texture(normal_texture, UV).rgb, vec3(0.5, 0.5, 1.0), soft);
#else
	// The tile's bumps from three sides, each laid over the surface as it is there.
	vec3 n = normalize(own_facing);
	vec2 a = texture(stone_normal, at.zy).rg * 2.0 - 1.0;
	vec2 b = texture(stone_normal, at.xz).rg * 2.0 - 1.0;
	vec2 c = texture(stone_normal, at.xy).rg * 2.0 - 1.0;
	vec3 bumps = vec3(0.0, a.y, a.x) * sides.x + vec3(b.x, 0.0, -b.y) * sides.y + vec3(c.x, c.y, 0.0) * sides.z;
	a = texture(stone_normal, far_at.zy).rg * 2.0 - 1.0;
	b = texture(stone_normal, far_at.xz).rg * 2.0 - 1.0;
	c = texture(stone_normal, far_at.xy).rg * 2.0 - 1.0;
	bumps += vec3(0.0, a.y, a.x) * sides.x + vec3(b.x, 0.0, -b.y) * sides.y + vec3(c.x, c.y, 0.0) * sides.z;
	bumps -= n * dot(bumps, n);
	n = normalize(n + bumps * stone_strength * (1.0 - soft));
	NORMAL = normalize((VIEW_MATRIX * vec4(turned * n, 0.0)).xyz);
#endif
	// Between it and the ground hardly any light of the sky comes.
	AO = sky_open * mix(0.5, 1.0, smoothstep(-0.05, 0.45, above)) * mix(0.35, 1.0, sky);
	mirrored = mirror * (1.0 - 0.8 * soft);
	SPECULAR = mirrored;
}

#include "res://scenes/shaders/painterly_surface_light.gdshaderinc"
