// The colour of a leaf of a tree that has one from its forest's palette (#406; docs/design/trees-and-foliage.md, "Leaf
// colours"), for the leaf cards (painterly_foliage.gdshader) and the pictures of trees far away (tree_far.gdshader).

// How much of the texture's light and dark a coloured leaf keeps.
uniform float leaf_contrast : hint_range(0.0, 1.5) = 0.9;
// How far round the colour circle, in degrees, the least ripe and the ripest leaves are, and how much darker the ripest.
uniform float unripe_turn : hint_range(0.0, 90.0) = 20.0;
uniform float ripe_turn : hint_range(0.0, 90.0) = 30.0;
uniform float ripe_darker : hint_range(0.0, 1.0) = 0.36;

// A colour, turned round the grey axis: from red to yellow, green and blue.
vec3 around(vec3 color, float angle) {
	const vec3 grey = vec3(0.57735);
	return color * cos(angle) + cross(grey, color) * sin(angle) + grey * dot(grey, color) * (1.0 - cos(angle));
}

// The colour of a leaf of a tree of the colour [own], where it is so light, 1 as its texture is on average, and so
// ripe, from -1 to 1.
vec3 leaf_colour(vec3 own, float light, float ripe) {
	// Plum, blue and violet turn half as far: else such a tree has leaves of colours that don't go together.
	float turn = (ripe > 0.0 ? ripe_turn : unripe_turn) * (own.b < own.g ? 1.0 : 0.5);
	vec3 turned = max(around(own, -ripe * radians(turn)), vec3(0.0));
	if (own.b < own.g) {
		// Yellow, orange and copper stay as warm as they are, and go no further than red.
		turned.b = min(turned.b, own.b);
		turned.g = max(turned.g, own.b);
	}
	return min(turned * (1.0 - ripe_darker * ripe) * pow(light, leaf_contrast), vec3(0.95));
}
