extends Node3D
## Debug scene for gear fitting (#39; docs/design/gear.md): the base body
## with a race picker, Random and Reset for its look, Walk, and one toggle
## per gear piece in assets/gear/. A slot holds one piece at a time, so
## turning a piece on turns off the other pieces of its slot. Every change
## re-applies the look to the live, blend-shaped model, and the gear follows
## it (CharacterAppearance.apply refits the gear). Nothing is baked here.

## The look or the gear changed.
signal changed

@export var random_seed := 0

var appearance := CharacterAppearance.new()
## Piece id -> its CheckButton.
var toggles := {}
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
	CharacterGear.wear_underwear(model)
	_build_window()
	_play(&"idle")
	apply()


## Puts on piece [param piece_id], or takes it off.
func set_worn(piece_id: String, on: bool) -> void:
	var piece := GearPiece.find(piece_id)
	if piece == null:
		push_error("GearFitting: no gear piece %s" % piece_id)
		return
	if on:
		CharacterGear.wear(model, piece)
	elif CharacterGear.worn(model).get(piece.slot) == piece:
		CharacterGear.take_off(model, piece.slot)
	_sync_controls()
	changed.emit()


## Takes every piece off, down to the plain underwear.
func take_all_off() -> void:
	for slot: String in CharacterGear.SLOTS:
		CharacterGear.take_off(model, slot)
	CharacterGear.wear_underwear(model)
	_sync_controls()
	changed.emit()


## A new random look of the current race.
func randomize_appearance() -> void:
	use_appearance(CharacterAppearance.random(_rng, appearance.race))


## Back to the current race's preset.
func reset() -> void:
	use_appearance(CharacterAppearance.preset(appearance.race))


## The preset of race [param race_id].
func set_race(race_id: String) -> void:
	use_appearance(CharacterAppearance.preset(race_id))


func use_appearance(looks: CharacterAppearance) -> void:
	appearance = looks
	_sync_controls()
	apply()


func apply() -> void:
	appearance.apply(model)
	changed.emit()


## Plays the walk clip, or idle.
func set_walking(walking: bool) -> void:
	_walk.set_pressed_no_signal(walking)
	_play(&"walk" if walking else &"idle")


func get_gear_window() -> BvWindow:
	return _window


func _play(game_name: StringName) -> void:
	CharacterAnimations.play(CharacterAnimations.find_player(model), game_name)


func _build_window() -> void:
	_window = BvWindow.create("Gear Fitting")
	_window.anchor_left = 1.0
	_window.anchor_right = 1.0
	_window.offset_left = -360.0
	_window.offset_top = 16.0
	_window.offset_right = -16.0
	_window.offset_bottom = 560.0
	_window.get_close_button().hide()
	_ui.add_child(_window)

	var column := VBoxContainer.new()
	column.name = "Column"
	race_picker = OptionButton.new()
	race_picker.name = "Race"
	for id in appearance.races.playable_ids():
		race_picker.add_item(appearance.races.get_race(id).name)
		race_picker.set_item_metadata(race_picker.item_count - 1, id)
	race_picker.item_selected.connect(func(index: int) -> void:
		if not _updating:
			set_race(race_picker.get_item_metadata(index)))
	column.add_child(race_picker)
	_walk = CheckButton.new()
	_walk.name = "Walk"
	_walk.text = "Walk"
	_walk.toggled.connect(func(on: bool) -> void: _play(&"walk" if on else &"idle"))
	column.add_child(_walk)

	var pieces := {}
	for id in GearPiece.ids():
		var piece := GearPiece.find(id)
		if piece != null:
			if not pieces.has(piece.slot):
				pieces[piece.slot] = []
			pieces[piece.slot].append(piece)
	for slot: String in CharacterGear.SLOTS:
		var heading := Label.new()
		heading.text = slot.capitalize()
		heading.theme_type_variation = &"TitleMD"
		column.add_child(heading)
		for piece: GearPiece in pieces.get(slot, []):
			var toggle := CheckButton.new()
			toggle.name = piece.id
			toggle.text = piece.name
			toggle.toggled.connect(func(on: bool) -> void:
				if not _updating:
					set_worn(piece.id, on))
			column.add_child(toggle)
			toggles[piece.id] = toggle
	_window.body.add_child(column)
	_sync_controls()

	var actions := _window.set_actions("Random", "Reset")
	actions[0].pressed.connect(randomize_appearance)
	actions[1].pressed.connect(reset)
	_window.open()


## Shows the race and what the model wears on the controls.
func _sync_controls() -> void:
	_updating = true
	for index in race_picker.item_count:
		if race_picker.get_item_metadata(index) == appearance.race:
			race_picker.select(index)
	var worn := CharacterGear.worn(model)
	for id: String in toggles:
		var piece := GearPiece.find(id)
		toggles[id].button_pressed = worn.get(piece.slot) == piece
	_updating = false
