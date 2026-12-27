// Where there are clouds, and how much of the sun's light they leave (#386; docs/design/sky-and-weather.md). The sky
// (scenes/env/sky.gdshader) and what is lit far away, the ground and the grass, have the same clouds by this, and so has
// CloudCover (scripts/world/cloud_cover.gd), which works out the same for the place of the camera: keep them alike.

// How thick the clouds are over a place: evenly spread over 0 to 1, so that the cover is the share of the sky that has any.
global uniform sampler2D cloud_map : repeat_enable, filter_linear;
// Metres that the wind took them (x, z), the cover, and 1 / the light that they leave where the camera is.
global uniform vec4 cloud_state;
// The way to the sun, or to the moon that gives the light.
global uniform vec3 cloud_way;

// Metres that the map covers, how gradually a cloud gets thicker from its edge on, and metres above the sea at which they float.
const float CLOUD_TILE = 12000.0;
const float CLOUD_SOFT = 0.3;
const float CLOUD_BASE = 1300.0;
// The light that is left under a thick cloud, and from which thickness on.
const float CLOUD_LIGHT_LEFT = 0.24;
const float CLOUD_DARK_AT = 0.5;

// How thick the clouds are over [place] (x, z), 0 to 1.
float cloud_over(vec2 place) {
	if (cloud_state.z <= 0.0) {
		return 0.0;
	}
	return clamp((textureLod(cloud_map, (place - cloud_state.xy) / CLOUD_TILE, 0.0).r - 1.0 + cloud_state.z * (1.0 + CLOUD_SOFT)) / CLOUD_SOFT, 0.0, 1.0);
}

// The share of the sun's light that comes to [place].
float cloud_light_at(vec3 place) {
	vec2 through = place.xz + cloud_way.xz * (CLOUD_BASE - place.y) / max(cloud_way.y, 0.2);
	return mix(1.0, CLOUD_LIGHT_LEFT, smoothstep(0.0, CLOUD_DARK_AT, cloud_over(through)));
}

// The same against that where the camera is, which the energy of the light already has (SunCycle).
float cloud_light_from_here(vec3 place) {
	return cloud_light_at(place) * cloud_state.w;
}
