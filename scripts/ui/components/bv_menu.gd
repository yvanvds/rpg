class_name BvMenu
extends VBoxContainer
## The centred stack of large Cinzel items for the main and pause menus
## (design_system/components/List, .bv-menu). The item under the mouse or
## focus is lit, with a brass diamond on each side. Items are one or two
## words, the default action first.

## Item [param id] was chosen.
signal item_activated(id: StringName)


func _init() -> void:
	theme_type_variation = UiTokens.TYPE_MENU
	alignment = BoxContainer.ALIGNMENT_CENTER


## Adds an item and returns its button.
func add_item(text: String, id: StringName = &"", disabled := false) -> Button:
	var item := Button.new()
	item.name = String(id if id != &"" else StringName(text.to_pascal_case()))
	item.theme_type_variation = UiTokens.TYPE_MENU_ITEM
	item.text = text
	item.disabled = disabled
	item.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	item.pressed.connect(func() -> void: item_activated.emit(id if id != &"" else StringName(text)))
	add_child(item)
	_wrap_focus()
	return item


func get_items() -> Array[Button]:
	var result: Array[Button] = []
	for child in get_children():
		if child is Button and not child.is_queued_for_deletion():
			result.append(child)
	return result


## Focuses the first item that can be chosen.
func focus_first() -> void:
	for item in get_items():
		if not item.disabled:
			item.grab_focus()
			return


## Up from the first item goes to the last, and down from the last to the
## first.
func _wrap_focus() -> void:
	var items := get_items()
	if items.size() < 2:
		return
	var first := items[0]
	var last := items[items.size() - 1]
	first.focus_neighbor_top = first.get_path_to(last)
	last.focus_neighbor_bottom = last.get_path_to(first)
