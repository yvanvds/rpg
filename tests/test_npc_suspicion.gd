extends GutTest
## Tests for suspicion (NpcSuspicion), through WorldEvents, and NpcBrain with a
## FakeAiProvider: what evidence makes each NPC suspect, what talk may do to it,
## and what the NPC does past the thresholds. The village's side is in
## test_suspicion_village.gd.
##
## The fixture world has Ada (at the mill) and Bo (at the inn) in Hamlet. Cal
## joins them here: tied to nobody.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const FIXTURE_DIR := "res://tests/fixtures/world/valid"
const THIEF := "They are an elf. They are armed (Short sword) and wear: Leather jerkin, Felt cap."
const CHANGED := "They are an elf. They are unarmed and wear: Homespun tunic."
const DWARF := "They are a dwarf. They are armed (Short sword) and wear: Leather jerkin, Felt cap."


class Clock:
	extends RefCounted
	var day := 1
	var hour := 8.0


## Ada gives what she has.
class Hooks:
	extends NpcWorldHooks
	var given := 0

	func whereabouts(_npc: Dictionary) -> String:
		return "mill"

	func check_give_item(_npc: Dictionary, _item_id: String, _count: int) -> String:
		return ""

	func apply_give_item(_npc: Dictionary, _item_id: String, count: int) -> void:
		given += count


var _world: WorldDataScript
var _clock: Clock
var _events: WorldEvents
var _provider: FakeAiProvider
var _hooks: Hooks


func before_each() -> void:
	_world = autofree(WorldDataScript.new())
	_world.load_dir(FIXTURE_DIR)
	_world.npcs["cal"] = {"id": "cal", "name": "Cal", "race": "human", "role": "farmer",
			"relationships": {"npcs": {}, "factions": {}}, "schedule": {"morning": "mill"}}
	_clock = Clock.new()
	_events = WorldEvents.new()
	_events.setup(_world, _clock)
	_provider = FakeAiProvider.new()
	add_child_autofree(_provider)
	_hooks = Hooks.new()


## The player steals Bo's ring at the inn, looking like [constant THIEF].
func _theft() -> Dictionary:
	var event := _events.record("theft", WorldEvents.PLAYER, "bo", "inn")
	_events.set_looks(event, THIEF)
	_events.add_taken(event, _ring(), 1)
	return event


static func _ring() -> Item:
	return Item.from_dict({"id": "ring", "kind": "item", "name": "Ring", "tier": 1.0, "tint": "#ffffff",
			"base_type": "trinket", "owner": "bo"})


func _suspicion(event: Dictionary, npc_id: String) -> int:
	return NpcSuspicion.of(event, npc_id, _events)


func _talk(npc_id: String) -> NpcBrain:
	var brain := NpcBrain.new(npc_id, _world, _provider, NpcActionRegistry.create_default(_hooks, null, _world))
	brain.events = _events
	return brain


## One turn whose reply has [param extra] keys; its prompt is the last one
## received.
func _turn(brain: NpcBrain, extra := {}) -> NpcTurnResult:
	var reply := {"speech": "Hm.", "mood": "neutral", "actions": []}
	reply.merge(extra, true)
	_provider.replies.append({"text": JSON.stringify(reply)})
	return await brain.take_turn("Well?")


static func _delta(delta: Variant, event := "event_1") -> Dictionary:
	return {"suspicion_delta": {"event": event, "delta": delta}}


func _prompt() -> String:
	return _provider.received[-1].system_prompt


# --- Evidence ----------------------------------------------------------------


func test_evidence_raises_suspicion_in_the_right_npcs_only() -> void:
	var event := _theft()
	_events.add_witness(event, "ada", true)
	_events.add_looks(event, "bo")
	for npc_id: String in ["ada", "bo", "cal"]:
		NpcSuspicion.note_looks(npc_id, THIEF, _events)
	assert_eq(_suspicion(event, "ada"), NpcSuspicion.CERTAIN, "she saw the player")
	assert_eq(_suspicion(event, "bo"), 40, "he saw someone who looks like the player")
	assert_eq(_suspicion(event, "cal"), 0, "he knows of nothing")
	assert_eq(event.known.keys(), ["ada", "bo"], "and looking at the player taught him nothing")
	_events.add_hearer(event, "cal")
	NpcSuspicion.note_looks("cal", THIEF, _events)
	assert_eq(_suspicion(event, "cal"), 0, "nor does a noise")


func test_a_description_counts_as_far_as_the_player_fits_it_when_seen() -> void:
	var event := _theft()
	_events.add_looks(event, "bo")
	assert_eq(_suspicion(event, "bo"), 0, "he has not seen the player since")
	NpcSuspicion.note_looks("bo", DWARF, _events)
	assert_eq(_suspicion(event, "bo"), 0, "someone else")
	NpcSuspicion.note_looks("bo", CHANGED, _events)
	assert_eq(_suspicion(event, "bo"), 16, "changing clothes helps")
	NpcSuspicion.note_looks("bo", THIEF, _events)
	assert_eq(_suspicion(event, "bo"), 40)
	NpcSuspicion.note_looks("bo", CHANGED, _events)
	assert_eq(_suspicion(event, "bo"), 40, "but not after he has seen them so")


func test_looks_fit_by_build_and_then_by_what_is_worn() -> void:
	assert_eq(NpcPromptBuilder.looks_fit(THIEF, THIEF), 1.0)
	assert_eq(NpcPromptBuilder.looks_fit(THIEF, DWARF), 0.0)
	assert_eq(NpcPromptBuilder.looks_fit(THIEF, CHANGED), NpcPromptBuilder.BUILD_FIT)
	var no_sword := "They are an elf. They are unarmed and wear: Leather jerkin, Felt cap."
	assert_almost_eq(NpcPromptBuilder.looks_fit(THIEF, no_sword), 0.8, 0.001, "two of three")
	assert_almost_eq(NpcPromptBuilder.looks_fit(THIEF, THIEF.replace(" and wear", ", carry a light (Brass lantern) and wear")),
			NpcPromptBuilder.BUILD_FIT + (1.0 - NpcPromptBuilder.BUILD_FIT) * 0.75, 0.001, "a lantern is one more thing to see")
	assert_eq(NpcPromptBuilder.looks_fit("They are an elf.", "They are an elf."), 1.0)
	var world: WorldDataScript = autofree(WorldDataScript.new())
	world.load_dir(WorldDataScript.DEFAULT_DIR)
	var dressed := Equipment.from_entries(world, {"chest": "smiths_jerkin", "weapon": "smiths_hammer"})
	var seen := NpcPromptBuilder.seen_text(CharacterAppearance.preset("elf"), dressed)
	assert_eq(NpcPromptBuilder.looks_fit(seen, seen), 1.0)
	assert_eq(NpcPromptBuilder.looks_fit(seen,
			NpcPromptBuilder.seen_text(CharacterAppearance.preset("elf"), Equipment.new(world))),
			NpcPromptBuilder.BUILD_FIT, "the words the prompt has are read back")


func test_each_kind_of_evidence_adds_up() -> void:
	_events.note_sighting("ada", "inn", true, THIEF)
	_events.note_sighting("cal", "inn", false, THIEF)
	var event := _theft()
	for npc_id: String in ["ada", "bo", "cal"]:
		_events.add_witness(event, npc_id, false)
	assert_eq(_suspicion(event, "ada"), 15, "seen near there")
	assert_eq(_suspicion(event, "cal"), 0, "he saw someone, but who?")
	NpcSuspicion.note_looks("cal", THIEF, _events)
	assert_eq(_suspicion(event, "cal"), 15)
	_events.add_looks(event, "cal")
	NpcSuspicion.note_looks("cal", THIEF, _events)
	assert_eq(_suspicion(event, "cal"), 40, "the figure he saw there is the one he saw do it")
	event.known.cal.erase("looks_at")
	_events.find_stolen("bo", _ring())
	assert_eq(_suspicion(event, "bo"), 75, "his own ring on the player's hand")
	for i in 2:
		_events.record("insult", WorldEvents.PLAYER, "ada", "mill", {"ada": true, "bo": true, "cal": true})
	assert_eq([_suspicion(event, "ada"), _suspicion(event, "bo"), _suspicion(event, "cal")], [25, 85, 25],
			"a bad name in the village makes it worse")


func test_being_told_who_it_was_weighs_less_than_seeing_it() -> void:
	var event := _theft()
	_events.add_witness(event, "ada", true)
	_clock.day += 2
	_events.advance()
	assert_eq(event.known.cal.who_source, "ada")
	assert_eq(_suspicion(event, "cal"), 70, "told, and the player has a bad name by now")
	event.known.cal.how = WorldEvents.RUMOUR
	assert_eq(_suspicion(event, "cal"), 50, "a rumour less")
	_events.add_witness(event, "cal", true)
	assert_eq(_suspicion(event, "cal"), NpcSuspicion.CERTAIN, "seen for himself after all")
	assert_string_contains(NpcNews.prompt_text("bo", _events, {"event:event_1": "A ring went."}),
			"The player you are talking to did it, says Ada. You suspect the player, but have no proof. [event_1]")


func test_nobody_suspects_the_player_of_what_is_light_good_or_someone_else_s_doing() -> void:
	var all := {"ada": true, "cal": true}
	for event: Dictionary in [_events.record("insult", WorldEvents.PLAYER, "bo", "inn", all),
			_events.record("kindness", WorldEvents.PLAYER, "bo", "inn", all, 60.0),
			_events.record("theft", "cal", "bo", "inn", all)]:
		assert_eq([_suspicion(event, "ada"), _suspicion(event, "cal")], [0, 0], event.kind)
		assert_false(NpcSuspicion.is_open(event, "ada"))


# --- Talk --------------------------------------------------------------------


func test_the_delta_is_rounded_and_bounded() -> void:
	var event := _theft()
	_events.add_looks(event, "bo")
	NpcSuspicion.note_looks("bo", THIEF, _events)
	var brain := _talk("bo")
	var turn := await _turn(brain, _delta(-12.4))
	assert_eq([turn.suspicion_delta, _suspicion(event, "bo")], [{"event": "event_1", "delta": -12}, 28])
	turn = await _turn(brain, _delta(500, "[event_1]"))
	assert_eq([turn.suspicion_delta.delta, _suspicion(event, "bo")], [20, 48], "at most 20, and the brackets are no matter")
	for i in 4:
		turn = await _turn(brain, _delta(-99))
	assert_eq([turn.suspicion_delta.delta, _suspicion(event, "bo")], [0, 0], "never below nothing")
	await _turn(brain, _delta(20))
	assert_eq(_suspicion(event, "bo"), 20, "and what went too far is not held against later words")
	await _turn(brain)
	assert_eq(_suspicion(event, "bo"), 20, "a reply without one changes nothing")


func test_words_only_go_so_far_against_evidence() -> void:
	var event := _theft()
	_events.find_stolen("bo", _ring())
	for i in 10:
		NpcSuspicion.change(event, "bo", -20, _events)
	assert_eq(_suspicion(event, "bo"), 25, "the ring is still there")
	for i in 10:
		NpcSuspicion.change(event, "bo", 20, _events)
	assert_eq(_suspicion(event, "bo"), NpcSuspicion.CERTAIN - 1, "nor is anyone certain by words")


func test_a_delta_applies_only_to_an_event_the_npc_knows_of_and_wonders_about() -> void:
	var event := _theft()
	_events.add_witness(event, "ada", true)
	_events.add_hearer(event, "cal")
	_events.add_looks(event, "bo")
	NpcSuspicion.confronted(event, "ada")
	for case: Array in [["cal", _delta(5)], ["ada", _delta(-20)], ["bo", _delta(5, "event_9")],
			["bo", _delta("much")], ["bo", _delta(null)], ["bo", {"suspicion_delta": 10}],
			["bo", {"suspicion_delta": {"event": 1, "delta": 3}}]]:
		var before := _events.to_dict()
		var turn := await _turn(_talk(case[0]), case[1])
		assert_false(turn.fallback, "the rest of the reply stands")
		assert_eq(turn.suspicion_delta, {}, JSON.stringify(case))
		assert_eq(_events.to_dict(), before, "nothing changed")
	_provider.replies.append({"error": "offline"})
	await _talk("bo").take_turn("It was not me.")
	assert_false(event.known.bo.has("talk"))


func test_the_prompt_asks_for_a_delta_only_while_there_is_a_matter_for_it() -> void:
	await _turn(_talk("ada"))
	assert_false(_prompt().contains("suspicion_delta"), "nothing has happened")
	var event := _theft()
	_events.add_witness(event, "ada", true)
	await _turn(_talk("ada"))
	assert_false(_prompt().contains("suspicion_delta"), "she knows what she saw")
	_events.add_witness(event, "bo", false)
	await _turn(_talk("bo"))
	assert_string_contains(_prompt(), NpcSuspicion.REPLY_TEXT)
	assert_string_contains(_prompt(), "You do not know who did it. [event_1]")


func test_the_prompt_says_how_far_and_why_the_npc_suspects_the_player() -> void:
	var event := _theft()
	_events.add_looks(event, "bo")
	NpcSuspicion.note_looks("bo", THIEF, _events)
	await _turn(_talk("bo"))
	assert_string_contains(_prompt(), "Whoever did it was seen: %s The player looks like that. " % THIEF
			+ "You half suspect the player, but are not sure. [event_1]")
	NpcSuspicion.change(event, "bo", -20, _events)
	assert_string_contains(NpcNews.prompt_text("bo", _events, {}), "You barely suspect the player.")
	NpcSuspicion.change(event, "bo", -20, _events)
	assert_string_contains(NpcNews.prompt_text("bo", _events, {}), "You no longer suspect the player.")


func test_a_lookup_turn_moves_the_suspicion_once() -> void:
	var event := _theft()
	_events.add_witness(event, "ada", false)
	var deep := _world.lore_entries.keys().filter(func(id: String) -> bool:
		return NpcKnowledge.depth_of(_world.get_npc("ada"), _world.get_lore_entry(id)) == NpcKnowledge.DEEP)
	var brain := _talk("ada")
	_provider.replies.append({"text": JSON.stringify({"speech": "Let me think.", "mood": "neutral",
			"actions": [{"type": "lookup", "topic": deep[0]}]}.merged(_delta(8)))})
	await _turn(brain)
	assert_eq(_suspicion(event, "ada"), 8, "the stall's, when the answer has none")


# --- Past the thresholds -----------------------------------------------------


func test_past_the_first_threshold_the_npc_hands_nothing_over() -> void:
	const GIVE := {"actions": [{"type": "give_item", "item_id": "flour"}]}
	var event := _theft()
	_events.add_looks(event, "ada")
	NpcSuspicion.note_looks("ada", THIEF, _events)
	assert_eq((await _turn(_talk("ada"), GIVE)).accepted.size(), 1, "half a suspicion is not enough")
	NpcSuspicion.change(event, "ada", 10, _events)
	assert_eq(_suspicion(event, "ada"), NpcSuspicion.REFUSE_TRADE)
	var turn := await _turn(_talk("ada"), GIVE)
	assert_eq([turn.accepted, turn.rejected.size(), _hooks.given], [[], 1, 1])
	assert_eq(turn.rejected[0].reason, "Ada suspects the player of the theft from Bo, and does not trade with them")
	assert_string_contains(_prompt(), "You will not trade with them or give them anything, unless forced, because of "
			+ "the theft from Bo.")
	assert_false(_prompt().contains("Before anything else"), "that takes more")
	assert_eq((await _turn(_talk("cal"), GIVE)).accepted.size(), 1, "Cal knows of nothing")
	# Under threat she may hand it over all the same, then and later in that talk.
	var brain := _talk("ada")
	assert_eq((await _turn(brain, GIVE.merged({"conduct": {"kind": "extortion"}}))).accepted.size(), 1)
	assert_eq((await _turn(brain, GIVE)).accepted.size(), 1)
	assert_false(_prompt().contains("You will not trade"), "whether she gives in is up to her")
	assert_eq((await _turn(_talk("ada"), GIVE)).accepted.size(), 0, "not in the next one")


func test_past_the_second_the_npc_brings_it_up_once() -> void:
	const FIRST := "Before anything else, bring up the theft from you and ask them to answer for it."
	var event := _theft()
	_events.find_stolen("bo", _ring())
	var brain := _talk("bo")
	_provider.replies.append({"error": "offline"})
	await brain.take_turn("Good day.")
	assert_string_contains(_prompt(), FIRST)
	await _turn(brain)
	assert_string_contains(_prompt(), FIRST, "the player has not heard it yet")
	await _turn(brain)
	assert_false(_prompt().contains(FIRST), "now they have")
	assert_string_contains(_prompt(), "You will not trade with them or give them anything, unless forced, because of "
			+ "the theft from you.")
	NpcSuspicion.change(event, "bo", -10, _events)
	NpcSuspicion.change(event, "bo", 20, _events)
	await _turn(_talk("bo"))
	assert_string_contains(_prompt(), FIRST, "talked down and back again")


func test_a_closed_conversation_confronts_nobody() -> void:
	var event := _theft()
	_events.add_witness(event, "bo", true)
	var brain := _talk("bo")
	_provider.replies.append({"delay_sec": 0.1, "text": JSON.stringify({"speech": "Thief!", "mood": "angry",
			"actions": []})})
	brain.abandon_turn()
	await brain.take_turn("Good day.")
	assert_false(event.known.bo.has("confronted"))


func test_what_the_npc_is_to_bring_up_is_first_in_the_news() -> void:
	for i in NpcNews.MAX_EVENTS:
		_events.record("killing", "cal", "ada", "mill", {"bo": false})
	var event := _theft()
	_events.add_witness(event, "bo", true)
	assert_true(NpcNews.prompt_text("bo", _events, {}).begins_with("- day 1, first-hand: You were robbed"))


func test_past_the_second_the_npc_reports_it_once() -> void:
	var event := _theft()
	_events.add_looks(event, "ada")
	NpcSuspicion.note_looks("ada", THIEF, _events)
	assert_eq(NpcSuspicion.report("ada", _events), [] as Array[Dictionary], "not sure enough")
	_events.find_stolen("bo", _ring())
	var reports := NpcSuspicion.report("bo", _events)
	assert_eq(reports.size(), 1)
	var made := _events.events[-1]
	assert_same(made, reports[0])
	assert_eq([made.kind, made.actor, made.target, made.place, made.about, made.suspicion, made.detail],
			["report", "bo", "player", "hamlet", "event_1", 75, "has the stolen Ring"])
	assert_eq(NpcSuspicion.report("bo", _events), [] as Array[Dictionary], "once")
	assert_string_contains(NpcNews.prompt_text("bo", _events, {}), "You have reported it.")
	_clock.day += 3
	_events.advance()
	assert_eq(made.known, {}, "it does nothing more yet")


func test_an_npc_too_afraid_or_still_threatened_does_not_report() -> void:
	var event := _theft()
	_events.add_witness(event, "bo", true)
	var brain := _talk("bo")
	await _turn(brain, {"will_tell": "no one"})
	assert_false(event.known.bo.has("tells"), "nobody has frightened him")
	await _turn(brain, {"conduct": {"kind": "threat"}, "will_tell": "no one"})
	assert_eq(event.known.bo.tells, "no one", "it goes for the theft too")
	_events.release(_events.events[1])
	assert_eq(NpcSuspicion.report("bo", _events), [] as Array[Dictionary])
	await _turn(brain, {"will_tell": "everyone"})
	_events.hold(_events.events[1])
	assert_eq(NpcSuspicion.report("bo", _events).map(func(r: Dictionary) -> String: return r.about), ["event_1"],
			"the threat itself waits while the player stands over him")
	_events.release(_events.events[1])
	assert_eq(NpcSuspicion.report("bo", _events).map(func(r: Dictionary) -> String: return r.about), ["event_2"])


func test_the_dead_report_nothing() -> void:
	var event := _theft()
	_events.add_witness(event, "bo", true)
	_events.record("killing", WorldEvents.PLAYER, "bo", "inn")
	assert_eq(NpcSuspicion.report("bo", _events), [] as Array[Dictionary])


func test_suspicion_and_reports_survive_save_and_load() -> void:
	_events.note_sighting("cal", "inn", false, THIEF)
	var event := _theft()
	_events.add_looks(event, "ada")
	_events.add_witness(event, "cal", false)
	NpcSuspicion.note_looks("ada", CHANGED, _events)
	NpcSuspicion.note_looks("cal", CHANGED, _events)
	NpcSuspicion.change(event, "ada", 7, _events)
	_events.find_stolen("bo", _ring())
	NpcSuspicion.confronted(event, "bo")
	NpcSuspicion.report("bo", _events)
	var copy := WorldEvents.new()
	copy.setup(_world, _clock)
	copy.load_dict(JSON.parse_string(JSON.stringify(_events.to_dict(), "\t", false, true)))
	assert_eq(copy.to_dict(), _events.to_dict())
	for npc_id: String in ["ada", "bo", "cal"]:
		assert_gt(_suspicion(event, npc_id), 0)
		assert_eq(NpcSuspicion.of(copy.events[0], npc_id, copy), _suspicion(event, npc_id))
	assert_eq(NpcSuspicion.report("bo", copy), [] as Array[Dictionary], "it has reported already")
