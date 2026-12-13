extends GutTest
## End-to-end: crafting at the village's bench (scenes/world/village.tscn;
## docs/DESIGN.md, "Crafting"), with a FakeAiProvider.
##
## - The player uses the bench with the interact action: the crafting panel
##   opens, takes the controls and pauses the clock. Picking materials shows
##   their power budget; Craft shows "The bench whirs and clanks…" while the
##   game goes on, then the judgement; the item is in the pack, with its
##   base type's icon and its tint, and in the recipe book.
## - Picking the same materials again offers the known recipe, made with no
##   AI call; so does the recipe book opened from the bench. B opens the
##   book anywhere else, read only.
## - A failed attempt shows the flavour text and keeps the materials.
## - A craft still running when the panel closes still finishes.
## - The recipe book is saved and loaded with the game (a test-only folder).

const SCENE := preload("res://scenes/world/village.tscn")
const TEST_ROOT := "user://test_saves/crafting_village"
const TIMEOUT := 30.0

var _village: Village
var _player: Player
var _panel: CraftingPanel
var _book_screen: RecipeBookScreen
var _fake: FakeAiProvider
var _clock: Node
var _saves: Node
var _saved := {}


func before_all() -> void:
	_clock = get_tree().root.get_node("GameClock")
	_saves = get_tree().root.get_node("SaveSystem")
	_saved = {"paused": _clock.paused, "hour": _clock.hour, "root": _saves.root_dir}
	_saves.root_dir = TEST_ROOT
	_clock.paused = true
	_clock.set_time(8.0)  # Fizzwick is at the workshop, not the bench.
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_panel = _village.crafting_panel
	_book_screen = _village.recipe_book_screen
	_fake = FakeAiProvider.new()
	add_child(_fake)
	_panel.provider = _fake
	if not _village.is_navigation_ready():
		await wait_for_signal(_village.navigation_ready, TIMEOUT, "navigation mesh baked")


func after_all() -> void:
	_panel.close()
	_book_screen.close()
	_village.free()
	_fake.free()
	_saves.delete_slot()
	_saves.new_game()
	_saves.root_dir = _saved.root
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused


func before_each() -> void:
	_panel.close()
	_book_screen.close()
	_village.inventory_screen.close()
	_fake.replies.clear()
	_fake.received.clear()
	_player.inventory.clear()
	_player.recipe_book.clear()
	_player.inventory.add(Item.from_data(_world(), "brass_cog"), 2)
	_player.inventory.add(Item.from_data(_world(), "glowmoss"), 3)
	_player.inventory.add(Item.from_data(_world(), "flint"), 1)
	_player.inventory.add(Item.from_data(_world(), "bread"), 1)
	_clock.paused = true


func _send_action(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await wait_process_frames(2)
	event = InputEventAction.new()
	event.action = action
	event.pressed = false
	Input.parse_input_event(event)
	await wait_process_frames(1)


## Stands the player in front of the bench and uses it.
func _use_bench() -> void:
	var bench: CraftingBench = _village.get_node("Mossbrook/Props/CraftingBench/Interactable")
	var front := bench.global_position + bench.global_basis.z * 0.8
	_player.global_position = Vector3(front.x, bench.global_position.y + 0.3, front.z)
	_player.velocity = Vector3.ZERO
	_player.look_toward(Vector3(bench.global_position.x - front.x, 0.0, bench.global_position.z - front.z).normalized())
	await wait_physics_frames(3)
	assert_eq(_player.current_interactable, bench, "the bench is offered")
	await _send_action(&"interact")
	assert_true(_panel.is_open(), "the crafting panel opens")


func _goggles_reply(delay := 0.0) -> Dictionary:
	return {"text": JSON.stringify({"success": true,
			"flavour_text": "You fit the cog behind a lens and pack glowmoss round it; the lens glows a soft green.",
			"item": {"base_type": "goggles", "name": "Glowmoss goggles",
				"description": "Brass goggles with glowmoss behind the lenses: the dark turns a dim, kind green.",
				"tint": "#78e090", "tier": 2, "stats": {"insight": 9, "defense": 3},
				"consumed": [{"material_id": "brass_cog", "count": 1}, {"material_id": "glowmoss", "count": 1}]}}),
			"delay_sec": delay}


func _craft(chosen: Dictionary, intent: String) -> CraftOutcome:
	_panel.clear_chosen()
	for id in chosen:
		_panel.set_chosen(id, chosen[id])
	_panel.set_intent(intent)
	clear_signal_watcher()
	watch_signals(_panel)
	_panel.get_craft_button().pressed.emit()
	if _panel.craft_blocker() != "":
		return null  # Craft is disabled: no attempt.
	if get_signal_emit_count(_panel, "craft_finished") == 0:
		await wait_for_signal(_panel.craft_finished, TIMEOUT, "the craft")
	return get_signal_parameters(_panel, "craft_finished")[0]


func test_craft_at_the_bench_then_make_it_again_from_the_known_recipe() -> void:
	_clock.paused = false
	await _use_bench()
	assert_true(_clock.paused, "the clock is paused while crafting")
	assert_false(_player.controls_enabled, "the panel has the controls")
	assert_eq(_panel.get_material_ids(), ["brass_cog", "glowmoss", "flint"] as Array[String],
			"the pack's materials, not the bread")

	_panel.set_chosen("brass_cog", 1)
	_panel.set_chosen("glowmoss", 1)
	assert_eq(_panel.get_chosen(), {"brass_cog": 1, "glowmoss": 1})
	assert_eq(_panel.get_budget_text(), "Power budget 20, up to tier 2.")
	assert_eq(_panel.get_known_rows().size(), 0, "nothing known yet")
	_panel.set_chosen("glowmoss", 9)
	assert_eq(_panel.get_chosen().glowmoss, 3, "no more than the pack holds")

	_fake.replies.append(_goggles_reply(0.4))
	_panel.clear_chosen()
	_panel.set_chosen("brass_cog", 1)
	_panel.set_chosen("glowmoss", 1)
	_panel.set_intent("wrap the brass cog in glowmoss and fix it to a goggle strap so I can see in the dark")
	clear_signal_watcher()
	watch_signals(_panel)
	var frame := Engine.get_process_frames()
	_panel.get_craft_button().pressed.emit()
	await wait_process_frames(5)
	assert_true(_panel.is_working(), "the bench whirs and clanks")
	assert_eq(_panel.get_status().get_node("StatusLabel").text, "The bench whirs and clanks…")
	assert_gt(Engine.get_process_frames(), frame + 4, "the game goes on meanwhile")
	await wait_for_signal(_panel.craft_finished, TIMEOUT, "the judgement")
	assert_false(_panel.is_working())
	var outcome: CraftOutcome = get_signal_parameters(_panel, "craft_finished")[0]
	assert_true(outcome.success, str(outcome))
	assert_eq(_fake.received.size(), 1)
	assert_string_contains(_fake.received[0].user_message, "so I can see in the dark")
	assert_string_contains(_panel.get_result_text(), "the lens glows a soft green")
	assert_string_contains(_panel.get_result_text(), "Glowmoss goggles\nGoggles · Uncommon\nInsight +9\nDefense +3")
	assert_string_contains(_panel.get_result_text(), "Used 1 × Brass cog, 1 × Glowmoss.")
	assert_eq(_player.inventory.count_of("crafted_glowmoss_goggles"), 1, "the goggles are in the pack")
	assert_eq(_player.inventory.count_of("brass_cog"), 1)
	assert_eq(_player.inventory.count_of("glowmoss"), 2)
	assert_eq(_player.recipe_book.size(), 1, "a recipe in the book")

	# The same materials again: the known recipe, made with no AI call.
	_panel.set_chosen("brass_cog", 1)
	_panel.set_chosen("glowmoss", 1)
	var known := _panel.get_known_rows()
	assert_eq(known.size(), 1, "the known recipe is offered")
	assert_eq(known[0].title, "Make Glowmoss goggles")
	var accept := InputEventAction.new()
	accept.action = &"ui_accept"
	accept.pressed = true
	known[0].gui_input.emit(accept)
	await wait_process_frames(1)
	assert_eq(_player.inventory.count_of("crafted_glowmoss_goggles"), 2, "a second pair")
	assert_eq(_player.inventory.count_of("brass_cog"), 0)
	assert_eq(_fake.received.size(), 1, "zero further AI calls")
	assert_string_contains(_panel.get_result_text(), "another Glowmoss goggles")

	await _send_action(&"ui_cancel")
	assert_false(_panel.is_open(), "Esc leaves the bench")
	assert_true(_player.controls_enabled)
	assert_false(_clock.paused, "the clock runs again")
	_clock.paused = true

	# In the inventory, with the goggles' icon in the AI's tint.
	assert_true(_village.inventory_screen.open())
	var index := _player.inventory.stacks().find_custom(func(s: Dictionary) -> bool:
		return s.item.id == "crafted_glowmoss_goggles")
	var icon := _village.inventory_screen.get_slot_icon(index)
	assert_eq(icon.texture.resource_path, "res://assets/mossbrook_items/icons/goggles.png")
	assert_eq((icon.material as ShaderMaterial).get_shader_parameter(&"tint"), Color.html("#78e090"))
	_village.inventory_screen.select(index)
	assert_string_contains(_village.inventory_screen.get_tooltip().get_text(), "Glowmoss goggles\nGoggles · Uncommon")
	_village.inventory_screen.close()
	var model := ItemVisuals.make_model(_player.inventory.stacks()[index].item, _world())
	assert_eq(model.get_child(0).scene_file_path, "res://assets/mossbrook_items/goggles.glb", "the goggles model")
	model.free()


func test_the_recipe_book_lists_recipes_and_makes_them_at_the_bench() -> void:
	await _use_bench()
	_fake.replies.append(_goggles_reply())
	await _craft({"brass_cog": 1, "glowmoss": 1}, "goggles to see in the dark")
	_panel.close()

	# B, out in the village: the book, read only.
	await _send_action(&"recipe_book")
	assert_true(_book_screen.is_open(), "B opens the recipe book")
	assert_false(_player.controls_enabled)
	assert_eq(_book_screen.get_rows().size(), 1)
	var row := _book_screen.get_rows()[0]
	assert_eq(row.title, "Glowmoss goggles")
	assert_eq(row.meta, "Goggles · 1 × Brass cog, 1 × Glowmoss")
	assert_string_contains(_book_screen.get_card().get_text(), "Insight +9\nDefense +3\nTier 2")
	assert_null(_book_screen.get_make_button(), "nothing to make away from the bench")
	await _send_action(&"recipe_book")
	assert_false(_book_screen.is_open(), "B closes it")
	assert_true(_player.controls_enabled)

	# From the bench: Make.
	await _use_bench()
	_panel.get_recipe_book_button().pressed.emit()
	assert_true(_book_screen.is_open(), "the Recipe book button opens it")
	assert_true(_book_screen.select_recipe("crafted_glowmoss_goggles"))
	var make := _book_screen.get_make_button()
	assert_not_null(make)
	assert_false(make.disabled, "the pack holds the materials")
	clear_signal_watcher()
	watch_signals(_panel)
	make.pressed.emit()
	assert_signal_emitted(_panel, "craft_finished")
	assert_false(_book_screen.is_open(), "the book closes to show the result")
	assert_true(_panel.is_open())
	assert_eq(_player.inventory.count_of("crafted_glowmoss_goggles"), 2)
	assert_eq(_fake.received.size(), 1, "no AI call for a known recipe")

	_panel.open_recipe_book()
	assert_true(_book_screen.select_recipe("crafted_glowmoss_goggles"))
	assert_true(_book_screen.get_make_button().disabled, "no cog left")
	await _send_action(&"ui_cancel")
	assert_false(_book_screen.is_open(), "Esc closes the book first")
	assert_true(_panel.is_open(), "and leaves the bench open")
	assert_false(_player.controls_enabled)
	_panel.close()


func test_a_failed_attempt_shows_the_flavour_text_and_keeps_the_materials() -> void:
	await _use_bench()
	var before := _player.inventory.to_dict()
	_fake.replies.append({"text": JSON.stringify({"success": false,
			"flavour_text": "You bang flint on glowmoss until it is a green smear. Nothing flies."})})
	var outcome := await _craft({"flint": 1, "glowmoss": 2}, "a flying machine")
	assert_false(outcome.success)
	assert_string_contains(_panel.get_result_text(), "You bang flint on glowmoss until it is a green smear.")
	assert_string_contains(_panel.get_result_text(), "Your materials are untouched.")
	assert_eq(_player.inventory.to_dict(), before, "every material kept")
	assert_true(_player.recipe_book.is_empty())

	outcome = await _craft({"brass_cog": 1}, "")
	assert_null(outcome, "no attempt")
	assert_true(_panel.get_craft_button().disabled, "Craft is disabled without an intent")
	assert_eq(_panel.get_bv_window().get_footer_note().text, "Describe what you are trying to make.")
	assert_eq(_fake.received.size(), 1, "no AI call without an intent")


func test_a_craft_still_running_when_the_panel_closes_still_finishes() -> void:
	await _use_bench()
	_fake.replies.append(_goggles_reply(0.3))
	_panel.set_chosen("brass_cog", 1)
	_panel.set_chosen("glowmoss", 1)
	_panel.set_intent("goggles")
	clear_signal_watcher()
	watch_signals(_panel)
	_panel.craft()
	_panel.close()
	assert_true(_player.controls_enabled)
	await wait_for_signal(_panel.craft_finished, TIMEOUT, "the judgement")
	assert_eq(_player.inventory.count_of("crafted_glowmoss_goggles"), 1)
	var toast := _player.hud.last_toast()
	assert_eq([toast.eyebrow, toast.title], [Hud.ITEM_ACQUIRED, "Glowmoss goggles"], "the goggles are toasted")


func test_the_recipe_book_is_saved_and_loaded_with_the_game() -> void:
	await _use_bench()
	_fake.replies.append(_goggles_reply())
	await _craft({"brass_cog": 1, "glowmoss": 1}, "goggles")
	_panel.close()
	_saves.new_game()
	var expected := _player.recipe_book.to_dict()
	assert_eq(_saves.write_slot(_saves.collect()), OK)
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_saves.slot_path().path_join("world.json")))
	assert_eq(world.recipes.recipes[0].item.name, "Glowmoss goggles", "the \"recipes\" section of world.json")

	_player.recipe_book.clear()
	assert_eq(_saves.load_game(), OK)
	assert_eq(_player.recipe_book.to_dict(), expected, "the book is back")
	assert_eq(_player.inventory.count_of("crafted_glowmoss_goggles"), 1, "and the goggles in the pack")


func _world() -> Node:
	return get_tree().root.get_node("WorldData")
