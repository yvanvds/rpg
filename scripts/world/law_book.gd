class_name LawBook
extends RefCounted
## The law of each village (docs/design/law.md, "The law"): what NPCs reported
## of the player, what whoever keeps the law there decided, and what the player
## has yet to do about it. Owned by the engine: the model only picks a penalty.
##
## [codeblock]
## law.file_reports()  # Each new report of a crime opens a case, or joins one.
## for case in law.open_cases():
##     await law.decide(case, provider)  # The council picks, the engine applies.
## law.refuses_trade("marta")
## [/codeblock]
##
## A village's "law" (data/places/) names who enforces it, the members who hold
## that authority, what is a crime there and how heavy, and the penalties. Only
## what was done in the village, and reported there, is its business.
##
## A case: [code]{"id": String, "village": id, "about": event id, "reports":
## [event id], "opened": float}[/code], and once it is decided also
## [code]{"penalty": String, "reasons": String, "decided": float, "settled": bool}[/code]
## and, when the player has something to do, "quest", a quest's id, and "heard",
## true, once there was a hearing. There is one
## case for each event in each village; what is reported of it later joins it,
## and does not change the decision.
##
## A penalty is in force until it is settled ([method settle]), which time never
## does: an order by doing what it says; a ban by doing penance, a quest that whoever
## keeps the law offers, or, for the banished, the go-between they plead with
## ([method penance_terms]); being watched by doing any quest for one of those who
## keep the law. Such a quest, but not a penance, is also help to the whole village,
## which its good opinion of the player goes by (WorldEvents.HELP).
##
## The penalties, the mildest first:
## - dismiss: nothing more comes of it;
## - watch: the villagers keep an eye on the player;
## - summon: an order to come to where the authority sits and be heard there
##   (Hearing). What they are for after that ([method pronounce]) makes another
##   penalty, which takes the summons' place;
## - restitution: an order to give what was stolen back to whom it was taken
##   from, or the equivalent;
## - fine: an order to pay the authority. There is no money in the world, so it
##   is paid in goods (the law's "fine");
## - trade_ban: nobody in the village hands the player anything;
## - banish: nor talks with them, but to tell them to leave ([method turns_away]);
## - call_watch: the case goes to the watch of a neighbouring village, which
##   decides it as its own.
## An order is a Quest in the player's journal (QuestLog.impose).

const WorldDataScript := preload("res://scripts/world/world_data.gd")

## Emitted when [param case] is decided and the decision applied.
signal decided(case: Dictionary)
## Emitted when the penalty of [param case], one that the player does not settle by
## an order, is lifted.
signal lifted(case: Dictionary)

const DISMISS := "dismiss"
const WATCH := "watch"
const SUMMON := "summon"
const RESTITUTION := "restitution"
const FINE := "fine"
const TRADE_BAN := "trade_ban"
const BANISH := "banish"
const CALL_WATCH := "call_watch"
## Every penalty a law may use, the mildest first.
const PENALTIES: Array[String] = [DISMISS, WATCH, SUMMON, RESTITUTION, FINE, TRADE_BAN, BANISH, CALL_WATCH]
## Penalties that wait for combat: no law may use them yet.
const RESERVED: Array[String] = ["arrest"]
## The longest reasons kept.
const REASONS_MAX := QuestLog.DESCRIPTION_MAX
## The most earlier cases a request tells of.
const MAX_EARLIER := 3
## The least weight of a crime for which a hearing can end in banishment.
const BANISH_FROM := 80.0
## What a member was for, and what the verdict was, as the player and the village
## hear of it.
const LEANS_TEXT := {Hearing.ACQUIT: "for letting it rest", Hearing.MILD: "for a mild penalty",
		Hearing.HARSH: "for a harsh one"}
const VERDICTS_TEXT := {DISMISS: "they are let off", WATCH: "they are let off, but watched",
		RESTITUTION: "they must make it good", FINE: "they must pay a fine",
		TRADE_BAN: "nobody there may trade with them", BANISH: "they are banished"}

## Every case, oldest first.
var cases: Array[Dictionary] = []

var _world: WorldDataScript
var _events: WorldEvents
var _quests: QuestLog
var _next_number := 1


## Call before anything else.
func setup(world: WorldDataScript, events: WorldEvents, quests: QuestLog) -> void:
	_world = world
	_events = events
	_quests = quests
	_quests.quest_completed.connect(_on_quest_completed)


# --- The profile -------------------------------------------------------------


## The law of the village [param village_id], or {} when nobody enforces one
## there.
func law_of(village_id: String) -> Dictionary:
	var law: Dictionary = _world.get_village(village_id).get("law", {})
	return law if law.get("enforcer", "none") != "none" else {}


## The penalties [param law] can use.
static func penalties_of(law: Dictionary) -> Array[String]:
	var result: Array[String] = []
	result.assign(law.get("penalties", []).filter(func(p: String) -> bool: return p in PENALTIES))
	return result


## The id of a village next to [param village] whose law a watch enforces, or "".
static func watch_near(village: Dictionary, world: WorldDataScript) -> String:
	for id: String in world.villages:
		if id != village.id and world.villages[id].get("law", {}).get("enforcer") == "watch" \
				and (id in village.get("neighbours", []) or village.id in world.villages[id].get("neighbours", [])):
			return id
	return ""


# --- Cases -------------------------------------------------------------------


## Opens a case for what was newly reported, or adds the report to the case
## there is. What is no crime where it was reported, or was done elsewhere,
## comes to nothing.
func file_reports() -> void:
	for report in _events.events:
		if report.kind != WorldEvents.REPORT:
			continue
		var event := _events.get_event(report.get("about", ""))
		if event.is_empty() or _events.village_at(event.place) != report.place \
				or not law_of(report.place).get("crimes", {}).has(event.kind):
			continue
		var case := _case_for(report.place, event.id)
		if case.is_empty():
			_open(report.place, event.id, [report.id])
		elif not report.id in case.reports:
			case.reports.append(report.id)


func _open(village_id: String, event_id: String, reports: Array) -> void:
	cases.append({"id": "case_%d" % _next_number, "village": village_id, "about": event_id, "reports": reports,
			"opened": _events.now()})
	_next_number += 1


func _case_for(village_id: String, event_id: String) -> Dictionary:
	for case in cases:
		if case.village == village_id and case.about == event_id:
			return case
	return {}


## The cases that wait for a decision, oldest first.
func open_cases() -> Array[Dictionary]:
	return cases.filter(func(case: Dictionary) -> bool: return not case.has("penalty"))


## What is in force against the player in the village [param village_id], the
## gravest first.
func in_force(village_id: String) -> Array[Dictionary]:
	var result := cases.filter(func(case: Dictionary) -> bool:
		return case.village == village_id and case.has("penalty") and not case.settled)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return PENALTIES.find(a.penalty) > PENALTIES.find(b.penalty))
	return result


## Whether one of [param penalties] is in force in the village
## [param village_id].
func has_penalty(village_id: String, penalties: Array) -> bool:
	return in_force(village_id).any(func(case: Dictionary) -> bool: return case.penalty in penalties)


## The penalty of [param case] is over and done with. Unless it was a summons, the
## player has paid for what they did (WorldEvents.atone).
func settle(case: Dictionary) -> void:
	case.settled = true
	_quests.drop_penances(case.id)
	if case.penalty != SUMMON:
		_events.atone(_events.get_event(case.about), case.village)
	if case.penalty in [WATCH, TRADE_BAN, BANISH]:
		lifted.emit(case)


func _on_quest_completed(quest: Quest) -> void:
	if quest.is_penance() or quest.is_order():
		for case in cases:
			if not case.get("settled", true) and (case.id == quest.penance or case.get("quest", "") == quest.id):
				settle(case)
		return
	var village := _village(quest.giver)
	if not quest.giver in law_of(village).get("members", []):
		return
	for case in in_force(village):
		if case.penalty == WATCH:
			settle(case)
	_events.record(WorldEvents.HELP, WorldEvents.PLAYER, quest.giver, village, {quest.giver: true}, 0.0,
			"The task: %s." % quest.title)


## The penance [param npc_id], who is at [param place], can offer the player now, for
## the gravest ban in force in its village: [code]{"case": id, "or": what will do
## instead of something to fetch, {"item_id", "count"}, "shunned_by": the ids of the
## NPCs who do not speak with the player}[/code]; {} when there is none to offer, or
## not by that NPC. A trade ban any of those who keep the law can lift; a
## banishment, only the go-between where they hear pleas.
func penance_terms(npc_id: String, place: String) -> Dictionary:
	var village := _village(npc_id)
	var bans := in_force(village).filter(_is_ban)
	if bans.is_empty() or _events.is_dead(npc_id):
		return {}
	var case: Dictionary = bans[0]
	var banished: bool = case.penalty == BANISH
	if not (_hears_pleas(npc_id, place, village) if banished else npc_id in law_of(village).members):
		return {}
	var payment := _payment(law_of(village), _events.get_event(case.about), 1, npc_id)
	return {"case": case.id, "or": {"item_id": payment.item_id, "count": payment.count},
			"shunned_by": _world.npcs.keys().filter(func(id: String) -> bool:
				return banished and id != npc_id and _village(id) == village)}


static func _is_ban(case: Dictionary) -> bool:
	return case.penalty in [TRADE_BAN, BANISH]


# --- The decision ------------------------------------------------------------


## Has whoever keeps the law decide [param case], with one smart-tier request to
## [param provider], and applies what they pick. Returns whether it is decided: a
## request that fails, or a pick the law does not allow, leaves it open. Must be
## awaited.
func decide(case: Dictionary, provider: AiProvider, timeout_sec := 0.0) -> bool:
	if not _waits(case):
		return false
	var law := law_of(case.village)
	var result: AiResult = await provider.request(system_prompt(case), case_text(case), AiProvider.TIER_SMART,
			schema(law), timeout_sec)
	if not _waits(case):
		return false
	var why := problem(result.json, law) if result.ok else result.error
	if why != "":
		push_warning("LawBook: %s is not decided (%s)" % [case.id, why])
		return false
	apply(case, result.json.penalty, result.json.reasons)
	return true


## Whether [param case] still waits for a decision: a save loaded meanwhile has
## cases, and events, of its own.
func _waits(case: Dictionary) -> bool:
	return not case.has("penalty") and cases.any(func(c: Dictionary) -> bool: return is_same(c, case))


## The reply format: one of exactly [param law]'s penalties, with the reasons.
static func schema(law: Dictionary) -> Dictionary:
	return {
		"type": "object",
		"properties": {"penalty": {"type": "string", "enum": penalties_of(law)}, "reasons": {"type": "string"}},
		"required": ["penalty", "reasons"],
		"additionalProperties": false,
	}


## Why [param reply] is no decision under [param law], or "".
static func problem(reply: Variant, law: Dictionary) -> String:
	if not reply is Dictionary or not reply.get("penalty") is String:
		return "it names no penalty"
	if reply.penalty in RESERVED:
		return "\"%s\" is reserved until there is combat" % reply.penalty
	if not reply.penalty in penalties_of(law):
		return "\"%s\" is not one of %s" % [reply.penalty, ", ".join(penalties_of(law))]
	if not reply.get("reasons") is String or reply.reasons.strip_edges() == "":
		return "it gives no reasons"
	return ""


## Puts the decision [param penalty] on [param case] into effect;
## [method problem] has nothing against it.
func apply(case: Dictionary, penalty: String, reasons: String) -> void:
	var law := law_of(case.village)
	var event := _events.get_event(case.about)
	reasons = reasons.strip_edges()
	case["penalty"] = penalty
	case["reasons"] = reasons if reasons.length() <= REASONS_MAX else reasons.left(REASONS_MAX - 1) + "…"
	case["decided"] = _events.now()
	case["settled"] = penalty in [DISMISS, CALL_WATCH]
	case.erase("quest")  # A summons' order is done with.
	match penalty:
		SUMMON:
			_order(case, "A summons over %s" % _events.title(event), [{"type": Quest.HEARING, "place_id": law.seat}])
		RESTITUTION:
			_order(case, "Amends for %s" % _events.title(event), _restitution(law, event))
		FINE:
			_order(case, "A fine for %s" % _events.title(event), [_payment(law, event, 1, law.members[0])])
		CALL_WATCH:
			var watch := watch_near(_world.get_village(case.village), _world)
			if watch != "" and _case_for(watch, case.about).is_empty():
				_open(watch, case.about, case.reports.duplicate())
	decided.emit(case)


func _order(case: Dictionary, title: String, objectives: Array[Dictionary]) -> void:
	var law := law_of(case.village)
	case["quest"] = _quests.impose(law.members[0], law.called, title, case.reasons, objectives).id


## What is to be given back for [param event] to whom it happened, or, when they
## are dead, to whoever keeps the law: each thing that was stolen and is still
## gone, or else its share of the equivalent; where nothing was, all of the
## equivalent.
func _restitution(law: Dictionary, event: Dictionary) -> Array[Dictionary]:
	var to: String = event.target if _world.npcs.has(event.target) and not _events.is_dead(event.target) \
			else law.members[0]
	var objectives: Array[Dictionary] = []
	var gone := WorldEvents.still_gone(event)
	for id: String in gone:
		var equivalent := _payment(law, event, gone.size(), to)
		objectives.append({"type": Quest.FETCH, "item_id": id, "count": mini(gone[id], QuestLog.MAX_FETCH_COUNT),
				"npc_id": to, "or": {"item_id": equivalent.item_id, "count": equivalent.count}})
	if objectives.is_empty():
		objectives.append(_payment(law, event, 1, to))
	return objectives


## One of [param shares] equal parts of what [param event] costs under
## [param law], to be brought to [param to].
func _payment(law: Dictionary, event: Dictionary, shares: int, to: String) -> Dictionary:
	return {"type": Quest.FETCH, "item_id": law.fine.item_id, "npc_id": to,
			"count": clampi(ceili(_weight(law, event) / float(law.fine.weight_each) / shares), 1, QuestLog.MAX_FETCH_COUNT)}


## How heavy [param event] is under [param law]; a watch may be brought a case
## that its own law does not name.
static func _weight(law: Dictionary, event: Dictionary) -> float:
	return float(law.crimes.get(event.kind, event.weight))


## The player gives [param npc_id] one of [param item] by hand. Stolen goods are
## back with their owner (WorldEvents.give_back), and count towards the oldest order
## to make good a theft from that owner that has them brought to [param npc_id].
func give_back(npc_id: String, item: Item) -> void:
	for case in cases:
		if item.owner == "" or case.get("penalty") != RESTITUTION or case.settled:
			continue
		var theft := _events.get_event(case.about)
		if theft.get("target") == item.owner and _quests.count_towards(case.get("quest", ""), npc_id, item.id):
			_events.give_back(npc_id, item, 1, theft)
			return
	_events.give_back(npc_id, item, 1)


# --- The hearing -------------------------------------------------------------


## The cases the player is summoned for and has yet to answer, oldest first.
func summonses() -> Array[Dictionary]:
	return cases.filter(_is_summoned)


func _is_summoned(case: Dictionary) -> bool:
	return case.get("penalty") == SUMMON and not case.settled


## Who hears the player in [param case]: the members who are alive.
func judges(case: Dictionary) -> Array[String]:
	var result: Array[String] = []
	result.assign(law_of(case.village).members.filter(func(id: String) -> bool: return not _events.is_dead(id)))
	return result


## The verdict in [param case] when its judges are for [param leans] (some of
## Hearing.LEANS): the further their average is from acquitting, the further up the
## law's penalties. Those that would not end the matter are left out (another
## summons, handing it to the watch), and for a lighter crime than
## [constant BANISH_FROM] so is banishment.
func verdict_of(case: Dictionary, leans: Array) -> String:
	var law := law_of(case.village)
	var event := _events.get_event(case.about)
	var rungs: Array[String] = [DISMISS]
	for penalty in penalties_of(law):
		if not penalty in [DISMISS, SUMMON, CALL_WATCH] \
				and (penalty != BANISH or _weight(law, event) >= BANISH_FROM):
			rungs.append(penalty)
	rungs.sort_custom(func(a: String, b: String) -> bool: return PENALTIES.find(a) < PENALTIES.find(b))
	var total := 0.0
	for lean: String in leans:
		total += float(Hearing.LEANS.find(lean)) / (Hearing.LEANS.size() - 1)
	var verdict := rungs[roundi(total / leans.size() * (rungs.size() - 1))]
	# Everything is back where it belongs: there is nothing to make good.
	if verdict == RESTITUTION and event.has("taken") and WorldEvents.still_gone(event).is_empty():
		return WATCH if WATCH in rungs else DISMISS
	return verdict


## The hearing of [param case] is over: puts the verdict that [param leans] (judge's
## id -> lean) make into effect, in place of the summons, and records the hearing as
## an event that the judges and [param bystanders] know of. Returns whether it did: a
## save loaded meanwhile has cases of its own.
func pronounce(case: Dictionary, leans: Dictionary, bystanders: Array[String] = []) -> bool:
	if leans.is_empty() or not _is_summoned(case) \
			or not cases.any(func(c: Dictionary) -> bool: return is_same(c, case)):
		return false
	var verdict := verdict_of(case, leans.values())
	var for_what := leans.keys().map(func(id: String) -> String:
		return "%s was %s" % [_events.person(id), LEANS_TEXT[leans[id]]])
	_quests.fulfil(case.get("quest", ""))
	case["heard"] = true
	var judged: Array[String] = []
	judged.assign(leans.keys())
	_events.record_hearing(judged, bystanders, law_of(case.village).seat, "It was about %s. The verdict: %s."
			% [_events.title(_events.get_event(case.about)), VERDICTS_TEXT[verdict]])
	apply(case, verdict, ", ".join(for_what) + ".")
	return true


## What [param case] is about: "the theft from Brannoc Ironvein".
func matter_text(case: Dictionary) -> String:
	return _events.title(_events.get_event(case.about))


## The decision on [param case], as the player is told it at a hearing.
func verdict_text(case: Dictionary) -> String:
	var to_do: Quest = _quests.get_quest(case.get("quest", ""))
	if to_do != null:
		return "%s." % ". ".join(to_do.objectives.map(
				func(o: Dictionary) -> String: return Quest.objective_text(o, _world)))
	var told := notice(case)
	return "%s. %s" % [told.title, petition_text(case.village).replace("Their", "Your")] if case.penalty == BANISH \
			else "%s." % told.title


# --- What the villagers do ---------------------------------------------------


## Why [param npc_id] may not hand the player anything, or "".
func trade_refusal(npc_id: String) -> String:
	var village := _village(npc_id)
	if not has_penalty(village, [TRADE_BAN, BANISH]):
		return ""
	return "%s has forbidden all trade with the player in %s" % [law_of(village).called,
			_world.get_village(village).name]


## Whether [param npc_id], who is at [param place], does not talk with the
## player, who is banished from its village. The go-between hears them out where
## they may plead.
func turns_away(npc_id: String, place: String) -> bool:
	var village := _village(npc_id)
	return has_penalty(village, [BANISH]) and not _hears_pleas(npc_id, place, village)


func _hears_pleas(npc_id: String, place: String, village_id: String) -> bool:
	var petition: Dictionary = law_of(village_id).get("petition", {})
	return petition.get("npc") == npc_id and petition.get("place") == place


## What the prompt of [param npc_id], who is at [param place], says of the
## gravest thing in force against the player in its village; "" for nothing.
func situation_text(npc_id: String, place := "") -> String:
	var village_id := _village(npc_id)
	var standing := in_force(village_id)
	if standing.is_empty():
		return ""
	var case := standing[0]
	var law := law_of(village_id)
	var called: String = law.called
	var keeps_law: bool = npc_id in law.members
	var matter := _events.title(_events.get_event(case.about), npc_id)
	var text := ""
	match case.penalty:
		WATCH:
			text = "has asked everyone to keep an eye on the player, over %s." % matter
			if keeps_law:
				text += " A task done for you would end that."
		SUMMON:
			text = "has summoned the player over %s; they have not come yet." % matter
			if keeps_law:
				text += " They can still answer for it at %s." % _world.get_place(law.seat).name
		RESTITUTION, FINE:
			text = "has ordered the player to make good %s; they have not yet." % matter
			if keeps_law:
				text += " Once they do, it is settled."
		TRADE_BAN:
			text = "has forbidden all trade with the player, for %s: you give them nothing, unless forced. " % matter
			text += "You can lift it: tell them so, and offer_quest a penance: a useful task, no \"reward\"." \
					if keeps_law else penance_text(village_id)
		BANISH:
			text = "has banished the player from %s, for %s. " % [_world.get_village(village_id).name, matter]
			if _hears_pleas(npc_id, place, village_id):
				text += ("Here you may hear them out and, in the name of %s, offer_quest a penance: a useful task, "
						+ "no \"reward\", that needs nobody of the village but you. Once it is done they may "
						+ "come back.") % called
			else:
				text += "You do not talk with them: whatever they say, tell them in a sentence or two to leave. %s" \
						% petition_text(village_id, npc_id)
	return "%s %s" % [WorldEvents.sentence_start(called), text]


## How someone banished from the village [param village_id] can plead to come
## back: "Their only way back is to plead with Elowen Thistlewood at the forest
## edge." For the go-between [param npc_id] itself, "... with you ...".
func petition_text(village_id: String, npc_id := "") -> String:
	var petition: Dictionary = law_of(village_id).get("petition", {})
	if petition.is_empty():
		return ""
	var how := "a letter left"
	if petition.by == "go_between":
		how = "to plead with %s" % ("you" if petition.npc == npc_id else _events.person(petition.npc))
	return "Their only way back is %s at %s." % [how, _world.get_place(petition.place).name]


## Who can lift a trade ban in the village [param village_id]: "They can ask Marta
## Hollyhock or Fizzwick Brassbottom for a penance."
func penance_text(village_id: String) -> String:
	var alive: Array = law_of(village_id).members.filter(func(id: String) -> bool: return not _events.is_dead(id))
	return "They can ask %s for a penance." % " or ".join(alive.map(_events.person)) if not alive.is_empty() else ""


## What the player is told when the penalty of [param case] is lifted, like
## [method notice]; {} when they were never told of it.
func lifted_notice(case: Dictionary) -> Dictionary:
	var village: String = _world.get_village(case.village).name
	var matter := "You have made up for %s." % _events.title(_events.get_event(case.about))
	var left := in_force(case.village).filter(_is_ban)
	if case.penalty == WATCH:
		return {"title": "%s no longer keeps an eye on you" % village, "body": matter} if case.has("heard") else {}
	if not left.is_empty():
		return {"title": "Your penance is done", "body": "%s But there is still another ban: %s." % [matter,
				_lower(notice(left[0]).title)]}
	return {"title": ("You may trade in %s again" if case.penalty == TRADE_BAN else "You may come back to %s") % village,
			"body": matter}


## What the player is told of the decision on [param case]:
## [code]{"title", "body"}[/code], or {} for what they are not told (a
## dismissal, that they are watched; after a hearing they are), and for an order,
## which the journal tells.
func notice(case: Dictionary) -> Dictionary:
	var village: String = _world.get_village(case.village).name
	var matter := "For %s." % _events.title(_events.get_event(case.about))
	match case.penalty:
		DISMISS when case.has("heard"):
			return {"title": "You are free to go", "body": matter}
		WATCH when case.has("heard"):
			return {"title": "You are free to go, but %s will keep an eye on you" % village, "body": matter}
		TRADE_BAN:
			return {"title": "Nobody in %s may trade with you" % village, "body": "%s %s" % [matter,
					penance_text(case.village).replace("They", "You")]}
		BANISH:
			return {"title": "Banished from %s" % village, "body": "%s %s" % [matter,
					petition_text(case.village).replace("Their", "Your")]}
		CALL_WATCH:
			return {"title": "%s has called in the watch" % village, "body": matter}
	return {}


func _village(npc_id: String) -> String:
	return str(_world.village_of(_world.get_npc(npc_id)).get("id", ""))


# --- The request -------------------------------------------------------------


## Who decides [param case], under what law, and what they can do.
func system_prompt(case: Dictionary) -> String:
	var law := law_of(case.village)
	var village := _world.get_village(case.village)
	var event := _events.get_event(case.about)
	var members := PackedStringArray()
	for id: String in law.members:
		var npc := _world.get_npc(id)
		members.append("- %s, %s. %s" % [NpcPromptBuilder.npc_display_name(npc), npc.get("role", ""),
				npc.get("personality", "")])
	var crimes := PackedStringArray()
	for kind: String in law.crimes:
		crimes.append("%s %d" % [kind, int(law.crimes[kind])])
	var means := PackedStringArray()
	for penalty in penalties_of(law):
		means.append("- \"%s\": %s" % [penalty, _penalty_text(penalty, village, event)])
	return """You are %s of %s, in a role-playing game, and you keep the law there. A crime has been reported to \
you, and you decide what to do about the player, a stranger in these parts.

The place: %s

Who you are:
%s

How you keep the law: %s

The crimes here, and how heavy each is (of %d): %s.

What you can do, from the mildest to the harshest:
%s

How to answer: reply with one JSON object and nothing else: {"penalty": "...", "reasons": "..."}
- "penalty": the one thing you do, as written above.
- "reasons": your decision and why, as you give it to the player, with one voice: one or two sentences, at most %d \
characters.

Go only by what is reported. Weigh how heavy the crime is here, how sure it is that the player did it, whether what \
was taken has been given back, and what they did before. What has been made good already needs little more.""" % [
			law.called, village.name, village.description, "\n".join(members), law.manner, int(WorldEvents.MAX_WEIGHT),
			", ".join(crimes), "\n".join(means), REASONS_MAX]


func _penalty_text(penalty: String, village: Dictionary, event: Dictionary) -> String:
	var law: Dictionary = village.law
	match penalty:
		DISMISS:
			return "let the matter rest."
		WATCH:
			return "do nothing yet, but have everyone keep an eye on them."
		SUMMON:
			return "have them come before you at %s and answer for it, when you want to hear them before you judge." \
					% _world.get_place(law.seat).name
		RESTITUTION:
			return "they %s." % " and ".join(_restitution(law, event).map(
					func(o: Dictionary) -> String: return _lower(Quest.objective_text(o, _world))))
		FINE:
			return "they pay you %s." % Quest.things_text(_payment(law, event, 1, law.members[0]), _world)
		TRADE_BAN:
			return "nobody here trades with them any more."
		BANISH:
			return "they must leave and not come back, and nobody here speaks with them."
	return "hand the case to the watch of %s." % _world.get_village(watch_near(village, _world)).get("name", "")


## The case as it has reached whoever decides it: what happened, who reports the
## player for it and why, and what is known of the player. Nothing in it says
## more than the reports do.
func case_text(case: Dictionary) -> String:
	var event := _events.get_event(case.about)
	var lines := PackedStringArray(["What happened (day %d): %s" % [_day(event.at), _events.describe(event)]])
	if event.has("taken"):
		var gone := WorldEvents.still_gone(event)
		lines.append("All that was taken has been given back since." if gone.is_empty() else
				("Nothing of it has been given back." if not WorldEvents.any_returned(event) else
				"Some of it has been given back, not all."))
	lines.append("Who reports the player for it:")
	for id: String in case.reports:
		var report := _events.get_event(id)
		if report.is_empty():
			continue
		var npc := _world.get_npc(report.actor)
		lines.append("- %s, %s%s, is %s. Why: the player %s." % [NpcPromptBuilder.npc_display_name(npc),
				npc.get("role", ""), " (to whom it happened)" if report.actor == event.target else "",
				"certain" if int(report.suspicion) >= NpcSuspicion.CERTAIN else "all but sure, but did not see who did it",
				report.detail])
	var known := NpcConduct.reputation_text(_events, _world.get_village(case.village))
	if known != "":
		lines.append(known)
	var earlier := cases.filter(func(c: Dictionary) -> bool:
		return c.village == case.village and c.has("penalty") and not is_same(c, case))
	if earlier.is_empty():
		lines.append("The player has not come before you until now.")
	for c: Dictionary in earlier.slice(-MAX_EARLIER):
		lines.append("Earlier, for %s (day %d), you decided: %s%s." % [_events.title(_events.get_event(c.about)),
				_day(c.decided), c.penalty, "" if c.penalty == DISMISS else (", which is settled" if c.settled
				else ", which still stands")])
	return "\n".join(lines)


static func _day(at: float) -> int:
	return floori(at / 24.0) + 1


static func _lower(text: String) -> String:
	return text.left(1).to_lower() + text.substr(1)


# --- Saving ------------------------------------------------------------------


## The cases for a save: [code]{"next_number": int, "cases": [case]}[/code].
func to_dict() -> Dictionary:
	return {"next_number": _next_number, "cases": cases.duplicate(true)}


## Replaces the cases with what [method to_dict] saved, once the events are
## loaded. One that cannot be read is skipped, with an error.
func load_dict(data: Dictionary) -> void:
	cases.clear()
	_next_number = maxi(int(data.get("next_number", 1)), 1)
	var saved: Variant = data.get("cases", [])
	if not saved is Array:
		return
	for entry: Variant in saved:
		if not entry is Dictionary or law_of(str(entry.get("village", ""))).is_empty() \
				or _events.get_event(str(entry.get("about", ""))).is_empty() or not entry.get("reports", []) is Array \
				or not entry.get("penalty", DISMISS) in PENALTIES:
			push_error("LawBook: skipped a saved case: %s" % JSON.stringify(entry))
			continue
		var case := {"id": str(entry.get("id", "")), "village": entry.village, "about": entry.about,
				"reports": entry.get("reports", []).map(func(id: Variant) -> String: return str(id)),
				"opened": float(entry.get("opened", 0.0))}
		if entry.has("penalty"):
			case.merge({"penalty": entry.penalty, "reasons": str(entry.get("reasons", "")),
					"decided": float(entry.get("decided", case.opened)), "settled": entry.get("settled") == true})
			if entry.has("quest"):
				case["quest"] = str(entry.quest)
			if entry.get("heard") == true:
				case["heard"] = true
		cases.append(case)
