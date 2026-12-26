class_name MainMenu
extends Control
## The main menu (scenes/ui/main_menu.tscn), the game's main scene:
## Continue, New game, Settings and Quit (docs/design/saves.md).
##
## The game's title in title-xl Cinzel, then a BvMenu (design_system/
## components/List): up and down move the focus, wrapping round, and the
## focused item is lit. Under it a line about the save, or why Continue
## can't be chosen. The menu sits on surface-0, or on the scrim when
## [member over_world] (the world dimmed behind it).
##
## Continue loads the save (SaveSystem) and starts the game in a game
## session, so the game is saved on quit and with F5; it is disabled when
## there is no save. New game opens the character creator
## (CharacterCreator), which starts a fresh game when its character is
## confirmed; the save on disk is left alone until then, and overwritten by
## the next save after. Settings opens the settings window (SettingsScreen)
## over the menu. Quit quits.

## Emitted when a game is started from the save ([param continued] true).
signal game_started(continued: bool)
## Emitted when New game opens the character creator.
signal creator_opened

## The scene a game is played in: the continent (#378). The village is started by hand.
const GAME_SCENE := "res://scenes/world/continent.tscn"
## The scene New game opens.
const CREATOR_SCENE := "res://scenes/ui/character_creator.tscn"
## The menu items' ids.
const CONTINUE := &"continue"
const NEW_GAME := &"new_game"
const SETTINGS := &"settings"
const QUIT := &"quit"
## Why Continue can't be chosen.
const NO_SAVE := "No saved game yet."
const LOAD_FAILED := "The saved game could not be loaded."

## Starts the game; replaces the menu with [constant GAME_SCENE] when not
## valid. Tests set it to build the game in their own tree.
var game_starter := Callable()
## Opens the character creator; replaces the menu with
## [constant CREATOR_SCENE] when not valid. Tests replace it.
var creator_opener := Callable()
## Whether a world is behind the menu: it is dimmed with the scrim instead
## of hidden behind surface-0.
var over_world := false:
	set(value):
		over_world = value
		if is_node_ready():
			_backdrop.color = UiTokens.SCRIM if value else UiTokens.SURFACE_0

var continue_button: Button
var new_game_button: Button
var settings_button: Button
var quit_button: Button

@onready var menu: BvMenu = %Menu
@onready var save_info: Label = %SaveInfo
@onready var settings_screen: SettingsScreen = %SettingsScreen
@onready var _backdrop: ColorRect = %Backdrop
@onready var _column: VBoxContainer = %Column


func _ready() -> void:
	over_world = over_world
	_column.add_theme_constant_override(&"separation", UiTokens.SPACE_7)
	continue_button = menu.add_item("CONTINUE", CONTINUE)
	new_game_button = menu.add_item("NEW GAME", NEW_GAME)
	settings_button = menu.add_item("SETTINGS", SETTINGS)
	quit_button = menu.add_item("QUIT", QUIT)
	continue_button.pressed.connect(continue_game)
	new_game_button.pressed.connect(new_game)
	settings_button.pressed.connect(settings_screen.open)
	settings_screen.closed.connect(settings_button.grab_focus)
	quit_button.pressed.connect(quit)
	refresh()


## Updates Continue and the save line from the save on disk, and focuses
## the default action: Continue when there is a save, else New game.
func refresh() -> void:
	var save_system := _save_system()
	var has_save: bool = save_system.has_save()
	menu.set_item_disabled(continue_button, not has_save)
	save_info.text = save_info_text(save_system.read_meta()) if has_save else NO_SAVE
	menu.focus_first()


## Loads the save and starts the game. Returns whether it did.
func continue_game() -> bool:
	var save_system := _save_system()
	if save_system.load_game() != OK:
		save_info.text = LOAD_FAILED
		menu.set_item_disabled(continue_button, true)
		menu.focus_first()
		return false
	_start(true)
	return true


## Opens the character creator for a new game. Nothing about the save
## changes until the creator's character is confirmed.
func new_game() -> void:
	creator_opened.emit()
	if creator_opener.is_valid():
		creator_opener.call()
	else:
		get_tree().change_scene_to_file(CREATOR_SCENE)


func quit() -> void:
	_save_system().quit_game()


## "Saved 2026-12-12 19:40 UTC, played 1:05" from a meta.json. Pure.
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
