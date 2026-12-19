extends GutTest
## Tests for NpcMemory (the three memory layers), the remember action and
## the attitude, and how NpcBrain feeds the memory. Compaction runs against
## a FakeAiProvider.

class FakeClock:
	extends RefCounted
	var day := 3
	var hour := 14.25


const WorldDataScript := preload("res://scripts/world/world_data.gd")
const FIXTURE_DIR := "res://tests/fixtures/world/valid"

var _provider: FakeAiProvider
var _world: WorldDataScript
var _memory: NpcMemory
var _clock: FakeClock


func before_each() -> void:
	_provider = FakeAiProvider.new()
	add_child_autofree(_provider)
	_world = autofree(WorldDataScript.new())
	_world.load_dir(FIXTURE_DIR)
	_clock = FakeClock.new()
	_memory = NpcMemory.new("ada")
	_memory.clock = _clock


func _brain() -> NpcBrain:
	return NpcBrain.new("ada", _world, _provider, NpcActionRegistry.create_default(null, _memory), _memory)


func _reply(value: Variant, delay_sec := 0.0) -> void:
	_provider.replies.append({"text": JSON.stringify(value), "delay_sec": delay_sec})


func _say(speech: String, actions := [], extra := {}) -> void:
	var reply := {"speech": speech, "mood": "neutral", "actions": actions}
	reply.merge(extra)
	_reply(reply)


func _fill_recent(count: int, text: String) -> void:
	for i in count:
		_memory.add_line("player" if i % 2 == 0 else "npc", "%s %d" % [text, i])


# --- Layers ---


func test_a_new_memory_is_empty() -> void:
	assert_true(_memory.is_empty())
	assert_eq(_memory.attitude, 0)
	assert_eq(_memory.attitude_label(), "neutral")
	assert_eq(_memory.recent_threshold_chars, 1500, "from rpg/memory/recent_threshold_chars")
	assert_false(_memory.needs_compaction())


func test_lines_are_kept_verbatim_with_the_game_time() -> void:
	var line := _memory.add_line("player", "My name is Tamsin.")
	assert_eq(line, {"speaker": "player", "text": "My name is Tamsin.", "day": 3, "time": "14:15"})
	_memory.add_line("npc", "Heard it from Bo.", "bo")
	assert_eq(_memory.recent[1].source, "bo", "a line can carry its source")
	assert_eq(_memory.recent_chars(), 18 + 17)
	_memory.clock = null
	assert_eq(_memory.add_line("player", "x").day, 0, "no clock: day 0")


func test_attitude_labels() -> void:
	for pair in [[-100, "hostile"], [-60, "hostile"], [-59, "wary"], [-20, "wary"], [-19, "neutral"],
			[19, "neutral"], [20, "friendly"], [59, "friendly"], [60, "devoted"], [100, "devoted"]]:
		assert_eq(NpcMemory.label_for_attitude(pair[0]), pair[1], str(pair[0]))


func test_to_dict_and_from_dict_round_trip_every_layer() -> void:
	_memory.add_line("player", "Hello.")
	_memory.add_line("npc", "Hm.", "bo")
	_memory.add_fact("Their name is Tamsin.")
	_memory.add_fact("Owes Bo a coin.", "bo")
	_memory.summary = "I met a stranger."
	_memory.change_attitude(7, "happy")
	var data := _memory.to_dict()
	assert_eq(data.attitude_label, "neutral")
	# Through JSON, as on disk: numbers come back as floats.
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(data))
	var copy := NpcMemory.new("ada")
	copy.from_dict(parsed)
	assert_eq(copy.to_dict(), data)
	assert_eq(copy.recent, _memory.recent)
	assert_eq(copy.facts, _memory.facts)
	assert_typeof(copy.recent[0].day, TYPE_INT)
	assert_eq(copy.attitude, 7)
	assert_eq(copy.last_mood, "happy")


func test_from_dict_tolerates_hand_edits() -> void:
	_memory.from_dict({"attitude": 500, "facts": ["not a dict", {"fact": "Likes cats."}],
			"recent": [{"text": "Hi", "speaker": "someone"}], "summary": "x".repeat(5000)})
	assert_eq(_memory.attitude, NpcMemory.ATTITUDE_MAX)
	assert_eq(_memory.facts, [{"fact": "Likes cats.", "day": 0, "time": ""}])
	assert_eq(_memory.recent, [{"speaker": "player", "text": "Hi", "day": 0, "time": ""}])
	assert_eq(_memory.summary.length(), NpcMemory.SUMMARY_MAX_CHARS)


# --- remember ---


func test_remember_adds_a_fact_with_the_game_time() -> void:
	_say("Tamsin. I'll remember that.", [{"type": "remember", "fact": "  Their name is Tamsin.  "}])
	var turn: NpcTurnResult = await _brain().take_turn("I'm Tamsin.")
	assert_eq(turn.rejected, [])
	assert_eq(turn.accepted, [{"type": "remember", "fact": "  Their name is Tamsin.  "}])
	assert_eq(_memory.facts, [{"fact": "Their name is Tamsin.", "day": 3, "time": "14:15"}])


func test_remember_is_validated() -> void:
	_memory.add_fact("Their name is Tamsin.")
	var too_long := "x".repeat(NpcMemory.MAX_FACT_CHARS + 1)
	_say("Hm.", [
		{"type": "remember", "fact": ""},
		{"type": "remember", "fact": "   "},
		{"type": "remember", "fact": too_long},
		{"type": "remember", "fact": 42},
		{"type": "remember"},
		{"type": "remember", "fact": "their NAME is tamsin."},
		{"type": "remember", "fact": "x".repeat(NpcMemory.MAX_FACT_CHARS)},
	])
	var turn: NpcTurnResult = await _brain().take_turn("Remember all this.")
	var reasons := turn.rejected.map(func(r: Dictionary) -> String: return r.reason)
	assert_eq(reasons, [
		"\"fact\" is empty",
		"\"fact\" is empty",
		"\"fact\" is %d characters long; the most is %d" % [NpcMemory.MAX_FACT_CHARS + 1, NpcMemory.MAX_FACT_CHARS],
		"\"fact\" must be a string, got %s" % JSON.stringify(42.0),
		"missing \"fact\"",
		"already remembered",
	])
	assert_eq(turn.accepted.size(), 1, "a fact of the longest length is fine")
	assert_eq(_memory.facts.size(), 2)


func test_remember_is_refused_when_the_memory_is_full() -> void:
	for i in NpcMemory.MAX_FACTS + NpcMemory.FACT_OVERFLOW:
		assert_eq(_memory.check_fact("Fact %d" % i), "")
		_memory.add_fact("Fact %d" % i)
	assert_eq(_memory.check_fact("One more"), "memory is full until it is tidied")
	assert_true(_memory.needs_compaction(), "too many facts: the next compaction tidies them")


func test_remember_without_a_memory_is_rejected() -> void:
	var registry := NpcActionRegistry.create_default()
	assert_eq(registry.validate({"type": "remember", "fact": "Hi"}, {}), "memory is not supported yet here")
	assert_eq(registry.validate({"type": "remember", "fact": ""}, {}), "\"fact\" is empty", "the shape is checked first")


# --- Attitude ---


func test_attitude_moves_by_attitude_delta_clamped_per_turn() -> void:
	var brain := _brain()
	_say("Wonderful!", [], {"attitude_delta": 50})
	var turn: NpcTurnResult = await brain.take_turn("I saved your mill.")
	assert_eq(turn.attitude_delta, NpcMemory.MAX_ATTITUDE_DELTA, "+50 is clamped to the per-turn bound")
	assert_eq(_memory.attitude, 10)
	_say("Liar!", [], {"attitude_delta": -50})
	turn = await brain.take_turn("I lied.")
	assert_eq(turn.attitude_delta, -10)
	assert_eq(_memory.attitude, 0)
	_say("Fine.", [], {"attitude_delta": 3.6})
	turn = await brain.take_turn("Sorry.")
	assert_eq(turn.attitude_delta, 4, "rounded to a whole number")


func test_without_attitude_delta_the_mood_nudges_the_attitude() -> void:
	_reply({"speech": "Ha!", "mood": "happy", "actions": []})
	var turn: NpcTurnResult = await _brain().take_turn("A joke.")
	assert_eq(turn.attitude_delta, 1)
	assert_eq(_memory.last_mood, "happy")
	assert_eq(_memory.change_attitude(null, "angry"), -2)
	assert_eq(_memory.change_attitude("lots", "curious"), 0, "not a number: the mood decides")
	assert_eq(_memory.change_attitude(INF, "neutral"), 0)


func test_attitude_stays_within_its_range() -> void:
	_memory.attitude = 95
	assert_eq(_memory.change_attitude(10, "happy"), 5)
	assert_eq(_memory.attitude, NpcMemory.ATTITUDE_MAX)
	_memory.attitude = -98
	assert_eq(_memory.change_attitude(-10, "angry"), -2)
	assert_eq(_memory.attitude, NpcMemory.ATTITUDE_MIN)


func test_a_fallback_turn_changes_no_memory() -> void:
	_provider.replies.append({"error": "boom"})
	var turn: NpcTurnResult = await _brain().take_turn("Hello?")
	assert_true(turn.fallback)
	assert_true(_memory.is_empty(), "the player will send the line again")


# --- The brain and the memory ---


func test_every_exchange_goes_into_the_recent_layer() -> void:
	_say("Good day.")
	await _brain().take_turn("Hello, Ada.")
	assert_eq(_memory.recent.map(func(l: Dictionary) -> String: return "%s: %s" % [l.speaker, l.text]),
			["player: Hello, Ada.", "npc: Good day."])


func test_the_next_conversation_sees_the_earlier_one_in_its_system_prompt() -> void:
	var first := _brain()
	_say("Good day.", [{"type": "remember", "fact": "Their name is Tamsin."}])
	await first.take_turn("Hello, I'm Tamsin.")
	_say("Still here.")
	await first.take_turn("Still there?")
	var own_prompt := _provider.received[-1].system_prompt
	assert_false(own_prompt.contains("Hello, I'm Tamsin."), "this conversation's lines are in the user message only")
	assert_string_contains(own_prompt, "- Their name is Tamsin.", "a fact counts at once")

	var second := _brain()
	_say("Tamsin! Back again.")
	await second.take_turn("Remember me?")
	var prompt := _provider.received[-1].system_prompt
	assert_string_contains(prompt, "- Their name is Tamsin.")
	assert_string_contains(prompt, "[day 3, 14:15] Player: Hello, I'm Tamsin.\n[day 3, 14:15] Ada: Good day.")
	assert_false(_provider.received[-1].user_message.contains("Hello, I'm Tamsin."), "it is not a line of this talk")


func test_an_abandoned_turn_keeps_what_the_npc_heard_but_not_what_it_said() -> void:
	var brain := _brain()
	_say("I'll not forget that, Tamsin.", [{"type": "remember", "fact": "Their name is Tamsin."}],
			{"attitude_delta": 4})
	_provider.replies[-1].delay_sec = 0.3
	var out := {}
	var run := func() -> void: out.turn = await brain.take_turn("I'm Tamsin, and I fixed your wheel.")
	run.call()
	brain.abandon_turn()  # The player closed the conversation.
	await wait_until(func() -> bool: return out.has("turn"), 5.0, "the turn finishes")
	var turn: NpcTurnResult = out.turn
	assert_false(turn.fallback, turn.error)
	assert_eq(_memory.facts.size(), 1, "the fact is kept: the NPC heard it")
	assert_eq(_memory.attitude, 4, "and so is the attitude")
	assert_eq(_memory.recent.map(func(l: Dictionary) -> String: return l.speaker), ["player"],
			"the speech the player never saw is not remembered")


# --- Compaction ---


func test_lines_to_fold_brings_the_recent_layer_to_half_the_threshold() -> void:
	_memory.recent_threshold_chars = 100
	_fill_recent(4, "x".repeat(18))  # 4 lines of 20 characters
	assert_eq(_memory.lines_to_fold(), 0, "under the threshold")
	assert_false(_memory.needs_compaction())
	_fill_recent(2, "y".repeat(18))  # 120 characters now
	assert_true(_memory.needs_compaction())
	assert_eq(_memory.lines_to_fold(), 4, "down to 40 characters, at most 50")


func test_compaction_folds_the_oldest_lines_into_a_new_summary() -> void:
	_memory.recent_threshold_chars = 100
	_memory.summary = "OLD_SUMMARY"
	_memory.add_fact("Their name is Tamsin.")
	var facts_before := _memory.facts.duplicate(true)
	_fill_recent(6, "z".repeat(18))
	var newest := _memory.recent.slice(4)
	_provider.replies.append({"text": JSON.stringify({"summary": "  I met Tamsin twice.  ", "drop_facts": []})})
	watch_signals(_memory)

	assert_true(await _memory.compact(_provider, _world.get_npc("ada")))
	assert_signal_emitted_with_parameters(_memory, "compacted", [true])
	assert_eq(_memory.summary, "I met Tamsin twice.", "the summary is replaced by the model's")
	assert_eq(_memory.recent, newest, "the folded lines are gone, the newest kept")
	assert_eq(_memory.facts, facts_before, "facts are never compacted")
	assert_false(_memory.compacting)

	var job: AiJob = _provider.received[0]
	assert_eq(job.tier, AiProvider.TIER_FAST)
	assert_eq(job.schema, NpcMemory.COMPACTION_SCHEMA)
	assert_string_contains(job.system_prompt, "Ada")
	assert_string_contains(job.system_prompt, "first person")
	assert_string_contains(job.user_message, "Your summary so far:\nOLD_SUMMARY")
	assert_string_contains(job.user_message, "[day 3, 14:15] Player: %s 0" % "z".repeat(18))
	assert_string_contains(job.user_message, "[day 3, 14:15] Ada: %s 3" % "z".repeat(18))
	assert_false(job.user_message.contains("%s 4" % "z".repeat(18)), "the kept lines are not sent")
	assert_string_contains(job.user_message, "1. Their name is Tamsin.")
	assert_string_contains(job.user_message, "Leave \"drop_facts\" empty.")


func test_a_failed_compaction_changes_nothing() -> void:
	_memory.recent_threshold_chars = 100
	_memory.summary = "OLD"
	_fill_recent(6, "z".repeat(18))
	var before := _memory.to_dict()
	_provider.replies.append({"error": "the model is away"})
	watch_signals(_memory)
	assert_false(await _memory.compact(_provider, _world.get_npc("ada")))
	assert_signal_emitted_with_parameters(_memory, "compacted", [false])
	assert_eq(_memory.to_dict(), before)

	_provider.replies.append({"text": JSON.stringify({"summary": "  ", "drop_facts": []})})
	assert_false(await _memory.compact(_provider, _world.get_npc("ada")), "an empty summary is refused")
	assert_eq(_memory.to_dict(), before)


func test_a_summary_wrapped_in_json_fails_the_compaction() -> void:
	_memory.recent_threshold_chars = 100
	_memory.summary = "OLD"
	for i in NpcMemory.MAX_FACTS + 1:
		_memory.add_fact("Fact %d" % i)
	_fill_recent(6, "z".repeat(18))
	var before := _memory.to_dict()
	var wrapped := " \n" + JSON.stringify({"summary": "I met Tamsin.", "drop_facts": [1]})
	_provider.replies.append({"text": JSON.stringify({"summary": wrapped, "drop_facts": [1]})})
	watch_signals(_memory)
	assert_false(await _memory.compact(_provider, _world.get_npc("ada")))
	assert_signal_emitted_with_parameters(_memory, "compacted", [false])
	assert_eq(_memory.to_dict(), before, "nothing changes")
	assert_false(_provider.received[0].system_prompt.contains("JSON"), "the schema asks for it, not the prompt")

	_provider.replies.append({"text": JSON.stringify({"summary": "I met Tamsin.", "drop_facts": [1]})})
	assert_true(await _memory.compact(_provider, _world.get_npc("ada")), "it is tried again")
	assert_eq(_memory.summary, "I met Tamsin.")


func test_lines_added_while_compacting_are_kept() -> void:
	_memory.recent_threshold_chars = 100
	_fill_recent(6, "z".repeat(18))
	_provider.replies.append({"text": JSON.stringify({"summary": "S", "drop_facts": []}), "delay_sec": 0.2})
	var out := {}
	var run := func() -> void: out.ok = await _memory.compact(_provider, _world.get_npc("ada"))
	run.call()
	assert_true(_memory.compacting)
	assert_false(await _memory.compact(_provider, _world.get_npc("ada")), "one compaction at a time")
	_memory.add_line("player", "NEW LINE")
	await wait_until(func() -> bool: return out.has("ok"), 5.0, "the compaction finishes")
	assert_true(out.ok)
	assert_eq(_memory.recent.size(), 3)
	assert_eq(_memory.recent[-1].text, "NEW LINE")


func test_compaction_forgets_the_facts_the_model_calls_least_important() -> void:
	for i in NpcMemory.MAX_FACTS + 2:
		_memory.add_fact("Fact %d" % i)
	assert_true(_memory.needs_compaction())
	_provider.replies.append({"text": JSON.stringify({"summary": "S", "drop_facts": [3, 7]})})
	assert_true(await _memory.compact(_provider, _world.get_npc("ada")))
	assert_string_contains(_provider.received[0].user_message,
			"You can only hold 8 facts. In \"drop_facts\", name the numbers of the 2 least important ones")
	assert_string_contains(_provider.received[0].user_message, "There are no new talks to fold in")
	assert_eq(_memory.facts.size(), NpcMemory.MAX_FACTS)
	var left := _memory.facts.map(func(f: Dictionary) -> String: return f.fact)
	assert_does_not_have(left, "Fact 2")
	assert_does_not_have(left, "Fact 6")
	assert_has(left, "Fact 0")


func test_bad_drop_numbers_fall_back_to_the_oldest_facts() -> void:
	var held := [{"fact": "a"}, {"fact": "b"}, {"fact": "c"}, {"fact": "d"}]
	assert_eq(NpcMemory.facts_to_drop(held, [9, 0, -1, "x"], 2), [held[0], held[1]])
	assert_eq(NpcMemory.facts_to_drop(held, [4, 4], 2), [held[3], held[0]], "a repeat counts once")
	assert_eq(NpcMemory.facts_to_drop(held, null, 1), [held[0]])
	assert_eq(NpcMemory.facts_to_drop(held, [2, 3, 4], 2), [held[1], held[2]], "no more than asked")
