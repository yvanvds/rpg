extends LlmTest
## Live check of the council's decision (LawBook) through the real `claude` CLI:
## Brannoc saw the player take something of his. For one horseshoe that is back on
## his rack the council is mild; for a sword that is still gone it is harsher.
## Prints every decision (docs/design/law.md, "The law"). Skipped in CI and when
## `claude` is missing (see tests/llm_test.gd). Uses the owner's quota: 6 smart-tier
## requests.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const RUNS := 3
const MILD: Array[String] = [LawBook.DISMISS, LawBook.WATCH]

var _provider: ClaudeCliProvider


func before_all() -> void:
	_provider = ClaudeCliProvider.new()
	_provider.load_settings()
	add_child(_provider)


func after_all() -> void:
	_provider.free()


## Has the council decide on the theft of [param item_id]. Returns the penalty.
func _decide(item_id: String, returned: bool) -> String:
	var world: WorldDataScript = autofree(WorldDataScript.new())
	world.load_dir(WorldDataScript.DEFAULT_DIR)
	var clock: Node = autofree(load("res://scripts/world/game_clock.gd").new())
	var events := WorldEvents.new()
	events.setup(world, clock)
	var quests := QuestLog.new()
	quests.setup(world, Inventory.new(24), func(_id: String) -> Inventory: return null)
	var law := LawBook.new()
	law.setup(world, events, quests)
	var event := events.record("theft", WorldEvents.PLAYER, "brannoc", "smithy", {"brannoc": true})
	var item := Item.from_data(world, item_id).owned_by("brannoc")
	events.add_taken(event, item, 1)
	if returned:
		events.give_back("brannoc", item, 1)
	NpcSuspicion.report("brannoc", events)
	law.file_reports()
	var decided: bool = await law.decide(law.cases[0], _provider)
	assert_true(decided, "the council decides")
	var case := law.cases[0]
	gut.p("%s, %s: %s: %s" % [item_id, "given back" if returned else "still gone", case.get("penalty"), case.get("reasons")])
	return case.get("penalty", "")


func test_a_returned_trifle_is_judged_mildly_and_an_unreturned_theft_is_not() -> void:
	for i in RUNS:
		var mild := await _decide("horseshoe", true)
		assert_has(MILD, mild, "it has been made good")
		var harsher := await _decide("iron_sword", false)
		assert_gt(LawBook.PENALTIES.find(harsher), LawBook.PENALTIES.find(mild), "a stronger one")
