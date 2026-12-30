extends GutTest
## AI-judged crafting with a FakeAiProvider (Crafter; docs/design/crafting.md):
## the judgement changes the pack and the recipe book only as the engine allows;
## a known recipe is made again with no AI call; a failure keeps the materials.

const WorldDataScript := preload("res://scripts/world/world_data.gd")

var _world: WorldDataScript
var _fake: FakeAiProvider
var _crafter: Crafter
var _pack: Inventory
var _book: RecipeBook


func before_all() -> void:
	_world = WorldDataScript.new()
	_world.load_dir(WorldDataScript.DEFAULT_DIR)


func after_all() -> void:
	_world.free()


func before_each() -> void:
	_fake = FakeAiProvider.new()
	add_child_autofree(_fake)
	_crafter = Crafter.new(_world, _fake)
	_pack = Inventory.new(24)
	_book = RecipeBook.new()
	_pack.add(Item.from_data(_world, "brass_cog"), 2)
	_pack.add(Item.from_data(_world, "glowmoss"), 3)
	_pack.add(Item.from_data(_world, "flint"), 1)


func _goggles_reply(extra := {}) -> Dictionary:
	var item := {
		"base_type": "goggles", "name": "Glowmoss goggles",
		"description": "Brass goggles whose lenses are lined with living glowmoss.",
		"tint": "#78e090", "stats": {"insight": 9, "defense": 3}, "tier": 2,
		"consumed": [{"material_id": "brass_cog", "count": 1}, {"material_id": "glowmoss", "count": 1}],
	}
	item.merge(extra, true)
	return {"text": JSON.stringify({"success": true, "flavour_text": "You fit the cog to a strap; the moss glows.",
			"item": item})}


func test_a_successful_craft_uses_the_materials_adds_the_item_and_records_a_recipe() -> void:
	_fake.replies.append(_goggles_reply())
	var chosen := {"brass_cog": 1, "glowmoss": 1}
	var outcome := await _crafter.craft(_pack, _book, chosen, "goggles so I can see in the dark")
	assert_true(outcome.success, str(outcome))
	assert_eq(_fake.received.size(), 1, "one AI call")
	assert_eq(_fake.received[0].tier, AiProvider.TIER_SMART, "on the smart tier by default")
	assert_eq(_fake.received[0].schema, Crafter.RESPONSE_SCHEMA)
	assert_eq(_pack.count_of("brass_cog"), 1, "one cog used")
	assert_eq(_pack.count_of("glowmoss"), 2, "one glowmoss used")
	assert_eq(_pack.count_of("flint"), 1, "the flint untouched")
	var made := _pack.get_item("crafted_glowmoss_goggles")
	assert_not_null(made, "the goggles are in the pack")
	assert_eq(made.kind, Item.KIND_ITEM)
	assert_eq(made.base_type, "goggles")
	assert_eq(made.tint.to_html(false), "78e090", "with the AI's tint")
	assert_eq(made.stats, {"insight": 9.0, "defense": 3.0}, "and its stats")
	assert_eq(ItemVisuals.mesh_path(made, _world), "res://assets/mossbrook_items/goggles.glb", "the goggles mesh")
	assert_eq(outcome.flavour_text, "You fit the cog to a strap; the moss glows.")

	assert_eq(_book.size(), 1, "a recipe")
	var recipe: Dictionary = _book.recipes()[0]
	assert_eq(recipe.key, "brass_cog,glowmoss")
	assert_eq(recipe.consumed, {"brass_cog": 1, "glowmoss": 1})
	assert_eq(recipe.item, made.to_dict())
	assert_eq(recipe.intent, "goggles so I can see in the dark")


func test_the_same_materials_offer_the_known_recipe_and_make_it_with_no_ai_call() -> void:
	_fake.replies.append(_goggles_reply())
	await _crafter.craft(_pack, _book, {"brass_cog": 1, "glowmoss": 1}, "goggles to see in the dark")
	assert_eq(_fake.received.size(), 1)

	var known := _book.find({"glowmoss": 1, "brass_cog": 1})
	assert_eq(known.size(), 1, "the same materials, in any order, find the recipe")
	assert_eq(known[0].item.name, "Glowmoss goggles")
	assert_eq(_book.find({"glowmoss": 2, "brass_cog": 1}).size(), 0, "other counts do not")

	var outcome := _crafter.craft_known(_pack, known[0])
	assert_true(outcome.success, str(outcome))
	assert_true(outcome.from_recipe)
	assert_eq(_fake.received.size(), 1, "zero further AI calls")
	assert_eq(_crafter.requests_made, 1)
	assert_eq(_pack.count_of("crafted_glowmoss_goggles"), 2, "a second pair, stacked with the first")
	assert_eq(_pack.count_of("brass_cog"), 0)
	assert_eq(_pack.count_of("glowmoss"), 1)

	outcome = _crafter.craft_known(_pack, known[0])
	assert_false(outcome.success, "no cog left")
	assert_eq(outcome.flavour_text, "You do not have 1 × Brass cog.")
	assert_eq(_pack.count_of("glowmoss"), 1, "nothing taken")
	assert_eq(_fake.received.size(), 1)


func test_a_failed_craft_keeps_the_materials_and_shows_the_flavour_text() -> void:
	_fake.replies.append({"text": JSON.stringify({"success": false,
			"flavour_text": "Flint and moss make neither light nor sense; the bench grinds to a halt.",
			"item": null})})
	var before := _pack.to_dict()
	var outcome := await _crafter.craft(_pack, _book, {"flint": 1, "glowmoss": 2}, "a flying machine")
	assert_false(outcome.success)
	assert_eq(outcome.flavour_text, "Flint and moss make neither light nor sense; the bench grinds to a halt.")
	assert_eq(_pack.to_dict(), before, "every material kept")
	assert_true(_book.is_empty(), "no recipe")


func test_a_reply_must_say_what_the_item_is_even_when_there_is_none() -> void:
	# Left to choose, the model left the item out of its successes too (#190).
	for success in [true, false]:
		var reply := {"success": success, "flavour_text": "The bench whirs."}
		assert_string_contains(JsonSchemaLite.validate(reply, Crafter.RESPONSE_SCHEMA), "\"item\"",
				"success %s: an item left out is off schema" % success)
		reply.item = null
		assert_eq(JsonSchemaLite.validate(reply, Crafter.RESPONSE_SCHEMA), "", "success %s: null is allowed" % success)
	assert_eq(JsonSchemaLite.validate(JSON.parse_string(_goggles_reply().text), Crafter.RESPONSE_SCHEMA), "")
	assert_string_contains(_crafter.build_system_prompt(), "\"item\" is null when success is false")


func test_a_success_without_an_item_makes_nothing_and_keeps_the_materials() -> void:
	var before := _pack.to_dict()
	_fake.replies.append({"text": JSON.stringify({"success": true, "flavour_text": "It glows!", "item": null})})
	var outcome := await _crafter.craft(_pack, _book, {"brass_cog": 1, "glowmoss": 1}, "goggles")
	assert_false(outcome.success)
	assert_eq(outcome.flavour_text, CraftingRules.UNUSABLE_LINE, "not the words for a success")
	assert_eq(_pack.to_dict(), before, "every material kept")
	assert_true(_book.is_empty(), "no recipe")


func test_an_unusable_reply_or_a_provider_error_keeps_the_materials() -> void:
	var before := _pack.to_dict()
	_fake.replies.append({"error": "the CLI timed out"})
	var outcome := await _crafter.craft(_pack, _book, {"brass_cog": 1}, "a tiny clock")
	assert_false(outcome.success)
	assert_eq(outcome.error, "the CLI timed out")
	assert_eq(outcome.flavour_text, Crafter.ERROR_LINE)

	_fake.replies.append({"text": "{\"success\": \"yes\"}"})
	outcome = await _crafter.craft(_pack, _book, {"brass_cog": 1}, "a tiny clock")
	assert_false(outcome.success, "off schema")

	_fake.replies.append(_goggles_reply({"base_type": "airship"}))
	outcome = await _crafter.craft(_pack, _book, {"brass_cog": 1, "glowmoss": 1}, "an airship")
	assert_false(outcome.success, "unknown base type refused")
	assert_eq(_pack.to_dict(), before, "every material kept")
	assert_true(_book.is_empty())


func test_nothing_is_asked_for_a_choice_the_pack_cannot_make() -> void:
	var cases := [
		[{}, "goggles", "Pick some materials first."],
		[{"brass_cog": 3}, "goggles", "You do not have 3 × Brass cog."],
		[{"bread": 1}, "toast", "Bread is not a crafting material."],
		[{"brass_cog": 1}, "   ", "Describe what you are trying to make."],
	]
	for case in cases:
		var outcome := await _crafter.craft(_pack, _book, case[0], case[1])
		assert_false(outcome.success)
		assert_eq(outcome.flavour_text, case[2])
	assert_eq(_fake.received.size(), 0, "no AI call")


func test_an_over_budget_judgement_is_clamped_before_it_reaches_the_pack() -> void:
	_fake.replies.append(_goggles_reply({"stats": {"insight": 80, "defense": 20, "damage": 50}, "tier": 3}))
	var outcome := await _crafter.craft(_pack, _book, {"brass_cog": 1, "glowmoss": 1}, "the best goggles ever")
	assert_true(outcome.success)
	assert_true(outcome.clamped)
	var made := _pack.get_item(outcome.item.id)
	assert_eq(made.stats, {"insight": 16.0, "defense": 4.0}, "damage dropped, the rest scaled to the budget 20")
	assert_eq(made.tier, 2, "tier capped")
	assert_eq(_book.recipes()[0].item.stats, made.stats, "the recipe keeps the clamped item")


func test_a_full_pack_keeps_the_materials() -> void:
	var pack := Inventory.new(1)
	pack.add(Item.from_data(_world, "brass_cog"), 2)
	_fake.replies.append(_goggles_reply({"consumed": [{"material_id": "brass_cog", "count": 1}]}))
	var outcome := await _crafter.craft(pack, _book, {"brass_cog": 2}, "goggles")
	assert_false(outcome.success)
	assert_eq(outcome.error, "the pack is full")
	assert_eq(pack.count_of("brass_cog"), 2, "the cog is back")

	pack.clear()
	pack.add(Item.from_data(_world, "brass_cog").owned_by("fizzwick"), 2)
	_fake.replies.append(_goggles_reply({"consumed": [{"material_id": "brass_cog", "count": 1}]}))
	assert_false((await _crafter.craft(pack, _book, {"brass_cog": 2}, "goggles")).success)
	assert_eq([pack.get_item("brass_cog").owner, pack.used_slots()], ["fizzwick", 1], "a stolen one is still stolen")
	assert_true(_book.is_empty())


func test_two_different_inventions_with_one_name_get_their_own_ids() -> void:
	_fake.replies.append(_goggles_reply())
	await _crafter.craft(_pack, _book, {"brass_cog": 1, "glowmoss": 1}, "goggles")
	_fake.replies.append(_goggles_reply({"tint": "#ff0000", "consumed": [{"material_id": "glowmoss", "count": 2}]}))
	var outcome := await _crafter.craft(_pack, _book, {"glowmoss": 2}, "red goggles")
	assert_true(outcome.success)
	assert_eq(outcome.item.id, "crafted_glowmoss_goggles_2", "not stacked with the green ones")
	assert_eq(_pack.count_of("crafted_glowmoss_goggles"), 1)
	assert_eq(_pack.count_of("crafted_glowmoss_goggles_2"), 1)
	assert_eq(_book.size(), 2)


func test_the_prompt_carries_the_lore_the_materials_the_base_types_and_the_budget() -> void:
	var system := _crafter.build_system_prompt()
	assert_string_contains(system, _world.lore.premise)
	for id in _world.base_types:
		assert_eq(system.contains("- %s: " % id), id != "lantern", "base type %s: all but the lantern can be crafted (#507)" % id)
	assert_string_contains(system, "Stats: insight, defense.", "goggles' allowed stats")
	assert_string_contains(system, "\"consumed\"")
	var message := _crafter.build_user_message({"brass_cog": 1, "glowmoss": 2}, "goggles to see in the dark")
	assert_string_contains(message, "- brass_cog: Brass cog, tier 2, mechanical, conductive, × 1; A small")
	assert_string_contains(message, "- glowmoss: Glowmoss, tier 2, luminous, arcane, × 2;")
	assert_string_contains(message, "Power budget: 30")
	assert_string_contains(message, "highest tier 2")
	assert_string_contains(message, "\"goggles to see in the dark\"")


func test_the_prompt_marks_gear_and_asks_for_its_three_colours() -> void:
	var system := _crafter.build_system_prompt()
	for id in _world.base_types:
		if id == "lantern":
			continue
		var line: String = Array(system.split("\n")).filter(func(l: String) -> bool: return l.begins_with("- %s: " % id))[0]
		assert_eq(line.ends_with(" Gear."), _world.base_types[id].has("slot"), "%s is marked gear only if worn" % id)
	assert_string_contains(system, "\"tints\": {\"primary\": \"#rrggbb\", \"secondary\": \"#rrggbb\", \"trim\": \"#rrggbb\"}")
	assert_eq(Crafter.RESPONSE_SCHEMA.properties.item.properties.tints.properties.keys(),
			["primary", "secondary", "trim"], "the reply schema has the three channels")


func test_a_crafted_jerkin_comes_out_in_the_colours_asked_for() -> void:
	_pack.add(Item.from_data(_world, "spider_silk"), 1)
	_fake.replies.append({"text": JSON.stringify({"success": true, "flavour_text": "You weave and dye.",
			"item": {"base_type": "jerkin", "name": "Crimson jerkin", "description": "Silk dyed crimson.",
				"tint": "#a02028", "tints": {"primary": "#a02028", "secondary": "#1c1c24", "trim": "#d0a050"},
				"stats": {"defense": 6, "speed": 4}, "consumed": [{"material_id": "spider_silk", "count": 1}]}})})
	var outcome := await _crafter.craft(_pack, _book, {"spider_silk": 1}, "a crimson jerkin with gold trim")
	assert_true(outcome.success, str(outcome))
	var made := _pack.get_item("crafted_crimson_jerkin")
	assert_eq(ItemVisuals.slot_of(made, _world), "chest", "it is worn on the chest")
	assert_eq(made.gear_tints(), {"primary": Color.html("#a02028"), "secondary": Color.html("#1c1c24"),
			"trim": Color.html("#d0a050")})
	assert_eq(RecipeBook.make_item(_book.recipes()[0]).gear_tints(), made.gear_tints(), "the recipe keeps them")


func test_the_prompt_stays_within_its_budget_with_every_material_chosen() -> void:
	var all := {}
	for id in _world.materials:
		all[id] = 3
	var size := _crafter.build_system_prompt().length() \
			+ _crafter.build_user_message(all, "x".repeat(Crafter.INTENT_MAX)).length()
	gut.p("crafting prompt with every material: %d characters" % size)
	assert_lt(size, Crafter.CHAR_BUDGET)


func test_the_tier_comes_from_the_project_setting() -> void:
	var saved: Variant = ProjectSettings.get_setting(Crafter.SETTING_TIER)
	ProjectSettings.set_setting(Crafter.SETTING_TIER, "fast")
	assert_eq(Crafter.new(_world, _fake).tier, AiProvider.TIER_FAST)
	ProjectSettings.set_setting(Crafter.SETTING_TIER, saved)
	assert_eq(Crafter.new(_world, _fake).tier, AiProvider.TIER_SMART)
