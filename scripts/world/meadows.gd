class_name Meadows
extends RefCounted
## The parts of the open land (#416; docs/design/world-building.md, "The meadows"): pieces of some hundreds of metres with flowers and bushes of their own,
## such as the poppy fields of the Goldmead. This knows which part is where; tools/worldgen/build_meadows.py laid them out, by [constant PATH], and has placed
## the bushes by them. [MeadowField] grows the flowers by them, and [GrassField] the small ones in the grass.
##
## A part has a number, from 1 on, for all regions together, and 0 is no part: a forest, the desert or the water.

const PATH := "res://data/world/meadows.json"
## How many numbers there can be, with 0.
const MAX_PARTS := 160
## The colours of the small flowers in the grass, in the order that scenes/world/grass.gdshader has them.
const SMALL: Array[String] = ["white", "yellow", "pink", "blue", "red", "violet"]
## The small flowers where there is no part.
const SMALL_ELSEWHERE := {"much": 1.0, "white": 0.4, "yellow": 0.28, "pink": 0.18, "blue": 0.14}

## The ground that they were laid out on.
var ground := ""

## Of each number, from 1 on, the id of its region and its own.
var _names: Array[PackedStringArray] = []
## x and z of the first place, metres from place to place, and how many there are on a side.
var _from := Vector2.ZERO
var _cell := 4.0
var _side := 0
var _numbers := PackedByteArray()


## Those that are built in the folder [param world], or null if there are none.
static func open(world: String) -> Meadows:
	var folder := world.path_join("meadows")
	var facts: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("meadows.json"))) \
			if FileAccess.file_exists(folder.path_join("meadows.json")) else null
	return of(facts, FileAccess.get_file_as_bytes(folder.path_join("parts.bin"))) if facts is Dictionary else null


## Those that the file meadows.json with these [param facts] tells of, whose map is [param numbers]; null when they are not whole.
static func of(facts: Dictionary, numbers: PackedByteArray) -> Meadows:
	var found := Meadows.new()
	found.ground = facts.get("ground", "")
	for part: Dictionary in facts.get("parts", []):
		found._names.append(PackedStringArray([part.region, part.id]))
	var map: Dictionary = facts.get("map", {})
	found._from = Vector2(map.get("x", 0.0), map.get("z", 0.0))
	found._cell = map.get("cell", 4.0)
	found._side = int(map.get("count", 0))
	found._numbers = numbers
	return found if found._side > 0 and numbers.size() == found._side * found._side and found._names.size() < MAX_PARTS else null


## How many parts there are.
func count() -> int:
	return _names.size()


## The number of the part at a place, or 0.
func number_at(x: float, z: float) -> int:
	var column := roundi((x - _from.x) / _cell)
	var row := roundi((z - _from.y) / _cell)
	return _numbers[row * _side + column] if column >= 0 and row >= 0 and column < _side and row < _side else 0


## The id of the part at [param place], such as "poppy_field", or "" where there is none.
func at(place: Vector3) -> String:
	return id_of(number_at(place.x, place.z))


## The id of the region of that part, such as "goldmead", or "".
func region_at(place: Vector3) -> String:
	return region_of(number_at(place.x, place.z))


func id_of(number: int) -> String:
	return _names[number - 1][1] if number > 0 else ""


func region_of(number: int) -> String:
	return _names[number - 1][0] if number > 0 else ""


## Whether the part of that number lies where someone chose it to, and so has a sharp edge, and may lie in a settlement.
func is_by_hand(number: int, given := read()) -> bool:
	return not settings_of(number, given).get("at", []).is_empty() or is_field(number, given)


## Whether it lies in the fields round a town ([Farmland]): also on the land of that town.
func is_field(number: int, given := read()) -> bool:
	return given.get("regions", {}).get(region_of(number), {}).get("fields", false)


## What [constant PATH] says of the part of that number, with what grows in all parts of its region; nothing if it has no such one any more.
func settings_of(number: int, given := read()) -> Dictionary:
	var region: Dictionary = given.get("regions", {}).get(region_of(number), {})
	var part: Dictionary = region.get("parts", {}).get(id_of(number), {})
	if part.is_empty():
		return {}
	var flowers: Dictionary = region.get("everywhere", {}).duplicate()
	flowers.merge(part.get("flowers", {}), true)
	return part.merged({"flowers": flowers, "small": part.get("small", region.get("small", {}))}, true)


## The small flowers of the grass, of each number of a part, for the shader: how many times as many as elsewhere there are, and up to where each colour goes of
## a number between 0 and 1; and how high the grass is, against elsewhere, and whether it has a sharp edge ([method is_by_hand]).
func small(given := read()) -> PackedVector4Array:
	var found := small_elsewhere()
	for number in range(1, count() + 1):
		var part := settings_of(number, given)
		var some := _small_of(part.small if not part.is_empty() else SMALL_ELSEWHERE)
		found[2 * number] = some[0]
		found[2 * number + 1] = some[1]
		found[2 * number + 1].z = part.get("grass", 1.0)
		found[2 * number + 1].w = 2.0 if is_field(number, given) else float(is_by_hand(number, given))
	return found


## The same where there are no parts at all.
static func small_elsewhere() -> PackedVector4Array:
	var found := PackedVector4Array()
	var some := _small_of(SMALL_ELSEWHERE)
	for number in MAX_PARTS:
		found.append_array(some)
	return found


static func _small_of(some: Dictionary) -> PackedVector4Array:
	var all := 0.0
	for colour in SMALL:
		all += some.get(colour, 0.0)
	var upto := PackedFloat32Array()
	var so_far := 0.0
	for colour in SMALL:
		so_far += some.get(colour, 0.0) / maxf(all, 1e-6)
		upto.append(so_far)
	return PackedVector4Array([Vector4(some.get("much", 1.0) if all > 0.0 else 0.0, upto[0], upto[1], upto[2]), Vector4(upto[3], upto[4], 1.0, 0.0)])


static func read(path := PATH) -> Dictionary:
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return found if found is Dictionary else {}
