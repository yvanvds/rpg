class_name CraftingPanel
extends CanvasLayer
## The crafting bench's panel (scenes/ui/crafting_panel.tscn): AI-judged
## crafting (docs/DESIGN.md, "Crafting"), as a Brass & Vellum window
## (BvWindow "Workbench").
##
## Using the CraftingBench opens it. On the left a BvGrid of the materials
## in the pack, as BvSlots (count and rarity, a BvTooltip each). Choosing a
## slot moves one of that material into the row of chosen-material wells on
## the right, where small iron − and + buttons set how many (up to what the
## pack holds); the grid's slot shows what is left. Under the wells, the
## power budget of the choice. Under that, the "What are you trying to
## make?" text area. The footer has the brass Craft button (or Enter in the
## text area) with the ghost Clear left of it; Craft is disabled, with the
## reason in the footer, while nothing is chosen or the intent is empty.
##
## While the AI judges, "The bench whirs and clanks…" shows with a gear and
## the thinking dots (still with reduced motion), the inputs are disabled,
## and the game goes on. The result: on success the item in a large slot
## beside its item card (a BvTooltip: name in its rarity's colour, the type
## line with the rarity, signed stats, its description in quotes), the
## AI's flavour text, "Its power was tempered by the materials." when the
## engine clamped it to the power budget, and what it used; on a failure
## the flavour text and "Your materials are untouched.". When the chosen
## materials match a known recipe, a BvList row "Make <name>" above the
## intent makes it again at once, with no AI call; Craft still asks the AI,
## to try a different intent. The Recipe book button opens the
## RecipeBookScreen, whose recipes can be made from there while at the
## bench.
##
## While it is open the player's controls are taken, the mouse is freed and
## the game clock is paused, as in a conversation. Esc and the close knob
## close it. A craft still running when it closes still finishes; the
## player is then told what came of it with a toast (the item's "Item
## acquired", or "Nothing made").

signal opened
signal closed
## Emitted when a craft (judged or from a recipe) is done and shown.
signal craft_finished(outcome: CraftOutcome)

## The village holds one CraftingPanel in this group; the CraftingBench
## looks there.
const GROUP := &"crafting_panel"
const TITLE := "Workbench"
const WORKING_TEXT := "The bench whirs and clanks…"
const INTENT_LABEL := "What are you trying to make?"
const INTENT_PLACEHOLDER := "e.g. wrap the brass cog in glowmoss and fix it to a goggle strap"
const TEMPERED_TEXT := "Its power was tempered by the materials."
const UNTOUCHED_TEXT := "Your materials are untouched."
const NO_MATERIALS_TEXT := "You carry no materials. Gather some round the village."
const NOTHING_CHOSEN_TEXT := "Choose some materials first."
const NO_INTENT_TEXT := "Describe what you are trying to make."
## The material grid's columns, and the chosen-material wells always shown.
const COLUMNS := 4
const WELLS := 4
## The right-hand column, and the room kept for the working state and the
## result so the window does not grow when they show.
const WORK_WIDTH := 640
const RESULT_HEIGHT := 270
## The intent text area's height (three lines of body text).
const INTENT_HEIGHT := 96
## The gear glyph beside the working line.
const GEAR_SIZE := 24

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
## The chosen material ids, in the order they were chosen (the wells').
var _order: Array[String] = []
## The pack's material ids, in the grid's order.
var _materials: Array[String] = []
## The known recipes offered for the current choice, in the list's order.
var _known: Array[Dictionary] = []
var _crafter: Crafter
var _clock_was_paused := false
var _mouse_mode_before := Input.MOUSE_MODE_VISIBLE

var _window: BvWindow
var _grid: BvGrid
var _empty_label: Label
var _book_button: Button
var _wells: HBoxContainer
var _budget_label: Label
var _known_list: BvList
var _intent: TextEdit
var _status: HBoxContainer
var _thinking: BvThinking
var _result: VBoxContainer
var _result_slot: BvSlot
var _card: BvTooltip
var _result_lines: VBoxContainer
var _craft_button: Button
var _clear_button: Button
var _tooltip: BvTooltip


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_window = BvWindow.create(TITLE)
	_window.name = "Window"
	_window.hide()
	_window.closed.connect(_on_window_closed)
	_window.primary_pressed.connect(craft)
	_window.safe_pressed.connect(clear)
	add_child(_window)
	var buttons := _window.set_actions("Craft", "Clear")
	_clear_button = buttons[0]
	_craft_button = buttons[1]
	_clear_button.name = "ClearButton"
	_craft_button.name = "CraftButton"

	var content := HBoxContainer.new()
	content.name = "Content"
	_window.body.add_child(content)
	content.add_child(_build_materials())
	content.add_child(_build_work())

	_tooltip = BvTooltip.new()
	_tooltip.name = "Tooltip"
	add_child(_tooltip)
	_tooltip.hide()
	_update_state()


func _build_materials() -> Control:
	var column := VBoxContainer.new()
	column.name = "Materials"
	column.add_child(_heading("MaterialsHeading", "Materials"))
	_grid = BvGrid.create(COLUMNS)
	_grid.name = "MaterialGrid"
	column.add_child(_grid)
	_empty_label = Label.new()
	_empty_label.name = "EmptyLabel"
	_empty_label.theme_type_variation = UiTokens.TYPE_FLAVOR
	_empty_label.text = NO_MATERIALS_TEXT
	_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty_label.custom_minimum_size.x = COLUMNS * BvSlot.SIZE + (COLUMNS - 1) * UiTokens.SPACE_1
	_empty_label.visible = false
	column.add_child(_empty_label)
	var spacer := Control.new()
	spacer.name = "Spacer"
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	_book_button = Button.new()
	_book_button.name = "RecipeBookButton"
	_book_button.theme_type_variation = UiTokens.TYPE_SMALL_IRON_BUTTON
	_book_button.text = "RECIPE BOOK"
	_book_button.icon = UiGlyphs.texture("scroll")
	_book_button.pressed.connect(open_recipe_book)
	column.add_child(_book_button)
	return column


func _build_work() -> Control:
	var column := VBoxContainer.new()
	column.name = "Work"
	column.custom_minimum_size.x = WORK_WIDTH
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	column.add_child(_heading("ChosenHeading", "Chosen materials"))
	_wells = HBoxContainer.new()
	_wells.name = "Wells"
	_wells.theme_type_variation = UiTokens.TYPE_TIGHT_ROW
	column.add_child(_wells)
	_budget_label = Label.new()
	_budget_label.name = "BudgetLabel"
	_budget_label.theme_type_variation = UiTokens.TYPE_BODY_MUTED
	column.add_child(_budget_label)

	_known_list = BvList.new()
	_known_list.name = "KnownList"
	_known_list.visible = false
	column.add_child(_known_list)

	var field := VBoxContainer.new()
	field.name = "IntentField"
	field.theme_type_variation = UiTokens.TYPE_FLUSH_COLUMN
	column.add_child(field)
	var label := _heading("IntentLabel", INTENT_LABEL)
	field.add_child(label)
	_intent = TextEdit.new()
	_intent.name = "IntentInput"
	_intent.placeholder_text = INTENT_PLACEHOLDER
	_intent.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_intent.tab_input_mode = false
	_intent.custom_minimum_size.y = INTENT_HEIGHT
	_intent.accessibility_name = INTENT_LABEL
	_intent.text_changed.connect(_on_intent_changed)
	_intent.gui_input.connect(_on_intent_input)
	field.add_child(_intent)

	var outcome_area := VBoxContainer.new()
	outcome_area.name = "OutcomeArea"
	outcome_area.custom_minimum_size.y = RESULT_HEIGHT
	column.add_child(outcome_area)
	_status = HBoxContainer.new()
	_status.name = "Status"
	_status.theme_type_variation = UiTokens.TYPE_TIGHT_ROW
	_status.visible = false
	outcome_area.add_child(_status)
	var gear := TextureRect.new()
	gear.name = "Gear"
	gear.texture = UiGlyphs.texture("gear")
	gear.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gear.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	gear.custom_minimum_size = Vector2(GEAR_SIZE, GEAR_SIZE)
	gear.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gear.self_modulate = UiTokens.ACCENT_TEXT
	_status.add_child(gear)
	var working := Label.new()
	working.name = "StatusLabel"
	working.theme_type_variation = UiTokens.TYPE_FLAVOR
	working.text = WORKING_TEXT
	working.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.add_child(working)
	_thinking = BvThinking.new()
	_thinking.name = "Thinking"
	_thinking.label = "The bench is working"
	_thinking.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status.add_child(_thinking)

	_result = VBoxContainer.new()
	_result.name = "Result"
	_result.visible = false
	outcome_area.add_child(_result)
	var row := HBoxContainer.new()
	row.name = "Row"
	_result.add_child(row)
	_result_slot = BvSlot.new()
	_result_slot.name = "Slot"
	_result_slot.large = true
	_result_slot.focus_mode = Control.FOCUS_NONE
	_result_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_slot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(_result_slot)
	_card = BvTooltip.new()
	_card.name = "Card"
	_card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(_card)
	_result_lines = VBoxContainer.new()
	_result_lines.name = "Lines"
	_result_lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_result_lines)
	return column


static func _heading(node_name: String, text: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.theme_type_variation = UiTokens.TYPE_UI_LABEL
	label.uppercase = true
	label.text = text
	return label


## Crafts for [param the_player] from now on, with [param book_screen] as
## the recipe book.
func setup(the_player: Player, book_screen: RecipeBookScreen = null) -> void:
	player = the_player
	recipe_book_screen = book_screen
	player.inventory.changed.connect(_on_inventory_changed)
	player.recipe_book.changed.connect(_update_state)


func is_open() -> bool:
	return _window.visible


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
	_order.clear()
	if not busy:
		_show_outcome(null)
	refresh()
	_centre_window()
	_window.open()
	# Typing first, as before; the slots are a Shift+Tab away.
	if not busy:
		_intent.grab_focus()
	opened.emit()
	return true


## Closes the panel (and the recipe book, if opened from it), as the close
## knob and Esc do. A craft still running finishes in the background.
func close() -> void:
	if is_open():
		_window.close()


## Rebuilds the material grid from the pack, keeping the choices that still
## fit.
func refresh() -> void:
	_tooltip.hide()
	var focus := _focused_slot_index()
	# Freed at once: nothing that rebuilds the grid runs in a slot's own
	# signal.
	for slot in _grid.get_slots():
		slot.free()
	_materials.clear()
	if player == null:
		_update_state()
		return
	for stack in player.inventory.stacks():
		var item: Item = stack.item
		if item.kind == Item.KIND_MATERIAL and not _materials.has(item.id):
			_materials.append(item.id)
	for id in _materials:
		var slot := BvSlot.new()
		slot.name = "Slot_%s" % id
		slot.accessibility_name = player.inventory.get_item(id).display_name
		slot.pressed.connect(choose.bind(id))
		_tooltip.bind(slot, _fill_tooltip.bind(id))
		_grid.add_child(slot)
	_empty_label.visible = _materials.is_empty()
	_grid.visible = not _materials.is_empty()
	_update_state()
	if is_open() and focus >= 0 and not _materials.is_empty():
		_grid.get_slots()[mini(focus, _materials.size() - 1)].grab_focus()


## The materials chosen: [code]{material id: count}[/code], without zeros.
func get_chosen() -> Dictionary:
	return CraftingRules.clean_counts(_chosen)


## Chooses [param count] of [param material_id] (bounded by what the pack
## holds), as the wells' − and + buttons would.
func set_chosen(material_id: String, count: int) -> void:
	if not _materials.has(material_id):
		push_error("CraftingPanel: no material \"%s\" in the pack" % material_id)
		return
	count = clampi(count, 0, player.inventory.count_of(material_id))
	if count == 0:
		_chosen.erase(material_id)
		_order.erase(material_id)
	else:
		_chosen[material_id] = count
		if not _order.has(material_id):
			_order.append(material_id)
	_update_state()


## Moves one more [param material_id] into the wells (its slot in the grid
## does this), when the pack holds more.
func choose(material_id: String) -> void:
	if busy:
		return
	set_chosen(material_id, int(_chosen.get(material_id, 0)) + 1)


## Chooses nothing.
func clear_chosen() -> void:
	_chosen.clear()
	_order.clear()
	_update_state()


## Chooses nothing and empties the intent (the Clear button).
func clear() -> void:
	if busy:
		return
	_intent.text = ""
	clear_chosen()


## What the player typed in the intent box.
func set_intent(text: String) -> void:
	_intent.text = text.left(Crafter.INTENT_MAX)
	_update_state()


func get_intent() -> String:
	return _intent.text


## Why Craft cannot be pressed now (nothing chosen, no intent), or "".
func craft_blocker() -> String:
	if get_chosen().is_empty():
		return NOTHING_CHOSEN_TEXT
	if _intent.text.strip_edges() == "":
		return NO_INTENT_TEXT
	return ""


## Asks the AI to judge the chosen materials and intent (the Craft button,
## or Enter in the intent box). Ignored while a craft is running, or while
## Craft is disabled.
func craft() -> void:
	if busy or player == null or craft_blocker() != "":
		return
	var chosen := get_chosen()
	var intent := _intent.text
	busy = true
	_show_outcome(null)
	_update_state()
	var outcome: CraftOutcome = await _get_crafter().craft(player.inventory, player.recipe_book, chosen, intent)
	busy = false
	if outcome.success:
		_intent.text = ""
	_update_state()
	_finish(outcome)


## Makes [param recipe] (from the player's RecipeBook) again, with no AI
## call. Ignored while a craft is running.
func make_recipe(recipe: Dictionary) -> CraftOutcome:
	if busy or player == null:
		return null
	var outcome := _get_crafter().craft_known(player.inventory, recipe)
	_finish(outcome)
	return outcome


## Makes the known recipe in row [param index] of the "Make <name>" list.
func make_known(index: int) -> CraftOutcome:
	if index < 0 or index >= _known.size():
		return null
	return make_recipe(_known[index])


## Opens the recipe book over the panel, with its recipes ready to make.
func open_recipe_book() -> bool:
	if recipe_book_screen == null or not is_open():
		return false
	_tooltip.hide()
	return recipe_book_screen.open(self)


## The result as plain text, top to bottom: the flavour text, the item
## card, the notes under it.
func get_result_text() -> String:
	if not _result.visible:
		return ""
	var parts := PackedStringArray()
	for label in _result_lines.get_children():
		if label is Label and label.visible and not label.is_queued_for_deletion():
			parts.append(label.text)
	if _card.visible:
		parts.insert(mini(1, parts.size()), _card.get_text())
	return "\n".join(parts)


## The line under the wells: the power budget of the choice.
func get_budget_text() -> String:
	return _budget_label.text


## Whether the bench says it is working.
func is_working() -> bool:
	return _status.visible


## The working line's gear, words and thinking dots.
func get_status() -> HBoxContainer:
	return _status


func get_thinking() -> BvThinking:
	return _thinking


## The material slots, in the pack's order.
func get_material_slots() -> Array[BvSlot]:
	return _grid.get_slots()


## The material ids of the grid's slots, in order.
func get_material_ids() -> Array[String]:
	return _materials.duplicate()


## The chosen-material wells, left to right: each has a Slot and, when it
## holds something, Less and More buttons (in Buttons).
func get_wells() -> Array[Control]:
	var result: Array[Control] = []
	for well in _wells.get_children():
		if not well.is_queued_for_deletion():
			result.append(well)
	return result


## The material id in [param well] (one of [method get_wells]), or "".
static func get_well_material(well: Control) -> String:
	return str(well.get_meta(&"material_id", ""))


## The "Make <name>" rows for the known recipes of the current choice.
func get_known_rows() -> Array[BvListRow]:
	return _known_list.get_rows()


func get_intent_input() -> TextEdit:
	return _intent


func get_craft_button() -> Button:
	return _craft_button


func get_clear_button() -> Button:
	return _clear_button


func get_recipe_book_button() -> Button:
	return _book_button


## The result: the item's large slot and card, and the lines beside them.
func get_result() -> VBoxContainer:
	return _result


func get_result_slot() -> BvSlot:
	return _result_slot


func get_card() -> BvTooltip:
	return _card


## The card shown for the hovered or focused material slot.
func get_tooltip() -> BvTooltip:
	return _tooltip


func get_bv_window() -> BvWindow:
	return _window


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


## Shows [param outcome] under the intent; null shows nothing.
func _show_outcome(outcome: CraftOutcome) -> void:
	for child in _result_lines.get_children():
		_result_lines.remove_child(child)
		child.queue_free()
	_result.visible = outcome != null
	if outcome == null:
		return
	if outcome.flavour_text != "":
		_result_lines.add_child(_line("Flavour", outcome.flavour_text, UiTokens.TYPE_FLAVOR))
	var made := outcome.success and outcome.item != null
	_result_slot.visible = made
	_card.visible = made
	if made:
		_result_slot.set_item(outcome.item, 1, _world())
		_card.set_game_item(outcome.item, _world())
		if outcome.clamped:
			_result_lines.add_child(_line("Tempered", TEMPERED_TEXT, UiTokens.TYPE_BODY))
		_result_lines.add_child(_line("Used", "Used %s." % RecipeBook.describe_counts(outcome.consumed, _world()),
				UiTokens.TYPE_BODY_MUTED))
	elif not outcome.flavour_text.contains("untouched"):
		_result_lines.add_child(_line("Untouched", UNTOUCHED_TEXT, UiTokens.TYPE_BODY))


func _line(node_name: String, text: String, type: StringName) -> Label:
	var label := Label.new()
	label.name = node_name
	label.theme_type_variation = type
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


## Brings the grid's counts, the wells, the budget, the known recipes, the
## working line and the footer up to date with the choice.
func _update_state() -> void:
	if _window == null:
		return
	_fit_choice()
	var chosen := get_chosen()
	var slots := _grid.get_slots()
	for i in mini(slots.size(), _materials.size()):
		var id := _materials[i]
		var left := player.inventory.count_of(id) - int(_chosen.get(id, 0)) if player != null else 0
		if left > 0:
			slots[i].set_item(player.inventory.get_item(id), left, _world())
		else:
			slots[i].clear()
		slots[i].disabled = busy or left <= 0
	_update_wells()
	if chosen.is_empty():
		_budget_label.text = "Nothing chosen yet."
	else:
		_budget_label.text = "Power budget %d, up to tier %d." % [
				CraftingRules.power_budget(chosen, _world()), CraftingRules.highest_tier(chosen, _world())]
	_rebuild_known(chosen)
	_intent.editable = not busy
	_book_button.disabled = busy
	_status.visible = busy
	var blocker := craft_blocker()
	_craft_button.disabled = busy or blocker != ""
	_craft_button.tooltip_text = blocker
	_clear_button.disabled = busy or (chosen.is_empty() and _intent.text == "")
	_window.set_footer_note("" if busy else blocker)
	if recipe_book_screen != null and recipe_book_screen.is_open():
		recipe_book_screen.refresh()


## Keeps the choice to what the pack holds.
func _fit_choice() -> void:
	for id in _chosen.keys():
		var count := mini(int(_chosen[id]), player.inventory.count_of(id)) if player != null else 0
		if count <= 0:
			_chosen.erase(id)
			_order.erase(id)
		else:
			_chosen[id] = count


## The wells: one per chosen material, in the order chosen, then empty
## ones up to [constant WELLS]. They are updated in place, so a − or +
## button keeps the focus (the other one when it is disabled now); when
## its material left the wells, its slot in the grid takes it.
func _update_wells() -> void:
	var focus_owner := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var focus_well := -1
	var focus_id := ""
	var wells := get_wells()
	for i in wells.size():
		if focus_owner != null and wells[i].is_ancestor_of(focus_owner):
			focus_well = i
			focus_id = str(wells[i].get_meta(&"material_id", ""))
	var needed := maxi(WELLS, _order.size())
	while wells.size() < needed:
		var well := _make_well(wells.size())
		_wells.add_child(well)
		# As wide as its − and +, shown or not, so the wells stay in step.
		well.custom_minimum_size.x = well.get_node("Buttons").get_combined_minimum_size().x
		wells.append(well)
	while wells.size() > needed:
		var extra: Node = wells.pop_back()
		_wells.remove_child(extra)
		extra.queue_free()  # Its own − may be what removed it.
	for i in wells.size():
		_fill_well(wells[i], _order[i] if i < _order.size() else "")
	if focus_id == "" or focus_owner == null:
		return
	if focus_owner.is_visible_in_tree() and not (focus_owner as Button).disabled \
			and focus_well < wells.size() and wells[focus_well].get_meta(&"material_id", "") == focus_id:
		return
	var at := _order.find(focus_id)
	if at >= 0:
		for button_name in ["More", "Less"]:
			var button := wells[at].get_node("Buttons/" + button_name) as Button
			if not button.disabled:
				button.grab_focus()
				return
	at = _materials.find(focus_id)
	if at >= 0 and at < _grid.get_slots().size():
		_grid.get_slots()[at].grab_focus()


## Well [param index]: a slot over a − and a + button.
func _make_well(index: int) -> VBoxContainer:
	var well := VBoxContainer.new()
	well.name = "Well%d" % index
	var slot := BvSlot.new()
	slot.name = "Slot"
	slot.focus_mode = Control.FOCUS_NONE
	slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_tooltip.bind(slot, _fill_well_tooltip.bind(well))
	well.add_child(slot)
	var buttons := HBoxContainer.new()
	buttons.name = "Buttons"
	buttons.theme_type_variation = UiTokens.TYPE_TIGHT_ROW
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.custom_minimum_size.y = UiTokens.SPACE_6
	well.add_child(buttons)
	var less := _step_button("Less", "minus")
	less.pressed.connect(_step.bind(well, -1))
	buttons.add_child(less)
	var more := _step_button("More", "plus")
	more.pressed.connect(_step.bind(well, 1))
	buttons.add_child(more)
	return well


## Shows [param id] in [param well] ("" makes it a clear, empty well).
func _fill_well(well: Control, id: String) -> void:
	well.set_meta(&"material_id", id)
	var slot := well.get_node("Slot") as BvSlot
	var less := well.get_node("Buttons/Less") as Button
	var more := well.get_node("Buttons/More") as Button
	less.visible = id != ""
	more.visible = id != ""
	if id == "":
		slot.clear()
		slot.accessibility_name = "Empty well"
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return
	var item := player.inventory.get_item(id)
	var count := int(_chosen[id])
	slot.set_item(item, count, _world())
	slot.accessibility_name = "%d × %s" % [count, item.display_name]
	slot.mouse_filter = Control.MOUSE_FILTER_STOP
	less.disabled = busy
	less.tooltip_text = "One fewer %s" % item.display_name
	less.accessibility_name = less.tooltip_text
	more.disabled = busy or count >= player.inventory.count_of(id)
	more.tooltip_text = "One more %s" % item.display_name
	more.accessibility_name = more.tooltip_text


## The − or + of [param well]: one fewer or one more of its material.
func _step(well: Control, delta: int) -> void:
	var id := str(well.get_meta(&"material_id", ""))
	if id != "" and not busy:
		set_chosen(id, int(_chosen.get(id, 0)) + delta)


func _fill_well_tooltip(tip: BvTooltip, well: Control) -> void:
	_fill_tooltip(tip, str(well.get_meta(&"material_id", "")))


func _step_button(node_name: String, glyph: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.theme_type_variation = UiTokens.TYPE_SMALL_IRON_BUTTON
	button.icon = UiGlyphs.texture(glyph)
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return button


## The "Make <name>" rows for the recipes the choice matches.
func _rebuild_known(chosen: Dictionary) -> void:
	var known: Array[Dictionary] = []
	if player != null and not chosen.is_empty():
		known.assign(player.recipe_book.find(chosen))
	if known == _known and _known_list.get_rows().size() == _known.size():
		for row in _known_list.get_rows():
			row.disabled = busy
		return
	_known_list.clear()
	_known = known
	for i in _known.size():
		var recipe := _known[i]
		var row := _known_list.add_row("Make %s" % recipe.item.name, "A recipe you know: no waiting on the bench.")
		row.name = "Make_%s" % recipe.item.id
		var item := RecipeBook.make_item(recipe)
		if item != null:
			row.set_item_slot(item, _world())
			row.title_rarity = ItemRarity.of(item)
		row.disabled = busy
		row.gui_input.connect(_on_known_row_input.bind(i))
	_known_list.visible = not _known.is_empty()


func _on_known_row_input(event: InputEvent, index: int) -> void:
	if busy:
		return
	var mouse: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and not event.double_click
	if mouse or event.is_action_pressed(&"ui_accept"):
		# Deferred: making it rebuilds the rows, which must not be freed in
		# their own input.
		make_known.call_deferred(index)


## Enter crafts; Shift+Enter is a new line.
func _on_intent_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.shift_pressed:
		return
	if key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
		_intent.accept_event()
		craft()


func _on_intent_changed() -> void:
	if _intent.text.length() > Crafter.INTENT_MAX:
		_intent.text = _intent.text.left(Crafter.INTENT_MAX)
		_intent.set_caret_line(_intent.get_line_count() - 1)
		_intent.set_caret_column(_intent.get_line(_intent.get_line_count() - 1).length())
	_update_state()


func _fill_tooltip(tip: BvTooltip, id: String) -> void:
	var item := player.inventory.get_item(id) if player != null and id != "" else null
	if item != null:
		tip.set_game_item(item, _world())


func _focused_slot_index() -> int:
	if not is_inside_tree():
		return -1
	var focus_owner := get_viewport().gui_get_focus_owner()
	return _grid.get_slots().find(focus_owner) if focus_owner is BvSlot else -1


func _on_window_closed() -> void:
	_tooltip.hide()
	if recipe_book_screen != null and recipe_book_screen.is_open():
		recipe_book_screen.close()
	if is_instance_valid(player):
		player.set_controls_enabled(true)
	var the_clock := _clock()
	if the_clock != null:
		the_clock.paused = _clock_was_paused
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
