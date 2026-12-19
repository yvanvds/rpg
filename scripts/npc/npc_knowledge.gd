class_name NpcKnowledge
extends RefCounted
## What an NPC knows of the world: which lore entries (WorldData.lore_entries)
## are in its scopes, how well it knows them, and which of them its prompt
## carries this turn (docs/DESIGN.md, "Knowledge scopes"). All static.
##
## An entry belongs to one or more scopes; an NPC's sheet holds scopes, each
## at a depth ([code]"scopes": {"mossbrook": "common", "smithing": "deep"}[/code]).
## An entry in none of them is unknown to the NPC, and never in its prompt,
## so a prompt does not grow with the parts of the world its NPC has no
## scope in.

const WorldDataScript := preload("res://scripts/world/world_data.gd")

## In the prompt: in brief always, in full when it comes up.
const COMMON := "common"
## Known thoroughly, but not in the prompt (to be reached by a lookup, #115).
const DEEP := "deep"
## Known by hearsay only, and not in the prompt (until #116).
const RUMOUR := "rumour"
## The most characters of full entry texts one prompt carries because they
## came up; the newest mentions go first, and the others stay in brief. At
## least WorldData.LORE_TEXT_MAX, so that any one entry fits.
const MENTIONED_MAX_CHARS := 500


## How [param npc] (a sheet) knows [param entry]: [constant COMMON],
## [constant DEEP], [constant RUMOUR], or "" when it is outside its scopes.
## When several of the NPC's scopes hold the entry, common wins (what is
## everyday knowledge in one of them needs no lookup), then deep.
static func depth_of(npc: Dictionary, entry: Dictionary) -> String:
	var held: Dictionary = npc.get("scopes", {})
	var depths := []
	for scope in entry.get("scopes", []):
		depths.append(held.get(scope, ""))
	for depth: String in [COMMON, DEEP, RUMOUR]:
		if depth in depths:
			return depth
	return ""


## The lore entries [param npc] knows at [param depth], in the world data's
## order.
static func entries_at(npc: Dictionary, world: WorldDataScript, depth: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in world.lore_entries.values():
		if depth_of(npc, entry) == depth:
			result.append(entry)
	return result


## Those of [param entries] named in [param lines], by their name (with or
## without its "the") or an alias, as whole words in any case. They are
## ordered by the first line that names them, and within a line by the
## longest name. Words that are part of a longer name do not count for a
## shorter one: "the forest edge" does not name "the forest".
static func mentioned(entries: Array[Dictionary], lines: PackedStringArray) -> Array[Dictionary]:
	var names := []  # [name, entry], the longest name first
	for entry in entries:
		names.append([without_article(str(entry.name)), entry])
		for alias: String in entry.get("aliases", []):
			names.append([alias, entry])
	names.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0].length() > b[0].length() or (a[0].length() == b[0].length() and a[0] < b[0]))
	var result: Array[Dictionary] = []
	for line in lines:
		var rest := line
		for named: Array in names:
			var word: String = named[0]
			var at := find_word(rest, word)
			if at != -1 and not result.has(named[1]):
				result.append(named[1])
			while at != -1:
				rest = rest.left(at) + "|".repeat(word.length()) + rest.substr(at + word.length())
				at = find_word(rest, word)
	return result


## The lore section of [param npc]'s prompt: its common entries, one a line,
## in brief (the summary; an entry without one is always given whole), and
## those named in [param heard] in full, up to
## [constant MENTIONED_MAX_CHARS]. [param heard] is what was said, newest
## first. The NPC's own village and its places are left out until they come
## up: the village section describes the one and names the others.
static func prompt_text(npc: Dictionary, world: WorldDataScript, heard: PackedStringArray = []) -> String:
	var home := str(world.village_of(npc).get("id", ""))
	var known := entries_at(npc, world, COMMON)
	if home != "":
		known.erase(world.lore_entries.get(home, {}))
	var full := {}
	var used := 0
	for entry in mentioned(known, heard):
		var length := str(entry.text).length()
		if used + length <= MENTIONED_MAX_CHARS:
			used += length
			full[entry.id] = true
	var lines := PackedStringArray()
	for entry in known:
		if full.has(entry.id):
			lines.append("- %s: %s" % [entry.name, entry.text])
		elif home == "" or entry.get("village", "") != home:
			lines.append("- %s: %s" % [entry.name, entry.get("summary", entry.text)])
	return "\n".join(lines)


## The names of the scopes [param npc] knows in depth, in its sheet's order.
static func deep_scope_names(npc: Dictionary, world: WorldDataScript) -> PackedStringArray:
	var names := PackedStringArray()
	var held: Dictionary = npc.get("scopes", {})
	for id in held:
		if held[id] == DEEP:
			names.append(str(world.scopes.get(id, {}).get("name", id)))
	return names


## Whether [param word] is in [param text] (see [method find_word]).
static func has_word(text: String, word: String) -> bool:
	return find_word(text, word) != -1


## Where [param word] first is in [param text], in any case, with no letter
## or digit right before or after it; -1 when it is not.
static func find_word(text: String, word: String) -> int:
	if word == "":
		return -1
	var at := text.findn(word)
	while at != -1:
		var end := at + word.length()
		if (at == 0 or not _is_word_char(text[at - 1])) and (end >= text.length() or not _is_word_char(text[end])):
			return at
		at = text.findn(word, at + 1)
	return -1


## [param entry_name] without a leading "the".
static func without_article(entry_name: String) -> String:
	return entry_name.substr(4) if entry_name.to_lower().begins_with("the ") else entry_name


static func _is_word_char(c: String) -> bool:
	return c.to_upper() != c.to_lower() or c.is_valid_int() or c == "_"
