class_name CharacterCreator
extends Control
## The character creator (scenes/ui/character_creator.tscn;
## docs/design/player-character.md), between the main menu's New game and the
## village.
##
## Behind it a 3D preview of the character on a turntable, in the shared
## world environment: drag to turn it, scroll to zoom from the full body to
## a close-up of the face, and the view bar under it picks the light (day or
## evening, through a SunCycle on a clock of its own) and jumps to the body
## or the face. The character stands in the middle of the screen's left
## part; on the right a BvWindow, "Create Character", with tabs:
## - Origin: the name and the race (human, elf, dwarf, gnome, goblin);
## - Body and Face: one slider per entry in data/characters/sliders.json, in
##   their groups (the face in sub-groups: brows, eyes, nose…), each group
##   with Random and Reset. Only the sliders the race has show, each over
##   the race's range; the full range is allowed: no guard rails. At the top of
##   Body is the underwear: the set and its colour (UnderwearSets, #300), any for anybody; until the player
##   picks a set it is the one that is usual for the race. And whether its top is on (#373). Under Automatic it follows
##   the body, live: on when it has a bust (CharacterBust). On and Off stay as they are, whatever
##   the sliders, Randomise and Reset do;
## - Skin: age, freckles and moles, scars and body hair, sliders like those;
## - Hair: a hairstyle and a beard (HairStyle), each picked from a list
##   with "None" first, with Random and Reset; any race may have any;
## - Colours: skin, eyes, hair (the hairstyle's and the beard's) and body
##   hair, each a colour picker and a row of swatches, with Random and Reset. The
##   skin's swatches are the race's (#384).
##   The body hair is as the hair until it gets a colour of its own.
## Under the tabs, Randomise all and Reset all. Reset goes back to the
## race's preset (and the default colours, and no hair or beard). Every change shapes the live,
## blend-shaped preview at once (CharacterAppearance.apply); nothing is
## baked here.
##
## Picking a race keeps as much of the look as the new race allows
## (CharacterAppearance.set_race), unless the look is still the old race's
## preset: then the new race's preset comes in, so the first pick of a race
## shows that race.
##
## Back (the footer's safe action, the close knob or Esc) returns to the
## main menu and creates nothing: the save on disk is left alone. Confirm,
## once the character has a name, starts a new game in a game session
## (SaveSystem.new_game) with the name in the "player" section, the look
## in the "appearance" section and the underwear in "equipment", and opens the village, where the player is
## baked to it.

## Emitted when Confirm starts the game.
signal confirmed
## Emitted when Back returns to the main menu.
signal backed_out
## The appearance changed (a slider, a colour, the race, Random or Reset).
signal appearance_changed

const TITLE := "Create Character"
## The tabs.
const ORIGIN := 0
const BODY := 1
const FACE := 2
const SKIN := 3
const HAIR := 4
const COLOURS := 5
const TAB_TITLES: Array[String] = ["Origin", "Body", "Face", "Skin", "Hair", "Colours"]
## The tabs that hold slider groups, and what the ids of their groups begin with.
const SLIDER_TABS := {BODY: "body", FACE: "face", SKIN: "skin"}
## The colours, as CharacterAppearance.get_color and set_color name them.
const COLOR_KINDS: Array[String] = ["skin", "eye", "hair", "body_hair"]
const ANY_COLOR := "Any colour"
const COLOR_LABELS := {"skin": "Skin", "eye": "Eyes", "hair": "Hair", "body_hair": "Body hair"}
const AS_HAIR := "As the hair"
## The hair pickers: HairStyle's kinds, their headings, and the row for
## none.
const HAIR_KINDS: Array[String] = ["hair", "beard"]
const HAIR_LABELS := {"hair": "Hairstyle", "beard": "Beard"}
const NO_HAIR := "None"
## The choices for the underwear's top.
const TOP_AUTOMATIC := "Automatic"
const TOP_ON := "On"
const TOP_OFF := "Off"
const TOP_CHOICES: Array[String] = [TOP_AUTOMATIC, TOP_ON, TOP_OFF]
const TOP_NOTE := "Automatic puts the top on a body with a bust. In the game you can always change it."
## The colour of a set that was not dyed.
const AS_MADE := "As it comes"
## The light presets: the hour the preview's sun stands at.
const LIGHTS := {"Day": 12.5, "Evening": 18.6}
const DEFAULT_LIGHT := "Day"
const NAME_MAX_LENGTH := 32
const NAME_PLACEHOLDER := "e.g. Wren Ashdown"
const NO_NAME := "Name your character to begin."
const MAIN_MENU_SCENE := "res://scenes/ui/main_menu.tscn"

const WINDOW_WIDTH := 640
## Width of a slider's label, and of its value after it.
const LABEL_WIDTH := 190
const VALUE_WIDTH := 56
const SWATCH_SIZE := 36
const PICKER_SIZE := Vector2(96, 40)
## A slider's step (and the keyboard's): a hundredth of a shape slider's
## unit, and half that for the head size's scale.
const SHAPE_STEP := 0.01
const BONE_STEP := 0.005

## The turntable: radians per pixel dragged, and the start angle.
const TURN_PER_PIXEL := 0.01
const START_YAW := 0.35
## Zoom 0 frames the whole body, 1 the face. One wheel notch moves it this
## much; the camera eases to it.
const ZOOM_STEP := 0.1
const ZOOM_EASE := 10.0
## The face close-up: how far above the head bone the face's middle is
## (times the head size), how far the camera stands from it, and how far
## below it, to look up into a face the idle pose tilts down.
const FACE_ABOVE_HEAD_BONE := 0.0
const FACE_DISTANCE := 0.95
const FACE_CAMERA_DROP := 0.12
## How far the top of the head is above the head bone, times the head size.
const HEAD_TOP_ABOVE_BONE := 0.21
## The full body is framed with this much room above and below, as a
## share of its height.
const BODY_MARGIN := 0.12
## How quickly the full-body framing follows the idle's sway. The face
## close-up doesn't ease: it follows the posed head bone on every frame, so
## the face stays still on screen. A new shape snaps both (apply).
const FRAME_EASE := 4.0

## Starts the game; replaces the creator with MainMenu.GAME_SCENE when not
## valid. Tests set it to build the game in their own tree.
var game_starter := Callable()
## Goes back; replaces the creator with [constant MAIN_MENU_SCENE] when not
## valid. Tests replace it.
var back_handler := Callable()
## The look being made.
var appearance := CharacterAppearance.preset(CharacterAppearance.DEFAULT_RACE)
## The random numbers Random and Randomise all draw.
var rng := RandomNumberGenerator.new()
## The preview's zoom, 0 (body) to 1 (face), and the turntable's angle.
var zoom := 0.0
var yaw := START_YAW
## Whether the underwear's top is on: one of [constant TOP_CHOICES].
var top_choice := TOP_AUTOMATIC
## The set of underwear the player picked ("" for none: it is the race's usual one), and its dye, a Color (null: as it
## comes).
var underwear_choice := ""
var underwear_dye: Variant = null
## The light preset showing.
var light := DEFAULT_LIGHT

## Slider id -> its HSlider, and its value label.
var slider_controls := {}
var _value_labels := {}
## Race id -> its button.
var race_buttons := {}
## The row with the skin's swatches, and the colours in it.
var _skin_swatches: Container
var _skins_offered := PackedColorArray()
## Colour kind -> its ColorPickerButton.
var color_pickers := {}
## In the Colours tab: pressed while the body hair is as the hair.
var as_hair_button: Button
## Hair kind ("hair", "beard") -> its BvList, and the style id of each of
## its rows ("" for None, first).
var hair_lists := {}
var hair_choices := {}
## Top choice -> its button.
var top_buttons := {}
## The list of the sets of underwear, its colour picker, and the button that is pressed while it has no dye.
var underwear_picker: OptionButton
var underwear_color_picker: ColorPickerButton
var as_made_button: Button
## Light name -> its button.
var light_buttons := {}
var name_edit: LineEdit
var confirm_button: Button
var back_button: Button
var randomize_all_button: Button
var reset_all_button: Button
var tabs: BvTabs
## The window.
var window: BvWindow

var _shown_zoom := 0.0
var _dragging := false
var _updating := false
## Whether a slider is held, and whether the body last counted as one with a bust.
var _sliding := false
var _has_bust := true
## Slider group id -> its section (heading, buttons and rows).
var _group_sections := {}
var _clock := PreviewClock.new()
## Where the camera looks for the body and the face, and from how far.
var _body_target := Vector3.ZERO
var _body_distance := 4.0
var _face_target := Vector3.ZERO

@onready var preview: SubViewportContainer = %Preview
@onready var model: Node3D = %BaseBody
@onready var turntable: Node3D = %Turntable
@onready var camera: Camera3D = %Camera3D
@onready var sun_cycle: SunCycle = %SunCycle
@onready var view_bar: HBoxContainer = %ViewBar
@onready var _ui: Control = %Ui


## A stand-in for the GameClock: the hour the preview's sun stands at.
class PreviewClock extends Node:
	var hour := 12.0


func _ready() -> void:
	# Frame after the idle has posed the skeleton for this frame (the
	# AnimationPlayer is a child, so it would otherwise run after us), so
	# the close-up follows the head with no frame of lag.
	process_priority = 1
	rng.randomize()
	_clock.name = "PreviewClock"
	add_child(_clock)
	sun_cycle.clock = _clock
	preview.gui_input.connect(_on_preview_input)
	_build_view_bar()
	_build_window()
	CharacterAnimations.play(CharacterAnimations.find_player(model), &"idle")
	set_light(DEFAULT_LIGHT)
	_sync_controls()
	apply()
	_shown_zoom = zoom
	_frame(0.0, true)
	_place_camera()
	window.open()
	name_edit.grab_focus()


func _process(delta: float) -> void:
	if not is_equal_approx(_shown_zoom, zoom):
		_shown_zoom = lerpf(_shown_zoom, zoom, 1.0 - exp(-ZOOM_EASE * delta))
		if absf(_shown_zoom - zoom) < 0.001:
			_shown_zoom = zoom
	turntable.rotation.y = yaw
	_frame(delta)
	_place_camera()


# ---------------------------------------------------------------- the look

## Sets slider [param id] to [param value]. Returns why it cannot, or "".
func set_slider(id: String, value: float) -> String:
	var problem := appearance.set_value(id, value)
	if problem == "":
		_sync_controls()
		apply()
	return problem


## Picks race [param race_id]: the look moves into its ranges, or becomes
## its preset if it was still the old race's preset. Returns why it cannot,
## or "".
func set_race(race_id: String) -> String:
	if not appearance.races.has_race(race_id):
		return "unknown race \"%s\"" % race_id
	if race_id != appearance.race:
		if appearance.is_preset():
			var looks := CharacterAppearance.preset(race_id)
			var skins_differ := appearance.races.skins_of(race_id) != appearance.races.skins_of(appearance.race)
			for kind in COLOR_KINDS:
				if (kind != "body_hair" or appearance.own_body_hair_color) and (kind != "skin" or not skins_differ):
					looks.set_color(kind, appearance.get_color(kind))
			looks.hair = appearance.hair
			looks.beard = appearance.beard
			appearance = looks
		else:
			appearance.set_race(race_id)
	_sync_controls()
	apply()
	return ""


## Sets colour [param kind] (one of [constant COLOR_KINDS]).
func set_color(kind: String, color: Color) -> void:
	appearance.set_color(kind, color)
	_sync_controls()
	apply()


## Gives the body hair the colour of the hair, whatever that becomes.
func reset_body_hair_color() -> void:
	appearance.reset_body_hair_color()
	_sync_controls()
	apply()


## Puts on hairstyle (kind "hair") or beard (kind "beard")
## [param style_id], or none with "". Returns why it cannot (an unknown
## style), or "".
func set_hair(kind: String, style_id: String) -> String:
	if not kind in HAIR_KINDS:
		return "unknown kind \"%s\"" % kind
	if style_id != "" and not HairStyle.exists(style_id, kind):
		return "no %s \"%s\"" % [HAIR_LABELS[kind].to_lower(), style_id]
	if kind == "hair":
		appearance.hair = HairStyle.canonical_id(style_id)
	else:
		appearance.beard = HairStyle.canonical_id(style_id)
	_sync_controls()
	apply()
	return ""


## A random hairstyle, and a beard or none.
func randomize_hair() -> void:
	appearance.randomize_hair(rng)
	_sync_controls()
	apply()


## No hairstyle and no beard.
func reset_hair() -> void:
	appearance.reset_hair()
	_sync_controls()
	apply()


## Chooses whether the underwear's top is on: one of [constant TOP_CHOICES].
func set_top(choice: String) -> void:
	if not choice in TOP_CHOICES:
		return
	top_choice = choice
	_sync_controls()
	_show_underwear()


## Picks the set of underwear [param set_id] (UnderwearSets). Returns why it cannot, or "".
func set_underwear(set_id: String) -> String:
	if UnderwearSets.find(set_id).is_empty():
		return "no underwear \"%s\"" % set_id
	underwear_choice = set_id
	_sync_controls()
	_show_underwear()
	return ""


## Dyes the underwear [param dye], a Color; null leaves it as it comes.
func set_underwear_dye(dye: Variant) -> void:
	underwear_dye = dye
	_sync_controls()
	_show_underwear()


## The id of the set of underwear the character starts with.
func get_underwear() -> String:
	return underwear_choice if underwear_choice != "" else UnderwearSets.usual(appearance.race)


## Whether the character starts with the top on.
func wears_top() -> bool:
	return _has_bust if top_choice == TOP_AUTOMATIC else top_choice == TOP_ON


## Random values for the sliders of [param group] (a slider group id such as
## "body" or "face/nose", "face" for every face group), or for every slider,
## every colour, the hairstyle and the beard when "".
func randomize_group(group := "") -> void:
	appearance.randomize_sliders(rng, group)
	if group == "":
		appearance.randomize_colors(rng)
		appearance.randomize_hair(rng)
	_sync_controls()
	apply()


## Random colours.
func randomize_colors() -> void:
	appearance.randomize_colors(rng)
	_sync_controls()
	apply()


## Puts the sliders of [param group] back at the race's preset; when "",
## every slider, the colours, and no hairstyle or beard.
func reset_group(group := "") -> void:
	appearance.reset_sliders(group)
	if group == "":
		appearance.reset_colors()
		appearance.reset_hair()
	_sync_controls()
	apply()


## The default colours.
func reset_colors() -> void:
	appearance.reset_colors()
	_sync_controls()
	apply()


## Shapes the preview to the appearance and frames it again, at once: the
## camera never lags a new shape.
func apply() -> void:
	appearance.apply(model)
	_show_underwear()
	if is_node_ready():
		_frame(0.0, true)
		_place_camera()
	appearance_changed.emit()


## Puts the underwear on the preview, its top only if it is on. While a slider is held the top doesn't go on and off
## round the limit; once it is let go, only the shape counts.
func _show_underwear() -> void:
	_has_bust = CharacterBust.still_has_bust(appearance, _has_bust) if _sliding else CharacterBust.has_bust(appearance)
	var world := get_node("/root/WorldData")
	var chosen := UnderwearSets.items(get_underwear(), world, underwear_dye)
	for slot: String in chosen:
		var piece := ItemVisuals.gear_piece(chosen[slot], world)
		if slot == Equipment.TOP_SLOT and not wears_top():
			CharacterGear.take_off(model, slot)
		elif CharacterGear.worn(model).get(slot) != piece:
			CharacterGear.wear(model, piece, chosen[slot].gear_tints())
		else:
			CharacterGear.set_tints(model, slot, chosen[slot].gear_tints())


# ---------------------------------------------------------------- the view

## Lights the preview with preset [param light_name] (a key of
## [constant LIGHTS]).
func set_light(light_name: String) -> void:
	if not LIGHTS.has(light_name):
		return
	light = light_name
	_clock.hour = LIGHTS[light_name]
	sun_cycle.update()
	for key: String in light_buttons:
		light_buttons[key].set_pressed_no_signal(key == light_name)


## Zooms the preview to [param amount] (0 the body, 1 the face); with
## [param instant] the camera jumps there instead of easing.
func set_zoom(amount: float, instant := false) -> void:
	zoom = clampf(amount, 0.0, 1.0)
	if instant:
		_shown_zoom = zoom
		_frame(0.0, true)
		_place_camera()


## Turns the turntable to [param angle] radians.
func set_yaw(angle: float) -> void:
	yaw = wrapf(angle, -PI, PI)
	turntable.rotation.y = yaw


# ---------------------------------------------------------------- start or back

## The character's name, as it will be saved.
func get_character_name() -> String:
	return name_edit.text.strip_edges()


## Why Confirm cannot start the game yet, or "".
func confirm_problem() -> String:
	return NO_NAME if get_character_name() == "" else ""


## What the new game starts from: world.json sections, the "player" with the
## name, the "appearance", the "clock" at its first morning, and the "equipment", the underwear. A top that is not on is in the pack ("inventory"), so
## that the player can still put it on.
func start_state() -> Dictionary:
	var world := get_node("/root/WorldData")
	var worn := Equipment.new(world)
	var chosen := UnderwearSets.items(get_underwear(), world, underwear_dye)
	worn.wear_underwear(wears_top(), chosen)
	var state := {"clock": get_node("/root/GameClock").start_state(), "player": {"name": get_character_name()}, "appearance": appearance.to_dict(), "equipment": worn.to_dict()}
	if not wears_top():
		var pack := Inventory.new()
		pack.add(chosen[Equipment.TOP_SLOT], 1, false)
		state.inventory = pack.to_dict()
	return state


## Starts a new game with this character. Returns false (and does nothing)
## while [method confirm_problem] says why not.
func confirm() -> bool:
	if confirm_problem() != "":
		_update_confirm()
		return false
	var save_system := get_node("/root/SaveSystem")
	save_system.new_game(start_state())
	save_system.begin_session()
	confirmed.emit()
	if game_starter.is_valid():
		game_starter.call()
	else:
		get_tree().change_scene_to_file(MainMenu.GAME_SCENE)
	return true


## Returns to the main menu; nothing is created and the save is left alone.
func back() -> void:
	backed_out.emit()
	if back_handler.is_valid():
		back_handler.call()
	else:
		get_tree().change_scene_to_file(MAIN_MENU_SCENE)


# ---------------------------------------------------------------- building

func _build_view_bar() -> void:
	var group := ButtonGroup.new()
	for light_name: String in LIGHTS:
		var button := Button.new()
		button.name = light_name
		button.text = light_name.to_upper()
		button.theme_type_variation = UiTokens.TYPE_SMALL_IRON_BUTTON
		button.toggle_mode = true
		button.button_group = group
		button.pressed.connect(set_light.bind(light_name))
		view_bar.add_child(button)
		light_buttons[light_name] = button
	view_bar.add_child(_spacer())
	for view: Array in [["Body", 0.0], ["Face", 1.0]]:
		var button := Button.new()
		button.name = view[0]
		button.text = String(view[0]).to_upper()
		button.theme_type_variation = UiTokens.TYPE_SMALL_IRON_BUTTON
		button.pressed.connect(set_zoom.bind(view[1]))
		view_bar.add_child(button)
	view_bar.add_child(_spacer())
	var hint := Label.new()
	hint.name = "Hint"
	hint.text = "Drag to turn · scroll to zoom"
	hint.theme_type_variation = UiTokens.TYPE_PROMPT_NAME
	view_bar.add_child(hint)


func _spacer() -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size.x = UiTokens.SPACE_5
	return spacer


func _build_window() -> void:
	window = BvWindow.create(TITLE)
	window.name = "Window"
	window.anchor_left = 1.0
	window.anchor_right = 1.0
	window.anchor_bottom = 1.0
	window.offset_left = -WINDOW_WIDTH - UiTokens.SPACE_6
	window.offset_top = UiTokens.SPACE_6
	window.offset_right = -UiTokens.SPACE_6
	window.offset_bottom = -UiTokens.SPACE_6
	window.closed.connect(back)
	_ui.add_child(window)

	var content := VBoxContainer.new()
	content.name = "Content"
	window.body.add_child(content)
	tabs = BvTabs.new()
	tabs.name = "Tabs"
	var panels: Array[Control] = [_origin_panel(), _sliders_panel(BODY), _sliders_panel(FACE), _sliders_panel(SKIN),
			_hair_panel(), _colours_panel()]
	for i in panels.size():
		panels[i].size_flags_vertical = Control.SIZE_EXPAND_FILL
		content.add_child(panels[i])
		tabs.add_tab(TAB_TITLES[i], panels[i])
	window.set_tabs(tabs)

	content.add_child(BvDivider.new())
	var all_row := HBoxContainer.new()
	all_row.name = "AllRow"
	all_row.alignment = BoxContainer.ALIGNMENT_END
	content.add_child(all_row)
	randomize_all_button = _small_button("Randomise all", UiTokens.TYPE_SMALL_IRON_BUTTON)
	randomize_all_button.name = "RandomizeAll"
	randomize_all_button.pressed.connect(randomize_group.bind(""))
	all_row.add_child(randomize_all_button)
	reset_all_button = _small_button("Reset all", UiTokens.TYPE_SMALL_IRON_BUTTON)
	reset_all_button.name = "ResetAll"
	reset_all_button.pressed.connect(reset_group.bind(""))
	all_row.add_child(reset_all_button)

	var actions := window.set_actions("Confirm", "Back")
	back_button = actions[0]
	confirm_button = actions[1]
	window.safe_pressed.connect(back)
	window.primary_pressed.connect(confirm)
	_update_confirm()


func _origin_panel() -> Control:
	var panel := VBoxContainer.new()
	panel.name = "OriginPanel"
	panel.add_child(_field_label("Name"))
	name_edit = LineEdit.new()
	name_edit.name = "NameEdit"
	name_edit.placeholder_text = NAME_PLACEHOLDER
	name_edit.max_length = NAME_MAX_LENGTH
	name_edit.accessibility_name = "Name"
	name_edit.text_changed.connect(func(_text: String) -> void: _update_confirm())
	name_edit.text_submitted.connect(func(_text: String) -> void: confirm())
	panel.add_child(name_edit)
	var gap := Control.new()
	gap.custom_minimum_size.y = UiTokens.SPACE_4
	panel.add_child(gap)
	panel.add_child(_field_label("Race"))
	var row := HBoxContainer.new()
	row.name = "Races"
	panel.add_child(row)
	var group := ButtonGroup.new()
	for id in appearance.races.playable_ids():
		var button := Button.new()
		button.name = id.to_pascal_case()
		button.text = String(appearance.races.get_race(id).name).to_upper()
		button.theme_type_variation = UiTokens.TYPE_IRON_BUTTON
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(func() -> void:
			if not _updating:
				set_race(id))
		row.add_child(button)
		race_buttons[id] = button
	var note := Label.new()
	note.name = "RaceNote"
	note.text = "A race sets the starting look and how far each slider goes. Within that, anything goes."
	note.theme_type_variation = UiTokens.TYPE_FLAVOR
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(note)
	return panel


## The Body, Face or Skin tab: a scrolling list of its slider groups.
func _sliders_panel(tab: int) -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = TAB_TITLES[tab] + "Panel"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.name = "Groups"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	if tab == BODY:
		list.add_child(_underwear_section())
	var definitions := appearance.definitions
	for group in definitions.groups:
		if not String(group.id).begins_with(SLIDER_TABS[tab]):
			continue
		var section := VBoxContainer.new()
		section.name = String(group.id).replace("/", "_")
		section.add_child(_group_heading(group.label, randomize_group.bind(group.id), reset_group.bind(group.id)))
		for slider in definitions.in_group(group.id):
			section.add_child(_slider_row(slider))
		list.add_child(section)
		_group_sections[group.id] = section
	return scroll


## The underwear, at the top of the Body tab: its set, its colour, and whether its top is on.
func _underwear_section() -> Control:
	var section := VBoxContainer.new()
	section.name = "Underwear"
	var heading := Label.new()
	heading.text = "Underwear"
	heading.theme_type_variation = UiTokens.TYPE_TITLE_MD
	section.add_child(heading)
	var set_row := _labelled_row("Set", section)
	underwear_picker = OptionButton.new()
	underwear_picker.name = "Picker"
	underwear_picker.accessibility_name = "Underwear"
	underwear_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	underwear_picker.clip_text = true
	for entry: Dictionary in UnderwearSets.all():
		underwear_picker.add_item(entry.name)
	underwear_picker.item_selected.connect(func(index: int) -> void:
		if not _updating:
			set_underwear(UnderwearSets.all()[index].id))
	set_row.add_child(underwear_picker)
	var color_row := _labelled_row("Colour", section)
	underwear_color_picker = _color_picker("Underwear colour", set_underwear_dye)
	color_row.add_child(underwear_color_picker)
	var swatches := HFlowContainer.new()
	swatches.name = "Swatches"
	swatches.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	as_made_button = _small_button(AS_MADE, UiTokens.TYPE_SMALL_IRON_BUTTON)
	as_made_button.name = "AsMade"
	as_made_button.toggle_mode = true
	as_made_button.pressed.connect(set_underwear_dye.bind(null))
	swatches.add_child(as_made_button)
	for dye: Dictionary in UnderwearSets.colours():
		swatches.add_child(_swatch(dye.name, UnderwearSets.color_of(dye), set_underwear_dye))
	color_row.add_child(swatches)
	var row := _labelled_row("Top", section)
	var group := ButtonGroup.new()
	for choice in TOP_CHOICES:
		var button := _small_button(choice, UiTokens.TYPE_SMALL_IRON_BUTTON)
		button.name = choice
		button.accessibility_name = "Top: " + choice
		button.toggle_mode = true
		button.button_group = group
		button.pressed.connect(set_top.bind(choice))
		row.add_child(button)
		top_buttons[choice] = button
	var note := Label.new()
	note.name = "Note"
	note.text = TOP_NOTE
	note.theme_type_variation = UiTokens.TYPE_FLAVOR
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	section.add_child(note)
	return section


## A row in [param section] that begins with [param text], named after it.
func _labelled_row(text: String, section: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = text
	section.add_child(row)
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = LABEL_WIDTH * 0.5
	row.add_child(label)
	return row


## The Hair tab: a list of hairstyles and one of beards, side by side,
## each with None first.
func _hair_panel() -> Control:
	var panel := VBoxContainer.new()
	panel.name = "HairPanel"
	panel.add_child(_group_heading("Hair", randomize_hair, reset_hair))
	var columns := HBoxContainer.new()
	columns.name = "Columns"
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override(&"separation", UiTokens.SPACE_4)
	panel.add_child(columns)
	for kind in HAIR_KINDS:
		var column := VBoxContainer.new()
		column.name = kind.capitalize()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_child(_field_label(HAIR_LABELS[kind]))
		var scroll := ScrollContainer.new()
		scroll.name = "Scroll"
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(scroll)
		var list := BvList.new()
		list.name = "List"
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(list)
		var choices := PackedStringArray([""])
		list.add_row(NO_HAIR)
		for style_id in HairStyle.ids(kind):
			choices.append(style_id)
			list.add_row(HairStyle.find(style_id).name)
		list.selection_changed.connect(func(index: int) -> void:
			if not _updating:
				set_hair(kind, choices[index]))
		hair_lists[kind] = list
		hair_choices[kind] = choices
		columns.add_child(column)
	return panel


func _colours_panel() -> Control:
	var panel := VBoxContainer.new()
	panel.name = "ColoursPanel"
	panel.add_child(_group_heading("Colours", randomize_colors, reset_colors))
	for kind in COLOR_KINDS:
		var row := HBoxContainer.new()
		row.name = kind.capitalize()
		var label := Label.new()
		label.text = COLOR_LABELS[kind]
		label.custom_minimum_size.x = LABEL_WIDTH * 0.5
		label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(label)
		var picker := _color_picker(COLOR_LABELS[kind], func(picked: Color) -> void: set_color(kind, picked))
		row.add_child(picker)
		color_pickers[kind] = picker
		var swatches := HFlowContainer.new()
		swatches.name = "Swatches"
		swatches.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if kind == "body_hair":
			as_hair_button = _small_button(AS_HAIR, UiTokens.TYPE_SMALL_IRON_BUTTON)
			as_hair_button.name = "AsHair"
			as_hair_button.toggle_mode = true
			as_hair_button.pressed.connect(reset_body_hair_color)
			swatches.add_child(as_hair_button)
		if kind == "skin":
			_skin_swatches = swatches
		else:
			for color in CharacterAppearance.swatches(kind):
				swatches.add_child(_swatch(COLOR_LABELS[kind], color, func(picked: Color) -> void: set_color(kind, picked)))
		row.add_child(swatches)
		panel.add_child(row)
	return panel


## Offers the skin colours of the race, when they aren't the ones that are there.
func _offer_skins() -> void:
	var colors := appearance.skin_colors()
	if colors == _skins_offered:
		return
	_skins_offered = colors
	for old in _skin_swatches.get_children():
		_skin_swatches.remove_child(old)
		old.queue_free()
	for color in colors:
		_skin_swatches.add_child(_swatch(COLOR_LABELS["skin"], color, func(picked: Color) -> void: set_color("skin", picked)))


## A button that lets the player pick any colour for [param text], and calls [param on_picked] with it.
func _color_picker(text: String, on_picked: Callable) -> ColorPickerButton:
	var picker := ColorPickerButton.new()
	picker.name = "Picker"
	picker.edit_alpha = false
	picker.custom_minimum_size = PICKER_SIZE
	picker.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	picker.accessibility_name = text
	picker.tooltip_text = ANY_COLOR
	picker.color_changed.connect(func(color: Color) -> void:
		if not _updating:
			on_picked.call(color))
	return picker


## A button with [param color] on it, for [param text], that calls [param on_picked] with it.
func _swatch(text: String, color: Color, on_picked: Callable) -> Button:
	var button := Button.new()
	button.theme_type_variation = UiTokens.TYPE_GHOST_BUTTON
	button.custom_minimum_size = Vector2(SWATCH_SIZE, SWATCH_SIZE)
	button.accessibility_name = "%s colour #%s" % [text, color.to_html(false)]
	button.tooltip_text = "#" + color.to_html(false)
	var face := ColorRect.new()
	face.color = color
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, UiTokens.SPACE_1)
	button.add_child(face)
	button.pressed.connect(on_picked.bind(color))
	return button


func _group_heading(text: String, on_random: Callable, on_reset: Callable) -> Control:
	var row := HBoxContainer.new()
	row.name = "Heading"
	var label := Label.new()
	label.text = text
	label.theme_type_variation = UiTokens.TYPE_TITLE_MD
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var random := _small_button("Random", UiTokens.TYPE_SMALL_IRON_BUTTON)
	random.name = "Random"
	random.pressed.connect(on_random)
	row.add_child(random)
	var reset := _small_button("Reset", UiTokens.TYPE_SMALL_IRON_BUTTON)
	reset.name = "Reset"
	reset.pressed.connect(on_reset)
	row.add_child(reset)
	return row


func _small_button(text: String, type: StringName) -> Button:
	var button := Button.new()
	button.text = text.to_upper()
	button.theme_type_variation = type
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return button


func _field_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = UiTokens.TYPE_UI_LABEL
	label.uppercase = true
	return label


func _slider_row(slider: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.name = slider.id
	var label := Label.new()
	label.name = "Label"
	label.text = slider.label
	label.custom_minimum_size.x = LABEL_WIDTH
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(label)
	var control := HSlider.new()
	control.name = "Slider"
	control.min_value = slider.min
	control.max_value = slider.max
	control.step = BONE_STEP if slider.has("bone") else SHAPE_STEP
	control.value = slider.default
	control.accessibility_name = slider.label
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	control.value_changed.connect(func(value: float) -> void:
		if not _updating:
			set_slider(slider.id, value))
	control.drag_started.connect(func() -> void: _sliding = true)
	control.drag_ended.connect(func(_changed: bool) -> void:
		_sliding = false
		_show_underwear())
	row.add_child(control)
	var value := Label.new()
	value.name = "Value"
	value.theme_type_variation = UiTokens.TYPE_BODY_SM
	value.custom_minimum_size.x = VALUE_WIDTH
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	slider_controls[slider.id] = control
	_value_labels[slider.id] = value
	return row


# ---------------------------------------------------------------- syncing

## Shows the appearance on the controls: the race, which sliders the race
## has, each over the race's range at its value, the hairstyle and the
## beard, and the colours.
func _sync_controls() -> void:
	_updating = true
	var races := appearance.races
	for id: String in race_buttons:
		race_buttons[id].set_pressed_no_signal(id == appearance.race)
	for id: String in slider_controls:
		var control: HSlider = slider_controls[id]
		var span := races.slider_range(appearance.race, id)
		control.get_parent().visible = races.applies(appearance.race, id)
		control.min_value = span[0]
		control.max_value = span[1]
		control.value = appearance.get_value(id)
		var slider := appearance.definitions.get_slider(id)
		var format := "%.2f" if slider.has("bone") or slider.has("skin") else "%+.2f"
		_value_labels[id].text = format % appearance.get_value(id)
	for group: String in _group_sections:
		var section: Control = _group_sections[group]
		var any := false
		for slider in appearance.definitions.in_group(group):
			any = any or races.applies(appearance.race, slider.id)
		section.visible = any
	for kind: String in hair_lists:
		var chosen: String = appearance.hair if kind == "hair" else appearance.beard
		hair_lists[kind].select(maxi(hair_choices[kind].find(chosen), 0))
	_offer_skins()
	for kind: String in color_pickers:
		color_pickers[kind].color = appearance.get_color(kind)
	var race := races.get_race(appearance.race)
	color_pickers["skin"].tooltip_text = ANY_COLOR if race.get("skin_limits", {}).is_empty() \
			else "Any skin colour of a %s" % String(race.name).to_lower()
	as_hair_button.set_pressed_no_signal(not appearance.own_body_hair_color)
	var sets := UnderwearSets.all()
	var chosen := UnderwearSets.find(get_underwear())
	underwear_picker.select(sets.find(chosen))
	underwear_color_picker.color = underwear_dye if underwear_dye is Color else \
			UnderwearSets.items(chosen.id, get_node("/root/WorldData"))["under_bottom"].tint
	as_made_button.set_pressed_no_signal(underwear_dye == null)
	for choice: String in top_buttons:
		top_buttons[choice].set_pressed_no_signal(choice == top_choice)
	_updating = false


func _update_confirm() -> void:
	var problem := confirm_problem()
	confirm_button.disabled = problem != ""
	window.set_footer_note(problem)


# ---------------------------------------------------------------- the camera

## Works out where the camera looks for the body and the face, from the
## posed skeleton: the head bone and how large the head is. The face target follows
## the posed head on every frame, with no lag, so the face doesn't bob with
## the idle in the close-up. The full-body framing eases to the idle's sway,
## or jumps with [param instant] (a new shape, a jump in zoom).
func _frame(delta := 0.0, instant := false) -> void:
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var head := skeleton.find_bone(&"Head")
	if head < 0:
		return
	var head_scale := CharacterAppearance.head_size_of(model)
	var stage := turntable.get_parent() as Node3D
	var head_at := stage.to_local(skeleton.global_transform * skeleton.get_bone_global_pose(head).origin)
	var top := head_at.y + HEAD_TOP_ABOVE_BONE * head_scale
	var body_target := Vector3(0.0, top * 0.5, 0.0)
	var body_distance := top * (0.5 + BODY_MARGIN) / tan(deg_to_rad(camera.fov) * 0.5)
	var face_target := head_at + Vector3.UP * FACE_ABOVE_HEAD_BONE * head_scale
	var weight := 1.0 if instant else 1.0 - exp(-FRAME_EASE * delta)
	_body_target = _body_target.lerp(body_target, weight)
	_body_distance = lerpf(_body_distance, body_distance, weight)
	_face_target = face_target


func _place_camera() -> void:
	var t := smoothstep(0.0, 1.0, _shown_zoom)
	var target := _body_target.lerp(_face_target, t)
	# Ease the distance in log space, so the close end is not rushed.
	var distance := exp(lerpf(log(_body_distance), log(FACE_DISTANCE), t))
	camera.position = target + Vector3(0.0, -FACE_CAMERA_DROP * t, distance)
	camera.look_at(target, Vector3.UP)
	# The preview fills the screen, under the window: shift the view so the
	# character stands in the middle of the part the window leaves free.
	var width := preview.size.x
	if width > 0.0 and preview.size.y > 0.0:
		var free_middle := (width - WINDOW_WIDTH - UiTokens.SPACE_6 * 2) * 0.5
		var share := (width * 0.5 - free_middle) / (width * 0.5)
		camera.h_offset = share * distance * tan(deg_to_rad(camera.fov) * 0.5) * width / preview.size.y


func _on_preview_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null:
		match button.button_index:
			MOUSE_BUTTON_LEFT:
				_dragging = button.pressed
			MOUSE_BUTTON_WHEEL_UP:
				if button.pressed:
					set_zoom(zoom + ZOOM_STEP)
			MOUSE_BUTTON_WHEEL_DOWN:
				if button.pressed:
					set_zoom(zoom - ZOOM_STEP)
			_:
				return
		preview.accept_event()
		return
	var motion := event as InputEventMouseMotion
	if motion != null and _dragging and motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
		set_yaw(yaw + motion.relative.x * TURN_PER_PIXEL)
		preview.accept_event()
