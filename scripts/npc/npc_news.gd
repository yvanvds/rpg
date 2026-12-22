class_name NpcNews
extends RefCounted
## What an NPC's prompt says of what has happened (WorldEvents): the events
## that matter most to it, as far as [constant MAX_CHARS] goes
## (docs/design/knowledge.md, "World events"). All static.
##
## What the NPC saw itself is given as it was. What it was told it tells in a
## version of its own (NpcHearsay), kept in its memory; the prompt never has
## the plain facts then, but for one: that someone was killed may get lost in a
## telling, so the engine adds that they are dead (WorldEvents.outcome). Who
## did it is not part of that version either: it is always
## the engine's own words, and only when the NPC knows. When it does not, the
## evidence it has follows: what they looked like, whether it saw the player
## near there, and stolen goods it has seen on them. Then comes how far it
## suspects the player (NpcSuspicion.text), and the event's id in brackets, which
## a reply's suspicion_delta names.
##
## Light news (below [constant MIN_TELLING_WEIGHT]) is not worth a request for
## each NPC who hears it: it is passed on in the engine's plain words.

## The most events a prompt has.
const MAX_EVENTS := 4
## The most characters of them, the line breaks included. The prompt shows as
## much less of the NPC's talks with the player
## (NpcPromptBuilder.MEMORY_RECENT_CHARS).
const MAX_CHARS := 600
## The most characters of who did it, the evidence and the suspicion in one
## event's line: with them, even the longest telling fits in
## [constant MAX_CHARS].
const WHO_MAX_CHARS := 257
## With less room than this, what they looked like is left out.
const MIN_LOOKS_CHARS := 20
## The least an event weighs for an NPC to tell it in a version of its own.
const MIN_TELLING_WEIGHT := 30.0


## The body of the events section of [param npc_id]'s prompt, the event that
## matters most first; "" when there is none. [param tellings] are the NPC's
## (NpcMemory.tellings_by_id). An event it was told of and has no telling of
## yet is left out. [param first] is the event that must be there when the NPC
## knows of it, faded or not (what a hearing is about); {} for none.
static func prompt_text(npc_id: String, events: WorldEvents, tellings: Dictionary, first := {}) -> String:
	var lines := PackedStringArray()
	for event in _chosen(npc_id, events, tellings, first):
		if not _needs_telling(event, npc_id) or tellings.has(telling_id(event)):
			lines.append(_line(event, npc_id, events, str(tellings.get(telling_id(event), ""))))
	return "\n".join(lines)


## Sees to it that the NPC of [param npc_sheet] has its telling of every
## event its prompt would have, one after the other, with
## [method NpcHearsay.telling_of]; no request is made for those it has. Stops
## at the first that fails: the provider is likely out of reach, and the next
## call tries again. Must be awaited.
static func prepare(npc_sheet: Dictionary, events: WorldEvents, memory: NpcMemory, provider: AiProvider,
		timeout_sec := 0.0, first := {}) -> void:
	var npc_id := str(npc_sheet.id)
	var told := {}
	while true:
		# Asked again after each one: a short telling leaves room for another.
		var left := _chosen(npc_id, events, memory.tellings_by_id(), first).filter(func(event: Dictionary) -> bool:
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
## first, after [param first] ([method prompt_text]). One it has no telling of yet
## takes the room of the longest.
static func _chosen(npc_id: String, events: WorldEvents, tellings: Dictionary, first := {}) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var used := 0
	var known := events.known_to(npc_id)
	# What the NPC is to bring up must be there.
	var matter := first if not first.is_empty() and first.known.has(npc_id) else NpcSuspicion.matter(npc_id, events)
	if not matter.is_empty():
		known.erase(matter)
		known.push_front(matter)
	for event in known:
		var telling := str(tellings.get(telling_id(event), "T".repeat(NpcMemory.MAX_TELLING_CHARS)))
		var length := _line(event, npc_id, events, telling).length() + 1
		if result.size() < MAX_EVENTS and used + length <= MAX_CHARS:
			used += length
			result.append(event)
	return result


## Whether [param npc_id] knows [param event] only as a telling of its own.
static func _needs_telling(event: Dictionary, npc_id: String) -> bool:
	return WorldEvents.knowledge_of(event, npc_id).how in [WorldEvents.TOLD, WorldEvents.RUMOUR] \
			and event.weight >= MIN_TELLING_WEIGHT


static func _line(event: Dictionary, npc_id: String, events: WorldEvents, telling: String) -> String:
	var known := WorldEvents.knowledge_of(event, npc_id)
	var when := "day %d" % (floori(event.at / 24.0) + 1)
	if not _needs_telling(event, npc_id):
		telling = events.describe(event)
	elif events.outcome(event) != "":
		telling += " " + events.outcome(event)
	var what := ""
	if known.how == WorldEvents.HEARD:
		return "- %s: You heard something going on at %s. You saw nothing, and do not know what it was." % [
				when, events.where(event)]
	match known.how:
		WorldEvents.WITNESS:
			what = "%s, first-hand: %s" % [when, events.describe(event, npc_id)]
		WorldEvents.RUMOUR:
			what = "%s, a rumour from %s: %s" % [when, events.person(known.get("source", "")), telling]
		_:
			what = "%s, told by %s: %s" % [when, events.person(known.get("source", "")), telling]
	return "- %s %s" % [what, _who(event, npc_id, events)] if WorldEvents.is_deed(event.kind) else "- " + what


static func _who(event: Dictionary, npc_id: String, events: WorldEvents) -> String:
	if event.actor == npc_id:
		return "You did it."
	var known := WorldEvents.knowledge_of(event, npc_id)
	var open := NpcSuspicion.is_open(event, npc_id)
	var text := "You do not know who did it."
	if WorldEvents.knows_who(event, npc_id):
		text = "%s did it" % ("The player you are talking to" if event.actor == WorldEvents.PLAYER
				else events.person(event.actor))
		# Somebody's word against the player's.
		text += ", says %s." % events.person(known.who_source) if open else "."
	var after := PackedStringArray()
	if open:
		after.append(NpcSuspicion.text(event, npc_id, events))
	if known.has("reported"):
		after.append("You have reported it.")
	if events.is_atoned(event, npc_id):
		after.append("They have paid for it.")
	if open:
		after.append("[%s]" % event.id)
	var end := ""
	for part in after:
		end += " " + part if part != "" else ""
	if open or not WorldEvents.knows_who(event, npc_id):
		text += _evidence(event, npc_id, events, WHO_MAX_CHARS - text.length() - end.length())
	return text + end


## What [param npc_id], who did not see who did [param event], has to go by, in
## at most [param room] characters; "" for nothing. What is cut to fit is how
## they looked, and then that it saw the player near there.
static func _evidence(event: Dictionary, npc_id: String, events: WorldEvents, room: int) -> String:
	var known := WorldEvents.knowledge_of(event, npc_id)
	var text := ""
	if known.has("found"):
		text += " The player you are talking to has the stolen %s." % known.found
	var seen := events.sighting_of(event, npc_id)
	var sighting := " Around then you saw the player you are talking to near there."
	if seen.get("clear", false) and text.length() + sighting.length() <= room:
		text += sighting
	var looks := str(event.get("looks", "")) if known.has("looks_at") else ""
	var intro := " Whoever did it was seen: "
	var fit := float(known.get("looks_fit", 0.0))
	if looks == "" and not seen.is_empty() and not seen.clear:
		looks = seen.looks
		intro = " Around then you saw someone near there: "
		fit = float(known.get("sighting_fit", 0.0))
	if looks != "" and not WorldEvents.knows_who(event, npc_id):
		var alike := " The player looks like that." if fit >= NpcPromptBuilder.LOOKS_ALIKE else ""
		room -= text.length() + intro.length() + alike.length()
		if room >= MIN_LOOKS_CHARS:
			text += intro + (looks if looks.length() <= room else looks.left(room - 1) + "…") + alike
	return text
