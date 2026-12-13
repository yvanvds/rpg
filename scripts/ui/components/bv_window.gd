class_name BvWindow
extends PanelContainer
## The framed window every non-HUD screen uses
## (design_system/components/Window): a brass frame round a dark wood body,
## an iron title bar with the title (title case, at most 3 words) and a
## close knob, optional tabs under the title bar, the body (space-5
## padding; put content in [member body]) and an optional footer with one
## primary action on the right and the safe action left of it, and an
## optional note on the left ("17 / 24").
##
## [method open] fades it in with an 8 px rise (instant with reduced
## motion). The close knob and Esc close it with no side effects and emit
## [signal closed] once. A [member modal] window sits centred over a scrim
## that dims the world, and keeps the focus inside it.

## The window closed (close knob, Esc or [method close]).
signal closed
## The footer's primary action was pressed.
signal primary_pressed
## The footer's safe action was pressed.
signal safe_pressed

## .bv-window min-width.
const MIN_WIDTH := 280
const TITLE_MAX_WORDS := 3
## The close knob's size (.bv-iconbtn).
const KNOB_SIZE := 30

## The title, title case, at most 3 words.
@export var title := "":
	set(value):
		title = value
		_title.text = value
		if value.split(" ", false).size() > TITLE_MAX_WORDS:
			push_warning("BvWindow: title \"%s\" is more than %d words" % [value, TITLE_MAX_WORDS])
## Centred over a scrim, focus kept inside, above other windows.
@export var modal := false:
	set(value):
		modal = value
		z_index = UiTokens.LAYER_MODAL if value else UiTokens.LAYER_WINDOW
		_scrim.visible = value and visible

## Where the window's content goes.
var body := MarginContainer.new()

var _column := VBoxContainer.new()
var _title_bar := PanelContainer.new()
var _title := Label.new()
var _close := Button.new()
var _tabs_slot := VBoxContainer.new()
var _footer := PanelContainer.new()
var _footer_row := HBoxContainer.new()
var _footer_note := Label.new()
var _scrim := ColorRect.new()


func _init() -> void:
	theme_type_variation = UiTokens.TYPE_WINDOW_FRAME
	custom_minimum_size.x = MIN_WIDTH
	z_index = UiTokens.LAYER_WINDOW
	_column.name = "Column"
	_column.theme_type_variation = UiTokens.TYPE_FLUSH_COLUMN
	add_child(_column)

	_title_bar.name = "TitleBar"
	_title_bar.theme_type_variation = UiTokens.TYPE_WINDOW_TITLE_BAR
	_column.add_child(_title_bar)
	var bar_row := HBoxContainer.new()
	bar_row.name = "Row"
	_title_bar.add_child(bar_row)
	_title.name = "Title"
	_title.theme_type_variation = UiTokens.TYPE_WINDOW_TITLE
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bar_row.add_child(_title)
	_close.name = "Close"
	_close.theme_type_variation = UiTokens.TYPE_CLOSE_KNOB
	_close.icon = UiGlyphs.texture("close")
	_close.expand_icon = true
	_close.custom_minimum_size = Vector2(KNOB_SIZE, KNOB_SIZE)
	_close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_close.tooltip_text = "Close"
	_close.accessibility_name = "Close"
	_close.pressed.connect(close)
	bar_row.add_child(_close)

	_tabs_slot.name = "TabsSlot"
	_tabs_slot.theme_type_variation = UiTokens.TYPE_FLUSH_COLUMN
	_tabs_slot.visible = false
	_column.add_child(_tabs_slot)

	body.name = "Body"
	body.theme_type_variation = UiTokens.TYPE_WINDOW_BODY
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_column.add_child(body)

	_footer.name = "Footer"
	_footer.theme_type_variation = UiTokens.TYPE_WINDOW_FOOTER
	_footer.visible = false
	_column.add_child(_footer)
	_footer_row.name = "Actions"
	_footer_row.alignment = BoxContainer.ALIGNMENT_END
	_footer.add_child(_footer_row)
	_footer_note.name = "Note"
	_footer_note.theme_type_variation = UiTokens.TYPE_BODY_MUTED
	_footer_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_footer_note.visible = false
	_footer_row.add_child(_footer_note)

	_scrim.name = "Scrim"
	_scrim.color = UiTokens.SCRIM
	_scrim.top_level = true
	_scrim.show_behind_parent = true
	_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_scrim.visible = false
	add_child(_scrim)


func _enter_tree() -> void:
	get_viewport().gui_focus_changed.connect(_on_focus_changed)


func _exit_tree() -> void:
	get_viewport().gui_focus_changed.disconnect(_on_focus_changed)


## A window titled [param window_title].
static func create(window_title: String, is_modal := false) -> BvWindow:
	var window := BvWindow.new()
	window.title = window_title
	window.modal = is_modal
	return window


## Puts [param tabs] under the title bar. Their panels usually live in
## [member body].
func set_tabs(tabs: BvTabs) -> void:
	for child in _tabs_slot.get_children():
		_tabs_slot.remove_child(child)
	_tabs_slot.add_child(tabs)
	_tabs_slot.visible = true


## Sets the footer: the safe action (an iron or ghost button) then the
## primary action (brass), last, on the right. Returns [safe, primary], or
## [primary] without a safe action. Write sentence case; buttons show
## capitals.
func set_actions(primary_text: String, safe_text := "", safe_type: StringName = UiTokens.TYPE_GHOST_BUTTON) -> Array[Button]:
	_remove_actions()
	var buttons: Array[Button] = []
	if safe_text != "":
		var safe := Button.new()
		safe.name = "Safe"
		safe.theme_type_variation = safe_type
		safe.text = safe_text.to_upper()
		safe.pressed.connect(safe_pressed.emit)
		_footer_row.add_child(safe)
		buttons.append(safe)
	var primary := Button.new()
	primary.name = "Primary"
	primary.text = primary_text.to_upper()
	primary.pressed.connect(primary_pressed.emit)
	_footer_row.add_child(primary)
	buttons.append(primary)
	_footer.visible = true
	return buttons


## Removes the footer's buttons; the footer hides unless it has a note.
func clear_actions() -> void:
	_remove_actions()
	_footer.visible = _footer_note.visible


## Puts [param text] on the left of the footer (a slot count, a status);
## an empty text removes it. Returns the note's label.
func set_footer_note(text: String) -> Label:
	_footer_note.text = text
	_footer_note.visible = text != ""
	_footer.visible = _footer_note.visible or not get_actions().is_empty()
	return _footer_note


func get_footer_note() -> Label:
	return _footer_note


func _remove_actions() -> void:
	for child in _footer_row.get_children():
		if child != _footer_note:
			_footer_row.remove_child(child)
			child.queue_free()


## The footer's buttons, left to right.
func get_actions() -> Array[Button]:
	var result: Array[Button] = []
	for child in _footer_row.get_children():
		if child is Button and not child.is_queued_for_deletion():
			result.append(child)
	return result


func get_close_button() -> Button:
	return _close


func get_title_bar() -> Control:
	return _title_bar


func get_scrim() -> ColorRect:
	return _scrim


## Shows the window: a modal one centred over its scrim. The focus moves to
## the first control in the body (else the footer, else the close knob).
func open() -> void:
	if modal and is_inside_tree():
		var screen := get_viewport_rect()
		size = get_combined_minimum_size()
		position = ((screen.size - size) * 0.5).floor()
		_scrim.position = screen.position
		_scrim.size = screen.size
	_scrim.visible = modal
	UiMotion.open_window(self)
	var first := _first_focus()
	if first and is_inside_tree():
		first.grab_focus()


## Hides the window and emits [signal closed]; does nothing when it is
## already closed.
func close() -> void:
	if not visible:
		return
	hide()
	_scrim.visible = false
	closed.emit()


func is_open() -> bool:
	return visible


## The controls that take keyboard focus, in tab order.
func get_focusables() -> Array[Control]:
	var result: Array[Control] = []
	_collect_focusables(self, result)
	return result


func _collect_focusables(node: Node, result: Array[Control]) -> void:
	for child in node.get_children():
		if child == _scrim or not child is Control:
			continue
		var control := child as Control
		if not control.is_visible_in_tree() and control.is_inside_tree():
			continue
		if control.focus_mode == Control.FOCUS_ALL and not (control is BaseButton and control.disabled):
			result.append(control)
		_collect_focusables(control, result)


func _first_focus() -> Control:
	var all := get_focusables()
	for control in all:
		if body.is_ancestor_of(control) or _tabs_slot.is_ancestor_of(control):
			return control
	for control in all:
		if _footer.is_ancestor_of(control):
			return control
	return _close


func _input(event: InputEvent) -> void:
	if not modal or not is_visible_in_tree():
		return
	if event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
		return
	# Tab and Shift+Tab go round inside the window.
	# Shift+Tab also matches ui_focus_next unless the match is exact.
	var backward := event.is_action_pressed(&"ui_focus_prev", false, true)
	var forward := not backward and event.is_action_pressed(&"ui_focus_next", false, true)
	if not forward and not backward:
		return
	var all := get_focusables()
	if all.is_empty():
		return
	var at := all.find(get_viewport().gui_get_focus_owner())
	var next := 0
	if at < 0:
		next = 0 if forward else all.size() - 1
	else:
		next = (at + (1 if forward else -1) + all.size()) % all.size()
	all[next].grab_focus()
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if modal or not is_visible_in_tree() or not event.is_action_pressed(&"ui_cancel"):
		return
	var owner_control := get_viewport().gui_get_focus_owner()
	if owner_control and is_ancestor_of(owner_control):
		close()
		get_viewport().set_input_as_handled()


## A modal window takes the focus back when it leaves.
func _on_focus_changed(control: Control) -> void:
	if not modal or not is_visible_in_tree() or control == null or is_ancestor_of(control):
		return
	var first := _first_focus()
	if first:
		first.grab_focus.call_deferred()
