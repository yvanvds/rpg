class_name BvListRow
extends Button
## One row of a BvList: an optional 40 px slot, a title (one line, cut
## short), an italic meta line and an aside ("3/5"). Selected, it gets the
## warm wash, a lit title and the brass diamond, so selection never rests
## on colour alone.

## .bv-list__item: at least 48 px high; the diamond 10 px from the left.
const MIN_HEIGHT := 48
const DIAMOND_X := 10
## The box the diamond (8 px, turned, with its outline) is drawn in.
const DIAMOND_BOX := 14
## A leading slot (shop, loot) is 40 px.
const SLOT_SIZE := 40

@export var title := "":
	set(value):
		title = value
		_title.text = value
@export var meta := "":
	set(value):
		meta = value
		_meta.text = value
		_meta.visible = value != ""
@export var aside := "":
	set(value):
		aside = value
		_aside.text = value
		_aside.visible = value != ""
## Whether this is the list's selected row.
@export var row_selected := false:
	set(value):
		row_selected = value
		theme_type_variation = UiTokens.TYPE_LIST_ITEM_SELECTED if value else UiTokens.TYPE_LIST_ITEM
		_style_title()
		_diamond.visible = value
## When set, the title names an item and is in this rarity's colour
## (ItemRarity), selected or not: the selection still shows by the diamond
## and the wash. Empty: the plain title, lit when selected.
@export var title_rarity: StringName = &"":
	set(value):
		title_rarity = ItemRarity.normalized(value) if value != &"" else &""
		_style_title()

var _content := HBoxContainer.new()
var _slot: BvSlot
var _title := Label.new()
var _meta := Label.new()
var _aside := Label.new()
var _diamond := Panel.new()


func _init() -> void:
	theme_type_variation = UiTokens.TYPE_LIST_ITEM
	focus_mode = Control.FOCUS_ALL
	_content.name = "Content"
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content)
	var main := VBoxContainer.new()
	main.name = "Main"
	main.theme_type_variation = UiTokens.TYPE_FLUSH_COLUMN
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	main.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(main)
	_title.name = "Title"
	_title.theme_type_variation = UiTokens.TYPE_LIST_TITLE
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.clip_text = true
	_meta.name = "Meta"
	_meta.theme_type_variation = UiTokens.TYPE_FLAVOR
	_meta.visible = false
	for label in [_title, _meta]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		main.add_child(label)
	_aside.name = "Aside"
	_aside.theme_type_variation = UiTokens.TYPE_BODY_MUTED
	_aside.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_aside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aside.visible = false
	_content.add_child(_aside)
	_diamond.name = "Diamond"
	_diamond.theme_type_variation = UiTokens.TYPE_LIST_DIAMOND
	_diamond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_diamond.visible = false
	add_child(_diamond)
	_content.minimum_size_changed.connect(_fit)
	_fit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED or what == NOTIFICATION_RESIZED:
		_fit()


## Puts a 40 px slot with [param texture] before the title.
func set_slot(texture: Texture2D, item_rarity: StringName = ItemRarity.COMMON, amount := 1) -> BvSlot:
	if not _slot:
		_slot = BvSlot.new()
		_slot.name = "Slot"
		_slot.focus_mode = Control.FOCUS_NONE
		_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_content.add_child(_slot)
		_content.move_child(_slot, 0)
	_slot.item_icon = texture
	_slot.count = amount
	_slot.rarity = item_rarity
	_slot.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
	_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return _slot


## Puts a 40 px slot showing [param item] (its tinted icon and rarity;
## BvSlot.set_item) before the title. [param world] is the WorldData
## autoload or a loaded world_data.gd.
func set_item_slot(item: Item, world: Object, amount := 1) -> BvSlot:
	set_slot(null)
	_slot.set_item(item, amount, world)
	_slot.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
	return _slot


## The title label.
func get_title_label() -> Label:
	return _title


## The leading slot, or null.
func get_slot() -> BvSlot:
	return _slot


## The selection diamond.
func get_diamond() -> Control:
	return _diamond


func _style_title() -> void:
	if title_rarity != &"":
		_title.theme_type_variation = StringName("ListTitle" + ItemRarity.label(title_rarity))
	else:
		_title.theme_type_variation = UiTokens.TYPE_LIST_TITLE_SELECTED if row_selected else UiTokens.TYPE_LIST_TITLE


## Lays the content out inside the row's padding and makes the row tall
## enough for it.
func _fit() -> void:
	var style := get_theme_stylebox(&"normal")
	var inner := _content.get_combined_minimum_size()
	custom_minimum_size = Vector2(0, maxf(MIN_HEIGHT, inner.y + style.content_margin_top + style.content_margin_bottom))
	_content.position = Vector2(style.content_margin_left, style.content_margin_top)
	_content.size = Vector2(maxf(size.x - style.content_margin_left - style.content_margin_right, inner.x), maxf(size.y - style.content_margin_top - style.content_margin_bottom, inner.y))
	_diamond.size = Vector2(DIAMOND_BOX, DIAMOND_BOX)
	_diamond.position = Vector2(DIAMOND_X, (size.y - _diamond.size.y) * 0.5)
