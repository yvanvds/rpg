extends LlmTest
## End-to-end run of the NPC chat debug scene against the real `claude` CLI:
## the CLI bridge proof. Skipped in CI and when `claude` is missing (see
## tests/llm_test.gd). Uses the owner's quota: one smart-tier request.

const SCENE := preload("res://scenes/debug/npc_chat_debug.tscn")
const TIMEOUT_MSEC := 90000


func test_cli_reply_arrives_while_frames_advance() -> void:
	var scene: Control = SCENE.instantiate()
	add_child_autofree(scene)
	scene.use_provider("claude_cli")
	assert_true(scene.current_provider() is ClaudeCliProvider)
	var spinner: Control = scene.get_node("%Spinner")
	watch_signals(scene)

	scene.get_node("%MessageInput").text = "Hello, what are you working on?"
	scene.get_node("%SendButton").pressed.emit()

	var start_frames: int = spinner.frames
	var start_msec := Time.get_ticks_msec()
	var last := start_msec
	var longest_gap_msec := 0
	while scene.busy and Time.get_ticks_msec() - start_msec < TIMEOUT_MSEC:
		await get_tree().process_frame
		var now := Time.get_ticks_msec()
		longest_gap_msec = maxi(longest_gap_msec, now - last)
		last = now

	assert_false(scene.busy, "the reply arrived within the timeout")
	assert_signal_emitted(scene, "turn_finished")
	var turn: NpcTurnResult = get_signal_parameters(scene, "turn_finished")[0]
	var frames: int = spinner.frames - start_frames
	gut.p("reply in %.1f s over %d spinner frames, longest frame gap %d ms: %s"
			% [turn.duration_sec, frames, longest_gap_msec, turn.speech])
	assert_false(turn.fallback, turn.error)
	assert_string_contains(scene.get_node("%ConversationLog").get_parsed_text(),
			"Fizzwick Brassbottom: " + turn.speech)
	assert_gt(frames, 30, "the spinner kept animating during the request")
	assert_lt(longest_gap_msec, 250, "no frame waited on the CLI")
