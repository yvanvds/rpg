class_name RecipeBookScreen
extends CanvasLayer
## The recipe book (scenes/ui/recipe_book_screen.tscn): the inventions the
## player has made at the crafting bench (docs/DESIGN.md, "Crafting"), as a
## Brass & Vellum window (BvWindow "Recipe Book").
##
## On the left a BvList of the recipes: each row has the item's slot, its
## name in its rarity's colour, and its base type and materials. On the
## right the selected recipe: its item card (a BvTooltip) and the
## materials it uses, each with how many the pack holds. Up and down move
## the selection.
##
## The recipe_book action (B) opens and closes it anywhere the player has
## their controls, read only; Esc and the close knob close it too. Opened
## from the CraftingPanel (its Recipe book button), the footer has a Make
## button for the selected recipe (Enter on a row does the same), enabled
## when the pack holds its materials, else the footer says what is
## missing: it makes the item again with no AI call, and the book closes to
## show the result on the panel.

signal opened
signal closed

const TITLE := "Recipe Book"
const EMPTY_TEXT := "No recipes yet: invent something at the crafting bench."
## The list column and the detail pane.
const LIST_SIZE := Vector2(380, 440)
const DETAIL_WIDTH := 320

## The world data names and icons come from; null uses the WorldData
## autoload.
var world: Node
## The player whose book this shows.
var player: Player
## The crafting panel it was opened from, or null.
var crafting_panel: CraftingPanel

var _took_controls := false
var _mouse_mode_before := Input.MOUSE_MODE_VISIBLE
var _window: BvWindow
var _content: HBoxContainer
var _list: BvList
var _card: BvTooltip
var _materials: VBoxContainer
var _empty_label: Label
var _make: Button
## The recipes, in the list's order.
var _recipes: Array[Dictionary] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_window = BvWindow.create(TITLE)
	_window.name = "Window"
	_window.hide()
	_window.closed.connect(_on_window_closed)
	_window.primary_pressed.connect(make_selected)
	add_child(_window)

	var body := VBoxContainer.new()
	body.name = "Pages"
	_window.body.add_child(body)
	_empty_label = Label.new()
	_empty_label.name = "EmptyLabel"
	_empty_label.theme_type_variation = UiTokens.TYPE_FLAVOR
	_empty_label.text = EMPTY_TEXT
	body.add_child(_empty_label)
	_content = HBoxContainer.new()
	_content.name = "Content"
	body.add_child(_content)

	var scroll := ScrollContainer.new()
	scroll.name = "ListScroll"
	scroll.custom_minimum_size = LIST_SIZE
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content.add_child(scroll)
	_list = BvList.new()
	_list.name = "List"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.selection_changed.connect(_show_recipe)
	_list.activated.connect(_on_row_activated)
	scroll.add_child(_list)

	var detail := VBoxContainer.new()
	detail.name = "Detail"
	detail.custom_minimum_size.x = DETAIL_WIDTH
	_content.add_child(detail)
	_card = BvTooltip.new()
	_card.name = "Card"
	_card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	detail.add_child(_card)
	var heading := Label.new()
	heading.name = "MaterialsHeading"
	heading.theme_type_variation = UiTokens.TYPE_UI_LABEL
	heading.uppercase = true
	heading.text = "Materials"
	detail.add_child(heading)
	_materials = VBoxContainer.new()
	_materials.name = "Materials"
	detail.add_child(_materials)


## Shows [param the_player]'s recipe book.
func setup(the_player: Player) -> void:
	player = the_player
	player.recipe_book.changed.connect(_on_changed)
	player.inventory.changed.connect(_on_changed)


func is_open() -> bool:
	return _window.visible


## Opens the book with the first recipe selected. From the world
## ([param from_panel] null) it needs the player's controls, and takes
## them; from a CraftingPanel the recipes can be made. Returns false (and
## does nothing) when it is open already or cannot open.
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
	if crafting_panel != null:
		_make = _window.set_actions("Make")[0]
	else:
		_window.clear_actions()
		_make = null
	refresh()
	_centre_window()
	_window.open()
	if not _recipes.is_empty():
		_list.select(0, true)
	opened.emit()
	return true


## Closes the book (as the close knob and Esc do).
func close() -> void:
	if is_open():
		_window.close()


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


## Rebuilds the list from the book, keeping the selection.
func refresh() -> void:
	if player == null:
		return
	var keep := maxi(_list.selected, 0)
	var had_focus := _list.get_rows().any(func(row: BvListRow) -> bool: return row.has_focus())
	_list.clear()
	_recipes = player.recipe_book.recipes()
	_empty_label.visible = _recipes.is_empty()
	_content.visible = not _recipes.is_empty()
	for recipe in _recipes:
		var item := RecipeBook.make_item(recipe)
		var row := _list.add_row(str(recipe.item.name), _meta(recipe))
		row.name = "Recipe_%s" % recipe.item.id
		if item != null:
			row.set_item_slot(item, _world())
			row.title_rarity = ItemRarity.of(item)
	if _recipes.is_empty():
		_show_recipe(-1)
	else:
		# The list was cleared, so this shows the recipe (selection_changed).
		_list.select(mini(keep, _recipes.size() - 1), had_focus)


## The rows, one per recipe, oldest first.
func get_rows() -> Array[BvListRow]:
	return _list.get_rows()


## The recipe list.
func get_list() -> BvList:
	return _list


## The selected recipe's item card.
func get_card() -> BvTooltip:
	return _card


## The selected recipe's material rows, each with a Slot, a Name ("1 ×
## Brass cog") and a Held ("3 held") label.
func get_material_rows() -> Array[Node]:
	return _materials.get_children().filter(func(row: Node) -> bool: return not row.is_queued_for_deletion())


## The selected recipe, or an empty dictionary.
func get_selected_recipe() -> Dictionary:
	return _recipes[_list.selected] if _list.selected >= 0 and _list.selected < _recipes.size() else {}


## Selects the recipe for [param item_id]. Returns false when the book has
## none.
func select_recipe(item_id: String) -> bool:
	for i in _recipes.size():
		if str(_recipes[i].item.id) == item_id:
			_list.select(i, is_open())
			return true
	return false


## The Make button (the footer's primary action) for the selected recipe,
## or null when the book was not opened from the bench.
func get_make_button() -> Button:
	return _make if crafting_panel != null and is_instance_valid(_make) else null


## Makes the selected recipe at the bench, when its Make button is enabled.
func make_selected() -> void:
	var recipe := get_selected_recipe()
	if recipe.is_empty() or get_make_button() == null or _make.disabled:
		return
	var panel := crafting_panel
	close()
	panel.make_recipe(recipe)


func get_bv_window() -> BvWindow:
	return _window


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


## "Goggles · 1 × Brass cog, 1 × Glowmoss": the base type and the
## materials.
func _meta(recipe: Dictionary) -> String:
	var base_type := str(recipe.item.base_type)
	var type_name := str(_world().get_base_type(base_type).get("name", base_type.capitalize()))
	return "%s · %s" % [type_name, RecipeBook.describe_counts(recipe.consumed, _world())]


## Shows recipe [param index] in the detail pane (-1: none).
func _show_recipe(index: int) -> void:
	for row in _materials.get_children():
		_materials.remove_child(row)
		row.queue_free()
	if index < 0 or index >= _recipes.size():
		_card.set_item("", "")
		_update_make({})
		return
	var recipe := _recipes[index]
	var item := RecipeBook.make_item(recipe)
	if item != null:
		_card.set_game_item(item, _world())
	else:
		_card.set_item(str(recipe.item.name), "")
	for id in recipe.consumed:
		_materials.add_child(_material_row(str(id), int(recipe.consumed[id])))
	_update_make(recipe)


func _material_row(id: String, needed: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = id.to_pascal_case()
	row.theme_type_variation = UiTokens.TYPE_TIGHT_ROW
	var slot := BvSlot.new()
	slot.name = "Slot"
	slot.focus_mode = Control.FOCUS_NONE
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := Item.from_data(_world(), id)
	if material != null:
		slot.set_item(material, 1, _world())
	slot.custom_minimum_size = Vector2(BvListRow.SLOT_SIZE, BvListRow.SLOT_SIZE)
	slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slot)
	var name_label := Label.new()
	name_label.name = "Name"
	name_label.text = "%d × %s" % [needed, _world().item_name(id)]
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(name_label)
	var held := player.inventory.count_of(id)
	var held_label := Label.new()
	held_label.name = "Held"
	held_label.text = "%d held" % held
	held_label.theme_type_variation = UiTokens.TYPE_BODY_MUTED if held >= needed else UiTokens.TYPE_STAT_DOWN
	held_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(held_label)
	return row


## Enables Make when the pack holds [param recipe]'s materials, and says
## what is missing when it does not.
func _update_make(recipe: Dictionary) -> void:
	if get_make_button() == null:
		_window.set_footer_note("")
		return
	var missing := "No recipe chosen." if recipe.is_empty() \
			else crafting_panel.get_crafter().check_choice(player.inventory, recipe.consumed)
	if missing == "" and crafting_panel.busy:
		missing = "The bench is busy."
	_make.disabled = missing != ""
	_make.tooltip_text = missing if missing != "" else "Make another %s" % recipe.item.name
	_window.set_footer_note(missing)


func _on_row_activated(_index: int) -> void:
	make_selected()


func _on_window_closed() -> void:
	if _took_controls and is_instance_valid(player):
		player.set_controls_enabled(true)
		Input.mouse_mode = _mouse_mode_before
	_took_controls = false
	crafting_panel = null
	closed.emit()


func _on_changed() -> void:
	if is_open():
		refresh()


## Puts the window, at its content's size, in the middle of the screen.
func _centre_window() -> void:
	_window.reset_size()
	var screen := _window.get_viewport_rect().size
	_window.position = ((screen - _window.get_combined_minimum_size()) * 0.5).floor()


func _world() -> Node:
	return world if world != null else get_node("/root/WorldData")
