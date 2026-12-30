class_name GroundHeight
extends RefCounted
## How high the ground of a Terrain3D is. It has collision only round the player
## (128 m), so whatever stands or walks farther away is put on this height instead
## (docs/design/world-building.md, "The ground in the game").
##
## It is Terrain3DData.get_surface_height(), within 6 cm of what a ray would hit. Do
## not use get_height(): that is the height of the nearest vertex, up to 0.8 m off.
##
## Under the ground there may be a cave ([Caves], #383), and [method at] is then the hill over it. What can be in one
## asks [method floor_under] and [method is_under]. Both also know the rooms of the houses ([Towns], #493), which can lie over each other, and the first has the floor of a bridge ([RootBridges], #464) for who
## is on it.

## Metres that something may be under the ground and still be on it.
const SUNK := 0.5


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


## The height of what is under who is at [param place]: the floor of the cave or the room that they are in or of the bridge that they are on, and else the ground,
## as [method at] has it.
static func floor_under(terrain: Terrain3D, place: Vector3, otherwise := NAN) -> float:
	var height := _floor_inside(terrain, place)
	if is_finite(height):
		return height
	height = at(terrain, place, otherwise)
	var bridges := RootBridges.of(terrain)
	var over := bridges.floor_at(place) if bridges != null else NAN
	# At its ends it goes into the ground.
	return maxf(height, over) if is_finite(over) else height


## Whether [param place] is in a cave, with or without the ground over it, or in a room of a house.
static func is_under(terrain: Terrain3D, place: Vector3) -> bool:
	return is_finite(_floor_inside(terrain, place))


static func _floor_inside(terrain: Terrain3D, place: Vector3) -> float:
	var towns := Towns.of(terrain)
	var height := towns.floor_at(place) if towns != null else NAN
	return height if is_finite(height) else _cave_floor(terrain, place)


static func _cave_floor(terrain: Terrain3D, place: Vector3) -> float:
	var caves := Caves.of(terrain)
	if caves == null or place.y > at(terrain, place, INF) - SUNK:
		return NAN
	return caves.floor_at(place)
