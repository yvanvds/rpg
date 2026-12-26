// Tracks in snow and sand on the ground (#335; docs/design/world-building.md, "Tracks in snow and sand"), for
// ground.gdshader. scripts/world/ground_tracks.gd keeps the map, in metres above or below the ground, and says
// where it is.

group_uniforms tracks;
uniform highp sampler2D tracks : hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
// The metres of a texel of it.
uniform float tracks_texel = 0.0125;
// The player's place (x, z), how far round it there are tracks, in metres, and how wide the map is. No tracks
// where the third is 0.
uniform vec4 tracks_window = vec4(0.0);
// In how many steps it looks for where the eye meets a print; 0 for none.
uniform int tracks_steps = 3;
group_uniforms;

// How deep a print is that is as firm and as dark as one gets, in metres.
const float TRACK_DEEP = 0.03;
// Metres from the eye up to which one looks into a print.
const float TRACK_LOOKS_IN = 9.0;
// The grain of the ground that is gone where a foot has been, in metres: ripples and crumbs.
const float TRACK_BLUR = 0.035;

struct Track {
	// How much there is of tracks here: 1, and less to the end of the map; 0 where nothing is to be drawn.
	float near;
	// Metres above the ground, or below it, and how much it rises to the east and to the south in a metre.
	float high;
	vec2 rises;
	// How much of the ground's own grain is gone, from 0 to 1.
	float trodden;
};

// How much there is of tracks at [place] (x, z): 1, and less to the end of the map.
float tracks_near(vec2 place) {
	return tracks_window.z > 0.0 ? 1.0 - smoothstep(0.6, 1.0, distance(place, tracks_window.xy) / tracks_window.z) : 0.0;
}

float track_at(vec2 place, vec2 ddx, vec2 ddy) {
	return textureGrad(tracks, place / tracks_window.w, ddx / tracks_window.w, ddy / tracks_window.w).r;
}

// Where the eye sees [place] in a print: a little farther on, as the ground is lower there. [to_eye] is the way to the
// eye, and [up] that of the ground.
vec2 track_seen(vec2 place, vec3 to_eye, vec3 up, float away, vec2 ddx, vec2 ddy) {
	if (tracks_steps == 0 || away > TRACK_LOOKS_IN) {
		return place;
	}
	// Along the ground for each metre down. Not too far, or a print seen along the ground is drawn out.
	vec3 along = to_eye - up * dot(to_eye, up);
	vec2 aside = -along.xz / max(dot(to_eye, up), 0.35);
	const float LOWEST = -0.1;
	const float HIGHEST = 0.015;
	float last = HIGHEST;
	float over = HIGHEST - track_at(place + aside * -HIGHEST, ddx, ddy);
	float seen = 0.0;
	for (int i = 1; i <= tracks_steps; i++) {
		float level = mix(HIGHEST, LOWEST, float(i) / float(tracks_steps));
		float now = level - track_at(place - aside * level, ddx, ddy);
		if (now <= 0.0) {
			// Between the last step and this one, twice.
			seen = mix(last, level, over / max(over - now, 0.0001));
			float there = seen - track_at(place - aside * seen, ddx, ddy);
			seen = there > 0.0 ? mix(seen, level, there / max(there - now, 0.0001)) : mix(last, seen, over / max(over - there, 0.0001));
			break;
		}
		last = level;
		over = now;
		seen = level;
	}
	return place - aside * seen * (1.0 - smoothstep(0.6, 1.0, away / TRACK_LOOKS_IN));
}

// The tracks at [place], for an [eye] that is so far [away]; a [pixel] is so wide there.
Track track_on(vec3 place, vec3 eye, vec3 up, float away, float pixel, vec2 ddx, vec2 ddy) {
	Track track = Track(tracks_near(place.xz), 0.0, vec2(0.0), 0.0);
	if (track.near > 0.0) {
		vec2 at = track_seen(place.xz, normalize(eye - place), up, away, ddx, ddy);
		float step = max(1.2 * tracks_texel, 0.6 * pixel);
		vec2 east = vec2(step, 0.0);
		vec2 south = vec2(0.0, step);
		track.high = track_at(at, ddx, ddy);
		track.rises = vec2(track_at(at + east, ddx, ddy) - track_at(at - east, ddx, ddy),
				track_at(at + south, ddx, ddy) - track_at(at - south, ddx, ddy)) / (2.0 * step);
		track.trodden = track.near * smoothstep(0.002, 0.012, -track.high);
	}
	return track;
}
