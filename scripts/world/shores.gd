class_name Shores
extends RefCounted
## What kind of shore the slow waters of the world have where (#418; docs/design/world-building.md, "The water plants"): here a wall of
## reed, there bulrushes in clumps, open water, or a bay with lilies. Each stretch of some tens of metres has one kind, by chance, and
## each water its own shares of them, so that no shore is like another. All of that is data: [constant PATH]. [GrassMap]
## and [ShoreMap] ask it for each place, and [WaterPlantField] draws what grows there.
##
## A kind has a number, from 1 on in the order of the file; 0 is nowhere, and where nothing grows.

const PATH := "res://data/world/water_plants.json"
## Each of "waters", with what it is when the file does not say.
const WATER := {"in": [], "width": [0.0, 100000.0], "on_land": false, "small_lakes": [], "shores": {}}
## Metres that the water of a small lake can be off its level where it is that lake.
const LEVEL_OFF := 0.05
## Metres round a lake of the layout within which the lake counts as it: its shore is no straight line.
const ROUND_LAKE := 250.0
## A river that is nearer to the sea than this has the sea in it.
const FROM_SEA := 60.0
## The speed of the water in the waves of the sea, in m/s: the most that [member GrassMap.waters] can say.
const SURF := 2.55

## Of each of "waters" its outlines (each a box round it and the outline), or none for everywhere, and those that are lakes.
var _in: Array[Array] = []
var _widths: Array[Vector2] = []
var _on_land: Array[bool] = []
## Which of them are for small lakes only (#443), by the kinds of those; and those lakes: of each its box, its level and its kind.
var _of_small: Array[Array] = []
var _small: Array[Dictionary] = []
## Of each the numbers of its kinds, and up to where each has the chance, 0 to 1.
var _kinds: Array[PackedInt32Array] = []
var _up_to: Array[PackedFloat32Array] = []
var _stretches := FastNoiseLite.new()


## [param features] are those of the layout, and [param small_lakes] what the built water knows of its small lakes: the "kind", the "level" and the "box" (x, z, wide, long) of each.
func _init(given := read(), features := read_features(), random_seed := 1, small_lakes: Array = []) -> void:
	for lake: Dictionary in small_lakes:
		_small.append({"box": Rect2(lake.box[0], lake.box[1], lake.box[2], lake.box[3]), "level": float(lake.level), "kind": String(lake.kind)})
	_stretches.seed = random_seed * 5 + 4
	_stretches.noise_type = FastNoiseLite.TYPE_CELLULAR
	_stretches.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	_stretches.frequency = 1.0 / given.get("length", 100.0)
	_stretches.fractal_type = FastNoiseLite.FRACTAL_NONE
	# No straight borders between them.
	_stretches.domain_warp_enabled = true
	_stretches.domain_warp_amplitude = 0.3 * given.get("length", 100.0)
	_stretches.domain_warp_frequency = 1.4 / given.get("length", 100.0)
	_stretches.domain_warp_fractal_type = FastNoiseLite.DOMAIN_WARP_FRACTAL_NONE
	var ids: Array = given.get("shores", {}).keys()
	for water: Dictionary in given.get("waters", []):
		water = WATER.merged(water, true)
		_in.append(water.in.map(func(id: String) -> Dictionary: return _area_of(features.get(id, {}))))
		_widths.append(Vector2(water.width[0], water.width[1]))
		_on_land.append(water.on_land)
		_of_small.append(water.small_lakes)
		var numbers := PackedInt32Array()
		var up_to := PackedFloat32Array()
		var all := 0.0
		for kind: String in water.shores:
			all += water.shores[kind]
			numbers.append(ids.find(kind) + 1)
			up_to.append(all)
		for i in up_to.size():
			up_to[i] /= all
		_kinds.append(numbers)
		_up_to.append(up_to)


static func read(path := PATH) -> Dictionary:
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return found if found is Dictionary else {}


## The features of the layout by their id.
static func read_features(path := "res://data/world/layout.json") -> Dictionary:
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var features := {}
	for feature: Dictionary in found.get("features", []) if found is Dictionary else []:
		features[feature.id] = feature
	return features


static func _area_of(feature: Dictionary) -> Dictionary:
	var outline := PackedVector2Array()
	if feature.has("outline"):
		outline = PackedVector2Array(feature.outline.map(func(at: Array) -> Vector2: return Vector2(at[0], at[1])))
	elif feature.has("center"):
		for i in 16:
			outline.append(Vector2(feature.center[0], feature.center[1]) + Vector2.from_angle(TAU * i / 16.0) * float(feature.radius))
	elif feature.has("line") and feature.has("width"):
		var line := PackedVector2Array(feature.line.map(func(at: Array) -> Vector2: return Vector2(at[0], at[1])))
		var round_ := Geometry2D.offset_polyline(line, feature.width / 2.0)
		outline = round_[0] if not round_.is_empty() else outline
	var box := Rect2()
	if not outline.is_empty():
		box = Rect2(outline[0], Vector2.ZERO)
		for corner in outline:
			box = box.expand(corner)
	var is_lake: bool = feature.get("type", "") == "lake"
	return {"box": box.grow(ROUND_LAKE) if is_lake else box, "outline": outline, "lake": is_lake}


## What is wrong with [param given], a line for each; empty when it is all right.
static func problems(given: Dictionary, features := read_features()) -> PackedStringArray:
	var found := PackedStringArray()
	var waters: Array = given.get("waters", [])
	for i in waters.size():
		var rest: Dictionary = waters[i].duplicate()
		rest.erase("in")  # As many as one likes.
		rest.erase("small_lakes")
		GroundMix._check(rest, WATER, "water %d" % i, found)
		for id: String in waters[i].get("in", []):
			if _area_of(features.get(id, {})).outline.is_empty():
				found.append("water %d is in %s, which is no area of the layout" % [i, id])
		for kind: String in waters[i].get("shores", {}):
			if not given.get("shores", {}).has(kind):
				found.append("water %d has no known kind of shore: %s" % [i, kind])
	return found


## The number of the kind of shore at a place with that [param water], or 0 where nothing grows: never by the sea.
func number_at(x: float, z: float, water: WaterLevel.Water) -> int:
	if water.kind == WaterLevel.SEA or water.to_sea < FROM_SEA:
		return 0
	var is_lake := water.kind == WaterLevel.LAKE
	var small := _small_lake_at(Vector2(x, z), water.level) if is_lake else ""
	for i in _in.size():
		if not small.is_empty() and not _of_small[i].is_empty():
			if small in _of_small[i]:
				return _pick(i, x, z)
			continue
		if _of_small[i].is_empty() and (is_lake or water.width >= _widths[i].x and water.width < _widths[i].y) and _is_in(i, Vector2(x, z), is_lake):
			return _pick(i, x, z)
	return 0


## How fast it runs there, in m/s. Where the waves of the sea come in it is as if it ran fast, for nothing of this stands or floats in those.
static func speed_of(water: WaterLevel.Water, sea_level: float) -> float:
	return SURF if water.level - sea_level < WaterLevel.SWELL_REACH else water.current.length()


## The number of the kind of shore on dry land, whose [param ground] is so high: 0 but in a marsh. The outline of a marsh can reach out into the sea, where
## there is none, nor on the beach where its waves come.
func number_on_land(x: float, z: float, ground: float, sea_level: float) -> int:
	if ground < sea_level + WaterLevel.SWELL_REACH:
		return 0
	for i in _in.size():
		if _on_land[i] and _of_small[i].is_empty() and _is_in(i, Vector2(x, z), false):
			return _pick(i, x, z)
	return 0


## Whether there may be any on the dry land in [param area].
func may_be_on_land(area: Rect2) -> bool:
	for i in _in.size():
		if _on_land[i] and _in[i].any(func(place: Dictionary) -> bool: return place.box.intersects(area, true)):
			return true
	return false


## The kind of the small lake at a place whose water has that [param level], or "".
func _small_lake_at(at: Vector2, level: float) -> String:
	for lake in _small:
		if absf(lake.level - level) < LEVEL_OFF and lake.box.has_point(at):
			return lake.kind
	return ""


func _is_in(water: int, at: Vector2, is_lake: bool) -> bool:
	if _in[water].is_empty():
		return true
	for area: Dictionary in _in[water]:
		if area.box.has_point(at) and (is_lake if area.lake else Geometry2D.is_point_in_polygon(at, area.outline)):
			return true
	return false


func _pick(water: int, x: float, z: float) -> int:
	var chance := 0.5 + 0.5 * _stretches.get_noise_2d(x, z)
	var up_to := _up_to[water]
	for i in up_to.size():
		if chance <= up_to[i]:
			return _kinds[water][i]
	return _kinds[water][-1] if not up_to.is_empty() else 0
