class_name NpcNews
extends RefCounted
## What an NPC's prompt says of what has happened (WorldEvents): the events
## that matter most to it, as far as [constant MAX_CHARS] goes
## (docs/DESIGN.md, "World events"). All static.
##
## What the NPC saw itself is given as it was. What it was told it tells in a
## version of its own (NpcHearsay), kept in its memory; the prompt never has
## the plain facts then. Who did it is not part of that version: it is always
## the engine's own words, and only when the NPC knows.
##
## Light news (below [constant MIN_TELLING_WEIGHT]) is not worth a request for
## each NPC who hears it: it is passed on in the engine's plain words.

## The most events a prompt has.
const MAX_EVENTS := 4
## The most characters of them, the line breaks included. The prompt shows as
## much less of the NPC's talks with the player
## (NpcPromptBuilder.MEMORY_RECENT_CHARS).
const MAX_CHARS := 600
## The least an event weighs for an NPC to tell it in a version of its own.
const MIN_TELLING_WEIGHT := 30.0


## The body of the events section of [param npc_id]'s prompt, the event that
## matters most first; "" when there is none. [param tellings] are the NPC's
## (NpcMemory.tellings_by_id). An event it was told of and has no telling of
## yet is left out.
static func prompt_text(npc_id: String, events: WorldEvents, tellings: Dictionary) -> String:
	var lines := PackedStringArray()
	for event in _chosen(npc_id, events, tellings):
		if not _needs_telling(event, npc_id) or tellings.has(telling_id(event)):
			lines.append(_line(event, npc_id, events, str(tellings.get(telling_id(event), ""))))
	return "\n".join(lines)


## Sees to it that the NPC of [param npc_sheet] has its telling of every
## event its prompt would have, one after the other, with
## [method NpcHearsay.telling_of]; no request is made for those it has. Stops
## at the first that fails: the provider is likely out of reach, and the next
## call tries again. Must be awaited.
static func prepare(npc_sheet: Dictionary, events: WorldEvents, memory: NpcMemory, provider: AiProvider,
		timeout_sec := 0.0) -> void:
	var npc_id := str(npc_sheet.id)
	var told := {}
	while true:
		# Asked again after each one: a short telling leaves room for another.
		var left := _chosen(npc_id, events, memory.tellings_by_id()).filter(func(event: Dictionary) -> bool:
			return _needs_telling(event, npc_id) and not told.has(event.id))
		if left.is_empty():
			return
		var event: Dictionary = left[0]
		told[event.id] = true
		if await NpcHearsay.telling_of(telling_id(event), events.title(event),
				events.describe(event) + " (Who did it is told apart: say nothing about that.)",
				npc_sheet, memory, provider, timeout_sec) == "":
			return


## The id an NPC keeps its telling of [param event] under.
static func telling_id(event: Dictionary) -> String:
	return "event:%s" % event.id


## The events that fit in [param npc_id]'s prompt, the one that matters most
## first. One it has no telling of yet takes the room of the longest.
static func _chosen(npc_id: String, events: WorldEvents, tellings: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var used := 0
	for event in events.known_to(npc_id):
		var telling := str(tellings.get(telling_id(event), "T".repeat(NpcMemory.MAX_TELLING_CHARS)))
		var length := _line(event, npc_id, events, telling).length() + 1
		if result.size() < MAX_EVENTS and used + length <= MAX_CHARS:
			used += length
			result.append(event)
	return result


## Whether [param npc_id] knows [param event] only as a telling of its own.
static func _needs_telling(event: Dictionary, npc_id: String) -> bool:
	return WorldEvents.knowledge_of(event, npc_id).how != WorldEvents.WITNESS and event.weight >= MIN_TELLING_WEIGHT


static func _line(event: Dictionary, npc_id: String, events: WorldEvents, telling: String) -> String:
	var known := WorldEvents.knowledge_of(event, npc_id)
	var when := "day %d" % (floori(event.at / 24.0) + 1)
	if not _needs_telling(event, npc_id):
		telling = events.describe(event)
	var what := ""
	match known.how:
		WorldEvents.WITNESS:
			what = "%s, first-hand: %s" % [when, events.describe(event, npc_id)]
		WorldEvents.RUMOUR:
			what = "%s, a rumour from %s: %s" % [when, events.person(known.get("source", "")), telling]
		_:
			what = "%s, told by %s: %s" % [when, events.person(known.get("source", "")), telling]
	return "- %s %s" % [what, _who(event, npc_id, events)]


static func _who(event: Dictionary, npc_id: String, events: WorldEvents) -> String:
	if event.actor == npc_id:
		return "You did it."
	if not WorldEvents.knows_who(event, npc_id):
		return "You do not know who did it."
	return "%s did it." % ("The player you are talking to" if event.actor == WorldEvents.PLAYER
			else events.person(event.actor))
