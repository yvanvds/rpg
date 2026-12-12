class_name BvSlot
extends Button
## A recessed well that holds one item (design_system/components/Slot):
## inventory grids, equipment, shop and loot lists. 56 px, or 72 px when
## [member large]. The item's rarity colours the edge and a glow inside it
## (common keeps the iron edge); a stack shows its count; a selected slot
## has a brass outline. A slot without an item is the empty variant: no
## icon, a darker edge. Every filled slot should get a BvTooltip (bind it
## with [method BvTooltip.bind]), which names the rarity in words.

## .bv-slot and .bv-slot--lg.
const SIZE := 56
const LARGE_SIZE := 72

## The item's icon; null makes the slot empty.
@export var item_icon: Texture2D:
	set(value):
		item_icon = value
		_refresh()
## How many items the stack holds; shown when above 1.
@export var count := 1:
	set(value):
		count = value
		_refresh()
## The item's rarity (ItemRarity).
@export var rarity: StringName = ItemRarity.COMMON:
	set(value):
		rarity = ItemRarity.normalized(value)
		_refresh()
## A 72 px slot, for equipment and hotbars.
@export var large := false:
	set(value):
		large = value
		_refresh()
## Draws the brass selection outline.
@export var selected := false:
	set(value):
		selected = value
		queue_redraw()

var _icon := TextureRect.new()
var _count := Label.new()


func _init() -> void:
	_icon.name = "Icon"
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icon)
	_count.name = "Count"
	_count.theme_type_variation = UiTokens.TYPE_SLOT_COUNT
	_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE)
	_count.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_count.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_count)
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_place_icon()


## A slot holding [param texture].
static func create(texture: Texture2D = null, amount := 1, item_rarity: StringName = ItemRarity.COMMON, is_large := false) -> BvSlot:
	var slot := BvSlot.new()
	slot.item_icon = texture
	slot.count = amount
	slot.rarity = item_rarity
	slot.large = is_large
	return slot


## Shows [param amount] of [param item]: its icon tinted (ItemVisuals), its
## rarity from its tier (ItemRarity). [param world] is the WorldData
## autoload or a loaded world_data.gd.
func set_item(item: Item, amount: int, world: Object) -> void:
	ItemVisuals.setup_icon(_icon, item, world)
	item_icon = _icon.texture
	count = amount
	rarity = ItemRarity.of(item)


## Empties the slot.
func clear() -> void:
	_icon.material = null
	item_icon = null
	count = 1
	rarity = ItemRarity.COMMON


func is_empty() -> bool:
	return item_icon == null


## The icon, or null when the slot is empty.
func get_icon() -> TextureRect:
	return null if is_empty() else _icon


## The stack count label.
func get_count_label() -> Label:
	return _count


func _refresh() -> void:
	var side := LARGE_SIZE if large else SIZE
	custom_minimum_size = Vector2(side, side)
	theme_type_variation = UiTokens.TYPE_SLOT_EMPTY if is_empty() else StringName("Slot" + ("" if rarity == ItemRarity.COMMON else ItemRarity.label(rarity)))
	_icon.texture = item_icon
	_icon.visible = not is_empty()
	_count.text = str(count)
	_count.visible = not is_empty() and count > 1
	_place_icon()
	queue_redraw()


func _place_icon() -> void:
	var style := get_theme_stylebox(&"normal")
	_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	_icon.offset_left = style.content_margin_left
	_icon.offset_top = style.content_margin_top
	_icon.offset_right = -style.content_margin_right
	_icon.offset_bottom = -style.content_margin_bottom
	_count.offset_right = -UiTokens.SPACE_1
	_count.offset_bottom = 0


func _draw() -> void:
	if not selected:
		return
	var rect := Rect2(Vector2.ZERO, size)
	draw_style_box(get_theme_stylebox(&"selected"), rect)
	# The focus ring stays on top of the selection outline.
	if has_focus():
		draw_style_box(get_theme_stylebox(&"focus"), rect)
