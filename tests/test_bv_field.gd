extends GutTest
## BvField (scripts/ui/components/bv_field.gd): the text input, the select, the range and the
## toggle show their label, value and hint, tell when the player changes
## them and stay silent when a script does.

const Keys := preload("res://tests/ui_keys.gd")
const CHOICES := [["off", "Off"], ["low", "Low"], ["high", "High"]]


func _add(field: BvField) -> BvField:
	add_child_autofree(field)
	watch_signals(field)
	return field


func test_a_text_shows_its_example_and_tells_each_letter() -> void:
	var field := _add(BvField.create_text("Search", "Name or kind"))
	var input: LineEdit = field.control
	assert_eq([input.placeholder_text, field.value], ["Name or kind", ""])
	field.value = "elm"
	assert_eq(input.text, "elm")
	assert_signal_not_emitted(field, "changed", "a script's change is silent")
	input.grab_focus()
	input.edit()
	input.caret_column = 3
	Keys.press(get_viewport(), KEY_BACKSPACE)
	assert_eq(field.value, "el")
	assert_signal_emitted_with_parameters(field, "changed", ["el"])
	field.disabled = true
	assert_false(input.editable)


func test_an_area_holds_several_lines_and_tells_each_letter() -> void:
	var field := _add(BvField.create_area("Note", "What is wrong", 96.0))
	watch_signals(field)
	var input := field.control as TextEdit
	assert_eq(input.placeholder_text, "What is wrong")
	field.value = "one"
	assert_signal_not_emitted(field, "changed")
	input.grab_focus()
	input.set_caret_column(3)
	input.insert_text_at_caret("\ntwo")
	await wait_process_frames(1)
	assert_eq(field.value, "one\ntwo")
	assert_signal_emitted_with_parameters(field, "changed", ["one\ntwo"])
	field.disabled = true
	assert_false(input.editable)


func test_a_select_shows_its_value_and_tells_a_choice() -> void:
	var field := _add(BvField.create_select("Shadow quality", CHOICES, "How sharp."))
	var label: Label = field.get_node("Label")
	assert_eq(label.text, "Shadow quality")
	assert_eq(label.theme_type_variation, UiTokens.TYPE_UI_LABEL)
	assert_lt(label.get_index(), field.control.get_index(), "the label is above the control")
	assert_eq(field.get_hint_label().text, "How sharp.")
	assert_gt(field.get_hint_label().get_index(), field.control.get_index(), "the hint is below it")
	field.value = "low"
	var select: OptionButton = field.control
	assert_eq(select.text, "Low")
	assert_signal_not_emitted(field, "changed", "a script's change is silent")
	select.select(2)
	select.item_selected.emit(2)
	assert_eq(field.value, "high")
	assert_signal_emitted_with_parameters(field, "changed", ["high"])


func test_a_select_keeps_its_value_when_its_choices_change() -> void:
	var field := _add(BvField.create_select("Preset", CHOICES))
	field.value = "high"
	field.set_choices([["high", "High"], ["ultra", "Ultra"]])
	assert_eq(field.value, "high")
	field.set_choices([["low", "Low"]])
	assert_null(field.value, "gone")
	assert_false(field.get_hint_label().visible, "no hint, no room for one")


func test_a_range_shows_its_number_and_tells_a_step() -> void:
	var field := _add(BvField.create_range("Render scale", 0.5, 1.0, 0.05,
			func(value: float) -> String: return "%d%%" % roundi(value * 100.0)))
	field.value = 0.75
	assert_eq(field.get_value_text(), "75%")
	assert_signal_not_emitted(field, "changed")
	field.control.grab_focus()
	Keys.press(get_viewport(), KEY_RIGHT)
	assert_almost_eq(field.value as float, 0.8, 0.0001)
	assert_eq(field.get_value_text(), "80%")
	assert_signal_emit_count(field, "changed", 1)


func test_a_toggle_holds_its_label_and_tells_a_press() -> void:
	var field := _add(BvField.create_toggle("Glow", "Bright things bleed."))
	assert_eq((field.control as CheckButton).text, "Glow")
	assert_false(field.get_node("Label").visible)
	field.value = true
	assert_signal_not_emitted(field, "changed")
	field.control.grab_focus()
	Keys.press(get_viewport(), KEY_SPACE)
	assert_eq(field.value, false)
	assert_signal_emitted_with_parameters(field, "changed", [false])


func test_a_disabled_field_takes_no_focus() -> void:
	for field: BvField in [_add(BvField.create_text("T")), _add(BvField.create_select("A", CHOICES)), _add(BvField.create_toggle("B")),
			_add(BvField.create_range("C", 0.0, 1.0, 0.1, str))]:
		field.disabled = true
		assert_eq(field.control.focus_mode, Control.FOCUS_NONE)
		field.disabled = false
		assert_eq(field.control.focus_mode, Control.FOCUS_ALL)


func test_the_controls_have_their_materials_from_the_theme() -> void:
	var field := _add(BvField.create_select("A", CHOICES))
	field.value = "low"
	var select := field.control
	assert_eq((select.get_theme_stylebox(&"normal") as BvStyleBox).fill_top, UiTokens.SURFACE_WELL, "a well")
	assert_eq(select.get_theme_color(&"font_color"), UiTokens.INK)
	assert_almost_eq(select.get_combined_minimum_size().y, float(UiThemeBuilder.SELECT_MIN_HEIGHT), 1.0)
	var toggle := _add(BvField.create_toggle("B")).control
	for icon: StringName in [&"checked", &"unchecked", &"checked_disabled", &"unchecked_disabled"]:
		assert_eq(Vector2i(toggle.get_theme_icon(icon).get_size()), UiThemeBuilder.TOGGLE_TRACK, icon)
	for control: Control in [select, toggle]:
		assert_eq((control.get_theme_stylebox(&"focus") as StyleBoxFlat).border_color, UiTokens.AETHER_400, "a focus ring")
