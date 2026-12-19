class_name WorldEvents
extends RefCounted
## What has happened in the world, and which NPC knows of it
## (docs/DESIGN.md, "World events"). Owned by the engine: the model never
## writes an event, it only reacts to the ones its NPC knows of (NpcNews).
##
## [codeblock]
## # Marta saw it clearly; Elowen only heard it, and does not know who it was.
## events.record("theft", WorldEvents.PLAYER, "brannoc", "smithy", {"marta": true, "elowen": false})
## events.advance()  # The news goes round as game time passes.
## [/codeblock]
##
## That something happened and who did it are separate facts: an NPC may know
## the first without the second, and passes on only what it knows.
##
## [b]Spread.[/b] [method advance] (the village calls it every game hour)
## carries the news from each NPC who knows to the others: first to those it
## is tied to (the sheets' [code]relationships.ties[/code]), then to the rest
## of its village, then, when it is grave enough, to the neighbouring
## villages as a rumour (the [code]neighbours[/code] of a village). How far
## it has got depends only on the game time, not on how often
## [method advance] is called.
##
## An event:
## [code]{"id": String, "kind": String, "actor": id, "target": id, "place": id,
## "at": float, "weight": float, "detail": String, "known": {npc id: knowledge}}[/code].
## An NPC's knowledge of it:
## [code]{"how": WITNESS, TOLD or RUMOUR, "at": float, "source": npc id,
## "who_at": float, "who_source": npc id}[/code]; "source" only when it was
## told, "who_at" only when it knows who did it, and "who_source" only when it
## was told that. Every "at" is in game hours since day 1, 00:00.

const WorldDataScript := preload("res://scripts/world/world_data.gd")

## Emitted when [param npc_id] hears of [param event], or of who did it,
## from someone else.
signal learned(event: Dictionary, npc_id: String)

## The player's id, as an actor or a target.
const PLAYER := "player"

## How an NPC knows of an event: first-hand, from someone in its village, or
## from another village.
const WITNESS := "witness"
const TOLD := "told"
const RUMOUR := "rumour"

# --- The numbers: first guesses ----------------------------------------------

## The kinds of event: how heavy one is (1 to [constant MAX_WEIGHT]) unless
## it is recorded with a weight of its own, what happened to its target, and
## what it is called.
const KINDS := {
	"killing": {"weight": 100.0, "happened": "killed", "called": "the killing of %s"},
	"extortion": {"weight": 50.0, "happened": "forced by threats to hand something over",
			"called": "the extortion of %s"},
	"theft": {"weight": 40.0, "happened": "robbed", "called": "the theft from %s"},
	"threat": {"weight": 30.0, "happened": "threatened", "called": "the threat to %s"},
	"insult": {"weight": 10.0, "happened": "insulted", "called": "the insult to %s"},
}
const MAX_WEIGHT := 100.0
## How many game hours news of the heaviest event takes from one NPC to
## another: to one it is tied to, to one in the same village, and to one in a
## neighbouring village. Lighter news takes longer, by the square root: an
## insult (10) about three times as long.
const TIED_HOURS := 3.0
const VILLAGE_HOURS := 8.0
const NEIGHBOUR_HOURS := 72.0
## Lighter news than this never leaves its village.
const NEIGHBOUR_MIN_WEIGHT := 30.0
## An event matters half as much after this many days for each point of
## weight: a killing after 14 days, an insult after a day and a half.
const HALF_LIFE_DAYS_PER_WEIGHT := 0.14
## An event that matters less than this to an NPC has faded: it is out of its
## prompt, and no longer passed on.
const FADED := 5.0
## How much more or less an event matters to an NPC it happened to, to one
## tied to those involved, to one who knows them, and to anyone else.
const CARE_SELF := 3.0
const CARE_TIED := 2.0
const CARE_KNOWN := 1.0
const CARE_STRANGER := 0.5

# -----------------------------------------------------------------------------

## Every event, oldest first. None is ever dropped.
var events: Array[Dictionary] = []

var _world: WorldDataScript
## The GameClock or a stand-in with "day" and "hour".
var _clock: Object
var _next_number := 1


## Call before anything else.
func setup(world: WorldDataScript, clock: Object) -> void:
	_world = world
	_clock = clock


## Records that [param actor] did [param kind] (one of [constant KINDS]) to
## [param target] at [param place], now. The actor and the target are NPC ids
## or [constant PLAYER]. [param witnesses] are the NPCs who know of it
## first-hand, each with whether it knows who did it:
## [code]{npc id: bool}[/code]. The target is not one unless it is listed.
## [param weight] over 0 replaces the kind's, and [param detail] is a sentence
## on what exactly happened; it must not say who did it. Returns the event,
## or {} (with an error) when something in it does not exist.
func record(kind: String, actor: String, target: String, place: String, witnesses := {}, weight := 0.0,
		detail := "") -> Dictionary:
	var event := {
		"id": "event_%d" % _next_number, "kind": kind, "actor": actor, "target": target, "place": place,
		"at": now(), "weight": clampf(weight, 1.0, MAX_WEIGHT) if weight > 0.0 \
				else float(KINDS.get(kind, {}).get("weight", 1.0)),
		"detail": detail, "known": {},
	}
	var problem := _problem(event)
	for npc_id in witnesses:
		if problem == "" and not _world.npcs.has(npc_id):
			problem = "unknown witness \"%s\"" % npc_id
	if problem != "":
		push_error("WorldEvents: not recorded: " + problem)
		return {}
	_next_number += 1
	events.append(event)
	for npc_id in witnesses:
		add_witness(event, npc_id, witnesses[npc_id])
	return event


## Makes [param npc_id] know of [param event] first-hand from now on (it was
## there, or found out for itself), and, with [param knows_who], who did it.
func add_witness(event: Dictionary, npc_id: String, knows_who: bool) -> void:
	var known: Dictionary = event.known.get_or_add(npc_id, {"how": WITNESS, "at": now()})
	if knows_who and not known.has("who_at"):
		known["who_at"] = now()


## The event [param id], or {}.
func get_event(id: String) -> Dictionary:
	for event in events:
		if event.id == id:
			return event
	return {}


## What [param npc_id] knows of [param event] (see the class description), or
## {} when it has not heard of it.
static func knowledge_of(event: Dictionary, npc_id: String) -> Dictionary:
	return event.known.get(npc_id, {})


static func knows_who(event: Dictionary, npc_id: String) -> bool:
	return knowledge_of(event, npc_id).has("who_at")


## The game time, in hours since day 1, 00:00.
func now() -> float:
	return (int(_clock.day) - 1) * 24.0 + float(_clock.hour) if _clock != null else 0.0


# --- What matters to an NPC --------------------------------------------------


## The events [param npc_id] knows of that have not faded for it, the one
## that matters most first.
func known_to(npc_id: String) -> Array[Dictionary]:
	var scores := {}
	var result: Array[Dictionary] = []
	for event in events:
		if event.known.has(npc_id):
			scores[event.id] = score(event, npc_id)
			if scores[event.id] >= FADED:
				result.append(event)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return scores[a.id] > scores[b.id] or (scores[a.id] == scores[b.id] and a.at > b.at))
	return result


## How much [param event] matters to [param npc_id] now: its weight, how long
## ago it was, and how close the NPC is to those involved (to the actor only
## if it knows who that is).
func score(event: Dictionary, npc_id: String) -> float:
	var care := _care(npc_id, event.target)
	if knows_who(event, npc_id):
		care = maxf(care, _care(npc_id, event.actor))
	return event.weight * care * pow(0.5, maxf(now() - event.at, 0.0) / _half_life_hours(event))


func _care(npc_id: String, other: String) -> float:
	if npc_id == other:
		return CARE_SELF
	if _tied(npc_id, other):
		return CARE_TIED
	if other == PLAYER:
		return CARE_STRANGER
	var relations: Dictionary = _world.get_npc(npc_id).get("relationships", {}).get("npcs", {})
	return CARE_KNOWN if relations.has(other) or _village(npc_id) == _village(other) else CARE_STRANGER


static func _half_life_hours(event: Dictionary) -> float:
	return event.weight * HALF_LIFE_DAYS_PER_WEIGHT * 24.0


## When [param event] has faded for someone who merely knows those involved:
## nobody passes it on any more.
static func fades_at(event: Dictionary) -> float:
	return event.at + _half_life_hours(event) * maxf(log(event.weight / FADED) / log(2.0), 0.0)


# --- Spread ------------------------------------------------------------------


## Passes the news on as far as it has got by now.
func advance() -> void:
	for event in events:
		var until := minf(now(), fades_at(event))
		# One hop at a time, the earliest first: whoever hears it tells others.
		while true:
			var next := _next_hop(event, until)
			if next.is_empty():
				break
			var known: Dictionary = event.known.get_or_add(next.to,
					{"how": next.how, "at": next.at, "source": next.from})
			if next.who:
				known["who_at"] = next.at
				known["who_source"] = next.from
			learned.emit(event, next.to)


## The first time up to [param until] that somebody hears of [param event],
## or of who did it, from somebody who knows:
## [code]{"from", "to": npc ids, "at": float, "how": String, "who": bool}[/code].
## {} when there is none.
func _next_hop(event: Dictionary, until: float) -> Dictionary:
	var next := {}
	for from: String in event.known:
		var teller: Dictionary = event.known[from]
		for to: String in _world.npcs:
			var listener := knowledge_of(event, to)
			# Nobody is told of their own deed, nor told twice.
			if to == from or to == event.actor or listener.has("who_at"):
				continue
			if not listener.is_empty() and not teller.has("who_at"):
				continue
			var hours := _hours_between(from, to, event.weight)
			var at: float = teller.at + hours
			if not listener.is_empty():
				at = maxf(teller.who_at + hours, listener.at)
			if at > until or at >= next.get("at", INF) or at > minf(_died_at(from), _died_at(to)):
				continue
			next = {"from": from, "to": to, "at": at, "who": teller.get("who_at", INF) <= at,
					"how": RUMOUR if teller.how == RUMOUR or _village(from) != _village(to) else TOLD}
	return next


## How many game hours news of [param weight] takes from one NPC to another;
## INF when it does not get there.
func _hours_between(from: String, to: String, weight: float) -> float:
	var slower := sqrt(MAX_WEIGHT / weight)
	if _village(from) == _village(to):
		return (TIED_HOURS if _tied(from, to) else VILLAGE_HOURS) * slower
	if weight >= NEIGHBOUR_MIN_WEIGHT and (_tied(from, to) or _neighbours(_village(from), _village(to))):
		return NEIGHBOUR_HOURS * slower
	return INF


## Whether either sheet names the other as kin or a close friend.
func _tied(a: String, b: String) -> bool:
	return _ties(a).has(b) or _ties(b).has(a)


func _ties(npc_id: String) -> Dictionary:
	return _world.get_npc(npc_id).get("relationships", {}).get("ties", {})


func _village(npc_id: String) -> String:
	return str(_world.village_of(_world.get_npc(npc_id)).get("id", ""))


func _neighbours(a: String, b: String) -> bool:
	return b in _world.get_village(a).get("neighbours", []) or a in _world.get_village(b).get("neighbours", [])


## When [param npc_id] was killed, or INF: the dead neither tell nor hear.
func _died_at(npc_id: String) -> float:
	for event in events:
		if event.kind == "killing" and event.target == npc_id:
			return event.at
	return INF


# --- In words ----------------------------------------------------------------


## What happened, and where, without who did it: "Brannoc Ironvein was killed
## at Brannoc's smithy." For [param npc_id], when given, it is "You were ..."
## if it happened to that NPC.
func describe(event: Dictionary, npc_id := "") -> String:
	var itself: bool = npc_id != "" and event.target == npc_id
	var text := "%s %s %s at %s." % ["You" if itself else _sentence_start(person(event.target)),
			"were" if itself else "was", KINDS[event.kind].happened, _place_name(event.place)]
	return text if event.detail == "" else "%s %s" % [text, event.detail]


## What [param event] is called: "the killing of Brannoc Ironvein".
func title(event: Dictionary) -> String:
	return KINDS[event.kind].called % person(event.target)


## The name of the NPC [param id], or "the player".
func person(id: String) -> String:
	return "the player" if id == PLAYER else NpcPromptBuilder.npc_display_name(_world.get_npc(id))


func _place_name(id: String) -> String:
	var place := _world.get_place(id)
	return str((place if not place.is_empty() else _world.get_village(id)).get("name", id))


static func _sentence_start(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


# --- Saving ------------------------------------------------------------------


## The events for a save: [code]{"next_number": int, "events": [event]}[/code].
func to_dict() -> Dictionary:
	return {"next_number": _next_number, "events": events.duplicate(true)}


## Replaces the events with what [method to_dict] saved. Events that cannot
## be read are skipped, with an error, and so is what NPCs who are no longer
## in the world knew.
func load_dict(data: Dictionary) -> void:
	events.clear()
	_next_number = maxi(int(data.get("next_number", 1)), 1)
	var saved: Variant = data.get("events", [])
	if not saved is Array:
		return
	for entry: Variant in saved:
		if not entry is Dictionary:
			push_error("WorldEvents: skipped a saved event: not an object")
			continue
		var event := {"detail": str(entry.get("detail", "")), "known": {},
				"at": float(entry.get("at", 0.0)), "weight": clampf(float(entry.get("weight", 1.0)), 1.0, MAX_WEIGHT)}
		for key: String in ["id", "kind", "actor", "target", "place"]:
			event[key] = str(entry.get(key, ""))
		var problem := _problem(event)
		if problem != "":
			push_error("WorldEvents: skipped saved event \"%s\": %s" % [event.id, problem])
			continue
		var known: Variant = entry.get("known", {})
		if known is Dictionary:
			for npc_id: String in known:
				if _world.npcs.has(npc_id) and known[npc_id] is Dictionary:
					event.known[npc_id] = _read_knowledge(known[npc_id], event.at)
		events.append(event)


static func _read_knowledge(data: Dictionary, event_at: float) -> Dictionary:
	var known := {"how": str(data.get("how", WITNESS)), "at": float(data.get("at", event_at))}
	for key: String in ["source", "who_source"]:
		if data.has(key):
			known[key] = str(data[key])
	if data.has("who_at"):
		known["who_at"] = float(data.who_at)
	return known


## Why [param event] cannot be, or "".
func _problem(event: Dictionary) -> String:
	if not KINDS.has(event.kind):
		return "unknown kind \"%s\" (expected one of %s)" % [event.kind, ", ".join(KINDS.keys())]
	for role: String in ["actor", "target"]:
		if event[role] != PLAYER and not _world.npcs.has(event[role]):
			return "unknown %s \"%s\"" % [role, event[role]]
	if not _world.places.has(event.place) and not _world.villages.has(event.place):
		return "unknown place \"%s\"" % event.place
	return ""
