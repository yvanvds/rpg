extends LlmTest
## Live NPC turn through the real `claude` CLI (smart tier). Skipped in CI and
## when `claude` is missing (see tests/llm_test.gd). Uses the owner's quota:
## one request.



func test_one_turn_through_the_cli_passes_schema_validation() -> void:
	var provider := ClaudeCliProvider.new()
	provider.load_settings()
	add_child_autofree(provider)
	var brain := NpcBrain.new("fizzwick", get_node("/root/WorldData"), provider)

	var streamed: Array[String] = []
	var turn: NpcTurnResult = await brain.take_turn("Hello, what are you working on?",
			func(_speech: String) -> void: streamed.append("speech"), Callable(),
			func(mood: String) -> void: streamed.append(mood))

	gut.p("%s in %.1f s; reply: %s" % [turn, turn.duration_sec, JSON.stringify(turn.reply)])
	assert_false(turn.fallback, turn.error)
	assert_eq(JsonSchemaLite.validate(turn.reply, NpcBrain.RESPONSE_SCHEMA), "")
	assert_ne(turn.speech, "")
	assert_has(NpcBrain.MOODS, turn.mood)
	assert_gt(streamed.size(), 1, "it streamed in")
	assert_eq(streamed[0] if not streamed.is_empty() else "", turn.mood,
			"the mood before the speech, for the face to show while it speaks (#286)")
	assert_eq(turn.accepted.size() + turn.rejected.size(), turn.reply.actions.size(),
			"every proposed action was either accepted or rejected")
