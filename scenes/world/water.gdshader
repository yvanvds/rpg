// The water of the continent's lakes and rivers (#268; docs/design/world-building.md,
// "The water"), on the meshes of tools/worldgen/build_water.py. The sea is sea.gdshader.
//
// - Its ripples run the way the water does: UV is that way, in m/s east and south.
//   Two copies of the noise, half a period apart, take turns, so that it can run on
//   without being pulled out of shape. In a lake they only drift with the wind.
// - It hides the ground more the deeper it is, and at its very edge not at all, so the
//   shore has no hard line. How deep is measured from the surface, across it, and not in
//   height: up a river one sees a bed that is higher than the water in front of it (#293).
//   So it also holds for an eye under water.
// - Fast water is white.
// - Far away the ground is drawn in triangles larger than a river, which would come through
//   the water, or bury it. So from there on the water is opaque, and drawn as if it were
//   a little nearer. What lies behind it no longer tells where it ends then: its own depth
//   does, or a brook would be as wide as its mesh (#290).
// - Where a river comes to the sea (#288) its white dies out and its water becomes the
//   sea's, and in the last metres it fades away, over the sea that lies under it. Not
//   sooner: the sea has foam where the bed of the river comes up out of it. CUSTOM0 is how
//   many metres it still has to go, which is 0 wherever the mesh ends in the sea; how wide the
//   river is; and how deep the water is, below 0 where the ground is higher.
// - A lake has 0 for how wide it is. A small one (#443) says there how its water looks instead: down to -1 for
//   how black it is, as that of a pool in a swamp, and from -2 down to -3 for how clear, as that of a tarn.
//   The wind hardly gets to it.
// - The sea's swell runs up into it, the less the higher the river lies above the sea (#304).
//   So the two become one surface: a large river is so flat that it has centimetres to fall
//   over its last hundreds of metres, and the waves would come through it there.
// - Where a brook ends in another one, a river or a lake (#362) both surfaces lie there, and the brook
//   fades away over the other, which goes on under it. CUSTOM1 says how far it is gone: all there up to
//   0, and from 1 on nothing is left; and how much it has got already of the colour of a river. The
//   current of its mesh has turned into that of the other by then.
//   For this the brooks are drawn after the rivers, and a brook after the one that it ends in.
// - A steep brook is a torrent (#367): it falls from pool to pool. How much of one it is and its foam are in
//   CUSTOM1 too. Its white and its ripples follow the brook, by UV2: how many metres along it, and how far aside in
//   halves of its width. They run on at one speed, so nothing draws them out. A pool is clear, foam floats out into
//   it, and a fall is strands of white with the rock showing between them. Too far away to see a ledge it is a
//   broken thread, with the rock of its bed in it.
// - A river that is steep, from its source on (#370) or farther down (#372), is a torrent there too, with the mesh and the material of
//   a brook. That fades away over the river's own surface where it is calm, which has come up under it before by the same CUSTOM1.
// - Where a wide river is steep it has rapids (#374), whose mesh has the waves and the hollows round the boulders, and goes over
//   into the river in the same way. There the third number of CUSTOM1 is below 0, down to -1, and the fourth is how much foam
//   there is. It drifts with the current of the mesh, in lace; the water under it is paler from the air in it, and dark and smooth where there is none.
//
// The meshes go on under the banks, so nothing has to fit to the centimetre. They are
// drawn after the sea (render_priority in water_material.tres), which lies under the rivers near
// the coast.
shader_type spatial;
render_mode cull_disabled, shadows_disabled, specular_schlick_ggx;

#include "res://scenes/world/sea_colour.gdshaderinc"
#include "res://scenes/world/ground_depth.gdshaderinc"
#include "res://scenes/world/sea_swell.gdshaderinc"
#include "res://scenes/world/sea_ripples.gdshaderinc"
#include "res://scenes/shaders/rain.gdshaderinc"

uniform vec3 deep_color : source_color = vec3(0.075, 0.16, 0.19);
uniform vec3 shallow_color : source_color = vec3(0.2, 0.33, 0.32);
// Those of the rivers and lakes, which have the defaults of the two above: for a brook that comes into one.
uniform vec3 river_deep_color : source_color = vec3(0.075, 0.16, 0.19);
uniform vec3 river_shallow_color : source_color = vec3(0.2, 0.33, 0.32);
uniform vec3 foam_color : source_color = vec3(0.8, 0.86, 0.86);
// Metres of water that one sees through: to where it is nearly opaque.
uniform float clear_depth : hint_range(0.1, 20.0) = 0.75;
uniform float opacity : hint_range(0.0, 1.0) = 0.985;
// The same for the blackest and for the clearest small lake, with their colours, and how much of the ripples one has.
uniform vec3 dark_deep_color : source_color = vec3(0.022, 0.024, 0.02);
uniform vec3 dark_shallow_color : source_color = vec3(0.075, 0.06, 0.035);
uniform float dark_clear_depth : hint_range(0.1, 20.0) = 0.36;
uniform vec3 tarn_deep_color : source_color = vec3(0.03, 0.15, 0.2);
uniform vec3 tarn_shallow_color : source_color = vec3(0.13, 0.32, 0.33);
uniform float tarn_clear_depth : hint_range(0.1, 20.0) = 4.5;
uniform float small_lake_ripples : hint_range(0.0, 1.0) = 0.5;
// How opaque it is where it is not deep at all: less for a brook, whose bed one sees all over (#291).
uniform float clear_opacity : hint_range(0.0, 1.0) = 0.45;
// Metres of depth over which the edge fades in.
uniform float edge : hint_range(0.01, 1.0) = 0.12;
// How much less deep it counts there at most, in metres: a ragged edge, as round stones and tufts. A brook is
// only some centimetres deep in its middle too, so it ends within that depth.
uniform float ragged : hint_range(0.0, 0.3) = 0.05;
uniform sampler2D ripples : filter_linear_mipmap_anisotropic, repeat_enable;
// Metres that a copy of the noise covers.
uniform float ripple_size : hint_range(1.0, 64.0) = 7.0;
uniform float ripple_strength : hint_range(0.0, 1.0) = 0.22;
uniform vec2 wind = vec2(0.25, 0.12);
// Seconds that a copy runs before it starts again.
uniform float period : hint_range(0.5, 10.0) = 3.0;
// From which speed on, in m/s, water has white in it, and where it is mostly white.
uniform float white_from : hint_range(0.0, 10.0) = 1.0;
uniform float white_at : hint_range(0.0, 10.0) = 4.5;
// How much of that is in flecks, not even.
uniform float flecks : hint_range(0.0, 8.0) = 2.4;

// Of what one sees through the water, at least this part counts as depth. Along the water
// the angle to it is too small to go by: its normal is that of several triangles together.
uniform float grazing : hint_range(0.0, 0.5) = 0.05;

// Metres from the camera where the drawing for far away begins, and where it is
// complete; and how much nearer the water is then, as a part of the distance.
uniform float far_from : hint_range(0.0, 5000.0) = 200.0;
uniform float far_at : hint_range(0.0, 5000.0) = 900.0;
uniform float far_nearer : hint_range(0.0, 0.1) = 0.012;

// Metres before the sea where a river begins to change, or so many times its width for a wide
// one, and where it begins to fade.
// The fade of a small river is short, or the sea's line of foam on the bed shows from out at sea. That
// of a wide one is long, or it is a line across the water.
uniform float mouth_from : hint_range(1.0, 200.0) = 55.0;
uniform float mouth_wide : hint_range(0.0, 5.0) = 1.2;
uniform float mouth_fade : hint_range(1.0, 100.0) = 4.0;
uniform float mouth_fade_wide : hint_range(0.0, 2.0) = 0.6;
// The level of the sea, and how far above it its waves still move a river: more than they are high.
uniform float sea_level = -10000.0;
uniform float swell_reach : hint_range(0.05, 2.0) = 0.35;

// In a torrent: how fast its foam and its falls run, in m/s, and how opaque its water is where it is not deep at all.
uniform float foam_speed = 0.8;
uniform float fall_speed = 2.3;
uniform float torrent_opacity : hint_range(0.0, 1.0) = 0.16;
// How white its threads are, and how opaque it is between them, where it is too far away to see its ledges.
uniform float torrent_far_white : hint_range(0.0, 1.0) = 0.8;
uniform float torrent_far_opacity : hint_range(0.0, 1.0) = 0.45;

// In rapids: the colour of water with much air in it, how little one sees through it at least, metres that a copy of the
// noise of the foam covers, and seconds that it runs.
uniform vec3 aerated_color : source_color = vec3(0.3, 0.45, 0.46);
uniform float rapids_foam_size : hint_range(0.5, 10.0) = 2.6;
uniform float rapids_murk : hint_range(0.0, 1.0) = 0.96;
uniform float rapids_period : hint_range(0.2, 5.0) = 1.3;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;

varying vec3 world_place;
varying vec3 world_normal;
varying float to_sea;
varying float wide;
varying float deep;
varying vec4 joins;

void vertex() {
	world_place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = NORMAL;
	to_sea = CUSTOM0.x;
	wide = CUSTOM0.y;
	deep = CUSTOM0.z;
	joins = CUSTOM1;
	float above = (world_place.y - sea_level) / swell_reach;
	if (above < 1.0) {
		// It stays above the sea, whose waves are lower than swell_reach.
		vec3 waves = swell_at(world_place.xz, 2.0) * swell_over(sea_level - ground_at(world_place.xz)) * min(1.0 - above, 1.0);
		world_place.y += waves.z;
		world_normal = normalize(world_normal - vec3(waves.x, 0.0, waves.y));
	}
	// Nearer along the line of sight: at the same place on the screen.
	vec3 seen = (VIEW_MATRIX * vec4(world_place, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(seen * (1.0 - far_nearer * smoothstep(far_from, far_at, length(seen))), 1.0);
}

vec3 ripple(vec2 place, vec2 run, float phase) {
	// Each turn starts elsewhere in the noise, so the same pattern does not come back.
	vec2 start = vec2(0.37, 0.61) * floor(TIME / period + phase);
	return texture(ripples, (place - run * fract(TIME / period + phase) * period) / ripple_size + start).xyz;
}

// The noise of a torrent, from -0.5 to 0.5: [at] metres along it and aside, with patches that long and wide, at a speed.
float along_torrent(vec2 at, float speed, vec2 size) {
	at.x -= speed * TIME;
	return texture(ripples, at / size).x + texture(ripples, at.yx / size.yx * vec2(1.7, 1.9) + 0.37).y - 1.0;
}

// The same noise for rapids: finer, and in shorter turns, as the current differs much from place to place there.
vec3 rapids_noise(vec2 place, vec2 run, float size) {
	float turns = TIME / rapids_period;
	vec3 found = vec3(0.0);
	for (float half_turn = 0.0; half_turn < 0.6; half_turn += 0.5) {
		float phase = fract(turns + half_turn);
		vec2 start = vec2(0.37, 0.61) * floor(turns + half_turn);
		found += texture(ripples, (place - run * (phase - 0.5) * rapids_period) / size + start).xyz * (1.0 - abs(phase * 2.0 - 1.0));
	}
	return found;
}

void fragment() {
	vec2 run = UV + wind;
	float turn = abs(fract(TIME / period) * 2.0 - 1.0);
	vec3 noise = mix(ripple(world_place.xz, run, 0.0), ripple(world_place.xz, run, 0.5), turn);
	float speed = length(UV);

	// How deep the water is here, square to its surface, at what one sees through it.
	// Not quite endless where that is the sky.
	float depth = max(textureLod(depth_texture, SCREEN_UV, 0.0).r, 1e-7);
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec3 to_eye = mat3(INV_VIEW_MATRIX) * VIEW;
	// From either side of the surface.
	float path = distance(behind.xyz / behind.w, VERTEX);
	float below = path * max(abs(dot(to_eye, normalize(world_normal))), grazing);
	float rough_edge = clamp(texture(ripples, world_place.xz / 1.9).x + texture(ripples, world_place.zx / 0.63).y - 0.6, 0.0, 1.0);
	below -= ragged * rough_edge * exp(-max(below, 0.0) / 0.025);
	below += 10.0 * smoothstep(far_from, far_at, length(VERTEX));

	// A small lake: how black it is, or how clear.
	float black = wide > -1.5 ? clamp(-wide, 0.0, 1.0) : 0.0;
	float tarn = wide > -1.5 ? 0.0 : clamp(-wide - 2.0, 0.0, 1.0);

	// Far away the ripples are smaller than a pixel.
	float far = smoothstep(60.0, 900.0, -VERTEX.z);
	vec2 bend = (noise.xy * 2.0 - 1.0) * ripple_strength * (1.0 + 0.4 * speed) * (1.0 - 0.8 * far);
	bend *= wide < -0.001 ? small_lake_ripples : 1.0;

	float fast = clamp((speed - white_from) / (white_at - white_from), 0.0, 1.0);
	// Over broad patches that stay where they are, as over boulders.
	float patches = texture(ripples, world_place.xz / ripple_size * 0.23).x - 0.5;
	// Not along a straight line across the river.
	float river = smoothstep(0.0, max(mouth_from, mouth_wide * wide), to_sea * (1.0 + 1.5 * patches));
	fast *= river;
	float torrent = max(joins.z, 0.0);
	float rapids = max(-joins.z, 0.0);
	// Metres along it and aside, and how many of those a pixel covers.
	vec2 at = vec2(UV2.x, UV2.y * 0.5 * wide);
	float seen = max(length(dFdx(at)), length(dFdy(at)));
	float too_far = smoothstep(0.05, 0.22, seen);
	if (torrent > 0.0) {
		vec2 down = normalize(UV + vec2(1e-4, 0.0));
		vec2 waves = texture(ripples, (at - vec2(0.45 * TIME, 0.0)) / 1.3).xy + texture(ripples, (at.yx - vec2(0.0, 0.8 * TIME)) / 0.9 + 0.5).xy - 1.0;
		waves *= ripple_strength * (0.5 + 1.6 * joins.w) * (1.0 - too_far);
		bend = mix(bend, down * waves.x + vec2(-down.y, down.x) * waves.y, torrent);
	}
	vec3 churn = vec3(0.5);
	vec3 lace = vec3(0.5);
	if (rapids > 0.0) {
		churn = rapids_noise(world_place.xz, UV, rapids_foam_size);
		lace = rapids_noise(world_place.zx + 7.3, UV.yx, rapids_foam_size * 0.36);
		// Rough where it foams, and smooth where it runs deep and undisturbed.
		vec2 waves = (churn.xy * 2.0 - 1.0) + 0.9 * (lace.yx * 2.0 - 1.0);
		bend = mix(bend, waves * ripple_strength * (1.0 + 0.9 * joins.w) * (1.0 - 0.8 * far), rapids);
	}
	vec3 normal = normalize(world_normal + vec3(bend.x, 0.0, bend.y));
	float rough = mix(0.12, 0.35, far);
	float gusts = 0.5;
	float grain = max(length(dFdx(world_place.xz)), length(dFdy(world_place.xz)));
	if (river < 1.0) {
		// And its ripples become those of the sea.
		gusts = sea_gusts(ripples, world_place.xz);
		float strength = sea_strength(gusts);
		vec2 slope = sea_ripples_at(ripples, world_place.xz, strength) - world_normal.xz / world_normal.y;
		normal = normalize(mix(sea_normal(slope, strength, to_eye), normal, river));
		rough = mix(sea_roughness(strength, grain), rough, river);
	}
	rough = max(rough, 0.26 * rapids);
	// Rain: rings near by, and farther away the water is only rougher (#387).
	vec2 rings = rain_rings(world_place.xz, grain);
	normal = normalize(normal - vec3(rings.x, 0.0, rings.y));
	rough = max(rough, 0.3 * rain_state.y * smoothstep(0.01, 0.06, grain));
	NORMAL = normalize(mat3(VIEW_MATRIX) * normal);
	float white = 0.85 * smoothstep(0.3, 0.9, fast * 0.8 + (noise.x + noise.y - 1.0 + patches) * flecks * smoothstep(0.0, 0.1, fast));
	float ragged_side = 1.0;
	if (torrent > 0.0) {
		float falls = smoothstep(0.1, 0.5, 1.0 - normalize(world_normal).y);
		float lace = along_torrent(at, foam_speed, vec2(3.4, 2.5)) + 0.6 * along_torrent(at + 3.1, foam_speed * 1.3, vec2(1.3, 1.1));
		float strands = along_torrent(at, fall_speed, vec2(3.2, 0.6)) + 0.5 * along_torrent(at + 5.7, fall_speed * 1.25, vec2(1.6, 0.3));
		// More water comes down in one place than beside it, and that stays so.
		float more = along_torrent(at + 11.0, 0.0, vec2(5.0, 1.3)) + 0.5 * along_torrent(at, 0.0, vec2(1.7, 0.5));
		float froth = 0.9 * smoothstep(0.3, 0.75, joins.w * (0.72 + 1.1 * more) + 1.25 * mix(lace, strands, falls) * smoothstep(0.0, 0.25, joins.w));
		// Threads of some metres, for the falls and the pools that are too small to see: along it, and not bars across it.
		vec2 thread_at = vec2(at.x + 2.5 * UV2.y, 0.0);
		float threads = texture(ripples, thread_at / 70.0 + vec2(0.0, 0.3 + 0.13 * UV2.y)).x + texture(ripples, thread_at / 27.0 + vec2(0.0, 0.7 - 0.11 * UV2.y)).y - 1.0;
		// The fewer the less steep it is: there it is more pools than falls (#372).
		froth = mix(froth, torrent_far_white * smoothstep(-0.3, 0.35, threads - 0.6 * (1.0 - torrent)), too_far);
		white = mix(white, froth, smoothstep(0.0, 0.4, torrent));
		// Its sides break up between the stones.
		ragged_side = mix(1.0, smoothstep(1.3, 0.85, abs(UV2.y) + 0.7 * lace * (1.0 - too_far)), torrent);
	}
	vec3 foam = foam_color;
	float air = 0.0;
	if (rapids > 0.0) {
		// Some round the boulders too, and along the banks.
		float edges = (1.0 - smoothstep(0.03, 0.3, below)) * smoothstep(0.1, 0.7, joins.w + 0.25 * speed);
		float much = max(joins.w, 0.5 * edges);
		// In broad patches, in streaks down the river, in clots and in bubbles.
		float holes = 0.6 * along_torrent(at, 1.2, vec2(17.0, 6.0)) + 0.8 * along_torrent(at, 1.7, vec2(6.0, 1.5)) + 1.1 * (churn.x + churn.y - 1.0) + 0.9 * (lace.x + lace.y - 1.0);
		float froth = smoothstep(0.38, 0.7, much + holes * smoothstep(0.0, 0.25, much));
		white = max(white * (1.0 - rapids), 0.94 * froth * smoothstep(0.0, 0.3, rapids));
		foam = mix(foam, foam_color * clamp(0.8 + 0.55 * holes, 0.55, 1.1), rapids);
		// Seen along the water it has the darker colour of the water behind it.
		air = rapids * 0.6 * smoothstep(0.05, 0.9, joins.w) * smoothstep(0.02, 0.2, abs(dot(to_eye, normalize(world_normal))));
	}
	// With air in it one hardly sees through it: else each stone under it is a sheet of glass.
	float murk = max(1.0 - exp(-3.0 * below / mix(mix(clear_depth, dark_clear_depth, black), tarn_clear_depth, tarn)), rapids_murk * rapids);
	// As the sea counts it, where it becomes the sea.
	float sea = river < 1.0 ? sea_below(sea_depth(world_place.y - ground_at(world_place.xz), path, to_eye), path, to_eye) : below;
	float cold = sea_cold(world_place.xz);
	vec3 through = sea_through(sea, to_eye, cold);
	vec3 shallow = mix(mix(mix(shallow_color, river_shallow_color, joins.y), dark_shallow_color, black), tarn_shallow_color, tarn);
	vec3 deepest = mix(mix(mix(deep_color, river_deep_color, joins.y), dark_deep_color, black), tarn_deep_color, tarn);
	vec3 water = mix(sea_water(sea, cold) * mix(0.85, 1.15, gusts) * (1.0 - through), mix(shallow, deepest, murk), river);
	water = mix(water, aerated_color, air);
	ALBEDO = mix(water, foam, white);
	// The bed, as the sea shows its bottom.
	EMISSION = textureLod(screen_texture, SCREEN_UV, 0.0).rgb * through * (1.0 - river) * (1.0 - white);
	float fade = max(mouth_fade, mouth_fade_wide * (wide - 40.0));
	// The bed of a large river is lower than the sea far inland: then the sea lies in it, under the river.
	float over_sea = smoothstep(1.0, 0.0, world_place.y - deep - sea_level);
	ALPHA = max(mix(1.0, mix(mix(mix(clear_opacity, torrent_opacity, torrent), mix(0.75, 0.2, tarn), max(black, tarn)), mix(opacity, 1.0, over_sea), murk), river), white) * smoothstep(0.0, mix(edge, 0.03, rapids), below) * smoothstep(0.0, fade, to_sea * (1.0 + 1.5 * patches));
	ALPHA *= ragged_side * mix(1.0, mix(torrent_far_opacity, 1.0, white), torrent * too_far);
	// Where it becomes the water that it ends in: not along a straight line.
	float left = 1.0 - clamp(joins.x, 0.0, 1.0);
	ALPHA *= smoothstep(0.0, 1.0, left + 3.0 * (noise.x - 0.5) * left * (1.0 - left));
	// Its own edge, from where the ground no longer gives it one.
	float blur = max(fwidth(deep), 0.01);
	ALPHA *= mix(1.0, smoothstep(-blur, blur, deep), smoothstep(0.5 * far_from, far_from, length(VERTEX)));
	ROUGHNESS = mix(rough, 0.9, white);
	// Less of the sky in rapids: at each crest, which one sees along, it would be a pale rim as of glass.
	SPECULAR = mix(mix(mix(0.35, 0.5, river), 0.2, rapids), 0.1, white);
}
