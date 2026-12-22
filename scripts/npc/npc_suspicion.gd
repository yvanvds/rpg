class_name NpcSuspicion
extends RefCounted
## How far an NPC suspects the player of something that happened
## (docs/design/law.md, "Suspicion"), and what it does about it. All static:
## what it goes by is in the event log (WorldEvents), with the NPC's knowledge
## of each event.
##
## Suspicion goes from 0 to [constant CERTAIN], per NPC and per event
## ([method of]). An NPC that saw the player do it is certain, and no words
## change that. Any other goes by its evidence ([method evidence]), moved up or
## down by what the player says: a reply may carry a
## [code]suspicion_delta[/code], [code]{"event": event id, "delta": number}[/code],
## which the engine checks ([method problem]) and bounds ([method change]).
##
## From [constant REFUSE_TRADE] on the NPC gives the player nothing, unless it
## is forced to (NpcBrain drops its give_item). From [constant CONFRONT] on it
## brings the matter up the next time they talk ([method matter]), and reports
## it ([method report]) unless it was threatened into silence. A report is an
## event of its own that nobody is told of; it waits for whoever keeps the law.
## What the player has paid for where the NPC lives (WorldEvents.atone) it does
## none of this over.

# --- The numbers: first guesses ----------------------------------------------

## The suspicion of an NPC that saw who it was.
const CERTAIN := 100
## What the evidence adds: the stolen goods seen on the player; being told that
## it was them, by someone in the village or as a rumour from another; their
## looks fitting the description, at best; having been seen near there, clearly
## or (at best, as far as the looks fit) dimly; a bad name in the village.
const FOUND := 75.0
const TOLD_WHO := 60.0
const RUMOUR_WHO := 40.0
const LOOKS := 40.0
const SIGHTING := 15.0
const BAD_NAME := 10.0
## How far one reply moves the suspicion, and how far all talk about one event
## does.
const MAX_DELTA := 20
const MAX_TALK := 50
## From here on the NPC does not trade with the player, and from here on it
## confronts and reports them.
const REFUSE_TRADE := 50
const CONFRONT := 75
## Lighter matters than this (WorldEvents' weight) are not worth suspecting
## anyone of.
const MIN_WEIGHT := 30.0

# -----------------------------------------------------------------------------

## The suspicion in words, the strongest first: the least of each.
const LEVELS: Array[Dictionary] = [
	{"from": CONFRONT, "text": "You are all but sure it was the player."},
	{"from": REFUSE_TRADE, "text": "You suspect the player, but have no proof."},
	{"from": 25, "text": "You half suspect the player, but are not sure."},
	{"from": 1, "text": "You barely suspect the player."},
]
## What the prompt says of the reply's suspicion_delta, while there is a matter
## it can be about.
const REPLY_TEXT := "- \"suspicion_delta\": only when they answer for a matter that has its id in brackets: " \
		+ "{\"event\": \"<id>\", \"delta\": -%d to %d}, down if their account is plausible and fits what you " \
		% [MAX_DELTA, MAX_DELTA] + "know, up if it is clumsy or contradicts it."


# --- How strong it is --------------------------------------------------------


## How far [param npc_id] suspects the player of [param event] now, from 0 to
## [constant CERTAIN].
static func of(event: Dictionary, npc_id: String, events: WorldEvents) -> int:
	if is_open(event, npc_id):
		var talk := float(WorldEvents.knowledge_of(event, npc_id).get("talk", 0.0))
		return clampi(roundi(evidence(event, npc_id, events) + talk), 0, CERTAIN - 1)
	var saw_the_player: bool = _matters(event) and event.actor == WorldEvents.PLAYER \
			and WorldEvents.knows_who(event, npc_id)
	return CERTAIN if saw_the_player else 0


## Whether [param npc_id] knows of [param event] and may still be brought to
## suspect the player of it, or not to: it did not see who it was, nor was it
## told of anyone else.
static func is_open(event: Dictionary, npc_id: String) -> bool:
	if not _matters(event) or not WorldEvents.knows(event, npc_id) or event.actor == npc_id:
		return false
	return not WorldEvents.knows_who(event, npc_id) or (event.actor == WorldEvents.PLAYER
			and WorldEvents.knowledge_of(event, npc_id).has("who_source"))


## What [param npc_id]'s evidence against the player in [param event] adds up
## to, before any talk of it.
static func evidence(event: Dictionary, npc_id: String, events: WorldEvents) -> float:
	var known := WorldEvents.knowledge_of(event, npc_id)
	var total := 0.0
	if known.has("who_at"):
		total += RUMOUR_WHO if known.how == WorldEvents.RUMOUR else TOLD_WHO
	if known.has("found"):
		total += FOUND
	if known.has("looks_at"):
		total += LOOKS * float(known.get("looks_fit", 0.0))
	var seen := events.sighting_of(event, npc_id)
	if seen.get("clear", false):
		total += SIGHTING
	elif not seen.is_empty() and not known.has("looks_at"):
		# With a description too, it is likely the same figure seen once more.
		total += SIGHTING * float(known.get("sighting_fit", 0.0))
	if events.has_bad_name(npc_id):
		total += BAD_NAME
	return total


static func _matters(event: Dictionary) -> bool:
	return event.weight >= MIN_WEIGHT and not WorldEvents.is_good(event.kind) and WorldEvents.is_deed(event.kind)


## [param npc_id] sees that the player has these [param looks] now, and compares
## them with what it knows of whoever did something. It keeps the best fit it
## has seen: changing clothes afterwards does not undo it.
static func note_looks(npc_id: String, looks: String, events: WorldEvents) -> void:
	for event in events.events:
		if not is_open(event, npc_id) or events.now() > WorldEvents.fades_at(event):
			continue
		var known := WorldEvents.knowledge_of(event, npc_id)
		if known.has("looks_at"):
			_keep_fit(known, "looks_fit", str(event.get("looks", "")), looks)
		var seen := events.sighting_of(event, npc_id)
		if not seen.is_empty() and not seen.clear:
			_keep_fit(known, "sighting_fit", seen.looks, looks)


static func _keep_fit(known: Dictionary, key: String, seen: String, looks: String) -> void:
	var fit := NpcPromptBuilder.looks_fit(seen, WorldEvents.cut_looks(looks))
	if fit > float(known.get(key, 0.0)):
		known[key] = fit


# --- Talk --------------------------------------------------------------------


## Why [param value] cannot be a reply's suspicion_delta from
## [param npc_id], or "".
static func problem(value: Variant, npc_id: String, events: WorldEvents) -> String:
	if not value is Dictionary:
		return "it must be an object, got %s" % JSON.stringify(value)
	if not value.get("event") is String:
		return "\"event\" must be an event's id, got %s" % JSON.stringify(value.get("event"))
	var delta: Variant = value.get("delta")
	if not (delta is int or delta is float) or not is_finite(delta):
		return "\"delta\" must be a number, got %s" % JSON.stringify(delta)
	var event := events.get_event(_event_id(value))
	if event.is_empty() or not WorldEvents.knows(event, npc_id):
		return "%s knows of no event \"%s\"" % [events.person(npc_id), value.event]
	if not is_open(event, npc_id):
		return "%s does not wonder who did \"%s\"" % [events.person(npc_id), value.event]
	return ""


## The suspicion_delta in [param value], which [method problem] has nothing
## against, rounded and bounded: [code]{"event": event id, "delta": int}[/code].
static func read(value: Dictionary) -> Dictionary:
	return {"event": _event_id(value), "delta": clampi(roundi(float(value.delta)), -MAX_DELTA, MAX_DELTA)}


## The id in [param value], without the brackets the prompt has it in.
static func _event_id(value: Dictionary) -> String:
	return value.event.strip_edges().trim_prefix("[").trim_suffix("]")


## Moves [param npc_id]'s suspicion in [param event] by [param delta] (at most
## [constant MAX_DELTA]), as far as talk goes ([constant MAX_TALK]). Returns
## how far it moved.
static func change(event: Dictionary, npc_id: String, delta: int, events: WorldEvents) -> int:
	if not is_open(event, npc_id):
		return 0
	var before := of(event, npc_id, events)
	var known := WorldEvents.knowledge_of(event, npc_id)
	var basis := evidence(event, npc_id, events)
	# Counted from where the suspicion is, so that words are never lost beyond
	# the ends of the scale.
	var talk := clampf(before + clampi(delta, -MAX_DELTA, MAX_DELTA), 0.0, CERTAIN - 1) - basis
	known["talk"] = clampf(talk, -MAX_TALK, MAX_TALK)
	if of(event, npc_id, events) < CONFRONT:
		known.erase("confronted")
	return of(event, npc_id, events) - before


# --- What the NPC does -------------------------------------------------------


## What [param npc_id] suspects the player of by at least [param least], the
## strongest suspicion first, as long as it matters to it
## (WorldEvents.known_to) and they have not paid for it.
static func suspected(npc_id: String, events: WorldEvents, least := 1) -> Array[Dictionary]:
	var strength := {}
	var result: Array[Dictionary] = []
	var order := {}
	for event in events.known_to(npc_id):
		if events.is_atoned(event, npc_id):
			continue
		strength[event.id] = of(event, npc_id, events)
		order[event.id] = order.size()
		if strength[event.id] >= least:
			result.append(event)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return strength[a.id] > strength[b.id] or (strength[a.id] == strength[b.id] and order[a.id] < order[b.id]))
	return result


## Why [param npc_id] gives the player nothing, or "" when it does.
static func trade_refusal(npc_id: String, events: WorldEvents) -> String:
	var why := suspected(npc_id, events, REFUSE_TRADE)
	return "%s suspects the player of %s, and does not trade with them" % [events.person(npc_id),
			events.title(why[0])] if not why.is_empty() else ""


## The event [param npc_id] is to bring up with the player before anything
## else, or {}. It does so once ([method confronted]), and again only when talk
## had lowered its suspicion and it has come back. A threat still hanging over it
## (WorldEvents.hold) it leaves for the next time.
static func matter(npc_id: String, events: WorldEvents) -> Dictionary:
	for event in suspected(npc_id, events, CONFRONT):
		if not WorldEvents.knowledge_of(event, npc_id).has("confronted") and not event.get("held", false):
			return event
	return {}


## [param npc_id] has brought [param event] up with the player.
static func confronted(event: Dictionary, npc_id: String) -> void:
	WorldEvents.knowledge_of(event, npc_id)["confronted"] = true


## The player pressed [param npc_id], which tells [param whom] (one of
## NpcConduct.TELLS): that goes for what it suspects them of too.
static func set_tells(npc_id: String, whom: String, events: WorldEvents) -> void:
	for event in suspected(npc_id, events, REFUSE_TRADE):
		events.set_tells(event, npc_id, whom)


## Has [param npc_id] report the player for all it is sure enough of, once for
## each event: unless the news of it is still held back, or the NPC does not
## tell everyone of it (it is too afraid). Returns the reports, events of the
## kind [constant WorldEvents.REPORT] ("about" says of what) that no NPC knows
## of yet.
static func report(npc_id: String, events: WorldEvents) -> Array[Dictionary]:
	var reports: Array[Dictionary] = []
	if events.is_dead(npc_id):
		return reports
	for event in suspected(npc_id, events, CONFRONT):
		var known := WorldEvents.knowledge_of(event, npc_id)
		if known.has("reported") or known.has("tells") or event.get("held", false):
			continue
		var made := events.record_report(npc_id, event, of(event, npc_id, events), reasons(event, npc_id, events))
		if not made.is_empty():
			known["reported"] = made.id
			reports.append(made)
	return reports


# --- In words ----------------------------------------------------------------


## What [param npc_id]'s prompt says of its suspicion in [param event]; "" when
## it has nothing against the player, or is certain.
static func text(event: Dictionary, npc_id: String, events: WorldEvents) -> String:
	if not is_open(event, npc_id):
		return ""
	var strength := of(event, npc_id, events)
	for level in LEVELS:
		if strength >= level.from:
			return level.text
	return "You no longer suspect the player." if evidence(event, npc_id, events) >= 1.0 else ""


## What [param npc_id]'s prompt says of how it deals with the player for what it
## suspects them of; "" for nothing out of the ordinary. With [param barred] the
## law forbids it to trade with them, and the prompt says that already.
static func situation_text(npc_id: String, events: WorldEvents, barred := false) -> String:
	var why := suspected(npc_id, events, REFUSE_TRADE)
	if why.is_empty():
		return ""
	var to_raise := matter(npc_id, events)
	var refusal := "You will not trade with them or give them anything, unless forced, because of %s."
	if to_raise.is_empty():
		return refusal % events.title(why[0], npc_id) if not barred else ""
	var raise := "Before anything else, bring up %s and ask them to answer for it." % events.title(to_raise, npc_id)
	return raise if barred else "%s %s" % [raise, refusal % "that"]


## What [param npc_id] has against the player in [param event], for a report:
## "has the stolen Iron sword; was seen near there around then".
static func reasons(event: Dictionary, npc_id: String, events: WorldEvents) -> String:
	if not is_open(event, npc_id):
		return "was seen doing it"
	var known := WorldEvents.knowledge_of(event, npc_id)
	var parts := PackedStringArray()
	if known.has("found"):
		parts.append("has the stolen %s" % known.found)
	if known.has("who_source"):
		parts.append("did it, says %s" % events.person(known.who_source))
	if known.has("looks_at") and known.get("looks_fit", 0.0) >= NpcPromptBuilder.LOOKS_ALIKE:
		parts.append("looks like whoever did it")
	var seen := events.sighting_of(event, npc_id)
	if seen.get("clear", false):
		parts.append("was seen near there around then")
	elif not seen.is_empty() and not known.has("looks_at") and known.get("sighting_fit", 0.0) >= NpcPromptBuilder.LOOKS_ALIKE:
		parts.append("looks like someone seen near there around then")
	if events.has_bad_name(npc_id):
		parts.append("has a bad name")
	return "; ".join(parts)
