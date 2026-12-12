class_name RecipeBookScreen
extends CanvasLayer
## The recipe book (scenes/ui/recipe_book_screen.tscn): the inventions the
## player has made at the crafting bench (docs/DESIGN.md, "Crafting").
##
## The recipe_book action (B) opens and closes it anywhere the player has
## their controls; Esc closes it too. Each recipe shows the item's tinted
## icon, its name, base type, tier and stats, and the materials it uses.
## Opened from the CraftingPanel (its Recipe book button), each recipe also
## has a Make button, enabled when the pack holds its materials: it makes
## the item again with no AI call, and the book closes to show the result
## on the panel.

signal opened
signal closed

const ICON_SIZE := Vector2(56, 56)

## The world data names and icons come from; null uses the WorldData
## autoload.
var world: Node
## The player whose book this shows.
var player: Player
## The crafting panel it was opened from, or null.
var crafting_panel: CraftingPanel

var _took_controls := false
var _mouse_mode_before := Input.MOUSE_MODE_VISIBLE

@onready var _panel: Control = %Panel
@onready var _title: Label = %TitleLabel
@onready var _list: VBoxContainer = %List
@onready var _empty_label: Label = %EmptyLabel
@onready var _hint: Label = %HintLabel


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel.hide()


## Shows [param the_player]'s recipe book.
func setup(the_player: Player) -> void:
	player = the_player
	player.recipe_book.changed.connect(_on_changed)
	player.inventory.changed.connect(_on_changed)


func is_open() -> bool:
	return _panel.visible


## Opens the book. From the world ([param from_panel] null) it needs the
## player's controls, and takes them; from a CraftingPanel the recipes can
## be made. Returns false (and does nothing) when it is open already or
## cannot open.
func open(from_panel: CraftingPanel = null) -> bool:
	if is_open() or player == null:
		return false
	if from_panel == null and not player.controls_enabled:
		return false
	crafting_panel = from_panel
	_took_controls = from_panel == null
	if _took_controls:
		player.set_controls_enabled(false)
		_mouse_mode_before = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_hint.text = "Esc: back to the bench" if from_panel != null else "B or Esc: close"
	refresh()
	_panel.show()
	opened.emit()
	return true


func close() -> void:
	if not is_open():
		return
	_panel.hide()
	if _took_controls and is_instance_valid(player):
		player.set_controls_enabled(true)
		Input.mouse_mode = _mouse_mode_before
	_took_controls = false
	crafting_panel = null
	closed.emit()


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


## Rebuilds the list from the book.
func refresh() -> void:
	for child in _list.get_children():
		child.free()
	if player == null:
		return
	var book := player.recipe_book
	_title.text = "Recipe book (%d)" % book.size() if not book.is_empty() else "Recipe book"
	_empty_label.visible = book.is_empty()
	for recipe in book.recipes():
		_list.add_child(_make_row(recipe))


## The rows, one per recipe, oldest first.
func get_rows() -> Array[Node]:
	return _list.get_children()


## The Make button of the recipe for [param item_id], or null (none, or
## not opened from the bench).
func get_make_button(item_id: String) -> Button:
	var row := _list.get_node_or_null("Recipe_%s" % item_id)
	return row.get_node_or_null("Make") as Button if row != null else null


func _input(event: InputEvent) -> void:
	if is_open() and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"recipe_book"):
		return
	if is_open() and crafting_panel == null:
		close()
		get_viewport().set_input_as_handled()
	elif not is_open() and player != null and player.controls_enabled:
		open()
		get_viewport().set_input_as_handled()


func _make_row(recipe: Dictionary) -> Control:
	var item := RecipeBook.make_item(recipe)
	var row := HBoxContainer.new()
	row.name = "Recipe_%s" % recipe.item.id
	row.add_theme_constant_override(&"separation", 12)
	var icon := TextureRect.new()
	icon.name = "Icon"
	icon.custom_minimum_size = ICON_SIZE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if item != null:
		ItemVisuals.setup_icon(icon, item, _world())
		row.tooltip_text = item.tooltip_text()
	row.add_child(icon)

	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.mouse_filter = Control.MOUSE_FILTER_PASS
	var title := Label.new()
	title.name = "Name"
	title.text = str(recipe.item.name)
	title.add_theme_font_size_override(&"font_size", 19)
	title.add_theme_color_override(&"font_color", Color(1, 0.92, 0.75))
	text.add_child(title)
	var details := Label.new()
	details.name = "Details"
	var type_name := str(_world().get_base_type(str(recipe.item.base_type)).get("name", recipe.item.base_type))
	details.text = "Tier %d %s" % [int(recipe.item.tier), type_name.to_lower()]
	if item != null and item.detail_text() != "":
		details.text += "  ·  " + item.detail_text()
	details.add_theme_font_size_override(&"font_size", 15)
	text.add_child(details)
	var uses := Label.new()
	uses.name = "Uses"
	uses.text = "Uses " + RecipeBook.describe_counts(recipe.consumed, _world())
	uses.add_theme_font_size_override(&"font_size", 15)
	uses.add_theme_color_override(&"font_color", Color(0.8, 0.76, 0.68))
	uses.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(uses)
	row.add_child(text)

	if crafting_panel != null:
		var make := Button.new()
		make.name = "Make"
		make.text = "Make"
		make.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var missing := crafting_panel.get_crafter().check_choice(player.inventory, recipe.consumed)
		make.disabled = missing != "" or crafting_panel.busy
		make.tooltip_text = missing if missing != "" else "Make another %s" % recipe.item.name
		make.pressed.connect(_make.bind(recipe))
		row.add_child(make)
	return row


func _make(recipe: Dictionary) -> void:
	var panel := crafting_panel
	close()
	if panel != null:
		panel.make_recipe(recipe)


func _on_changed() -> void:
	if is_open():
		refresh()


func _world() -> Node:
	return world if world != null else get_node("/root/WorldData")
