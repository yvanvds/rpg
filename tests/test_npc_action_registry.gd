extends GutTest
## Tests for NpcActionRegistry and its starting actions.

## Hooks that allow everything and record what was applied.
class AllowAllHooks:
	extends NpcWorldHooks
	var applied: Array = []

	func check_walk_to(_npc: Dictionary, _place_id: String) -> String:
		return ""

	func check_give_item(_npc: Dictionary, _item_id: String, _count: int) -> String:
		return ""

	func check_offer_quest(_npc: Dictionary, _proposal: Dictionary) -> String:
		return ""

	func check_accept_quest(_npc: Dictionary, _quest_id: String) -> String:
		return ""

	func check_complete_objective(_npc: Dictionary, _quest_id: String) -> String:
		return ""

	func check_complete_quest(_npc: Dictionary, _quest_id: String) -> String:
		return ""

	func turn_in_fact(_npc: Dictionary, quest_id: String) -> String:
		return "Did my task %s" % quest_id

	func quest_action_available(_npc: Dictionary, type: String) -> bool:
		return type != "complete_objective"

	func apply_walk_to(_npc: Dictionary, place_id: String) -> void:
		applied.append(["walk_to", place_id])

	func apply_give_item(_npc: Dictionary, item_id: String, count: int) -> void:
		applied.append(["give_item", item_id, count])

	func apply_offer_quest(_npc: Dictionary, proposal: Dictionary) -> void:
		applied.append(["offer_quest", proposal.get("title")])

	func apply_accept_quest(_npc: Dictionary, quest_id: String) -> void:
		applied.append(["accept_quest", quest_id])

	func apply_complete_objective(_npc: Dictionary, quest_id: String) -> void:
		applied.append(["complete_objective", quest_id])

	func apply_complete_quest(_npc: Dictionary, quest_id: String) -> void:
		applied.append(["complete_quest", quest_id])


const NPC := {"name": "Fizzwick"}


func test_default_registry_has_the_starting_actions() -> void:
	var r := NpcActionRegistry.create_default()
	for t in ["none", "refuse", "end_conversation", "lookup", "walk_to", "give_item", "offer_quest", "accept_quest",
			"complete_objective", "complete_quest"]:
		assert_true(r.has_type(t), t)
	var docs := r.describe_for_prompt()
	assert_string_contains(docs, "\"type\": \"walk_to\", \"target\"")
	assert_string_contains(docs, "\"item_id\"")


func test_none_and_refuse_are_accepted() -> void:
	var r := NpcActionRegistry.create_default()
	assert_eq(r.validate({"type": "none"}, NPC), "")
	assert_eq(r.validate({"type": "refuse", "reason": "Too busy."}, NPC), "")


func test_end_conversation_is_accepted_and_described() -> void:
	var r := NpcActionRegistry.create_default()
	assert_eq(NpcActionRegistry.END_CONVERSATION, "end_conversation")
	assert_eq(r.validate({"type": "end_conversation"}, NPC), "")
	r.apply({"type": "end_conversation"}, NPC)  # Changes nothing; must not fail.
	assert_string_contains(r.describe_for_prompt(), "{\"type\": \"end_conversation\"}: end the conversation")


func test_unknown_type_is_rejected() -> void:
	var r := NpcActionRegistry.create_default()
	assert_eq(r.validate({"type": "teleport", "target": "moon"}, NPC), "unknown action type \"teleport\"")


func test_action_without_type_or_not_an_object_is_rejected() -> void:
	var r := NpcActionRegistry.create_default()
	assert_eq(r.validate({"target": "forge"}, NPC), "the action has no \"type\"")
	assert_eq(r.validate({"type": 3.0}, NPC), "the action has no \"type\"")
	assert_string_contains(r.validate("walk_to", NPC), "must be an object")


func test_bad_params_are_rejected() -> void:
	var r := NpcActionRegistry.create_default(AllowAllHooks.new())
	assert_eq(r.validate({"type": "refuse"}, NPC), "missing \"reason\"")
	assert_eq(r.validate({"type": "refuse", "reason": "  "}, NPC), "\"reason\" is empty")
	assert_string_contains(r.validate({"type": "walk_to", "target": 5.0}, NPC), "\"target\" must be a string")
	assert_eq(r.validate({"type": "give_item", "count": 1.0}, NPC), "missing \"item_id\"")
	assert_string_contains(r.validate({"type": "give_item", "item_id": "cog", "count": 0.0}, NPC),
			"\"count\" must be a whole number")
	assert_string_contains(r.validate({"type": "give_item", "item_id": "cog", "count": 1.5}, NPC),
			"\"count\" must be a whole number")
	assert_string_contains(r.validate({"type": "give_item", "item_id": "cog", "count": "two"}, NPC),
			"\"count\" must be a whole number")
	assert_eq(r.validate({"type": "accept_quest", "quest_id": 3.0}, NPC), "\"quest_id\" must be a string, got 3.0")
	assert_eq(r.validate({"type": "complete_quest"}, NPC), "missing \"quest_id\"")
	assert_eq(r.validate({"type": "complete_objective", "quest_id": " "}, NPC), "\"quest_id\" is empty")


func test_well_formed_actions_pass_when_hooks_allow() -> void:
	var r := NpcActionRegistry.create_default(AllowAllHooks.new())
	assert_eq(r.validate({"type": "walk_to", "target": "forge"}, NPC), "")
	assert_eq(r.validate({"type": "give_item", "item_id": "cog", "count": 2.0}, NPC), "")
	assert_eq(r.validate({"type": "give_item", "item_id": "cog"}, NPC), "", "count defaults to 1")
	assert_eq(r.validate({"type": "offer_quest", "title": "The spanner"}, NPC), "", "the hooks check a proposal")
	assert_eq(r.validate({"type": "accept_quest"}, NPC), "", "quest_id is optional")
	assert_eq(r.validate({"type": "complete_quest", "quest_id": "fizzwick_1"}, NPC), "")


func test_world_actions_are_not_supported_yet_by_default() -> void:
	var r := NpcActionRegistry.create_default()
	for action in [
		{"type": "walk_to", "target": "forge"},
		{"type": "give_item", "item_id": "cog", "count": 1.0},
		{"type": "offer_quest", "title": "The spanner"},
		{"type": "accept_quest"},
		{"type": "complete_objective", "quest_id": "a_1"},
		{"type": "complete_quest", "quest_id": "a_1"},
	]:
		assert_string_contains(r.validate(action, NPC), NpcWorldHooks.NOT_SUPPORTED, str(action))


func test_shape_is_checked_before_the_hook() -> void:
	var r := NpcActionRegistry.create_default()
	assert_eq(r.validate({"type": "walk_to"}, NPC), "missing \"target\"")


func test_apply_calls_the_hooks() -> void:
	var hooks := AllowAllHooks.new()
	var r := NpcActionRegistry.create_default(hooks)
	r.apply({"type": "none"}, NPC)
	r.apply({"type": "walk_to", "target": "forge"}, NPC)
	r.apply({"type": "give_item", "item_id": "cog", "count": 3.0}, NPC)
	r.apply({"type": "give_item", "item_id": "gear"}, NPC)
	r.apply({"type": "offer_quest", "title": "The spanner"}, NPC)
	r.apply({"type": "accept_quest"}, NPC)
	r.apply({"type": "complete_objective", "quest_id": "bo_1"}, NPC)
	r.apply({"type": "complete_quest", "quest_id": "fizzwick_1"}, NPC)
	assert_eq(hooks.applied, [
		["walk_to", "forge"],
		["give_item", "cog", 3],
		["give_item", "gear", 1],
		["offer_quest", "The spanner"],
		["accept_quest", ""],
		["complete_objective", "bo_1"],
		["complete_quest", "fizzwick_1"],
	])


func test_complete_quest_keeps_a_fact_through_the_remember_checks() -> void:
	var memory := NpcMemory.new("fizzwick")
	var r := NpcActionRegistry.create_default(AllowAllHooks.new(), memory)
	r.apply({"type": "complete_quest", "quest_id": "fizzwick_1"}, NPC)
	assert_eq(memory.facts.size(), 1)
	assert_eq(memory.facts[0].fact, "Did my task fizzwick_1")
	# A fact it holds already is not kept twice; nor is one when memory is full.
	r.apply({"type": "complete_quest", "quest_id": "fizzwick_1"}, NPC)
	assert_eq(memory.facts.size(), 1, "remember's checks apply")
	for i in NpcMemory.MAX_FACTS + NpcMemory.FACT_OVERFLOW - 1:
		memory.add_fact("fact %d" % i)
	r.apply({"type": "complete_quest", "quest_id": "fizzwick_2"}, NPC)
	assert_eq(memory.facts.size(), NpcMemory.MAX_FACTS + NpcMemory.FACT_OVERFLOW, "a full memory keeps no more")
	# No memory (the debug chat): the quest still completes.
	NpcActionRegistry.create_default(AllowAllHooks.new()).apply({"type": "complete_quest", "quest_id": "x"}, NPC)


func test_the_prompt_lists_only_the_actions_available_to_the_npc() -> void:
	var r := NpcActionRegistry.create_default(AllowAllHooks.new())
	var docs := r.describe_for_prompt({"id": "fizzwick"})
	assert_string_contains(docs, "\"type\": \"complete_quest\"")
	assert_false(docs.contains("\"type\": \"complete_objective\""), "not available to this NPC now")
	assert_string_contains(r.describe_for_prompt(), "\"type\": \"complete_objective\"", "with no NPC, every action")
	# The plain hooks list offer_quest only, as before there were quests.
	var plain := NpcActionRegistry.create_default().describe_for_prompt({"id": "fizzwick"})
	assert_string_contains(plain, "\"type\": \"offer_quest\"")
	assert_false(plain.contains("accept_quest"))


func test_register_a_custom_action() -> void:
	var r := NpcActionRegistry.new()
	var log: Array = []
	r.register("wave", "{\"type\": \"wave\"}: wave",
			func(_a: Dictionary, _n: Dictionary) -> String: return "",
			func(a: Dictionary, _n: Dictionary) -> void: log.append(a.type))
	assert_eq(r.validate({"type": "wave"}, NPC), "")
	r.apply({"type": "wave"}, NPC)
	assert_eq(log, ["wave"])
	assert_eq(r.describe_for_prompt(), "- {\"type\": \"wave\"}: wave")


func test_offer_quest_names_every_material_and_good_that_can_be_fetched() -> void:
	var world: NpcKnowledge.WorldDataScript = autofree(NpcKnowledge.WorldDataScript.new())
	world.load_dir(NpcKnowledge.WorldDataScript.DEFAULT_DIR)
	var ids := NpcActionRegistry.fetchable_ids(world)
	for id: String in world.materials:
		assert_has(ids, id)
	for npc_id: String in world.npc_ids():
		for entry: Dictionary in world.get_npc(npc_id).inventory:
			assert_has(ids, entry.item_id, "%s's goods" % npc_id)
	assert_does_not_have(ids, "iron_sword", "gear is left out")
	for id in ids:
		assert_true(world.has_item(id), id)
	var r := NpcActionRegistry.create_default(AllowAllHooks.new(), null, world)
	var line := "|".join(ids)
	assert_string_contains(r.describe_for_prompt(), "\"item_id\":\"<one of %s>\"" % line)
	# The short description, while an offer waits (AllowAllHooks: always).
	assert_string_contains(r.describe_for_prompt(NPC), "Fetch only: " + line)
	assert_string_contains(NpcActionRegistry.create_default().describe_for_prompt(), "<item or material>",
			"without a world")
