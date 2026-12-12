class_name MainMenu
extends Control
## The main menu (scenes/ui/main_menu.tscn), the game's main scene:
## Continue, New game and Quit (docs/DESIGN.md, "Save files").
##
## Continue loads the save (SaveSystem) and starts the game; it is disabled
## when there is no save. New game starts afresh; the save on disk is
## overwritten by the next save. Both start a game session, so the game is
## saved on quit and with F5. Quit quits.

## Emitted when a game is started, [param continued] when from the save.
signal game_started(continued: bool)

## The scene a game is played in.
const GAME_SCENE := "res://scenes/world/village.tscn"

## Starts the game; replaces the menu with [constant GAME_SCENE] when not
## valid. Tests set it to build the game in their own tree.
var game_starter := Callable()

@onready var continue_button: Button = %ContinueButton
@onready var new_game_button: Button = %NewGameButton
@onready var quit_button: Button = %QuitButton
@onready var _save_info: Label = %SaveInfo


func _ready() -> void:
	continue_button.pressed.connect(continue_game)
	new_game_button.pressed.connect(new_game)
	quit_button.pressed.connect(quit)
	refresh()


## Updates Continue and the save line from the save on disk.
func refresh() -> void:
	var save_system := _save_system()
	var has_save: bool = save_system.has_save()
	continue_button.disabled = not has_save
	_save_info.text = save_info_text(save_system.read_meta()) if has_save else "No saved game yet."
	(continue_button if has_save else new_game_button).grab_focus()


## Loads the save and starts the game. Returns whether it did.
func continue_game() -> bool:
	var save_system := _save_system()
	if save_system.load_game() != OK:
		_save_info.text = "The saved game could not be loaded."
		continue_button.disabled = true
		return false
	_start(true)
	return true


## Starts a new game.
func new_game() -> void:
	_save_system().new_game()
	_start(false)


func quit() -> void:
	_save_system().quit_game()


## "Saved 2026-12-12 19:40, played 1:05" from a meta.json. Pure.
static func save_info_text(meta: Dictionary) -> String:
	var saved := str(meta.get("saved", "")).replace("T", " ").trim_suffix("Z")
	var minutes := int(float(meta.get("play_time_sec", 0.0)) / 60.0)
	return "Saved %s UTC, played %d:%02d" % [saved.left(16), minutes / 60, minutes % 60]


func _start(continued: bool) -> void:
	_save_system().begin_session()
	game_started.emit(continued)
	if game_starter.is_valid():
		game_starter.call()
	else:
		get_tree().change_scene_to_file(GAME_SCENE)


func _save_system() -> Node:
	return get_node("/root/SaveSystem")
