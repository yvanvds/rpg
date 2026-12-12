class_name InventoryScreen
extends CanvasLayer
## The inventory screen (scenes/ui/inventory_screen.tscn): what the player
## carries, in a grid of slots (docs/DESIGN.md, "Items").
##
## The inventory action (I) opens and closes it; Esc closes it too. It
## cannot open while something else has the player's controls (a
## conversation). While it is open the player's controls are taken and the
## mouse is freed.
##
## Each slot shows the item's icon, tinted (ItemVisuals.setup_icon), and the
## count; its tooltip gives the name, tier, properties or stats and the
## description. The slot the mouse is over (or the first one) is described
## in full below the grid. Empty slots show how much room is left.

signal opened
signal closed

## The size of a slot, in pixels.
const SLOT_SIZE := Vector2(76, 76)
const SLOT_COLOR := Color(0.16, 0.13, 0.1, 0.92)
const SLOT_BORDER := Color(0.5, 0.4, 0.24, 0.9)
const SLOT_SELECTED_BORDER := Color(1.0, 0.85, 0.5, 1.0)

## The world data item visuals come from; null uses the WorldData autoload.
var world: Node
## The player whose pack this shows.
var player: Player
## The slot described below the grid, or -1.
var selected := -1

var _mouse_mode_before := Input.MOUSE_MODE_VISIBLE
var _slots: Array[PanelContainer] = []

@onready var _panel: Control = %Panel
@onready var _title: Label = %TitleLabel
@onready var _grid: GridContainer = %Grid
@onready var _name_label: Label = %ItemName
@onready var _details_label: Label = %ItemDetails
@onready var _description_label: Label = %ItemDescription


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel.hide()


## Shows [param the_player]'s pack.
func setup(the_player: Player) -> void:
	player = the_player
	player.inventory.changed.connect(_on_inventory_changed)


func is_open() -> bool:
	return _panel.visible


## Opens the screen. Returns false (and does nothing) when it is open
## already, or something else has the player's controls.
func open() -> bool:
	if is_open() or player == null or not player.controls_enabled:
		return false
	refresh()
	select(0 if not player.inventory.is_empty() else -1)
	_panel.show()
	player.set_controls_enabled(false)
	_mouse_mode_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	opened.emit()
	return true


func close() -> void:
	if not is_open():
		return
	_panel.hide()
	if is_instance_valid(player):
		player.set_controls_enabled(true)
	Input.mouse_mode = _mouse_mode_before
	closed.emit()


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


## Rebuilds the slots from the pack.
func refresh() -> void:
	for slot in _slots:
		slot.free()
	_slots.clear()
	if player == null:
		return
	var inventory := player.inventory
	var stacks := inventory.stacks()
	var slot_count := maxi(inventory.max_slots, stacks.size())
	for i in slot_count:
		var slot := _make_slot(i, stacks[i] if i < stacks.size() else {})
		_grid.add_child(slot)
		_slots.append(slot)
	_title.text = "Inventory (%d/%d)" % [stacks.size(), inventory.max_slots] if inventory.max_slots > 0 \
			else "Inventory"
	select(selected if selected < stacks.size() else stacks.size() - 1)


## Describes the slot [param index] below the grid (-1: nothing).
func select(index: int) -> void:
	if player == null:
		return
	var stacks := player.inventory.stacks()
	selected = index if index >= 0 and index < stacks.size() else -1
	for i in _slots.size():
		_style_slot(_slots[i], i == selected)
	if selected < 0:
		_name_label.text = "Your pack is empty." if stacks.is_empty() else ""
		_details_label.text = ""
		_description_label.text = ""
		return
	var item: Item = stacks[selected].item
	_name_label.text = item.display_name if stacks[selected].count == 1 \
			else "%s  ×%d" % [item.display_name, stacks[selected].count]
	var details := "Tier %d %s" % [item.tier, "material" if item.kind == Item.KIND_MATERIAL
			else str(_world().get_base_type(item.base_type).get("name", item.base_type)).to_lower()]
	if item.detail_text() != "":
		details += "  ·  " + item.detail_text()
	_details_label.text = details
	_description_label.text = item.description


## The slot controls, in order (empty ones included).
func get_slots() -> Array[PanelContainer]:
	return _slots


## The icon of slot [param index], or null when the slot is empty.
func get_slot_icon(index: int) -> TextureRect:
	return _slots[index].get_node_or_null("Icon") as TextureRect


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"inventory"):
		if is_open() or (player != null and player.controls_enabled):
			toggle()
			get_viewport().set_input_as_handled()
	elif is_open() and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _make_slot(index: int, stack: Dictionary) -> PanelContainer:
	var slot := PanelContainer.new()
	slot.name = "Slot%d" % index
	slot.custom_minimum_size = SLOT_SIZE
	if stack.is_empty():
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return slot
	var item: Item = stack.item
	slot.tooltip_text = item.tooltip_text()
	slot.mouse_entered.connect(select.bind(index))
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ItemVisuals.setup_icon(icon, item, _world())
	slot.add_child(icon)
	if stack.count > 1:
		var count := Label.new()
		count.name = "Count"
		count.text = str(stack.count)
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		count.add_theme_font_size_override(&"font_size", 16)
		count.add_theme_constant_override(&"outline_size", 4)
		count.add_theme_color_override(&"font_outline_color", Color.BLACK)
		# In the icon's bottom right corner (the icon is not a container, so
		# anchors place it).
		icon.add_child(count)
		count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		count.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		count.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return slot


func _style_slot(slot: PanelContainer, is_selected: bool) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = SLOT_COLOR
	style.border_color = SLOT_SELECTED_BORDER if is_selected else SLOT_BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(3)
	slot.add_theme_stylebox_override(&"panel", style)


func _on_inventory_changed() -> void:
	if is_open():
		refresh()


func _world() -> Node:
	return world if world != null else get_node("/root/WorldData")
