class_name BvToasts
extends Control
## The notification stack at the top right of the screen, under where a
## minimap would go (design_system/components/Toast): items acquired, quest
## updates, warnings. Each toast has an icon, an eyebrow (what happened), a
## title (what it happened to) and an optional one-line body; loot gets its
## rarity's edge and title colour. At most 3 show, newest on top. A toast
## slides in, stays 4 s (6 s for legendary loot, paused while the mouse is
## on it), then fades out. Toasts never hold actions.
##
## Anchor it to the top right of the screen, space-6 in from the edges; the
## toasts are laid out right-aligned inside its rect.

const MAX_VISIBLE := 3
## .bv-toast: 260 to 380 px wide, a 40 px icon.
const MIN_WIDTH := 260
const MAX_WIDTH := 380
const ICON_SIZE := 40
## How far a toast slides in from.
const SLIDE := UiTokens.SPACE_5
## A toast's kind: loot (the default) or one of these.
const KIND_WARNING := &"warning"
const KIND_DANGER := &"danger"

## Seconds a toast stays; 0 keeps toasts until dismissed.
@export var lifetime_sec := 4.0
## Seconds a legendary item's toast stays.
@export var legendary_lifetime_sec := 6.0

## The toasts on screen, newest first; leaving ones are not in it.
var _toasts: Array[PanelContainer] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = UiTokens.LAYER_TOAST


## Shows a toast and returns it. [param item_rarity] colours loot (its edge
## and title); [param kind] is [constant KIND_WARNING] or
## [constant KIND_DANGER] for those.
func push(eyebrow: String, title: String, body := "", icon: Texture2D = null, item_rarity: StringName = &"", kind: StringName = &"") -> PanelContainer:
	var toast := _make_toast(eyebrow, title, body, icon, item_rarity, kind)
	var life := legendary_lifetime_sec if item_rarity == ItemRarity.LEGENDARY else lifetime_sec
	toast.set_meta(&"remaining", life)
	toast.set_meta(&"hovered", false)
	add_child(toast)
	_fit(toast)
	_toasts.push_front(toast)
	while _toasts.size() > MAX_VISIBLE:
		dismiss(_toasts[_toasts.size() - 1])
	_layout()
	var rest := toast.position
	toast.position = rest + Vector2(SLIDE, 0)
	toast.modulate.a = 0.0
	UiMotion.animate(toast, ^"position", rest, UiMotion.TOAST_SEC)
	UiMotion.animate(toast, ^"modulate:a", 1.0, UiMotion.TOAST_SEC)
	return toast


## The toasts on screen, newest first.
func get_toasts() -> Array[PanelContainer]:
	return _toasts.duplicate()


## Fades [param toast] out and removes it; the others move up.
func dismiss(toast: PanelContainer) -> void:
	if not toast in _toasts:
		return
	_toasts.erase(toast)
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tween := UiMotion.animate(toast, ^"modulate:a", 0.0, UiMotion.TOAST_SEC)
	if tween:
		tween.finished.connect(toast.queue_free)
	else:
		toast.queue_free()
	_layout()


func _process(delta: float) -> void:
	for toast in _toasts.duplicate():
		var remaining: float = toast.get_meta(&"remaining")
		if remaining <= 0.0 or toast.get_meta(&"hovered"):
			continue
		remaining -= delta
		toast.set_meta(&"remaining", remaining)
		if remaining <= 0.0:
			dismiss(toast)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()
	elif what == NOTIFICATION_ENTER_TREE or what == NOTIFICATION_THEME_CHANGED:
		# Toasts pushed before the stack was in the tree were measured
		# without the theme.
		_refit.call_deferred()


func _refit() -> void:
	if not is_inside_tree():
		return
	for toast in _toasts:
		_fit(toast)
	_layout()


## Stacks the toasts from the top, right-aligned, space-2 apart.
func _layout() -> void:
	var y := 0.0
	for toast in _toasts:
		toast.size = toast.get_combined_minimum_size()
		var target := Vector2(size.x - toast.size.x, y)
		if toast.position.y != target.y and toast.modulate.a > 0.0:
			UiMotion.animate(toast, ^"position", target, UiMotion.TOAST_SEC)
		else:
			toast.position = target
		y += toast.size.y + UiTokens.SPACE_2


func _make_toast(eyebrow: String, title: String, body: String, icon: Texture2D, item_rarity: StringName, kind: StringName) -> PanelContainer:
	var toast := PanelContainer.new()
	toast.name = "Toast"
	var loot := item_rarity != &"" and kind == &""
	var rarity := ItemRarity.normalized(item_rarity)
	toast.theme_type_variation = StringName("Toast" + ("" if not loot or rarity == ItemRarity.COMMON else ItemRarity.label(rarity)))
	toast.mouse_filter = Control.MOUSE_FILTER_PASS
	toast.mouse_entered.connect(func() -> void: toast.set_meta(&"hovered", true))
	toast.mouse_exited.connect(func() -> void: toast.set_meta(&"hovered", false))
	var row := HBoxContainer.new()
	row.name = "Row"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.add_child(row)
	var icon_rect := TextureRect.new()
	icon_rect.name = "Icon"
	icon_rect.texture = icon
	icon_rect.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_rect.visible = icon != null
	row.add_child(icon_rect)
	var text := VBoxContainer.new()
	text.name = "Text"
	text.theme_type_variation = UiTokens.TYPE_FLUSH_COLUMN
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text)
	var title_type := UiTokens.TYPE_WINDOW_TITLE
	if kind == KIND_WARNING:
		title_type = UiTokens.TYPE_TITLE_WARNING
	elif kind == KIND_DANGER:
		title_type = UiTokens.TYPE_TITLE_DANGER
	elif loot:
		title_type = StringName("ItemName" + ItemRarity.label(rarity))
	for entry in [["Eyebrow", eyebrow, UiTokens.TYPE_UI_LABEL], ["Title", title, title_type], ["Body", body, UiTokens.TYPE_BODY_MUTED]]:
		var label := Label.new()
		label.name = entry[0]
		label.text = entry[1]
		label.theme_type_variation = entry[2]
		label.uppercase = entry[0] == "Eyebrow"
		label.visible = entry[1] != ""
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text.add_child(label)
	return toast


## Makes [param toast] as wide as its text, between MIN_WIDTH and
## MAX_WIDTH; longer lines are cut short (a toast never wraps). It measures
## with the theme, so the toast must be in the tree.
func _fit(toast: PanelContainer) -> void:
	var widest := 0.0
	for label: Label in toast.find_children("*", "Label", true, false):
		label.clip_text = false
		label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		if label.visible:
			widest = maxf(widest, label.get_minimum_size().x)
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.clip_text = true
	var row: HBoxContainer = toast.get_node(^"Row")
	var icon: Control = row.get_node(^"Icon")
	if icon.visible:
		widest += ICON_SIZE + row.get_theme_constant(&"separation")
	var natural := widest + toast.get_theme_stylebox(&"panel").get_minimum_size().x
	toast.custom_minimum_size.x = clampf(natural, MIN_WIDTH, MAX_WIDTH)
