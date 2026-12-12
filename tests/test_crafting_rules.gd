extends GutTest
## The engine's half of AI-judged crafting (CraftingRules): the power
## budget, and how the AI's proposal is clamped, cleaned or refused
## (docs/DESIGN.md, "Crafting"). Uses the authored materials (data/items/).

const WorldDataScript := preload("res://scripts/world/world_data.gd")

## Material counts -> the power budget. Tier points: 1 -> 4, 2 -> 10,
## 3 -> 25 a unit; capped at 20, 50 or 120 by the highest tier.
const BUDGET_TABLE := [
	[{}, 0],
	[{"unknown_stuff": 3}, 0],
	[{"flint": 1}, 4],
	[{"oak_branch": 2, "flint": 1}, 12],
	[{"oak_branch": 5}, 20],
	[{"oak_branch": 3, "river_reed": 2, "flint": 1}, 20],  # 24, capped at tier 1's 20
	[{"brass_cog": 1, "glowmoss": 1}, 20],
	[{"flint": 1, "brass_cog": 1}, 14],
	[{"iron_ingot": 2, "copper_pipe": 2}, 28],
	[{"iron_ingot": 3, "brass_cog": 2, "glowmoss": 1}, 50],  # 60, capped at tier 2's 50
	[{"ember_shard": 1}, 25],
	[{"ember_shard": 1, "iron_ingot": 2}, 45],
	[{"ember_shard": 1, "brass_cog": 1, "flint": 1}, 39],
	[{"ember_shard": 5}, 120],  # 125, capped at tier 3's 120
	[{"glowmoss": 0, "flint": 2}, 8],  # a zero count adds nothing, nor its tier
]

var _world: WorldDataScript


func before_all() -> void:
	_world = WorldDataScript.new()
	_world.load_dir(WorldDataScript.DEFAULT_DIR)


func after_all() -> void:
	_world.free()


## A successful reply proposing [param item] (merged over a valid goggles).
func _reply(item := {}, success := true) -> Dictionary:
	var proposal := {
		"base_type": "goggles", "name": "Glowmoss goggles", "description": "Brass goggles lined with glowmoss.",
		"tint": "#78e090", "stats": {"insight": 8.0, "defense": 4.0},
		"consumed": [{"material_id": "brass_cog", "count": 1.0}, {"material_id": "glowmoss", "count": 1.0}],
	}
	proposal.merge(item, true)
	return {"success": success, "flavour_text": "The lenses flicker green.", "item": proposal}


const CHOSEN := {"brass_cog": 1, "glowmoss": 1}


func test_the_power_budget_matches_the_table() -> void:
	for row in BUDGET_TABLE:
		assert_eq(CraftingRules.power_budget(row[0], _world), row[1], "budget of %s" % JSON.stringify(row[0]))


func test_the_highest_tier_and_the_recipe_key() -> void:
	assert_eq(CraftingRules.highest_tier({"flint": 3, "ember_shard": 1}, _world), 3)
	assert_eq(CraftingRules.highest_tier({"flint": 3, "ember_shard": 0}, _world), 1)
	assert_eq(CraftingRules.highest_tier({}, _world), 0)
	assert_eq(CraftingRules.recipe_key({"glowmoss": 2, "brass_cog": 1}), "brass_cog,glowmoss,glowmoss")
	assert_eq(CraftingRules.recipe_key({"brass_cog": 1.0, "glowmoss": 2.0, "flint": 0}),
			"brass_cog,glowmoss,glowmoss", "the same multiset, whatever the order and number type")


func test_a_reply_within_the_budget_is_kept_as_it_is() -> void:
	var outcome := CraftingRules.resolve_reply(_reply(), CHOSEN, _world)
	assert_true(outcome.success)
	assert_false(outcome.clamped)
	assert_eq(outcome.budget, 20)
	assert_eq(outcome.consumed, {"brass_cog": 1, "glowmoss": 1})
	assert_eq(outcome.item.kind, Item.KIND_ITEM)
	assert_eq(outcome.item.base_type, "goggles")
	assert_eq(outcome.item.display_name, "Glowmoss goggles")
	assert_eq(outcome.item.id, "crafted_glowmoss_goggles")
	assert_eq(outcome.item.tint.to_html(false), "78e090")
	assert_eq(outcome.item.stats, {"insight": 8.0, "defense": 4.0})
	assert_eq(outcome.item.tier, 2, "the tier defaults to the highest tier consumed")
	assert_eq(outcome.flavour_text, "The lenses flicker green.")
	assert_eq(outcome.notes, PackedStringArray())


func test_an_over_budget_reply_is_clamped_to_the_budget() -> void:
	var outcome := CraftingRules.resolve_reply(_reply({"stats": {"insight": 30, "defense": 10}, "tier": 3}),
			CHOSEN, _world)
	assert_true(outcome.success, "clamped, not refused")
	assert_true(outcome.clamped)
	assert_eq(outcome.item.stats, {"insight": 15.0, "defense": 5.0}, "scaled from 40 down to the budget 20")
	assert_eq(outcome.item.tier, 2, "tier 3 capped at the materials' highest tier")
	assert_eq(outcome.flavour_text, "The lenses flicker green.", "the flavour text is kept")

	outcome = CraftingRules.resolve_reply(_reply({"stats": {"insight": 25.4, "defense": 0.4}}), CHOSEN, _world)
	assert_eq(outcome.item.stats, {"insight": 20.0}, "rounded, scaled, and a stat that comes to 0 dropped")
	var total := 0.0
	for key in outcome.item.stats:
		total += outcome.item.stats[key]
	assert_lte(total, 20.0)


func test_the_clamp_never_exceeds_the_budget() -> void:
	for case in [[{"a": 7, "b": 7, "c": 7}, 20], [{"a": 99}, 4], [{"a": 1, "b": 1}, 1], [{"a": 3.6, "b": 3.6}, 7]]:
		var result: Array = CraftingRules.clamp_stats(case[0], case[1])
		var total := 0.0
		for key in result[0]:
			total += result[0][key]
			assert_eq(result[0][key], floorf(result[0][key]), "whole numbers")
		assert_lte(total, float(case[1]), "%s within %d" % [JSON.stringify(case[0]), case[1]])
		assert_true(result[1], "clamped")


func test_a_lower_tier_than_the_materials_is_kept() -> void:
	var outcome := CraftingRules.resolve_reply(_reply({"tier": 1}), CHOSEN, _world)
	assert_eq(outcome.item.tier, 1)
	assert_false(outcome.clamped)


func test_an_unknown_base_type_is_refused() -> void:
	var outcome := CraftingRules.resolve_reply(_reply({"base_type": "airship"}), CHOSEN, _world)
	assert_false(outcome.success)
	assert_null(outcome.item)
	assert_eq(outcome.consumed, {}, "nothing consumed")
	assert_eq(outcome.flavour_text, CraftingRules.UNUSABLE_LINE)
	assert_string_contains(outcome.notes[0], "unknown base type \"airship\"")

	outcome = CraftingRules.resolve_reply({"success": true, "flavour_text": "It works!"}, CHOSEN, _world)
	assert_false(outcome.success, "success without an item")


func test_stat_keys_the_base_type_does_not_allow_are_dropped() -> void:
	var outcome := CraftingRules.resolve_reply(_reply({"stats": {"insight": 6, "damage": 9, "luck": 2,
			"defense": -3, "speed": "fast"}}), CHOSEN, _world)
	assert_true(outcome.success)
	assert_eq(outcome.item.stats, {"insight": 6.0}, "only goggles' stats, positive numbers")
	assert_eq(outcome.notes.size(), 4, "each dropped stat noted: %s" % "; ".join(outcome.notes))


func test_consumed_must_be_a_subset_of_the_chosen_materials() -> void:
	var chosen := {"brass_cog": 2, "glowmoss": 1, "flint": 1}
	var outcome := CraftingRules.resolve_reply(_reply({"consumed": [{"material_id": "brass_cog", "count": 1},
			{"material_id": "glowmoss", "count": 1}]}), chosen, _world)
	assert_eq(outcome.consumed, {"brass_cog": 1, "glowmoss": 1}, "a subset is kept")
	assert_eq(outcome.budget, 20, "the budget of what is consumed")

	for bad in [
		[{"material_id": "ember_shard", "count": 1}],  # not chosen
		[{"material_id": "brass_cog", "count": 3}],  # more than chosen
		[{"material_id": "brass_cog", "count": 1}, {"material_id": "brass_cog", "count": 2}],  # 3 in all
		[{"material_id": "glowmoss", "count": 0.5}],  # not a whole count
		[{"material_id": "glowmoss", "count": 0}],
		[],
		"everything",
	]:
		outcome = CraftingRules.resolve_reply(_reply({"consumed": bad}), chosen, _world)
		assert_true(outcome.success, "still made")
		assert_eq(outcome.consumed, {"brass_cog": 2, "glowmoss": 1, "flint": 1},
				"%s: everything chosen is consumed" % JSON.stringify(bad))
		assert_eq(outcome.budget, 34)


func test_name_description_and_tint_are_cleaned() -> void:
	var long_name := "The Most Magnificent Glowing Goggles Ever Made In Mossbrook"
	var outcome := CraftingRules.resolve_reply(_reply({"name": long_name, "description": "x".repeat(500),
			"tint": "green"}), CHOSEN, _world)
	assert_eq(outcome.item.display_name.length(), CraftingRules.NAME_MAX)
	assert_true(outcome.item.display_name.ends_with("…"))
	assert_eq(outcome.item.description.length(), CraftingRules.DESCRIPTION_MAX)
	assert_eq("#" + outcome.item.tint.to_html(false), _world.get_base_type("goggles").tint,
			"a bad tint becomes the base type's")

	outcome = CraftingRules.resolve_reply(_reply({"name": "   "}), CHOSEN, _world)
	assert_eq(outcome.item.display_name, "Goggles", "a blank name becomes the base type's")
	assert_eq(CraftingRules.item_id_for("Ember-Kettle No. 2!"), "crafted_ember_kettle_no_2")
	assert_eq(CraftingRules.item_id_for("???"), "crafted_item")


func test_a_failure_keeps_the_ai_flavour_text() -> void:
	var outcome := CraftingRules.resolve_reply({"success": false, "flavour_text": "The reeds will not burn hot."},
			CHOSEN, _world)
	assert_false(outcome.success)
	assert_eq(outcome.flavour_text, "The reeds will not burn hot.")
	assert_eq(outcome.consumed, {})
