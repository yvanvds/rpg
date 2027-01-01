class_name Farmland
extends RefCounted
## The fields round the towns, as tools/worldgen/build_fields.py laid them out by [constant PATH] (#496; docs/design/world-building.md, "The farmland"): which field has what, where one goes
## through them, and what stands there. [CropField] draws what grows on them, and [FarmThings] what was put there. Their ground and their hedges are in the world as all other are:
## build_regions.py and build_meadows.py take them along.

const PATH := "res://data/world/farmland.json"
## Metres that stand for 1 in the heights of [member afar], as tools/worldgen/build_fields.py has it, and ground.gdshader.
const HIGHEST := 2.0

## The settings, as in [constant PATH].
var data := {}
## The ground that they were laid out on.
var ground := ""
## Of each town that has fields what is in its file, with these besides: "fields_map" and "ground_map", an [Image] each, and "cell_of_ground", metres from place to place of the last. The number of
## a field in the first is its place in "fields", counted from 1.
var farms: Array[Dictionary] = []
## What the crops of all of them make of the land where it takes their place, far away (#503): "x" and "z" where the map begins, "cell" metres from place to place, "count" of them along it and "highest"
## metres; and two images, each with how much of a place they take up in all that it says: "tones" with the light of their colour and that share, and "heights" with how high they stand, against
## "highest", and how far they bend. Empty for none.
var afar := {}


static func read() -> Dictionary:
	return _json(PATH)


static func _json(path: String) -> Dictionary:
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return found if found is Dictionary else {}


## The fields that are built in the folder [param world], or null if there are none.
static func open(world: String, given := read()) -> Farmland:
	var folder := world.path_join("fields")
	var facts := _json(folder.path_join("fields.json"))
	if facts.is_empty():
		return null
	var farmland := Farmland.new()
	farmland.data = given
	farmland.ground = facts.ground
	for id: String in facts.towns:
		var farm := _json(folder.path_join(id + ".json"))
		var fields := FileAccess.get_file_as_bytes(folder.path_join(id + "_crops.bin"))
		var heights := FileAccess.get_file_as_bytes(folder.path_join(id + "_ground.bin"))
		var side := roundi(sqrt(heights.size() / 4.0))
		if farm.is_empty() or fields.size() != 2 * int(farm.map.count) ** 2 or side < 2 or heights.size() != 4 * side * side:
			push_error("%s: the fields of %s are not whole; run tools/worldgen/build_fields.py" % [folder, id])
			return null
		farm.fields_map = Image.create_from_data(int(farm.map.count), int(farm.map.count), false, Image.FORMAT_RG8, fields)
		farm.ground_map = Image.create_from_data(side, side, false, Image.FORMAT_RF, heights)
		farm.cell_of_ground = float(farm.ground.cell)
		farmland.farms.append(farm)
	if facts.get("afar") is Dictionary:
		var about: Dictionary = facts.afar
		var places := int(about.count) ** 2
		var bytes := FileAccess.get_file_as_bytes(folder.path_join("afar.bin"))
		if bytes.size() != 6 * places or about.highest != HIGHEST:
			push_error("%s: afar.bin is not whole; run tools/worldgen/build_fields.py" % folder)
			return null
		about.tones = Image.create_from_data(int(about.count), int(about.count), false, Image.FORMAT_RGBA8, bytes.slice(0, 4 * places))
		about.heights = Image.create_from_data(int(about.count), int(about.count), false, Image.FORMAT_RG8, bytes.slice(4 * places))
		farmland.afar = about
	return farmland


## The ids of what is sown in rows, of those in the settings [param given].
static func crops(given: Dictionary) -> Array:
	return given.grows.keys().filter(func(id: String) -> bool: return given.grows[id].ground == "ploughed")


## The numbers in [member farms] of those whose map is within [param reach] metres of [param place].
func near(place: Vector3, reach: float) -> Array[int]:
	var found: Array[int] = []
	for i in farms.size():
		if Rect2(farms[i].map.x, farms[i].map.z, farms[i].map.cell * farms[i].map.count, farms[i].map.cell * farms[i].map.count).grow(reach).has_point(Vector2(place.x, place.z)):
			found.append(i)
	return found


## What is sown at [param x], [param z], or "": not on the footpaths and the bare rim of a field.
func crop_at(x: float, z: float) -> String:
	for farm in farms:
		var at := Vector2i(roundi((x - farm.map.x) / farm.map.cell), roundi((z - farm.map.z) / farm.map.cell))
		if at.x < 0 or at.y < 0 or at.x >= farm.map.count or at.y >= farm.map.count:
			continue
		var here: Color = farm.fields_map.get_pixelv(at)
		if here.r8 == 0:
			continue
		var grows: String = farm.fields[here.r8 - 1].grows
		return grows if here.g * 25.5 >= CropField.CROP.merged(data.grows[grows], true).edge else ""
	return ""
