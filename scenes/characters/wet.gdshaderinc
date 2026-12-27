// What the water left on a character (docs/design/player-character.md, "Wet and dry"; #361): how wet the skin, the hair
// and the gear are, each up to the height that was under water. CharacterWetness sets it, per instance. Who is dry
// pays next to nothing.
//
// A shader defines GETS_WET before it includes painterly.gdshaderinc, whose vertex() then sets wet_place, and asks
// wetness() in fragment().

// Up to these heights (metres above the soles, as one stands), from low to high, it is so wet, 0 to 1. What
// lies lower was in the water last, so the amounts go down from the first to the last; 0 in the first is dry.
instance uniform vec4 wet_lines = vec4(0.0);
instance uniform vec4 wet_amounts = vec4(0.0);
// For a mesh that does not know where its vertices are on someone who stands (CUSTOM0, which
// CharacterWetness.places() makes): the height of VERTEX is its product with the first three, plus the fourth.
instance uniform vec4 wet_height = vec4(0.0);

#define KNOWS_TWILIGHT
#include "res://scenes/shaders/dust.gdshaderinc"

group_uniforms wet;
// How far the edge of what was under water goes up and down, and how soft it is, in metres.
uniform float wet_ragged : hint_range(0.0, 0.2) = 0.018;
uniform float wet_edge : hint_range(0.001, 0.1) = 0.012;
group_uniforms;

// Where this is on someone who stands, in metres: it stays there however they move.
varying vec3 wet_place;

// [vertex] is VERTEX and [standing] CUSTOM0, for wet_place.
vec3 wet_place_of(vec3 vertex, vec3 standing) {
	return wet_height == vec4(0.0) ? standing : vec3(vertex.x, dot(vec4(vertex, 1.0), wet_height), vertex.z);
}

vec3 wet_lot(vec3 cell) {
	vec3 p = fract(cell * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// Soft lumps, 0 to 1, one to a unit of [at].
float wet_lumps(vec3 at) {
	vec3 cell = floor(at);
	vec3 in_it = smoothstep(0.0, 1.0, at - cell);
	vec4 near = vec4(wet_lot(cell).x, wet_lot(cell + vec3(1.0, 0.0, 0.0)).x, wet_lot(cell + vec3(0.0, 1.0, 0.0)).x, wet_lot(cell + vec3(1.0, 1.0, 0.0)).x);
	cell.z += 1.0;
	vec4 past = vec4(wet_lot(cell).x, wet_lot(cell + vec3(1.0, 0.0, 0.0)).x, wet_lot(cell + vec3(0.0, 1.0, 0.0)).x, wet_lot(cell + vec3(1.0, 1.0, 0.0)).x);
	vec4 sides = mix(near, past, in_it.z);
	vec2 ends = mix(sides.xz, sides.yw, in_it.x);
	return mix(ends.x, ends.y, in_it.y);
}

// How wet it is here, 0 to 1.
float wetness() {
	if (wet_amounts.x <= 0.0) {
		return 0.0;
	}
	// Water runs down, so the patches are longer than wide.
	float patches = wet_lumps(wet_place * vec3(17.0, 7.0, 17.0)) * 0.65 + wet_lumps(wet_place * vec3(61.0, 27.0, 61.0)) * 0.35;
	float height = wet_place.y + (patches - 0.5) * 2.0 * wet_ragged;
	float edge = wet_edge + fwidth(wet_place.y);
	vec4 up_to = wet_amounts * (1.0 - smoothstep(wet_lines - edge, wet_lines + edge, vec4(height)));
	float most = max(max(up_to.x, up_to.y), max(up_to.z, up_to.w));
	// It dries in patches.
	return smoothstep(patches * 0.45, patches * 0.45 + 0.55, most);
}

// The magic dust on the head, the shoulders and whatever else faces up (#388): [normal] is NORMAL and [vertex] VERTEX.
vec3 dust_on_them(vec3 normal, vec3 vertex, mat4 inv_view) {
	// Its grain goes by the distance: between two strands of hair the place jumps.
	return dust_lies > 0.0 ? 1.4 * dust_glow(wet_place.xz * 1.4 + 0.7 * wet_place.y, -0.0011 * vertex.z, (mat3(inv_view) * normal).y + 0.25) : vec3(0.0);
}

// The drops on something that takes no water: small ones, and larger ones that run down. The wetter it is, the
// more there are. In xyz which way and how steeply they go up, in the space of wet_place, and in w whether there is one,
// 0 to 1: none where a pixel is as large as a drop.
vec4 wet_drops(float wet) {
	float seen = 1.0 - smoothstep(0.0009, 0.0028, length(fwidth(wet_place)));
	vec4 found = vec4(0.0);
	if (seen <= 0.0) {
		return found;
	}
	for (int i = 0; i < 2; i++) {
		vec3 size = i == 0 ? vec3(0.0048) : vec3(0.0085, 0.017, 0.0085);
		vec3 at = wet_place / size + float(i) * 7.3;
		vec3 cell = floor(at);
		vec3 lot = wet_lot(cell);
		vec3 middle = cell + 0.5 + (lot - 0.5) * 0.4;
		float wide = 0.16 + 0.24 * fract(lot.x * 7.0);
		vec3 off = (at - middle) / wide;
		float inside = 1.0 - dot(off, off);
		if (inside > 0.0 && fract(lot.y * 13.0) < wet * (i == 0 ? 0.6 : 0.3)) {
			found = vec4(-off * size.x / size * 1.3, smoothstep(0.0, 0.3, inside)) * seen;
		}
	}
	return found;
}

// [normal] on a surface that goes up as [slope] says, in the space of wet_place; [vertex] is VERTEX.
vec3 wet_bump(vec3 normal, vec3 vertex, vec3 slope) {
	vec3 across = dFdx(vertex);
	vec3 along = dFdy(vertex);
	vec3 a = cross(along, normal);
	vec3 b = cross(normal, across);
	float area = dot(across, a);
	vec2 rises = vec2(dot(slope, dFdx(wet_place)), dot(slope, dFdy(wet_place)));
	return normalize(abs(area) * normal - sign(area) * (rises.x * a + rises.y * b));
}
