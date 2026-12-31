class_name GrassMap
extends RefCounted
## Where the grass of the open world stands, how high it is, how damp its ground is, and where
## flowers grow (#283, #330; docs/design/world-building.md, "The grass"): the rules, worked out for
## each vertex of the ground, 2 m apart, in a square window that moves along with the camera.
## [GrassField] draws the grass from it, and [StrewnField] what lies on the ground; they need no other maps.
##
## The land decides: grass stands on the grounds whose "grass" in data/world/ground_mix.json says
## so, not on steep slopes and not in or right beside water. How damp a place is it does not work out: that, and
## where stones lie and loose soil gathered, is painted, by the causes that decide on the ground too
## (tools/worldgen/causes.py, #365). Where grass covers the ground it is short, and
## tall in patches: most where it is damp, in hollows and along water. On other grounds it stands in tufts,
## and there the map says only which ground is painted: the GPU works out each tuft. The same seed gives the same grass
## everywhere, in whatever order the window came there.
##
## The window is a torus: a place always has the same texel, so that moving on only
## changes the blocks that come into it.

## Vertices on a side of a block, which is worked out in one go, and blocks on a side of the window.
const BLOCK := 8
const BLOCKS := 24
const SIZE := BLOCK * BLOCKS
## Degrees: up to the first there is as much grass as on level ground, from the second on none.
const SLOPE := Vector2(26.0, 42.0)
## How many vertices round a block it looks at.
const ROUND := 1
## The place across the water where there is none near, as tools/worldgen/beds.py puts it in the blue of
## the colour map: 0 in the middle of a brook, and 1 at the edge of a river, a brook or a lake.
const NO_WATER := 6.0
## The same across a road, in the red, as tools/worldgen/paint.py puts it: 0 in its middle and 1 at its edge.
const NO_ROAD := GroundMix.NO_ROAD
## In [member gathers] the numbers up to this one are those of the forests, and of those after it the parts of the open land have the rest.
const OPEN_LAND := 95
## Metres beside a road within which the grass gets as thick as it is.
const BESIDE_ROAD := 1.4

## Four floats for each vertex: the height of the ground, how much it rises to the east and to the
## south in a metre, and how much of the grass is allowed there: not in water nor on steep slopes, and below 0 in a house.
var land := PackedFloat32Array()
## Four bytes for each: how much of the ground is covered with grass, as grassland is, how tall that
## is (0 short, 255 tall), how damp it is (0 driest, 255 soaked, and halfway where no cause says anything), and
## how many flowers there are.
var growth := PackedByteArray()
## Four bytes for each: the numbers of the two grounds that are painted there, how much there is of the
## second, and 1 where either has grass in tufts, or there may be some by the water.
var grounds := PackedByteArray()
## Four floats for each: the place across the water (NO_WATER), how much more turf the causes lay there than there is
## without them, as the ground's shader counts it, the place across a road (NO_ROAD), and metres from the middle of the road
## that is painted there to its edge, or 0. The first is right between vertices too: grass stands up to the edge
## of a brook that is narrower than they are apart.
var lies := PackedFloat32Array()
## Four bytes for each, for what lies on the ground ([StrewnField]): 255 where something may, which is not in nor by water nor at
## a hole; how many stones the ground has there, halfway where no cause says anything; 255 where the undergrowth of the woods may
## stand ([PlantField]), which is not in a settlement, at the mouth of a cave nor under a fallen trunk or a boulder; and the number of the part of a forest,
## or of the kind of glade in it ([method ForestParts.grows_by]), or [constant OPEN_LAND] and that of a part of the open land ([Meadows]), or 0.
var gathers := PackedByteArray()
## Four bytes for each, for the water plants ([WaterPlantField]), while there are [member shores]: how deep the water is there, in two (the lowest first): 0 where
## there is none, or that of the sea, and else 1 for nothing and one more for each quarter of a millimetre; how fast it runs, in cm/s; and the number of the kind of
## shore, or 0. On dry land that is 0 but in a marsh.
var waters := PackedByteArray()
## The level of the sea, or far below everything.
var sea_level := -1e6
## Metres from vertex to vertex.
var spacing := 2.0
## Where no undergrowth stands: outlines, and circles as (x, z, radius).
var kept_free: Array[PackedVector2Array] = []
var kept_free_round: Array[Vector3] = []
## And circles in those in which it does: round the water of a settlement (#443).
var kept_open: Array[Vector3] = []
## The parts of the forests (#424), or null.
var parts: ForestParts:
	set(value):
		parts = value
		_grazed = value.grazed() if value != null else PackedByteArray()
## The parts of the open land (#416), or null.
var meadows: Meadows:
	set(value):
		meadows = value
		_farmed.fill(0)
		var given := Meadows.read() if value != null else {}
		for number in range(1, value.count() + 1 if value != null else 0):
			_farmed[number] = int(value.is_field(number, given))
## The dead wood and the boulders there (#400), or null.
var fallen: FallenField
## The rocks outside the forests (#417), or null.
var rocks: RockField
## The mushrooms, the crystals and the ice (#419), or null.
var wonders: WonderField
## What stands on the fields (#496), or null.
var farm: FarmThings
## The houses (#493), or null.
var towns: Towns
## What kind of shore is where (#418), or null for no water plants: set before the first block is worked out.
var shores: Shores
## Which blocks are to be worked out still.
var waiting := 0

var _terrain: Terrain3D
var _water: WaterLevel
## A ground's number -> its share of grass, if that covers it, and 1 if it has tufts instead.
var _grass := PackedFloat32Array()
var _tufts := PackedByteArray()
var _by_water := PackedByteArray()
## What damp, loose soil and stones do to the turf of a ground.
var _turf := PackedVector3Array()
## Whether a ground lies only in the water (GroundMix, "bed").
var _beds := PackedByteArray()
## Metres above the sea from which on the tufts of a ground stand, and where there are all of them.
var _above := PackedVector2Array()
## Metres from the middle of a road to its edge, of each ground; 0 for what is none.
var _roads := PackedFloat32Array()
## 1 for each number of a part of a forest where the grass is short ([method ForestParts.grazed]).
var _grazed := PackedByteArray()
## Of each number of a part of the open land whether it lies in the fields of a town: there it may flower on the land of the town, too.
var _farmed := PackedByteArray()
var _patches := FastNoiseLite.new()
var _regions := FastNoiseLite.new()
var _flowers := FastNoiseLite.new()
## The block in the window's middle, and for each place in the window the block that is worked
## out there, or NOWHERE.
var _middle := NOWHERE
var _blocks: Array[Vector2i] = []
## The block that is being worked out, and how far that is.
var _begun: _Begun
## The way out from the middle, block by block.
var _outward: Array[Vector2i] = []

## Metres of water that [member waters] tells apart.
const DEEPEST := 16.0

const NOWHERE := Vector2i(1 << 30, 1 << 30)

## Metres from the wall of a house where the grass begins, and what else grows: what stands nearer would come through it. And how much more of it there is a metre farther. Between the vertices both change
## evenly, so in the house they go on below nothing: that way they end at the wall, and not at the vertices round it.
const OFF_WALLS := Vector2(0.18, 0.45)
const BY_WALLS := 0.8


## [param water] may be null where there is none.
func _init(terrain: Terrain3D, water: WaterLevel, random_seed := 1, mix := GroundMix.read()) -> void:
	_farmed.resize(Meadows.MAX_PARTS)
	_terrain = terrain
	_water = water
	if water != null and is_finite(water.sea_level):
		sea_level = water.sea_level
	spacing = terrain.vertex_spacing
	for id: String in GroundMix.grounds(mix):
		var amount: float = mix.painted[id].get("grass", 0.0)
		var covers := GroundMix.is_sward(mix.painted[id])
		_grass.append(amount if covers else 0.0)
		_tufts.append(int(amount > 0.0 and not covers))
		_by_water.append(int(covers and not mix.painted[id].get("by_water", "").is_empty()))
		_beds.append(int(mix.painted[id].get("bed", 0.0) > 0.0))
		var above: Array = mix.get("tufts", {}).get(mix.painted[id].get("tufts", ""), {}).get("above", GroundMix.TUFTS.above)
		_above.append(Vector2(above[0], above[1]))
	_grass.resize(GroundMix.MAX_PAINTED)
	_tufts.resize(GroundMix.MAX_PAINTED)
	_by_water.resize(GroundMix.MAX_PAINTED)
	_turf = GroundMix.turf_by_causes(mix)
	_beds.resize(GroundMix.MAX_PAINTED)
	_above.resize(GroundMix.MAX_PAINTED)
	_roads = GroundMix.roads(mix)
	for noise: Array in [[_patches, 21.0, 3], [_regions, 140.0, 2], [_flowers, 26.0, 3]]:
		noise[0].seed = random_seed * 3 + noise[2]
		noise[0].noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise[0].frequency = 1.0 / noise[1]
		noise[0].fractal_octaves = noise[2]
	land.resize(SIZE * SIZE * 4)
	growth.resize(SIZE * SIZE * 4)
	grounds.resize(SIZE * SIZE * 4)
	lies.resize(SIZE * SIZE * 4)
	gathers.resize(SIZE * SIZE * 4)
	waters.resize(SIZE * SIZE * 4)
	for i in SIZE * SIZE:
		lies[4 * i] = NO_WATER
		lies[4 * i + 2] = NO_ROAD
	_blocks.resize(BLOCKS * BLOCKS)
	_blocks.fill(NOWHERE)
	for z in range(-BLOCKS / 2, BLOCKS / 2):
		for x in range(-BLOCKS / 2, BLOCKS / 2):
			_outward.append(Vector2i(x, z))
	_outward.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var far_a := (Vector2(a) + Vector2.ONE * 0.5).length_squared()
		var far_b := (Vector2(b) + Vector2.ONE * 0.5).length_squared()
		return far_a < far_b if far_a != far_b else (a.y < b.y if a.y != b.y else a.x < b.x))


func get_water() -> WaterLevel:
	return _water


## Metres on a side of a block.
func block_size() -> float:
	return BLOCK * spacing


## How far from the middle of the window the map holds, whichever way.
func reach() -> float:
	return (BLOCKS / 2 - 1) * block_size()


## Moves the window to round [param place]. What comes into it has no grass until
## [method work] has been there. Returns whether anything changed.
func move_to(place: Vector3) -> bool:
	var middle := Vector2i((Vector2(place.x, place.z) / block_size()).round())
	if middle == _middle:
		return false
	_middle = middle
	if _begun != null:
		# It may be out of the window now.
		_clear(_begun.block)
		_begun = null
	waiting = 0
	for offset in _outward:
		var block := middle + offset
		var at := _index(block)
		if _blocks[at] == block:
			continue
		waiting += 1
		if _blocks[at] != NOWHERE:
			_blocks[at] = NOWHERE
			_clear(block)
	return true


## Works out the nearest blocks that are waiting, for about [param milliseconds], or all of them. A
## block that is not done then goes on the next time. Returns whether anything changed.
func work(milliseconds := INF) -> bool:
	if waiting == 0:
		return false
	var until := Time.get_ticks_usec() + milliseconds * 1000.0
	var changed := false
	for offset in _outward:
		var block := _middle + offset
		var at := _index(block)
		if _blocks[at] == block:
			continue
		if _begun == null or _begun.block != block:
			_begun = _begin(block)
		while not _go_on(_begun):
			if Time.get_ticks_usec() > until:
				return changed
		_begun = null
		_blocks[at] = block
		waiting -= 1
		changed = true
		if waiting == 0 or Time.get_ticks_usec() > until:
			break
	return changed


## The number in [member land] and [member growth] at which the vertex (x, z), counted in vertices
## from the middle of the world, begins.
static func texel(vertex: Vector2i) -> int:
	return (posmod(vertex.y, SIZE) * SIZE + posmod(vertex.x, SIZE)) * 4


static func _index(block: Vector2i) -> int:
	return posmod(block.y, BLOCKS) * BLOCKS + posmod(block.x, BLOCKS)


func _clear(block: Vector2i) -> void:
	for z in BLOCK:
		var at := texel(block * BLOCK + Vector2i(0, z))
		for x in BLOCK:
			land[at + 4 * x + 3] = 0.0
			gathers[at + 4 * x] = 0
			waters.encode_u32(at + 4 * x, 0)


## A block that is being worked out: a row of its water at a time, and then a row of its grass, for by a
## river it takes longer than there is in a frame.
class _Begun:
	var block: Vector2i
	## Of the block and round it, with side vertices on a side: the first, its height, and whether it is
	## under water: empty where there is none at all.
	var from: Vector2i
	var side: int
	var heights := PackedFloat32Array()
	var wet := PackedByteArray()
	## What goes into [member GrassMap.waters] at each, and whether a marsh is here.
	var waters := PackedInt32Array()
	var marsh := false
	## Whether the ground has a hole here (Caves): there and right beside it nothing grows.
	var open := false
	## What of [member GrassMap.kept_free] and [member GrassMap.kept_free_round] reaches in here.
	var outlines: Array[PackedVector2Array] = []
	var circles: Array[Vector3] = []
	var open_circles: Array[Vector3] = []
	## And what of [member GrassMap.fallen], [member GrassMap.rocks], [member GrassMap.farm] and [member GrassMap.wonders] lies there, as [method FallenField.lying_in] has it.
	var lying: Array[PackedVector2Array] = []
	## And where people walk round their beds, as [method WonderField.trodden_in] has it: there is no grass either (#450).
	var trodden: Array[PackedVector2Array] = []
	## The houses that stand here.
	var houses: Array[TownHouse] = []
	## The rows that are done.
	var wet_rows := 0
	var rows := 0


func _begin(block: Vector2i) -> _Begun:
	var begun := _Begun.new()
	begun.block = block
	begun.side = BLOCK + 2 * ROUND
	begun.from = block * BLOCK - Vector2i.ONE * ROUND
	begun.heights.resize(begun.side * begun.side)
	var lowest := INF
	var place := Vector3.ZERO
	for z in begun.side:
		place.z = (begun.from.y + z) * spacing
		for x in begun.side:
			place.x = (begun.from.x + x) * spacing
			# At a vertex, which is what this gives; not between them (GroundHeight).
			var height := _terrain.data.get_height(place)
			begun.heights[z * begun.side + x] = height
			if is_finite(height):
				lowest = minf(lowest, height)
	var caves := Caves.of(_terrain)
	if caves != null:
		for hole in caves.get_holes():
			var there := Vector2i(roundi(hole.x / spacing), roundi(hole.z / spacing)) - begun.from
			if Rect2i(0, 0, begun.side, begun.side).has_point(there):
				begun.heights[there.y * begun.side + there.x] = NAN
				begun.open = true
	var area := Rect2(Vector2(block * BLOCK) * spacing, Vector2.ONE * BLOCK * spacing)
	for outline in kept_free:
		var round_ := Rect2(outline[0], Vector2.ZERO)
		for corner in outline:
			round_ = round_.expand(corner)
		if round_.intersects(area, true):
			begun.outlines.append(outline)
	for circle in kept_free_round:
		if area.grow(circle.z).has_point(Vector2(circle.x, circle.y)):
			begun.circles.append(circle)
	for circle in kept_open:
		if area.grow(circle.z).has_point(Vector2(circle.x, circle.y)):
			begun.open_circles.append(circle)
	if fallen != null:
		begun.lying = fallen.lying_in(area)
	if rocks != null:
		begun.lying.append_array(rocks.lying_in(area))
	if farm != null:
		begun.lying.append_array(farm.lying_in(area))
	if wonders != null:
		begun.lying.append_array(wonders.lying_in(area))
		begun.trodden = wonders.trodden_in(area)
	if towns != null:
		begun.houses = towns.near(area)
	if lowest == INF:
		_clear(block)
		begun.rows = BLOCK
	elif _water != null and _water.may_be_in(Rect2(Vector2(begun.from) * spacing, Vector2.ONE * (begun.side - 1) * spacing), lowest):
		begun.wet.resize(begun.side * begun.side)
		begun.waters.resize(begun.side * begun.side)
	begun.marsh = shores != null and shores.may_be_on_land(area)
	return begun


## Does the next row. Returns whether that was the last.
func _go_on(begun: _Begun) -> bool:
	if begun.rows < BLOCK and not begun.wet.is_empty() and begun.wet_rows < begun.side:
		_look_for_water(begun, begun.wet_rows)
		begun.wet_rows += 1
		return false
	if begun.rows < BLOCK:
		_grow(begun, begun.rows)
		begun.rows += 1
	return begun.rows >= BLOCK


func _look_for_water(begun: _Begun, z: int) -> void:
	for x in begun.side:
		var height := begun.heights[z * begun.side + x]
		var place := Vector3((begun.from.x + x) * spacing, height, (begun.from.y + z) * spacing)
		var found := _water.at(place) if is_finite(height) else null
		begun.wet[z * begun.side + x] = int(found != null)
		if found != null and shores != null and found.kind != WaterLevel.SEA:
			var runs := Shores.speed_of(found, sea_level)
			begun.waters[z * begun.side + x] = 1 + roundi(minf(found.level - height, DEEPEST) * 4000.0) if found.level > height else 0
			begun.waters[z * begun.side + x] |= clampi(roundi(100.0 * runs), 0, 255) << 16 | shores.number_at(place.x, place.z, found) << 24


func _grow(begun: _Begun, z: int) -> void:
	var data := _terrain.data
	var block := begun.block
	var side := begun.side
	var heights := begun.heights
	var wet := begun.wet
	var place := Vector3.ZERO
	for x in BLOCK:
		var vertex := block * BLOCK + Vector2i(x, z)
		var at := texel(vertex)
		var here := (z + ROUND) * side + x + ROUND
		var height := heights[here]
		land[at + 3] = 0.0
		growth.encode_u32(at, 0)
		grounds.encode_u32(at, 0)
		gathers.encode_u32(at, 0)
		waters.encode_u32(at, begun.waters[here] if not begun.waters.is_empty() else 0)
		if not is_finite(height):
			continue
		land[at] = height
		var east := (_or(heights[here + 1], height) - _or(heights[here - 1], height)) / (2.0 * spacing)
		var south := (_or(heights[here + side], height) - _or(heights[here - side], height)) / (2.0 * spacing)
		land[at + 1] = east
		land[at + 2] = south
		place.x = vertex.x * spacing
		place.z = vertex.y * spacing
		# As tools/worldgen/paint.py writes it, and the ground's shader reads it.
		var control := data.get_control(place)
		var base := control >> 27 & 31
		var upper := control >> 22 & 31
		var blend := (control >> 14 & 255) / 255.0 if base != upper else 0.0
		var damp := data.get_roughness(place)
		var causes := Vector3(2.0 * damp - 1.0, _signed(control >> 9) / 15.0, _signed(control >> 4) / 15.0)
		var road := maxf(_roads[base], _roads[upper])
		if road > 0.0:
			# So it is by a road: grass grows on the ground beside it, up to its edge.
			base = upper if _roads[base] > 0.0 else base
			upper = base
			blend = 0.0
		elif _beds[base] != _beds[upper]:
			# The bed ends at the water's edge, and what lies beside it begins there.
			base = upper if _beds[base] == 1 else base
			upper = base
			blend = 0.0
		var colour := data.get_color(place)
		var to_edge := 2.0 * NO_WATER * (colour.b - 0.5)
		lies[at] = to_edge
		lies[at + 1] = causes.dot(_turf[base].lerp(_turf[upper], blend))
		var grown := lerpf(_grass[base], _grass[upper], blend)
		var in_tufts := _tufts[base] == 1 or _tufts[upper] == 1 and blend > 0.0
		growth[at] = roundi(255.0 * grown)
		grounds[at] = base
		grounds[at + 1] = upper
		grounds[at + 2] = roundi(255.0 * blend)
		var by_water := absf(to_edge) < 0.98 * NO_WATER
		grounds[at + 3] = int(in_tufts or by_water and (_by_water[base] == 1 or _by_water[upper] == 1))
		var slope := rad_to_deg(atan(sqrt(east * east + south * south)))
		var allowed := 1.0 - smoothstep(SLOPE.x, SLOPE.y, slope)
		# Where the map does not say how far the water is (by the sea), one vertex from it still none: between
		# vertices this is a slope, which must not reach into it.
		if not by_water and _is_by_water(wet, side, here) or begun.open and _is_by_hole(heights, side, here):
			allowed = 0.0
		else:
			gathers[at] = 255
		gathers[at + 1] = roundi(127.5 + 127.5 * causes.z)
		if begun.marsh and waters.decode_u32(at) == 0:
			waters[at + 3] = shores.number_on_land(place.x, place.z, height, sea_level)
		var here_ := Vector2(place.x, place.z)
		var is_on := func(piece: PackedVector2Array) -> bool:
			return here_.distance_to(Geometry2D.get_closest_point_to_segment(here_, piece[0], piece[1])) < piece[2].x
		var in_circle := func(circle: Vector3) -> bool: return here_.distance_to(Vector2(circle.x, circle.y)) < circle.z
		var number := meadows.number_at(place.x, place.z) if meadows != null else 0
		gathers[at + 2] = 0 if _farmed[number] == 0 and (begun.outlines.any(func(outline: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(here_, outline)) \
				or begun.circles.any(in_circle)) and not begun.open_circles.any(in_circle) \
				or begun.lying.any(is_on) or begun.trodden.any(is_on) else 255
		if begun.trodden.any(is_on):
			allowed = 0.0
		var from_walls := INF
		for house in begun.houses:
			from_walls = minf(from_walls, house.away_from(place.x, place.z))
		var grazed := false
		if parts != null:
			gathers[at + 3] = parts.grows_by(place.x, place.z)
			grazed = _grazed[gathers[at + 3]] == 1
		if meadows != null and gathers[at + 3] == 0:
			gathers[at + 3] = OPEN_LAND + number if number > 0 else 0
		var above: Vector2 = _above[base if blend < 0.5 else upper]
		if above.y > above.x:
			allowed *= smoothstep(above.x, above.y, height - sea_level)
		var across := 2.0 * NO_ROAD * (colour.r - 0.5)
		lies[at + 2] = across
		lies[at + 3] = road
		var from_road := absf(across) * road if road > 0.0 else INF
		if road > 0.0:
			allowed *= smoothstep(0.85 * road, road + BESIDE_ROAD, from_road)
		if is_finite(from_walls):
			allowed = minf(allowed, BY_WALLS * (from_walls - OFF_WALLS.x))
			# Of these the shaders take none below 0.55.
			var room := roundi(255.0 * clampf(0.55 + 0.6 * (from_walls - OFF_WALLS.y), 0.0, 1.0))
			gathers[at] = mini(gathers[at], room)
			gathers[at + 2] = mini(gathers[at + 2], room)
		land[at + 3] = allowed
		growth[at + 2] = roundi(255.0 * damp)
		if grown <= 0.0 or allowed <= 0.0:
			continue
		var patch := _patches.get_noise_2d(place.x, place.z)
		var region := _regions.get_noise_2d(place.x, place.z)
		var tall := smoothstep(0.4, 0.62, 0.8 * patch + 0.45 * region + (0.3 if causes.x > 0.0 else 0.9) * causes.x + 0.08)
		# Beside a road it is trodden short, and on the common of a settlement it is grazed.
		growth[at + 1] = 0 if grazed else roundi(255.0 * tall * (smoothstep(road, road + 3.0, from_road) if road > 0.0 else 1.0))
		var flowers := smoothstep(0.12, 0.5, _flowers.get_noise_2d(place.x, place.z) + 0.3 * region)
		growth[at + 3] = roundi(255.0 * flowers)


## A number of five bits with a sign.
static func _signed(bits: int) -> int:
	return (bits & 31) - 32 * (bits >> 4 & 1)


## Whether one of the vertices round this one is under water, or it is itself.
static func _is_by_water(wet: PackedByteArray, side: int, here: int) -> bool:
	if wet.is_empty():
		return false
	for row: int in [here - side, here, here + side]:
		if wet[row - 1] == 1 or wet[row] == 1 or wet[row + 1] == 1:
			return true
	return false


## Whether one of the vertices round this one is a hole.
static func _is_by_hole(heights: PackedFloat32Array, side: int, here: int) -> bool:
	for row: int in [here - side, here, here + side]:
		if is_nan(heights[row - 1]) or is_nan(heights[row]) or is_nan(heights[row + 1]):
			return true
	return false


static func _or(height: float, otherwise: float) -> float:
	return height if is_finite(height) else otherwise
