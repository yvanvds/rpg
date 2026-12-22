extends GutTest
## The main menu (scenes/ui/main_menu.tscn) in the Brass & Vellum look: the
## title in title-xl, a BvMenu with Continue (disabled, with the reason
## under it, when there is no save), New game (which opens the character
## creator), Settings (which opens the settings window over it) and Quit, and up and down moving the focus. Saves go to a test-only folder. Run with a display
## (xvfb-run at 1920×1080, not --headless) to also save a screenshot to
## user://screenshots/main_menu.png.

const MENU_SCENE := preload("res://scenes/ui/main_menu.tscn")
const Keys := preload("res://tests/ui_keys.gd")
const TEST_ROOT := "user://test_saves/main_menu"

var _saves: Node
var _saved_root := ""
var _menu: MainMenu


func before_all() -> void:
	_saves = get_tree().root.get_node("SaveSystem")
	_saved_root = _saves.root_dir
	_saves.root_dir = TEST_ROOT


func after_all() -> void:
	_saves.delete_slot()
	_saves.root_dir = _saved_root


func before_each() -> void:
	_saves.delete_slot()


func after_each() -> void:
	if is_instance_valid(_menu):
		_menu.free()


func _open() -> MainMenu:
	_menu = MENU_SCENE.instantiate()
	_menu.game_starter = func() -> void: pass
	add_child(_menu)
	await wait_process_frames(1)
	return _menu


func _focused() -> Control:
	return get_viewport().gui_get_focus_owner()


func test_the_title_and_the_items_use_the_theme() -> void:
	await _open()
	var title: Label = _menu.get_node("%Title")
	assert_eq(title.theme_type_variation, UiTokens.TYPE_TITLE_XL)
	assert_string_contains((title.get_theme_font(&"font") as FontVariation).base_font.resource_path, "Cinzel")
	assert_eq(_menu.menu.theme_type_variation, UiTokens.TYPE_MENU)
	assert_eq(_menu.menu.get_items().map(func(b: Button) -> String: return b.text), ["CONTINUE", "NEW GAME", "SETTINGS", "QUIT"])
	for item in _menu.menu.get_items():
		assert_eq(item.theme_type_variation, UiTokens.TYPE_MENU_ITEM)
	assert_eq(_menu.get_node("%Backdrop").color, UiTokens.SURFACE_0, "no world behind it: surface-0")
	_menu.over_world = true
	assert_eq(_menu.get_node("%Backdrop").color, UiTokens.SCRIM, "a world behind it is dimmed")


func test_without_a_save_continue_is_disabled_with_the_reason() -> void:
	await _open()
	assert_true(_menu.continue_button.disabled)
	assert_eq(_menu.continue_button.focus_mode, Control.FOCUS_NONE, "it can't take the focus")
	assert_eq(_menu.save_info.text, MainMenu.NO_SAVE)
	assert_true(_menu.save_info.visible)
	assert_true(_menu.save_info.is_visible_in_tree())
	assert_eq(_focused(), _menu.new_game_button, "New game is the default")
	await _shot("main_menu")


func test_up_and_down_move_the_focus_and_skip_disabled_continue() -> void:
	await _open()
	Keys.press(get_viewport(), KEY_DOWN)
	assert_eq(_focused(), _menu.settings_button, "down")
	Keys.press(get_viewport(), KEY_DOWN)
	assert_eq(_focused(), _menu.quit_button, "down again")
	Keys.press(get_viewport(), KEY_DOWN)
	assert_eq(_focused(), _menu.new_game_button, "down from the last wraps to the first that can be chosen")
	Keys.press(get_viewport(), KEY_UP)
	assert_eq(_focused(), _menu.quit_button, "up from the first wraps to the last")
	Keys.press(get_viewport(), KEY_UP)
	Keys.press(get_viewport(), KEY_UP)
	assert_eq(_focused(), _menu.new_game_button, "up")
	assert_eq(_menu.new_game_button.get_theme_color(&"font_focus_color"), UiTokens.ACCENT_TEXT, "the focused item is lit")


func test_with_a_save_continue_is_the_default_and_up_down_go_round_them_all() -> void:
	assert_eq(_saves.save_game(), OK)
	await _open()
	assert_false(_menu.continue_button.disabled)
	assert_string_contains(_menu.save_info.text, "Saved ")
	assert_eq(_focused(), _menu.continue_button, "Continue is the default")
	Keys.press(get_viewport(), KEY_DOWN)
	assert_eq(_focused(), _menu.new_game_button)
	Keys.press(get_viewport(), KEY_UP)
	Keys.press(get_viewport(), KEY_UP)
	assert_eq(_focused(), _menu.quit_button, "up from Continue wraps to Quit")


func test_enter_on_new_game_opens_the_character_creator_and_starts_nothing() -> void:
	assert_eq(_saves.save_game(), OK)
	var meta := FileAccess.get_file_as_string(_saves.slot_path().path_join("meta.json"))
	await _open()
	_menu.menu.focus_first()
	Keys.press(get_viewport(), KEY_DOWN)
	assert_eq(_focused(), _menu.new_game_button)
	var opened := [0]
	_menu.creator_opener = func() -> void: opened[0] += 1
	watch_signals(_menu)
	Keys.press(get_viewport(), KEY_ENTER)
	assert_signal_emitted(_menu, "creator_opened")
	assert_eq(opened[0], 1, "the creator opens")
	assert_signal_not_emitted(_menu, "game_started", "the creator starts the game, not the menu")
	assert_false(_saves.session_active, "no session yet")
	assert_eq(FileAccess.get_file_as_string(_saves.slot_path().path_join("meta.json")), meta, "the save is left alone")


func test_settings_opens_over_the_menu_and_esc_returns_to_it() -> void:
	await _open()
	var screen := _menu.settings_screen
	assert_false(screen.is_open())
	Keys.press(get_viewport(), KEY_DOWN)
	assert_eq(_focused(), _menu.settings_button)
	Keys.press(get_viewport(), KEY_ENTER)
	assert_true(screen.is_open(), "Settings opens the window")
	var window := screen.get_bv_window()
	assert_true(window.modal, "modal over the menu")
	assert_true(window.is_ancestor_of(_focused()), "the window has the focus")
	await wait_seconds(0.3)
	var screen_rect := get_viewport().get_visible_rect()
	assert_true(screen_rect.encloses(window.get_global_rect()), "the whole window is on screen")
	assert_almost_eq(window.get_global_rect().get_center().x, screen_rect.get_center().x, 1.0, "in the middle")
	await _shot("settings_main_menu")
	Keys.press(get_viewport(), KEY_ESCAPE)
	assert_false(screen.is_open(), "Esc closes it")
	assert_eq(_focused(), _menu.settings_button, "back on the menu item")


func _shot(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var gut_layers := get_tree().root.find_children("GutLayer", "CanvasLayer", true, false)
	for layer: CanvasLayer in gut_layers:
		layer.visible = false
	await wait_process_frames(3)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/%s.png" % file
	get_viewport().get_texture().get_image().save_png(path)
	for layer: CanvasLayer in gut_layers:
		layer.visible = true
	gut.p("screenshot: %s" % ProjectSettings.globalize_path(path))
