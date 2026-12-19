extends LlmTest
## Live check of the knowledge scopes through the real `claude` CLI (smart
## tier): asked about smithing in depth, Brannoc answers as a smith, and
## Marta deflects. Skipped in CI and when `claude` is missing (see
## tests/llm_test.gd). Uses the owner's quota: two requests.

const QUESTION := "How do I treat a blade so that it holds its edge but does not snap? Tell me how it is done."
## Words that only come up when someone explains how it is done. "Quench"
## and "temper" are not among them: a tavern keeper may have heard the words
## ("Brannoc will talk your ear off about quenching") without knowing how.
const HOW_WORDS: Array[String] = ["oil", "brine", "straw", "anneal", "lodestone", "brittle", "cherry", "red", "colour",
	"color", "reheat", "heat"]


func _ask(npc_id: String) -> String:
	var provider := ClaudeCliProvider.new()
	provider.load_settings()
	add_child_autofree(provider)
	var brain := NpcBrain.new(npc_id, get_node("/root/WorldData"), provider)
	var turn: NpcTurnResult = await brain.take_turn(QUESTION)
	gut.p("%s in %.1f s: %s" % [npc_id, turn.duration_sec, turn.speech])
	assert_false(turn.fallback, turn.error)
	return turn.speech


## How many of [constant HOW_WORDS] are in [param speech] (also as the start
## of a longer word: "quenched").
func _how_words(speech: String) -> int:
	return HOW_WORDS.filter(func(word: String) -> bool:
		return RegEx.create_from_string("(?i)\\b" + word).search(speech) != null).size()


func test_the_smith_explains_his_craft_and_the_tavern_keeper_deflects() -> void:
	var smith := await _ask("brannoc")
	assert_gte(_how_words(smith), 2, "Brannoc answers in kind")
	var keeper := await _ask("marta")
	assert_lte(_how_words(keeper), 1, "Marta does not explain smithing")
	assert_true(keeper.contains("Brannoc") or keeper.containsn("smith"), "she points to the smith")
