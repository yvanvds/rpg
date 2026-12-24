// The water between the eye and something see-through, while the camera is under water (#296).
// scenes/world/underwater.gdshader colours the opaque picture, before anything see-through is
// drawn: whatever that is has to do this itself. scripts/world/underwater_view.gd sets the two;
// above water they are nothing, and it changes nothing.
//
//     vec3 through = in_water(VERTEX);
//     ALBEDO *= through;
//     EMISSION = water_light * (1.0 - through);

// What a metre of the water takes of the light, and the light that much water has itself.
global uniform vec3 water_takes;
global uniform vec3 water_light;

// The part of the light of [seen], a place as the eye sees it, that comes through the water.
vec3 in_water(vec3 seen) {
	return exp(-water_takes * length(seen));
}
