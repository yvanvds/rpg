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
## - `lore/scopes.json`: the knowledge scopes (a place, trade, rank or route).
## - `lore/entries/<id>.json`: one lore entry each, in one or more scopes.
## - `factions/<id>.json`: one faction each.
## - `places/<village id>.json`: a village and its named places. They are
##   lore entries too. A village's "law" says who keeps the law there, and how
##   (LawBook).
## - `npcs/<id>.json`: one NPC sheet each. Its relationships may name the
##   NPCs it is tied to, as kin or a friend, and a village its neighbours:
##   the ways news travels (WorldEvents).
## - `voices/<id>.json`: the sheet of each thing that talks and is nobody of a
##   village, such as the burning bush (TalkingBush, #462). It has no
##   schedule, no goods and no faction, and "calls": what it says by itself.
##   [method get_npc] finds it as it does an NPC, but it is not in
##   [member npcs]: it has no part in the news, the law and the quests.
## - `items/base_types.json`: the base item types (each with its stock mesh,
##   icon and default tint, and for gear the slot it is worn in and its
##   gear piece), the usage hints and the stat keys.
## - `items/materials.json`: the materials, and the properties they may have.
## - `items/items.json`: ready-made items (an NPC's goods), each of a base
##   type.
##
## What an NPC knows of the lore entries follows from its sheet's "scopes"
## ([code]{scope id: depth}[/code]); see NpcKnowledge.
##
## Validation checks required fields and their types, unique ids (an NPC's or
## faction's id must also match its file name; materials and items share one
## id space, and so do lore entries, villages and places), that a lore
## entry's name and aliases name no other entry in one of its scopes, and
## that every reference resolves: the scopes of an entry, a village, a place
## and an NPC; a village's neighbours and all its law names; an NPC's faction, relationships, schedule places, model,
## inventory items and body; a base type's usage, stats, mesh and icon, and a
## worn one's slot and gear piece; a material's properties, mesh and icon; an
## item's base type, stats and colours ("tint", or "tints" for gear).
## Every problem is one line in [member errors], prefixed with the file it is
## in. The autoload reports them with push_error at startup; tests call
## [method load_dir] on a fixture directory and check [member errors].
## At startup it also reports the problems in `characters/sliders.json` and
## `characters/races.json`, which [CharacterSliders] and [CharacterRaces]
## load.
##
## An NPC's "race" is a plain string, so an NPC of a race the body system
## does not know yet (a dryad, #385: docs/design/peoples-and-settlements.md)
## can still be in the world, on its KayKit "model". An NPC
## on the base body has a "body": a CharacterAppearance dict
## (CharacterAppearance.to_dict: race, sliders, colours, hairstyle and
## beard) plus its worn
## "equipment" ([code]{slot: item id}[/code]). Its race must be one of
## `characters/races.json` and the NPC's own "race", its sliders known and
## in the race's range, its hairstyle and beard "" or one of assets/hair/
## (HairStyle), and each item a ready-made item worn in that slot (NpcBody
## builds the model from it). Only "under_top" may be null, "there is none", and only for an adult
## without a bust (NpcBody.wears_top).

const DEFAULT_DIR := "res://data"
const TIMES_OF_DAY: Array[String] = ["morning", "afternoon", "evening", "night"]
## Where NPC "model" names point: the KayKit Adventurers stand-in bodies.
const MODEL_DIR := "res://assets/kaykit_adventurers"
const BASE_TYPES_FILE := "items/base_types.json"
const MATERIALS_FILE := "items/materials.json"
const ITEMS_FILE := "items/items.json"
## Material and item tiers run from 1 to this.
const MAX_TIER := 3
## An icon's tint mask (white where the item's tint goes) is the icon's path
## with this in place of ".png".
const ICON_MASK_SUFFIX := "_mask.png"

## Field specs: field name -> kind. Kinds: "text" (non-blank string),
## "texts" (non-empty list of non-blank strings), "names" (the same, but the
## list may be empty), "age" (whole number >= 0),
## "dict" (object), "list" (array), "string" (any string, may be empty),
## "bool", "tier" (whole number from 1 to [constant MAX_TIER]), "color" (an
## HTML colour such as "#a8603e"). A spec name ending in "?" is optional.
const LORE_FIELDS := {
	"name": "text", "premise": "text", "balance": "text", "history": "text",
	"magic_and_technology": "text", "tone": "text",
}
const SCOPES_FILE := "lore/scopes.json"
const SCOPES_FILE_FIELDS := {"scopes": "list"}
const SCOPE_FIELDS := {"id": "text", "kind": "text", "name": "text"}
## What a knowledge scope can be about.
const SCOPE_KINDS: Array[String] = ["place", "trade", "rank", "route"]
## How well an NPC can know a scope (see NpcKnowledge).
const SCOPE_DEPTHS: Array[String] = ["deep", "common", "rumour"]
const LORE_ENTRY_FIELDS := {
	"id": "text", "name": "text", "aliases": "names", "scopes": "texts", "summary?": "text", "text": "text",
}
## The longest summary and full text of a lore entry, in characters (a
## village's or place's description is its full text).
const LORE_SUMMARY_MAX := 160
const LORE_TEXT_MAX := 500
const FACTION_FIELDS := {"id": "text", "name": "text", "summary": "text", "description": "text", "aims": "text"}
const VILLAGE_FIELDS := {
	"id": "text", "name": "text", "description": "text", "scopes": "texts", "places": "list",
	"aliases?": "names", "summary?": "text", "neighbours?": "names", "law?": "dict",
}
## Who can keep the law in a village (its "law"): its council, a reeve, a city
## watch, or nobody.
const LAW_ENFORCERS: Array[String] = ["council", "reeve", "watch", "none"]
## The fields of a village's "law" where somebody enforces it; see LawBook.
const LAW_FIELDS := {
	"enforcer": "text", "called": "text", "manner": "text", "members": "texts", "seat": "text", "crimes": "dict",
	"penalties": "texts", "fine?": "dict", "petition?": "dict",
}
## How a banished player can plead to come back ("law.petition.by").
const PETITIONS: Array[String] = ["go_between", "letter"]
## How an NPC can be tied to another (its "relationships.ties"): news goes to
## them first (WorldEvents).
const TIES: Array[String] = ["kin", "friend"]
## A place without "scopes" is in its village's.
const PLACE_FIELDS := {
	"id": "text", "name": "text", "description": "text", "scopes?": "texts", "aliases?": "names", "summary?": "text",
}
## Not every NPC has a secret, so "secrets" may be empty; it is still required, so
## that having none is written down and not forgotten.
const NPC_FIELDS := {
	"id": "text", "name": "text", "race": "text", "age": "age", "role": "text",
	"appearance": "text", "personality": "text", "speech_style": "text", "backstory": "text",
	"secrets": "names", "goals": "texts", "knows": "texts", "scopes": "dict",
	"relationships": "dict", "schedule": "dict", "inventory": "list",
	"faction?": "string", "model?": "text", "quest_giver?": "bool", "quest_seed?": "text",
	"body?": "dict", "resting_mood?": "text",
}
## The fields of a voice's sheet: an NPC's, without those of someone who lives in a village.
const VOICE_FIELDS := {
	"id": "text", "name": "text", "race": "text", "age": "age", "role": "text",
	"appearance": "text", "personality": "text", "speech_style": "text", "backstory": "text",
	"secrets": "names", "goals": "texts", "knows": "texts", "scopes": "dict", "calls": "dict",
}
## When a voice says something by itself: the lists of its "calls", each with one line at least (TalkingBush).
const VOICE_CALLS: Array[String] = ["first", "near", "known", "fond", "wary", "back", "leaving", "cut", "gone"]
## The fields an NPC's "body" may have: CharacterAppearance.to_dict's, and
## "equipment". "hair", "beard", "hair_color" and "equipment" may be left
## out.
const BODY_FIELDS: Array[String] = ["race", "sliders", "skin_color", "eye_color", "hair", "beard", "hair_color",
	"equipment", "tree"]
## Those that a race with a body of vines and leaves can't have (CharacterRaces.is_grown).
const NOT_GROWN_FIELDS: Array[String] = ["skin_color", "hair", "beard", "hair_color"]
const BASE_TYPES_FILE_FIELDS := {"usages": "dict", "stats": "dict", "base_types": "list"}
const BASE_TYPE_FIELDS := {
	"id": "text", "name": "text", "description": "text", "usage": "text", "stats": "texts",
	"mesh": "text", "icon": "text", "tint": "color", "slot?": "text", "gear?": "text", "crafted?": "bool",
}
const MATERIALS_FILE_FIELDS := {"properties": "dict", "materials": "list"}
const MATERIAL_FIELDS := {
	"id": "text", "name": "text", "tier": "tier", "properties": "texts", "description": "text",
	"mesh": "text", "icon": "text", "tint": "color",
}
const ITEMS_FILE_FIELDS := {"items": "list"}
const ITEM_FIELDS := {
	"id": "text", "name": "text", "base_type": "text", "tier": "tier", "tint?": "color",
	"tints?": "dict", "stats": "dict", "description": "text",
}

## The directory the data was loaded from.
var data_dir := ""
## The lore bible (lore/world.json).
var lore: Dictionary = {}
## id -> knowledge scope ("id", "kind", "name"), in file order.
var scopes: Dictionary = {}
## id -> lore entry: "id", "name", "aliases", "scopes", "text" (in full) and
## optionally "summary" (in brief). First those of lore/entries/, in
## file-name order, then each village and its places, which also have
## "village", the village's id. NpcKnowledge picks what an NPC knows.
var lore_entries: Dictionary = {}
## id -> faction, in file-name order.
var factions: Dictionary = {}
## id -> village, in file-name order. A village's "places" is its list of places.
var villages: Dictionary = {}
## place id -> place, across all villages. Each place also gets a "village" key.
var places: Dictionary = {}
## id -> NPC sheet, in file-name order.
var npcs: Dictionary = {}
## id -> the sheet of a voice, in file-name order.
var voices: Dictionary = {}
## id -> base item type, in file order.
var base_types: Dictionary = {}
## Usage hint -> what it means (items/base_types.json "usages").
var usages: Dictionary = {}
## Stat key -> what it means (items/base_types.json "stats").
var stats: Dictionary = {}
## id -> material, in file order.
var materials: Dictionary = {}
## Material property -> what it means (items/materials.json "properties").
var properties: Dictionary = {}
## id -> ready-made item (items/items.json), in file order.
var items: Dictionary = {}
## Every validation problem found by the last [method load_dir].
var errors: PackedStringArray = []

## id -> file the id came from, for duplicate messages.
var _id_files := {}
## Lore entry id -> the file it came from.
var _lore_files := {}


func _ready() -> void:
	load_dir(DEFAULT_DIR)
	for e in errors:
		push_error("World data: " + e)
	# The character sliders and races are loaded on their own
	# (CharacterSliders, CharacterRaces), and checked here at startup like the
	# rest of the data.
	for e in CharacterSliders.get_default().errors + CharacterRaces.get_default().errors + DryadBody.problems():
		push_error("World data: characters/" + e)


## Loads and validates all world data under [param dir] (a res:// path),
## replacing what was loaded before. Returns [member errors]: empty when the
## data is valid.
func load_dir(dir: String) -> PackedStringArray:
	data_dir = dir
	lore = {}
	scopes = {}
	lore_entries = {}
	factions = {}
	villages = {}
	places = {}
	npcs = {}
	voices = {}
	base_types = {}
	usages = {}
	stats = {}
	materials = {}
	properties = {}
	items = {}
	errors = PackedStringArray()
	_id_files = {}
	_lore_files = {}

	var lore_data: Variant = _read_json("lore/world.json")
	if lore_data is Dictionary and _check_fields("lore/world.json", lore_data, LORE_FIELDS):
		lore = lore_data

	_load_scopes()
	for file in _json_files("lore/entries"):
		var entry: Variant = _read_json(file)
		if entry is Dictionary and _check_fields(file, entry, LORE_ENTRY_FIELDS) \
				and _check_id(file, entry, "lore entry", true):
			_add_lore_entry(file, entry)

	for file in _json_files("factions"):
		var faction: Variant = _read_json(file)
		if faction is Dictionary and _check_fields(file, faction, FACTION_FIELDS) \
				and _check_id(file, faction, "faction", true):
			factions[faction.id] = faction

	for file in _json_files("places"):
		var village: Variant = _read_json(file)
		if village is Dictionary and _check_fields(file, village, VILLAGE_FIELDS) \
				and _check_id(file, village, "village", true):
			_add_described_entry(file, village, village)
			_load_places(file, village)
			villages[village.id] = village
	_check_lore_names()

	_load_items()

	var sheets := {}
	for file in _json_files("npcs"):
		var npc: Variant = _read_json(file)
		if npc is Dictionary and _check_fields(file, npc, NPC_FIELDS) and _check_id(file, npc, "NPC", true):
			npcs[npc.id] = npc
			sheets[npc.id] = file
	# A world without any has no folder for them.
	for file in _json_files("voices") if DirAccess.dir_exists_absolute(data_dir.path_join("voices")) else PackedStringArray():
		var voice: Variant = _read_json(file)
		if voice is Dictionary and _check_fields(file, voice, VOICE_FIELDS) and _check_id(file, voice, "NPC", true):
			voices[voice.id] = voice
			_check_scopes(file, voice)
			_check_calls(file, voice.calls)
	# References are checked once every village and NPC is known.
	for id in villages:
		for other in villages[id].get("neighbours", []):
			if other == id or not villages.has(other):
				errors.append("places/%s.json: \"neighbours\" names %s" % [id,
						"the village itself" if other == id else "unknown village \"%s\"" % other])
		if villages[id].has("law"):
			_check_law("places/%s.json" % id, villages[id])
	for id in sheets:
		_check_npc_refs(sheets[id], npcs[id])
	return errors


## The sheet of the NPC or the voice [param id], or {} if there is none.
func get_npc(id: String) -> Dictionary:
	return npcs.get(id, voices.get(id, {}))


func get_faction(id: String) -> Dictionary:
	return factions.get(id, {})


func get_place(id: String) -> Dictionary:
	return places.get(id, {})


## The lore entry [param id] (see [member lore_entries]), or {}.
func get_lore_entry(id: String) -> Dictionary:
	return lore_entries.get(id, {})


func get_village(id: String) -> Dictionary:
	return villages.get(id, {})


## NPC ids in file-name order.
func npc_ids() -> Array:
	return npcs.keys()


func get_base_type(id: String) -> Dictionary:
	return base_types.get(id, {})


func get_material(id: String) -> Dictionary:
	return materials.get(id, {})


## The ready-made item [param id] (items/items.json), or {}.
func get_item(id: String) -> Dictionary:
	return items.get(id, {})


## Whether [param id] names a material or a ready-made item.
func has_item(id: String) -> bool:
	return materials.has(id) or items.has(id)


## The name of the material or ready-made item [param id], or the id itself
## when there is none.
func item_name(id: String) -> String:
	return str(materials.get(id, items.get(id, {})).get("name", id))


## The tint mask of the icon at [param icon_path].
static func icon_mask_path(icon_path: String) -> String:
	return icon_path.get_basename() + ICON_MASK_SUFFIX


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


func _load_scopes() -> void:
	var data: Variant = _read_json(SCOPES_FILE)
	if not data is Dictionary or not _check_fields(SCOPES_FILE, data, SCOPES_FILE_FIELDS):
		return
	for scope in _entries(SCOPES_FILE, data.scopes, "scopes", SCOPE_FIELDS):
		if not _check_id(SCOPES_FILE, scope, "scope", false):
			continue
		if not scope.kind in SCOPE_KINDS:
			errors.append("%s: scope \"%s\": unknown kind \"%s\" (expected one of %s)"
					% [SCOPES_FILE, scope.id, scope.kind, ", ".join(SCOPE_KINDS)])
		scopes[scope.id] = scope


## Adds the lore entry of [param described]: [param village] itself, or one
## of its places.
func _add_described_entry(file: String, described: Dictionary, village: Dictionary) -> void:
	if not _check_id(file, described, "lore entry", false):
		return
	var entry := {
		"id": described.id, "name": described.name, "aliases": described.get("aliases", []),
		"scopes": described.get("scopes", village.scopes), "text": described.description, "village": village.id,
	}
	if described.has("summary"):
		entry["summary"] = described.summary
	_add_lore_entry(file, entry)


## Adds [param entry] to [member lore_entries] and checks its scopes and
## lengths.
func _add_lore_entry(file: String, entry: Dictionary) -> void:
	var where := "%s: lore entry \"%s\"" % [file, entry.id]
	for scope in entry.scopes:
		if not scopes.has(scope):
			errors.append("%s: unknown scope \"%s\"" % [where, scope])
	if str(entry.get("summary", "")).length() > LORE_SUMMARY_MAX:
		errors.append("%s: the summary is longer than %d characters" % [where, LORE_SUMMARY_MAX])
	if entry.text.length() > LORE_TEXT_MAX:
		errors.append("%s: the full text is longer than %d characters" % [where, LORE_TEXT_MAX])
	lore_entries[entry.id] = entry
	_lore_files[entry.id] = file


## Checks that no two lore entries that share a scope share a name or alias
## (in any case, with or without "the"): a player's line could not tell them
## apart. Entries in different scopes may: every village has its well.
func _check_lore_names() -> void:
	var named := {}  # name -> ids of the entries called that
	for entry: Dictionary in lore_entries.values():
		var own := {}
		for called: String in [entry.name] + entry.aliases:
			own.get_or_add(NpcKnowledge.without_article(called).to_lower(), called)
		for key: String in own:
			for other: String in named.get(key, []):
				if lore_entries[other].scopes.any(func(scope: Variant) -> bool: return scope in entry.scopes):
					errors.append("%s: lore entry \"%s\": \"%s\" also names lore entry \"%s\" (in %s)"
							% [_lore_files[entry.id], entry.id, own[key], other, _lore_files[other]])
			named.get_or_add(key, []).append(entry.id)


func _load_items() -> void:
	var data: Variant = _read_json(BASE_TYPES_FILE)
	if data is Dictionary and _check_fields(BASE_TYPES_FILE, data, BASE_TYPES_FILE_FIELDS):
		usages = data.usages
		stats = data.stats
		for entry in _entries(BASE_TYPES_FILE, data.base_types, "base_types", BASE_TYPE_FIELDS):
			if not _check_id(BASE_TYPES_FILE, entry, "base type", false):
				continue
			var where := "%s: base type \"%s\"" % [BASE_TYPES_FILE, entry.id]
			if not usages.has(entry.usage):
				errors.append("%s: unknown usage \"%s\" (expected one of %s)"
						% [where, entry.usage, ", ".join(usages.keys())])
			for key in entry.stats:
				if not stats.has(key):
					errors.append("%s: unknown stat \"%s\"" % [where, key])
			_check_visuals(where, entry)
			_check_gear(where, entry)
			base_types[entry.id] = entry

	data = _read_json(MATERIALS_FILE)
	if data is Dictionary and _check_fields(MATERIALS_FILE, data, MATERIALS_FILE_FIELDS):
		properties = data.properties
		for entry in _entries(MATERIALS_FILE, data.materials, "materials", MATERIAL_FIELDS):
			if not _check_id(MATERIALS_FILE, entry, "item", false):
				continue
			var where := "%s: material \"%s\"" % [MATERIALS_FILE, entry.id]
			for property in entry.properties:
				if not properties.has(property):
					errors.append("%s: unknown property \"%s\"" % [where, property])
			_check_visuals(where, entry)
			materials[entry.id] = entry

	data = _read_json(ITEMS_FILE)
	if data is Dictionary and _check_fields(ITEMS_FILE, data, ITEMS_FILE_FIELDS):
		for entry in _entries(ITEMS_FILE, data.items, "items", ITEM_FIELDS):
			if not _check_id(ITEMS_FILE, entry, "item", false):
				continue
			var where := "%s: item \"%s\"" % [ITEMS_FILE, entry.id]
			var base_type := get_base_type(entry.base_type)
			if base_type.is_empty():
				errors.append("%s: unknown base type \"%s\"" % [where, entry.base_type])
			for key in entry.stats:
				if not base_type.is_empty() and not base_type.stats.has(key):
					errors.append("%s: base type \"%s\" has no stat \"%s\" (it has %s)"
							% [where, entry.base_type, key, ", ".join(base_type.stats)])
				if not (entry.stats[key] is int or entry.stats[key] is float):
					errors.append("%s: stat \"%s\" must be a number" % [where, key])
			_check_item_tints(where, entry, base_type)
			items[entry.id] = entry


## The objects of the list [param list] (the [param key] field of
## [param file]) whose fields check out against [param spec].
func _entries(file: String, list: Array, key: String, spec: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i in list.size():
		var where := "%s: %s[%d]" % [file, key, i]
		if not list[i] is Dictionary:
			errors.append("%s must be an object" % where)
		elif _check_fields(where, list[i], spec):
			result.append(list[i])
	return result


## Checks that a base type's or material's mesh, icon and icon mask exist.
func _check_visuals(where: String, entry: Dictionary) -> void:
	for field in ["mesh", "icon"]:
		if not ResourceLoader.exists(entry[field]):
			errors.append("%s: %s \"%s\" does not exist" % [where, field, entry[field]])
	var mask := icon_mask_path(entry.icon)
	if ResourceLoader.exists(entry.icon) and not ResourceLoader.exists(mask):
		errors.append("%s: icon has no tint mask \"%s\"" % [where, mask])


## Checks a base type's "slot" and "gear": both or neither, a known slot,
## and a gear piece in assets/gear/ (GearPiece) for that slot.
func _check_gear(where: String, entry: Dictionary) -> void:
	if not entry.has("slot") and not entry.has("gear"):
		return
	if not entry.has("slot") or not entry.has("gear"):
		errors.append("%s: a worn base type needs both \"slot\" and \"gear\"" % where)
		return
	if not entry.slot in GearPiece.SLOTS:
		errors.append("%s: unknown slot \"%s\" (expected one of %s)" % [where, entry.slot, ", ".join(GearPiece.SLOTS)])
		return
	if not entry.gear in GearPiece.ids():
		errors.append("%s: unknown gear piece \"%s\" (no %s%s.json)" % [where, entry.gear, GearPiece.GEAR_DIR, entry.gear])
		return
	var piece := GearPiece.find(entry.gear)
	if piece != null and piece.slot != entry.slot:
		errors.append("%s: gear piece \"%s\" is worn on the %s, not the %s"
				% [where, entry.gear, piece.slot, entry.slot])


## Checks a ready-made item's colours: a "tint", or "tints" (primary,
## secondary, trim) for an item of a worn base type.
func _check_item_tints(where: String, entry: Dictionary, base_type: Dictionary) -> void:
	if entry.has("tint") == entry.has("tints"):
		errors.append("%s: give either \"tint\" or \"tints\"" % where)
	if not entry.has("tints"):
		return
	var problem := Item.tints_problem(entry.tints)
	if problem != "":
		errors.append("%s: \"tints\" %s" % [where, problem])
	elif not entry.tints.has("primary"):
		errors.append("%s: \"tints\" needs a \"primary\" colour" % where)
	if not base_type.is_empty() and not base_type.has("slot"):
		errors.append("%s: \"tints\" is only for gear, and base type \"%s\" is not worn"
				% [where, entry.base_type])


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
			_add_described_entry(file, place, village)


## Checks the "law" of [param village]: one line per problem.
func _check_law(file: String, village: Dictionary) -> void:
	var law: Dictionary = village.law
	var where := "%s: \"law\"" % file
	if not law.get("enforcer") in LAW_ENFORCERS:
		errors.append("%s: \"enforcer\" must be one of %s, got %s"
				% [where, ", ".join(LAW_ENFORCERS), JSON.stringify(law.get("enforcer"))])
		return
	if law.enforcer == "none":
		for field: String in law:
			if field != "enforcer":
				errors.append("%s: nobody enforces it, so it has no \"%s\"" % [where, field])
		return
	for field: String in law:
		if not LAW_FIELDS.has(field) and not LAW_FIELDS.has(field + "?"):
			errors.append("%s: unknown field \"%s\"" % [where, field])
	if not _check_fields(where, law, LAW_FIELDS):
		return

	for id: String in law.members:
		if not npcs.has(id):
			errors.append("%s: \"members\" names unknown NPC \"%s\"" % [where, id])
		elif village_of(npcs[id]).get("id") != village.id:
			errors.append("%s: member \"%s\" does not live in %s" % [where, id, village.name])
	if get_place(law.seat).get("village") != village.id:
		errors.append("%s: \"seat\" names \"%s\", which is no place in %s" % [where, law.seat, village.name])
	for kind: String in law.crimes:
		if not WorldEvents.KINDS.has(kind) or not WorldEvents.is_deed(kind) or WorldEvents.is_good(kind):
			errors.append("%s: \"crimes\" has \"%s\", which is no kind of event that can be a crime" % [where, kind])
		var weight: Variant = law.crimes[kind]
		if not (weight is float or weight is int) or weight < 1 or weight > WorldEvents.MAX_WEIGHT:
			errors.append("%s: \"crimes.%s\" must be a number from 1 to %d" % [where, kind, WorldEvents.MAX_WEIGHT])

	for i in law.penalties.size():
		var penalty: String = law.penalties[i]
		if penalty in LawBook.RESERVED:
			errors.append("%s: the penalty \"%s\" is reserved until there is combat" % [where, penalty])
		elif not penalty in LawBook.PENALTIES:
			errors.append("%s: unknown penalty \"%s\" (expected one of %s)" % [where, penalty, ", ".join(LawBook.PENALTIES)])
		elif law.penalties.find(penalty) < i:
			errors.append("%s: the penalty \"%s\" is there twice" % [where, penalty])
	for penalty: String in [LawBook.RESTITUTION, LawBook.FINE]:
		if penalty in law.penalties and not law.has("fine"):
			errors.append("%s: the penalty \"%s\" needs a \"fine\"" % [where, penalty])
	if LawBook.CALL_WATCH in law.penalties and LawBook.watch_near(village, self) == "":
		errors.append("%s: the penalty \"%s\" needs a neighbouring village with a watch" % [where, LawBook.CALL_WATCH])
	if LawBook.BANISH in law.penalties and not law.has("petition"):
		errors.append("%s: the penalty \"%s\" needs a \"petition\", the way back" % [where, LawBook.BANISH])

	if law.has("fine"):
		if not law.fine.get("item_id") is String or not has_item(law.fine.item_id):
			errors.append("%s: \"fine.item_id\" names unknown item %s" % [where, JSON.stringify(law.fine.get("item_id"))])
		var each: Variant = law.fine.get("weight_each")
		if not (each is float or each is int) or each <= 0:
			errors.append("%s: \"fine.weight_each\" must be a number over 0" % where)
	if law.has("petition"):
		_check_petition(where, village)


## Checks how a player banished from [param village] can plead to come back:
## at a place, by letter or with a go-between who comes there and is not one of
## those who banished them.
func _check_petition(where: String, village: Dictionary) -> void:
	var petition: Dictionary = village.law.petition
	if not petition.get("by") in PETITIONS:
		errors.append("%s: \"petition.by\" must be one of %s, got %s"
				% [where, ", ".join(PETITIONS), JSON.stringify(petition.get("by"))])
	if not places.has(petition.get("place")):
		errors.append("%s: \"petition.place\" names unknown place %s" % [where, JSON.stringify(petition.get("place"))])
	elif petition.place == village.law.seat:
		errors.append("%s: \"petition.place\" is the seat itself" % where)
	if petition.get("by") != "go_between":
		return
	var id: Variant = petition.get("npc")
	if not npcs.has(id):
		errors.append("%s: \"petition.npc\" names unknown NPC %s" % [where, JSON.stringify(id)])
	elif id in village.law.members:
		errors.append("%s: the go-between \"%s\" is a member" % [where, id])
	elif places.has(petition.get("place")) and not petition.place in npcs[id].schedule.values():
		errors.append("%s: the go-between \"%s\" never goes to \"%s\"" % [where, id, petition.place])


func _check_scopes(file: String, sheet: Dictionary) -> void:
	for scope in sheet.scopes:
		if not scopes.has(scope):
			errors.append("%s: \"scopes\" names unknown scope \"%s\"" % [file, scope])
		if not sheet.scopes[scope] in SCOPE_DEPTHS:
			errors.append("%s: \"scopes.%s\" must be one of %s" % [file, scope, ", ".join(SCOPE_DEPTHS)])


func _check_calls(file: String, calls: Dictionary) -> void:
	for call_name in VOICE_CALLS:
		var problem := _kind_problem(calls.get(call_name), "texts")
		if problem != "":
			errors.append("%s: \"calls.%s\" %s" % [file, call_name, problem])
	for call_name in calls:
		if not call_name in VOICE_CALLS:
			errors.append("%s: \"calls\" has unknown key \"%s\" (expected one of %s)" % [file, call_name, ", ".join(VOICE_CALLS)])


func _check_npc_refs(file: String, npc: Dictionary) -> void:
	var faction := str(npc.get("faction", ""))
	if faction != "" and not factions.has(faction):
		errors.append("%s: \"faction\" names unknown faction \"%s\"" % [file, faction])

	_check_scopes(file, npc)

	var rel: Dictionary = npc.relationships
	for key in rel:
		if not key in ["npcs", "factions", "ties"]:
			errors.append("%s: \"relationships\" has unknown key \"%s\" (expected \"npcs\", \"factions\" or \"ties\")"
					% [file, key])
		elif not rel[key] is Dictionary:
			errors.append("%s: \"relationships.%s\" must be an object of id -> %s"
					% [file, key, "tie" if key == "ties" else "attitude"])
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
	if rel.get("ties") is Dictionary:
		for other in rel.ties:
			if other == npc.id or not npcs.has(other):
				errors.append("%s: tie to %s" % [file, "itself" if other == npc.id else "unknown NPC \"%s\"" % other])
			if not rel.ties[other] in TIES:
				errors.append("%s: \"relationships.ties.%s\" must be one of %s" % [file, other, ", ".join(TIES)])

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
		if entry.get("item_id") is String and not has_item(entry.item_id):
			errors.append("%s: %s.item_id names unknown item \"%s\"" % [file, where, entry.item_id])
		var count: Variant = entry.get("count")
		if not _is_whole(count) or count < 1:
			errors.append("%s: %s.count must be a whole number >= 1" % [file, where])

	if npc.has("model") and not ResourceLoader.exists("%s/%s.glb" % [MODEL_DIR, npc.model]):
		errors.append("%s: \"model\" names unknown model \"%s\" (no %s/%s.glb)"
				% [file, npc.model, MODEL_DIR, npc.model])
	if npc.has("resting_mood") and not npc.resting_mood in CharacterFace.MOODS:
		errors.append("%s: unknown \"resting_mood\" \"%s\" (expected one of %s)"
				% [file, npc.resting_mood, ", ".join(CharacterFace.MOODS.keys())])
	if npc.get("quest_giver", false) and not npc.has("quest_seed"):
		errors.append("%s: a quest giver needs a \"quest_seed\"" % file)
	if npc.has("body"):
		_check_body(file, npc)


## Checks an NPC's "body" (see the class description): one line per
## problem.
func _check_body(file: String, npc: Dictionary) -> void:
	var body: Dictionary = npc.body
	var races := CharacterRaces.get_default()
	var sliders := CharacterSliders.get_default()
	for key: Variant in body:
		if not str(key) in BODY_FIELDS:
			errors.append("%s: \"body\" has unknown field \"%s\" (expected %s)" % [file, key, ", ".join(BODY_FIELDS)])

	var race: Variant = body.get("race")
	if not race is String or not races.has_race(race):
		errors.append("%s: \"body.race\" names unknown race %s (expected one of %s)"
				% [file, JSON.stringify(race), ", ".join(races.ids())])
		race = null
	elif race != npc.race:
		errors.append("%s: \"body.race\" is \"%s\", but the NPC's \"race\" is \"%s\"" % [file, race, npc.race])

	var values: Variant = body.get("sliders")
	if not values is Dictionary:
		errors.append("%s: \"body.sliders\" must be an object of slider id -> value" % file)
	else:
		for id: Variant in values:
			var value: Variant = values[id]
			if not (value is int or value is float):
				errors.append("%s: \"body.sliders.%s\" must be a number" % [file, id])
			elif not sliders.has_slider(str(id)):
				errors.append("%s: \"body.sliders\": unknown slider \"%s\"" % [file, id])
			elif race != null:
				var problem := CharacterAppearance.value_problem(sliders, str(id), value, races, race)
				if problem != "":
					errors.append("%s: \"body.sliders\": %s" % [file, problem])

	var grown: bool = race != null and races.is_grown(race)
	if grown:
		for field in NOT_GROWN_FIELDS:
			if body.has(field):
				errors.append("%s: \"body.%s\": race \"%s\" has bark and leaves, and no hair or skin colour" % [file, field, race])
		if not body.get("tree") is String or not DryadBody.kinds().has(body.tree):
			errors.append("%s: \"body.tree\" must be one of %s" % [file, ", ".join(DryadBody.kinds().keys())])
	elif body.has("tree"):
		errors.append("%s: \"body.tree\" is only for a race that grows (a dryad)" % file)
	for field in ["skin_color", "eye_color", "hair_color"]:
		if (field == "hair_color" or grown) and field != "eye_color" and not body.has(field):
			continue
		var problem := _kind_problem(body.get(field), "color")
		if problem != "":
			errors.append("%s: \"body.%s\" %s" % [file, field, problem])
		elif field == "skin_color" and race != null:
			problem = races.skin_problem(race, Color.html(body.skin_color))
			if problem != "":
				errors.append("%s: \"body.skin_color\" %s" % [file, problem])
	for kind in HairStyle.KINDS:
		var style: Variant = body.get(kind, "")
		if not style is String:
			errors.append("%s: \"body.%s\" must be a string" % [file, kind])
		elif style != "" and not HairStyle.exists(style, kind):
			errors.append("%s: \"body.%s\" names unknown %s \"%s\"" % [file, kind,
					"hairstyle" if kind == "hair" else "beard", style])

	var worn: Variant = body.get("equipment", {})
	if not worn is Dictionary:
		errors.append("%s: \"body.equipment\" must be an object of slot -> item id" % file)
		return
	if grown:
		for slot: Variant in worn:
			errors.append("%s: \"body.equipment.%s\": race \"%s\" wears no clothes, underwear or gear" % [file, slot, race])
		return
	for slot: Variant in worn:
		var where := "\"body.equipment.%s\"" % slot
		var item_id: Variant = worn[slot]
		if not str(slot) in GearPiece.SLOTS:
			errors.append("%s: %s: unknown slot \"%s\" (expected one of %s)" % [file, where, slot, ", ".join(GearPiece.SLOTS)])
		elif slot == Equipment.TOP_SLOT and Equipment.is_none(item_id):
			var looks := CharacterAppearance.from_dict(body) if CharacterAppearance.dict_problem(body) == "" else null
			if looks != null and NpcBody.wears_top(npc, looks):
				errors.append("%s: %s is empty, but this NPC %s, and so always wears a top (leave the slot out for the plain one)"
						% [file, where, "has a bust" if CharacterBust.has_bust(looks) else "is not an adult"])
		elif slot in GearPiece.UNDER_SLOTS and Equipment.is_none(item_id):
			errors.append("%s: %s is empty, but an NPC always wears underwear (leave the slot out for the plain set)"
					% [file, where])
		elif not item_id is String or not has_item(item_id):
			errors.append("%s: %s names unknown item %s" % [file, where, JSON.stringify(item_id)])
		else:
			var item_slot := str(get_base_type(str(get_item(item_id).get("base_type", ""))).get("slot", ""))
			if item_slot == "":
				errors.append("%s: %s names \"%s\", which is not worn" % [file, where, item_id])
			elif item_slot != slot:
				errors.append("%s: %s names \"%s\", which is worn in the %s slot" % [file, where, item_id, item_slot])
	for slot: String in Equipment.UNDERWEAR:
		if not worn.has(slot) and not has_item(Equipment.UNDERWEAR[slot]):
			errors.append("%s: \"body.equipment\" has no \"%s\", and there is no plain one (item \"%s\")"
					% [file, slot, Equipment.UNDERWEAR[slot]])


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
		"names":
			if not value is Array \
					or value.any(func(v: Variant) -> bool: return not v is String or v.strip_edges() == ""):
				return "must be a list of non-empty strings"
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
		"tier":
			if not _is_whole(value) or value < 1 or value > MAX_TIER:
				return "must be a whole number from 1 to %d" % MAX_TIER
		"color":
			if not value is String or not Color.html_is_valid(value):
				return "must be a colour such as \"#a8603e\""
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
