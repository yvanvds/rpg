// The shine round what glows at night (#419; WonderField): so one sees it from some way off, when what glows itself is hardly a pixel. All four
// corners of its mesh lie in one place, and this moves them apart, towards the camera.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

global uniform float twilight;
uniform vec4 colour : source_color = vec4(1.0, 0.5, 0.2, 1.0);
uniform float strength = 0.25;
// Metres from its middle to where it ends, for one of size 1; and the least of that against how far away it is.
uniform float reach = 1.6;
uniform float least = 0.012;

varying float shows;

void vertex() {
	vec3 middle = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD - middle;
	float away = length(to_eye);
	float wide = max(reach * length(MODEL_MATRIX[0].xyz), least * away);
	// Before what glows, or half of it would be in there.
	middle += to_eye / max(away, 0.01) * min(0.35 * wide, 0.5 * away);
	// It reaches less far down, or one would see the ground cut it off.
	middle += (INV_VIEW_MATRIX[0].xyz * (UV.x * 2.0 - 1.0) + INV_VIEW_MATRIX[1].xyz * (1.0 - UV.y * 2.0) * (UV.y > 0.5 ? 0.45 : 1.0)) * wide;
	// Not while one stands in it; and less where the mist takes it.
	shows = (1.0 - twilight) * smoothstep(1.5, 9.0, away) * exp(-away / 420.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(middle, 1.0);
	if (shows <= 0.001) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	}
}

void fragment() {
	float far = length(UV * 2.0 - 1.0);
	float shine = pow(clamp(1.0 - far, 0.0, 1.0), 2.4);
	ALBEDO = colour.rgb * strength * shine * shows;
}
