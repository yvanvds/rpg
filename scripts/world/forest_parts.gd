class_name ForestParts
extends RefCounted
## The parts of the forests (#424; docs/design/world-building.md, "The parts of a forest"): pieces of some hundreds of metres with a
## character of their own, such as the beech halls of the Elderwood. This knows which part is where; tools/worldgen/build_trees.py laid
## them out, by data/world/forests.json, and has placed the trees by them. [TreeField] has it, as [member TreeField.parts].
##
## A part has a number, from 1 on, for all forests together, and 0 is no part.

const PATH := "res://data/world/forests.json"

## Of each number, from 1 on, the id of its forest and its own.
var _names: Array[PackedStringArray] = []
## Of each map: x and z of its first place, metres from place to place, and how many there are on a side; and where it begins.
var _maps: Array[PackedFloat64Array] = []
var _first := PackedInt32Array()
var _numbers := PackedByteArray()


## Those that the file trees.json with these [param facts] tells of, whose maps are [param numbers]; null when they are not whole.
static func of(facts: Dictionary, numbers: PackedByteArray) -> ForestParts:
	var parts := ForestParts.new()
	for part: Dictionary in facts.get("parts", []):
		parts._names.append(PackedStringArray([part.forest, part.id]))
	var size := 0
	for map: Dictionary in facts.get("part_maps", []):
		parts._maps.append(PackedFloat64Array([map.x, map.z, map.cell, map.count]))
		parts._first.append(size)
		size += int(map.count) * int(map.count)
	parts._numbers = numbers
	return parts if numbers.size() == size else null


## How many there are.
func count() -> int:
	return _names.size()


## The number of the part at a place, or 0.
func number_at(x: float, z: float) -> int:
	for i in _maps.size():
		var map := _maps[i]
		var column := roundi((x - map[0]) / map[2])
		var row := roundi((z - map[1]) / map[2])
		if column >= 0 and row >= 0 and column < map[3] and row < map[3]:
			var number := _numbers[_first[i] + row * int(map[3]) + column]
			if number != 0:
				return number
	return 0


## The id of the part at [param place], such as "beech_halls", or "" where there is none.
func at(place: Vector3) -> String:
	return id_of(number_at(place.x, place.z))


func id_of(number: int) -> String:
	return _names[number - 1][1] if number > 0 else ""


## The id of the forest that the part of that number is in, or "".
func forest_of(number: int) -> String:
	return _names[number - 1][0] if number > 0 else ""


## What [constant PATH] says of the part of that number; nothing if it has no such part any more.
func settings_of(number: int, given := read()) -> Dictionary:
	return given.get("forests", {}).get(forest_of(number), {}).get("parts", {}).get(id_of(number), {})


static func read(path := PATH) -> Dictionary:
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return found if found is Dictionary else {}
