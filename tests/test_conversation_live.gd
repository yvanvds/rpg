extends LlmTest
## End-to-end against the real `claude` CLI: free-text conversations in the
## village (scenes/world/village.tscn) through the Conversation UI. Talks to
## Marta and Fizzwick, asks each about the other, and expects in-character
## replies that name the other; then asks Marta to go to the well and checks
## that she walks there once the conversation is closed. The transcripts are
## printed. Skipped in CI and when `claude` is missing (see
## tests/llm_test.gd). Uses the owner's quota: three smart-tier requests.

const SCENE := preload("res://scenes/world/village.tscn")
const AiAutoload := preload("res://scripts/ai/ai.gd")
const TIME_SCALE := 2.0
const ARRIVAL_RADIUS := 3.0
## Real seconds to allow for a reply.
const REPLY_TIMEOUT := 90.0
const WALK_TIMEOUT := 40.0

var _village: Village
var _spawner: NpcSpawner
var _player: Player
var _conversation: Conversation
var _clock: Node
var _saved_clock := {}
var _first_words_sec := -1.0
var _streamed := 0


func before_all() -> void:
	_clock = get_tree().root.get_node("GameClock")
	_saved_clock = {"paused": _clock.paused, "hour": _clock.hour}
	_clock.paused = true
	_clock.set_time(8.0)  # Marta at the tavern, Fizzwick at his workshop.
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_spawner = _village.get_node("Npcs")
	_conversation = _village.conversation
	_conversation.provider = AiAutoload.create_provider(AiAutoload.PROVIDER_CLAUDE_CLI)
	add_child(_conversation.provider)
	if not _village.is_navigation_ready():
		await wait_for_signal(_village.navigation_ready, 30.0, "navigation mesh baked")
	Engine.time_scale = TIME_SCALE


func after_all() -> void:
	Engine.time_scale = 1.0
	_conversation.close()
	_clock.set_time(_saved_clock.hour)
	_clock.paused = _saved_clock.paused
	var provider := _conversation.provider
	_village.free()
	provider.free()


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


## Walks the player up to [param npc] (puts it 1.5 m in front) and presses
## the interact action.
func _talk_to(npc: Npc) -> void:
	await wait_until(func() -> bool: return npc.state == Npc.State.AT_PLACE, WALK_TIMEOUT,
			"%s at their place" % npc.npc_id)
	var offset := Vector3(0.0, 0.0, 1.5)
	_player.global_position = npc.global_position + offset + Vector3.UP * 0.5
	_player.velocity = Vector3.ZERO
	_player.look_toward(-offset.normalized())
	await wait_physics_frames(3)
	assert_eq(_player.current_interactable, npc.interactable, "%s is offered" % npc.display_name())
	_player.interact()
	assert_true(_conversation.is_open() and _conversation.npc == npc, "talking to %s" % npc.display_name())


## Sends [param text] and waits for the reply; returns the turn. Records when
## the first words showed in [member _first_words_sec] and how many streamed
## updates there were in [member _streamed].
func _say(text: String) -> NpcTurnResult:
	watch_signals(_conversation)
	var start := Time.get_ticks_msec()
	var stats := {"first": -1.0, "count": 0}
	var on_streamed := func(_speech: String) -> void:
		if stats.first < 0.0:
			stats.first = (Time.get_ticks_msec() - start) / 1000.0
		stats.count += 1
	_conversation.speech_streamed.connect(on_streamed)
	_conversation.send_message(text)
	await wait_for_signal(_conversation.turn_finished, REPLY_TIMEOUT, "the reply")
	_conversation.speech_streamed.disconnect(on_streamed)
	_first_words_sec = stats.first
	_streamed = stats.count
	gut.p("first words after %.1f s, the whole reply after %.1f s, %d streamed updates"
			% [stats.first, (Time.get_ticks_msec() - start) / 1000.0, stats.count])
	assert_signal_emitted(_conversation, "turn_finished", "a reply came")
	if get_signal_parameters(_conversation, "turn_finished") == null:
		return NpcTurnResult.new()
	var turn: NpcTurnResult = get_signal_parameters(_conversation, "turn_finished")[0]
	if not turn.rejected.is_empty():
		gut.p("  rejected: %s" % JSON.stringify(turn.rejected))
	return turn


func _print_transcript() -> void:
	gut.p("---- transcript with %s ----\n%s\n----" % [_conversation.npc.display_name(),
			_conversation.get_transcript_text()])


func test_two_npcs_talk_about_each_other_and_one_walks_to_the_well() -> void:
	var marta := _spawner.get_npc("marta")
	var fizzwick := _spawner.get_npc("fizzwick")

	await _talk_to(marta)
	var turn := await _say("Good morning! What do you make of Fizzwick, the gnome tinkerer?")
	assert_false(turn.fallback, turn.error)
	assert_string_contains(turn.speech.to_lower(), "fizzwick", "Marta talks about Fizzwick")
	assert_gt(_streamed, 3, "the speech streamed in")
	assert_gt(_first_words_sec, 0.0)
	_print_transcript()
	_conversation.close()

	await _talk_to(fizzwick)
	turn = await _say("Hello there. What do you think of Marta, who keeps the tavern?")
	assert_false(turn.fallback, turn.error)
	assert_string_contains(turn.speech.to_lower(), "marta", "Fizzwick talks about Marta")
	_print_transcript()
	_conversation.close()

	await _talk_to(marta)
	turn = await _say("Marta, would you walk over to the well now? I'll meet you there in a moment.")
	assert_false(turn.fallback, turn.error)
	_print_transcript()
	assert_has(turn.accepted, {"type": "walk_to", "target": "well"}, "she agrees to go to the well")
	assert_true(marta.is_talking(), "she stays for the rest of the conversation")
	_conversation.close()
	assert_true(await wait_until(func() -> bool:
		return marta.current_place == "well" and marta.state == Npc.State.AT_PLACE \
				and _flat(marta.global_position - _village.get_place_position("well")).length() < ARRIVAL_RADIUS,
		WALK_TIMEOUT, "Marta walks to the well"), "after the conversation she walked to the well")
