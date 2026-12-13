extends GutTest
## End-to-end: the inventory and the recipe book as Brass & Vellum windows
## (scenes/ui/inventory_screen.tscn, scenes/ui/recipe_book_screen.tscn;
## docs/DESIGN.md, "Items" and "Crafting") in the village
## (scenes/world/village.tscn), with a FakeAiProvider.
##
## - The inventory is a BvWindow of 24 BvSlots, 6 by 4: stacks show their
##   counts, empty slots are the empty variant, the footer counts the used
##   slots and has the Equip action. A tier-2 item has the uncommon edge,
##   and its tooltip's type line says "Uncommon". The arrow keys move the
##   selection and the tooltip follows the focus. I, Esc and the close knob
##   close it.
## - The recipe book is a BvWindow with a BvList of every recipe (name in
##   its rarity's colour, base type and materials) and a detail pane: the
##   item card and the materials with how many the pack holds. Opened with
##   B it is read only; at the bench Make is disabled, with the reason, when
##   the pack lacks the materials.
## - Only one of the two windows is open at a time.
##
## Run with a display (xvfb-run at 1920×1080, not --headless) to also save
## screenshots to user://screenshots/inventory_*.png: materials gathered in
## the village and a craft at the bench first. Saves go to a test-only
## folder.

const SCENE := preload("res://scenes/world/village.tscn")
const Keys := preload("res://tests/ui_keys.gd")
const TEST_ROOT := "user://test_saves/inventory_recipe_book_village"
const TIMEOUT := 30.0

var _saves: Node
var _clock: Node
var _saved := {}
var _fake: FakeAiProvider
var _village: Village
var _player: Player
var _inventory: InventoryScreen
var _book: RecipeBookScreen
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
	_clock.set_time(8.0)  # Nobody at the forest edge; Fizzwick at the workshop, not the bench.
	_fake = FakeAiProvider.new()
	add_child(_fake)
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_inventory = _village.inventory_screen
	_book = _village.recipe_book_screen
	_panel = _village.crafting_panel
	_panel.provider = _fake
	if not _village.is_navigation_ready():
		await wait_for_signal(_village.navigation_ready, TIMEOUT, "navigation mesh baked")


func after_all() -> void:
	_inventory.close()
	_book.close()
	_panel.close()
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
	_inventory.close()
	_book.close()
	_panel.close()
	_fake.replies.clear()
	_player.inventory.clear()
	_player.inventory.max_slots = _player.inventory_slots
	_player.recipe_book.clear()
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


func _crafted(item_name: String, base_type: String, tier: int, stats: Dictionary) -> Item:
	var item := Item.new()
	item.kind = Item.KIND_ITEM
	item.display_name = item_name
	item.id = CraftingRules.item_id_for(item_name)
	item.base_type = base_type
	item.tier = tier
	item.tint = Color.html("#78e090")
	item.stats = stats
	item.description = "Made at the bench."
	return item


func _fill_book() -> void:
	_player.recipe_book.add({"brass_cog": 1, "glowmoss": 1}, {"brass_cog": 1, "glowmoss": 1},
			_crafted("Glowmoss goggles", "goggles", 2, {"insight": 9.0, "defense": 3.0}), "see in the dark")
	_player.recipe_book.add({"glowcap": 2, "dried_herbs": 1}, {"glowcap": 2, "dried_herbs": 1},
			_crafted("Glowcap tonic", "potion", 1, {"healing": 12.0}), "a tonic that glows")
	_player.recipe_book.add({"ember_shard": 1, "flint": 1}, {"ember_shard": 1},
			_crafted("Ember edge", "blade", 3, {"damage": 14.0, "speed": -2.0}), "a hot knife")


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


func _shot(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var gut_layers := get_tree().root.find_children("GutLayer", "CanvasLayer", true, false)
	for layer: CanvasLayer in gut_layers:
		layer.visible = false
	await wait_process_frames(3)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/inventory_%s.png" % file
	get_viewport().get_texture().get_image().save_png(path)
	for layer: CanvasLayer in gut_layers:
		layer.visible = true
	gut.p("screenshot: %s" % ProjectSettings.globalize_path(path))


func test_the_inventory_is_a_window_of_24_slots_with_counts_and_a_footer_count() -> void:
	_add("owl_feather")
	_add("glowcap", 3)
	_add("flint", 2)
	await _send_action(&"inventory")
	assert_true(_inventory.is_open(), "I opens the inventory")
	assert_false(_player.controls_enabled, "it takes the controls")
	var window := _inventory.get_bv_window()
	assert_true(window is BvWindow and window.is_visible_in_tree(), "a BvWindow")
	assert_eq(window.title, "Inventory")
	await wait_process_frames(2)
	assert_almost_eq(window.get_global_rect().get_center(), window.get_viewport_rect().get_center(), Vector2(2, 2),
			"in the middle of the screen")
	assert_eq(_inventory.get_grid().columns, 6, "6 columns")
	var slots := _inventory.get_slots()
	assert_eq(slots.size(), 24, "6 × 4 slots")
	assert_eq(slots[0].count, 1)
	assert_false(slots[0].get_count_label().visible, "one feather: no count")
	assert_eq(slots[1].get_count_label().text, "3", "the glowcaps' count")
	assert_true(slots[1].get_count_label().is_visible_in_tree())
	assert_eq(slots[2].get_count_label().text, "2")
	for i in range(3, 24):
		assert_true(slots[i].is_empty(), "slot %d is empty" % i)
		assert_eq(slots[i].theme_type_variation, UiTokens.TYPE_SLOT_EMPTY, "slot %d is the empty variant" % i)
	assert_eq(window.get_footer_note().text, "3 / 24")
	assert_true(window.get_footer_note().is_visible_in_tree(), "the count is in the footer")
	assert_eq(window.get_actions(), [_inventory.get_action_button()] as Array[Button], "one item action")
	assert_eq(_inventory.get_action_button().text, "EQUIP")
	assert_true(_inventory.get_action_button().disabled, "a feather cannot be worn")

	# The footer follows the pack.
	_add("bread")
	assert_eq(_inventory.get_slots().size(), 24)
	assert_eq(window.get_footer_note().text, "4 / 24")
	assert_false(_inventory.get_slots()[3].is_empty(), "the bread is in the fourth slot")


func test_a_tier_2_item_has_the_uncommon_edge_and_says_so_in_its_tooltip() -> void:
	_add("flint")
	_add("glowcap", 2)
	_player.inventory.add(_crafted("Glowmoss goggles", "goggles", 2, {"insight": 9.0, "defense": -3.0}))
	assert_true(_inventory.open())
	await wait_process_frames(2)
	var slots := _inventory.get_slots()
	assert_eq(slots[0].theme_type_variation, UiTokens.TYPE_SLOT, "tier 1 keeps the iron edge")
	assert_eq(slots[1].theme_type_variation, UiTokens.TYPE_SLOT_UNCOMMON, "a tier-2 material: the uncommon edge")
	assert_eq(slots[2].theme_type_variation, UiTokens.TYPE_SLOT_UNCOMMON, "a tier-2 item: the uncommon edge")

	_inventory.select(1)
	var tip := _inventory.get_tooltip()
	assert_true(tip.visible, "the tooltip shows at once on focus")
	assert_eq(tip.get_target(), slots[1])
	assert_eq(tip.find_child("Name", true, false).text, "Glowcap")
	assert_eq(tip.find_child("Name", true, false).theme_type_variation, UiTokens.TYPE_ITEM_NAME_UNCOMMON)
	assert_eq(tip.find_child("TypeLine", true, false).text, "Material · Uncommon")
	assert_eq(tip.find_child("Details", true, false).text, "Tier 2 · luminous, alchemical")
	assert_eq(tip.find_child("Details", true, false).theme_type_variation, UiTokens.TYPE_BODY_SM)
	var flavor: String = tip.find_child("FlavorText", true, false).text
	assert_true(flavor.begins_with("“") and flavor.ends_with("”"), "the description in quotes")

	_inventory.select(2)
	assert_eq(tip.get_target(), slots[2])
	assert_eq(tip.find_child("TypeLine", true, false).text, "Goggles · Uncommon")
	var stats: Node = tip.find_child("Stats", true, false)
	assert_eq(stats.get_node("Insight/Value").text, "+9", "a bonus with its sign")
	assert_eq(stats.get_node("Defense/Value").text, "−3", "a penalty with a minus sign")
	assert_eq(tip.find_child("Details", true, false).text, "Tier 2")


func test_arrow_keys_move_the_selected_slot_and_the_tooltip_follows() -> void:
	for id in ["flint", "glowcap", "owl_feather", "brass_cog", "glowmoss", "river_reed", "river_clay", "bread"]:
		_add(id)
	assert_true(_inventory.open())
	await wait_process_frames(3)
	var slots := _inventory.get_slots()
	assert_eq(_inventory.selected, 0, "the first slot is selected on opening")
	assert_true(slots[0].has_focus())
	assert_true(slots[0].selected, "with the brass outline")
	var tip := _inventory.get_tooltip()
	assert_eq(tip.get_target(), slots[0], "the tooltip is the focused slot's")

	Keys.press(get_viewport(), KEY_RIGHT)
	assert_eq(_inventory.selected, 1, "right")
	assert_true(slots[1].has_focus() and slots[1].selected and not slots[0].selected)
	assert_eq(tip.get_target(), slots[1], "the tooltip follows the focus")
	assert_string_contains(tip.get_text(), "Glowcap")
	Keys.press(get_viewport(), KEY_DOWN)
	assert_eq(_inventory.selected, 7, "down a row")
	assert_eq(tip.get_target(), slots[7])
	assert_string_contains(tip.get_text(), "Bread")
	Keys.press(get_viewport(), KEY_LEFT)
	assert_eq(_inventory.selected, 6, "left")
	assert_string_contains(tip.get_text(), "River clay")
	Keys.press(get_viewport(), KEY_DOWN)
	assert_eq(_inventory.selected, 12, "down to an empty slot")
	assert_false(tip.visible, "an empty slot has no tooltip")
	Keys.press(get_viewport(), KEY_UP)
	Keys.press(get_viewport(), KEY_UP)
	assert_eq(_inventory.selected, 0, "back up")
	assert_true(tip.visible)
	assert_eq(tip.get_target(), slots[0])


func test_i_esc_and_the_close_knob_close_the_inventory() -> void:
	_add("glowcap")
	await _send_action(&"inventory")
	assert_true(_inventory.is_open())
	await _send_action(&"inventory")
	assert_false(_inventory.is_open(), "I closes it")
	assert_true(_player.controls_enabled, "and gives the controls back")
	await _send_action(&"inventory")
	await _send_action(&"ui_cancel")
	assert_false(_inventory.is_open(), "Esc closes it")
	assert_false(_inventory.get_tooltip().visible, "and its tooltip")
	assert_true(_player.controls_enabled)
	await _send_action(&"inventory")
	watch_signals(_inventory)
	_inventory.get_bv_window().get_close_button().pressed.emit()
	assert_false(_inventory.is_open(), "the close knob closes it")
	assert_signal_emit_count(_inventory, "closed", 1)
	assert_true(_player.controls_enabled)


func test_the_inventory_opens_with_the_window_motion() -> void:
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, false)
	assert_true(_inventory.open())
	var window := _inventory.get_bv_window()
	assert_lt(window.modulate.a, 1.0, "it fades in")
	await wait_seconds(UiMotion.WINDOW_OPEN_SEC + 0.1)
	assert_eq(window.modulate.a, 1.0)
	_inventory.close()
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, true)
	assert_true(_inventory.open())
	assert_eq(window.modulate.a, 1.0, "at once with reduced motion")


func test_only_one_of_the_windows_is_open_at_a_time() -> void:
	_fill_book()
	await _send_action(&"inventory")
	assert_true(_inventory.is_open())
	await _send_action(&"recipe_book")
	assert_false(_book.is_open(), "B does nothing while the inventory is open")
	await _send_action(&"inventory")
	await _send_action(&"recipe_book")
	assert_true(_book.is_open())
	await _send_action(&"inventory")
	assert_false(_inventory.is_open(), "I does nothing while the book is open")
	await _send_action(&"recipe_book")
	assert_false(_book.is_open())
	assert_true(_player.controls_enabled)


func test_the_recipe_book_lists_every_recipe_and_shows_the_selected_ones_materials() -> void:
	_fill_book()
	_add("brass_cog", 3)
	_add("glowcap", 1)
	await _send_action(&"recipe_book")
	assert_true(_book.is_open(), "B opens the book")
	var window := _book.get_bv_window()
	assert_eq(window.title, "Recipe Book")
	await wait_process_frames(2)
	assert_almost_eq(window.get_global_rect().get_center(), window.get_viewport_rect().get_center(), Vector2(2, 2),
			"in the middle of the screen")
	var rows := _book.get_rows()
	assert_eq(rows.map(func(row: BvListRow) -> String: return row.title),
			["Glowmoss goggles", "Glowcap tonic", "Ember edge"], "every recipe")
	assert_eq(rows[0].meta, "Goggles · 1 × Brass cog, 1 × Glowmoss")
	assert_eq(rows[1].meta, "Potion · 2 × Glowcap, 1 × Dried herbs")
	assert_eq(rows[0].get_title_label().theme_type_variation, UiTokens.TYPE_LIST_TITLE_UNCOMMON, "in its rarity's colour")
	assert_eq(rows[1].get_title_label().theme_type_variation, UiTokens.TYPE_LIST_TITLE_COMMON)
	assert_eq(rows[2].get_title_label().theme_type_variation, UiTokens.TYPE_LIST_TITLE_RARE)
	assert_eq(rows[2].get_title_label().get_theme_color(&"font_color"), UiTokens.RARITY_RARE)
	assert_eq(rows[0].get_slot().get_icon().texture.resource_path, "res://assets/mossbrook_items/icons/goggles.png",
			"a slot with the item's icon")
	assert_eq(rows[0].get_slot().theme_type_variation, UiTokens.TYPE_SLOT_UNCOMMON)

	# The first is selected: its card and its materials, with what the pack holds.
	assert_eq(_book.get_list().selected, 0)
	assert_true(rows[0].has_focus())
	var card := _book.get_card()
	assert_eq(card.find_child("Name", true, false).text, "Glowmoss goggles")
	assert_eq(card.find_child("TypeLine", true, false).text, "Goggles · Uncommon")
	var materials := _book.get_material_rows()
	assert_eq(materials.map(func(row: Node) -> String: return row.get_node("Name").text),
			["1 × Brass cog", "1 × Glowmoss"])
	assert_eq(materials.map(func(row: Node) -> String: return row.get_node("Held").text), ["3 held", "0 held"])
	assert_eq(materials[1].get_node("Held").theme_type_variation, UiTokens.TYPE_STAT_DOWN, "too few")
	assert_eq(materials[0].get_node("Held").theme_type_variation, UiTokens.TYPE_BODY_MUTED, "enough")

	# Down selects the next recipe.
	Keys.press(get_viewport(), KEY_DOWN)
	assert_eq(_book.get_list().selected, 1)
	assert_eq(card.find_child("Name", true, false).text, "Glowcap tonic")
	assert_eq(card.find_child("TypeLine", true, false).text, "Potion · Common")
	assert_eq(_book.get_material_rows().map(func(row: Node) -> String: return row.get_node("Held").text),
			["1 held", "0 held"])
	assert_true(_book.select_recipe("crafted_ember_edge"))
	assert_string_contains(card.get_text(), "Damage +14\nSpeed −2\nTier 3")

	# Read only: no Make, no footer, no buttons but the rows and the knob.
	assert_null(_book.get_make_button(), "nothing to make away from the bench")
	assert_eq(window.get_actions().size(), 0)
	var buttons := window.find_children("*", "BaseButton", true, false).filter(func(b: Node) -> bool:
		return b.is_visible_in_tree() and not b is BvListRow and not b is BvSlot)
	assert_eq(buttons, [window.get_close_button()], "only the close knob")

	# A held count follows the pack.
	_add("ember_shard")
	assert_eq(_book.get_material_rows()[0].get_node("Held").text, "1 held")
	await _send_action(&"ui_cancel")
	assert_false(_book.is_open(), "Esc closes it")
	assert_true(_player.controls_enabled)


func test_an_empty_recipe_book_says_so() -> void:
	assert_true(_book.open())
	assert_true(_book.get_bv_window().find_child("EmptyLabel", true, false).visible)
	assert_eq(_book.get_rows().size(), 0)
	_book.get_bv_window().get_close_button().pressed.emit()
	assert_false(_book.is_open(), "the close knob closes it")
	assert_true(_player.controls_enabled)


func test_at_the_bench_make_says_what_is_missing() -> void:
	_fill_book()
	_add("brass_cog", 1)
	await _use_bench()
	assert_true(_panel.open_recipe_book())
	assert_true(_book.select_recipe("crafted_glowmoss_goggles"))
	var make := _book.get_make_button()
	assert_not_null(make)
	assert_eq(_book.get_bv_window().get_actions(), [make], "Make is the footer's one action")
	assert_true(make.disabled, "no glowmoss")
	assert_eq(_book.get_bv_window().get_footer_note().text, "You do not have 1 × Glowmoss.", "the reason, beside it")
	_add("glowmoss", 1)
	assert_false(_book.get_make_button().disabled, "the pack holds them now")
	assert_eq(_book.get_bv_window().get_footer_note().text, "")
	_book.close()
	_panel.close()


## The screenshots for the PR: materials gathered in the village and a craft
## at the bench, then the inventory with a tooltip open and the recipe book
## with a recipe selected. Saved only with a display.
func test_gather_craft_and_look_at_the_inventory_and_the_recipe_book() -> void:
	for node_name in ["GlowcapStones1", "GlowcapStones2", "OwlFeatherCampfire"]:
		var pickup: MaterialPickup = _village.get_node("Mossbrook/Pickups/" + node_name)
		var offset := Vector3(0.0, 0.0, 1.0)
		_player.global_position = pickup.global_position + offset + Vector3.UP * 0.5
		_player.velocity = Vector3.ZERO
		_player.look_toward(-offset)
		await wait_physics_frames(4)
		assert_eq(_player.current_interactable, pickup, "%s is offered" % node_name)
		await _send_action(&"interact")
	assert_gt(_player.inventory.count_of("glowcap"), 1, "glowcaps gathered")
	assert_eq(_player.inventory.count_of("owl_feather"), 1, "a feather gathered")
	_add("brass_cog", 2)
	_add("glowmoss", 3)
	_add("flint", 1)

	await _use_bench()
	_fake.replies.append({"text": JSON.stringify({"success": true,
			"flavour_text": "You fit the cog behind a lens and pack glowmoss round it; the lens glows a soft green.",
			"item": {"base_type": "goggles", "name": "Glowmoss goggles",
				"description": "Brass goggles with glowmoss behind the lenses: the dark turns a dim, kind green.",
				"tint": "#78e090", "tier": 2, "stats": {"insight": 9, "defense": 3},
				"consumed": [{"material_id": "brass_cog", "count": 1}, {"material_id": "glowmoss", "count": 1}]}})})
	_panel.clear_chosen()
	_panel.set_chosen("brass_cog", 1)
	_panel.set_chosen("glowmoss", 1)
	_panel.set_intent("goggles to see in the dark")
	watch_signals(_panel)
	_panel.get_craft_button().pressed.emit()
	if get_signal_emit_count(_panel, "craft_finished") == 0:
		await wait_for_signal(_panel.craft_finished, TIMEOUT, "the craft")
	assert_eq(_player.inventory.count_of("crafted_glowmoss_goggles"), 1, "the goggles are made")
	_panel.close()

	await _send_action(&"inventory")
	assert_true(_inventory.is_open())
	var index := _player.inventory.stacks().find_custom(func(s: Dictionary) -> bool:
		return s.item.id == "crafted_glowmoss_goggles")
	_inventory.select(index)
	await wait_process_frames(3)
	assert_true(_inventory.get_tooltip().visible)
	assert_string_contains(_inventory.get_tooltip().get_text(), "Goggles · Uncommon")
	await _shot("tooltip")
	await _send_action(&"inventory")

	await _send_action(&"recipe_book")
	assert_true(_book.is_open())
	assert_eq(_book.get_rows().size(), 1)
	await wait_process_frames(3)
	await _shot("recipe_book")
	await _send_action(&"recipe_book")
	assert_false(_book.is_open())
