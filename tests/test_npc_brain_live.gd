extends LlmTest
## Live NPC turn through the real `claude` CLI (smart tier). Skipped in CI and
## when `claude` is missing (see tests/llm_test.gd). Uses the owner's quota:
## one request.

const NPC := {
	"name": "Fizzwick Brassbottom",
	"race": "gnome",
	"personality": "Eccentric, quick-talking and proud of his patents.",
	"goal": "Getting a steam-powered weather vane to stop pointing at the tavern.",
}


func test_one_turn_through_the_cli_passes_schema_validation() -> void:
	var provider := ClaudeCliProvider.new()
	provider.load_settings()
	add_child_autofree(provider)
	var brain := NpcBrain.new(NPC, provider)

	var turn: NpcTurnResult = await brain.take_turn("Hello, what are you working on?")

	gut.p("%s in %.1f s; reply: %s" % [turn, turn.duration_sec, JSON.stringify(turn.reply)])
	assert_false(turn.fallback, turn.error)
	assert_eq(JsonSchemaLite.validate(turn.reply, NpcBrain.RESPONSE_SCHEMA), "")
	assert_ne(turn.speech, "")
	assert_has(NpcBrain.MOODS, turn.mood)
	assert_eq(turn.accepted.size() + turn.rejected.size(), turn.reply.actions.size(),
			"every proposed action was either accepted or rejected")
