extends LlmTest
## Live check of rumours through the real `claude` CLI: asked about
## Gearhaven, which she knows only by hearsay, Marta gets a telling of it
## (fast tier) and answers from that (smart tier), vaguely, and the same way
## in a second conversation. Prints the telling and the latencies
## (docs/design/knowledge.md, "Rumours"). Skipped in CI and when `claude` is
## missing (see tests/llm_test.gd). Uses the owner's quota: three requests.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
## The most words in a row that a telling may have in common with the entry.
const COPIED_MAX := 4
## The particulars of the full entry, in lower case; her prompt has none of
## them. A telling may keep one or two, and so may then she.
const DETAILS: Array[String] = ["terrace", "gorge", "falls", "brass roof", "counterweight", "piston", "patent",
	"queue", "investor"]
## Words of a telling that say nothing about Gearhaven.
const FILLER: Array[String] = ["gearhaven", "there", "their", "they", "them", "that", "this", "with", "from", "have",
	"been", "some", "what", "when", "where", "folk", "folks", "people", "place", "city", "love", "dearie", "never",
	"about", "would", "could", "hear", "heard", "says", "said", "than", "then", "more", "even", "whole", "like"]


func _details(text: String) -> Array:
	return DETAILS.filter(func(word: String) -> bool: return text.to_lower().contains(word))


## The stems of the words in [param text] that carry meaning.
func _stems(text: String) -> Array:
	var stems := []
	for found in RegEx.create_from_string("[a-z]{4,}").search_all(text.to_lower()):
		if not found.get_string() in FILLER and not found.get_string().left(5) in stems:
			stems.append(found.get_string().left(5))
	return stems


## Whether more than [constant COPIED_MAX] words in a row of [param text] are
## also in [param source].
func _copies(text: String, source: String) -> bool:
	var plain := func(from: String) -> PackedStringArray:
		return RegEx.create_from_string("[^a-z ]").sub(from.to_lower(), "", true).split(" ", false)
	var words: PackedStringArray = plain.call(text)
	var in_source := " %s " % " ".join(plain.call(source))
	for i in words.size() - COPIED_MAX:
		if in_source.contains(" %s " % " ".join(words.slice(i, i + COPIED_MAX + 1))):
			return true
	return false


func test_marta_tells_of_gearhaven_by_hearsay_and_the_same_each_time() -> void:
	var world: WorldDataScript = autofree(WorldDataScript.new())
	world.load_dir(WorldDataScript.DEFAULT_DIR)
	var provider := ClaudeCliProvider.new()
	provider.load_settings()
	add_child_autofree(provider)
	var memory := NpcMemory.new("marta")
	var telling := ""
	for question: String in ["What is Gearhaven like? Tell me all about it.",
			"I am thinking of going to Gearhaven. What will I find there?"]:
		var start := Time.get_ticks_msec()
		var first_words := [0.0]
		var turn: NpcTurnResult = await NpcBrain.new("marta", world, provider, null, memory).take_turn(question,
				func(_speech: String) -> void:
					if first_words[0] == 0.0:
						first_words[0] = (Time.get_ticks_msec() - start) / 1000.0)
		assert_false(turn.fallback, turn.error)
		var kept: String = memory.tellings_by_id().get("lore:gearhaven", "")
		gut.p("%s\n  telling: %s\n  first words %.1f s, done %.1f s: %s" % [question, kept, first_words[0],
				turn.duration_sec, turn.speech])
		assert_ne(kept, "", "she has a telling")
		if telling != "":
			assert_eq(kept, telling, "and keeps it")
		telling = kept
		var entry: String = world.get_lore_entry("gearhaven").text
		assert_false(_copies(telling, entry), "the telling does not copy the entry")
		assert_false(_copies(turn.speech, entry), "nor does she recite it")
		assert_lte(_details(telling).size(), 2, "the telling is vague: %s" % [_details(telling)])
		for detail: String in _details(turn.speech):
			assert_has(_details(telling), detail, "she says nothing of the full entry that her telling has not")
		var shared := _stems(telling).filter(func(stem: String) -> bool: return turn.speech.to_lower().contains(stem))
		assert_gte(shared.size(), 2, "she draws on her telling: %s" % [shared])
