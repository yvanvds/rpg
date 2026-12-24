// What drifts in the water before an eye that is under it (#296): specks, which give the empty
// water depth. Each instance of the MultiMesh is one. They have no place of their own: the box
// round the camera is full of them, and one that leaves it on one side comes back on the other.
// scripts/world/underwater_view.gd sets the uniforms.
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, depth_draw_never, cull_disabled, skip_vertex_transform;

// Metres along a side of the box.
uniform float box : hint_range(1.0, 40.0) = 9.0;
// The size of the smallest, in metres; the largest are three times that.
uniform float size : hint_range(0.0, 0.05) = 0.006;
uniform float opacity : hint_range(0.0, 1.0) = 0.8;

uniform vec3 colour = vec3(0.5);
// The y of the surface at the camera, and where the current has taken them.
uniform float surface = 0.0;
uniform vec3 drift = vec3(0.0);

varying float shown;

vec3 lot(float of) {
	vec3 p = fract(vec3(of) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

void vertex() {
	vec3 mine = lot(float(INSTANCE_ID) + 1.0);
	vec3 more = lot(float(INSTANCE_ID) + 501.0);
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 at = mine * box + drift * mix(0.8, 1.2, more.x);
	at += 0.25 * sin(TIME * mix(vec3(0.15), vec3(0.5), more) + 6.3 * mine.yzx);
	at = eye + (fract((at - eye) / box) - 0.5) * box;
	vec3 seen = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	float far = length(seen);
	shown = smoothstep(0.6, 2.0, far) * smoothstep(0.5, 0.3, far / box) * step(at.y, surface - 0.05) * mix(0.3, 1.0, more.z);
	VERTEX = seen + vec3(VERTEX.xy * size * mix(1.0, 3.0, more.y * more.y) * 2.0, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	ALBEDO = colour;
	ALPHA = opacity * shown * smoothstep(1.0, 0.2, length(UV * 2.0 - 1.0));
}
