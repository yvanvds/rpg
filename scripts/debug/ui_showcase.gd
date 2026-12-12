extends Control
## The UI showcase (scenes/debug/ui_showcase.tscn): every type style, button
## variant and state, the input fields, a scrolling list, a panel, a well, a
## tooltip card and the interface glyphs, all drawn by the default theme
## (docs/DESIGN.md, "UI"). It is the visual check against the HTML previews
## in design_system/components/. Nothing here overrides the theme.
##
## A second page (UiComponentsPage) shows the components built on the
## theme. Page Down and Page Up switch pages; run the scene with
## [code]-- --page=components[/code] to start on it.

## The button styles shown in the states grid, with a sample label.
const STATE_TYPES := [[&"Button", "Equip"], [UiTokens.TYPE_IRON_BUTTON, "Compare"], [UiTokens.TYPE_GHOST_BUTTON, "Cancel"], [UiTokens.TYPE_LIST_ROW, "The missing escapement"]]
const PAGES: Array[StringName] = [&"theme", &"components"]
const STATES: Array[StringName] = [&"normal", &"hover", &"pressed", &"disabled", &"focus"]
const QUESTS := [
	"The missing escapement", "Ash on the mill wheel", "A letter for the smith",
	"Goats in the barley", "The well-keeper's debt", "Lanterns for the festival",
	"Copper for the boiler", "The silent bell",
]

@onready var _background: ColorRect = %Background
@onready var _columns: HBoxContainer = %Columns
@onready var _states: GridContainer = %States
@onready var _glyphs: HFlowContainer = %Glyphs
@onready var _quest_rows: VBoxContainer = %QuestRows
@onready var _add_button: Button = %AddButton
@onready var _bag_slot: PanelContainer = %BagSlot
@onready var _components: UiComponentsPage = %Components
var _hint: BvKeyhint

## The page shown: "theme" or "components".
var page: StringName = &"theme":
	set(value):
		page = value if value in PAGES else PAGES[0]
		if is_node_ready():
			_show_page()


func _ready() -> void:
	_background.color = UiTokens.SURFACE_0
	for side in [SIDE_LEFT, SIDE_TOP]:
		_columns.set_offset(side, UiTokens.SPACE_7)
	for side in [SIDE_RIGHT, SIDE_BOTTOM]:
		_columns.set_offset(side, -UiTokens.SPACE_7)
	_add_button.icon = UiGlyphs.texture("plus")
	_build_states()
	_build_glyphs()
	_build_quests()
	_bag_slot.add_child(_glyph_rect("bag", UiTokens.INK_MUTED))
	_hint = BvKeyhint.create(["PgUp", "PgDn"], "Turn page")
	_hint.name = "PageHint"
	add_child(_hint)
	resized.connect(_place_hint)
	_place_hint.call_deferred()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--page="):
			page = StringName(arg.trim_prefix("--page="))
	_show_page()


## Puts the page hint in the bottom margin, right-aligned with the panels.
func _place_hint() -> void:
	var hint_size := _hint.get_combined_minimum_size()
	_hint.size = hint_size
	_hint.position = Vector2(size.x - UiTokens.SPACE_7 - hint_size.x, size.y - (UiTokens.SPACE_7 + hint_size.y) * 0.5).floor()


func _show_page() -> void:
	_columns.visible = page == &"theme"
	_components.visible = page == &"components"
	if page == &"theme":
		%EquipButton.grab_focus.call_deferred()
	else:
		_components.menu.focus_first.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var step := 0
	if event.keycode == KEY_PAGEDOWN:
		step = 1
	elif event.keycode == KEY_PAGEUP:
		step = -1
	if step != 0:
		page = PAGES[posmod(PAGES.find(page) + step, PAGES.size())]
		get_viewport().set_input_as_handled()


func _build_states() -> void:
	_states.columns = STATES.size() + 1
	_states.add_child(Control.new())
	for state in STATES:
		_states.add_child(_ui_label(state))
	for entry in STATE_TYPES:
		_states.add_child(_ui_label(String(entry[0]).capitalize()))
		for state in STATES:
			var swatch := UiStateSwatch.new()
			swatch.button_type = entry[0]
			swatch.state = state
			swatch.text = entry[1] if entry[0] != UiTokens.TYPE_LIST_ROW else "Row"
			swatch.name = "%s_%s" % [entry[0], state]
			_states.add_child(swatch)


func _build_glyphs() -> void:
	for glyph in UiGlyphs.names():
		var cell := VBoxContainer.new()
		cell.name = glyph
		var rect := _glyph_rect(glyph, UiTokens.ACCENT_TEXT)
		rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cell.add_child(rect)
		var caption := Label.new()
		caption.theme_type_variation = UiTokens.TYPE_CAPTION
		caption.text = glyph
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(caption)
		_glyphs.add_child(cell)


func _glyph_rect(glyph: String, tint: Color) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = UiGlyphs.texture(glyph)
	rect.self_modulate = tint
	rect.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return rect


func _build_quests() -> void:
	var group := ButtonGroup.new()
	for i in QUESTS.size():
		var row := Button.new()
		row.theme_type_variation = UiTokens.TYPE_LIST_ROW
		row.text = QUESTS[i]
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.toggle_mode = true
		row.button_group = group
		row.button_pressed = i == 1
		_quest_rows.add_child(row)


func _ui_label(text: String) -> Label:
	var label := Label.new()
	label.theme_type_variation = UiTokens.TYPE_UI_LABEL
	label.uppercase = true
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label
