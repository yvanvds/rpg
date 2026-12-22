extends LlmTest
## Live check of lookups through the real `claude` CLI (smart tier): asked a
## deep smithing question, Brannoc stalls in his own words, looks it up and
## answers from the entry; asked about the weather, he just answers. Prints
## the latencies (docs/design/knowledge.md, "Lookups"). Skipped in CI and when
## `claude` is missing (see tests/llm_test.gd). Uses the owner's quota: three
## requests.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
## Stalls that anybody might say to anything, in lower case, without
## punctuation.
const GENERIC_STALLS: Array[String] = ["hm", "hmm", "let me think", "hm let me think", "hmm let me think",
	"let me see", "one moment", "a moment", "give me a moment", "good question", "thats a good question", "well",
	"let me think about that", "hmm let me think about that", "hm let me think about that"]
## What the entry on tempering says, and the prompt does not.
const ENTRY_WORDS: Array[String] = ["lodestone", "oil", "straw", "brown", "purple", "blue", "spine", "colour", "color"]


## One turn with Brannoc, in a conversation of its own; prints what was said
## and when.
func _ask(question: String) -> NpcTurnResult:
	var world: WorldDataScript = autofree(WorldDataScript.new())
	world.load_dir(WorldDataScript.DEFAULT_DIR)
	var provider := ClaudeCliProvider.new()
	provider.load_settings()
	add_child_autofree(provider)
	var brain := NpcBrain.new("brannoc", world, provider)
	var start := Time.get_ticks_msec()
	var at := {}
	var mark := func(what: String) -> void:
		if not at.has(what):
			at[what] = "%.1f s" % ((Time.get_ticks_msec() - start) / 1000.0)
	var turn: NpcTurnResult = await brain.take_turn(question,
			func(_speech: String) -> void: mark.call("answer starts" if at.has("stall done") else "first words"),
			func(_stall: String) -> void: mark.call("stall done"))
	mark.call("done")
	gut.p("%s\n  %s\n  %s\n  accepted %s, rejected %s" % [question, at, " | ".join(turn.lines()),
			JSON.stringify(turn.accepted), JSON.stringify(turn.rejected)])
	assert_false(turn.fallback, turn.error)
	return turn


func test_brannoc_looks_up_his_craft_and_not_the_weather() -> void:
	var turn := await _ask("How exactly do you temper a thin blade so that it holds its edge and does not snap?")
	assert_eq(turn.looked_up, "tempering", "he looks it up")
	var plain := RegEx.create_from_string("[^a-z ]").sub(turn.stall.to_lower(), "", true).strip_edges()
	assert_ne(plain, "", "he stalls")
	assert_false(plain in GENERIC_STALLS, "in his own words: %s" % turn.stall)
	var used := ENTRY_WORDS.filter(func(word: String) -> bool: return turn.speech.to_lower().contains(word))
	assert_gte(used.size(), 2, "the answer draws on the entry: %s" % [used])

	turn = await _ask("Fine weather today, isn't it?")
	assert_eq([turn.looked_up, turn.stall], ["", ""], "no lookup for the weather")
