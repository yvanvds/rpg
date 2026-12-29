class_name ForestParts
extends RefCounted
## The parts of the forests (#424; docs/design/world-building.md, "The parts of a forest"): pieces of some hundreds of metres with a
## character of their own, such as the beech halls of the Elderwood. This knows which part is where; tools/worldgen/build_trees.py laid
## them out, by data/world/forests.json, and has placed the trees by them. [TreeField] has it, as [member TreeField.parts].
##
## A part has a number, from 1 on, for all forests together, and 0 is no part. It knows the glades in them too (#423; "The glades"): each lies in a part, and
## what grows in it goes by its kind, whose number goes on after those of the parts.

const PATH := "res://data/world/forests.json"
## In the maps of the glades: here, at the edge of a forest that thins out (#440), grows what grows in the open land, and not what does in its part.
const OPEN := 255

## All glades: of each its "forest", its "kind", the "x" and "z" of its middle, and its "size": metres from there to its edge, about.
var glades: Array[Dictionary] = []

## Of each number, from 1 on, the id of its forest and its own; first the parts, and then the kinds of glades.
var _names: Array[PackedStringArray] = []
var _parts := 0
## Of each map: x and z of its first place, metres from place to place, and how many there are on a side; and where it begins.
var _maps: Array[PackedFloat64Array] = []
var _first := PackedInt32Array()
var _numbers := PackedByteArray()
## The same maps of the glades, and of where the land is open at the edge of a forest ([constant OPEN]); empty when there are none.
var _glades := PackedByteArray()


## Those that the file trees.json with these [param facts] tells of, whose maps are [param numbers], and those of the glades [param in_glades];
## null when they are not whole.
static func of(facts: Dictionary, numbers: PackedByteArray, in_glades := PackedByteArray()) -> ForestParts:
	var parts := ForestParts.new()
	for part: Dictionary in facts.get("parts", []):
		parts._names.append(PackedStringArray([part.forest, part.id]))
	parts._parts = parts._names.size()
	for kind: Dictionary in facts.get("glade_kinds", []):
		parts._names.append(PackedStringArray([kind.forest, kind.id]))
	parts.glades.assign(facts.get("glades", []))
	var size := 0
	for map: Dictionary in facts.get("part_maps", []):
		parts._maps.append(PackedFloat64Array([map.x, map.z, map.cell, map.count]))
		parts._first.append(size)
		size += int(map.count) * int(map.count)
	parts._numbers = numbers
	parts._glades = in_glades
	return parts if numbers.size() == size and in_glades.size() == (size if facts.has("glade_kinds") else 0) else null


## How many there are.
func count() -> int:
	return _parts


## How many numbers there are: those of the parts, and then those of the kinds of glades.
func count_all() -> int:
	return _names.size()


## The number of the part at a place, or 0.
func number_at(x: float, z: float) -> int:
	return _on(_numbers, x, z)


## The number by which plants grow at a place: that of the kind of glade there, or of the part, or 0, as where the forest ends.
func grows_by(x: float, z: float) -> int:
	var glade := _on(_glades, x, z) if not _glades.is_empty() else 0
	return 0 if glade == OPEN else glade if glade != 0 else number_at(x, z)


func _on(numbers: PackedByteArray, x: float, z: float) -> int:
	for i in _maps.size():
		var map := _maps[i]
		var column := roundi((x - map[0]) / map[2])
		var row := roundi((z - map[1]) / map[2])
		if column >= 0 and row >= 0 and column < map[3] and row < map[3]:
			var number := numbers[_first[i] + row * int(map[3]) + column]
			if number != 0:
				return number
	return 0


## The id of the part at [param place], such as "beech_halls", or "" where there is none.
func at(place: Vector3) -> String:
	return id_of(number_at(place.x, place.z))


## The kind of the glade at [param place], such as "meadow", or "" where there is none.
func glade_at(place: Vector3) -> String:
	var glade := _on(_glades, place.x, place.z) if not _glades.is_empty() else 0
	return id_of(glade) if glade != OPEN else ""


func id_of(number: int) -> String:
	return _names[number - 1][1] if number > 0 else ""


## The id of the forest that the part or the kind of glade of that number is in, or "".
func forest_of(number: int) -> String:
	return _names[number - 1][0] if number > 0 else ""


## What [constant PATH] says of the part, or the kind of glade, of that number; nothing if it has no such one any more.
func settings_of(number: int, given := read()) -> Dictionary:
	var forest: Dictionary = given.get("forests", {}).get(forest_of(number), {})
	return (forest.get("parts", {}) if number <= _parts else forest.get("glades", {}).get("kinds", {})).get(id_of(number), {})


## Whether a place lies in a part that is made for a settlement (#442): on its common, or in the wood that its people work.
func is_made(x: float, z: float, given := read()) -> bool:
	return settings_of(number_at(x, z), given).get("made", false)


## 1 for each number, from 0 on, of a part where people keep the grass short.
func grazed(given := read()) -> PackedByteArray:
	var found := PackedByteArray([0])
	for number in range(1, count_all() + 1):
		found.append(int(settings_of(number, given).get("grazed", false)))
	return found


static func read(path := PATH) -> Dictionary:
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return found if found is Dictionary else {}
