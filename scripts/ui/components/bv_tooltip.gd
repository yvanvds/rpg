class_name BvTooltip
extends PanelContainer
## The item card shown on hover or focus (design_system/components/Tooltip):
## the name in its rarity colour, a type line that always names the rarity
## in words, a divider, stats (bonuses "+", penalties "−"), details
## (body-sm: tier, a material's properties), flavour text in quotes and a
## footer, in a card with brass corner brackets, at most
## 300 px wide.
##
## A screen keeps one tooltip and [method bind]s it to its slots: it shows
## about 250 ms after the mouse enters, at once on keyboard or gamepad
## focus, beside the slot, flipped to stay on screen and never over the
## cursor.

const MAX_WIDTH := 300
const HOVER_DELAY_SEC := 0.25
## The minus sign of a penalty (U+2212).
const MINUS := "−"

var _name := Label.new()
var _type := Label.new()
var _divider := BvDivider.new()
var _stats := VBoxContainer.new()
var _details := Label.new()
var _flavor := Label.new()
var _footer := HBoxContainer.new()
var _footer_left := Label.new()
var _footer_right := Label.new()
var _rarity: StringName = ItemRarity.COMMON
var _timer := Timer.new()
var _target: Control
var _pending_fill := Callable()


func _init() -> void:
	theme_type_variation = UiTokens.TYPE_TOOLTIP_CARD
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.name = "Card"
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	var header := VBoxContainer.new()
	header.name = "Header"
	header.theme_type_variation = UiTokens.TYPE_FLUSH_COLUMN
	column.add_child(header)
	_name.name = "Name"
	_type.name = "TypeLine"
	_type.theme_type_variation = UiTokens.TYPE_FLAVOR
	for label in [_name, _type]:
		header.add_child(label)
	_divider.name = "Divider"
	column.add_child(_divider)
	_stats.name = "Stats"
	_stats.theme_type_variation = UiTokens.TYPE_STAT_ROWS
	column.add_child(_stats)
	_details.name = "Details"
	_details.theme_type_variation = UiTokens.TYPE_BODY_SM
	column.add_child(_details)
	_flavor.name = "FlavorText"
	_flavor.theme_type_variation = UiTokens.TYPE_FLAVOR
	column.add_child(_flavor)
	_footer.name = "Footer"
	_footer_left.theme_type_variation = UiTokens.TYPE_CAPTION
	_footer_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer_right.theme_type_variation = UiTokens.TYPE_CAPTION
	_footer_right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_footer.add_child(_footer_left)
	_footer.add_child(_footer_right)
	column.add_child(_footer)
	for node in find_children("*", "Control", true, false):
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	_timer.one_shot = true
	_timer.name = "ShowDelay"
	_timer.timeout.connect(_on_delay_timeout)
	add_child(_timer)
	minimum_size_changed.connect(_on_minimum_size_changed)
	set_item("", "")


func _notification(what: int) -> void:
	# The theme only reaches the labels in the tree: measure again there.
	if (what == NOTIFICATION_ENTER_TREE or what == NOTIFICATION_THEME_CHANGED) and is_inside_tree():
		_fit.call_deferred()


## Fills the card. [param stats] is a list of [name, value]: a number is a
## bonus or penalty and gets its sign ("+6", "−2"), a string is shown as it
## is ("12–18"). [param flavor] is put in quotes. [param details] is a
## body-sm line under the stats (tier, properties).
func set_item(item_name: String, type_text: String, item_rarity: StringName = ItemRarity.COMMON, stats: Array = [], flavor := "", footer_left := "", footer_right := "", details := "") -> void:
	_rarity = ItemRarity.normalized(item_rarity)
	_name.text = item_name
	_name.theme_type_variation = StringName("ItemName" + ItemRarity.label(_rarity))
	_type.text = type_line(type_text, _rarity)
	for child in _stats.get_children():
		_stats.remove_child(child)
		child.queue_free()
	for stat in stats:
		_stats.add_child(_stat_row(str(stat[0]), stat[1]))
	_stats.visible = not stats.is_empty()
	_details.text = details
	_details.visible = details != ""
	_divider.visible = not stats.is_empty() or flavor != "" or details != ""
	_flavor.text = "“%s”" % flavor if flavor != "" else ""
	_flavor.visible = flavor != ""
	_footer_left.text = footer_left
	_footer_right.text = footer_right
	_footer.visible = footer_left != "" or footer_right != ""
	_fit()


## Fills the card for [param item]: its name in its rarity's colour, the
## type line (its base type's name, or "Material", and the rarity), its
## stats with their signs, its tier and a material's properties (or how
## gear is worn) as details, and its description as flavour text. [param world] is the
## WorldData autoload or a loaded world_data.gd.
func set_game_item(item: Item, world: Object) -> void:
	var type_text := "Material"
	if item.kind != Item.KIND_MATERIAL:
		type_text = str(world.get_base_type(item.base_type).get("name", item.base_type.capitalize()))
	var stats := []
	for key in item.stats:
		stats.append([str(key).capitalize(), float(item.stats[key])])
	var details := "Tier %d" % item.tier
	if item.kind == Item.KIND_MATERIAL and not item.properties.is_empty():
		details += " · " + ", ".join(item.properties)
	var slot := ItemVisuals.slot_of(item, world)
	if Equipment.WORN_TEXT.has(slot):
		details += " · " + Equipment.WORN_TEXT[slot]
	if item.owner != "":
		details += " · Belongs to " + NpcPromptBuilder.npc_display_name(world.get_npc(item.owner))
	# The key does nothing for what is not in the left hand, so its card says it.
	var key := "%s lights it and puts it out" % Player.action_key_label(&"lantern") if slot == "off_hand" else ""
	set_item(item.display_name, type_text, ItemRarity.of(item), stats, item.description, key, "", details)


## Every line of the card, top to bottom, as plain text (stats as
## "Name Value").
func get_text() -> String:
	var lines := PackedStringArray([_name.text, _type.text])
	for row in _stats.get_children():
		if not row.is_queued_for_deletion():
			lines.append("%s %s" % [row.get_node("Name").text, row.get_node("Value").text])
	for label: Label in [_details, _flavor, _footer_left, _footer_right]:
		if label.text != "":
			lines.append(label.text)
	return "\n".join(lines)


## The type line: "Two-handed polearm · Rare", or just "Rare".
static func type_line(type_text: String, item_rarity: StringName) -> String:
	var word := ItemRarity.label(item_rarity)
	return word if type_text == "" else "%s · %s" % [type_text, word]


## [param value] with its sign: "+6", "−2" (U+2212), "0".
static func signed(value: float) -> String:
	var number := ("%d" % absi(int(value))) if is_equal_approx(value, roundf(value)) else String.num(absf(value), 2)
	if value > 0.0:
		return "+" + number
	if value < 0.0:
		return MINUS + number
	return number


## Where a tooltip of [param tip_size] goes beside [param anchor] (both in
## the same coordinates), inside [param bounds]: to the right, else the
## left, below or above, never over the anchor or [param cursor] (a
## Vector2, or null). When nothing fits, the right, pushed on screen.
static func placement(tip_size: Vector2, anchor: Rect2, bounds: Rect2, cursor: Variant = null) -> Vector2:
	var gap := UiTokens.SPACE_2
	var candidates: Array[Vector2] = [
		Vector2(anchor.end.x + gap, anchor.position.y),
		Vector2(anchor.position.x - gap - tip_size.x, anchor.position.y),
		Vector2(anchor.position.x, anchor.end.y + gap),
		Vector2(anchor.position.x, anchor.position.y - gap - tip_size.y),
	]
	for candidate in candidates:
		var at := _clamped(candidate, tip_size, bounds)
		var rect := Rect2(at, tip_size)
		if not bounds.grow(0.5).encloses(rect) or rect.intersects(anchor):
			continue
		if cursor is Vector2 and rect.has_point(cursor):
			continue
		return at
	return _clamped(candidates[0], tip_size, bounds)


static func _clamped(at: Vector2, tip_size: Vector2, bounds: Rect2) -> Vector2:
	return Vector2(
		clampf(at.x, bounds.position.x, maxf(bounds.end.x - tip_size.x, bounds.position.x)),
		clampf(at.y, bounds.position.y, maxf(bounds.end.y - tip_size.y, bounds.position.y)))


## Shows this tooltip for [param target]: [param fill] is called with the
## tooltip to fill it (e.g. [code]func(tip): tip.set_item(…)[/code]). It
## shows after [constant HOVER_DELAY_SEC] when the mouse enters, at once on
## focus, and hides when both leave.
func bind(target: Control, fill: Callable) -> void:
	top_level = true
	z_index = UiTokens.LAYER_TOOLTIP
	hide()
	target.mouse_entered.connect(_request.bind(target, fill, HOVER_DELAY_SEC))
	target.focus_entered.connect(_request.bind(target, fill, 0.0))
	target.mouse_exited.connect(_release.bind(target))
	target.focus_exited.connect(_release.bind(target))


## Shows the tooltip beside [param target] now, inside the visible screen,
## clear of the mouse.
func show_for(target: Control) -> void:
	_target = target
	top_level = true
	z_index = UiTokens.LAYER_TOOLTIP
	_fit()
	show()
	_place()


## Puts the floating tooltip beside its target, inside the visible screen,
## clear of the mouse.
func _place() -> void:
	if not is_instance_valid(_target) or not is_inside_tree():
		return
	var cursor: Variant = _target.get_global_mouse_position() if _target.is_inside_tree() else null
	global_position = placement(size, _target.get_global_rect(), get_viewport_rect(), cursor)


## Labels wrap only once the card is laid out, so a floating card is sized
## and placed again when its content settles.
func _on_minimum_size_changed() -> void:
	if top_level and visible:
		reset_size()
		_place()


## The control the tooltip is shown for, or null.
func get_target() -> Control:
	return _target if visible else null


## Whether a delayed show is waiting.
func is_pending() -> bool:
	return not _timer.is_stopped()


## The rarity shown.
func get_rarity() -> StringName:
	return _rarity


func _request(target: Control, fill: Callable, delay: float) -> void:
	_target = target
	_pending_fill = fill
	_timer.stop()
	if delay <= 0.0 or not is_inside_tree():
		_show_now()
	else:
		_timer.start(delay)


func _on_delay_timeout() -> void:
	_show_now()


func _show_now() -> void:
	if not is_instance_valid(_target):
		return
	if _pending_fill.is_valid():
		_pending_fill.call(self)
	show_for(_target)


func _release(target: Control) -> void:
	if target != _target or not is_instance_valid(target):
		return
	# It stays while the target still has the focus or the mouse.
	var hovered := target.is_inside_tree() and target.get_global_rect().has_point(target.get_global_mouse_position())
	if target.has_focus() or (hovered and target.get_viewport().gui_get_hovered_control() == target):
		return
	_timer.stop()
	_target = null
	hide()


## Sizes the card to its content, at most [constant MAX_WIDTH] wide. It
## measures the lines themselves: a container's cached minimum size can lag
## behind a label's wrapping.
func _fit() -> void:
	var natural := maxf(_footer.get_combined_minimum_size().x, _stats.get_combined_minimum_size().x)
	for label: Label in [_name, _type, _details, _flavor]:
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		natural = maxf(natural, label.get_minimum_size().x)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	natural += get_theme_stylebox(&"panel").get_minimum_size().x
	custom_minimum_size.x = minf(natural, MAX_WIDTH)
	size = Vector2(custom_minimum_size.x, 0)
	size = get_combined_minimum_size()


func _stat_row(stat_name: String, value: Variant) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = stat_name.to_pascal_case()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_label := Label.new()
	name_label.name = "Name"
	name_label.theme_type_variation = UiTokens.TYPE_BODY_MUTED
	name_label.text = stat_name
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value_label := Label.new()
	value_label.name = "Value"
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if value is float or value is int:
		value_label.text = signed(value)
		value_label.theme_type_variation = UiTokens.TYPE_STAT_UP if value > 0 else (UiTokens.TYPE_STAT_DOWN if value < 0 else UiTokens.TYPE_BODY_SM)
	else:
		value_label.text = str(value)
		value_label.theme_type_variation = UiTokens.TYPE_BODY_SM
	for label in [name_label, value_label]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(label)
	return row
