class_name ShoreMap
extends RefCounted
## Where the water plants stand that are far away (#418; docs/design/world-building.md, "The water plants"): the height of the ground, the depth
## of the water, how fast it runs and the kind of shore ([Shores]), for a place every 4 m in a wide square window that moves along with
## the camera. Nearer by [member GrassMap.waters] has the same for each vertex. So one sees the reeds on the other side of a lake.
##
## The window is a torus, as that of [GrassMap] is, and is worked out in blocks, the nearest first; most have no water and cost nothing.

## Metres from place to place.
const SPACING := 4.0
const BLOCK := 8
const BLOCKS := 32
const SIZE := BLOCK * BLOCKS
## What is here where there is nothing.
const NONE := Vector4(0, -100, 0, 0)
## Metres from the edge of a settlement and of what else is kept free within which no whole stand is, for it is as wide as this; and how far from the
## middle of a road, in halves of its width.
const BESIDE := 2.5
const BESIDE_ROAD := 2.2
const NOWHERE := Vector2i(1 << 30, 1 << 30)

## Four floats for each place, that of its middle.
var places := PackedFloat32Array()
## How many blocks are to be worked out still.
var waiting := 0

## Where none stands: those of the GrassMap.
var _outlines: Array[PackedVector2Array] = []
var _circles: Array[Vector3] = []
var _open: Array[Vector3] = []
## Half the width of a road, for each ground.
var _roads := PackedFloat32Array()
var _terrain: Terrain3D
var _water: WaterLevel
var _shores: Shores
var _middle := NOWHERE
var _blocks: Array[Vector2i] = []
var _outward: Array[Vector2i] = []
## Where in [member _outward] the next that waits may be.
var _next := 0


## None stands in [param outlines] and in [param circles], but for what of those is in [param open], as in [member GrassMap.kept_free],
## [member GrassMap.kept_free_round] and [member GrassMap.kept_open].
func _init(terrain: Terrain3D, water: WaterLevel, shores: Shores, outlines: Array[PackedVector2Array] = [], circles: Array[Vector3] = [], open: Array[Vector3] = []) -> void:
	_terrain = terrain
	_outlines = outlines
	_circles = circles
	_open = open
	_roads = GroundMix.roads()
	_water = water
	_shores = shores
	places.resize(SIZE * SIZE * 4)
	for i in SIZE * SIZE:
		places[4 * i + 1] = NONE.y
	_blocks.resize(BLOCKS * BLOCKS)
	_blocks.fill(NOWHERE)
	for z in range(-BLOCKS / 2, BLOCKS / 2):
		for x in range(-BLOCKS / 2, BLOCKS / 2):
			_outward.append(Vector2i(x, z))
	_outward.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (Vector2(a) + Vector2.ONE * 0.5).length_squared() < (Vector2(b) + Vector2.ONE * 0.5).length_squared())


## How far from the middle of the window the map holds, whichever way.
static func reach() -> float:
	return (BLOCKS / 2 - 1) * BLOCK * SPACING


## Moves the window to round [param place]. Returns whether anything changed.
func move_to(place: Vector3) -> bool:
	var middle := Vector2i((Vector2(place.x, place.z) / (BLOCK * SPACING)).round())
	if middle == _middle:
		return false
	_middle = middle
	_next = 0
	waiting = 0
	for offset in _outward:
		var block := middle + offset
		var at := _index(block)
		if _blocks[at] == block:
			continue
		waiting += 1
		if _blocks[at] != NOWHERE:
			_blocks[at] = NOWHERE
			_fill(block, false)
	return true


## Works out the nearest blocks that are waiting, for about [param milliseconds]. Returns whether anything changed.
func work(milliseconds := INF) -> bool:
	if waiting == 0:
		return false
	var until := Time.get_ticks_usec() + milliseconds * 1000.0
	var changed := false
	while _next < _outward.size() and waiting > 0:
		var block := _middle + _outward[_next]
		var at := _index(block)
		_next += 1
		if _blocks[at] == block:
			continue
		changed = _fill(block, true) or changed
		_blocks[at] = block
		waiting -= 1
		if Time.get_ticks_usec() > until:
			break
	return changed


static func _index(block: Vector2i) -> int:
	return posmod(block.y, BLOCKS) * BLOCKS + posmod(block.x, BLOCKS)


## Returns whether anything grows there. Without [param look] it only empties the block.
func _fill(block: Vector2i, look: bool) -> bool:
	var wide := BLOCK * SPACING
	var area := Rect2(Vector2(block) * wide, Vector2.ONE * wide)
	var on_land := look and _shores.may_be_on_land(area)
	var by_water := look and _water != null and _water.may_be_in(area, INF)
	var some := false
	for z in BLOCK:
		for x in BLOCK:
			var cell := block * BLOCK + Vector2i(x, z)
			var at := (posmod(cell.y, SIZE) * SIZE + posmod(cell.x, SIZE)) * 4
			var found := NONE
			if by_water or on_land:
				var place := Vector3((cell.x + 0.5) * SPACING, 0.0, (cell.y + 0.5) * SPACING)
				var water := _water.at(place) if by_water else null
				if water != null:
					found = Vector4(water.ground, water.level - water.ground, Shores.speed_of(water, _water.sea_level), _shores.number_at(place.x, place.z, water))
				elif on_land:
					var ground := GroundHeight.at(_terrain, place)
					if is_finite(ground):
						found = Vector4(ground, NONE.y, 0.0, _shores.number_on_land(place.x, place.z, ground, _water.sea_level if _water != null else NAN))
				if found.w > 0.0 and not _is_free(place):
					found.w = 0.0
				some = some or found.w > 0.0
			places[at] = found.x
			places[at + 1] = found.y
			places[at + 2] = found.z
			places[at + 3] = found.w
	return some


func _is_free(place: Vector3) -> bool:
	if GroundMix.across_road(_terrain, place, _roads) < BESIDE_ROAD:
		return false
	# None through the planks and the houses of a town in a lake (#500).
	var towns := Towns.of(_terrain) if _terrain != null else null
	if towns != null and towns.grass_at(place.x, place.z) < 0.5:
		return false
	var at := Vector2(place.x, place.z)
	if _open.any(func(circle: Vector3) -> bool: return at.distance_to(Vector2(circle.x, circle.y)) < circle.z):
		return true
	return not _outlines.any(func(outline: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(at, outline)) \
			and not _circles.any(func(circle: Vector3) -> bool: return at.distance_to(Vector2(circle.x, circle.y)) < circle.z + BESIDE)
