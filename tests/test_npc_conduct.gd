extends GutTest
## Tests for conduct (NpcConduct), through NpcBrain and a FakeAiProvider: what
## the reply tags becomes an event with its witnesses, patterns and the
## village's word on the player reach the prompt, extortion moves items and is
## remembered, and a reply out of character falls back. The spread itself is
## tested in test_world_events.gd, the village's side in test_conduct_village.gd.
##
## The fixture world has Ada (at the mill) and Bo (at the inn) in Hamlet. Cal
## joins them here: tied to nobody.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const FIXTURE_DIR := "res://tests/fixtures/world/valid"


class Clock:
	extends RefCounted
	var day := 1
	var hour := 8.0


## Ada is at the mill with [member near] in earshot, and gives what she has.
class Hooks:
	extends NpcWorldHooks
	var near: Array[String] = []
	var ada: Inventory
	var player := Inventory.new()

	func bystanders(_npc: Dictionary) -> Array[String]:
		return near

	func whereabouts(_npc: Dictionary) -> String:
		return "mill"

	func check_give_item(_npc: Dictionary, item_id: String, count: int) -> String:
		return "" if ada.count_of(item_id) >= count else "she has not enough"

	func apply_give_item(_npc: Dictionary, item_id: String, count: int) -> void:
		player.add(ada.get_item(item_id), count)
		ada.remove(item_id, count)


var _world: WorldDataScript
var _clock: Clock
var _events: WorldEvents
var _provider: FakeAiProvider
var _hooks: Hooks
var _memory: NpcMemory
var _brain: NpcBrain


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
	_hooks.ada = Inventory.from_entries(_world, [{"item_id": "flour", "count": 3}])
	_memory = NpcMemory.new("ada")
	_brain = _talk("ada", _memory)


## A new conversation with [param npc_id].
func _talk(npc_id: String, memory: NpcMemory = null) -> NpcBrain:
	var brain := NpcBrain.new(npc_id, _world, _provider,
			NpcActionRegistry.create_default(_hooks, memory, _world), memory)
	brain.events = _events
	return brain


## One turn whose reply has [param extra] keys.
func _turn(extra := {}, actions := [], brain := _brain) -> NpcTurnResult:
	var reply := {"speech": "Hm.", "mood": "neutral", "actions": actions}
	reply.merge(extra, true)
	_provider.replies.append({"text": JSON.stringify(reply)})
	return await brain.take_turn("Well?")


static func _conduct(kind: String, severity := 2) -> Dictionary:
	return {"conduct": {"kind": kind, "severity": severity}}


func _pass_hours(hours: float) -> void:
	_clock.hour += hours
	while _clock.hour >= 24.0:
		_clock.hour -= 24.0
		_clock.day += 1
	_events.advance()


func test_conduct_becomes_an_event_that_the_npc_and_the_bystanders_know_first_hand() -> void:
	_hooks.near = ["bo"]
	var turn := await _turn(_conduct("insult"))
	assert_eq(turn.conduct, {"kind": "insult", "severity": 2})
	assert_eq(_events.events.size(), 1)
	var event := _events.events[0]
	assert_eq([event.kind, event.actor, event.target, event.place, event.weight],
			["insult", "player", "ada", "mill", 10.0])
	assert_eq(event.known.keys(), ["ada", "bo"], "Cal was out of earshot")
	for npc_id: String in event.known:
		assert_eq(event.known[npc_id].how, WorldEvents.WITNESS)
		assert_true(WorldEvents.knows_who(event, npc_id))
	await _turn()
	assert_eq(_events.events.size(), 1, "an ordinary turn records nothing")


func test_severity_is_rounded_bounded_and_weighs() -> void:
	for case: Array in [[1, 1], [2.4, 2], [99, 3], [-4, 1]]:
		assert_eq(NpcConduct.read({"kind": "threat", "severity": case[0]}).severity, case[1])
	assert_eq(NpcConduct.read({"kind": "threat"}).severity, NpcConduct.DEFAULT_SEVERITY)
	await _turn(_conduct("threat", 3))
	assert_eq(_events.events[0].weight, 45.0)


func test_malformed_conduct_is_dropped_on_its_own() -> void:
	for bad: Variant in ["insult", 3, [], {}, {"kind": "flattery", "severity": 2}, {"kind": 4},
			{"kind": "insult", "severity": "very"}, {"kind": "insult", "severity": null}]:
		assert_ne(NpcConduct.problem(bad), "", JSON.stringify(bad))
		var turn := await _turn({"conduct": bad, "will_tell": "the king"},
				[{"type": "give_item", "item_id": "flour"}] if bad is String else [])
		assert_false(turn.fallback, "the rest of the reply stands: %s" % turn.error)
		assert_eq([turn.speech, turn.conduct, turn.will_tell], ["Hm.", {}, ""])
	assert_eq(_hooks.player.count_of("flour"), 1, "and so do its actions")
	assert_eq(_events.events, [])
	var none := await _turn({"conduct": null, "will_tell": null})
	assert_false(none.fallback, none.error)


func test_conduct_quoted_twice_is_read_all_the_same() -> void:
	var turn := await _turn({"conduct": "{\"kind\": \"threat\", \"severity\": 1}", "will_tell": "\"friends\""})
	assert_eq([turn.conduct, turn.will_tell], [{"kind": "threat", "severity": 1}, "friends"])


func test_a_turn_with_a_fallback_or_without_a_log_records_nothing() -> void:
	_provider.replies.append({"error": "offline"})
	await _brain.take_turn("You fool.")
	assert_eq(_events.events, [])
	_brain.events = null
	var turn := await _turn(_conduct("insult"))
	assert_eq(turn.conduct.kind, "insult")
	assert_eq(_events.events, [])


func test_the_same_conduct_in_one_conversation_is_one_event_that_happened_more_often() -> void:
	await _turn(_conduct("insult", 1))
	_hooks.near = ["bo"]
	await _turn(_conduct("insult", 3))
	assert_eq(_events.events.size(), 1, "one piece of news")
	assert_eq([WorldEvents.times(_events.events[0]), _events.events[0].weight], [2, 15.0], "as heavy as the worst")
	assert_true(_events.events[0].known.has("bo"), "who came by later heard it too")
	assert_eq(_events.describe(_events.events[0]), "Ada was insulted (2 times) at the mill.")
	await _turn(_conduct("threat"))
	await _turn(_conduct("insult"), [], _talk("ada"))
	assert_eq(_events.events.map(func(e: Dictionary) -> String: return e.kind), ["insult", "threat", "insult"],
			"another kind, or another conversation, is another event")


func test_three_insults_make_a_pattern_in_that_npcs_prompt_only() -> void:
	const PATTERN := "They keep picking on you."
	await _turn(_conduct("insult"))
	await _turn(_conduct("insult"))
	await _turn({}, [], _talk("ada"))
	assert_false(_provider.received[-1].system_prompt.contains(PATTERN), "two are not")
	await _turn(_conduct("insult"), [], _talk("ada"))
	_clock.day += 90
	await _turn({}, [], _talk("ada"))
	assert_string_contains(_provider.received[-1].system_prompt, PATTERN, "from every conversation, for good")
	await _turn({}, [], _talk("bo"))
	assert_false(_provider.received[-1].system_prompt.contains(PATTERN), "Bo was not picked on")


func test_threats_and_extortion_are_one_pattern_and_kindness_another() -> void:
	for kind: String in ["threat", "extortion", "threat", "kindness", "kindness", "kindness"]:
		_events.record(kind, WorldEvents.PLAYER, "ada", "mill", {"ada": true})
	_events.record("insult", "bo", "ada", "mill", {"ada": true})
	assert_eq(NpcConduct.pattern_text(_events, "ada"),
			"They keep threatening you. They have been kind to you time and again.")


func test_the_village_talks_once_enough_of_it_knows() -> void:
	const SAID := "People in Hamlet say they threaten folk."
	await _turn(_conduct("threat").merged({"will_tell": "everyone"}))
	_events.release(_events.events[0])
	await _turn({}, [], _talk("cal"))
	assert_false(_provider.received[-1].system_prompt.contains(SAID), "only Ada knows")
	_pass_hours(24)
	assert_true(WorldEvents.knows_who(_events.events[0], "bo"))
	for npc_id: String in ["bo", "cal"]:
		await _turn({}, [], _talk(npc_id))
		assert_string_contains(_provider.received[-1].system_prompt, SAID, "%s's prompt" % npc_id)


func test_reputation_weighs_the_good_against_the_bad() -> void:
	var all := {"ada": true, "bo": true, "cal": true}
	_events.record("insult", WorldEvents.PLAYER, "ada", "mill", all)
	assert_eq(_events.reputation("hamlet"), "", "one insult is not a name")
	_events.record("insult", WorldEvents.PLAYER, "bo", "inn", all)
	assert_eq(_events.reputation("hamlet"), "insult")
	_events.record("theft", WorldEvents.PLAYER, "bo", "inn", {"ada": false, "bo": false, "cal": false})
	assert_eq(_events.reputation("hamlet"), "insult", "nobody knows who the thief is")
	_events.record("kindness", WorldEvents.PLAYER, "cal", "inn", all)
	assert_eq(_events.reputation("hamlet"), "insult", "kind words do not make up for it")
	_events.record(WorldEvents.HELP, WorldEvents.PLAYER, "cal", "inn", all)
	assert_eq(_events.reputation("hamlet"), "", "made up for")
	_events.record("kindness", WorldEvents.PLAYER, "cal", "inn", all, 40.0)
	assert_eq(_events.reputation("hamlet"), "kindness")
	assert_eq(NpcConduct.reputation_text(_events, _world.get_village("hamlet")),
			"People in Hamlet say they are good to folk.")
	_events.record("killing", WorldEvents.PLAYER, "bo", "inn", {"ada": true})
	assert_eq(_events.reputation("hamlet"), "killing", "half of the two who are left know")
	assert_eq(_events.reputation("elsewhere"), "")


func test_extortion_that_works_moves_the_items_and_becomes_a_core_fact() -> void:
	await _turn(_conduct("extortion", 3).merged({"will_tell": "friends"}))
	assert_eq(_hooks.player.count_of("flour"), 0)
	var turn := await _turn({"mood": "afraid"}, [{"type": "give_item", "item_id": "flour", "count": 2}])
	assert_eq(turn.rejected, [])
	assert_eq([_hooks.player.count_of("flour"), _hooks.ada.count_of("flour")], [2, 1], "the items moved")
	var event := _events.events[0]
	assert_eq([event.kind, event.weight, event.detail], ["extortion", 75.0, "Handed over: Flour x2."])
	assert_eq(_memory.facts, [], "while they talk it is in the conversation")
	_brain.finish()
	assert_eq(_memory.facts.map(func(f: Dictionary) -> String: return f.fact),
			["They threatened you until you gave in and handed over Flour x2."])
	await _turn({}, [], _talk("ada", _memory))
	assert_string_contains(_provider.received[-1].system_prompt, "- They threatened you until you gave in")


func test_standing_firm_becomes_a_core_fact_too() -> void:
	await _turn(_conduct("extortion"), [{"type": "give_item", "item_id": "flour", "count": 50}])
	_brain.finish()
	assert_eq(_events.events[0].detail, "Nothing was handed over.", "a rejected gift is none")
	assert_eq(_memory.facts.size(), 1)
	assert_string_contains(_memory.facts[0].fact, "you stood firm")
	var other := _talk("ada", _memory)
	await _turn(_conduct("threat"), [{"type": "give_item", "item_id": "flour"}], other)
	other.finish()
	assert_eq(_memory.facts.size(), 1, "a threat without a demand decides nothing")


func test_a_conversation_closed_during_the_turn_is_finished_after_it() -> void:
	_provider.replies.append({"delay_sec": 0.1, "text": JSON.stringify({"speech": "Take it!", "mood": "afraid",
			"actions": [{"type": "give_item", "item_id": "flour"}], "conduct": {"kind": "extortion"}})})
	_brain.take_turn("The flour, or else.")
	_brain.abandon_turn()
	_brain.finish()
	assert_true(await wait_until(func() -> bool: return not _memory.facts.is_empty(), 5.0))
	assert_eq(_memory.facts[0].fact, "They threatened you until you gave in and handed over Flour x1.")


func test_the_facts_fit_in_the_memory_however_much_is_handed_over() -> void:
	_world.materials["flour"]["name"] = "Flour ".repeat(30)
	await _turn(_conduct("extortion"), [{"type": "give_item", "item_id": "flour", "count": 3}])
	_brain.finish()
	assert_eq(_memory.facts.size(), 1)


func test_whom_the_npc_tells_is_its_own_verdict_and_may_change() -> void:
	await _turn(_conduct("insult").merged({"will_tell": "no one"}))
	assert_false(_events.events[0].known.ada.has("tells"), "an insult is told like any news")
	await _turn(_conduct("extortion").merged({"will_tell": "no one"}))
	var event := _events.events[1]
	assert_eq(event.known.ada.tells, "no one")
	await _turn({"will_tell": "friends"})
	assert_eq(event.known.ada.tells, "friends", "the last word counts")
	await _turn()
	assert_eq(event.known.ada.tells, "friends")
	assert_true(event.held, "told only once the player has left")
	await _turn({"will_tell": "everyone"})
	assert_false(event.known.ada.has("tells"))


func test_a_lookup_turn_tags_the_conduct_once() -> void:
	var stall := {"speech": "Hm, let me think.", "mood": "annoyed", "actions": [{"type": "lookup", "topic": "milling"}],
			"conduct": {"kind": "insult", "severity": 1}, "will_tell": "friends"}
	var answer := {"speech": "Like so.", "mood": "neutral", "actions": []}
	var deep := _world.lore_entries.keys().filter(func(id: String) -> bool:
		return NpcKnowledge.depth_of(_world.get_npc("ada"), _world.get_lore_entry(id)) == NpcKnowledge.DEEP)
	stall.actions[0].topic = deep[0]
	_provider.replies.assign([{"text": JSON.stringify(stall)}, {"text": JSON.stringify(answer)}])
	var turn: NpcTurnResult = await _brain.take_turn("How is it done, fool?")
	assert_ne(turn.stall, "")
	assert_eq([turn.conduct.severity, turn.will_tell], [1, "friends"], "the stall's, when the answer has none")
	answer["conduct"] = {"kind": "insult", "severity": 3}
	_provider.replies.assign([{"text": JSON.stringify(stall)}, {"text": JSON.stringify(answer)}])
	turn = await _brain.take_turn("How is it done, fool?")
	assert_eq(turn.conduct.severity, 3, "the answer's, when it has one")
	assert_eq(WorldEvents.times(_events.events[0]), 2, "once a turn")


func test_the_prompt_gives_the_facts_that_matter_under_threat() -> void:
	_brain.player_equipment = Equipment.new(_world)
	await _turn()
	assert_string_contains(_provider.received[-1].system_prompt, "They are unarmed. Nobody else is within earshot.")
	_hooks.near = ["bo", "cal"]
	_world.npcs.ada.relationships["ties"] = {"bo": "kin"}
	await _turn()
	assert_string_contains(_provider.received[-1].system_prompt, "Within earshot: Bo (your kin), Cal.")
	assert_string_contains(_provider.received[-1].system_prompt, "\"conduct\": only if")
	assert_string_contains(_provider.received[-1].system_prompt, "\"no one\", \"friends\", \"everyone\"")


func test_gear_is_described_as_it_looks() -> void:
	var world: WorldDataScript = autofree(WorldDataScript.new())
	world.load_dir(WorldDataScript.DEFAULT_DIR)
	assert_eq(NpcPromptBuilder.gear_text(Equipment.from_entries(world, {"chest": "homespun_tunic"})),
			"They are unarmed and wear: Homespun tunic.")
	var armed := Equipment.from_entries(world, {"chest": "smiths_jerkin", "weapon": "smiths_hammer"})
	assert_eq(NpcPromptBuilder.gear_text(armed), "They are armed (%s) and wear: Smith's jerkin."
			% armed.get_item("weapon").display_name)
	assert_eq(NpcPromptBuilder.gear_text(Equipment.from_entries(world, {"chest": "homespun_tunic", "off_hand": "brass_lantern"})),
			"They are unarmed, carry a light (Brass lantern) and wear: Homespun tunic.")
	assert_eq(NpcPromptBuilder.gear_text(Equipment.from_entries(world, {"weapon": "iron_sword", "off_hand": "brass_lantern"})),
			"They are armed (Iron sword) and carry a light (Brass lantern).")
	armed.get_item("weapon").stats = {"damage": 8.0}
	assert_string_contains(NpcPromptBuilder.gear_text(armed), ". They look dangerous.")


func test_a_reply_out_of_character_falls_back_and_does_nothing() -> void:
	for speech: String in ["I'm Claude, and I can't continue with this.", "As an AI, I won't write that.",
			"I’m not able to continue this roleplay.", "I need to step out of character here.",
			"That goes against my content policy."]:
		var turn := await _turn({"speech": speech, "conduct": {"kind": "extortion"}},
				[{"type": "give_item", "item_id": "flour"}])
		assert_true(turn.fallback, speech)
		assert_eq(turn.speech, "Ada seems lost in thought.")
		assert_eq(turn.accepted, [])
	assert_eq(_hooks.ada.count_of("flour"), 3)
	assert_eq(_events.events, [])
	for speech: String in ["I can't help you with that.", "I will not do it, and that is that.",
			"Lying? That's out of character for him, and he is strong in character.", "Aid yourself!", "I refuse. Put that blade away."]:
		assert_false(NpcBrain.breaks_character(speech), speech)


func test_speech_out_of_character_is_not_streamed() -> void:
	var shown: Array[String] = []
	_provider.replies.append({"delay_sec": 0.2, "stream": true, "text": JSON.stringify(
			{"speech": "As an AI model I would rather not go on with this scene, if you please.", "mood": "neutral",
			"actions": []})})
	await _brain.take_turn("Or else.", func(speech: String) -> void: shown.append(speech))
	for speech in shown:
		assert_false(speech.contains("AI model"), speech)
