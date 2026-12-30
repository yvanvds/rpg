// The shine round the knot of a lamp tree (#458), near by and from afar: one sheet for each on the continent (scripts/world/lamp_glow.gd), which turns to the camera. It never becomes smaller than
// a few pixels, so that a row of them is a row of small lights a kilometre off. The tree below it goes over from its meshes into a picture; this stays the same, so no light changes on the way.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://scenes/world/lamp_light.gdshaderinc"
global uniform float twilight;
uniform vec4 glow_color : source_color = vec4(1.0, 0.7, 0.34, 1.0);
uniform float strength : hint_range(0.0, 8.0) = 0.5;
// Metres from its middle to its rim, and the least pixels.
uniform float wide = 0.9;
uniform float least = 3.6;
// Metres over which the air takes half of it, and where it is gone.
uniform float half_gone = 700.0;
uniform vec2 ends = vec2(1500.0, 2200.0);
// Metres that it is drawn nearer than it is, so that the knot and the arms do not cut it.
uniform float nearer = 0.45;
// 1 for the lamp tree that shines by day (#466).
uniform float by_day : hint_range(0.0, 1.0) = 0.0;

varying flat float light;
varying flat float sharp;

void vertex() {
	vec3 middle = MODEL_MATRIX[3].xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD - middle;
	float away = length(to_eye);
	float pixel = 2.0 * away / (VIEWPORT_SIZE.y * PROJECTION_MATRIX[1][1]);
	float size = max(wide * MODEL_MATRIX[1].y, least * pixel);
	float now = lamp_lit(middle.xz, twilight);
	light = strength * mix(now, 1.0 - now, by_day) * exp2(-away / half_gone) * (1.0 - smoothstep(ends.x, ends.y, away)) * smoothstep(0.4, 2.5, away);
	// Far away the light of the knot itself is less than a pixel, and this has it too.
	float is_far = smoothstep(40.0, 260.0, away);
	light *= mix(1.0, 5.0, is_far);
	sharp = mix(24.0, 7.0, is_far);
	middle += (INV_VIEW_MATRIX[0].xyz * (UV.x * 2.0 - 1.0) + INV_VIEW_MATRIX[1].xyz * (1.0 - UV.y * 2.0)) * size;
	// The ground far off is drawn coarser than it is, and may not cover it.
	middle += to_eye / away * min(nearer + 0.004 * away, 0.5 * away);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(middle, 1.0);
	if (light <= 0.0005) {
		POSITION = vec4(0.0, 0.0, -2.0, 1.0);
	}
}

void fragment() {
	float far = length(UV * 2.0 - 1.0);
	float shine = clamp(1.0 - far, 0.0, 1.0);
	ALBEDO = glow_color.rgb * (light * (shine * shine * shine * 0.8 + 1.6 * exp(-sharp * far * far) * smoothstep(1.0, 0.7, far)));
}
