class_name BvField
extends VBoxContainer
## A form control with its label above it and an optional hint below it
## (design_system/components/Field): a text input of one line or of more, a select (OptionButton), a range slider
## with its value beside it, or a lever toggle, which holds its label
## itself. The controls take their look from the theme.
##
## [method create_text], [method create_area], [method create_select], [method create_range] and [method create_toggle]
## make one. [member value] is what it holds, and [signal changed] tells
## when the player changes it; setting [member value] is silent.

## The player changed the field to [param value].
signal changed(value: Variant)

## The width a range's value takes ("100%").
const VALUE_WIDTH := UiTokens.SPACE_7

## The LineEdit, TextEdit, OptionButton, HSlider or CheckButton.
var control: Control
## What the field holds: a text, a select's value (as in its choices), a range's
## number, or whether a toggle is on.
var value: Variant:
	get = get_value,
	set = set_value
## Whether the field can be changed.
var disabled := false:
	set = set_disabled

var _label := Label.new()
var _hint := Label.new()
var _value_label: Label
var _format := Callable()
## A select's values, by item.
var _values: Array = []


func _init() -> void:
	theme_type_variation = UiTokens.TYPE_FIELD
	_label.name = "Label"
	_label.theme_type_variation = UiTokens.TYPE_UI_LABEL
	_label.uppercase = true
	_label.visible = false
	add_child(_label)
	_hint.name = "Hint"
	_hint.theme_type_variation = UiTokens.TYPE_CAPTION
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.visible = false
	add_child(_hint)


## A text input labelled [param label], with [param example] in it while it is empty.
static func create_text(label: String, example := "", hint := "") -> BvField:
	var field := BvField.new()
	var input := LineEdit.new()
	input.placeholder_text = example
	field._build(input, label, hint)
	input.text_changed.connect(func(text: String) -> void: field.changed.emit(text))
	return field


## A text input of several lines, [param height] pixels high, labelled [param label], with [param example] in it while it is empty. Tab goes on to the next control.
static func create_area(label: String, example := "", height := 96.0, hint := "") -> BvField:
	var field := BvField.new()
	var input := TextEdit.new()
	input.placeholder_text = example
	input.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	input.tab_input_mode = false
	input.custom_minimum_size.y = height
	field._build(input, label, hint)
	input.text_changed.connect(func() -> void: field.changed.emit(input.text))
	return field


## A select labelled [param label] of [param choices], [value, text] pairs.
static func create_select(label: String, choices: Array, hint := "") -> BvField:
	var field := BvField.new()
	var select := OptionButton.new()
	select.fit_to_longest_item = false
	field._build(select, label, hint)
	field.set_choices(choices)
	select.item_selected.connect(func(index: int) -> void: field.changed.emit(field._values[index]))
	return field


## A slider labelled [param label] from [param from] to [param to].
## [param format] turns its number into the text beside it.
static func create_range(label: String, from: float, to: float, step: float, format: Callable, hint := "") -> BvField:
	var field := BvField.new()
	var slider := HSlider.new()
	slider.min_value = from
	slider.max_value = to
	slider.step = step
	# The wheel scrolls the page the field is on.
	slider.scrollable = false
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	field._format = format
	field._build(slider, label, hint)
	slider.value_changed.connect(func(number: float) -> void:
		field._show_number()
		field.changed.emit(number))
	field._show_number()
	return field


## A lever toggle labelled [param label].
static func create_toggle(label: String, hint := "") -> BvField:
	var field := BvField.new()
	var toggle := CheckButton.new()
	toggle.text = label
	field._build(toggle, "", hint)
	toggle.accessibility_name = label
	toggle.toggled.connect(func(on: bool) -> void: field.changed.emit(on))
	return field


## Replaces a select's choices, keeping its value when it is still one.
func set_choices(choices: Array) -> void:
	var select := control as OptionButton
	var before: Variant = get_value() if not _values.is_empty() else null
	select.clear()
	_values.clear()
	for choice: Array in choices:
		_values.append(choice[0])
		select.add_item(choice[1])
	set_value(before if before in _values else null)


## A select's values, in order.
func get_choice_values() -> Array:
	return _values.duplicate()


func get_value() -> Variant:
	if control is LineEdit or control is TextEdit:
		return control.text
	if control is OptionButton:
		return _values[control.selected] if control.selected >= 0 else null
	if control is Range:
		return control.value
	return control.button_pressed


## Shows [param new_value] without emitting [signal changed]. A select shows
## nothing chosen for a value it doesn't have.
func set_value(new_value: Variant) -> void:
	if control is LineEdit or control is TextEdit:
		control.text = new_value
	elif control is OptionButton:
		control.select(_values.find(new_value))
	elif control is Range:
		control.set_value_no_signal(new_value)
		_show_number()
	else:
		control.set_pressed_no_signal(new_value)


func set_disabled(value_: bool) -> void:
	disabled = value_
	if control is Range or control is LineEdit or control is TextEdit:
		control.editable = not value_
	else:
		control.disabled = value_
	control.focus_mode = Control.FOCUS_NONE if value_ else Control.FOCUS_ALL


## The text beside a range's slider, "" for the others.
func get_value_text() -> String:
	return _value_label.text if _value_label != null else ""


func get_hint_label() -> Label:
	return _hint


func _build(the_control: Control, label: String, hint: String) -> void:
	control = the_control
	control.name = "Control"
	_label.text = label
	_label.visible = label != ""
	control.accessibility_name = label
	if control is Range:
		var row := HBoxContainer.new()
		row.name = "Row"
		row.add_child(control)
		_value_label = Label.new()
		_value_label.name = "Value"
		_value_label.custom_minimum_size.x = VALUE_WIDTH
		_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(_value_label)
		add_child(row)
	else:
		add_child(control)
	_hint.text = hint
	_hint.visible = hint != ""
	move_child(_hint, -1)


func _show_number() -> void:
	_value_label.text = str(_format.call(control.value))
