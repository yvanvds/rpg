class_name GroundHeight
extends RefCounted
## How high the ground of a Terrain3D is. It has collision only round the player
## (128 m), so whatever stands or walks farther away is put on this height instead
## (docs/design/world-building.md, "The ground in the game").
##
## It is Terrain3DData.get_surface_height(), within 6 cm of what a ray would hit. Do
## not use get_height(): that is the height of the nearest vertex, up to 0.8 m off.


## The height of the ground of [param terrain] at the x and z of [param place], or
## [param otherwise] where there is none: in a hole, and outside the regions.
static func at(terrain: Terrain3D, place: Vector3, otherwise := NAN) -> float:
	var height := terrain.data.get_surface_height(place)
	return height if is_finite(height) else otherwise


## Whether there is ground at the x and z of [param place].
static func exists(terrain: Terrain3D, place: Vector3) -> bool:
	return is_finite(at(terrain, place))


## [param place] on the ground, or as it is where there is none.
static func on_ground(terrain: Terrain3D, place: Vector3) -> Vector3:
	return Vector3(place.x, at(terrain, place, place.y), place.z)
