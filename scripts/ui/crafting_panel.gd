class_name CraftingPanel
extends CanvasLayer
## The crafting bench's panel (scenes/ui/crafting_panel.tscn): AI-judged
## crafting (docs/DESIGN.md, "Crafting").
##
## Using the CraftingBench opens it. The player picks how many of each
## material in the pack to use, types what they are trying to make, and
## presses Craft (or Enter). "The bench whirs and clanks…" shows while the
## AI judges; the game goes on meanwhile. The result shows the AI's flavour
## text and, on success, the item made. When the chosen materials match a
## known recipe, the panel says "You know how to make <name>" and offers to
## make it again at once, with no AI call; Craft still asks the AI, to try
## a different intent. The Recipe book button opens the RecipeBookScreen,
## whose recipes can be made from there while at the bench.
##
## While it is open the player's controls are taken, the mouse is freed and
## the game clock is paused, as in a conversation. Esc closes it. A craft
## still running when it closes still finishes; the player is then told
## what came of it with a toast (the item's "Item acquired", or "Nothing
## made").

signal opened
signal closed
## Emitted when a craft (judged or from a recipe) is done and shown.
signal craft_finished(outcome: CraftOutcome)

## The village holds one CraftingPanel in this group; the CraftingBench
## looks there.
const GROUP := &"crafting_panel"
const WORKING_TEXT := "The bench whirs and clanks…"
const ICON_SIZE := Vector2(40, 40)

## The AI provider crafting asks; null uses the `AI` autoload's.
var provider: AiProvider
## Per-request AI timeout in seconds; 0 or less uses the provider's default.
var timeout_sec := 0.0
## The world data materials come from; null uses the `WorldData` autoload.
var world: Node
## The clock to pause; null uses the `GameClock` autoload.
var clock: Node
## The player crafting; set by [method setup].
var player: Player
## The recipe book screen the Recipe book button opens.
var recipe_book_screen: RecipeBookScreen
## True while the AI is judging a craft.
var busy := false

## material id -> count chosen.
var _chosen := {}
## material id -> SpinBox.
var _spins := {}
var _crafter: Crafter
var _clock_was_paused := false
var _mouse_mode_before := Input.MOUSE_MODE_VISIBLE

@onready var _panel: Control = %Panel
@onready var _material_list: VBoxContainer = %MaterialList
@onready var _budget_label: Label = %BudgetLabel
@onready var _known_box: VBoxContainer = %KnownBox
@onready var _intent_input: LineEdit = %IntentInput
@onready var _craft_button: Button = %CraftButton
@onready var _book_button: Button = %RecipeBookButton
@onready var _status_label: Label = %StatusLabel
@onready var _result: RichTextLabel = %Result


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel.hide()
	_status_label.text = WORKING_TEXT
	_status_label.hide()
	_craft_button.pressed.connect(craft)
	_intent_input.text_submitted.connect(func(_text: String) -> void: craft())
	_book_button.pressed.connect(open_recipe_book)


## Crafts for [param the_player] from now on, with [param book_screen] as
## the recipe book.
func setup(the_player: Player, book_screen: RecipeBookScreen = null) -> void:
	player = the_player
	recipe_book_screen = book_screen
	player.inventory.changed.connect(_on_inventory_changed)
	player.recipe_book.changed.connect(_update_known)


func is_open() -> bool:
	return _panel.visible


## Opens the panel. Returns false (and does nothing) when it is open
## already, or something else has the player's controls.
func open() -> bool:
	if is_open() or player == null or not player.controls_enabled:
		return false
	var the_clock := _clock()
	if the_clock != null:
		_clock_was_paused = the_clock.paused
		the_clock.paused = true
	player.set_controls_enabled(false)
	_mouse_mode_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_chosen.clear()
	refresh()
	if not busy:
		_result.text = ""
	_panel.show()
	_intent_input.grab_focus()
	opened.emit()
	return true


## Closes the panel (and the recipe book, if opened from it). A craft
## still running finishes in the background.
func close() -> void:
	if not is_open():
		return
	if recipe_book_screen != null and recipe_book_screen.is_open():
		recipe_book_screen.close()
	_panel.hide()
	_intent_input.release_focus()
	if is_instance_valid(player):
		player.set_controls_enabled(true)
	var the_clock := _clock()
	if the_clock != null:
		the_clock.paused = _clock_was_paused
	Input.mouse_mode = _mouse_mode_before
	closed.emit()


## Rebuilds the material rows from the pack, keeping the choices that still
## fit.
func refresh() -> void:
	for child in _material_list.get_children():
		child.free()
	_spins.clear()
	if player == null:
		return
	var ids := PackedStringArray()
	for stack in player.inventory.stacks():
		var item: Item = stack.item
		if item.kind == Item.KIND_MATERIAL and not ids.has(item.id):
			ids.append(item.id)
	var chosen := {}
	for id in ids:
		var have := player.inventory.count_of(id)
		chosen[id] = mini(int(_chosen.get(id, 0)), have)
		_material_list.add_child(_make_row(player.inventory.get_item(id), have, chosen[id]))
	_chosen = chosen
	if ids.is_empty():
		var empty := Label.new()
		empty.text = "You carry no materials. Gather some round the village."
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_material_list.add_child(empty)
	_update_known()


## The materials chosen: [code]{material id: count}[/code], without zeros.
func get_chosen() -> Dictionary:
	return CraftingRules.clean_counts(_chosen)


## Chooses [param count] of [param material_id] (bounded by what the pack
## holds), as its spin box would.
func set_chosen(material_id: String, count: int) -> void:
	var spin: SpinBox = _spins.get(material_id)
	if spin == null:
		push_error("CraftingPanel: no material \"%s\" in the pack" % material_id)
		return
	spin.value = count


## Chooses nothing.
func clear_chosen() -> void:
	for id in _spins:
		_spins[id].value = 0


## What the player typed in the intent box.
func set_intent(text: String) -> void:
	_intent_input.text = text


func get_intent() -> String:
	return _intent_input.text


## Asks the AI to judge the chosen materials and intent (the Craft button).
## Ignored while a craft is running.
func craft() -> void:
	if busy or player == null:
		return
	var chosen := get_chosen()
	var intent := _intent_input.text
	busy = true
	_craft_button.disabled = true
	_status_label.show()
	_result.text = ""
	_update_known()
	var outcome: CraftOutcome = await _get_crafter().craft(player.inventory, player.recipe_book, chosen, intent)
	busy = false
	_craft_button.disabled = false
	_status_label.hide()
	if outcome.success:
		_intent_input.clear()
	_finish(outcome)


## Makes [param recipe] (from the player's RecipeBook) again, with no AI
## call. Ignored while a craft is running.
func make_recipe(recipe: Dictionary) -> CraftOutcome:
	if busy or player == null:
		return null
	var outcome := _get_crafter().craft_known(player.inventory, recipe)
	_finish(outcome)
	return outcome


## Opens the recipe book over the panel, with its recipes ready to make.
func open_recipe_book() -> bool:
	if recipe_book_screen == null or not is_open():
		return false
	return recipe_book_screen.open(self)


## The result text as plain text.
func get_result_text() -> String:
	return _result.get_parsed_text()


## The text under the material list: the power budget of the choice.
func get_budget_text() -> String:
	return _budget_label.text


## Whether the bench says it is working.
func is_working() -> bool:
	return _status_label.visible


## The "Make <name>" buttons for the known recipes of the current choice.
func get_known_buttons() -> Array[Button]:
	var result: Array[Button] = []
	for child in _known_box.get_children():
		if child is Button:
			result.append(child)
	return result


## The crafter, made on first use.
func get_crafter() -> Crafter:
	return _get_crafter()


func _input(event: InputEvent) -> void:
	if not is_open() or not event.is_action_pressed(&"ui_cancel"):
		return
	if recipe_book_screen != null and recipe_book_screen.is_open():
		return  # The book closes first.
	close()
	get_viewport().set_input_as_handled()


func _finish(outcome: CraftOutcome) -> void:
	if is_open():
		_show_outcome(outcome)
		refresh()
	elif is_instance_valid(player) and not outcome.success:
		# What was made is toasted when it goes into the pack.
		player.show_message("Nothing made", "Crafting bench", "Nothing came of your work.", BvToasts.KIND_WARNING)
	craft_finished.emit(outcome)


func _show_outcome(outcome: CraftOutcome) -> void:
	var lines := PackedStringArray()
	if outcome.flavour_text != "":
		lines.append("[i]%s[/i]" % _escape(outcome.flavour_text))
	if outcome.success:
		var item := outcome.item
		var type_name := str(_world().get_base_type(item.base_type).get("name", item.base_type)).to_lower()
		lines.append("[b]You made %s[/b] (tier %d %s)." % [_escape(item.display_name), item.tier, type_name])
		if item.detail_text() != "":
			lines.append(_escape(item.detail_text()))
		if item.description != "":
			lines.append(_escape(item.description))
		lines.append("Used: %s." % RecipeBook.describe_counts(outcome.consumed, _world()))
	elif outcome.error == "":
		lines.append("It did not work. Your materials are kept.")
	_result.text = "\n\n".join(lines)


func _make_row(item: Item, have: int, chosen: int) -> Control:
	var row := HBoxContainer.new()
	row.name = "Row_%s" % item.id
	row.tooltip_text = item.tooltip_text()
	var icon := TextureRect.new()
	icon.custom_minimum_size = ICON_SIZE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ItemVisuals.setup_icon(icon, item, _world())
	row.add_child(icon)
	var label := Label.new()
	label.text = "%s (tier %d)  ×%d" % [item.display_name, item.tier, have]
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(label)
	var spin := SpinBox.new()
	spin.name = "Count"
	spin.min_value = 0
	spin.max_value = have
	spin.step = 1
	spin.rounded = true
	spin.value = chosen
	spin.value_changed.connect(func(value: float) -> void:
		_chosen[item.id] = int(value)
		_update_known())
	row.add_child(spin)
	_spins[item.id] = spin
	return row


## Shows the budget of the choice, and the known recipes for it.
func _update_known() -> void:
	if _known_box == null:
		return
	for child in _known_box.get_children():
		child.free()
	var chosen := get_chosen()
	if chosen.is_empty():
		_budget_label.text = "Pick materials to use."
	else:
		_budget_label.text = "Power budget %d, up to tier %d." % [
				CraftingRules.power_budget(chosen, _world()), CraftingRules.highest_tier(chosen, _world())]
	if player == null or chosen.is_empty():
		return
	for recipe in player.recipe_book.find(chosen):
		var label := Label.new()
		label.text = "You know how to make %s." % recipe.item.name
		label.add_theme_color_override(&"font_color", Color(0.75, 0.95, 0.7))
		_known_box.add_child(label)
		var button := Button.new()
		button.name = "Make_%s" % recipe.item.id
		button.text = "Make %s" % recipe.item.name
		button.disabled = busy
		# Deferred: making it rebuilds these buttons, which must not be freed
		# in their own pressed signal.
		button.pressed.connect(make_recipe.bind(recipe), CONNECT_DEFERRED)
		_known_box.add_child(button)


func _on_inventory_changed() -> void:
	if is_open():
		refresh()


func _get_crafter() -> Crafter:
	var the_provider := provider if provider != null else get_node("/root/AI").provider as AiProvider
	if _crafter == null:
		_crafter = Crafter.new(_world() as Crafter.WorldDataScript, the_provider)
	_crafter.provider = the_provider
	_crafter.timeout_sec = timeout_sec
	return _crafter


func _world() -> Node:
	return world if world != null else get_node("/root/WorldData")


func _clock() -> Node:
	return clock if clock != null else get_node_or_null("/root/GameClock")


static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")
