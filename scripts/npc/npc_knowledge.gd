class_name NpcKnowledge
extends RefCounted
## What an NPC knows of the world: which lore entries (WorldData.lore_entries)
## are in its scopes, how well it knows them, and which of them its prompt
## carries this turn (docs/design/knowledge.md, "Knowledge scopes"). All static.
##
## An entry belongs to one or more scopes; an NPC's sheet holds scopes, each
## at a depth ([code]"scopes": {"mossbrook": "common", "smithing": "deep"}[/code]).
## An entry in none of them is unknown to the NPC, and never in its prompt,
## so a prompt does not grow with the parts of the world its NPC has no
## scope in.

const WorldDataScript := preload("res://scripts/world/world_data.gd")

## In the prompt: in brief always, in full when it comes up.
const COMMON := "common"
## Known thoroughly, but not in the prompt: the prompt names the topics
## ([method deep_topics_text]), and the NPC reaches one with a lookup
## ([method find_topic]).
const DEEP := "deep"
## Known by hearsay only: when it comes up, the prompt has the NPC's own
## telling of it ([method hearsay_text]), never the entry's text.
const RUMOUR := "rumour"
## The most characters of full entry texts, and of tellings of rumours, one
## prompt carries because they came up; the newest mentions go first, and the
## others stay in brief (a rumour stays out). At least
## WorldData.LORE_TEXT_MAX, so that any one entry fits.
const MENTIONED_MAX_CHARS := 500
## The most characters of topic names one deep scope lists in the prompt; a
## lookup finds the topics left out by name all the same.
const DEEP_TOPICS_MAX_CHARS := 120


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
## [param used] characters of that cap are taken already (by the text the
## NPC looked up this turn).
## [param tellings] are the NPC's tellings of its rumours
## (NpcMemory.tellings_by_id), which take from the cap too.
static func prompt_text(npc: Dictionary, world: WorldDataScript, heard: PackedStringArray = [],
		used := 0, tellings := {}) -> String:
	var home := str(world.village_of(npc).get("id", ""))
	var known := _common_but_home(npc, world)
	var full := came_up(npc, world, heard, used, tellings)
	var lines := PackedStringArray()
	for entry in known:
		if full.has(entry):
			lines.append("- %s: %s" % [entry.name, entry.text])
		elif home == "" or entry.get("village", "") != home:
			lines.append("- %s: %s" % [entry.name, entry.get("summary", entry.text)])
	return "\n".join(lines)


## [param npc]'s common entries without its own village, which has a section
## of its own in the prompt.
static func _common_but_home(npc: Dictionary, world: WorldDataScript) -> Array[Dictionary]:
	var home := str(world.village_of(npc).get("id", ""))
	var known := entries_at(npc, world, COMMON)
	if home != "":
		known.erase(world.lore_entries.get(home, {}))
	return known


## The common and rumour entries [param npc]'s prompt gives more than a brief
## of: those named in [param heard], the newest mention first, as far as
## [constant MENTIONED_MAX_CHARS] goes. A common entry takes its text's
## length, a rumour that of its telling in [param tellings], or of the
## longest one while the NPC has none yet. For the other parameters see
## [method prompt_text].
static func came_up(npc: Dictionary, world: WorldDataScript, heard: PackedStringArray, used := 0,
		tellings := {}) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry in mentioned(_common_but_home(npc, world) + entries_at(npc, world, RUMOUR), heard):
		var length := str(entry.text).length()
		if depth_of(npc, entry) == RUMOUR:
			var id := telling_id(entry)
			length = str(tellings[id]).length() if tellings.has(id) else NpcMemory.MAX_TELLING_CHARS
		if used + length <= MENTIONED_MAX_CHARS:
			used += length
			result.append(entry)
	return result


## The hearsay section of [param npc]'s prompt: its tellings of the rumour
## entries that came up, one a line; one it has no telling of is left out.
## The parameters are those of [method prompt_text].
static func hearsay_text(npc: Dictionary, world: WorldDataScript, heard: PackedStringArray, used := 0,
		tellings := {}) -> String:
	var lines := PackedStringArray()
	for entry in rumours_that_came_up(npc, world, heard, used, tellings):
		if tellings.has(telling_id(entry)):
			lines.append("- %s: %s" % [entry.name, tellings[telling_id(entry)]])
	return "\n".join(lines)


## The rumour entries that came up (see [method came_up]), whether
## [param npc] has a telling of them yet or not.
static func rumours_that_came_up(npc: Dictionary, world: WorldDataScript, heard: PackedStringArray,
		used := 0, tellings := {}) -> Array[Dictionary]:
	return came_up(npc, world, heard, used, tellings).filter(func(entry: Dictionary) -> bool:
		return depth_of(npc, entry) == RUMOUR)


## The id an NPC keeps its telling of [param entry] under (NpcHearsay).
static func telling_id(entry: Dictionary) -> String:
	return "lore:%s" % entry.id


## What [param npc] knows in depth, a line per scope in its sheet's order,
## with the topics it can look up ("You know smithing in depth. Topics to
## look up: iron and steel, tempering."): those named in [param heard] first,
## up to [constant DEEP_TOPICS_MAX_CHARS].
static func deep_topics_text(npc: Dictionary, world: WorldDataScript,
		heard: PackedStringArray = []) -> PackedStringArray:
	var deep := entries_at(npc, world, DEEP)
	var ordered := mentioned(deep, heard)
	for entry in deep:
		if not ordered.has(entry):
			ordered.append(entry)
	var lines := PackedStringArray()
	var held: Dictionary = npc.get("scopes", {})
	for id in held:
		if held[id] != DEEP:
			continue
		var topics := ""
		for entry in ordered:
			if not id in entry.scopes:
				continue
			var longer := topics + (", " if topics != "" else "") + without_article(str(entry.name))
			if longer.length() <= DEEP_TOPICS_MAX_CHARS:
				topics = longer
		lines.append("You know %s in depth.%s" % [world.scopes.get(id, {}).get("name", id),
				" Topics to look up: %s." % topics if topics != "" else ""])
	return lines


## The entry [param npc] finds when it looks up [param topic]: an entry it
## knows at deep or common depth, by its id, or else the first one
## [param topic] names ([method mentioned]), the deep ones first. {} when
## there is none.
static func find_topic(npc: Dictionary, world: WorldDataScript, topic: String) -> Dictionary:
	var known := entries_at(npc, world, DEEP) + entries_at(npc, world, COMMON)
	for entry in known:
		if entry.id == topic.strip_edges():
			return entry
	for depth: String in [DEEP, COMMON]:
		var named := mentioned(entries_at(npc, world, depth), [topic])
		if not named.is_empty():
			return named[0]
	return {}


## "" when [param npc] can look up [param topic] ([method find_topic]),
## otherwise why not.
static func topic_error(npc: Dictionary, world: WorldDataScript, topic: String) -> String:
	if not find_topic(npc, world, topic).is_empty():
		return ""
	var by_rumour := entries_at(npc, world, RUMOUR)
	if not mentioned(by_rumour, [topic]).is_empty() \
			or by_rumour.any(func(entry: Dictionary) -> bool: return entry.id == topic.strip_edges()):
		return "%s knows \"%s\" only by hearsay" % [npc.get("name", "the NPC"), topic]
	return "%s knows nothing in depth of \"%s\"" % [npc.get("name", "the NPC"), topic]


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
