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
## [method advance] is called. An event can be held back ([method hold])
## until whoever did it has left, and an NPC may keep it to itself or among
## its friends ([method set_tells]).
##
## An event:
## [code]{"id": String, "kind": String, "actor": id, "target": id, "place": id,
## "at": float, "weight": float, "detail": String, "known": {npc id: knowledge}}[/code].
## An NPC's knowledge of it:
## [code]{"how": WITNESS, TOLD or RUMOUR, "at": float, "source": npc id,
## "who_at": float, "who_source": npc id}[/code]; "source" only when it was
## told, "who_at" only when it knows who did it, and "who_source" only when it
## was told that. Every "at" is in game hours since day 1, 00:00.
## Optional, in an event: "times", when it happened more than once
## ([method repeat]), and "held" and "told_from" ([method hold]). In an
## NPC's knowledge: "tells", when it does not tell everyone.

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

## Whom an NPC tells of an event: nobody, only those it is tied to, or
## everyone, the usual spread.
const TELLS_NO_ONE := "no one"
const TELLS_FRIENDS := "friends"
const TELLS_EVERYONE := "everyone"

# --- The numbers: first guesses ----------------------------------------------

## The kinds of event: how heavy one is (1 to [constant MAX_WEIGHT]) unless
## it is recorded with a weight of its own, what happened to its target, what
## it is called, what people say of someone known for it ("they ..."), and
## whether it speaks for them.
const KINDS := {
	"killing": {"weight": 100.0, "happened": "killed", "called": "the killing of %s", "said": "are a killer"},
	"extortion": {"weight": 50.0, "happened": "pressed with threats to hand something over",
			"called": "the extortion of %s", "said": "threaten folk to get what they want"},
	"theft": {"weight": 40.0, "happened": "robbed", "called": "the theft from %s", "said": "are a thief"},
	"threat": {"weight": 30.0, "happened": "threatened", "called": "the threat to %s", "said": "threaten folk"},
	"insult": {"weight": 10.0, "happened": "insulted", "called": "the insult to %s", "said": "bully folk"},
	"kindness": {"weight": 10.0, "happened": "shown kindness", "called": "the kindness to %s",
			"said": "are good to folk", "good": true},
}
const MAX_WEIGHT := 100.0
## How far off, in metres, what is said can be overheard, through walls too.
const EARSHOT := 12.0
## Someone has a name in a village for what at least this share of those who
## live there know they did, when it weighs at least this much together
## ([method reputation]).
const REPUTATION_SHARE := 0.5
const REPUTATION_MIN_WEIGHT := 20.0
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


## Notes that [param event] happened once more, in the same breath: it stays
## one piece of news, as heavy as the heaviest time.
func repeat(event: Dictionary, weight: float) -> void:
	event["times"] = times(event) + 1
	event.weight = clampf(maxf(event.weight, weight), 1.0, MAX_WEIGHT)


## How often [param event] happened.
static func times(event: Dictionary) -> int:
	return int(event.get("times", 1))


## Keeps anyone from passing [param event] on until [method release]: whoever
## did it is still there.
func hold(event: Dictionary) -> void:
	event["held"] = true


## Lets a held [param event] spread, from now on.
func release(event: Dictionary) -> void:
	event.erase("held")
	event["told_from"] = now()


## Every event that is held back.
func held() -> Array[Dictionary]:
	return events.filter(func(event: Dictionary) -> bool: return event.get("held", false))


## Sets whom [param npc_id], who knows of [param event], tells of it:
## [constant TELLS_NO_ONE], [constant TELLS_FRIENDS] or
## [constant TELLS_EVERYONE].
func set_tells(event: Dictionary, npc_id: String, whom: String) -> void:
	if whom == TELLS_EVERYONE:
		event.known[npc_id].erase("tells")
	else:
		event.known[npc_id]["tells"] = whom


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


# --- What someone is known for -----------------------------------------------


## How often [param actor] did any of [param kinds] to [param target], however
## long ago.
func count(kinds: Array, actor: String, target: String) -> int:
	var total := 0
	for event in events:
		if event.kind in kinds and event.actor == actor and event.target == target:
			total += times(event)
	return total


## What [param actor] is known for in the village [param village_id]: the kind
## of deed that weighs most among those enough of the living there know they
## did (see [constant REPUTATION_SHARE]), or "" for nothing much. Good deeds
## and bad ones are weighed against each other; none of them wears off.
func reputation(village_id: String, actor := PLAYER) -> String:
	var locals := _world.npcs.keys().filter(func(id: String) -> bool:
		return _village(id) == village_id and _died_at(id) == INF)
	var weights := {}
	var balance := 0.0
	for event in events:
		if event.actor != actor or locals.is_empty():
			continue
		var aware := locals.filter(func(id: String) -> bool: return knows_who(event, id)).size()
		if aware >= locals.size() * REPUTATION_SHARE:
			weights[event.kind] = weights.get(event.kind, 0.0) + event.weight
			balance += event.weight if _is_good(event.kind) else -event.weight
	var heaviest := ""
	if absf(balance) >= REPUTATION_MIN_WEIGHT:
		for kind: String in weights:
			if _is_good(kind) == (balance > 0.0) and weights[kind] > weights.get(heaviest, 0.0):
				heaviest = kind
	return heaviest


static func _is_good(kind: String) -> bool:
	return KINDS[kind].get("good", false)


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
	if event.get("held", false):
		return next
	var told_from := float(event.get("told_from", 0.0))
	for from: String in event.known:
		var teller: Dictionary = event.known[from]
		if teller.get("tells") == TELLS_NO_ONE:
			continue
		for to: String in _world.npcs:
			var listener := knowledge_of(event, to)
			# Nobody is told of their own deed, nor told twice.
			if to == from or to == event.actor or listener.has("who_at"):
				continue
			if not listener.is_empty() and not teller.has("who_at"):
				continue
			if teller.get("tells") == TELLS_FRIENDS and not _tied(from, to):
				continue
			var hours := _hours_between(from, to, event.weight)
			var at: float = maxf(teller.at, told_from) + hours
			if not listener.is_empty():
				at = maxf(maxf(teller.who_at, told_from) + hours, listener.at)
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
## if it happened to that NPC. With "(3 times)" when it happened that often.
func describe(event: Dictionary, npc_id := "") -> String:
	var itself: bool = npc_id != "" and event.target == npc_id
	var text := "%s %s %s%s at %s." % ["You" if itself else _sentence_start(person(event.target)),
			"were" if itself else "was", KINDS[event.kind].happened,
			" (%d times)" % times(event) if times(event) > 1 else "", _place_name(event.place)]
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
		if entry.has("times"):
			event["times"] = maxi(int(entry.times), 1)
		if entry.has("told_from"):
			event["told_from"] = float(entry.told_from)
		if entry.get("held") == true:
			event["held"] = true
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
	if data.get("tells") in [TELLS_NO_ONE, TELLS_FRIENDS]:
		known["tells"] = data.tells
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
