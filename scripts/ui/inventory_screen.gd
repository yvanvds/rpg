class_name InventoryScreen
extends CanvasLayer
## The inventory screen (scenes/ui/inventory_screen.tscn): what the player
## carries and wears (docs/design/items.md), as a Brass & Vellum window
## (BvWindow "Inventory"): on the left the worn slots (chest, head,
## weapon and left hand, large BvSlots under a "Worn" heading, each named under it, and
## beside them the top and bottom under "Underwear"), on
## the right a BvGrid of the pack's BvSlots, 6 columns by 4 rows, empty
## slots included.
##
## The inventory action (I) opens and closes it; Esc and the close knob
## close it too. It cannot open while something else has the player's
## controls (a conversation, the recipe book). While it is open the
## player's controls are taken and the mouse is freed.
##
## Each filled slot shows the item's tinted icon, its stack count and its
## rarity's edge; its BvTooltip (on hover, and at once on focus) gives the
## name in the rarity's colour, the type line with the rarity in words, the
## stats with their signs, the tier and a material's properties, and the
## description in quotes. The arrow keys and the d-pad move the selection
## (the focused slot) through the grid. The footer counts the used slots
## ("17 / 24") and has one action: Equip for a selected pack item that can
## be worn (it goes in its slot, and what the slot held comes back to the
## pack), Unequip for a selected worn slot (refused with a toast when the
## pack is full); disabled for anything else. Double-clicking a slot does
## the same.

signal opened
signal closed

const COLUMNS := 6
const TITLE := "Inventory"
const EQUIP_TEXT := "Equip"
const UNEQUIP_TEXT := "Unequip"
## What the slots under "Underwear" are called there.
const UNDER_LABELS := {"under_top": "Top", "under_bottom": "Bottom"}

## The world data item visuals come from; null uses the WorldData autoload.
var world: Node
## The player whose pack this shows.
var player: Player
## The selected (focused) pack slot, or -1.
var selected := -1
## The selected (focused) worn slot (one of Equipment.SLOTS), or "".
var selected_worn := ""

var _mouse_mode_before := Input.MOUSE_MODE_VISIBLE
var _window: BvWindow
var _grid: BvGrid
var _tooltip: BvTooltip
## slot name -> its BvSlot.
var _worn_slots := {}
var _action: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_window = BvWindow.create(TITLE)
	_window.name = "Window"
	_window.hide()
	_window.closed.connect(_on_window_closed)
	add_child(_window)
	_tooltip = BvTooltip.new()
	_tooltip.name = "Tooltip"
	add_child(_tooltip)
	_tooltip.hide()
	var content := HBoxContainer.new()
	content.name = "Content"
	_window.body.add_child(content)
	content.add_child(_build_worn("Worn", Equipment.SLOTS.filter(
			func(slot: String) -> bool: return not slot in Equipment.UNDER_SLOTS)))
	content.add_child(_build_worn("Underwear", Equipment.UNDER_SLOTS))
	var pack := VBoxContainer.new()
	pack.name = "Pack"
	pack.add_child(_heading("PackHeading", "Pack"))
	_grid = BvGrid.create(COLUMNS)
	_grid.name = "Grid"
	pack.add_child(_grid)
	content.add_child(pack)
	_action = _window.set_actions(EQUIP_TEXT)[0]
	_action.name = "EquipButton"
	_window.primary_pressed.connect(use_selected)


## Shows [param the_player]'s pack.
func setup(the_player: Player) -> void:
	player = the_player
	player.inventory.changed.connect(_on_inventory_changed)
	player.equipment.changed.connect(_on_inventory_changed)


func is_open() -> bool:
	return _window.visible


## Opens the screen with the first slot selected. Returns false (and does
## nothing) when it is open already, or something else has the player's
## controls.
func open() -> bool:
	if is_open() or player == null or not player.controls_enabled:
		return false
	player.set_controls_enabled(false)
	_mouse_mode_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	selected = 0
	selected_worn = ""
	refresh()
	_centre_window()
	_window.open()
	select(0)
	opened.emit()
	return true


## Closes the screen (as the close knob and Esc do).
func close() -> void:
	if is_open():
		_window.close()


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


## Rebuilds the slots from the pack and the worn slots from the equipment.
func refresh() -> void:
	_tooltip.hide()
	for slot in _grid.get_slots():
		_grid.remove_child(slot)
		slot.queue_free()
	if player == null:
		return
	var inventory := player.inventory
	var stacks := inventory.stacks()
	var slot_count := maxi(inventory.max_slots, stacks.size())
	for i in slot_count:
		var slot := BvSlot.new()
		slot.name = "Slot%d" % i
		if i < stacks.size():
			var stack: Dictionary = stacks[i]
			slot.set_item(stack.item, stack.count, _world())
			slot.accessibility_name = stack.item.display_name
			_tooltip.bind(slot, _fill_tooltip.bind(i))
		slot.focus_entered.connect(_on_slot_focused.bind(i))
		slot.gui_input.connect(_on_slot_input.bind(slot))
		_grid.add_child(slot)
	for slot_name: String in Equipment.SLOTS:
		_fill_worn_slot(slot_name)
	_window.set_footer_note(slot_count_text())
	if is_open() and selected_worn != "":
		select_worn(selected_worn)
	elif is_open() and selected >= 0:
		select(mini(selected, slot_count - 1))
	else:
		_update_action()


## The footer's count: the used slots and the pack's size ("17 / 24").
func slot_count_text() -> String:
	if player == null:
		return ""
	var used := player.inventory.stacks().size()
	return "%d / %d" % [used, player.inventory.max_slots] if player.inventory.max_slots > 0 else str(used)


## Selects slot [param index] (-1: none): it takes the focus, so its
## tooltip shows when it holds something.
func select(index: int) -> void:
	var slots := get_slots()
	selected = index if index >= 0 and index < slots.size() else -1
	if selected >= 0:
		selected_worn = ""
	_mark_selection()
	if selected >= 0 and is_open() and not slots[selected].has_focus():
		slots[selected].grab_focus()


## Selects the worn slot [param slot_name] (one of Equipment.SLOTS):
## it takes the focus, so its tooltip shows when it holds something.
func select_worn(slot_name: String) -> void:
	if not _worn_slots.has(slot_name):
		return
	selected_worn = slot_name
	selected = -1
	_mark_selection()
	var slot: BvSlot = _worn_slots[slot_name]
	if is_open() and not slot.has_focus():
		slot.grab_focus()


## Does the footer's action for the selection: equips the selected pack
## item, or takes off what the selected worn slot holds (Player.equip,
## Player.unequip: a refusal is a toast). Returns whether it did.
func use_selected() -> bool:
	if player == null:
		return false
	if selected_worn != "":
		return player.equipment.get_item(selected_worn) != null and player.unequip(selected_worn)
	var item := _selected_item()
	if item == null or player.equipment.slot_for(item) == "":
		return false
	return player.equip(item.id, item.owner)


## The worn slots: slot name -> BvSlot.
func get_worn_slots() -> Dictionary:
	return _worn_slots


## The footer's Equip / Unequip button.
func get_action_button() -> Button:
	return _action


## The slots, in order (empty ones included).
func get_slots() -> Array[BvSlot]:
	return _grid.get_slots() if _grid != null else [] as Array[BvSlot]


## The icon of slot [param index], or null when the slot is empty.
func get_slot_icon(index: int) -> TextureRect:
	return get_slots()[index].get_icon()


## The item card shown for the hovered or focused slot.
func get_tooltip() -> BvTooltip:
	return _tooltip


func get_bv_window() -> BvWindow:
	return _window


func get_grid() -> BvGrid:
	return _grid


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"inventory"):
		if is_open() or (player != null and player.controls_enabled):
			toggle()
			get_viewport().set_input_as_handled()
	elif is_open() and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _fill_tooltip(tip: BvTooltip, index: int) -> void:
	var stacks := player.inventory.stacks()
	if index < stacks.size():
		tip.set_game_item(stacks[index].item, _world())


func _fill_worn_tooltip(tip: BvTooltip, slot_name: String) -> void:
	var item := player.equipment.get_item(slot_name) if player != null else null
	if item != null:
		tip.set_game_item(item, _world())


func _on_slot_focused(index: int) -> void:
	select(index)


func _on_worn_slot_focused(slot_name: String) -> void:
	select_worn(slot_name)


## A double click on a slot uses it, as the footer's action does.
func _on_slot_input(event: InputEvent, slot: BvSlot) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.double_click or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	if not slot.has_focus():
		slot.grab_focus()
	use_selected()
	get_viewport().set_input_as_handled()


## A column of the worn slots [param slot_names], under the heading [param title].
func _build_worn(title: String, slot_names: Array) -> Control:
	var column := VBoxContainer.new()
	column.name = title
	column.add_child(_heading(title + "Heading", title))
	for slot_name: String in slot_names:
		var cell := VBoxContainer.new()
		cell.name = slot_name.capitalize()
		cell.theme_type_variation = UiTokens.TYPE_FLUSH_COLUMN
		var label := Label.new()
		label.name = "Label"
		label.theme_type_variation = UiTokens.TYPE_CAPTION
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.text = UNDER_LABELS.get(slot_name, Equipment.SLOT_NAMES[slot_name])
		cell.add_child(label)
		column.add_child(cell)
		_fill_worn_slot(slot_name, cell)
	return column


## Puts a new BvSlot for the worn slot [param slot_name] in its cell, with
## what is worn there and, when it holds something, its tooltip.
func _fill_worn_slot(slot_name: String, cell: Control = null) -> void:
	var old: BvSlot = _worn_slots.get(slot_name)
	if cell == null:
		cell = old.get_parent()
	var slot := BvSlot.create(null, 1, ItemRarity.COMMON, true)
	slot.name = "Slot"
	var item := player.equipment.get_item(slot_name) if player != null else null
	if item != null:
		slot.set_item(item, 1, _world())
		slot.accessibility_name = "%s: %s" % [Equipment.SLOT_NAMES[slot_name], item.display_name]
		_tooltip.bind(slot, _fill_worn_tooltip.bind(slot_name))
	else:
		slot.accessibility_name = "%s: empty" % Equipment.SLOT_NAMES[slot_name]
	slot.focus_entered.connect(_on_worn_slot_focused.bind(slot_name))
	slot.gui_input.connect(_on_slot_input.bind(slot))
	if old != null:
		cell.remove_child(old)
		old.queue_free()
	cell.add_child(slot)
	cell.move_child(slot, 0)
	_worn_slots[slot_name] = slot


func _selected_item() -> Item:
	var stacks := player.inventory.stacks() if player != null else [] as Array[Dictionary]
	return stacks[selected].item if selected >= 0 and selected < stacks.size() else null


## Marks the selected slot (the brass outline) and sets the action.
func _mark_selection() -> void:
	var slots := get_slots()
	for i in slots.size():
		slots[i].selected = i == selected
	for slot_name: String in _worn_slots:
		_worn_slots[slot_name].selected = slot_name == selected_worn
	_update_action()


## The footer's action follows the selection: Unequip on a filled worn
## slot, Equip on a pack item that can be worn, else Equip, disabled.
func _update_action() -> void:
	if _action == null:
		return
	if selected_worn != "":
		_action.text = UNEQUIP_TEXT.to_upper()
		_action.disabled = player == null or player.equipment.get_item(selected_worn) == null
		return
	_action.text = EQUIP_TEXT.to_upper()
	var item := _selected_item()
	_action.disabled = item == null or player.equipment.slot_for(item) == ""


static func _heading(node_name: String, text: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.theme_type_variation = UiTokens.TYPE_UI_LABEL
	label.uppercase = true
	label.text = text
	return label


func _on_window_closed() -> void:
	_tooltip.hide()
	if is_instance_valid(player):
		player.set_controls_enabled(true)
	Input.mouse_mode = _mouse_mode_before
	closed.emit()


func _on_inventory_changed() -> void:
	if is_open():
		refresh()


## Puts the window, at its content's size, in the middle of the screen.
func _centre_window() -> void:
	_window.reset_size()
	var screen := _window.get_viewport_rect().size
	_window.position = ((screen - _window.get_combined_minimum_size()) * 0.5).floor()


func _world() -> Node:
	return world if world != null else get_node("/root/WorldData")
