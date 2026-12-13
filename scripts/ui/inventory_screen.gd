class_name InventoryScreen
extends CanvasLayer
## The inventory screen (scenes/ui/inventory_screen.tscn): what the player
## carries (docs/DESIGN.md, "Items"), as a Brass & Vellum window
## (BvWindow "Inventory") holding a BvGrid of the pack's BvSlots, 6 columns
## by 4 rows, empty slots included.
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
## ("17 / 24"). There are no item actions yet.

signal opened
signal closed

const COLUMNS := 6
const TITLE := "Inventory"

## The world data item visuals come from; null uses the WorldData autoload.
var world: Node
## The player whose pack this shows.
var player: Player
## The selected (focused) slot, or -1.
var selected := -1

var _mouse_mode_before := Input.MOUSE_MODE_VISIBLE
var _window: BvWindow
var _grid: BvGrid
var _tooltip: BvTooltip


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_window = BvWindow.create(TITLE)
	_window.name = "Window"
	_window.hide()
	_window.closed.connect(_on_window_closed)
	add_child(_window)
	_grid = BvGrid.create(COLUMNS)
	_grid.name = "Grid"
	_window.body.add_child(_grid)
	_tooltip = BvTooltip.new()
	_tooltip.name = "Tooltip"
	add_child(_tooltip)
	_tooltip.hide()


## Shows [param the_player]'s pack.
func setup(the_player: Player) -> void:
	player = the_player
	player.inventory.changed.connect(_on_inventory_changed)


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


## Rebuilds the slots from the pack.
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
		_grid.add_child(slot)
	_window.set_footer_note(slot_count_text())
	if is_open() and selected >= 0:
		select(mini(selected, slot_count - 1))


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
	for i in slots.size():
		slots[i].selected = i == selected
	if selected >= 0 and is_open() and not slots[selected].has_focus():
		slots[selected].grab_focus()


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


func _on_slot_focused(index: int) -> void:
	select(index)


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
