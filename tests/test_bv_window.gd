extends GutTest
## BvWindow (scripts/ui/components/bv_window.gd): the close knob and Esc
## close it once, a modal keeps the focus, the footer's primary action is
## last, and it opens with the standard motion.

const Keys := preload("res://tests/ui_keys.gd")

var _saved_motion: Variant


func before_each() -> void:
	_saved_motion = ProjectSettings.get_setting(UiMotion.REDUCE_MOTION_SETTING, false)
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, true)


func after_each() -> void:
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, _saved_motion)


func _window(modal := false) -> BvWindow:
	var window := BvWindow.create("Inventory", modal)
	var field := Button.new()
	field.name = "Field"
	field.text = "SORT"
	window.body.add_child(field)
	window.set_actions("Equip", "Drop")
	window.hide()
	add_child_autofree(window)
	return window


func test_close_knob_emits_closed_once() -> void:
	var window := _window()
	window.open()
	watch_signals(window)
	window.get_close_button().pressed.emit()
	window.get_close_button().pressed.emit()
	assert_signal_emit_count(window, "closed", 1)
	assert_false(window.visible)


func test_esc_closes_a_modal_once() -> void:
	var window := _window(true)
	window.open()
	await wait_process_frames(1)
	watch_signals(window)
	Keys.press(get_viewport(), KEY_ESCAPE)
	Keys.press(get_viewport(), KEY_ESCAPE)
	assert_signal_emit_count(window, "closed", 1)
	assert_false(window.visible)
	assert_false(window.get_scrim().visible, "the scrim goes with it")


func test_esc_closes_a_window_with_the_focus_inside() -> void:
	var window := _window()
	window.open()
	await wait_process_frames(1)
	watch_signals(window)
	assert_true(window.is_ancestor_of(get_viewport().gui_get_focus_owner()), "open() focuses the body")
	Keys.press(get_viewport(), KEY_ESCAPE)
	assert_signal_emit_count(window, "closed", 1)


func test_modal_traps_focus() -> void:
	var outside := Button.new()
	outside.name = "Outside"
	add_child_autofree(outside)
	var window := _window(true)
	window.open()
	await wait_process_frames(1)
	var focusables := window.get_focusables()
	assert_eq(focusables.size(), 4, "close knob, body button, two footer buttons")
	# Tab from the last control comes round to the first.
	focusables[-1].grab_focus()
	Keys.press(get_viewport(), KEY_TAB)
	assert_eq(get_viewport().gui_get_focus_owner(), focusables[0])
	# Shift+Tab from the first goes to the last.
	Keys.press(get_viewport(), KEY_TAB, true)
	assert_eq(get_viewport().gui_get_focus_owner(), focusables[-1])
	# Focus taken outside comes back.
	outside.grab_focus()
	await wait_process_frames(2)
	assert_true(window.is_ancestor_of(get_viewport().gui_get_focus_owner()), "focus is back inside")


func test_modal_sits_centred_over_a_scrim() -> void:
	var window := _window(true)
	window.open()
	await wait_process_frames(1)
	var scrim := window.get_scrim()
	assert_true(scrim.visible)
	assert_eq(scrim.color, UiTokens.SCRIM)
	assert_eq(scrim.size, get_viewport().get_visible_rect().size, "covers the screen")
	assert_eq(scrim.mouse_filter, Control.MOUSE_FILTER_STOP, "the world takes no clicks")
	var centre := window.get_global_rect().get_center()
	assert_almost_eq(centre.x, get_viewport().get_visible_rect().get_center().x, 1.0)
	assert_eq(window.z_index, UiTokens.LAYER_MODAL)


func test_footer_primary_action_is_last() -> void:
	var window := _window()
	var actions := window.get_actions()
	assert_eq(actions.size(), 2)
	assert_eq(actions[-1].text, "EQUIP")
	assert_eq(actions[-1].theme_type_variation, &"", "the primary action is a brass button")
	assert_eq(actions[0].text, "DROP")
	assert_eq(actions[0].theme_type_variation, UiTokens.TYPE_GHOST_BUTTON)
	watch_signals(window)
	actions[-1].pressed.emit()
	assert_signal_emitted(window, "primary_pressed")
	actions[0].pressed.emit()
	assert_signal_emitted(window, "safe_pressed")


func test_close_knob_is_the_last_thing_in_the_title_bar() -> void:
	var window := _window()
	var row := window.get_title_bar().get_child(0)
	assert_eq(row.get_child(row.get_child_count() - 1), window.get_close_button())
	assert_eq((window.get_node("Column/TitleBar/Row/Title") as Label).theme_type_variation, UiTokens.TYPE_WINDOW_TITLE)


func test_opens_with_a_fade_and_rise_unless_motion_is_reduced() -> void:
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, false)
	var window := _window()
	window.position = Vector2(100, 100)
	window.open()
	assert_eq(window.modulate.a, 0.0)
	assert_eq(window.position, Vector2(100, 108))
	await wait_seconds(UiMotion.WINDOW_OPEN_SEC + 0.1)
	assert_eq(window.modulate.a, 1.0)
	assert_eq(window.position, Vector2(100, 100))
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, true)
	window.close()
	window.open()
	assert_eq(window.modulate.a, 1.0, "instant with reduced motion")


func test_tabs_go_under_the_title_bar() -> void:
	var window := _window()
	var tabs := BvTabs.new()
	tabs.add_tab("Pack")
	tabs.add_tab("Notes")
	window.set_tabs(tabs)
	window.open()
	await wait_process_frames(2)
	assert_almost_eq(tabs.get_global_rect().position.y, window.get_title_bar().get_global_rect().end.y, 1.0)
	assert_lt(tabs.get_global_rect().end.y, window.body.get_global_rect().position.y + 1)


func test_footer_note_sits_left_of_the_actions_and_survives_them() -> void:
	var window := _window()
	var note := window.set_footer_note("17 / 24")
	assert_eq(note.text, "17 / 24")
	assert_eq(note.theme_type_variation, UiTokens.TYPE_BODY_MUTED)
	assert_eq(note.get_index(), 0, "the note comes before the buttons")
	window.set_actions("Make")
	assert_eq(window.get_actions().size(), 1)
	assert_eq(window.get_footer_note(), note, "set_actions keeps the note")
	assert_true(note.visible)
	window.clear_actions()
	assert_eq(window.get_actions().size(), 0)
	assert_true(window.get_node("Column/Footer").visible, "the footer stays for the note")
	window.set_footer_note("")
	assert_false(window.get_node("Column/Footer").visible, "no note, no actions: no footer")
