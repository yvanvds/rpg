extends GutTest
## BvTabs (scripts/ui/components/bv_tabs.gd): arrow keys and Home/End
## switch the visible panel.

const Keys := preload("res://tests/ui_keys.gd")

var _panels: Array[Control] = []


func _tabs() -> BvTabs:
	var box := VBoxContainer.new()
	add_child_autofree(box)
	var tabs := BvTabs.new()
	box.add_child(tabs)
	_panels.clear()
	for title in ["Quests", "Lore", "Bestiary"]:
		var panel := Label.new()
		panel.text = title
		box.add_child(panel)
		_panels.append(panel)
		tabs.add_tab(title, panel)
	return tabs


func _visible_panels() -> Array:
	var shown := []
	for i in _panels.size():
		if _panels[i].visible:
			shown.append(i)
	return shown


func test_first_tab_starts_selected() -> void:
	var tabs := _tabs()
	assert_eq(tabs.current, 0)
	assert_eq(_visible_panels(), [0])
	assert_eq(tabs.get_tabs()[0].theme_type_variation, UiTokens.TYPE_TAB_SELECTED)
	assert_eq(tabs.get_tabs()[1].theme_type_variation, UiTokens.TYPE_TAB)


func test_arrow_keys_and_home_end_switch_the_visible_panel() -> void:
	var tabs := _tabs()
	await wait_process_frames(1)
	tabs.get_tabs()[0].grab_focus()
	watch_signals(tabs)
	Keys.press(get_viewport(), KEY_RIGHT)
	assert_eq(tabs.current, 1)
	assert_eq(_visible_panels(), [1])
	assert_true(tabs.get_tabs()[1].has_focus())
	Keys.press(get_viewport(), KEY_END)
	assert_eq(_visible_panels(), [2])
	Keys.press(get_viewport(), KEY_RIGHT)
	assert_eq(_visible_panels(), [0], "wraps round from the last")
	Keys.press(get_viewport(), KEY_LEFT)
	assert_eq(_visible_panels(), [2], "and from the first")
	Keys.press(get_viewport(), KEY_HOME)
	assert_eq(_visible_panels(), [0])
	assert_signal_emitted_with_parameters(tabs, "tab_changed", [0])


func test_selected_tab_has_a_brass_top_edge_and_joins_the_body() -> void:
	var tabs := _tabs()
	var selected := tabs.get_tabs()[0].get_theme_stylebox(&"normal") as BvStyleBox
	assert_eq(selected.bevel_top_color, UiTokens.BRASS_300)
	assert_eq(selected.bevel_top_width, 2)
	assert_eq(selected.edge_bottom_color, UiTokens.SURFACE_100, "open at the bottom")
	assert_false(selected.round_bottom)
	var other := tabs.get_tabs()[1].get_theme_stylebox(&"normal") as BvStyleBox
	assert_eq(other.edge_bottom_color, UiTokens.BRASS_700)


func test_titles_are_capitals_with_an_optional_count() -> void:
	var tabs := _tabs()
	assert_eq(tabs.get_tabs()[0].text, "QUESTS")
	tabs.set_count(0, 3)
	assert_eq(tabs.get_tabs()[0].text, "QUESTS 3")
	tabs.get_tabs()[1].pressed.emit()
	assert_eq(tabs.current, 1, "a click selects")
	assert_eq(tabs.tab_count(), 3)
