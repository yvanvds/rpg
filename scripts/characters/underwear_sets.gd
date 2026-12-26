class_name UnderwearSets
extends RefCounted
## The sets of underwear a new character can choose from, and the dyes for them (data/characters/underwear.json;
## docs/design/gear.md, "Underwear"; #300).
##
## [codeblock]
## var chosen := UnderwearSets.items(UnderwearSets.usual("dwarf"), world, Color.html("#4d6a8a"))
## [/codeblock]
##
## A set is two items, a top and a bottom, and anybody can wear any of them, whatever their race or their body.
## [method usual] is only where the creator begins. Whether the top is on is not asked here: CharacterBust, or the player.

const SETTINGS_PATH := "res://data/characters/underwear.json"
## The key of the item for each slot in a set.
const KEYS := {"under_top": "top", "under_bottom": "bottom"}
## A dyed set's second colour, for hems and bands, is this much darker than the first.
const SECOND_DARKER := 0.22

static var _data := {}


## Every set, in the file's order: {"id", "name", "top", "bottom", "usual_for"}.
static func all() -> Array:
	return _read().get("sets", [])


## The set [param set_id], or {}.
static func find(set_id: String) -> Dictionary:
	for entry: Dictionary in all():
		if entry.id == set_id:
			return entry
	return {}


## The id of the set that is usual for [param race_id]; the first one for a race without.
static func usual(race_id: String) -> String:
	for entry: Dictionary in all():
		if race_id in entry.usual_for:
			return entry.id
	return all()[0].id


## The dyes: {"name", "colour": "#rrggbb"}.
static func colours() -> Array:
	return _read().get("colours", [])


## The colour of [param dye], one of [method colours].
static func color_of(dye: Dictionary) -> Color:
	return Color.html(dye.colour)


## The items of the set [param set_id] from [param world]: slot -> Item. Dyed [param dye], a Color, or in the
## set's own colours if null.
static func items(set_id: String, world: Object, dye: Variant = null) -> Dictionary:
	var entry := find(set_id)
	var found := {}
	for slot: String in KEYS if not entry.is_empty() else {}:
		var item := Item.from_data(world, entry[KEYS[slot]])
		if item == null:
			push_error("UnderwearSets: unknown item %s in the set %s" % [JSON.stringify(entry[KEYS[slot]]), set_id])
			continue
		if dye is Color:
			item.tint = dye
			item.tints["secondary"] = (dye as Color).darkened(SECOND_DARKER)
		found[slot] = item
	return found


static func _read() -> Dictionary:
	if _data.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
		if data is Dictionary:
			_data = data
		else:
			push_error("UnderwearSets: cannot read %s" % SETTINGS_PATH)
	return _data
