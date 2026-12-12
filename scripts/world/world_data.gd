extends Node
## The `WorldData` autoload: the world as authored data files under `data/`.
##
## [codeblock]
## var npc: Dictionary = WorldData.get_npc("fizzwick")
## var place: Dictionary = WorldData.get_place("smithy")
## [/codeblock]
##
## Loads and validates, from [constant DEFAULT_DIR]:
## - `lore/world.json`: the lore bible (one object).
## - `factions/<id>.json`: one faction each.
## - `places/<village id>.json`: a village and its named places.
## - `npcs/<id>.json`: one NPC sheet each.
##
## Validation checks required fields and their types, unique ids (an NPC's or
## faction's id must also match its file name), and that every reference
## resolves: an NPC's faction, relationships, schedule places and model.
## Every problem is one line in [member errors], prefixed with the file it is
## in. The autoload reports them with push_error at startup; tests call
## [method load_dir] on a fixture directory and check [member errors].
##
## Races are plain strings: the playable race list is an open question
## (docs/DESIGN.md).

const DEFAULT_DIR := "res://data"
const TIMES_OF_DAY: Array[String] = ["morning", "afternoon", "evening", "night"]
## Where NPC "model" names point: the KayKit Adventurers stand-in bodies.
const MODEL_DIR := "res://assets/kaykit_adventurers"

## Field specs: field name -> kind. Kinds: "text" (non-blank string),
## "texts" (non-empty list of non-blank strings), "age" (whole number >= 0),
## "dict" (object), "list" (array), "string" (any string, may be empty),
## "bool". A spec name ending in "?" is optional.
const LORE_FIELDS := {
	"name": "text", "premise": "text", "balance": "text", "history": "text",
	"magic_and_technology": "text", "tone": "text",
}
const FACTION_FIELDS := {"id": "text", "name": "text", "summary": "text", "description": "text", "aims": "text"}
const VILLAGE_FIELDS := {"id": "text", "name": "text", "description": "text", "places": "list"}
const PLACE_FIELDS := {"id": "text", "name": "text", "description": "text"}
const NPC_FIELDS := {
	"id": "text", "name": "text", "race": "text", "age": "age", "role": "text",
	"appearance": "text", "personality": "text", "speech_style": "text", "backstory": "text",
	"secrets": "texts", "goals": "texts", "knows": "texts",
	"relationships": "dict", "schedule": "dict", "inventory": "list",
	"faction?": "string", "model?": "text", "quest_giver?": "bool", "quest_seed?": "text",
}

## The directory the data was loaded from.
var data_dir := ""
## The lore bible (lore/world.json).
var lore: Dictionary = {}
## id -> faction, in file-name order.
var factions: Dictionary = {}
## id -> village, in file-name order. A village's "places" is its list of places.
var villages: Dictionary = {}
## place id -> place, across all villages. Each place also gets a "village" key.
var places: Dictionary = {}
## id -> NPC sheet, in file-name order.
var npcs: Dictionary = {}
## Every validation problem found by the last [method load_dir].
var errors: PackedStringArray = []

## id -> file the id came from, for duplicate messages.
var _id_files := {}


func _ready() -> void:
	load_dir(DEFAULT_DIR)
	for e in errors:
		push_error("World data: " + e)


## Loads and validates all world data under [param dir] (a res:// path),
## replacing what was loaded before. Returns [member errors]: empty when the
## data is valid.
func load_dir(dir: String) -> PackedStringArray:
	data_dir = dir
	lore = {}
	factions = {}
	villages = {}
	places = {}
	npcs = {}
	errors = PackedStringArray()
	_id_files = {}

	var lore_data: Variant = _read_json("lore/world.json")
	if lore_data is Dictionary and _check_fields("lore/world.json", lore_data, LORE_FIELDS):
		lore = lore_data

	for file in _json_files("factions"):
		var faction: Variant = _read_json(file)
		if faction is Dictionary and _check_fields(file, faction, FACTION_FIELDS) \
				and _check_id(file, faction, "faction", true):
			factions[faction.id] = faction

	for file in _json_files("places"):
		var village: Variant = _read_json(file)
		if village is Dictionary and _check_fields(file, village, VILLAGE_FIELDS) \
				and _check_id(file, village, "village", true):
			_load_places(file, village)
			villages[village.id] = village

	var sheets := {}
	for file in _json_files("npcs"):
		var npc: Variant = _read_json(file)
		if npc is Dictionary and _check_fields(file, npc, NPC_FIELDS) and _check_id(file, npc, "NPC", true):
			npcs[npc.id] = npc
			sheets[npc.id] = file
	# References are checked once every NPC is known.
	for id in sheets:
		_check_npc_refs(sheets[id], npcs[id])
	return errors


## The NPC sheet for [param id], or {} if there is none.
func get_npc(id: String) -> Dictionary:
	return npcs.get(id, {})


func get_faction(id: String) -> Dictionary:
	return factions.get(id, {})


func get_place(id: String) -> Dictionary:
	return places.get(id, {})


func get_village(id: String) -> Dictionary:
	return villages.get(id, {})


## NPC ids in file-name order.
func npc_ids() -> Array:
	return npcs.keys()


## The village an NPC lives in: the village of its first scheduled place,
## or {} when that is unknown.
func village_of(npc: Dictionary) -> Dictionary:
	var schedule: Variant = npc.get("schedule", {})
	if schedule is Dictionary:
		for time in TIMES_OF_DAY:
			var place := get_place(str(schedule.get(time, "")))
			if not place.is_empty():
				return get_village(place.village)
	return {}


func _load_places(file: String, village: Dictionary) -> void:
	for i in village.places.size():
		var place: Variant = village.places[i]
		var where := "%s: places[%d]" % [file, i]
		if not place is Dictionary:
			errors.append("%s must be an object" % where)
			continue
		if _check_fields(where, place, PLACE_FIELDS) and _check_id(file, place, "place", false):
			place["village"] = village.id
			places[place.id] = place


func _check_npc_refs(file: String, npc: Dictionary) -> void:
	var faction := str(npc.get("faction", ""))
	if faction != "" and not factions.has(faction):
		errors.append("%s: \"faction\" names unknown faction \"%s\"" % [file, faction])

	var rel: Dictionary = npc.relationships
	for key in rel:
		if key != "npcs" and key != "factions":
			errors.append("%s: \"relationships\" has unknown key \"%s\" (expected \"npcs\" or \"factions\")"
					% [file, key])
		elif not rel[key] is Dictionary:
			errors.append("%s: \"relationships.%s\" must be an object of id -> attitude" % [file, key])
	if rel.get("npcs") is Dictionary:
		for other in rel.npcs:
			if other == npc.id:
				errors.append("%s: relationship to itself" % file)
			elif not npcs.has(other):
				errors.append("%s: relationship to unknown NPC \"%s\"" % [file, other])
			_check_text(file, "relationships.npcs.%s" % other, rel.npcs[other])
	if rel.get("factions") is Dictionary:
		for other in rel.factions:
			if not factions.has(other):
				errors.append("%s: relationship to unknown faction \"%s\"" % [file, other])
			_check_text(file, "relationships.factions.%s" % other, rel.factions[other])

	var schedule: Dictionary = npc.schedule
	for time in TIMES_OF_DAY:
		if not schedule.has(time):
			errors.append("%s: schedule has no \"%s\"" % [file, time])
		elif not places.has(str(schedule[time])):
			errors.append("%s: schedule \"%s\" names unknown place \"%s\"" % [file, time, str(schedule[time])])
	for time in schedule:
		if not TIMES_OF_DAY.has(time):
			errors.append("%s: schedule has unknown time of day \"%s\" (expected one of %s)"
					% [file, time, ", ".join(TIMES_OF_DAY)])

	for i in npc.inventory.size():
		var entry: Variant = npc.inventory[i]
		var where := "inventory[%d]" % i
		if not entry is Dictionary:
			errors.append("%s: %s must be an object {\"item_id\", \"count\"}" % [file, where])
			continue
		_check_text(file, where + ".item_id", entry.get("item_id"))
		var count: Variant = entry.get("count")
		if not _is_whole(count) or count < 1:
			errors.append("%s: %s.count must be a whole number >= 1" % [file, where])

	if npc.has("model") and not ResourceLoader.exists("%s/%s.glb" % [MODEL_DIR, npc.model]):
		errors.append("%s: \"model\" names unknown model \"%s\" (no %s/%s.glb)"
				% [file, npc.model, MODEL_DIR, npc.model])
	if npc.get("quest_giver", false) and not npc.has("quest_seed"):
		errors.append("%s: a quest giver needs a \"quest_seed\"" % file)


## Checks [param data] against [param spec]; returns false when an error
## makes the object unusable (a required field is missing or of the wrong
## type).
func _check_fields(where: String, data: Dictionary, spec: Dictionary) -> bool:
	var ok := true
	for field_spec in spec:
		var optional: bool = field_spec.ends_with("?")
		var field: String = field_spec.trim_suffix("?")
		if not data.has(field):
			if not optional:
				errors.append("%s: missing required field \"%s\"" % [where, field])
				ok = false
			continue
		var problem := _kind_problem(data[field], spec[field_spec])
		if problem != "":
			errors.append("%s: \"%s\" %s" % [where, field, problem])
			ok = false
	return ok


## Why [param value] is not of [param kind], or "".
static func _kind_problem(value: Variant, kind: String) -> String:
	match kind:
		"text":
			if not value is String or value.strip_edges() == "":
				return "must be a non-empty string"
		"string":
			if not value is String:
				return "must be a string"
		"texts":
			if not value is Array or value.is_empty() \
					or value.any(func(v: Variant) -> bool: return not v is String or v.strip_edges() == ""):
				return "must be a non-empty list of non-empty strings"
		"age":
			if not _is_whole(value) or value < 0:
				return "must be a whole number >= 0"
		"dict":
			if not value is Dictionary:
				return "must be an object"
		"list":
			if not value is Array:
				return "must be a list"
		"bool":
			if not value is bool:
				return "must be true or false"
	return ""


func _check_text(file: String, field: String, value: Variant) -> void:
	var problem := _kind_problem(value, "text")
	if problem != "":
		errors.append("%s: \"%s\" %s" % [file, field, problem])


## Records [param data]'s id; false (with an error) when it is a duplicate
## or, with [param match_file], does not match the file name.
func _check_id(file: String, data: Dictionary, what: String, match_file: bool) -> bool:
	var id: String = data.id
	if match_file and id != file.get_file().get_basename():
		errors.append("%s: id \"%s\" does not match the file name" % [file, id])
		return false
	var key := what + ":" + id
	if _id_files.has(key):
		errors.append("%s: duplicate %s id \"%s\" (also in %s)" % [file, what, id, _id_files[key]])
		return false
	_id_files[key] = file
	return true


## The .json files in [param subdir], relative to the data dir, sorted.
func _json_files(subdir: String) -> PackedStringArray:
	var files := PackedStringArray()
	var dir := DirAccess.open(data_dir.path_join(subdir))
	if dir == null:
		errors.append("%s/: directory not found" % subdir)
		return files
	for name in dir.get_files():
		if name.get_extension() == "json":
			files.append(subdir.path_join(name))
	files.sort()
	return files


## The parsed contents of [param file] (relative to the data dir), or null
## with an error.
func _read_json(file: String) -> Variant:
	var path := data_dir.path_join(file)
	if not FileAccess.file_exists(path):
		errors.append("%s: file not found" % file)
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		errors.append("%s: invalid JSON at line %d: %s" % [file, json.get_error_line(), json.get_error_message()])
		return null
	if not json.data is Dictionary:
		errors.append("%s: must contain a JSON object" % file)
		return null
	return json.data


static func _is_whole(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value == floorf(value))
