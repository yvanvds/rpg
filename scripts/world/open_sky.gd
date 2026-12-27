class_name OpenSky
extends RefCounted
## What rain and snow come down on round the player (#387): at each place the highest thing that is solid, or the water. So nothing
## falls under a roof, in a cave or below the water's surface.
##
## It is a grid of [constant SIDE] places to a side that goes along with the player, looked up with rays from above: some in every step,
## the nearest first. [member picture] has it for the shaders of what falls ([FallingWeather]): the place x, z is at the pixel x, z,
## counted round.

## Places to a side, one to a metre.
const SIDE := 64
## Metres above the ground, or above who is there, from which it looks down, and how far below them.
const FROM := 60.0
const DOWN := 60.0
## Lower than anything.
const NOTHING := -10000.0
## How many places it looks at in a step.
const RAYS := 120

## In red the height, and in green 1 where that is water.
var picture: ImageTexture
var terrain: Terrain3D
var water: WaterLevel
## Whoever is no roof.
var exclude: Array[RID] = []

var _image := Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RGF)
## For each pixel, which place it has.
var _has: Array[Vector2i] = []
var _order: Array[Vector2i] = []
var _next := 0
var _middle := Vector2i.MAX


func _init() -> void:
	_image.fill(Color(NOTHING, 0.0, 0.0))
	picture = ImageTexture.create_from_image(_image)
	_has.resize(SIDE * SIDE)
	_has.fill(Vector2i.MAX)
	for z in range(-SIDE / 2, SIDE / 2):
		for x in range(-SIDE / 2, SIDE / 2):
			_order.append(Vector2i(x, z))
	_order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.length_squared() < b.length_squared())


## Looks at what is missing round [param at], at most [param rays] places.
func look(space: PhysicsDirectSpaceState3D, at: Vector3, rays := RAYS) -> void:
	var middle := Vector2i(floori(at.x), floori(at.z))
	if middle != _middle:
		_middle = middle
		_next = 0
	var found := 0
	# Looking whether a place is known costs time too.
	var until := mini(_next + 12 * rays, _order.size())
	while _next < until and found < rays:
		var place := middle + _order[_next]
		_next += 1
		var pixel := Vector2i(posmod(place.x, SIDE), posmod(place.y, SIDE))
		var number := pixel.y * SIDE + pixel.x
		if _has[number] == place:
			continue
		_has[number] = place
		_image.set_pixelv(pixel, _look_at(space, Vector3(place.x + 0.5, at.y, place.y + 0.5)))
		found += 1
	if found > 0:
		picture.update(_image)


## Forgets all, for what is solid there has changed.
func forget() -> void:
	_has.fill(Vector2i.MAX)
	_middle = Vector2i.MAX


## The height of what it falls on at [param place], or [constant NOTHING] where it hasn't looked.
func top_at(place: Vector3) -> float:
	var there := Vector2i(floori(place.x), floori(place.z))
	var pixel := Vector2i(posmod(there.x, SIDE), posmod(there.y, SIDE))
	return _image.get_pixelv(pixel).r if _has[pixel.y * SIDE + pixel.x] == there else NOTHING


func _look_at(space: PhysicsDirectSpaceState3D, at: Vector3) -> Color:
	var ground := GroundHeight.at(terrain, at, NOTHING) if is_instance_valid(terrain) else NOTHING
	var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, maxf(ground, at.y) + FROM, at.z), Vector3(at.x, at.y - DOWN, at.z), 0xffffffff, exclude)
	var hit := space.intersect_ray(ray)
	var top := maxf(ground, hit.position.y) if not hit.is_empty() else ground
	var there := water.at(at) if is_instance_valid(water) else null
	return Color(there.level, 1.0, 0.0) if there != null and there.level > top else Color(top, 0.0, 0.0)
