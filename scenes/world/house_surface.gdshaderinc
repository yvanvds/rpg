// What the inside and the outside of a house are made of (#492; docs/design/houses.md, "What they are made of"), for house_inside.gdshader and house_outside.gdshader: no two pieces have the
// same colour, dirt lies where they meet, and what is large has stains.
//
// COLOR.a is how light the piece is that a vertex belongs to, or which wash a wall has, COLOR.b how sooty it is; UV2.x is how dirty it is there, and UV2.y how old it looks, 0 to 1
// (tools/houses/house_skin.gd).

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// Four fields of smooth noise (assets/ground/variation.webp).
uniform sampler2D stain_texture : filter_linear_mipmap, repeat_enable, hint_default_white;
// The colours that its pieces have when they are new and when they are old, how light it is, and how much lighter or darker one piece is than the next.
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 tint_other : source_color = vec4(1.0);
uniform float lighter = 1.0;
uniform float pieces : hint_range(0.0, 1.0) = 0.0;
uniform float bump : hint_range(0.0, 2.0) = 1.0;
uniform vec4 dirt : source_color = vec4(0.4, 0.33, 0.25, 1.0);
uniform float dirty : hint_range(0.0, 1.0) = 0.5;
uniform float stains : hint_range(0.0, 1.0) = 0.3;
// Where the plaster has come off, what is under it, daub.
uniform vec4 daub : source_color = vec4(0.5, 0.38, 0.25, 1.0);
uniform float comes_off : hint_range(0.0, 1.0) = 0.0;
// 1 where it is painted: in the colour of the house's front door.
uniform float painted : hint_range(0.0, 1.0) = 0.0;
// The washes that a wall can have beside white: COLOR.a at 0.5, and at 1.
uniform vec4 cream : source_color = vec4(1.0);
uniform vec4 yellow : source_color = vec4(1.0);
// And the wash when it is fresh: at an age of 0, and no more from CLEAN on (tools/houses/house_hand.gd).
uniform vec4 chalk : source_color = vec4(0.97, 0.965, 0.94, 1.0);
const float CLEAN = 0.11;
instance uniform vec4 paint : source_color, instance_index(0) = vec4(0.5, 0.4, 0.3, 1.0);

// A place on a wall, along it and up, or on a floor.
vec2 house_place(vec3 place, vec3 facing) {
	// Of a round wall the part that goes along x = -z would have the same all along.
	return abs(facing.y) > 0.7 ? place.xz : vec2(place.x + (facing.x * facing.z > 0.2 ? -place.z : place.z), place.y);
}

// Its colour, with in alpha how rough it is.
vec4 house_colour(vec2 uv, vec2 at, vec2 own, vec4 color, float streaks) {
	vec4 colour = texture(albedo_texture, uv);
	float middle = max(dot(textureLod(albedo_texture, vec2(0.5), 16.0).rgb, vec3(0.333)), 0.01);
	float worn = dot(colour.rgb, vec3(0.333)) / middle;
	vec4 large = texture(stain_texture, at / 6.3 + 0.13);
	vec4 small = texture(stain_texture, at / 1.7 + 0.57);
	float age = own.y;
	// A wall that somebody chalks every spring: nearly white over what the scan has of stains, and with little of its cream or yellow left.
	float chalked = comes_off > 0.0 ? clamp(1.0 - age / CLEAN, 0.0, 1.0) : 0.0;
	colour.rgb = mix(colour.rgb, chalk.rgb * mix(0.8, 1.0, clamp(worn, 0.0, 1.0)), 0.85 * chalked);
	vec3 albedo = colour.rgb * mix(mix(mix(vec3(1.0), cream.rgb, clamp(color.a * 2.0, 0.0, 1.0)), yellow.rgb, clamp(color.a * 2.0 - 1.0, 0.0, 1.0)), vec3(1.0), 0.6 * chalked);
	albedo *= mix(tint.rgb, tint_other.rgb, own.y) * lighter * mix(1.0 - pieces, 1.0 + pieces, color.a);
	albedo = mix(albedo, paint.rgb * mix(1.0 - 0.4 * pieces, 1.0 + 0.4 * pieces, color.a) * mix(0.5, 1.15, clamp(worn * 0.6, 0.0, 1.0)), painted * smoothstep(0.42, 0.72, worn + 0.5 * (small.r - 0.5) - 0.25 * own.x));
	// Old water, smoke and hands.
	float stain = (large.r - 0.5) * 1.3 + (small.g - 0.5) * 0.7;
	float runs = smoothstep(0.52, 0.85, texture(stain_texture, vec2(at.x / 0.9, at.y / 11.0)).b) * streaks;
	albedo *= mix(vec3(1.0), dirt.rgb, stains * mix(0.3, 1.1, age) * clamp(0.32 - stain * 0.95 + 0.6 * runs, 0.0, 0.9));
	float lies = smoothstep(0.1, 1.0, own.x + 0.75 * (small.b - 0.5) + 0.35 * (large.g - 0.5));
	albedo *= mix(vec3(1.0), dirt.rgb, dirty * mix(0.55, 1.05, age) * (1.0 - 0.6 * chalked) * lies);
	// The older a wall is, the more of it has come off.
	float off = large.b * 0.55 + small.a * 0.45 + 0.05 * own.x + 0.05 * (worn - 1.0) - mix(0.2, 0.0, smoothstep(0.1, 0.9, age)) - 0.3 * chalked;
	float bare = comes_off * smoothstep(0.70, 0.715, off);
	albedo = mix(albedo, daub.rgb * (0.35 + 0.65 * worn) * (0.8 + 0.4 * small.r), bare);
	albedo *= 1.0 - 0.45 * comes_off * smoothstep(0.685, 0.7, off) * (1.0 - smoothstep(0.715, 0.735, off));
	return vec4(albedo, colour.a);
}
