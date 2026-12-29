// The drops of the dewlight (#455; docs/design/trees-and-foliage.md, "The trees that aren't of this earth"). By day they are drops: a small, clear glint, that flashes when one moves past and
// the sun is in them. After dark each glows, softly, with a little shine round it, so that one sees the tree by its points of light. All four corners of its mesh lie in one place, and this moves
// them apart, towards the camera, never so near to each other that a drop is less than a pixel.
//
// tools/render_tree_pictures.gd puts them in the pictures from afar, and tree_far.gdshader has them glow there.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://scenes/shaders/canopy.gdshaderinc"
global uniform float twilight;
global uniform float wind_bends;
uniform vec4 glow_color : source_color = vec4(0.62, 0.86, 1.0, 1.0);
uniform float glow_strength : hint_range(0.0, 10.0) = 1.6;
// How much light a drop has by day, and when it flashes.
uniform float glint : hint_range(0.0, 4.0) = 0.1;
uniform float flash : hint_range(0.0, 8.0) = 2.6;
// How many times farther than the drop its shine goes at night.
uniform float shine : hint_range(1.0, 12.0) = 5.0;

varying flat vec3 light;
varying flat float core;

void vertex() {
	vec3 middle = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// With the twig that it hangs from, about.
	float phase = dot(middle, vec3(2.0, 1.4, 2.6));
	middle.x += 0.05 * wind_bends * (sin(TIME + phase) + 0.4 * sin(2.3 * TIME + 1.5 * phase));
	vec3 to_eye = CAMERA_POSITION_WORLD - middle;
	float away = length(to_eye);
	float night = 1.0 - smoothstep(0.05, 0.75, twilight);
	// By day one sees the drop itself, after dark its light, which looks larger.
	float size = 0.5 * UV2.x * length(MODEL_MATRIX[1].xyz) * mix(0.75, 0.85, night);
	float pixel = 2.0 * away / (VIEWPORT_SIZE.y * PROJECTION_MATRIX[1][1]);
	float grown = max(1.1 * pixel / size, 1.0);
	size *= grown;
	core = 1.0 / mix(1.6, shine, night);
	float seen = sin(dot(to_eye / away, vec3(37.0, 23.0, 41.0)) + UV2.y * 80.0 + 0.6 * TIME);
	vec3 by_day = vec3(0.95, 0.98, 1.0) * (glint + flash * smoothstep(0.86, 1.0, seen)) * mix(0.35, 1.0, canopy_open(middle)) * twilight;
	vec3 by_night = glow_color.rgb * glow_strength * (0.8 + 0.2 * sin(0.7 * TIME + UV2.y * 40.0)) * night;
	light = (by_day + by_night) / pow(grown, 1.4);
	middle += (INV_VIEW_MATRIX[0].xyz * (UV.x * 2.0 - 1.0) + INV_VIEW_MATRIX[1].xyz * (1.0 - UV.y * 2.0)) * size / core;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(middle, 1.0);
}

void fragment() {
	vec2 at = (UV * 2.0 - 1.0) / core;
	// A drop: round below, with a tip above; lightest at its lower edge, where the sky is in it.
	float far = length(vec2(at.x * (1.0 + 0.5 * clamp(-at.y, 0.0, 1.0)), at.y));
	float drop = 1.0 - smoothstep(0.75, 1.0, far);
	float round_it = pow(clamp(1.0 - far * core, 0.0, 1.0), 3.0) * 0.2 * (1.0 - twilight);
	ALBEDO = light * (drop * (0.55 + 0.45 * smoothstep(-0.2, 0.7, at.y)) + round_it);
}
