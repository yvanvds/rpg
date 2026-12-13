extends Node3D
## Debug scene for the body and face sliders (#36; docs/DESIGN.md, "Player
## character"): the base body with one plain slider per entry in
## data/characters/sliders.json, generated from the file, plus Random and
## Reset. Walk switches between the idle and the walk clip. It is a test
## bench for the shapes, not the character creator (#38).
##
## Every change re-applies the whole CharacterAppearance to the live,
## blend-shaped model; nothing is baked here.

## A slider was moved or the appearance replaced.
signal appearance_changed

@export var random_seed := 0

var appearance := CharacterAppearance.new()
## Slider id -> its HSlider.
var controls := {}

var _rng := RandomNumberGenerator.new()
var _window: BvWindow
var _walk: CheckButton
var _updating := false

@onready var model: Node3D = $BaseBody
@onready var _ui: Control = %Root


func _ready() -> void:
	_rng.seed = random_seed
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


## A new random appearance (every slider anywhere in its range).
func randomize_appearance() -> void:
	use_appearance(CharacterAppearance.random(_rng))


## Every slider back to its default.
func reset() -> void:
	use_appearance(CharacterAppearance.new())


func use_appearance(looks: CharacterAppearance) -> void:
	appearance = looks
	_sync_controls()
	apply()


func apply() -> void:
	appearance.apply(model)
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


func _sync_controls() -> void:
	_updating = true
	for id: String in controls:
		controls[id].value = appearance.get_value(id)
	_updating = false
