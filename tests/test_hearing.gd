extends GutTest
## Tests for the council hearing (Hearing, LawBook.pronounce) with a FakeAiProvider,
## in the game's own world: the player is summoned over Brannoc's sword, before
## Marta, who saw someone at the rack, and Fizzwick, whom Brannoc told that it was
## the player. The village's side is in test_hearing_village.gd.

const WorldDataScript := preload("res://scripts/world/world_data.gd")


class Clock:
	extends RefCounted
	var day := 1
	var hour := 8.0


## Brannoc stands within earshot.
class Hooks:
	extends NpcWorldHooks

	func bystanders(_npc: Dictionary) -> Array[String]:
		return ["brannoc"]

	func whereabouts(_npc: Dictionary) -> String:
		return "tavern"

	func quest_prompt_text(_npc: Dictionary) -> String:
		return "QUEST_MARKER"


var _world: WorldDataScript
var _clock: Clock
var _events: WorldEvents
var _quests: QuestLog
var _law: LawBook
var _provider: FakeAiProvider
var _theft: Dictionary
var _case: Dictionary
var _hearing: Hearing
var _brains := {}
## What each judge replies over a plain answer: id -> reply, or {"error": String}.
var _replies := {}


func before_each() -> void:
	_world = autofree(WorldDataScript.new())
	_world.load_dir(WorldDataScript.DEFAULT_DIR)
	_clock = Clock.new()
	_events = WorldEvents.new()
	_events.setup(_world, _clock)
	_quests = QuestLog.new()
	_quests.setup(_world, Inventory.new(24), func(_id: String) -> Inventory: return null)
	_law = LawBook.new()
	_law.setup(_world, _events, _quests)
	_provider = FakeAiProvider.new()
	_provider.responder = _respond
	add_child_autofree(_provider)
	_replies = {}
	_theft = _events.record("theft", WorldEvents.PLAYER, "brannoc", "smithy", {"brannoc": true})
	_events.add_taken(_theft, Item.from_data(_world, "iron_sword").owned_by("brannoc"), 1)
	_events.set_looks(_theft, "They are an elf. They are unarmed and wear: GREY_CLOAK.")
	_events.add_looks(_theft, "marta")
	_theft.known["fizzwick"] = {"how": "told", "at": 8.0, "source": "brannoc", "who_at": 8.0, "who_source": "brannoc"}
	NpcSuspicion.report("brannoc", _events)
	_law.file_reports()
	_case = _law.cases[0]
	_law.apply(_case, "summon", "Come and answer for it.")
	_begin()


func _begin() -> void:
	_brains = {}
	for id: String in _law.judges(_case):
		var memory := NpcMemory.new(id)
		memory.add_telling(NpcNews.telling_id(_theft), "TELLING_OF_%s." % id.to_upper())
		_brains[id] = NpcBrain.new(id, _world, _provider, NpcActionRegistry.create_default(Hooks.new(), memory, _world),
				memory)
		_brains[id].events = _events
		_brains[id].law = _law
	_hearing = Hearing.new(_law, _case, _brains)


func after_each() -> void:
	_hearing = null
	_brains = {}


static func _who(job: AiJob) -> String:
	return "marta" if job.system_prompt.begins_with("You are Marta") else "fizzwick"


func _respond(job: AiJob) -> Dictionary:
	var id := _who(job)
	var reply: Dictionary = _replies.get(id, {})
	if reply.has("error"):
		return reply
	return {"text": JSON.stringify({"speech": "SPEECH_OF_%s." % id.to_upper(), "mood": "neutral", "actions": [],
			"lean": "mild"}.merged(reply, true))}


func _lean(marta: String, fizzwick: String) -> void:
	_replies = {"marta": {"lean": marta}, "fizzwick": {"lean": fizzwick}}


# --- The verdict -------------------------------------------------------------


func test_the_leans_are_tallied_into_one_of_the_profile_s_penalties() -> void:
	for expected: Array in [["acquit", "acquit", "dismiss"], ["acquit", "mild", "watch"], ["mild", "mild", "restitution"],
			["harsh", "acquit", "restitution"], ["mild", "harsh", "fine"], ["harsh", "harsh", "trade_ban"]]:
		assert_eq(_law.verdict_of(_case, expected.slice(0, 2)), expected[2], str(expected))
	_events.give_back("brannoc", Item.from_data(_world, "iron_sword").owned_by("brannoc"), 1)
	assert_eq(_law.verdict_of(_case, ["mild", "mild"]), "watch", "the sword is back: nothing to make good")

	var killing := _events.record("killing", WorldEvents.PLAYER, "elowen", "forest_edge")
	var grave := {"village": "mossbrook", "about": killing.id}
	assert_eq(_law.verdict_of(grave, ["harsh", "harsh"]), "banish", "only where blood was shed")
	assert_eq(_law.verdict_of(grave, ["acquit", "acquit"]), "dismiss")

	_world.villages.mossbrook.law.penalties = ["summon", "trade_ban", "call_watch"]
	assert_eq(_law.verdict_of(_case, ["harsh", "harsh"]), "trade_ban")
	assert_eq(_law.verdict_of(_case, ["acquit", "acquit"]), "dismiss", "they can always let it rest")
	_world.villages.mossbrook.law.penalties = ["summon"]
	assert_eq(_law.verdict_of(_case, ["harsh", "harsh"]), "dismiss")


func test_a_hearing_with_scripted_leans_ends_in_the_verdict_they_make() -> void:
	_lean("mild", "harsh")
	var summons := _quests.get_quest(_case.quest)
	for i in 4:
		assert_false(_hearing.is_over())
		assert_eq((await _hearing.say("It was not me (%d)." % i)).lean, "mild" if i % 2 == 0 else "harsh")
	assert_true(_hearing.is_over(), "twice for each of them")
	assert_eq(_provider.received.size(), 4)
	await _hearing.conclude()
	assert_eq(_provider.received.size(), 5, "only Marta has yet to answer the last words")
	assert_string_contains(_provider.received[-1].user_message, "You have all heard enough. The hearing is over.")
	assert_eq(_hearing.words, {"marta": "SPEECH_OF_MARTA."})

	assert_eq([summons.state, _case.penalty, _case.heard, _case.settled], ["completed", "fine", true, false])
	var order := _quests.get_quest(_case.quest)
	assert_eq([order.state, order.description], ["active",
			"Marta Hollyhock was for a mild penalty, Fizzwick Brassbottom was for a harsh one."])
	assert_eq(_law.verdict_text(_case), "Bring 8 × %s to Marta Hollyhock." % _world.item_name("oak_branch"))
	assert_eq(_law.summonses(), [] as Array[Dictionary])

	await _hearing.conclude()
	assert_eq(_quests.quests().size(), 2, "it ends once")


func test_every_verdict_is_applied_and_told() -> void:
	for expected: Array in [["acquit", "acquit", "dismiss", "You are free to go."],
			["acquit", "mild", "watch", "You are free to go, but Mossbrook will keep an eye on you."],
			["harsh", "harsh", "trade_ban", "Nobody in Mossbrook may trade with you."]]:
		_law.apply(_case, "summon", "Come.")
		_case.erase("heard")
		assert_true(_law.pronounce(_case, {"marta": expected[0], "fizzwick": expected[1]}))
		assert_eq([_case.penalty, _law.verdict_text(_case)], expected.slice(2))
		assert_false(_case.has("quest"), "the summons is done with")
	assert_ne(_law.trade_refusal("marta"), "")
	_theft.weight = 100.0
	_world.villages.mossbrook.law.crimes.theft = 100.0
	_law.apply(_case, "summon", "Come.")
	_law.pronounce(_case, {"marta": "harsh"})
	assert_eq(_law.verdict_text(_case),
			"Banished from Mossbrook. Your only way back is to plead with Elowen Thistlewood at the forest edge.")


func test_a_case_that_is_gone_or_not_summoned_for_gets_no_verdict() -> void:
	var gone := _case.duplicate(true)
	assert_false(_law.pronounce(gone, {"marta": "harsh"}), "not one of the law's cases")
	assert_false(_law.pronounce(_case, {}))
	_law.settle(_case)
	assert_false(_law.pronounce(_case, {"marta": "harsh"}))
	assert_eq(_events.events.size(), 2, "the theft and the report")


func test_leaving_without_a_word_is_judged_as_it_stands() -> void:
	_lean("acquit", "acquit")
	_hearing.leave()
	await wait_for_signal(_hearing.concluded, 5.0)
	assert_eq(_provider.received.map(_who), ["marta", "fizzwick"])
	for job in _provider.received:
		assert_string_contains(job.user_message, "The player has left without a word in their defence.")
	assert_eq([_case.penalty, _case.settled], ["dismiss", true])
	assert_eq(_brains.marta.memory.recent, [] as Array[Dictionary], "they never heard what she said")


func test_leaving_while_one_of_them_answers_counts_what_was_said() -> void:
	_replies = {"marta": {"lean": "acquit"}, "fizzwick": {"lean": "acquit"}}
	_hearing.say("I was at the well.")
	_hearing.leave()
	await wait_for_signal(_hearing.concluded, 5.0)
	assert_eq(_provider.received.map(_who), ["marta", "fizzwick"])
	assert_string_contains(_provider.received[1].user_message, "I was at the well.")
	assert_string_contains(_provider.received[1].user_message, "The player has left. The hearing is over.")
	assert_false(_provider.received[1].user_message.contains("SPEECH_OF_MARTA"), "nobody heard that any more")
	assert_eq(_case.penalty, "dismiss")


func test_who_gives_no_usable_answer_leans_as_far_as_they_suspect_the_player() -> void:
	_replies = {"marta": {"error": "out of reach"}, "fizzwick": {"error": "out of reach"}}
	assert_true((await _hearing.say("It was not me.")).fallback)
	assert_eq(_hearing.statements_left(), 4, "it does not count")
	await _hearing.conclude()
	# Marta saw only a cloak, which is not the player's as far as she knows; Fizzwick was told (60).
	assert_eq(_hearing.leans, {"marta": "acquit", "fizzwick": "mild"})
	assert_eq(_case.penalty, "watch")


func test_the_dead_do_not_sit_in_judgement() -> void:
	_events.record("killing", "brannoc", "marta", "tavern")
	assert_eq(_law.judges(_case), ["fizzwick"] as Array[String])
	_begin()
	assert_eq(_hearing.statements_left(), 2)


# --- Who speaks, and what they know ------------------------------------------


func test_they_take_turns_unless_the_player_names_one() -> void:
	assert_eq(_hearing.speaker_for("Good day."), "marta")
	assert_eq(_hearing.speaker_for("What do you say, Fizzwick?"), "fizzwick")
	assert_eq(_hearing.speaker_for("Marta, Fizzwick, hear me."), "marta")
	await _hearing.say("What do you say, Fizzwick?")
	assert_eq(_hearing.speaker_for("And now?"), "marta")
	await _hearing.say("And now?")
	assert_eq(_hearing.speaker_for("And now?"), "fizzwick")


func test_all_of_them_hear_what_is_said() -> void:
	await _hearing.say("FIRST_WORDS.")
	await _hearing.say("SECOND_WORDS.")
	var job := _provider.received[1]
	assert_eq(_who(job), "fizzwick")
	assert_eq(job.user_message, "The conversation so far:\nPlayer: FIRST_WORDS.\nMarta Hollyhock: SPEECH_OF_MARTA.\n\n"
			+ "The player says to you:\nSECOND_WORDS.")
	assert_eq(_brains.marta.memory.recent.map(func(l: Dictionary) -> String: return l.text),
			["FIRST_WORDS.", "SPEECH_OF_MARTA.", "SECOND_WORDS."])


func test_each_member_s_prompt_has_only_what_that_member_knows() -> void:
	_brains.marta.memory.add_fact("FACT_OF_MARTA")
	await _hearing.say("Good day.")
	await _hearing.say("Good day.")
	var marta := _provider.received[0].system_prompt
	var fizzwick := _provider.received[1].system_prompt

	# What she saw, and what he was told, and by whom.
	assert_string_contains(marta, "first-hand: Brannoc Ironvein was robbed")
	assert_string_contains(marta, "GREY_CLOAK")
	assert_false(marta.contains("did it, says"), "nobody told her who it was")
	assert_string_contains(fizzwick, "told by Brannoc Ironvein: TELLING_OF_FIZZWICK.")
	assert_string_contains(fizzwick, "did it, says Brannoc Ironvein. You suspect the player, but have no proof.")
	assert_false(fizzwick.contains("GREY_CLOAK"), "that is hers to tell")
	assert_false(marta.contains("TELLING_OF") or fizzwick.contains("FACT_OF_MARTA"))
	assert_string_contains(marta, "FACT_OF_MARTA")
	for secret: String in _world.get_npc("marta").secrets:
		assert_false(fizzwick.contains(secret))

	# What the council was told as a whole, and how it judges.
	for prompt: String in [marta, fizzwick]:
		assert_string_contains(prompt, "- Brannoc Ironvein, blacksmith (to whom it happened), is certain.")
		assert_string_contains(prompt, "Neighbours first and judges second.")
		assert_string_contains(prompt, "\"lean\": what you are for now")
		assert_false(prompt.contains("QUEST_MARKER") or prompt.contains("they have not come yet"))
	assert_string_contains(marta, "sitting in judgement with Fizzwick Brassbottom.")


func test_someone_the_news_has_not_reached_has_only_the_reports() -> void:
	_theft.known.erase("fizzwick")
	await _hearing.say("Good day, Fizzwick.")
	var prompt := _provider.received[0].system_prompt
	assert_false(prompt.contains(NpcPromptBuilder.NEWS_TITLE))
	assert_string_contains(prompt, "Who reports the player for it:")


func test_what_it_is_about_is_there_even_when_it_has_faded() -> void:
	_clock.day = 300
	await _hearing.say("Good day.")
	assert_string_contains(_provider.received[0].system_prompt, "first-hand: Brannoc Ironvein was robbed")


func test_a_reply_moves_the_suspicion_but_does_nothing_else_than_remember() -> void:
	_replies.fizzwick = {"suspicion_delta": {"event": _theft.id, "delta": -20}, "actions": [
			{"type": "give_item", "item_id": "brass_cog"}, {"type": "lookup", "topic": "gearhaven"},
			{"type": "remember", "fact": "They say they were at the well."}]}
	var before := NpcSuspicion.of(_theft, "fizzwick", _events)
	var turn := await _hearing.say("Ask at the well, Fizzwick.")
	assert_eq(NpcSuspicion.of(_theft, "fizzwick", _events), before - 20)
	assert_eq(turn.accepted.map(func(a: Dictionary) -> String: return a.type), ["remember"])
	assert_eq(turn.rejected.map(func(r: Dictionary) -> String: return r.action.type), ["give_item", "lookup"])
	assert_eq(turn.rejected[1].reason, "not at a hearing")
	assert_eq(_provider.received.size(), 1, "nothing is looked up")


func test_the_lean_is_an_enum_and_only_asked_for_at_a_hearing() -> void:
	assert_eq(Hearing.schema().properties.lean.enum, ["acquit", "mild", "harsh"])
	assert_has(Hearing.schema().required, "lean")
	assert_false(NpcBrain.RESPONSE_SCHEMA.properties.has("lean"))
	_replies.marta = {"lean": "hang them"}
	assert_true((await _hearing.say("Good day.")).fallback)


func test_the_longest_prompt_fits_the_budget() -> void:
	for i in 4:
		var other := _events.record("theft", WorldEvents.PLAYER, "brannoc", "smithy",
				{"marta": true, "fizzwick": true, "elowen": true})
		_events.add_taken(other, Item.from_data(_world, "iron_sword"), 2)
		_law.cases.append({"id": "case_x", "village": "mossbrook", "about": other.id, "reports": [], "opened": 8.0,
				"penalty": "trade_ban", "reasons": "", "decided": 8.0, "settled": false})
	_events.set_tells(_theft, "marta", "everyone")
	for id: String in ["marta", "fizzwick", "elowen"]:
		_case.reports.append(_events.record_report(id, _theft, 90, "has the stolen Iron sword; did it, says Brannoc "
				+ "Ironvein; was seen near there around then; has a bad name").id)
	for id: String in _brains:
		var memory: NpcMemory = _brains[id].memory
		memory.attitude = -100
		memory.summary = "S".repeat(NpcMemory.SUMMARY_MAX_CHARS)
		for i in NpcMemory.MAX_FACTS + NpcMemory.FACT_OVERFLOW:
			memory.facts.append({"fact": str(i).repeat(NpcMemory.MAX_FACT_CHARS).left(NpcMemory.MAX_FACT_CHARS),
					"day": 1, "time": "08:00"})
		for i in 40:
			memory.recent.append({"speaker": "player", "text": "word ".repeat(12), "day": 1, "time": "08:00"})
		_brains[id].player_looks = CharacterAppearance.preset("dwarf")
		_brains[id].player_equipment = Equipment.from_entries(_world, {"chest": "leather_jerkin"})
	_hearing = Hearing.new(_law, _case, _brains)
	var names := ", ".join(_world.lore_entries.values().map(func(e: Dictionary) -> String: return e.name))
	for id: String in _brains:
		await _brains[id].take_turn(names)
	for job in _provider.received.filter(func(j: AiJob) -> bool: return j.schema.properties.has("lean")):
		gut.p("%s: %d characters, of which the brief %d" % [_who(job), job.system_prompt.length(),
				_hearing.brief(_who(job)).length()])
		assert_lt(job.system_prompt.length(), NpcPromptBuilder.CHAR_BUDGET)


# --- What the village hears of it ---------------------------------------------


func test_the_hearing_is_an_event_the_village_hears_of() -> void:
	_lean("mild", "mild")
	_hearing.leave()
	await wait_for_signal(_hearing.concluded, 5.0)
	var event := _events.events[-1]
	assert_eq([event.kind, event.actor, event.target, event.place], ["hearing", "marta", "player", "tavern"])
	assert_eq(_events.describe(event), "The player was heard and judged at The Tipsy Kettle. It was about the theft from "
			+ "Brannoc Ironvein. The verdict: they must make it good.")
	assert_eq(event.known.keys(), ["marta", "fizzwick", "brannoc"], "and Brannoc, who stood by")
	_clock.day = 3
	_events.advance()
	assert_eq(event.known.elowen.how, "told")
	assert_string_contains(NpcNews.prompt_text("elowen", _events, {}), "The verdict: they must make it good.")
	assert_false(NpcNews.prompt_text("elowen", _events, {}).contains("know who did it"), "it is nobody's deed")
	assert_eq(NpcSuspicion.suspected("elowen", _events), NpcSuspicion.suspected("elowen", _events).filter(
			func(e: Dictionary) -> bool: return e.kind == "theft"))
	assert_false(WorldEvents.is_deed("hearing"))


func test_a_heard_case_survives_save_and_load() -> void:
	var summons := _quests.to_dict()
	_lean("acquit", "mild")
	_hearing.leave()
	await wait_for_signal(_hearing.concluded, 5.0)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_law.to_dict()))
	var cases := _law.to_dict()
	_law.load_dict(saved)
	assert_eq(_law.to_dict(), cases)
	assert_eq(_law.cases[0].heard, true)
	_quests.load_dict(JSON.parse_string(JSON.stringify(summons)))
	assert_eq(_quests.quests()[0].objectives[0], {"type": "hearing", "place_id": "tavern", "done": false})
