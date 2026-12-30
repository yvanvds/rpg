// How a bed bush moves (#465; docs/design/trees-and-foliage.md, "The resting places"), for its leaves (bed_leaf.gdshader) and what lies under and in them (bed_moss.gdshader): it breathes, slowly; its rim
// leans in over who is in it; and it gives way where somebody pushes through. scripts/world/bed_bush.gd says how much.
//
// COLOR of a corner: how much sky it sees, how much it is of the soft lining, how far it moves with the rim (0 on the ground, 1 on top), and how much it is of the low place where one steps in.

// How far it has closed round somebody, 0 to 1; and the feet that push through it, in the world, with in w how much.
instance uniform float closes : hint_range(0.0, 1.0), instance_index(0) = 0.0;
instance uniform vec4 feet : instance_index(1) = vec4(0.0);

vec3 bed_place(vec3 at, vec4 about, mat4 model) {
	float moves = about.b;
	vec2 out_ = at.xz / max(length(at.xz), 0.05);
	float own = dot(model[3].xz, vec2(0.37, 0.61));
	// In, and longer out; deeper with somebody in it.
	float turn = TIME * 1.25 + own;
	float breath = sin(turn + 0.45 * sin(turn));
	float deep = mix(0.03, 0.045, closes);
	at.xz += out_ * breath * deep * moves;
	at.y += breath * 0.75 * deep * moves;
	at.xz -= out_ * closes * 0.3 * moves * moves;
	at.y += closes * (0.07 * moves + 0.26 * about.a * moves);
	if (feet.w > 0.0) {
		vec2 off = (model * vec4(at, 1.0)).xz - feet.xz;
		float far = length(off);
		float near = feet.w * (1.0 - smoothstep(0.2, 0.95, far)) * moves;
		vec2 aside = off / max(far, 0.08) * 0.42 * near;
		at += (inverse(model) * vec4(aside.x, -0.34 * near, aside.y, 0.0)).xyz;
	}
	return at;
}

// What is right before the lens is not there: so nobody sees only leaves, however they look round in it.
bool bed_is_gone(float away, vec2 on_screen) {
	float dots = fract(52.9829189 * fract(dot(floor(on_screen), vec2(0.06711056, 0.00583715))));
	return smoothstep(0.45, 1.5, away) <= dots;
}
