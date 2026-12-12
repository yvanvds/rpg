extends GutTest
## BvList and BvMenu (scripts/ui/components/): keyboard selection,
## activation, and selection shown by more than colour.

const Keys := preload("res://tests/ui_keys.gd")


func _list() -> BvList:
	var list := BvList.new()
	list.size = Vector2(400, 300)
	add_child_autofree(list)
	for title in ["The missing escapement", "Ash on the mill wheel", "A letter for the smith"]:
		list.add_row(title, "Errand · Mossbrook", "0/2")
	return list


func test_up_and_down_move_the_selection() -> void:
	var list := _list()
	await wait_process_frames(1)
	list.select(0, true)
	watch_signals(list)
	Keys.press(get_viewport(), KEY_DOWN)
	assert_eq(list.selected, 1)
	assert_true(list.get_rows()[1].has_focus(), "focus follows")
	Keys.press(get_viewport(), KEY_DOWN)
	Keys.press(get_viewport(), KEY_DOWN)
	assert_eq(list.selected, 2, "stops at the last row")
	Keys.press(get_viewport(), KEY_UP)
	assert_eq(list.selected, 1)
	assert_signal_emitted_with_parameters(list, "selection_changed", [1])


func test_enter_activates_the_selected_row() -> void:
	var list := _list()
	await wait_process_frames(1)
	list.select(2, true)
	watch_signals(list)
	Keys.press(get_viewport(), KEY_ENTER)
	assert_signal_emitted_with_parameters(list, "activated", [2])


func test_selection_is_not_colour_alone() -> void:
	var list := _list()
	list.select(1)
	await wait_process_frames(2)
	var rows := list.get_rows()
	for i in rows.size():
		var diamond := rows[i].get_diamond()
		assert_eq(diamond.is_visible_in_tree(), i == 1, "row %d diamond" % i)
	var diamond := rows[1].get_diamond()
	assert_gt(diamond.size.x, 0.0)
	assert_true(Rect2(Vector2.ZERO, rows[1].size).encloses(diamond.get_rect()), "the diamond sits in the row")
	assert_eq((diamond.get_theme_stylebox(&"panel") as BvStyleBox).diamond_color, UiTokens.BRASS_300)
	assert_eq(rows[1].theme_type_variation, UiTokens.TYPE_LIST_ITEM_SELECTED, "and the warm wash")
	assert_eq((rows[1].get_node("Content/Main/Title") as Label).theme_type_variation, UiTokens.TYPE_LIST_TITLE_SELECTED)


func test_rows_are_48_px_with_an_optional_slot() -> void:
	var list := _list()
	var row := list.add_row("Healing salve", "Potion", "12 coin", preload("res://assets/mossbrook_items/icons/potion.png"), ItemRarity.UNCOMMON)
	await wait_process_frames(2)
	assert_gte(list.get_rows()[0].size.y, float(BvListRow.MIN_HEIGHT))
	var slot := row.get_slot()
	assert_not_null(slot)
	assert_eq(slot.size, Vector2(40, 40))
	assert_eq(slot.focus_mode, Control.FOCUS_NONE, "the row takes the focus, not its slot")
	assert_lt(slot.get_global_rect().position.x, row.get_node("Content/Main").get_global_rect().position.x, "the slot leads")
	assert_eq(list.get_rows()[0].focus_mode, Control.FOCUS_ALL)


func test_menu_items_light_up_with_diamonds_and_activate() -> void:
	var menu := BvMenu.new()
	add_child_autofree(menu)
	var go := menu.add_item("Continue", &"continue")
	menu.add_item("Settings", &"settings", true)
	menu.add_item("Quit", &"quit")
	watch_signals(menu)
	go.pressed.emit()
	assert_signal_emitted_with_parameters(menu, "item_activated", [&"continue"])
	var focus := go.get_theme_stylebox(&"focus") as BvStyleBox
	assert_true(focus.diamond_mirror, "a diamond on each side")
	assert_eq(focus.ring_color, UiTokens.AETHER_400, "and the focus ring")
	assert_eq((go.get_theme_stylebox(&"normal") as BvStyleBox).diamond_size, 0, "no diamonds at rest")
	assert_eq(go.get_theme_color(&"font_focus_color"), UiTokens.ACCENT_TEXT)
	menu.focus_first()
	assert_true(go.has_focus())
	assert_eq(menu.alignment, BoxContainer.ALIGNMENT_CENTER)
