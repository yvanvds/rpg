class_name BvMenu
extends VBoxContainer
## The centred stack of large Cinzel items for the main and pause menus
## (design_system/components/List, .bv-menu). The active item is lit, with
## a brass diamond on each side: the focused one, and the mouse moves the
## focus to the item it is over. Up and down move between the items that can
## be chosen, wrapping round; a disabled item is skipped. Items are one or
## two words, the default action first.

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
	item.mouse_entered.connect(func() -> void:
		if not item.disabled:
			item.grab_focus())
	add_child(item)
	refresh_focus()
	return item


## Disables (or enables) [param item]; it is skipped by up and down while
## disabled.
func set_item_disabled(item: Button, disabled: bool) -> void:
	item.disabled = disabled
	refresh_focus()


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


## Links the items that can be chosen in a ring for up and down (up from
## the first goes to the last), and makes the disabled ones unfocusable.
## Call it after changing an item's disabled yourself.
func refresh_focus() -> void:
	var enabled: Array[Button] = []
	for item in get_items():
		item.focus_neighbor_top = NodePath()
		item.focus_neighbor_bottom = NodePath()
		if item.disabled:
			if item.has_focus():
				item.release_focus()
			item.focus_mode = Control.FOCUS_NONE
		else:
			item.focus_mode = Control.FOCUS_ALL
			enabled.append(item)
	for i in enabled.size():
		var item := enabled[i]
		item.focus_neighbor_top = item.get_path_to(enabled[i - 1])
		item.focus_neighbor_bottom = item.get_path_to(enabled[(i + 1) % enabled.size()])
