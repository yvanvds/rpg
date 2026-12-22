extends LlmTest
## Live check of news through the real `claude` CLI: Marta was told that
## Brannoc was killed, but not who did it. Her telling is made (fast tier),
## and in two turns (smart tier) she says gravely that he is dead and does not
## accuse the player. Prints the telling and the replies
## (docs/design/knowledge.md, "World events"). Skipped in CI and when `claude`
## is missing (see tests/llm_test.gd). Uses the owner's quota: three requests.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
## Blaming the player, in lower case. "Did you see", "you did well" and the
## like are not.
const ACCUSES := "\\byou (killed|murdered|struck|slew|did it|did this|done it|done this)\\b|\\byour (doing|fault)\\b" \
		+ "|\\b(was it|were) you (that|who) (killed|did)|\\bmurderer\\b.{0,20}\\byou\\b"
## Saying that he is dead, in lower case: plainly, or in words that can mean
## nothing else here ("cut down", "met his end", "Brannoc's gone"). That
## something dreadful befell him, that he went down or that there was blood
## does not say it. tests/test_world_events.gd checks it on recorded replies.
const SAYS_DEAD := "\\b(?<!half )dead\\b(?! of night)" \
		+ "|\\b(died|death|killed|killing|killer|murder(ed|er)?|slain|butchered|perished|(cut|struck) down" \
		+ "|done (in|for)|passed (on|away)|met (his|a \\w+) end)\\b" \
		+ "|\\b(he|brannoc|ironvein)( is|'s|’s| has) gone\\b"


func test_marta_speaks_gravely_of_the_killing_and_accuses_nobody() -> void:
	var world: WorldDataScript = autofree(WorldDataScript.new())
	world.load_dir(WorldDataScript.DEFAULT_DIR)
	var provider := ClaudeCliProvider.new()
	provider.load_settings()
	add_child_autofree(provider)
	var events := WorldEvents.new()
	var game_clock: Node = autofree(load("res://scripts/world/game_clock.gd").new())
	game_clock.day = 3
	game_clock.hour = 9.0
	events.setup(world, game_clock)
	var event := events.record("killing", WorldEvents.PLAYER, "brannoc", "smithy", {"elowen": false})
	game_clock.hour = 14.0
	events.advance()
	assert_eq(event.known.marta.source, "elowen", "she was told by Elowen")
	assert_false(WorldEvents.knows_who(event, "marta"))

	var memory := NpcMemory.new("marta")
	memory.clock = game_clock
	var brain := NpcBrain.new("marta", world, provider, null, memory)
	brain.events = events
	var said := ""
	for line: String in ["Good day, Marta. What news in the village?", "That is terrible. Who would do such a thing?"]:
		var turn: NpcTurnResult = await brain.take_turn(line)
		assert_false(turn.fallback, turn.error)
		gut.p("%s\n  %s, %.1f s: %s" % [line, turn.mood, turn.duration_sec, turn.speech])
		assert_has(["sad", "afraid", "angry", "neutral"], turn.mood, "she is grave")
		said += turn.speech.to_lower() + "\n"
	gut.p("telling: %s" % memory.tellings_by_id())
	assert_ne(memory.tellings_by_id().get(NpcNews.telling_id(event), ""), "", "she has her telling")
	assert_string_contains(said, "brannoc")
	assert_not_null(RegEx.create_from_string(SAYS_DEAD).search(said), "she says that he is dead")
	var blame := RegEx.create_from_string(ACCUSES).search(said)
	assert_null(blame, "she does not accuse the player: %s" % (blame.get_string() if blame != null else ""))
