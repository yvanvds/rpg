extends Node3D
## Debug scene for the body and face sliders (#36) and the races (#37;
## docs/design/player-character.md): the base body with one plain slider
## per entry in data/characters/sliders.json, generated from the file, a
## race picker, and Random and Reset. Picking a race moves the sliders into
## its ranges (CharacterAppearance.set_race), shows only the sliders it has
## and limits each to the race's range; Random picks a random look of the
## race and Reset goes back to its preset. Walk switches between the idle
## and the walk clip. It is a test bench for the shapes, not the character
## creator (#38).
##
## Every change re-applies the whole CharacterAppearance to the live,
## blend-shaped model; nothing is baked here.

## A slider was moved or the appearance replaced.
signal appearance_changed

@export var random_seed := 0

var appearance := CharacterAppearance.new()
## Slider id -> its HSlider.
var controls := {}
## The race picker; its items' metadata are the race ids.
var race_picker: OptionButton

var _rng := RandomNumberGenerator.new()
var _window: BvWindow
var _walk: CheckButton
var _updating := false

@onready var model: Node3D = $BaseBody
@onready var _ui: Control = %Root


func _ready() -> void:
	_rng.seed = random_seed
	CharacterGear.wear_underwear(model, false)
	_build_window()
	_play(&"idle")
	apply()


## Sets slider [param id] to [param value] and re-applies the appearance.
func set_slider(id: String, value: float) -> String:
	var problem := appearance.set_value(id, value)
	if problem == "":
		_sync_controls()
		apply()
	return problem


## A new random appearance of the current race (every slider it has
## anywhere in the race's range).
func randomize_appearance() -> void:
	use_appearance(CharacterAppearance.random(_rng, appearance.race))


## Back to the current race's preset.
func reset() -> void:
	use_appearance(CharacterAppearance.preset(appearance.race))


## Changes the race, keeping what the new race allows of the look.
func set_race(race_id: String) -> String:
	var problem := appearance.set_race(race_id)
	if problem == "":
		_sync_controls()
		apply()
	return problem


func use_appearance(looks: CharacterAppearance) -> void:
	appearance = looks
	_sync_controls()
	apply()


func apply() -> void:
	appearance.apply(model)
	CharacterGear.show_top(model, CharacterBust.has_bust(appearance))
	appearance_changed.emit()


## Plays the walk clip, or idle.
func set_walking(walking: bool) -> void:
	_walk.set_pressed_no_signal(walking)
	_play(&"walk" if walking else &"idle")


func get_slider_window() -> BvWindow:
	return _window


func _play(game_name: StringName) -> void:
	CharacterAnimations.play(CharacterAnimations.find_player(model), game_name)


func _build_window() -> void:
	_window = BvWindow.create("Character Sliders")
	_window.anchor_left = 1.0
	_window.anchor_right = 1.0
	_window.anchor_bottom = 1.0
	_window.offset_left = -420.0
	_window.offset_top = 16.0
	_window.offset_right = -16.0
	_window.offset_bottom = -16.0
	_window.get_close_button().hide()
	_ui.add_child(_window)

	var column := VBoxContainer.new()
	column.name = "Column"
	_walk = CheckButton.new()
	_walk.name = "Walk"
	_walk.text = "Walk"
	_walk.toggled.connect(func(on: bool) -> void: _play(&"walk" if on else &"idle"))
	column.add_child(_walk)
	race_picker = OptionButton.new()
	race_picker.name = "Race"
	for id in appearance.races.playable_ids():
		race_picker.add_item(appearance.races.get_race(id).name)
		race_picker.set_item_metadata(race_picker.item_count - 1, id)
	race_picker.item_selected.connect(func(index: int) -> void:
		if not _updating:
			set_race(race_picker.get_item_metadata(index)))
	column.add_child(race_picker)

	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var list := VBoxContainer.new()
	list.name = "Sliders"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var definitions := appearance.definitions
	for group in definitions.groups:
		var heading := Label.new()
		heading.text = group.label
		heading.theme_type_variation = &"TitleMD"
		list.add_child(heading)
		for slider in definitions.in_group(group.id):
			list.add_child(_slider_row(slider))
	_window.body.add_child(column)
	_sync_controls()

	var actions := _window.set_actions("Random", "Reset")
	actions[0].pressed.connect(randomize_appearance)
	actions[1].pressed.connect(reset)
	_window.open()


func _slider_row(slider: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.name = slider.id
	var label := Label.new()
	label.text = slider.label
	label.theme_type_variation = &"UiLabel"
	label.custom_minimum_size.x = 150.0
	row.add_child(label)
	var control := HSlider.new()
	control.name = "Slider"
	control.min_value = slider.min
	control.max_value = slider.max
	control.step = 0.01
	control.value = slider.default
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	control.value_changed.connect(func(value: float) -> void:
		if not _updating:
			set_slider(slider.id, value))
	row.add_child(control)
	controls[slider.id] = control
	return row


## Shows the appearance on the controls: the race, and for each slider
## whether the race has it, its range for the race and its value.
func _sync_controls() -> void:
	_updating = true
	var races := appearance.races
	for index in race_picker.item_count:
		if race_picker.get_item_metadata(index) == appearance.race:
			race_picker.select(index)
	for id: String in controls:
		var control: HSlider = controls[id]
		var span := races.slider_range(appearance.race, id)
		control.get_parent().visible = races.applies(appearance.race, id)
		# Widen first, so neither bound clamps the other on the way.
		control.min_value = minf(control.min_value, span[0])
		control.max_value = maxf(control.max_value, span[1])
		control.value = appearance.get_value(id)
		control.min_value = span[0]
		control.max_value = span[1]
	_updating = false
