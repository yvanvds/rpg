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

	func check_offer_quest(_npc: Dictionary, _quest_id: String, _description: String) -> String:
		return ""

	func apply_walk_to(_npc: Dictionary, place_id: String) -> void:
		applied.append(["walk_to", place_id])

	func apply_give_item(_npc: Dictionary, item_id: String, count: int) -> void:
		applied.append(["give_item", item_id, count])

	func apply_offer_quest(_npc: Dictionary, quest_id: String, description: String) -> void:
		applied.append(["offer_quest", quest_id, description])


const NPC := {"name": "Fizzwick"}


func test_default_registry_has_the_starting_actions() -> void:
	var r := NpcActionRegistry.create_default()
	for t in ["none", "refuse", "end_conversation", "walk_to", "give_item", "offer_quest"]:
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
	assert_eq(r.validate({"type": "offer_quest"}, NPC), "needs \"quest_id\" or \"description\"")
	assert_string_contains(r.validate({"type": "offer_quest", "quest_id": ["x"]}, NPC), "must be a string")


func test_well_formed_actions_pass_when_hooks_allow() -> void:
	var r := NpcActionRegistry.create_default(AllowAllHooks.new())
	assert_eq(r.validate({"type": "walk_to", "target": "forge"}, NPC), "")
	assert_eq(r.validate({"type": "give_item", "item_id": "cog", "count": 2.0}, NPC), "")
	assert_eq(r.validate({"type": "give_item", "item_id": "cog"}, NPC), "", "count defaults to 1")
	assert_eq(r.validate({"type": "offer_quest", "description": "Find my spanner."}, NPC), "")
	assert_eq(r.validate({"type": "offer_quest", "quest_id": "lost_spanner"}, NPC), "")


func test_world_actions_are_not_supported_yet_by_default() -> void:
	var r := NpcActionRegistry.create_default()
	for action in [
		{"type": "walk_to", "target": "forge"},
		{"type": "give_item", "item_id": "cog", "count": 1.0},
		{"type": "offer_quest", "description": "Find my spanner."},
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
	r.apply({"type": "offer_quest", "quest_id": "lost_spanner"}, NPC)
	assert_eq(hooks.applied, [
		["walk_to", "forge"],
		["give_item", "cog", 3],
		["give_item", "gear", 1],
		["offer_quest", "lost_spanner", ""],
	])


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
