extends GutTest
## End-to-end: the crafting panel as the Brass & Vellum Workbench window
## (scenes/ui/crafting_panel.tscn; docs/DESIGN.md, "Crafting") at the
## village's bench (scenes/world/village.tscn), with a FakeAiProvider.
##
## - It is a BvWindow "Workbench": the pack's materials as BvSlots on the
##   left; choosing one moves it into the chosen-material wells, where − and
##   + set the count within what the pack holds. Craft (brass, last) is
##   disabled with the reason in the footer while nothing is chosen or the
##   intent is empty; Clear (ghost) empties both.
## - While the AI judges, the gear, "The bench whirs and clanks…" and the
##   thinking dots show and the inputs are disabled. A success shows the
##   item's large slot and card (the type line names the rarity), a clamped
##   one the tempered note; a failure its flavour text and "untouched".
## - A known recipe for the chosen materials is a "Make <name>" row that
##   makes it with no AI call.
##
## Run with a display (xvfb-run at 1920×1080, not --headless) to also save
## screenshots to user://screenshots/workbench_*.png.

const SCENE := preload("res://scenes/world/village.tscn")
const Keys := preload("res://tests/ui_keys.gd")
const TEST_ROOT := "user://test_saves/workbench_village"
const TIMEOUT := 30.0

var _saves: Node
var _clock: Node
var _saved := {}
var _fake: FakeAiProvider
var _village: Village
var _player: Player
var _panel: CraftingPanel


func before_all() -> void:
	_saves = get_tree().root.get_node("SaveSystem")
	_clock = get_tree().root.get_node("GameClock")
	_saved = {"root": _saves.root_dir, "paused": _clock.paused, "hour": _clock.hour, "day": _clock.day}
	_saves.root_dir = TEST_ROOT
	_saves.delete_slot()
	_saves.new_game()
	_clock.paused = true
	_clock.day = 1
	_clock.set_time(8.0)  # Fizzwick is at the workshop, not the bench.
	_fake = FakeAiProvider.new()
	add_child(_fake)
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_panel = _village.crafting_panel
	_panel.provider = _fake
	if not _village.is_navigation_ready():
		await wait_for_signal(_village.navigation_ready, TIMEOUT, "navigation mesh baked")


func after_all() -> void:
	_panel.close()
	_village.recipe_book_screen.close()
	_village.free()
	_saves.delete_slot()
	_saves.new_game()
	_saves.root_dir = _saved.root
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused
	_fake.free()
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, false)


func before_each() -> void:
	_panel.close()
	_village.recipe_book_screen.close()
	_fake.replies.clear()
	_fake.received.clear()
	_player.inventory.clear()
	_player.recipe_book.clear()
	_add("brass_cog", 2)
	_add("glowmoss", 3)
	_add("flint", 1)
	_add("bread", 1)
	_clock.paused = true
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, true)


func _world() -> Node:
	return get_tree().root.get_node("WorldData")


func _add(id: String, count := 1) -> void:
	assert_true(_player.inventory.add(Item.from_data(_world(), id), count), "%d × %s in the pack" % [count, id])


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
	assert_true(_panel.is_open(), "the workbench opens")


func _shot(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var gut_layers := get_tree().root.find_children("GutLayer", "CanvasLayer", true, false)
	for layer: CanvasLayer in gut_layers:
		layer.visible = false
	await wait_process_frames(3)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/workbench_%s.png" % file
	get_viewport().get_texture().get_image().save_png(path)
	for layer: CanvasLayer in gut_layers:
		layer.visible = true
	gut.p("screenshot: %s" % ProjectSettings.globalize_path(path))


func _reply(stats: Dictionary, delay := 0.0) -> Dictionary:
	return {"text": JSON.stringify({"success": true,
			"flavour_text": "You fit the cog behind a lens and pack glowmoss round it; the lens glows a soft green.",
			"item": {"base_type": "goggles", "name": "Glowmoss goggles",
				"description": "Brass goggles with glowmoss behind the lenses: the dark turns a dim, kind green.",
				"tint": "#78e090", "tier": 2, "stats": stats,
				"consumed": [{"material_id": "brass_cog", "count": 1}, {"material_id": "glowmoss", "count": 1}]}}),
			"delay_sec": delay}


func _choose_goggles(intent := "goggles to see in the dark") -> void:
	_panel.clear()
	_panel.choose("brass_cog")
	_panel.choose("glowmoss")
	_panel.set_intent(intent)


func _craft_and_wait() -> CraftOutcome:
	clear_signal_watcher()
	watch_signals(_panel)
	_panel.get_craft_button().pressed.emit()
	if get_signal_emit_count(_panel, "craft_finished") == 0:
		await wait_for_signal(_panel.craft_finished, TIMEOUT, "the judgement")
	return get_signal_parameters(_panel, "craft_finished")[0]


func _well_ids() -> Array:
	return _panel.get_wells().map(func(well: Control) -> String: return CraftingPanel.get_well_material(well)) \
			.filter(func(id: String) -> bool: return id != "")


func test_it_is_a_workbench_window_with_the_packs_materials_as_slots() -> void:
	await _use_bench()
	var window := _panel.get_bv_window()
	assert_true(window is BvWindow and window.is_visible_in_tree(), "a BvWindow")
	assert_eq(window.title, "Workbench")
	await wait_process_frames(2)
	assert_almost_eq(window.get_global_rect().get_center(), window.get_viewport_rect().get_center(), Vector2(2, 2),
			"in the middle of the screen")
	assert_eq(_panel.get_material_ids(), ["brass_cog", "glowmoss", "flint"] as Array[String], "materials, not the bread")
	var slots := _panel.get_material_slots()
	assert_eq(slots.size(), 3)
	assert_eq(slots[0].get_count_label().text, "2", "the cogs' count")
	assert_eq(slots[1].get_count_label().text, "3")
	assert_eq(slots[1].theme_type_variation, UiTokens.TYPE_SLOT_UNCOMMON, "glowmoss is tier 2: the uncommon edge")
	assert_eq(slots[2].theme_type_variation, UiTokens.TYPE_SLOT, "flint keeps the iron edge")
	assert_eq(_panel.get_wells().size(), CraftingPanel.WELLS, "clear wells, waiting")
	assert_true(_panel.get_wells().all(func(well: Control) -> bool: return well.get_node("Slot").is_empty()))
	assert_false(_panel.get_wells()[0].get_node("Buttons/More").visible, "an empty well has no − or +")
	assert_true(_panel.get_intent_input().has_focus(), "the intent has the focus")
	slots[0].grab_focus()
	assert_eq(_panel.get_tooltip().get_target(), slots[0], "a focused slot shows its card")
	assert_string_contains(_panel.get_tooltip().get_text(), "Brass cog\nMaterial · Uncommon")

	# The footer: Clear (ghost) then Craft (brass), last; disabled, with the reason.
	var actions := window.get_actions()
	assert_eq(actions, [_panel.get_clear_button(), _panel.get_craft_button()] as Array[Button])
	assert_eq(actions[0].theme_type_variation, UiTokens.TYPE_GHOST_BUTTON)
	assert_eq(actions[1].text, "CRAFT")
	assert_true(_panel.get_craft_button().disabled, "nothing chosen")
	assert_eq(window.get_footer_note().text, "Choose some materials first.", "the reason, beside it")
	assert_true(_panel.get_clear_button().disabled, "nothing to clear")

	# The intent: a labelled text area with an example, not a label, as placeholder.
	var intent := _panel.get_intent_input()
	assert_eq(intent.get_parent().get_node("IntentLabel").text, "What are you trying to make?")
	assert_true(intent.placeholder_text.begins_with("e.g. "), "the placeholder is an example")
	await _send_action(&"ui_cancel")
	assert_false(_panel.is_open(), "Esc closes it")
	assert_true(_player.controls_enabled)
	await _use_bench()
	_panel.get_bv_window().get_close_button().pressed.emit()
	assert_false(_panel.is_open(), "the close knob closes it")
	assert_true(_player.controls_enabled)


func test_choosing_a_slot_moves_it_into_the_wells_and_minus_plus_set_the_count() -> void:
	await _use_bench()
	var slots := _panel.get_material_slots()
	slots[1].pressed.emit()
	assert_eq(_panel.get_chosen(), {"glowmoss": 1}, "a glowmoss chosen")
	assert_eq(_well_ids(), ["glowmoss"], "in the first well")
	var well := _panel.get_wells()[0]
	assert_eq(well.get_node("Slot").get_icon().texture, slots[1].get_icon().texture, "with its icon")
	assert_eq(slots[1].get_count_label().text, "2", "two left in the grid")
	assert_eq(_panel.get_budget_text(), "Power budget 10, up to tier 2.")

	# + up to what the pack holds.
	well.get_node("Buttons/More").pressed.emit()
	well = _panel.get_wells()[0]
	assert_eq(_panel.get_chosen(), {"glowmoss": 2})
	assert_eq(well.get_node("Slot").get_count_label().text, "2")
	well.get_node("Buttons/More").pressed.emit()
	well = _panel.get_wells()[0]
	assert_eq(_panel.get_chosen(), {"glowmoss": 3})
	assert_true(well.get_node("Buttons/More").disabled, "no more glowmoss in the pack")
	assert_true(_panel.get_material_slots()[1].is_empty(), "the grid's slot is empty: all of it is in the well")
	assert_true(_panel.get_material_slots()[1].disabled)
	_panel.set_chosen("glowmoss", 9)
	assert_eq(_panel.get_chosen(), {"glowmoss": 3}, "never more than the pack holds")

	# A second material, in the next well.
	_panel.get_material_slots()[0].pressed.emit()
	assert_eq(_well_ids(), ["glowmoss", "brass_cog"])
	# − down to nothing: the material leaves the wells.
	_panel.get_wells()[1].get_node("Buttons/Less").pressed.emit()
	assert_eq(_panel.get_chosen(), {"glowmoss": 3})
	assert_eq(_well_ids(), ["glowmoss"])
	assert_eq(_panel.get_wells().size(), CraftingPanel.WELLS)
	_panel.get_wells()[0].get_node("Buttons/Less").pressed.emit()
	assert_eq(_panel.get_chosen(), {"glowmoss": 2})
	assert_eq(_panel.get_material_slots()[1].get_count_label().text, "1", "one back in the grid")

	# The keyboard: a focused slot is chosen with Enter.
	_panel.get_material_slots()[2].grab_focus()
	Keys.press(get_viewport(), KEY_ENTER)
	assert_eq(_panel.get_chosen(), {"glowmoss": 2, "flint": 1}, "Enter on the flint's slot")
	_panel.close()


func test_craft_is_disabled_with_a_reason_until_materials_and_an_intent_are_given() -> void:
	await _use_bench()
	var craft := _panel.get_craft_button()
	var note := _panel.get_bv_window().get_footer_note()
	assert_true(craft.disabled)
	assert_eq(note.text, "Choose some materials first.")
	_panel.set_intent("goggles")
	assert_true(craft.disabled, "an intent alone is not enough")
	assert_eq(note.text, "Choose some materials first.")
	assert_false(_panel.get_clear_button().disabled, "the intent can be cleared")
	_panel.set_intent("")
	_panel.choose("brass_cog")
	assert_true(craft.disabled, "materials alone are not enough")
	assert_eq(note.text, "Describe what you are trying to make.")
	_panel.set_intent("   ")
	assert_true(craft.disabled, "blank is no intent")
	_panel.set_intent("goggles")
	assert_false(craft.disabled, "materials and an intent")
	assert_false(note.visible, "no reason left")

	# Clear empties the wells and the intent.
	_panel.set_intent("goggles")
	_panel.get_clear_button().pressed.emit()
	assert_eq(_panel.get_chosen(), {})
	assert_eq(_panel.get_intent(), "")
	assert_true(craft.disabled)
	_panel.close()


func test_while_crafting_the_bench_works_and_a_success_shows_the_item_card() -> void:
	await _use_bench()
	_choose_goggles()
	_fake.replies.append(_reply({"insight": 9, "defense": 3}, 0.4))
	clear_signal_watcher()
	watch_signals(_panel)
	# Enter in the intent crafts.
	_panel.get_intent_input().grab_focus()
	Keys.press(get_viewport(), KEY_ENTER)
	await wait_process_frames(3)
	assert_true(_panel.is_working(), "the bench is working")
	assert_true(_panel.get_status().is_visible_in_tree())
	assert_eq(_panel.get_status().get_node("StatusLabel").text, "The bench whirs and clanks…")
	assert_true(_panel.get_status().get_node("Gear").is_visible_in_tree(), "the gear")
	assert_true(_panel.get_thinking().is_visible_in_tree(), "the thinking dots")
	assert_false(_panel.get_thinking().is_animating(), "standing still with reduced motion")
	assert_false(_panel.get_intent_input().editable, "the intent is disabled")
	assert_eq(_panel.get_intent(), "goggles to see in the dark", "no new line typed")
	assert_true(_panel.get_craft_button().disabled)
	assert_true(_panel.get_clear_button().disabled)
	assert_true(_panel.get_recipe_book_button().disabled)
	assert_true(_panel.get_material_slots().all(func(slot: BvSlot) -> bool: return slot.disabled), "the slots")
	for button in ["Less", "More"]:
		assert_true(_panel.get_wells()[0].get_node("Buttons/" + button).disabled, "the well's %s" % button)
	assert_false(_panel.get_result().visible, "no result yet")
	await _shot("working")

	await wait_for_signal(_panel.craft_finished, TIMEOUT, "the judgement")
	var outcome: CraftOutcome = get_signal_parameters(_panel, "craft_finished")[0]
	assert_true(outcome.success, str(outcome))
	assert_false(outcome.clamped)
	assert_false(_panel.is_working())
	assert_true(_panel.get_intent_input().editable)
	assert_true(_panel.get_result().is_visible_in_tree(), "the result shows")
	var slot := _panel.get_result_slot()
	assert_true(slot.large and slot.is_visible_in_tree(), "the item in a large slot")
	assert_eq(slot.theme_type_variation, UiTokens.TYPE_SLOT_UNCOMMON)
	var card := _panel.get_card()
	assert_eq(card.find_child("Name", true, false).text, "Glowmoss goggles")
	assert_eq(card.find_child("Name", true, false).theme_type_variation, UiTokens.TYPE_ITEM_NAME_UNCOMMON,
			"the name in its rarity's colour")
	assert_eq(card.find_child("TypeLine", true, false).text, "Goggles · Uncommon", "the type line names the rarity")
	assert_eq(card.find_child("Stats", true, false).get_node("Insight/Value").text, "+9", "stats with their signs")
	var description: String = card.find_child("FlavorText", true, false).text
	assert_true(description.begins_with("“") and description.ends_with("”"), "in quotes")
	var text := _panel.get_result_text()
	assert_string_contains(text, "the lens glows a soft green", "the AI's flavour text")
	assert_false(text.contains(CraftingPanel.TEMPERED_TEXT), "not tempered")
	assert_string_contains(text, "Used 1 × Brass cog, 1 × Glowmoss.")
	var toast := _player.hud.last_toast()
	assert_eq([toast.eyebrow, toast.title], [Hud.ITEM_ACQUIRED, "Glowmoss goggles"], "the Item acquired toast")
	assert_eq(_panel.get_intent(), "", "the intent is cleared after a success")
	assert_eq(_panel.get_chosen(), {"brass_cog": 1, "glowmoss": 1}, "the choice is kept while the pack holds it")
	await _shot("result")
	_panel.close()


func test_a_clamped_result_says_its_power_was_tempered() -> void:
	await _use_bench()
	_choose_goggles()
	_fake.replies.append(_reply({"insight": 30, "defense": 10}))
	var outcome := await _craft_and_wait()
	assert_true(outcome.success)
	assert_true(outcome.clamped, "over the budget of 20")
	assert_string_contains(_panel.get_result_text(), "Its power was tempered by the materials.")
	assert_true(_panel.get_result().find_child("Tempered", true, false).is_visible_in_tree())
	_panel.close()


func test_a_failure_shows_the_flavour_text_and_untouched() -> void:
	await _use_bench()
	var before := _player.inventory.to_dict()
	_panel.choose("flint")
	_panel.choose("glowmoss")
	_panel.set_intent("a flying machine")
	_fake.replies.append({"text": JSON.stringify({"success": false,
			"flavour_text": "You bang flint on glowmoss until it is a green smear. Nothing flies."})})
	var outcome := await _craft_and_wait()
	assert_false(outcome.success)
	var text := _panel.get_result_text()
	assert_string_contains(text, "You bang flint on glowmoss until it is a green smear.")
	assert_string_contains(text, "Your materials are untouched.")
	assert_false(_panel.get_card().visible, "no card")
	assert_false(_panel.get_result_slot().visible, "no item")
	assert_eq(_player.inventory.to_dict(), before)
	assert_eq(_panel.get_intent(), "a flying machine", "the intent stays, to try again")
	await _shot("failure")
	_panel.close()


func test_a_known_recipe_is_a_make_row_made_with_no_ai_call() -> void:
	await _use_bench()
	_choose_goggles()
	_fake.replies.append(_reply({"insight": 9, "defense": 3}))
	await _craft_and_wait()
	assert_eq(_fake.received.size(), 1)
	_panel.clear()
	assert_eq(_panel.get_known_rows().size(), 0, "nothing chosen: no recipe")
	_panel.choose("brass_cog")
	assert_eq(_panel.get_known_rows().size(), 0, "a cog alone is no recipe")
	_panel.choose("glowmoss")
	var rows := _panel.get_known_rows()
	assert_eq(rows.size(), 1, "the known recipe is offered")
	assert_eq(rows[0].title, "Make Glowmoss goggles")
	assert_eq(rows[0].get_title_label().theme_type_variation, UiTokens.TYPE_LIST_TITLE_UNCOMMON)
	assert_true(rows[0].is_visible_in_tree())
	var known_list := rows[0].get_parent() as Control
	var intent_field := _panel.get_intent_input().get_parent() as Control
	assert_lt(known_list.get_global_rect().position.y, intent_field.get_global_rect().position.y,
			"above the intent and Craft")
	await _shot("known_recipe")

	clear_signal_watcher()
	watch_signals(_panel)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	rows[0].gui_input.emit(click)
	await wait_process_frames(2)
	assert_signal_emit_count(_panel, "craft_finished", 1)
	assert_eq(_player.inventory.count_of("crafted_glowmoss_goggles"), 2, "a second pair")
	assert_eq(_fake.received.size(), 1, "zero further provider calls")
	assert_string_contains(_panel.get_result_text(), "another Glowmoss goggles")
	assert_true(_panel.get_card().visible, "its card")
	assert_eq(_panel.get_known_rows().size(), 0, "no cog left: the row is gone")
	_panel.close()


func test_the_working_dots_pulse_with_motion_on() -> void:
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, false)
	await _use_bench()
	_choose_goggles()
	_fake.replies.append(_reply({"insight": 9, "defense": 3}, 0.3))
	_panel.craft()
	await wait_process_frames(2)
	assert_true(_panel.get_thinking().is_animating(), "the dots pulse")
	await wait_for_signal(_panel.craft_finished, TIMEOUT, "the judgement")
	assert_false(_panel.get_thinking().is_visible_in_tree())
	_panel.close()
