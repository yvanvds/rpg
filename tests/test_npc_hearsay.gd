extends GutTest
## Tests for rumours: what an NPC knows by hearsay only is blurred once into
## its own telling (NpcHearsay), kept in its memory, and given in its prompt
## when it comes up. In the fixture world Ada holds Farport as a rumour; Bo
## does not know of it.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const FIXTURE_DIR := "res://tests/fixtures/world/valid"
const TELLING := "A port so big the gulls wear hats, they say."
const QUESTION := "Have you ever been to Farport?"
const HEARSAY_TITLE := "What you know only by hearsay"
## What ends the request for a telling of a long text, after the truth.
const ASK := "Now write what is left of it when it reaches Ada at tenth hand: one or two things at most, " \
		+ "in other words, the rest lost."
## Tellings of Gearhaven that the fast tier gave when it answered without
## thinking (#185), and some it gave when it thought first.
const EXACT: Array[String] = [
	"Gearhaven, that gnome city down the river? Terraces cut into a gorge, and the old wheels turned by a waterfall. "
			+ "Someone swore the soot now falls on the lower streets like snow, and that the rich have bought up the "
			+ "boilers.",
	"Gearhaven, the gnomes' city? Terraces round a gorge, brass roofs and smokestacks, and something about a rail "
			+ "line. The rich have bought up the boilers, they say, and the soot down the lower streets falls like snow.",
	"Gearhaven, the gnomes' city? Far down the river, they say, built up a gorge with smokestacks over the roofs. "
			+ "Something about the Hall of Patents and inventors queuing for ages.",
	"Gearhaven, is it? Some little gnome town far down the river, they say the soot falls on the lower streets like "
			+ "winter snow. And the moneyed folk have bought up the boilers, so the poor get the grime.",
]
const VAGUE: Array[String] = [
	"Gearhaven? Gnomes' town down the river, all clanking engines. They say rich folk own every boiler now, and soot "
			+ "lies thick as winter on the poor folk's streets.",
	"Gearhaven, is it? Little folk's city, clinging to cliffs a long way off. Heard the soot's so thick down low that "
			+ "the poor can't keep a clean shirt, and the rich have bought up every engine going.",
	"They say Gearhaven is the gnomes' big city, far off downriver, all smoke and brass. Rich folk own most of the "
			+ "furnaces now, and the lower streets are black with grime, which I'd not want on my washing.",
]

var _world: WorldDataScript
var _provider: FakeAiProvider
var _memory: NpcMemory


func before_each() -> void:
	_world = autofree(WorldDataScript.new())
	_world.load_dir(FIXTURE_DIR)
	_provider = FakeAiProvider.new()
	add_child_autofree(_provider)
	_memory = NpcMemory.new("ada")


func _brain(memory := _memory, npc_id := "ada") -> NpcBrain:
	return NpcBrain.new(npc_id, _world, _provider, null, memory)


func _telling(text: String) -> void:
	_provider.replies.append({"text": JSON.stringify({"telling": text})})


func _say(speech: String, actions := []) -> void:
	_provider.replies.append({"text": JSON.stringify({"speech": speech, "mood": "neutral", "actions": actions})})


func _tiers() -> Array:
	return _provider.received.map(func(job: AiJob) -> String: return job.tier)


func _add_rumour(id: String, text: String) -> void:
	_world.lore_entries[id] = {"id": id, "name": id.capitalize(), "scopes": ["farport"], "text": text}


func test_the_first_mention_blurs_the_entry_once_and_later_turns_use_the_kept_telling() -> void:
	_telling(TELLING)
	_say("Never been, but they say the gulls wear hats.")
	var turn: NpcTurnResult = await _brain().take_turn(QUESTION)
	assert_false(turn.fallback, turn.error)
	assert_eq(_tiers(), [AiProvider.TIER_FAST, AiProvider.TIER_SMART], "the blur, then the reply")
	var blur := _provider.received[0]
	assert_eq(blur.schema, NpcHearsay.SCHEMA)
	assert_eq(blur.user_message, "The truth about Farport:\nFARPORT_TEXT.")
	assert_string_contains(blur.system_prompt, "Ada, a gnome miller")
	assert_string_contains(blur.system_prompt, "ADA_PERSONALITY", "coloured by who tells it")
	assert_false(blur.system_prompt.contains("ADA_SECRET"))
	assert_eq(_memory.tellings_by_id(), {"lore:farport": TELLING})
	var prompt := _provider.received[1].system_prompt
	assert_string_contains(prompt, HEARSAY_TITLE + " (tell it as such, no clearer than this, and add nothing):\n"
			+ "- Farport: " + TELLING)
	assert_false(prompt.contains("FARPORT"), "neither the full text nor the summary")

	_say("As I said: gulls with hats.")
	await _brain().take_turn("What was that about the harbour?")
	assert_eq(_tiers(), [AiProvider.TIER_FAST, AiProvider.TIER_SMART, AiProvider.TIER_SMART],
			"a new conversation, by an alias: no second blur")
	assert_string_contains(_provider.received[2].system_prompt, "- Farport: " + TELLING)


func test_nothing_is_blurred_until_a_rumour_the_npc_holds_comes_up() -> void:
	_say("Morning.")
	await _brain().take_turn("Good morning. How is the fair?")
	_say("Never heard of it.")
	await _brain(NpcMemory.new("bo"), "bo").take_turn(QUESTION)
	_say("No idea.")
	await _brain(null).take_turn(QUESTION)
	assert_eq(_tiers(), [AiProvider.TIER_SMART, AiProvider.TIER_SMART, AiProvider.TIER_SMART],
			"not named; out of scope; no memory to keep it in")
	for job in _provider.received:
		assert_false(job.system_prompt.contains(HEARSAY_TITLE))


func test_a_failed_blur_leaves_the_entry_out_and_is_tried_again_next_time() -> void:
	var brain := _brain()
	for failure: Dictionary in [{"error": "no connection"}, {"text": "oops"}, {"text": "{\"telling\": 3}"},
			{"text": "{\"telling\": \" \\n \"}"}, {"text": JSON.stringify({"telling": "{\"telling\": \"Gulls.\"}"})}]:
		_provider.received.clear()
		_provider.replies.append(failure)
		_say("Farport? Couldn't tell you.")
		var turn: NpcTurnResult = await brain.take_turn(QUESTION)
		assert_false(turn.fallback, "the turn goes on")
		assert_eq(turn.speech, "Farport? Couldn't tell you.")
		assert_eq(_tiers(), [AiProvider.TIER_FAST, AiProvider.TIER_SMART])
		assert_false(_provider.received[1].system_prompt.contains(HEARSAY_TITLE))
		assert_false(_provider.received[1].system_prompt.contains("FARPORT"))
		assert_eq(_memory.tellings, [])
	_telling(TELLING)
	_say("Oh, that Farport.")
	await brain.take_turn("Are you sure?")
	assert_eq(_memory.tellings_by_id(), {"lore:farport": TELLING}, "named in the recent lines: tried again")


func _gearhaven() -> String:
	var world: WorldDataScript = autofree(WorldDataScript.new())
	world.load_dir(WorldDataScript.DEFAULT_DIR)
	return world.get_lore_entry("gearhaven").text


func test_a_telling_that_keeps_too_much_of_a_long_text_is_too_exact() -> void:
	var entry := _gearhaven()
	for telling in EXACT:
		assert_true(NpcHearsay.is_too_exact(telling, "Gearhaven", entry), telling)
	for telling in VAGUE:
		assert_false(NpcHearsay.is_too_exact(telling, "Gearhaven", entry), telling)
	assert_true(NpcHearsay.is_too_exact("All I know: lifts run on COUNTERWEIGHTS, and...", "Gearhaven", entry),
			"five words in a row of it")
	assert_false(NpcHearsay.is_too_exact("All I know: lifts run on ropes.", "Gearhaven", entry))
	assert_false(NpcHearsay.is_too_exact("", "Gearhaven", entry))


func test_a_short_text_such_as_news_may_be_told_as_it_is() -> void:
	var news := "Brannoc Ironvein was killed at Brannoc's smithy."
	assert_eq(NpcHearsay.blur_message("the killing", news, _world.get_npc("ada")), "The truth about the killing:\n" + news,
			"asking to lose most of it would lose that he is dead")
	assert_false(NpcHearsay.is_too_exact(news, "the killing of Brannoc Ironvein", news))


func test_a_telling_that_is_too_exact_is_asked_for_once_more() -> void:
	var ada := _world.get_npc("ada")
	var entry := _gearhaven()
	_telling(EXACT[0])
	_telling(VAGUE[0])
	assert_eq(await NpcHearsay.telling_of("x", "Gearhaven", entry, ada, _memory, _provider), VAGUE[0])
	assert_eq(_memory.tellings_by_id(), {"x": VAGUE[0]})
	assert_eq(_provider.received.size(), 2)
	for job in _provider.received:
		assert_eq(job.user_message, "The truth about Gearhaven:\n%s\n\n%s" % [entry, ASK], "the task comes last")
	assert_lte(_provider.received[1].timeout_sec, _provider.received[0].timeout_sec, "both share one limit")

	_provider.received.clear()
	_memory.clear()
	_telling(EXACT[0])
	_telling(EXACT[1])
	_telling(VAGUE[0])
	assert_eq(await NpcHearsay.telling_of("x", "Gearhaven", entry, ada, _memory, _provider), "", "no third try")
	assert_eq(_provider.received.size(), 2)
	assert_eq(_memory.tellings, [], "nothing is kept")


func test_the_second_try_gets_only_the_time_that_is_left() -> void:
	var entry := _gearhaven()
	_provider.replies.append({"text": JSON.stringify({"telling": EXACT[0]}), "delay_sec": 0.3})
	_telling(VAGUE[0])
	await NpcHearsay.telling_of("x", "Gearhaven", entry, _world.get_npc("ada"), _memory, _provider, 5.0)
	assert_eq(_provider.received.size(), 2)
	assert_between(_provider.received[1].timeout_sec, 0.1, 4.75)


func test_several_rumours_in_one_turn_are_told_as_far_as_the_cap_goes() -> void:
	_add_rumour("saltmere", "SALTMERE_TEXT")
	_add_rumour("stonewick", "STONEWICK_TEXT")
	_telling("A".repeat(NpcKnowledge.MENTIONED_MAX_CHARS - NpcMemory.MAX_TELLING_CHARS))
	_telling("B".repeat(100))
	_say("Hm.")
	await _brain().take_turn("Which is nicest, Stonewick, Saltmere or Farport?")
	assert_eq(_tiers(), [AiProvider.TIER_FAST, AiProvider.TIER_FAST, AiProvider.TIER_SMART],
			"the first is short enough for a second; there is no room for a third")
	var prompt := _provider.received[-1].system_prompt
	assert_string_contains(prompt, "- Stonewick: A", "in the order mentioned() gives: the longest name first")
	assert_string_contains(prompt, "- Saltmere: B")
	assert_false(prompt.contains("- Farport"))


func test_tellings_and_lore_in_full_share_one_cap() -> void:
	var ada := _world.get_npc("ada")
	_memory.add_telling("lore:farport", "T".repeat(NpcMemory.MAX_TELLING_CHARS))
	_world.get_lore_entry("harvest_fair").text = "F".repeat(NpcKnowledge.MENTIONED_MAX_CHARS
			- NpcMemory.MAX_TELLING_CHARS + 1)
	var prompt := func(heard: PackedStringArray, recalled := {}) -> String:
		return NpcPromptBuilder.build_system_prompt("ada", _world, "", _memory, [], null, "", "", null, heard, recalled)
	var rumour_first: String = prompt.call(["Farport?", "The fair?"])
	assert_string_contains(rumour_first, "- Farport: TTT")
	assert_string_contains(rumour_first, "FAIR_SUMMARY", "the older mention stays in brief")
	var fair_first: String = prompt.call(["The fair?", "Farport?"])
	assert_string_contains(fair_first, "FFF")
	assert_false(fair_first.contains(HEARSAY_TITLE))
	var recalled := {"name": "x", "text": "X".repeat(WorldDataScript.LORE_TEXT_MAX)}
	assert_false((prompt.call(["Farport?"], recalled) as String).contains(HEARSAY_TITLE), "a lookup's text counts too")
	assert_eq(NpcKnowledge.hearsay_text(ada, _world, ["Farport?"]), "", "no telling yet")


func test_telling_of_works_for_any_text_and_the_first_telling_stands() -> void:
	var ada := _world.get_npc("ada")
	_telling("Someone fell in the river,\nthey say.")
	var got := await NpcHearsay.telling_of("event:7", "a drowning", "Bo drowned at noon.", ada, _memory, _provider)
	assert_eq(got, "Someone fell in the river, they say.", "on one line")
	assert_eq(_provider.received[0].user_message, "The truth about a drowning:\nBo drowned at noon.")
	assert_eq(await NpcHearsay.telling_of("event:7", "a drowning", "Bo drowned.", ada, _memory, _provider), got)
	assert_eq(_provider.received.size(), 1, "kept: no request")

	# Two conversations want the same one at once.
	for text in ["First.", "Second."]:
		_telling(text)
	var tellings := []
	for i in 2:
		(func() -> void:
			tellings.append(await NpcHearsay.telling_of("x", "x", "x", ada, _memory, _provider))).call()
	await wait_until(func() -> bool: return tellings.size() == 2, 5.0)
	assert_eq(tellings, ["First.", "First."])
	assert_eq(_memory.tellings_by_id().x, "First.")


func test_the_wait_for_a_blur_is_shorter_than_for_a_reply() -> void:
	for wanted: Array in [[0.0, NpcHearsay.TIMEOUT_SEC], [90.0, NpcHearsay.TIMEOUT_SEC], [3.0, 3.0]]:
		_provider.received.clear()
		_memory.clear()
		_telling(TELLING)
		await NpcHearsay.telling_of("x", "x", "x", _world.get_npc("ada"), _memory, _provider, wanted[0])
		assert_eq(_provider.received[0].timeout_sec, wanted[1])


func test_a_telling_too_long_loses_its_last_sentences() -> void:
	var cap := NpcMemory.MAX_TELLING_CHARS
	var first := "They say it is loud. And big!"
	assert_eq(NpcHearsay.tidy(first + " " + "x".repeat(cap)), first)
	assert_eq(NpcHearsay.tidy("  %s\n\n%s " % [first, first]), first + " " + first)
	var exact := "x".repeat(cap - 1) + "."
	assert_eq(NpcHearsay.tidy(exact), exact)
	assert_eq(NpcHearsay.tidy(exact + " More."), exact)
	var cut := NpcHearsay.tidy("x".repeat(cap * 2))
	assert_eq([cut.length(), cut[-1]], [cap, "…"], "one endless sentence is cut")


func test_the_memory_caps_its_tellings_and_forgets_what_came_up_longest_ago() -> void:
	for i in NpcMemory.MAX_TELLINGS:
		_memory.add_telling("t%d" % i, "Telling %d." % i)
	assert_eq(_memory.recall_telling("t0"), "Telling 0.", "it comes up again")
	_memory.add_telling("new", "y".repeat(NpcMemory.MAX_TELLING_CHARS * 2))
	assert_eq(_memory.tellings.size(), NpcMemory.MAX_TELLINGS)
	assert_eq(_memory.recall_telling("t1"), "", "the one that had not come up for longest")
	assert_eq(_memory.recall_telling("t0"), "Telling 0.")
	assert_eq(_memory.recall_telling("new").length(), NpcMemory.MAX_TELLING_CHARS)
	_memory.add_telling("new", "Other.")
	assert_eq(_memory.tellings.size(), NpcMemory.MAX_TELLINGS, "one telling an id")
	assert_eq(_memory.recall_telling("new"), "Other.")


func test_a_turn_keeps_a_telling_it_uses_from_being_forgotten() -> void:
	_memory.add_telling("lore:farport", TELLING)
	_memory.add_telling("other", "Other.")
	_say("Gulls.")
	await _brain().take_turn(QUESTION)
	assert_eq(_memory.tellings[-1].id, "lore:farport")


func test_tellings_survive_save_and_load_and_are_not_about_the_player() -> void:
	_memory.add_telling("lore:farport", TELLING)
	assert_true(_memory.is_empty(), "she still knows nothing of the player")
	assert_false(_memory.needs_compaction())
	var data := _memory.to_dict()
	var copy := NpcMemory.new("ada")
	copy.from_dict(JSON.parse_string(JSON.stringify(data)))
	assert_eq(copy.to_dict(), data)
	_say("Gulls.")
	await _brain(copy).take_turn(QUESTION)
	assert_eq(_tiers(), [AiProvider.TIER_SMART], "no blur after a load")
	assert_string_contains(_provider.received[0].system_prompt, TELLING)

	var many := []
	for i in NpcMemory.MAX_TELLINGS + 5:
		many.append({"id": "t%d" % i, "telling": "z".repeat(NpcMemory.MAX_TELLING_CHARS + 50)})
	copy.from_dict({"tellings": ["not a dict", {"id": "x"}, {"telling": "no id"}] + many})
	assert_eq(copy.tellings.size(), NpcMemory.MAX_TELLINGS, "a hand-edited file is held to the caps")
	assert_eq(copy.tellings[-1], {"id": "t%d" % (NpcMemory.MAX_TELLINGS + 4),
			"telling": "z".repeat(NpcMemory.MAX_TELLING_CHARS), "day": 0, "time": ""})
	copy.from_dict({})
	assert_eq(copy.tellings, [], "an older save has none")


func test_a_lookup_turn_hears_the_rumour_first_and_tells_it_in_both_requests() -> void:
	_telling(TELLING)
	_say("Let me think...", [{"type": "lookup", "topic": "millstones"}])
	_say("Twice a year. In Farport, who knows.")
	var turn: NpcTurnResult = await _brain().take_turn("Are millstones dressed better in Farport?")
	assert_eq(turn.looked_up, "millstones")
	assert_eq(_tiers(), [AiProvider.TIER_FAST, AiProvider.TIER_SMART, AiProvider.TIER_SMART])
	for i in [1, 2]:
		assert_string_contains(_provider.received[i].system_prompt, "- Farport: " + TELLING)
