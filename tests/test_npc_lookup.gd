extends GutTest
## Tests for lookups: an NPC's deep knowledge is reached with the lookup
## action, in a turn of two requests (NpcBrain, NpcKnowledge.find_topic).
## In the fixture world Ada holds Hamlet at common depth, milling deep and
## Farport as a rumour; Bo holds only Hamlet.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const FIXTURE_DIR := "res://tests/fixtures/world/valid"
const STALL := "Millstones? Let me think how my father put it..."
const ANSWER := "Dress them twice a year."
const QUESTION := "How do you keep the stones sharp?"

var _world: WorldDataScript
var _provider: FakeAiProvider
var _memory: NpcMemory
var _brain: NpcBrain


func before_each() -> void:
	_world = autofree(WorldDataScript.new())
	_world.load_dir(FIXTURE_DIR)
	_provider = FakeAiProvider.new()
	add_child_autofree(_provider)
	_memory = NpcMemory.new("ada")
	_brain = NpcBrain.new("ada", _world, _provider, null, _memory)


func _reply(speech: String, actions := [], extra := {}) -> void:
	var reply := {"speech": speech, "mood": "neutral", "actions": actions}
	reply.merge(extra, true)
	_provider.replies.append({"text": JSON.stringify(reply)})


func _lookup(topic: Variant = "millstones") -> Dictionary:
	return {"type": "lookup", "topic": topic}


func _said() -> Array:
	return _memory.recent.map(func(line: Dictionary) -> String: return "%s: %s" % [line.speaker, line.text])


func test_a_lookup_makes_a_second_request_with_the_entry_and_gives_both_lines() -> void:
	_reply(STALL, [_lookup()], {"attitude_delta": 4})
	_reply(ANSWER, [], {"mood": "happy", "attitude_delta": 2})
	var stalls := []
	var turn: NpcTurnResult = await _brain.take_turn(QUESTION, Callable(),
			func(stall: String) -> void: stalls.append([stall, _provider.received.size()]))
	assert_false(turn.fallback, turn.error)
	assert_eq(turn.lines(), PackedStringArray([STALL, ANSWER]), "both lines, in order")
	assert_eq([turn.stall, turn.speech, turn.mood, turn.looked_up], [STALL, ANSWER, "happy", "millstones"])
	assert_eq(turn.accepted, [_lookup()])
	assert_eq(stalls, [[STALL, 1]], "the stall is passed on before the second request")

	assert_eq(_provider.received.size(), 2)
	var first := _provider.received[0]
	var second := _provider.received[1]
	assert_false(first.system_prompt.contains("MILLSTONES_TEXT"), "the entry is not in the first prompt")
	assert_string_contains(first.system_prompt, "\"type\": \"lookup\"")
	assert_string_contains(second.system_prompt, "What you have just thought back on (answer from it, in your own "
			+ "words):\nmillstones: MILLSTONES_TEXT.")
	assert_false(second.system_prompt.contains("\"type\": \"lookup\""), "no second lookup is on offer")
	assert_eq([second.tier, second.schema], [AiProvider.TIER_SMART, NpcBrain.RESPONSE_SCHEMA])
	assert_string_contains(second.user_message, "The player says to you:\n" + QUESTION)
	assert_string_contains(second.user_message, "While you thought, you said:\n" + STALL)
	assert_false(first.user_message.contains("While you thought"))

	assert_eq(_brain.history.map(func(line: Dictionary) -> String: return line.text), [QUESTION, STALL, ANSWER])
	assert_eq(_said(), ["player: " + QUESTION, "npc: " + STALL, "npc: " + ANSWER], "two lines in her memory")
	assert_eq(_memory.attitude, 2, "the answer's attitude_delta counts, once")
	assert_eq(_brain.earlier_lines(), [], "all three are of this conversation")


func test_the_next_turn_is_an_ordinary_one_and_may_look_up_again() -> void:
	_reply(STALL, [_lookup()])
	_reply(ANSWER)
	await _brain.take_turn(QUESTION)
	_reply("You are welcome.")
	var turn: NpcTurnResult = await _brain.take_turn("Thanks.")
	assert_eq([turn.stall, turn.looked_up, turn.lines()], ["", "", PackedStringArray(["You are welcome."])])
	assert_eq(_provider.received.size(), 3)
	assert_false(_provider.received[2].system_prompt.contains("MILLSTONES_TEXT"))
	assert_string_contains(_provider.received[2].user_message, "Ada: %s\nAda: %s" % [STALL, ANSWER])
	_reply(STALL, [_lookup("grindstone")])
	_reply(ANSWER)
	turn = await _brain.take_turn("And again?")
	assert_eq([turn.looked_up, _provider.received.size()], ["millstones", 5], "found by an alias")


func test_a_lookup_out_of_scope_is_rejected_and_makes_no_second_request() -> void:
	var expected := {
		"moot_law": "Ada knows nothing in depth of \"moot_law\"",
		"bylaws": "Ada knows nothing in depth of \"bylaws\"",
		"dragons": "Ada knows nothing in depth of \"dragons\"",
		"farport": "Ada knows \"farport\" only by hearsay",
		"the harbour": "Ada knows \"the harbour\" only by hearsay",
		"  ": "\"topic\" is empty",
	}
	for topic: String in expected:
		_provider.received.clear()
		_reply("Hm, let me think.", [_lookup(topic)])
		var turn: NpcTurnResult = await _brain.take_turn("Tell me.")
		assert_false(turn.fallback)
		assert_eq(turn.rejected, [{"action": _lookup(topic), "reason": expected[topic]}])
		assert_eq([turn.accepted, turn.stall, turn.speech], [[], "", "Hm, let me think."])
		assert_eq(_provider.received.size(), 1, "no second request for \"%s\"" % topic)
	_reply("Hm.", [{"type": "lookup"}, _lookup(3)])
	var turn: NpcTurnResult = await _brain.take_turn("Tell me.")
	assert_eq(turn.rejected.map(func(r: Dictionary) -> String: return r.reason),
			["missing \"topic\"", "\"topic\" must be a string, got 3.0"])


func test_only_one_lookup_per_turn() -> void:
	_reply(STALL, [_lookup(), _lookup("river")])
	_reply(ANSWER, [_lookup("river")])
	var turn: NpcTurnResult = await _brain.take_turn(QUESTION)
	assert_eq(_provider.received.size(), 2)
	assert_eq(turn.looked_up, "millstones", "the first one counts")
	assert_eq(turn.accepted, [_lookup()])
	var dropped := {"action": _lookup("river"), "reason": "only one lookup per turn"}
	assert_eq(turn.rejected, [dropped, dropped], "in the same reply and in the answer")
	assert_false(_provider.received[1].system_prompt.contains("What you have just thought back on "
			+ "(answer from it, in your own words):\nthe river"))


func test_actions_of_both_replies_apply_once_and_the_stall_cannot_end_the_talk() -> void:
	var fact := {"type": "remember", "fact": "Asks about millstones."}
	var refusal := {"type": "refuse", "reason": "Busy."}
	var end := {"type": "end_conversation"}
	_reply(STALL, [end, refusal, fact, _lookup()])
	_reply(ANSWER, [refusal, end])
	var turn: NpcTurnResult = await _brain.take_turn(QUESTION)
	assert_eq(turn.accepted, [refusal, fact, _lookup(), end])
	assert_eq(turn.rejected, [{"action": end, "reason": "the answer is still to come"},
			{"action": refusal, "reason": "done already this turn"}])
	assert_eq(_memory.facts.size(), 1)


func test_a_failed_second_request_falls_back_after_the_stall() -> void:
	var fact := {"type": "remember", "fact": "Asks about millstones."}
	for failure: Dictionary in [{"error": "timed out after 60.0 s"}, {"text": "oops"},
			{"text": JSON.stringify({"speech": " ", "mood": "happy", "actions": []})}]:
		before_each()
		_reply(STALL, [fact, _lookup()], {"attitude_delta": 5})
		_provider.replies.append(failure)
		var turn: NpcTurnResult = await _brain.take_turn(QUESTION)
		assert_true(turn.fallback)
		assert_ne(turn.error, "")
		assert_eq(turn.lines(), PackedStringArray([STALL, "Ada seems lost in thought."]))
		assert_eq(turn.accepted, [fact, _lookup()], "what she did with the stall is done")
		assert_eq(_brain.history.map(func(l: Dictionary) -> String: return l.text), [QUESTION, STALL])
		assert_eq([_said(), _memory.attitude], [[], 0], "a turn that fell back is not remembered")
		_reply(ANSWER)
		turn = await _brain.take_turn(QUESTION)
		assert_false(turn.fallback, "and the next try works")


func test_abandoning_the_turn_before_or_after_the_stall() -> void:
	_reply(STALL, [_lookup()], {"attitude_delta": 3})
	_brain.abandon_turn()
	await _brain.take_turn(QUESTION)
	assert_eq(_provider.received.size(), 1, "nobody is there for the answer: it is not asked for")
	assert_eq(_said(), ["player: " + QUESTION], "she heard the question")
	assert_eq(_memory.attitude, 3)

	_memory.clear()
	_reply(STALL, [_lookup()])
	_reply(ANSWER, [], {"attitude_delta": 2})
	await _brain.take_turn(QUESTION, Callable(), func(_stall: String) -> void: _brain.abandon_turn())
	assert_eq(_provider.received.size(), 3)
	assert_eq(_said(), ["player: " + QUESTION, "npc: " + STALL], "the player saw the stall, not the answer")
	assert_eq(_memory.attitude, 2)


func test_speech_streams_for_the_stall_and_then_for_the_answer() -> void:
	for speech: Array in [[STALL, [_lookup()]], [ANSWER, []]]:
		_provider.replies.append({"text": JSON.stringify({"speech": speech[0], "mood": "neutral",
				"actions": speech[1]}), "delay_sec": 0.2, "stream": true})
	var seen := []
	await _brain.take_turn(QUESTION, func(speech: String) -> void: seen.append(speech),
			func(_stall: String) -> void: seen.append("|"))
	var at := seen.find("|")
	assert_gt(at, 1)
	assert_eq(seen[at - 1], STALL)
	assert_true(ANSWER.begins_with(seen[at + 1]), "the answer streams from its own start")
	assert_eq(seen[-1], ANSWER)


func test_topics_are_found_by_id_name_or_alias_at_deep_or_common_depth() -> void:
	var ada := _world.get_npc("ada")
	var found := func(topic: String) -> String: return NpcKnowledge.find_topic(ada, _world, topic).get("id", "")
	for topic in ["millstones", "Millstones", "how to dress a grindstone"]:
		assert_eq(found.call(topic), "millstones", topic)
	assert_eq(found.call("harvest_fair"), "harvest_fair", "a common entry too")
	assert_eq(found.call("the mill and its millstones"), "millstones", "a deep one before a common one")
	for topic in ["farport", "moot law", ""]:
		assert_eq(found.call(topic), "", topic)


func test_lookup_is_listed_only_for_npcs_who_know_something_in_depth() -> void:
	var registry := NpcActionRegistry.create_default(null, null, _world)
	assert_string_contains(registry.describe_for_prompt(_world.get_npc("ada")), "\"type\": \"lookup\"")
	assert_false(registry.describe_for_prompt(_world.get_npc("bo")).contains("lookup"))
	assert_string_contains(NpcActionRegistry.create_default().validate(_lookup(), _world.get_npc("ada")),
			NpcWorldHooks.NOT_SUPPORTED, "without world data")


func test_the_prompt_names_the_topics_up_to_a_cap_those_that_came_up_first() -> void:
	var ada := _world.get_npc("ada")
	assert_eq(NpcKnowledge.deep_topics_text(ada, _world),
			PackedStringArray(["You know milling in depth. Topics to look up: millstones."]))
	for i in 30:
		_world.lore_entries["craft_%d" % i] = {"id": "craft_%d" % i, "name": "the craft%d" % i,
				"scopes": ["milling"], "text": "X"}
	var line := NpcKnowledge.deep_topics_text(ada, _world, ["What of craft29?"])[0]
	assert_string_contains(line, "look up: craft29, millstones, craft0,")
	assert_lte(line.length(), "You know milling in depth. Topics to look up: .".length()
			+ NpcKnowledge.DEEP_TOPICS_MAX_CHARS)
	assert_false(line.contains("craft28"))
	assert_eq(NpcKnowledge.find_topic(ada, _world, "craft28").id, "craft_28", "one left out is still found")


func test_the_text_looked_up_counts_towards_the_cap_on_lore_in_full() -> void:
	var entry := {"id": "x", "name": "x", "text": "X".repeat(WorldDataScript.LORE_TEXT_MAX)}
	var build := func(recalled: Dictionary) -> String:
		return NpcPromptBuilder.build_system_prompt("ada", _world, "", null, [], null, "", "", null, ["The fair?"],
				recalled)
	assert_string_contains(build.call({}), "FAIR_TEXT")
	assert_string_contains(build.call(entry), entry.text)
	assert_false(build.call(entry).contains("FAIR_TEXT"), "the mention stays in brief")
