class_name WorldEvents
extends RefCounted
## What has happened in the world, and which NPC knows of it
## (docs/design/knowledge.md, "World events"). Owned by the engine: the model
## never writes an event, it only reacts to the ones its NPC knows of (NpcNews).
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
## [b]Evidence.[/b] Between knowing and not knowing who did it, an NPC may
## know what they looked like ([method add_looks], passed on like the rest),
## have seen the player near the place around that time
## ([method note_sighting]), or have seen the stolen goods on them
## ([method find_stolen]). None of it says who did it: that is for the NPC to
## make out. Whoever only heard it ([method add_hearer]) does not even know
## what happened, and has nothing to tell.
##
## An event:
## [code]{"id": String, "kind": String, "actor": id, "target": id, "place": id,
## "at": float, "weight": float, "detail": String, "known": {npc id: knowledge}}[/code].
## An NPC's knowledge of it:
## [code]{"how": WITNESS, TOLD, RUMOUR or HEARD, "at": float, "source": npc id,
## "who_at": float, "who_source": npc id}[/code]; "source" only when it was
## told, "who_at" only when it knows who did it, and "who_source" only when it
## was told that. Every "at" is in game hours since day 1, 00:00.
## Optional, in an event: "times", when it happened more than once
## ([method repeat]), "held" and "told_from" ([method hold]), "looks", what
## whoever did it looked like, and, for a theft, "taken",
## [code]{item id: {"name": String, "count": int}}[/code] ([method add_taken]), with
## "returned", how many the owner has back ([method give_back]),
## and "site", [x, y, z], where it can be discovered. In an NPC's knowledge:
## "tells", when it does not tell everyone, "looks_at" and "looks_source", when
## it knows those looks, and "found", the name of a stolen item it has seen on
## the player. NpcSuspicion keeps there what it needs: "looks_fit" and
## "sighting_fit", how well the player fitted the looks (0 to 1), "talk", what
## the player's words did to its suspicion, "confronted", and "reported", the
## id of its report.
##
## A report ([method record_report]) is an event too, from the NPC to whoever
## keeps the law: "about" is the id of the event it reports, "suspicion" how
## sure the NPC was (0 to 100), and "detail" its reasons. No NPC knows of it, so
## it neither spreads nor shows in a prompt.
##
## A hearing ([method record_hearing]) is an event as well, by the first of those who
## judged the player, with the verdict in its "detail". It goes round like light
## news. Neither is a deed ([method is_deed]): nobody is known for it, and nobody
## wonders who did it.
##
## Once the player has paid for an event under the law of a village ([method atone];
## LawBook), the event's "atoned" holds that village's id: who lives there no longer
## refuses them trade or reports them for it.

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
## It heard that something happened, and not what.
const HEARD := "heard"

## The kind of event that is an NPC reporting the player.
const REPORT := "report"
## The kind of event that is the player being heard by those who keep the law.
const HEARING := "hearing"
## The kind of event that is the player doing something for a whole village
## (LawBook: a task for those who keep the law there).
const HELP := "help"

## Whom an NPC tells of an event: nobody, only those it is tied to, or
## everyone, the usual spread.
const TELLS_NO_ONE := "no one"
const TELLS_FRIENDS := "friends"
const TELLS_EVERYONE := "everyone"

# --- The numbers: first guesses ----------------------------------------------

## The kinds of event: how heavy one is (1 to [constant MAX_WEIGHT]) unless
## it is recorded with a weight of its own, what happened to its target, what
## it is called, what people say of someone known for it ("they ..."),
## whether it speaks for them, whether it makes up for a bad name
## ([method reputation]), what is so ever after, which no telling may
## lose ([method outcome]), and whether it is a deed someone did at all
## ([method is_deed]).
const KINDS := {
	"killing": {"weight": 100.0, "happened": "killed", "called": "the killing of %s", "said": "are a killer",
			"outcome": "%s is dead."},
	"extortion": {"weight": 50.0, "happened": "pressed with threats to hand something over",
			"called": "the extortion of %s", "said": "threaten folk to get what they want"},
	"theft": {"weight": 40.0, "happened": "robbed", "called": "the theft from %s", "said": "are a thief"},
	"threat": {"weight": 30.0, "happened": "threatened", "called": "the threat to %s", "said": "threaten folk"},
	"insult": {"weight": 10.0, "happened": "insulted", "called": "the insult to %s", "said": "bully folk"},
	"kindness": {"weight": 10.0, "happened": "shown kindness", "called": "the kindness to %s",
			"said": "are good to folk", "good": true},
	HELP: {"weight": 20.0, "happened": "helped", "called": "the help given to %s",
			"said": "lend the village a hand", "good": true, "mends": true},
	REPORT: {"weight": 10.0, "happened": "reported", "called": "the report on %s", "said": "are reported often",
			"deed": false},
	# Light enough to go round in plain words, and to stay in the village.
	HEARING: {"weight": 25.0, "happened": "heard and judged", "called": "the hearing of %s",
			"said": "are often judged", "deed": false},
}
const MAX_WEIGHT := 100.0
## How far off, in metres, what is said or done can be overheard, through walls
## too.
const EARSHOT := 12.0
## How far off, in metres, an NPC with a free line of sight knows who it sees,
## in enough light.
const CLEAR_SIGHT := 15.0
## How far off it sees what someone looks like, and not who it is: by day, and
## in the dark.
const FAR_SIGHT := 40.0
const DARK_SIGHT := 15.0
## The least daylight (SunCycle.daylight, 0 to 1) that is enough light.
const MIN_LIGHT := 0.3
## How near, in metres, an NPC notices that goods are gone, or that what the
## player wears is stolen.
const NOTICE_RANGE := 5.0
## How near a place, in metres, the player is seen to be at it.
const SIGHTING_RANGE := 12.0
## How many game hours an NPC remembers having seen the player near a place,
## and how long before or after a crime there it still counts.
const SIGHTING_HOURS := 48.0
const SIGHTING_WINDOW_HOURS := 2.0
## What is taken from the same owner at the same place within this many game
## hours is one theft.
const SAME_THEFT_HOURS := 1.0
## How much a noise matters to whoever heard it and does not know what it was.
const HEARD_WEIGHT := 10.0
## The most characters of what whoever did it looked like, and of what was
## taken, that an event says.
const LOOKS_MAX_CHARS := 160
const TAKEN_MAX_CHARS := 80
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
## When NPCs saw the player near a place, the oldest first:
## [code]{"npc": npc id, "place": id, "from": float, "until": float,
## "clear": bool, "looks": String}[/code]; not "clear" when the NPC saw only
## the looks. Kept briefly ([constant SIGHTING_HOURS]).
var sightings: Array[Dictionary] = []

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
	if not knows(event, npc_id):
		event.known[npc_id] = {"how": WITNESS, "at": now()}
	var known: Dictionary = event.known[npc_id]
	if knows_who:
		known.get_or_add("who_at", now())
		known.erase("who_source")  # Better than being told.


## Makes [param npc_id] know of [param event] first-hand, and what whoever did
## it looked like (the event's "looks"), but not who it was.
func add_looks(event: Dictionary, npc_id: String) -> void:
	add_witness(event, npc_id, false)
	event.known[npc_id].get_or_add("looks_at", now())


## Makes [param npc_id] know that something happened where [param event] did,
## and nothing more.
func add_hearer(event: Dictionary, npc_id: String) -> void:
	event.known.get_or_add(npc_id, {"how": HEARD, "at": now()})


## Records that [param npc_id] reports the player for [param event], as
## [param suspicion] sure of it (0 to 100) as it is, for these
## [param reasons]. It is made in the NPC's own village. Returns the report.
func record_report(npc_id: String, event: Dictionary, suspicion: int, reasons: String) -> Dictionary:
	var made := record(REPORT, npc_id, PLAYER, _village(npc_id), {}, 0.0, reasons)
	if not made.is_empty():
		made["about"] = event.id
		made["suspicion"] = suspicion
	return made


## Records that [param judges] (NPC ids) heard and judged the player at
## [param place], as [param detail] tells. They know of it first-hand, and so do the
## [param bystanders]. Returns the event.
func record_hearing(judges: Array[String], bystanders: Array[String], place: String, detail: String) -> Dictionary:
	var witnesses := {}
	for id: String in judges + bystanders:
		witnesses[id] = true
	return record(HEARING, judges[0], PLAYER, place, witnesses, 0.0, detail)


## Adds [param count] of [param item] to what was taken in the theft
## [param event], and says so in its detail.
func add_taken(event: Dictionary, item: Item, count: int) -> void:
	var taken: Dictionary = event.get_or_add("taken", {})
	var entry: Dictionary = taken.get_or_add(item.id, {"name": item.display_name, "count": 0})
	entry.count += count
	var things := PackedStringArray()
	for id: String in taken:
		things.append("%s x%d" % [taken[id].name, taken[id].count])
	event.detail = "Taken: %s." % _cut(", ".join(things), TAKEN_MAX_CHARS)


## The theft by [param actor] from [param target] at [param place] that is
## still going on (see [constant SAME_THEFT_HOURS]), by someone with these
## [param looks], or {}.
func recent_theft(actor: String, target: String, place: String, looks: String) -> Dictionary:
	for i in range(events.size() - 1, -1, -1):
		var event := events[i]
		if event.kind == "theft" and event.actor == actor and event.target == target and event.place == place \
				and event.get("looks", "") == cut_looks(looks) and now() - event.at <= SAME_THEFT_HOURS:
			return event
	return {}


## Notes what whoever did [param event] looked like; see [method add_looks].
func set_looks(event: Dictionary, looks: String) -> void:
	event["looks"] = cut_looks(looks)


## [param looks], as far as an event keeps them.
static func cut_looks(looks: String) -> String:
	return _cut(looks, LOOKS_MAX_CHARS)


## [param npc_id] sees [param item], which belongs to another NPC
## (Item.owner), on the player. The owner, or an NPC who knows of the theft,
## recognises it; the owner learns of the theft by it, if need be.
func find_stolen(npc_id: String, item: Item) -> void:
	for i in range(events.size() - 1, -1, -1):
		var event := events[i]
		if item.owner == "" or event.kind != "theft" or event.target != item.owner \
				or not event.get("taken", {}).has(item.id):
			continue
		if npc_id == item.owner or knows(event, npc_id):
			add_witness(event, npc_id, false)
			event.known[npc_id]["found"] = item.display_name
		return


## [param npc_id] gets [param count] of [param item] from the player. When they
## were stolen from that NPC, they are back where they belong: those of the theft
## [param first], if given, then those of the latest.
func give_back(npc_id: String, item: Item, count: int, first := {}) -> void:
	if item.owner != npc_id:
		return
	var latest := events.duplicate()
	latest.reverse()
	if not first.is_empty():
		latest.push_front(first)
	for event in latest:
		if event.kind != "theft" or event.target != npc_id or not still_gone(event).has(item.id):
			continue
		var back := mini(count, still_gone(event)[item.id])
		var thing: Dictionary = event.taken[item.id]
		thing["returned"] = int(thing.get("returned", 0)) + back
		count -= back
		if count == 0:
			return


## What was taken in [param event] and not given back: item id -> count.
static func still_gone(event: Dictionary) -> Dictionary:
	var gone := {}
	for id: String in event.get("taken", {}):
		var thing: Dictionary = event.taken[id]
		if int(thing.count) > int(thing.get("returned", 0)):
			gone[id] = int(thing.count) - int(thing.get("returned", 0))
	return gone


## The player has paid for [param event] under the law of [param village_id].
func atone(event: Dictionary, village_id: String) -> void:
	var villages: Array = event.get_or_add("atoned", [])
	if not village_id in villages:
		villages.append(village_id)


## Whether the player has paid for [param event] where [param npc_id] lives.
func is_atoned(event: Dictionary, npc_id: String) -> bool:
	return _village(npc_id) in event.get("atoned", [])


## Whether anything that was taken in [param event] was given back.
static func any_returned(event: Dictionary) -> bool:
	return event.get("taken", {}).values().any(func(thing: Dictionary) -> bool: return thing.get("returned", 0) > 0)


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


## Whether [param npc_id] knows what happened, and did not only hear it.
static func knows(event: Dictionary, npc_id: String) -> bool:
	return knowledge_of(event, npc_id).get("how", HEARD) != HEARD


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
	if knowledge_of(event, npc_id).get("how") == HEARD:
		return HEARD_WEIGHT * pow(0.5, maxf(now() - event.at, 0.0) / (HEARD_WEIGHT * HALF_LIFE_DAYS_PER_WEIGHT * 24.0))
	var care := care_for(npc_id, event.target)
	if knows_who(event, npc_id):
		care = maxf(care, care_for(npc_id, event.actor))
	return event.weight * care * pow(0.5, maxf(now() - event.at, 0.0) / _half_life_hours(event))


## How much [param npc_id] cares about [param other]: one of the CARE constants.
func care_for(npc_id: String, other: String) -> float:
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
## did (see [constant REPUTATION_SHARE]), or "" for nothing much. Help given to the
## village is weighed against the bad deeds; kind words count only for someone with
## nothing left to make up for. None of them wears off.
func reputation(village_id: String, actor := PLAYER) -> String:
	var locals := _world.npcs.keys().filter(func(id: String) -> bool:
		return _village(id) == village_id and _died_at(id) == INF)
	var weights := {}
	var balance := 0.0
	var kind_words := 0.0
	for event in events:
		if event.actor != actor or locals.is_empty():
			continue
		var aware := locals.filter(func(id: String) -> bool: return knows_who(event, id)).size()
		if aware >= locals.size() * REPUTATION_SHARE:
			weights[event.kind] = weights.get(event.kind, 0.0) + event.weight
			if is_good(event.kind) and not KINDS[event.kind].get("mends", false):
				kind_words += event.weight
			else:
				balance += event.weight if is_good(event.kind) else -event.weight
	if balance >= 0.0:
		balance += kind_words
	var heaviest := ""
	if absf(balance) >= REPUTATION_MIN_WEIGHT:
		for kind: String in weights:
			if is_good(kind) == (balance > 0.0) and weights[kind] > weights.get(heaviest, 0.0):
				heaviest = kind
	return heaviest


## Whether [param npc_id] lives where the player is known for something bad.
func has_bad_name(npc_id: String) -> bool:
	var kind := reputation(_village(npc_id))
	return kind != "" and not is_good(kind)


static func is_good(kind: String) -> bool:
	return KINDS[kind].get("good", false)


## Whether [param kind] is something someone did, for better or worse, and not
## the law at work.
static func is_deed(kind: String) -> bool:
	return KINDS[kind].get("deed", true)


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
			if not knows(event, next.to):
				event.known[next.to] = {"how": next.how, "at": next.at, "source": next.from}
			var known: Dictionary = event.known[next.to]
			if next.who:
				known["who_at"] = next.at
				known["who_source"] = next.from
			if next.looks:
				known["looks_at"] = next.at
				known["looks_source"] = next.from
			learned.emit(event, next.to)
	_forget_sightings()


## The first time up to [param until] that somebody hears of [param event],
## or of who did it or what they looked like, from somebody who knows:
## [code]{"from", "to": npc ids, "at": float, "how": String, "who": bool,
## "looks": bool}[/code].
## {} when there is none.
func _next_hop(event: Dictionary, until: float) -> Dictionary:
	var next := {}
	if event.get("held", false):
		return next
	var told_from := float(event.get("told_from", 0.0))
	for from: String in event.known:
		var teller: Dictionary = event.known[from]
		if teller.get("tells") == TELLS_NO_ONE or teller.how == HEARD:
			continue
		for to: String in _world.npcs:
			var listener := knowledge_of(event, to) if knows(event, to) else {}
			# Nobody is told of their own deed, nor told twice.
			if to == from or to == event.actor or listener.has("who_at"):
				continue
			var more_at: float = teller.get("who_at", INF)
			if not listener.has("looks_at"):
				more_at = minf(more_at, teller.get("looks_at", INF))
			if not listener.is_empty() and more_at == INF:
				continue
			if teller.get("tells") == TELLS_FRIENDS and not _tied(from, to):
				continue
			var hours := _hours_between(from, to, event.weight)
			var at: float = maxf(teller.at, told_from) + hours
			if not listener.is_empty():
				at = maxf(maxf(more_at, told_from) + hours, listener.at)
			if at > until or at >= next.get("at", INF) or at > minf(_died_at(from), _died_at(to)):
				continue
			next = {"from": from, "to": to, "at": at, "who": teller.get("who_at", INF) <= at,
					"looks": teller.get("looks_at", INF) <= at and not listener.has("looks_at"),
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


## The id of the village that [param place] is in, or is; "" for neither.
func village_at(place: String) -> String:
	return place if _world.villages.has(place) else str(_world.get_place(place).get("village", ""))


func _neighbours(a: String, b: String) -> bool:
	return b in _world.get_village(a).get("neighbours", []) or a in _world.get_village(b).get("neighbours", [])


func is_dead(npc_id: String) -> bool:
	return _died_at(npc_id) != INF


## When [param npc_id] was killed, or INF: the dead neither tell nor hear.
func _died_at(npc_id: String) -> float:
	for event in events:
		if event.kind == "killing" and event.target == npc_id:
			return event.at
	return INF


# --- Who was seen where ------------------------------------------------------


## Notes that [param npc_id] sees the player near [param place] now:
## [param clear] when it sees who it is, else only their [param looks]. Seen
## again within the hour is the same sighting.
func note_sighting(npc_id: String, place: String, clear: bool, looks: String) -> void:
	looks = cut_looks(looks)
	for i in range(sightings.size() - 1, -1, -1):
		var seen := sightings[i]
		if seen.npc == npc_id and seen.place == place and now() - seen.until <= 1.0 \
				and (clear or seen.clear or seen.looks == looks):
			seen.until = now()
			seen.clear = seen.clear or clear
			return
	sightings.append({"npc": npc_id, "place": place, "from": now(), "until": now(), "clear": clear, "looks": looks})


## When [param npc_id] saw the player near the place of [param event], around
## the time it happened (the clear sighting, if there is one), or {}.
func sighting_of(event: Dictionary, npc_id: String) -> Dictionary:
	var found := {}
	for seen in sightings:
		if seen.npc == npc_id and _counts(seen, event) and (found.is_empty() or seen.clear):
			found = seen
	return found


static func _counts(seen: Dictionary, event: Dictionary) -> bool:
	return seen.place == event.place and event.at >= seen.from - SIGHTING_WINDOW_HOURS \
			and event.at <= seen.until + SIGHTING_WINDOW_HOURS


## Drops the old sightings, but for those that count for a theft the NPC has
## heard of by now.
func _forget_sightings() -> void:
	sightings = sightings.filter(func(seen: Dictionary) -> bool:
		return now() - seen.until <= SIGHTING_HOURS or _is_evidence(seen))


## Whether [param seen] counts for a theft its NPC knows of.
func _is_evidence(seen: Dictionary) -> bool:
	for event in events:
		if event.kind == "theft" and now() <= fades_at(event) and knows(event, seen.npc) and _counts(seen, event):
			return true
	return false


# --- In words ----------------------------------------------------------------


## What happened, and where, without who did it: "Brannoc Ironvein was killed
## at Brannoc's smithy." For [param npc_id], when given, it is "You were ..."
## if it happened to that NPC. With "(3 times)" when it happened that often.
func describe(event: Dictionary, npc_id := "") -> String:
	var itself: bool = npc_id != "" and event.target == npc_id
	var text := "%s %s %s%s at %s." % ["You" if itself else sentence_start(person(event.target)),
			"were" if itself else "was", KINDS[event.kind].happened,
			" (%d times)" % times(event) if times(event) > 1 else "", _place_name(event.place)]
	return text if event.detail == "" else "%s %s" % [text, event.detail]


## What [param event] is called: "the killing of Brannoc Ironvein", or, for
## [param npc_id], "the theft from you" if it happened to that NPC.
func title(event: Dictionary, npc_id := "") -> String:
	return KINDS[event.kind].called % ("you" if npc_id != "" and event.target == npc_id else person(event.target))


## What [param event] left behind that everyone who knows of it knows:
## "Brannoc Ironvein is dead.", or "" for nothing.
func outcome(event: Dictionary) -> String:
	var text: String = KINDS[event.kind].get("outcome", "")
	return text if text == "" else text % sentence_start(person(event.target))


## Where [param event] happened: "Brannoc's smithy".
func where(event: Dictionary) -> String:
	return _place_name(event.place)


## The name of the NPC [param id], or "the player".
func person(id: String) -> String:
	return "the player" if id == PLAYER else NpcPromptBuilder.npc_display_name(_world.get_npc(id))


func _place_name(id: String) -> String:
	var place := _world.get_place(id)
	return str((place if not place.is_empty() else _world.get_village(id)).get("name", id))


static func _cut(text: String, limit: int) -> String:
	return text if text.length() <= limit else text.left(limit - 1) + "…"


## [param text] with a capital.
static func sentence_start(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


# --- Saving ------------------------------------------------------------------


## The events for a save:
## [code]{"next_number": int, "events": [event], "sightings": [sighting]}[/code].
func to_dict() -> Dictionary:
	return {"next_number": _next_number, "events": events.duplicate(true), "sightings": sightings.duplicate(true)}


## Replaces the events with what [method to_dict] saved. Events that cannot
## be read are skipped, with an error, and so is what NPCs who are no longer
## in the world knew.
func load_dict(data: Dictionary) -> void:
	events.clear()
	_read_sightings(data.get("sightings", []))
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
		if entry.get("atoned") is Array:
			event["atoned"] = entry.atoned.filter(func(id: Variant) -> bool: return _world.villages.has(id))
		_read_evidence(entry, event)
		if event.kind == REPORT:
			event["about"] = str(entry.get("about", ""))
			event["suspicion"] = int(entry.get("suspicion", 0))
		var known: Variant = entry.get("known", {})
		if known is Dictionary:
			for npc_id: String in known:
				if _world.npcs.has(npc_id) and known[npc_id] is Dictionary:
					event.known[npc_id] = _read_knowledge(known[npc_id], event.at)
		events.append(event)


## Puts the optional "looks", "taken" and "site" of the saved [param entry] in
## [param event], as far as they can be read.
static func _read_evidence(entry: Dictionary, event: Dictionary) -> void:
	if entry.get("looks") is String:
		event["looks"] = cut_looks(entry.looks)
	var site: Variant = entry.get("site")
	if site is Array and site.size() == 3 and site.all(func(v: Variant) -> bool: return v is float or v is int):
		event["site"] = site.map(func(v: Variant) -> float: return float(v))
	if not entry.get("taken") is Dictionary:
		return
	event["taken"] = {}
	for id: String in entry.taken:
		var thing: Variant = entry.taken[id]
		if thing is Dictionary:
			event.taken[id] = {"name": str(thing.get("name", id)), "count": maxi(int(thing.get("count", 1)), 1)}
			if thing.has("returned"):
				event.taken[id]["returned"] = int(thing.returned)


func _read_sightings(saved: Variant) -> void:
	sightings.clear()
	if not saved is Array:
		return
	for entry: Variant in saved:
		if entry is Dictionary and _world.npcs.has(entry.get("npc")) and _world.places.has(entry.get("place")):
			sightings.append({"npc": entry.npc, "place": entry.place, "from": float(entry.get("from", 0.0)),
					"until": float(entry.get("until", 0.0)), "clear": entry.get("clear") == true,
					"looks": str(entry.get("looks", ""))})


static func _read_knowledge(data: Dictionary, event_at: float) -> Dictionary:
	var known := {"how": str(data.get("how", WITNESS)), "at": float(data.get("at", event_at))}
	for key: String in ["source", "who_source", "looks_source", "found", "reported"]:
		if data.has(key):
			known[key] = str(data[key])
	if data.get("tells") in [TELLS_NO_ONE, TELLS_FRIENDS]:
		known["tells"] = data.tells
	for key: String in ["who_at", "looks_at", "looks_fit", "sighting_fit", "talk"]:
		if data.has(key):
			known[key] = float(data[key])
	if data.get("confronted") == true:
		known["confronted"] = true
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
