extends GutTest
## Tests for NpcBrain (the NPC turn protocol), driven through FakeAiProvider.

## Hooks that allow walking only, and record it.
class WalkOnlyHooks:
	extends NpcWorldHooks
	var walked: Array[String] = []

	func check_walk_to(_npc: Dictionary, _place_id: String) -> String:
		return ""

	func apply_walk_to(_npc: Dictionary, place_id: String) -> void:
		walked.append(place_id)


const WorldDataScript := preload("res://scripts/world/world_data.gd")
const FIXTURE_DIR := "res://tests/fixtures/world/valid"

var _provider: FakeAiProvider
var _hooks: WalkOnlyHooks
var _brain: NpcBrain


func before_each() -> void:
	_provider = FakeAiProvider.new()
	add_child_autofree(_provider)
	_hooks = WalkOnlyHooks.new()
	var world: WorldDataScript = autofree(WorldDataScript.new())
	world.load_dir(FIXTURE_DIR)
	_brain = NpcBrain.new("ada", world, _provider, NpcActionRegistry.create_default(_hooks))


func _reply(value: Variant) -> void:
	_provider.replies.append({"text": JSON.stringify(value)})


func test_valid_reply_gives_speech_mood_and_accepted_actions() -> void:
	_reply({
		"speech": "Follow me to the forge!",
		"mood": "happy",
		"actions": [{"type": "walk_to", "target": "forge"}, {"type": "none"}],
	})
	var turn: NpcTurnResult = await _brain.take_turn("Show me your forge.")
	assert_false(turn.fallback, turn.error)
	assert_eq(turn.speech, "Follow me to the forge!")
	assert_eq(turn.mood, "happy")
	assert_eq(turn.accepted, [{"type": "walk_to", "target": "forge"}, {"type": "none"}])
	assert_eq(turn.rejected, [])
	assert_eq(_hooks.walked, ["forge"], "accepted actions are applied")


func test_brain_holds_the_npc_sheet_from_the_world() -> void:
	assert_eq(_brain.npc_id, "ada")
	assert_eq(_brain.npc.name, "Ada")


func test_request_uses_smart_tier_schema_and_prompts() -> void:
	_reply({"speech": "Hm?", "mood": "neutral", "actions": []})
	await _brain.take_turn("Hello, what are you working on?")
	var job: AiJob = _provider.received[0]
	assert_eq(job.tier, AiProvider.TIER_SMART)
	assert_eq(job.schema, NpcBrain.RESPONSE_SCHEMA)
	assert_string_contains(job.system_prompt, "You are Ada")
	assert_string_contains(job.system_prompt, "ADA_PERSONALITY")
	assert_string_contains(job.system_prompt, "LORE_PREMISE_MARKER", "the prompt is built from the world data")
	assert_string_contains(job.system_prompt, "\"type\": \"give_item\"", "the action list is in the prompt")
	assert_string_contains(job.user_message, "Hello, what are you working on?")


func test_the_prompt_says_who_the_player_appears_to_be() -> void:
	_brain.memory = NpcMemory.new("ada")
	_brain.player_name = "Tamsin"
	_brain.player_looks = CharacterAppearance.preset("dwarf")
	_reply({"speech": "Morning.", "mood": "neutral", "actions": []})
	_reply({"speech": "Tamsin, then.", "mood": "neutral", "actions": []})
	await _brain.take_turn("Good morning.")
	await _brain.take_turn("I'm Tamsin.")
	assert_string_contains(_provider.received[0].system_prompt,
			"The player, as you see them:\nThey are a dwarf. You do not know their name, unless they tell you.")
	assert_false(_provider.received[0].system_prompt.contains("Tamsin"))
	assert_false(_provider.received[1].system_prompt.contains("Tamsin"), "told only in this turn's line")
	_reply({"speech": "Aye.", "mood": "neutral", "actions": []})
	await _brain.take_turn("Nice mill.")
	assert_string_contains(_provider.received[2].system_prompt,
			"They are a dwarf. You have learnt their name: Tamsin.", "heard last turn, so remembered")


func test_unknown_action_type_is_rejected_with_a_reason() -> void:
	_reply({"speech": "Abracadabra!", "mood": "curious", "actions": [{"type": "cast_fireball"}]})
	var turn: NpcTurnResult = await _brain.take_turn("Do magic.")
	assert_false(turn.fallback)
	assert_eq(turn.accepted, [])
	assert_eq(turn.rejected, [{"action": {"type": "cast_fireball"}, "reason": "unknown action type \"cast_fireball\""}])


func test_action_with_bad_params_is_rejected_and_others_still_apply() -> void:
	_reply({
		"speech": "Here, and off I go.",
		"mood": "neutral",
		"actions": [
			{"type": "give_item", "item_id": "cog", "count": -2},
			{"type": "walk_to", "target": "forge"},
		],
	})
	var turn: NpcTurnResult = await _brain.take_turn("Give me cogs.")
	assert_eq(turn.accepted, [{"type": "walk_to", "target": "forge"}])
	assert_eq(turn.rejected.size(), 1)
	assert_eq(turn.rejected[0].action.type, "give_item")
	assert_string_contains(turn.rejected[0].reason, "\"count\" must be a whole number")
	assert_eq(_hooks.walked, ["forge"])


func test_unsupported_world_action_is_dropped_not_applied() -> void:
	_reply({"speech": "Take it.", "mood": "happy", "actions": [{"type": "give_item", "item_id": "cog"}]})
	var turn: NpcTurnResult = await _brain.take_turn("Gift?")
	assert_eq(turn.accepted, [])
	assert_string_contains(turn.rejected[0].reason, NpcWorldHooks.NOT_SUPPORTED)


func test_malformed_reply_falls_back() -> void:
	_provider.replies.append({"text": "Well, hello there! {not json"})
	var turn: NpcTurnResult = await _brain.take_turn("Hi")
	assert_true(turn.fallback)
	assert_eq(turn.speech, "Ada seems lost in thought.")
	assert_eq(turn.mood, "neutral")
	assert_eq(turn.accepted, [])
	assert_string_contains(turn.error, "not valid JSON")


func test_empty_reply_falls_back() -> void:
	_provider.replies.append({"text": ""})
	var turn: NpcTurnResult = await _brain.take_turn("Hi")
	assert_true(turn.fallback)
	assert_eq(turn.speech, "Ada seems lost in thought.")


func test_reply_off_schema_falls_back() -> void:
	_reply({"speech": "Grr.", "mood": "hangry", "actions": []})
	var turn: NpcTurnResult = await _brain.take_turn("Hi")
	assert_true(turn.fallback)
	assert_string_contains(turn.error, "$.mood")


func test_blank_speech_falls_back() -> void:
	_reply({"speech": "   ", "mood": "happy", "actions": []})
	var turn: NpcTurnResult = await _brain.take_turn("Hi")
	assert_true(turn.fallback)
	assert_eq(turn.error, "reply has no speech")


func test_provider_error_falls_back() -> void:
	_provider.replies.append({"error": "timed out after 60.0 s"})
	var turn: NpcTurnResult = await _brain.take_turn("Hi")
	assert_true(turn.fallback)
	assert_eq(turn.error, "timed out after 60.0 s")


func test_history_feeds_the_next_turn() -> void:
	_reply({"speech": "Patented, every one.", "mood": "happy", "actions": []})
	_reply({"speech": "Certainly not.", "mood": "annoyed", "actions": []})
	await _brain.take_turn("Nice gears.")
	await _brain.take_turn("Can I borrow one?")
	assert_string_contains(_provider.received[1].user_message,
			"Player: Nice gears.\nAda: Patented, every one.")
	assert_eq(_brain.history.size(), 4)


func test_fallback_speech_is_not_remembered() -> void:
	_provider.replies.append({"text": "oops"})
	await _brain.take_turn("Hi")
	assert_eq(_brain.history, [{"speaker": "player", "text": "Hi"}])


func test_history_is_capped() -> void:
	_brain.max_history = 3
	for i in 3:
		_reply({"speech": "Line %d" % i, "mood": "neutral", "actions": []})
		await _brain.take_turn("Q%d" % i)
	assert_eq(_brain.history.size(), 3)
	assert_eq(_brain.history[-1].text, "Line 2")


func test_partial_speech_reads_the_speech_so_far() -> void:
	assert_eq(NpcBrain.partial_speech(""), "")
	assert_eq(NpcBrain.partial_speech("{\"spe"), "")
	assert_eq(NpcBrain.partial_speech("{\"speech\": \""), "")
	assert_eq(NpcBrain.partial_speech("{\"speech\": \"Well met"), "Well met")
	assert_eq(NpcBrain.partial_speech("{\"speech\":\"  Well met\", \"mood\": \"happy\""), "Well met")
	assert_eq(NpcBrain.partial_speech("{\"mood\": \"sad\", \"speech\": \"Oh"), "Oh", "speech need not come first")
	assert_eq(NpcBrain.partial_speech("{\"speech\": \"She said \\\"no\\\" twice"), "She said \"no\" twice")
	assert_eq(NpcBrain.partial_speech("{\"speech\": \"Line one\\nline two"), "Line one\nline two")
	assert_eq(NpcBrain.partial_speech("{\"speech\": \"caf\\u00e9!"), "café!")
	assert_eq(NpcBrain.partial_speech("{\"speech\": \"cut \\"), "cut ", "a cut-off escape is left out")
	assert_eq(NpcBrain.partial_speech("{\"speech\": \"cut \\u00"), "cut ", "a cut-off \\u escape is left out")


func test_partial_mood_reads_the_mood_once_it_is_there() -> void:
	assert_eq(NpcBrain.partial_mood(""), "")
	assert_eq(NpcBrain.partial_mood("{\"mood\": \"ang"), "", "cut off")
	assert_eq(NpcBrain.partial_mood("{\"mood\": \"angry\""), "angry")
	assert_eq(NpcBrain.partial_mood("{ \"mood\":\"sad\", \"speech\": \"Oh"), "sad")
	assert_eq(NpcBrain.partial_mood("{\"mood\": \"hangry\", \"speech\": \"Oh"), "", "not a mood")
	assert_eq(NpcBrain.partial_mood("{\"speech\": \"A \\\"mood\\\": \\\"sad\\\""), "", "what it says is no mood")
	assert_eq(NpcBrain.partial_mood("{\"speech\": \"She said \\\"no\\\".\", \"mood\": \"sad\""), "sad", "it may come last")


func test_streamed_turn_shows_the_speech_as_it_arrives() -> void:
	var reply := {"mood": "happy", "speech": "Gears, cogs and a great deal of patience.", "actions": []}
	_provider.replies.append({"text": JSON.stringify(reply, "", false), "delay_sec": 0.4, "stream": true})
	var seen: Array[String] = []
	var moods: Array[String] = []
	var turn: NpcTurnResult = await _brain.take_turn("What are you making?",
			func(speech: String) -> void:
				assert_eq(moods, ["happy"] as Array[String], "the mood before the speech, once")
				seen.append(speech),
			Callable(), func(mood: String) -> void: moods.append(mood))
	assert_false(turn.fallback, turn.error)
	assert_gt(seen.size(), 2, "the speech came in pieces")
	for i in range(1, seen.size()):
		assert_true(seen[i].begins_with(seen[i - 1]) and seen[i] != seen[i - 1], "each piece extends the last")
	assert_eq(seen[-1], reply.speech, "the whole speech by the end")
	assert_eq(turn.speech, reply.speech)
