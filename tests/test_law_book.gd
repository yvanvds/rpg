extends GutTest
## Tests for the law (LawBook) with a FakeAiProvider: which reports become cases,
## what the request for a decision holds, what each penalty does, and that it does
## so only in its own village. The village's side is in test_law_village.gd, and
## the checks of the data in test_world_data.gd.
##
## Ada (at the mill) and Bo (at the inn) live in Hamlet, where Bo is the reeve and
## Ada the go-between. Dov is the captain of the watch in the neighbouring Upton;
## in Farvale, where Gus lives, nobody keeps the law.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const FIXTURE_DIR := "res://tests/fixtures/world/valid"
const PENALTIES: Array = ["dismiss", "watch", "summon", "restitution", "fine", "trade_ban", "banish", "call_watch"]


class Clock:
	extends RefCounted
	var day := 1
	var hour := 8.0


## Whoever is asked stands at [member at], and gives what they have.
class Hooks:
	extends NpcWorldHooks
	var at := "inn"
	var given := 0

	func whereabouts(_npc: Dictionary) -> String:
		return at

	func check_give_item(_npc: Dictionary, _item_id: String, _count: int) -> String:
		return ""

	func apply_give_item(_npc: Dictionary, _item_id: String, count: int) -> void:
		given += count


var _world: WorldDataScript
var _clock: Clock
var _events: WorldEvents
var _pack: Inventory
var _stores := {}
var _quests: QuestLog
var _law: LawBook
var _provider: FakeAiProvider
var _hooks: Hooks


func before_each() -> void:
	_world = autofree(WorldDataScript.new())
	_world.load_dir(FIXTURE_DIR)
	_world.villages.hamlet["neighbours"] = ["upton", "farvale"]
	_world.villages.hamlet["law"] = {"enforcer": "reeve", "called": "the reeve", "manner": "MANNER_MARKER.",
			"members": ["bo"], "seat": "inn", "crimes": {"theft": 40.0, "killing": 100.0, "threat": 30.0},
			"penalties": PENALTIES.duplicate(), "fine": {"item_id": "flour", "weight_each": 10.0},
			"petition": {"by": "go_between", "npc": "ada", "place": "mill"}}
	_add_village("upton", "dov")
	_world.villages.upton["law"] = {"enforcer": "watch", "called": "the watch", "manner": "Strict.", "members": ["dov"],
			"seat": "upton_square", "crimes": {"theft": 60.0}, "penalties": ["dismiss", "fine"],
			"fine": {"item_id": "loaf", "weight_each": 20.0}}
	_add_village("farvale", "gus")
	_world.villages.farvale["law"] = {"enforcer": "none"}
	_clock = Clock.new()
	_events = WorldEvents.new()
	_events.setup(_world, _clock)
	_pack = Inventory.new(24)
	_stores = {}
	for id: String in _world.npcs:
		_stores[id] = Inventory.new()
	_quests = QuestLog.new()
	_quests.setup(_world, _pack, func(id: String) -> Inventory: return _stores[id])
	_quests.item_handed_over.connect(_events.give_back)
	_law = LawBook.new()
	_law.setup(_world, _events, _quests)
	_provider = FakeAiProvider.new()
	add_child_autofree(_provider)
	_hooks = Hooks.new()


func _add_village(id: String, npc_id: String) -> void:
	_world.villages[id] = {"id": id, "name": id.capitalize(), "description": "A village.", "places": []}
	_world.places[id + "_square"] = {"id": id + "_square", "name": "the square of " + id.capitalize(), "village": id,
			"description": "A square."}
	_world.npcs[npc_id] = {"id": npc_id, "name": npc_id.capitalize(), "race": "human", "role": "smith",
			"personality": "Stern.", "relationships": {"npcs": {}, "factions": {}}, "schedule": {"morning": id + "_square"}}


func _loaf() -> Item:
	return Item.from_data(_world, "loaf")


## The player takes [param count] loaves of Ada's at the mill, and Ada, who saw
## it, reports it. Returns the theft.
func _reported_theft(count := 2) -> Dictionary:
	var event := _events.record("theft", WorldEvents.PLAYER, "ada", "mill", {"ada": true})
	_events.add_taken(event, _loaf(), count)
	_pack.add(_loaf().owned_by("ada"), count)
	NpcSuspicion.report("ada", _events)
	_law.file_reports()
	return event


## A reported theft, decided: [param penalty]. Returns the case.
func _decided(penalty: String) -> Dictionary:
	_reported_theft()
	var case := _law.cases[-1]
	_law.apply(case, penalty, "REASONS_MARKER.")
	return case


func _brain(npc_id: String) -> NpcBrain:
	var brain := NpcBrain.new(npc_id, _world, _provider, NpcActionRegistry.create_default(_hooks, null, _world))
	brain.events = _events
	brain.law = _law
	return brain


func _turn(brain: NpcBrain, extra := {}) -> NpcTurnResult:
	_provider.replies.append({"text": JSON.stringify({"speech": "Hm.", "mood": "neutral", "actions": []}.merged(
			extra, true))})
	return await brain.take_turn("Good day.")


func _prompt() -> String:
	return _provider.received[-1].system_prompt


const GIVES := {"actions": [{"type": "give_item", "item_id": "loaf"}]}


# --- Cases -------------------------------------------------------------------


func test_a_report_opens_one_case_for_an_event_and_later_ones_join_it() -> void:
	var event := _reported_theft()
	_law.file_reports()
	assert_eq(_law.cases, [{"id": "case_1", "village": "hamlet", "about": event.id, "reports": ["event_2"],
			"opened": 8.0}] as Array[Dictionary])
	_law.apply(_law.cases[0], "watch", "Hm.")
	_events.add_witness(event, "bo", true)
	NpcSuspicion.report("bo", _events)
	_law.file_reports()
	assert_eq(_law.cases.size(), 1)
	assert_eq([_law.cases[0].reports, _law.cases[0].penalty], [["event_2", "event_3"], "watch"])
	assert_eq(_law.open_cases(), [] as Array[Dictionary], "it is decided once")


func test_only_a_crime_done_where_it_is_reported_is_the_law_s_business() -> void:
	# No crime in Hamlet.
	_events.record("extortion", WorldEvents.PLAYER, "ada", "mill", {"ada": true})
	NpcSuspicion.report("ada", _events)
	# Done in Upton, and reported in Hamlet.
	var away := _events.record("theft", WorldEvents.PLAYER, "dov", "upton_square", {"ada": true})
	NpcSuspicion.report("ada", _events)
	# Nobody keeps the law in Farvale.
	_events.record("theft", WorldEvents.PLAYER, "gus", "farvale_square", {"gus": true})
	NpcSuspicion.report("gus", _events)
	_law.file_reports()
	assert_eq(_events.events.filter(func(e: Dictionary) -> bool: return e.kind == "report").size(), 3)
	assert_eq(_law.cases, [] as Array[Dictionary])
	_events.add_witness(away, "dov", true)
	NpcSuspicion.report("dov", _events)
	_law.file_reports()
	assert_eq(_law.cases.map(func(c: Dictionary) -> String: return c.village), ["upton"])


# --- The decision ------------------------------------------------------------


func test_the_request_offers_exactly_the_profile_s_penalties() -> void:
	_reported_theft()
	_world.villages.hamlet.law.penalties = ["dismiss", "fine", "banish"]
	_provider.replies.append({"text": "{\"penalty\": \"fine\", \"reasons\": \"Pay up.\"}"})
	assert_true(await _law.decide(_law.cases[0], _provider))
	var job := _provider.received[0]
	assert_eq(job.tier, AiProvider.TIER_SMART)
	assert_eq(job.schema.properties.penalty.enum, ["dismiss", "fine", "banish"])
	for penalty: String in PENALTIES:
		assert_eq(job.system_prompt.contains("- \"%s\":" % penalty), penalty in ["dismiss", "fine", "banish"], penalty)
	assert_string_contains(job.system_prompt, "MANNER_MARKER.")
	assert_string_contains(job.system_prompt, "theft 40, killing 100")
	assert_eq(_law.cases[0].penalty, "fine")
	assert_eq(_law.cases[0].reasons, "Pay up.")


func test_the_request_says_what_was_reported_and_no_more() -> void:
	var event := _reported_theft()
	assert_eq(_law.case_text(_law.cases[0]), "\n".join(["What happened (day 1): Ada was robbed at the mill. Taken: %s x2."
			% _loaf().display_name, "Nothing of it has been given back.", "Who reports the player for it:",
			"- Ada, miller (to whom it happened), is certain. Why: the player was seen doing it.",
			"People in Hamlet say they are a thief.",
			"The player has not come before you until now."]).replace("miller", _world.get_npc("ada").role))
	_events.give_back("ada", _loaf().owned_by("ada"), 1)
	assert_string_contains(_law.case_text(_law.cases[0]), "Some of it has been given back, not all.")
	_events.give_back("ada", _loaf().owned_by("ada"), 5)
	assert_string_contains(_law.case_text(_law.cases[0]), "All that was taken has been given back since.")
	assert_eq(event.taken.loaf.returned, 2)

	# Someone who did not see it is no more than sure, and the past counts.
	_law.apply(_law.cases[0], "fine", "Pay.")
	var other := _events.record("theft", WorldEvents.PLAYER, "bo", "inn", {"bo": false})
	_events.add_taken(other, _loaf(), 1)
	_events.find_stolen("bo", _loaf().owned_by("bo"))
	NpcSuspicion.report("bo", _events)
	_law.file_reports()
	var text := _law.case_text(_law.cases[1])
	assert_string_contains(text, "is all but sure, but did not see who did it. Why: the player has the stolen")
	assert_string_contains(text, "Earlier, for the theft from Ada (day 1), you decided: fine, which still stands.")


func test_an_off_list_or_reserved_pick_is_rejected_and_the_case_stays_open() -> void:
	_reported_theft()
	_world.villages.hamlet.law.penalties = ["dismiss", "fine", "arrest"]
	var law := _law.law_of("hamlet")
	assert_eq(LawBook.schema(law).properties.penalty.enum, ["dismiss", "fine"], "reserved, even where the data has it")
	assert_string_contains(LawBook.problem({"penalty": "arrest", "reasons": "So there."}, law), "reserved until there is combat")
	assert_string_contains(LawBook.problem({"penalty": "banish", "reasons": "Out."}, law), "not one of dismiss, fine")
	assert_ne(LawBook.problem({"penalty": "fine", "reasons": " "}, law), "")
	assert_ne(LawBook.problem(null, law), "")
	assert_eq(LawBook.problem({"penalty": "fine", "reasons": "Pay."}, law), "")
	for reply: Dictionary in [{"text": "{\"penalty\": \"arrest\", \"reasons\": \"Chains.\"}"},
			{"text": "{\"penalty\": \"banish\", \"reasons\": \"Out.\"}"}, {"error": "out of reach"}]:
		_provider.replies.append(reply)
		assert_false(await _law.decide(_law.cases[0], _provider))
		assert_false(_law.cases[0].has("penalty"))
	assert_eq(_law.open_cases().size(), 1, "it is tried again")
	assert_eq(_quests.quests().size(), 0)


func test_a_decision_on_a_case_that_is_gone_changes_nothing() -> void:
	_reported_theft()
	var saved := _law.to_dict()
	_provider.replies.append({"text": "{\"penalty\": \"fine\", \"reasons\": \"Pay.\"}", "delay_sec": 0.05})
	_law.load_dict.call_deferred(saved)
	assert_false(await _law.decide(_law.cases[0], _provider))
	assert_eq(_quests.quests().size(), 0)
	assert_eq(_law.open_cases().size(), 1)

	# Nor is one asked about that was gone before its turn came.
	var gone := _law.open_cases()[0]
	_events.load_dict({})
	_law.load_dict({})
	assert_false(await _law.decide(gone, _provider))
	assert_eq(_provider.received.size(), 1)


# --- What each penalty does --------------------------------------------------


func test_dismiss_ends_it_and_watch_is_known_to_the_village() -> void:
	assert_true(_decided("dismiss").settled)
	assert_eq(_law.situation_text("bo"), "")
	var case := _decided("watch")
	assert_false(case.settled)
	assert_eq(_law.situation_text("ada"), "The reeve has asked everyone to keep an eye on the player, over the theft from you.")
	assert_eq(_law.notice(case), {}, "the player is not told")
	assert_eq(_quests.quests().size(), 0)


func test_a_summons_is_an_order_to_come_to_the_seat() -> void:
	watch_signals(_quests)
	var case := _decided("summon")
	var quest := _quests.get_quest(case.quest)
	assert_signal_emitted(_quests, "quest_accepted")
	assert_eq([quest.state, quest.ordered_by, quest.title, quest.description],
			["active", "the reeve", "A summons over the theft from Ada", "REASONS_MARKER."])
	assert_eq(quest.objectives, [{"type": "hearing", "place_id": "inn", "done": false}] as Array[Dictionary])
	assert_string_contains(_law.situation_text("ada"), "has summoned the player over the theft from you; they have not come yet.")
	assert_eq(_quests.pending_visits(), PackedStringArray(), "coming there is not enough")
	assert_eq(_law.summonses(), [case] as Array[Dictionary])
	assert_true(_law.pronounce(case, {"bo": "acquit"}))
	assert_eq(quest.state, "completed")
	assert_true(case.settled)
	assert_eq(_law.situation_text("ada"), "")


func test_restitution_is_the_stolen_goods_or_the_equivalent() -> void:
	var case := _decided("restitution")
	var quest := _quests.get_quest(case.quest)
	assert_eq(Quest.objective_text(quest.objectives[0], _world), "Bring 2 × %s (or 4 × Flour) to Ada" % _loaf().display_name)
	_pack.add(_loaf(), 2)
	assert_eq(_quests.hand_over("bo"), [] as Array[Dictionary])
	assert_eq(_quests.hand_over("ada").size(), 1)
	assert_eq([_pack.get_item("loaf").owner, _pack.count_of("loaf")], ["", 2], "the stolen ones went back")
	assert_eq(WorldEvents.still_gone(_events.get_event(case.about)), {})
	assert_eq([quest.state, case.settled], ["completed", true])

	# The stolen goods are gone: flour will do.
	case = _decided("restitution")
	_pack.clear()
	_pack.add(Item.from_data(_world, "flour"), 3)
	assert_eq(_quests.hand_over("ada"), [] as Array[Dictionary], "not enough")
	_pack.add(Item.from_data(_world, "flour"), 3)
	assert_eq(_quests.hand_over("ada").map(func(h: Dictionary) -> Array: return [h.item.id, h.count]), [["flour", 4]])
	assert_eq([_pack.count_of("flour"), case.settled], [2, true])


func test_stolen_goods_given_back_by_hand_count_towards_the_order() -> void:
	var case := _decided("restitution")
	var quest := _quests.get_quest(case.quest)
	# A later theft of the same thing, with no order yet, is another matter.
	var later := _events.record("theft", WorldEvents.PLAYER, "ada", "mill", {"ada": true})
	_events.add_taken(later, _loaf(), 1)
	_law.give_back("ada", _loaf())
	_law.give_back("bo", _loaf().owned_by("ada"))
	assert_eq(quest.objectives[0].count, 2, "not a loaf of the player's own, nor one given to someone else")

	_law.give_back("ada", _loaf().owned_by("ada"))
	assert_eq(Quest.objective_text(quest.objectives[0], _world), "Bring %s (or 2 × Flour) to Ada" % _loaf().display_name)
	assert_eq([WorldEvents.still_gone(_events.get_event(case.about)), WorldEvents.still_gone(later)],
			[{"loaf": 1}, {"loaf": 1}], "it is the ordered one that is back")
	assert_eq([quest.state, case.settled], ["active", false])

	watch_signals(_quests)
	_law.give_back("ada", _loaf().owned_by("ada"))
	assert_signal_emit_count(_quests, "quest_completed", 1)
	assert_eq([quest.state, case.settled], ["completed", true])
	assert_eq(WorldEvents.still_gone(later), {"loaf": 1})
	_law.give_back("ada", _loaf().owned_by("ada"))
	assert_eq(WorldEvents.still_gone(later), {}, "without an order, it is simply back")


func test_the_rest_of_an_order_can_be_paid_with_its_share_of_the_equivalent() -> void:
	var case := _decided("restitution")
	_law.give_back("ada", _loaf().owned_by("ada"))
	_pack.clear()
	_pack.add(Item.from_data(_world, "flour"), 2)
	assert_eq(_quests.hand_over("ada").map(func(h: Dictionary) -> Array: return [h.item.id, h.count]), [["flour", 2]])
	assert_true(case.settled)


func test_restitution_where_nothing_was_taken_is_all_of_the_equivalent() -> void:
	var event := _events.record("threat", WorldEvents.PLAYER, "ada", "mill", {"ada": true})
	NpcSuspicion.report("ada", _events)
	_law.file_reports()
	_law.apply(_law.cases[0], "restitution", "Make it good.")
	assert_eq(Quest.objective_text(_quests.quests()[0].objectives[0], _world), "Bring 3 × Flour to Ada")
	# What the dead are owed goes to whoever keeps the law.
	_events.record("killing", "bo", "ada", "mill")
	_law.cases.clear()
	_law.cases.append({"id": "case_2", "village": "hamlet", "about": event.id, "reports": [], "opened": 8.0})
	_law.apply(_law.cases[0], "restitution", "Make it good.")
	assert_eq(_quests.quests()[-1].objectives[0].npc_id, "bo")


func test_a_fine_is_paid_in_goods_to_the_authority() -> void:
	var case := _decided("fine")
	var quest := _quests.get_quest(case.quest)
	assert_eq(Quest.objective_text(quest.objectives[0], _world), "Bring 4 × Flour to Bo")
	assert_string_contains(_law.situation_text("ada"), "has ordered the player to make good the theft from you")
	_pack.add(Item.from_data(_world, "flour"), 4)
	_quests.hand_over("bo")
	assert_eq([_pack.count_of("flour"), _stores.bo.count_of("flour")], [0, 4])
	assert_eq([quest.state, case.settled], ["completed", true])


func test_an_order_is_not_one_of_its_giver_s_quests() -> void:
	var case := _decided("fine")
	assert_null(_quests.active_quest_from("bo"), "he can still offer one")
	assert_string_contains(_quests.check_complete("bo", case.quest), "is an order of the reeve")
	assert_eq(_quests.prompt_text("bo"), "- The order of the reeve has the player bring you 4 flour.")


func test_a_trade_ban_holds_in_its_village_until_it_is_settled() -> void:
	var case := _decided("trade_ban")
	var turn := await _turn(_brain("bo"), GIVES)
	assert_eq(turn.accepted, [] as Array[Dictionary])
	assert_string_contains(turn.rejected[0].reason, "the reeve has forbidden all trade with the player in Hamlet")
	assert_string_contains(_prompt(), "The reeve has forbidden all trade with the player, for the theft from Ada")
	assert_false(turn.sent_away, "he still talks")
	assert_eq(_law.notice(case), {"title": "Nobody in Hamlet may trade with you", "body": "For the theft from Ada. "
			+ "You can ask Bo for a penance."})

	# Elsewhere nobody cares.
	turn = await _turn(_brain("dov"), GIVES)
	assert_eq(turn.accepted.size(), 1)
	assert_false(_prompt().contains("forbidden"))

	# Who is threatened hands over what it likes.
	turn = await _turn(_brain("bo"), GIVES.merged({"conduct": {"kind": "extortion"}}))
	assert_eq(turn.accepted.size(), 1)

	_clock.day = 400
	assert_ne(_law.trade_refusal("bo"), "", "time does not lift it")
	_law.settle(case)
	assert_eq(_law.trade_refusal("bo"), "")


func test_the_banished_are_told_to_leave_except_where_they_may_plead() -> void:
	var case := _decided("banish")
	var turn := await _turn(_brain("bo"), {"actions": [{"type": "walk_to", "target": "mill"},
			{"type": "lookup", "topic": "millstones"}, {"type": "refuse", "reason": "banished"}]})
	assert_true(turn.sent_away)
	assert_eq(turn.accepted, [{"type": "refuse", "reason": "banished"}] as Array[Dictionary])
	assert_eq(_provider.received.size(), 1, "nothing is looked up")
	assert_string_contains(_prompt(), "The reeve has banished the player from Hamlet, for the theft from Ada. You do not "
			+ "talk with them: whatever they say, tell them in a sentence or two to leave. Their only way back is to "
			+ "plead with Ada at the mill.")
	assert_false(_prompt().contains("\"type\": \"give_item\""))
	assert_string_contains(_prompt(), "\"type\": \"end_conversation\"")

	# The go-between hears them out at the mill, and nowhere else.
	turn = await _turn(_brain("ada"))
	assert_true(turn.sent_away)
	assert_string_contains(_prompt(), "plead with you at the mill.")
	_hooks.at = "mill"
	turn = await _turn(_brain("ada"), GIVES)
	assert_false(turn.sent_away)
	assert_string_contains(_prompt(), "Here you may hear them out and, in the name of the reeve, offer_quest a penance")
	assert_eq(turn.accepted, [] as Array[Dictionary], "but does not trade")

	turn = await _turn(_brain("dov"), GIVES)
	assert_false(turn.sent_away, "only Hamlet is closed to them")
	assert_eq(turn.accepted.size(), 1)
	assert_string_contains(_law.notice(case).body, "Your only way back is to plead with Ada at the mill.")
	_law.settle(case)
	assert_false(_law.turns_away("bo", "inn"))


func test_calling_the_watch_hands_the_case_to_the_neighbours() -> void:
	var case := _decided("call_watch")
	assert_true(case.settled, "Hamlet is done with it")
	assert_eq(_law.open_cases().map(func(c: Dictionary) -> Array: return [c.village, c.about, c.reports]),
			[["upton", case.about, case.reports]])
	_provider.replies.append({"text": "{\"penalty\": \"fine\", \"reasons\": \"Pay the watch.\"}"})
	assert_true(await _law.decide(_law.open_cases()[0], _provider))
	assert_eq(_provider.received[-1].schema.properties.penalty.enum, ["dismiss", "fine"], "by its own law")
	assert_eq(_quests.quests()[-1].objectives[0].npc_id, "dov")
	assert_eq(_law.situation_text("ada"), "")


func test_the_gravest_of_several_is_what_they_go_by() -> void:
	_decided("banish")
	_events.record("threat", WorldEvents.PLAYER, "bo", "inn", {"bo": true})
	NpcSuspicion.report("bo", _events)
	_law.file_reports()
	_law.apply(_law.cases[-1], "watch", "Hm.")
	assert_eq(_law.in_force("hamlet").map(func(c: Dictionary) -> String: return c.penalty), ["banish", "watch"])
	assert_string_contains(_law.situation_text("bo"), "banished")


# --- Ways back ---------------------------------------------------------------


func _penance_for(npc_id: String, place: String) -> void:
	_quests.penance_for = func(id: String) -> Dictionary:
		return _law.penance_terms(id, place) if id == npc_id else {}


const PENANCE := {"title": "Flour for the widow", "description": "Help out.",
		"objectives": [{"type": "fetch", "item_id": "loaf", "count": 1.0}]}


func test_penance_lifts_a_trade_ban_and_time_does_not() -> void:
	watch_signals(_law)
	var case := _decided("trade_ban")
	assert_string_contains(_law.situation_text("bo"), "You can lift it: tell them so, and offer_quest a penance")
	assert_string_contains(_law.situation_text("ada"), "They can ask Bo for a penance.")
	assert_eq(_law.penance_terms("ada", "inn"), {}, "she does not keep the law")
	_penance_for("bo", "inn")
	_clock.day = 400
	assert_ne(_law.trade_refusal("ada"), "", "time does not lift it")
	_pack.clear()
	var quest := _quests.offer("bo", PENANCE)
	assert_eq([quest.penance, quest.reward], [case.id, {}])
	assert_eq(Quest.objective_text(quest.objectives[0], _world), "Bring %s (or 4 × Flour) to Bo" % _loaf().display_name)
	_quests.accept(quest.id)
	assert_string_contains(_quests.prompt_text("bo"), "- The player is on your penance \"Flour for the widow\" (%s)" % quest.id)
	assert_string_contains(_quests.prompt_text("bo"), "No reward: it lifts the ban. Not done yet.")
	assert_null(_quests.complete("bo", quest.id))
	assert_ne(_law.trade_refusal("ada"), "", "accepting it is not enough")
	_pack.add(Item.from_data(_world, "flour"), 4)
	_quests.hand_over("bo")
	assert_not_null(_quests.complete("bo", quest.id))
	assert_true(case.settled)
	assert_eq([_law.trade_refusal("ada"), _law.trade_refusal("bo"), _law.situation_text("bo")], ["", "", ""])
	assert_signal_emitted_with_parameters(_law, "lifted", [case])
	assert_eq(_law.lifted_notice(case), {"title": "You may trade in Hamlet again",
			"body": "You have made up for the theft from Ada."})
	assert_eq(_events.events.filter(func(e: Dictionary) -> bool: return e.kind == WorldEvents.HELP),
			[] as Array[Dictionary], "that is paying, not helping")
	assert_eq(_events.reputation("hamlet"), "theft", "and they are still known for it")


func test_the_banished_get_their_penance_from_the_go_between() -> void:
	var case := _decided("banish")
	assert_eq(_law.penance_terms("bo", "inn"), {}, "Bo does not talk with them")
	assert_eq(_law.penance_terms("ada", "inn"), {}, "Ada only does at the mill")
	_penance_for("ada", "mill")
	var talk := {"objectives": [{"type": "talk", "npc_id": "bo", "topic": "bread"}]}
	assert_string_contains(_quests.check_offer("ada", PENANCE.merged(talk, true)), "Bo does not speak with the player")
	talk.objectives[0].npc_id = "dov"
	assert_eq(_quests.check_offer("ada", PENANCE.merged(talk, true)), "", "who lives elsewhere does")
	var quest := _quests.offer("ada", PENANCE)
	_quests.accept(quest.id)
	_pack.add(_loaf(), 1)
	_quests.hand_over("ada")
	_quests.complete("ada", quest.id)
	assert_true(case.settled)
	assert_false(_law.turns_away("bo", "inn"))
	assert_eq(_law.lifted_notice(case).title, "You may come back to Hamlet")


func test_a_penance_is_to_be_had_beside_another_quest_and_one_is_enough() -> void:
	_stores.bo.add(_loaf(), 3)
	var reward := {"reward": {"item_id": "loaf", "count": 1.0}}
	var other := _quests.offer("bo", PENANCE.merged(reward))
	_quests.accept(other.id)
	_decided("trade_ban")
	_decided("trade_ban")
	_penance_for("bo", "inn")
	assert_true(_quests.action_available("bo", "offer_quest"))
	var quest := _quests.offer("bo", PENANCE)
	assert_not_null(quest)
	_quests.accept(quest.id)
	assert_false(_quests.action_available("bo", "offer_quest"))
	assert_string_contains(_quests.check_offer("bo", PENANCE), "still on your quest")
	assert_eq([_quests.active_quest_from("bo"), _quests.active_penance_from("bo")], [other, quest])
	_quests.drop_penances("another")
	assert_eq(_quests.quests().size(), 2)
	var settled: Dictionary = _law.cases.filter(func(c: Dictionary) -> bool: return c.id == quest.penance)[0]
	_law.settle(settled)
	assert_eq(_quests.quests(), [other] as Array[Quest], "nothing left to do it for")
	assert_ne(_law.trade_refusal("bo"), "", "the other ban stands")
	assert_eq(_law.lifted_notice(settled).title, "Your penance is done")
	assert_string_contains(_law.lifted_notice(settled).body, "nobody in Hamlet may trade with you.")


func test_a_quest_for_the_authority_ends_being_watched_and_helps_the_village() -> void:
	var case := _decided("watch")
	assert_string_contains(_law.situation_text("bo"), "A task done for you would end that.")
	_stores.bo.add(_loaf(), 1)
	_stores.ada.add(_loaf(), 1)
	for giver: String in ["ada", "bo"]:
		assert_false(case.settled)
		var quest := _quests.offer(giver, PENANCE.merged({"reward": {"item_id": "loaf", "count": 1.0}}))
		assert_eq(quest.penance, "", "they are paid for it")
		_quests.accept(quest.id)
		_pack.add(_loaf(), 1)
		_quests.hand_over(giver)
		_quests.complete(giver, quest.id)
	assert_true(case.settled)
	assert_eq(_law.lifted_notice(case), {}, "they never knew")
	var help := _events.events.filter(func(e: Dictionary) -> bool: return e.kind == WorldEvents.HELP)
	assert_eq(help.map(func(e: Dictionary) -> Array: return [e.target, e.detail, e.known.keys()]),
			[["bo", "The task: Flour for the widow.", ["bo"]]], "Ada does not speak for the village")


func test_what_is_paid_for_is_no_longer_held_against_their_trade() -> void:
	var case := _decided("fine")
	assert_ne(NpcSuspicion.trade_refusal("ada", _events), "", "not paid yet")
	_pack.add(Item.from_data(_world, "flour"), 4)
	_quests.hand_over("bo")
	assert_true(case.settled)
	assert_eq(NpcSuspicion.trade_refusal("ada", _events), "")
	assert_eq(NpcSuspicion.matter("ada", _events), {})
	assert_string_contains(NpcNews.prompt_text("ada", _events, {}), "They have paid for it.")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_events.to_dict()))
	_events.load_dict(saved)
	assert_eq(NpcSuspicion.trade_refusal("ada", _events), "", "also after a save")

	# Having answered a summons is not having paid.
	case = _decided("summon")
	_law.pronounce(case, {"bo": "harsh"})
	assert_eq(case.penalty, "trade_ban")
	assert_ne(NpcSuspicion.trade_refusal("ada", _events), "")


# --- Saving ------------------------------------------------------------------


func test_cases_orders_and_returns_survive_save_and_load() -> void:
	_decided("restitution")
	_events.give_back("ada", _loaf().owned_by("ada"), 1)
	_events.record("threat", WorldEvents.PLAYER, "bo", "inn", {"bo": true})
	NpcSuspicion.report("bo", _events)
	_law.file_reports()
	var saved: Array = [_events, _quests, _law].map(func(system: RefCounted) -> Dictionary:
		return JSON.parse_string(JSON.stringify(system.to_dict())))
	var cases := _law.to_dict()
	var quests := _quests.to_dict()
	before_each()
	_events.load_dict(saved[0])
	_quests.load_dict(saved[1])
	_law.load_dict(saved[2])
	assert_eq(_law.to_dict(), cases)
	assert_eq(_quests.to_dict(), quests)
	assert_eq(WorldEvents.still_gone(_events.events[0]), {"loaf": 1})
	_pack.add(_loaf(), 2)
	_quests.hand_over("ada")
	assert_true(_law.cases[0].settled, "the order still belongs to its case")

	_law.load_dict({"cases": [{"village": "farvale", "about": "event_1"}, 7,
			{"village": "hamlet", "about": "event_1", "penalty": "arrest"}, {"village": "hamlet", "about": "nothing"}]})
	assert_eq(_law.cases, [] as Array[Dictionary])
	assert_push_error_count(4)
