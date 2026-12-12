class_name BvList
extends VBoxContainer
## Selectable rows (design_system/components/List): quests, save files,
## shop stock. Up and down (keys or d-pad) move the selection, Enter (or
## the accept button) or a double click activates the selected row; the
## screen opens its detail beside the list. Selection is the brass diamond
## plus a warm wash, never a coloured border.

## The selection moved to row [param index].
signal selection_changed(index: int)
## Row [param index] was activated (Enter, accept, double click).
signal activated(index: int)

## The selected row's index, or -1.
var selected := -1


func _init() -> void:
	theme_type_variation = UiTokens.TYPE_LIST_COLUMN


## Adds a row and returns it. With a [param slot_icon], the row starts with
## a 40 px slot.
func add_row(title: String, meta := "", aside := "", slot_icon: Texture2D = null, slot_rarity: StringName = ItemRarity.COMMON) -> BvListRow:
	var row := BvListRow.new()
	row.name = "Row%d" % get_child_count()
	row.title = title
	row.meta = meta
	row.aside = aside
	if slot_icon:
		row.set_slot(slot_icon, slot_rarity)
	row.gui_input.connect(_on_row_input.bind(row))
	row.focus_entered.connect(_on_row_focused.bind(row))
	add_child(row)
	return row


## Removes every row.
func clear() -> void:
	for row in get_rows():
		remove_child(row)
		row.queue_free()
	selected = -1


func get_rows() -> Array[BvListRow]:
	var result: Array[BvListRow] = []
	for child in get_children():
		if child is BvListRow and not child.is_queued_for_deletion():
			result.append(child)
	return result


## Selects row [param index] (clamped to the rows); with [param grab] the
## row takes the focus too.
func select(index: int, grab := false) -> void:
	var rows := get_rows()
	if rows.is_empty():
		return
	index = clampi(index, 0, rows.size() - 1)
	for i in rows.size():
		rows[i].row_selected = i == index
	if grab and not rows[index].has_focus():
		rows[index].grab_focus()
	if index != selected:
		selected = index
		selection_changed.emit(index)


func _on_row_focused(row: BvListRow) -> void:
	select(get_rows().find(row))


func _on_row_input(event: InputEvent, row: BvListRow) -> void:
	var index := get_rows().find(row)
	if event.is_action_pressed(&"ui_down", true):
		select(index + 1, true)
	elif event.is_action_pressed(&"ui_up", true):
		select(index - 1, true)
	elif event.is_action_pressed(&"ui_home"):
		select(0, true)
	elif event.is_action_pressed(&"ui_end"):
		select(get_rows().size() - 1, true)
	elif event.is_action_pressed(&"ui_accept"):
		select(index)
		activated.emit(index)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		select(index, true)
		if event.double_click:
			activated.emit(index)
	else:
		return
	row.accept_event()
