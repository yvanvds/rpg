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
## [param otherwise] where there is none: in a hole, and outside the regions. Over a cellar and beside it ([CellarGround]) it is as if that wasn't there.
static func at(terrain: Terrain3D, place: Vector3, otherwise := NAN) -> float:
	var height := terrain.data.get_surface_height(place)
	if is_nan(height):
		height = _over_cellar(terrain, place)
	return height if is_finite(height) else otherwise


## Which way the ground of [param terrain] faces at [param place]: NAN where [method at] is.
static func normal_at(terrain: Terrain3D, place: Vector3) -> Vector3:
	var normal := terrain.data.get_normal(place)
	if normal.is_finite():
		return normal
	var step := terrain.vertex_spacing / 2.0
	normal = Vector3(at(terrain, place + Vector3.LEFT * step) - at(terrain, place + Vector3.RIGHT * step), 2.0 * step,
			at(terrain, place + Vector3.FORWARD * step) - at(terrain, place + Vector3.BACK * step))
	return normal.normalized() if normal.is_finite() else normal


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


## The height of the ground where that is only open for a cellar, NAN where it is open for a cave or there is none.
static func _over_cellar(terrain: Terrain3D, place: Vector3) -> float:
	var on := Vector2(place.x, place.z) / terrain.vertex_spacing
	var corner := on.floor()
	var part := on - corner
	var heights := PackedFloat32Array()
	for i in 4:
		var vertex := (corner + Vector2(i % 2, i / 2)) * terrain.vertex_spacing
		var there := Vector3(vertex.x, 0.0, vertex.y)
		if terrain.data.get_control_hole(there) and terrain.data.get_control(there) & CellarGround.MENDED == 0:
			return NAN
		heights.append(terrain.data.get_height(there))
	return lerpf(lerpf(heights[0], heights[1], part.x), lerpf(heights[2], heights[3], part.x), part.y)


static func _cave_floor(terrain: Terrain3D, place: Vector3) -> float:
	var caves := Caves.of(terrain)
	if caves == null or place.y > at(terrain, place, INF) - SUNK:
		return NAN
	return caves.floor_at(place)
