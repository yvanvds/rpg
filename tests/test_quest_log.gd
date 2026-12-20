extends GutTest
## Tests for QuestLog and Quest: checking an NPC's offer_quest proposal,
## accepting and declining, each objective type moving on from its event,
## turning in for the reward exactly once, the NPC's prompt lines, and
## saving and loading mid-progress (also through the SaveSystem autoload).
## Uses the fixture world (tests/fixtures/world/valid): Ada (the quest
## giver) and Bo, the inn and the mill, flour and loaves.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const FIXTURE_DIR := "res://tests/fixtures/world/valid"
const TEST_ROOT := "user://test_saves/quest_log"

var _world: WorldDataScript
var _log: QuestLog
var _pack: Inventory
var _stores := {}


func before_each() -> void:
	_world = autofree(WorldDataScript.new())
	_world.load_dir(FIXTURE_DIR)
	_pack = Inventory.new(24)
	_stores = {
		"ada": Inventory.from_entries(_world, [{"item_id": "loaf", "count": 3}, {"item_id": "flour", "count": 2}]),
		"bo": Inventory.from_entries(_world, [{"item_id": "flour", "count": 2}]),
	}
	_log = _new_log()


func _new_log() -> QuestLog:
	var log := QuestLog.new()
	log.setup(_world, _pack, func(id: String) -> Inventory: return _stores.get(id))
	return log


## Ada's quest: bring 2 flour, go to the mill, ask Bo about the millstone;
## two loaves as the reward. [param changes] are merged in.
func _proposal(changes := {}) -> Dictionary:
	var proposal := {
		"type": "offer_quest",
		"title": "Flour for the oven",
		"description": "Bring me flour, look in at the mill, and ask Bo how the millstone fares.",
		"objectives": [
			{"type": "fetch", "item_id": "flour", "count": 2.0},
			{"type": "visit", "place_id": "mill"},
			{"type": "talk", "npc_id": "bo", "topic": "the cracked millstone"},
		],
		"reward": {"item_id": "loaf", "count": 2.0},
	}
	proposal.merge(changes, true)
	return proposal


func _objective(objective: Dictionary) -> Dictionary:
	return _proposal({"objectives": [objective]})


func test_a_valid_proposal_creates_an_offered_quest() -> void:
	assert_eq(_log.check_offer("ada", _proposal()), "")
	watch_signals(_log)
	var quest := _log.offer("ada", _proposal())
	assert_not_null(quest)
	assert_eq(quest.id, "ada_1")
	assert_eq(quest.giver, "ada")
	assert_eq(quest.state, Quest.OFFERED)
	assert_eq(quest.title, "Flour for the oven")
	assert_eq(quest.objectives, [
		{"type": "fetch", "item_id": "flour", "count": 2, "progress": 0, "npc_id": "ada", "done": false},
		{"type": "visit", "place_id": "mill", "done": false},
		{"type": "talk", "npc_id": "bo", "topic": "the cracked millstone", "done": false},
	] as Array[Dictionary])
	assert_eq(quest.reward_text(), "2 × Loaf")
	assert_false(quest.reward.held, "the reward is still Ada's until the quest is accepted")
	assert_eq(_stores.ada.count_of("loaf"), 3)
	assert_eq(_log.pending_offer("ada"), quest)
	assert_signal_emitted(_log, "quest_offered")
	assert_signal_emitted(_log, "changed")


func test_targets_may_be_named_instead_of_by_id() -> void:
	var quest := _log.offer("ada", _proposal({"objectives": [
		{"type": "fetch", "item_id": "Flour", "count": 1.0, "npc_id": "Bo"},
		{"type": "visit", "place_id": "the inn"},
		{"type": "deliver", "item_id": "Loaf", "npc_id": "BO"},
	], "reward": {"item_id": "Loaf"}}))
	assert_not_null(quest)
	assert_eq(quest.objectives[0].item_id, "flour")
	assert_eq(quest.objectives[0].npc_id, "bo", "a fetch may be for someone else")
	assert_eq(quest.objectives[1].place_id, "inn")
	assert_eq(quest.objectives[2].item_id, "loaf")
	assert_eq(quest.reward_count(), 1, "count defaults to 1")


func test_an_item_resolves_by_its_whole_id_or_name_only() -> void:
	var world: WorldDataScript = autofree(WorldDataScript.new())
	world.load_dir(WorldDataScript.DEFAULT_DIR)
	_log.setup(world, _pack, func(_id: String) -> Inventory: return null)
	var expected := {"glowcap": "glowcap", "Glowcaps": "glowcap", "river reed": "river_reed", "Ember-Shards": "ember_shard",
			"glowcap stew": "glowcap_stew", "Leaf-carved staff": "leafcarved_staff", "leaf_carved_staff": "leafcarved_staff",
			"smith's hammer": "smiths_hammer",
			# Never the nearest thing.
			"glowcap_soup": "", "glowcap_mushroom": "", "stew": "", "iron": "", "iron_ingot_mould": "", "s": "", "-": "",
			"": ""}
	for ref: String in expected:
		assert_eq(_log._resolve_item(ref), expected[ref], "\"%s\"" % ref)
	assert_eq(_log._resolve_item(3.0), "")
	# Every id and every name is its own item.
	for table: Dictionary in [world.materials, world.items]:
		for id: String in table:
			assert_eq(_log._resolve_item(id), id)
			assert_eq(_log._resolve_item(table[id].name), id)


func test_proposals_with_unknown_targets_are_rejected_with_a_reason() -> void:
	var cases := {
		"objective 1: unknown item \"dragon_egg\"": _objective({"type": "fetch", "item_id": "dragon_egg"}),
		"objective 1: unknown NPC \"zed\"": _objective({"type": "talk", "npc_id": "zed", "topic": "x"}),
		"objective 1: unknown place \"castle\"": _objective({"type": "visit", "place_id": "castle"}),
		"objective 1: unknown objective type \"slay\" (it must be one of fetch, deliver, visit, talk)":
				_objective({"type": "slay", "npc_id": "bo"}),
		"objective 1: \"count\" 50 is too many; the most is 10": _objective({"type": "fetch", "item_id": "flour", "count": 50.0}),
		"objective 1: \"count\" must be a whole number of at least 1, got 0.0": _objective({"type": "fetch", "item_id": "flour", "count": 0.0}),
		"objective 1: a deliver takes something to another NPC, not to you":
				_objective({"type": "deliver", "item_id": "loaf", "npc_id": "ada"}),
		"objective 1: a talk is with another NPC, not with you":
				_objective({"type": "talk", "npc_id": "ada", "topic": "x"}),
		"objective 1: missing \"topic\"": _objective({"type": "talk", "npc_id": "bo"}),
		"\"objectives\" must be a list of 1 to 3 objectives": _proposal({"objectives": []}),
		"4 objectives; the most is 3": _proposal({"objectives": [{}, {}, {}, {}]}),
		"missing \"title\"": _proposal({"title": null}),
		"reward: missing, or not an object": _proposal({"reward": "gold"}),
		"reward: unknown item \"gold\"": _proposal({"reward": {"item_id": "gold"}}),
		"you own 3 \"loaf\", not 5": _proposal({"reward": {"item_id": "loaf", "count": 5.0}}),
		"reward: unknown base type \"cannon\"": _proposal({"reward": {"crafted": {"base_type": "cannon"}}}),
	}
	for expected in cases:
		var proposal: Dictionary = cases[expected]
		if proposal.get("title") == null:
			proposal.erase("title")
		assert_eq(_log.check_offer("ada", proposal), expected, expected)
		assert_null(_log.offer("ada", proposal), "not offered: " + expected)
	assert_true(_log.quests().is_empty(), "nothing was offered")
	# Bo owns no loaves: he cannot give them, nor hand one over.
	assert_eq(_log.check_offer("bo", _objective({"type": "visit", "place_id": "mill"})), "reward: you do not own \"loaf\"")
	assert_eq(_log.check_offer("bo", _proposal({"objectives": [{"type": "deliver", "item_id": "loaf", "npc_id": "ada"}],
			"reward": {"item_id": "flour"}})), "objective 1: you do not own \"loaf\" to hand over")
	# What is handed over and the reward together must be owned.
	assert_eq(_log.check_offer("ada", _proposal({"objectives": [{"type": "deliver", "item_id": "loaf", "count": 2.0,
			"npc_id": "bo"}]})), "you own 3 \"loaf\", not 4")
	assert_eq(_log.check_offer("nobody", _proposal()), "unknown NPC \"nobody\"")


func test_a_place_must_be_on_the_map_when_the_map_is_known() -> void:
	_log.has_place = func(id: String) -> bool: return id == "inn"
	assert_eq(_log.check_offer("ada", _objective({"type": "visit", "place_id": "mill"})),
			"objective 1: unknown place \"mill\"")
	assert_eq(_log.check_offer("ada", _objective({"type": "visit", "place_id": "inn"})), "")


func test_a_crafted_reward_is_held_to_the_small_budget() -> void:
	var quest := _log.offer("ada", _proposal({"reward": {"crafted": {"base_type": "tool", "name": "Ada's miller's knife",
			"description": "A small knife.", "tint": "#aabbcc", "tier": 3.0, "stats": {"damage": 90.0, "luck": 5.0}}}}))
	assert_not_null(quest)
	var item := quest.reward_item()
	assert_eq(item.id, "quest_ada_1", "its own id")
	assert_eq(item.display_name, "Ada's miller's knife")
	assert_eq(item.stats, {"damage": float(QuestLog.REWARD_BUDGET)}, "clamped to the budget; luck is not a tool's")
	assert_eq(item.tier, QuestLog.REWARD_MAX_TIER)
	assert_true(quest.reward.held, "a crafted reward is the quest's from the start")


func test_a_new_offer_replaces_one_not_answered_and_none_while_one_is_under_way() -> void:
	var first := _log.offer("ada", _proposal())
	var second := _log.offer("ada", _proposal({"title": "Flour, please"}))
	assert_eq(_log.quests(), [second] as Array[Quest], "the first offer is gone")
	assert_eq(second.id, "ada_2")
	assert_ne(first, second)
	_log.accept(second.id)
	assert_eq(_log.check_offer("ada", _proposal()),
			"the player is still on your quest \"Flour, please\" (ada_2)")
	assert_eq(_log.check_offer("bo", _objective({"type": "visit", "place_id": "inn"}).merged({"reward": {"item_id": "flour"}}, true)),
			"", "Bo may offer one")


func test_accepting_holds_the_reward_and_hands_over_what_is_to_be_delivered() -> void:
	var quest := _log.offer("ada", _proposal({"objectives": [{"type": "deliver", "item_id": "loaf", "npc_id": "bo"}]}))
	assert_eq(_log.check_accept(quest.id), "")
	var given := _log.accept(quest.id)
	assert_eq(quest.state, Quest.ACTIVE)
	assert_eq(given.size(), 1)
	assert_eq(given[0].item.id, "loaf")
	assert_eq(_pack.count_of("loaf"), 1, "the loaf to deliver is in the pack")
	assert_eq(_stores.ada.count_of("loaf"), 0, "one handed over, two held for the reward")
	assert_true(quest.reward.held)
	assert_eq(_log.check_accept(quest.id), "quest \"ada_1\" is not on offer (it is active)")
	assert_true(_log.accept(quest.id).is_empty(), "not accepted twice")
	assert_eq(_pack.count_of("loaf"), 1)


func test_accepting_is_refused_when_the_giver_gave_the_reward_away_or_the_pack_is_full() -> void:
	var quest := _log.offer("ada", _proposal())
	_stores.ada.remove("loaf", 2)
	assert_eq(_log.check_accept(quest.id), "Ada no longer has 2 \"loaf\"")
	assert_true(_log.accept(quest.id).is_empty())
	assert_eq(quest.state, Quest.OFFERED)

	_stores.ada.add(Item.from_data(_world, "loaf"), 2)
	var deliver := _log.offer("ada", _proposal({"objectives": [{"type": "deliver", "item_id": "flour", "npc_id": "bo"}]}))
	_pack.max_slots = 1
	_pack.add(Item.from_data(_world, "loaf"), 1)
	assert_eq(_log.check_accept(deliver.id), "the player's pack is full")


func test_accept_quest_from_the_npc_is_checked_against_its_offer() -> void:
	assert_eq(_log.check_accept_from("ada", ""), "you have offered the player no quest")
	var quest := _log.offer("ada", _proposal())
	assert_eq(_log.check_accept_from("ada", ""), "", "no quest id: the one it offered")
	assert_eq(_log.check_accept_from("ada", quest.id), "")
	assert_eq(_log.check_accept_from("ada", "bo_7"), "your offer is quest \"ada_1\", not \"bo_7\"")
	assert_eq(_log.check_accept_from("bo", quest.id), "you have offered the player no quest")


func test_declining_forgets_the_offer() -> void:
	var quest := _log.offer("ada", _proposal())
	assert_true(_log.decline(quest.id))
	assert_true(_log.quests().is_empty())
	assert_null(_log.pending_offer("ada"))
	assert_eq(_stores.ada.count_of("loaf"), 3, "nothing was taken")
	assert_false(_log.decline(quest.id))


func test_a_fetch_counts_what_the_pack_holds_and_is_done_when_handed_over() -> void:
	var quest := _log.offer("ada", _objective({"type": "fetch", "item_id": "flour", "count": 2.0}))
	_log.accept(quest.id)
	var fetch := quest.objectives[0]
	assert_eq(fetch.progress, 0)
	_pack.add(Item.from_data(_world, "flour"), 1)
	assert_eq(fetch.progress, 1, "the pack changed")
	assert_true(_log.hand_over("ada").is_empty(), "not enough yet")
	_pack.add(Item.from_data(_world, "flour"), 3)
	assert_eq(fetch.progress, 2, "at most the count")
	assert_false(fetch.done)
	assert_true(_log.hand_over("bo").is_empty(), "Bo is not who it is for")

	var handed := _log.hand_over("ada")
	assert_eq(handed.size(), 1)
	assert_eq(handed[0].quest, quest)
	assert_eq(handed[0].count, 2)
	assert_true(fetch.done)
	assert_eq(_pack.count_of("flour"), 2, "two of the four handed over")
	assert_eq(_stores.ada.count_of("flour"), 4, "into Ada's stores")
	assert_true(_log.hand_over("ada").is_empty(), "once")
	_pack.remove("flour", 2)
	assert_eq(fetch.progress, 2, "a done fetch stays done")


func test_a_deliver_is_done_when_the_item_reaches_its_npc() -> void:
	var quest := _log.offer("ada", _objective({"type": "deliver", "item_id": "loaf", "npc_id": "bo"}))
	_log.accept(quest.id)
	assert_true(_log.hand_over("ada").is_empty(), "not for Ada")
	var handed := _log.hand_over("bo")
	assert_eq(handed.size(), 1)
	assert_true(quest.objectives[0].done)
	assert_eq(_stores.bo.count_of("loaf"), 1)
	assert_eq(_pack.count_of("loaf"), 0)


func test_a_visit_is_done_when_the_player_comes_to_the_place() -> void:
	var quest := _log.offer("ada", _objective({"type": "visit", "place_id": "mill"}))
	assert_eq(_log.pending_visits(), PackedStringArray(), "not before it is accepted")
	_log.accept(quest.id)
	assert_eq(_log.pending_visits(), PackedStringArray(["mill"]))
	assert_true(_log.visit("inn").is_empty())
	watch_signals(_log)
	assert_eq(_log.visit("mill"), [quest] as Array[Quest])
	assert_signal_emitted_with_parameters(_log, "objective_done", [quest, 0])
	assert_true(quest.objectives[0].done)
	assert_eq(_log.pending_visits(), PackedStringArray())


func test_a_talk_is_done_by_a_validated_complete_objective() -> void:
	var quest := _log.offer("ada", _objective({"type": "talk", "npc_id": "bo", "topic": "the millstone"}))
	assert_eq(_log.check_complete_objective("bo", quest.id), "quest \"ada_1\" is not under way (it is offered)")
	_log.accept(quest.id)
	assert_eq(_log.check_complete_objective("ada", quest.id), "quest \"ada_1\" has no talk with Ada left to do")
	assert_eq(_log.check_complete_objective("bo", "ada_9"), "there is no quest \"ada_9\"")
	assert_eq(_log.check_complete_objective("bo", quest.id), "")
	_log.complete_objective("bo", quest.id)
	assert_true(quest.objectives[0].done)
	assert_eq(_log.check_complete_objective("bo", quest.id), "quest \"ada_1\" has no talk with Bo left to do")


func test_complete_is_refused_until_every_objective_is_met_and_rewards_once() -> void:
	var quest := _log.offer("ada", _proposal())
	_log.accept(quest.id)
	assert_eq(_stores.ada.count_of("loaf"), 1, "the reward is held by the quest")
	assert_eq(_log.check_complete("ada", quest.id), "not every objective is done: bring 2 × flour to ada; "
			+ "go to mill; talk to bo about the cracked millstone")
	assert_null(_log.complete("ada", quest.id))
	assert_eq(_pack.count_of("loaf"), 0, "no reward yet")

	_pack.add(Item.from_data(_world, "flour"), 2)
	_log.hand_over("ada")
	_log.visit("mill")
	assert_eq(_log.check_complete("ada", quest.id), "not every objective is done: talk to bo about the cracked millstone")
	_log.complete_objective("bo", quest.id)
	assert_true(quest.all_done())
	assert_eq(_log.check_complete("bo", quest.id), "quest \"ada_1\" is Ada's, not Bo's")
	assert_eq(_log.check_complete("ada", quest.id), "")

	watch_signals(_log)
	assert_eq(_log.complete("ada", quest.id), quest)
	assert_eq(quest.state, Quest.COMPLETED)
	assert_eq(_pack.count_of("loaf"), 2, "the reward is in the pack")
	assert_false(quest.reward.held)
	assert_signal_emit_count(_log, "quest_completed", 1)
	assert_eq(_log.check_complete("ada", quest.id), "quest \"ada_1\" is not under way (it is completed)")
	assert_null(_log.complete("ada", quest.id), "not twice")
	assert_eq(_pack.count_of("loaf"), 2, "the reward was given exactly once")
	assert_eq(_stores.ada.count_of("loaf"), 1)
	assert_eq(_log.check_offer("ada", _proposal({"reward": {"item_id": "loaf"}})), "", "Ada may offer another")
	assert_string_contains(QuestLog.turn_in_fact(quest), "Flour for the oven")


func test_complete_is_refused_when_the_reward_does_not_fit() -> void:
	var quest := _log.offer("ada", _objective({"type": "visit", "place_id": "mill"}))
	_log.accept(quest.id)
	_log.visit("mill")
	_pack.max_slots = 1
	_pack.add(Item.from_data(_world, "flour"), 1)
	assert_eq(_log.check_complete("ada", quest.id), "the player's pack is full")
	_pack.max_slots = 2
	assert_eq(_log.check_complete("ada", quest.id), "")


func test_failing_gives_a_held_reward_back() -> void:
	var quest := _log.offer("ada", _proposal())
	_log.accept(quest.id)
	assert_true(_log.fail(quest.id))
	assert_eq(quest.state, Quest.FAILED)
	assert_eq(_stores.ada.count_of("loaf"), 3)
	assert_false(_log.fail(quest.id))


func test_the_npc_prompt_shows_its_quest_and_what_others_send_the_player_for() -> void:
	assert_eq(_log.prompt_text("ada"), "")
	var quest := _log.offer("ada", _proposal())
	assert_eq(_log.prompt_text("ada"), "- You offered \"Flour for the oven\" (ada_1), not accepted yet: "
			+ "bring 2 × flour to ada; go to mill; talk to bo about the cracked millstone. Reward: 2 loaf.")
	assert_eq(_log.prompt_text("bo"), "", "Bo hears of it once it is under way")
	_log.accept(quest.id)
	_pack.add(Item.from_data(_world, "flour"), 1)
	_log.visit("mill")
	assert_eq(_log.prompt_text("ada"), "- The player is on your quest \"Flour for the oven\" (ada_1): "
			+ "bring 2 × flour to ada [has 1]; go to mill [done]; talk to bo about the cracked millstone [not yet]. "
			+ "Reward: 2 loaf. Not done yet.")
	assert_eq(_log.prompt_text("bo"), "- Ada's quest \"Flour for the oven\" (ada_1) has the player talk with you "
			+ "about the cracked millstone.")
	_log.complete_objective("bo", quest.id)
	_pack.add(Item.from_data(_world, "flour"), 1)
	_log.hand_over("ada")
	assert_string_contains(_log.prompt_text("ada"), "Every objective is done: turn it in.")
	assert_eq(_log.prompt_text("bo"), "")
	_log.complete("ada", quest.id)
	assert_eq(_log.prompt_text("ada"), "", "a quest turned in lives on in the NPC's memory, not here")


func test_quests_round_trip_mid_progress() -> void:
	var quest := _log.offer("ada", _proposal({"reward": {"crafted": {"base_type": "food", "name": "Honey cake",
			"description": "Sweet.", "tint": "#ddaa55", "stats": {"nourishment": 12.0}}}}))
	_log.accept(quest.id)
	_log.offer("bo", _objective({"type": "visit", "place_id": "inn"}).merged({"title": "Bo's errand",
			"reward": {"item_id": "flour"}}, true))
	_pack.add(Item.from_data(_world, "flour"), 1)
	_log.visit("mill")

	# Through JSON, as a save file would.
	var saved: Variant = JSON.parse_string(JSON.stringify(_log.to_dict()))
	var again := _new_log()
	again.load_dict(saved)
	assert_eq(again.to_dict(), _log.to_dict(), "everything comes back")
	var back := again.get_quest("ada_1")
	assert_eq(back.state, Quest.ACTIVE)
	assert_eq(back.objectives[0].progress, 1)
	assert_typeof(back.objectives[0].count, TYPE_INT)
	assert_true(back.objectives[1].done)
	assert_eq(back.reward_item().display_name, "Honey cake")
	assert_eq(again.pending_offer("bo").title, "Bo's errand")

	# It goes on from where it was, and new quests get new ids.
	_pack.add(Item.from_data(_world, "flour"), 1)
	assert_eq(back.objectives[0].progress, 2, "the loaded log follows the pack")
	again.hand_over("ada")
	again.complete_objective("bo", "ada_1")
	assert_eq(again.complete("ada", "ada_1"), back)
	assert_eq(_pack.count_of("quest_ada_1"), 1, "the honey cake")
	again.decline("bo_2")
	assert_eq(again.offer("bo", _objective({"type": "visit", "place_id": "inn"}).merged({"reward": {"item_id": "flour"}}, true)).id,
			"bo_3")


func test_quests_save_and_load_through_the_save_system() -> void:
	var saves: Node = get_tree().root.get_node("SaveSystem")
	var root_before: String = saves.root_dir
	saves.root_dir = TEST_ROOT
	saves.delete_slot()
	var quest := _log.offer("ada", _proposal())
	_log.accept(quest.id)
	_pack.add(Item.from_data(_world, "flour"), 2)
	_log.hand_over("ada")
	saves.register_section("quests", _log.to_dict, _log.load_dict)
	assert_eq(saves.write_slot(saves.collect()), OK)
	var file := FileAccess.get_file_as_string(saves.slot_path().path_join(saves.WORLD_FILE))
	assert_string_contains(file, "\"quests\"")
	assert_string_contains(file, "\"Flour for the oven\"")

	_log.clear()
	var loaded := _new_log()
	saves.register_section("quests", loaded.to_dict, loaded.load_dict)
	assert_eq(saves.load_game(), OK)
	var back := loaded.get_quest("ada_1")
	assert_not_null(back, "the quest came back")
	assert_eq(back.state, Quest.ACTIVE)
	assert_true(back.objectives[0].done, "the flour was handed over")
	assert_false(back.objectives[1].done)
	assert_true(back.reward.held)

	saves.unregister_section("quests")
	saves.delete_slot()
	saves.new_game()
	saves.root_dir = root_before
