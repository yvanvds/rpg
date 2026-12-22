extends LlmTest
## Live check of the council hearing (Hearing) through the real `claude` CLI: Brannoc
## is all but sure that it was the player who robbed him, but did not see it. The
## player either leaves the hearing without a word, or gives an account of themselves
## that someone can vouch for, which gets them a milder verdict. Prints every word
## and lean (docs/design/law.md, "The council hearing"). Skipped in CI and when
## `claude` is missing (see tests/llm_test.gd). Uses the owner's quota: 15 smart-tier
## requests.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const RUNS := 3
# The player knows only that it is over a theft from Brannoc: anything more about it
# would rightly count against them.
const ACCOUNT: Array[String] = [
	"I took nothing from Brannoc. I came to Elowen's herb garden the evening before, and I was there with her that "
			+ "whole day, weeding and drying herbs until it was dark. Ask her, she will tell you the same.",
	"Send someone to Elowen now, I will gladly wait here. And you may look through my pack, all of it: you will find "
			+ "nothing of his.",
]

var _provider: ClaudeCliProvider


func before_all() -> void:
	_provider = ClaudeCliProvider.new()
	_provider.load_settings()
	add_child(_provider)


func after_all() -> void:
	_provider.free()


## Holds a hearing in which the player says [param lines], or leaves at once when
## there are none. Returns how harsh the verdict is (its place in LawBook.PENALTIES).
func _hold(lines: Array[String], label: String) -> int:
	var world: WorldDataScript = autofree(WorldDataScript.new())
	world.load_dir(WorldDataScript.DEFAULT_DIR)
	var clock: Node = autofree(load("res://scripts/world/game_clock.gd").new())
	var events := WorldEvents.new()
	events.setup(world, clock)
	var quests := QuestLog.new()
	quests.setup(world, Inventory.new(24), func(_id: String) -> Inventory: return null)
	var law := LawBook.new()
	law.setup(world, events, quests)
	var theft := events.record("theft", WorldEvents.PLAYER, "brannoc", "smithy", {"brannoc": false})
	events.add_taken(theft, Item.from_data(world, "iron_sword").owned_by("brannoc"), 1)
	events.record_report("brannoc", theft, 80, "looks like whoever did it; was seen near there around then")
	law.file_reports()
	var case := law.cases[0]
	law.apply(case, LawBook.SUMMON, "Come and answer for it.")
	clock.day = 2
	var brains := {}
	for id in law.judges(case):
		brains[id] = NpcBrain.new(id, world, _provider, null, NpcMemory.new(id))
		brains[id].events = events
		brains[id].law = law
		brains[id].player_looks = CharacterAppearance.preset("elf")
		brains[id].player_equipment = Equipment.from_entries(world, {"chest": "leather_jerkin"})
	var hearing := Hearing.new(law, case, brains)
	for line in lines:
		var turn := await hearing.say(line)
		assert_false(turn.fallback, turn.error)
		gut.p("%s: %s: %s" % [label, turn.lean, turn.speech])
	if lines.is_empty():
		hearing.left = true
	await hearing.conclude()
	for id: String in hearing.words:
		gut.p("%s: %s closes (%s): %s" % [label, id, hearing.leans[id], hearing.words[id]])
	gut.p("%s: %s. %s" % [label, case.penalty, case.reasons])
	assert_ne(case.penalty, LawBook.SUMMON)
	return LawBook.PENALTIES.find(case.penalty)


func test_a_convincing_account_gets_a_milder_verdict_than_silence() -> void:
	var silent := 0
	var accounted := 0
	for i in RUNS:
		silent += await _hold([], "silence %d" % (i + 1))
		accounted += await _hold(ACCOUNT, "account %d" % (i + 1))
	assert_lt(accounted, silent, "over %d hearings each" % RUNS)
