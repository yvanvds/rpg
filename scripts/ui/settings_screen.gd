class_name SettingsScreen
extends CanvasLayer
## The settings window (scenes/ui/settings_screen.tscn;
## docs/design/settings.md): a BvWindow "Settings" with a BvTabs tab per tab of
## [SettingsCatalog], each a scrolling column of BvFields, one per setting,
## under its section's heading. The Graphics tab starts with the presets. Every
## change is applied and saved at once (the GameSettings autoload).
##
## In the game ([method setup]) the settings action (Esc) opens it, anywhere
## the player has their controls. It stands at the right of the screen with
## no scrim, so the player sees what a setting does while changing it, and
## the clock is paused, so the light stays the same meanwhile. From the main
## menu, which has no player, it is a modal window over the menu. Esc, the
## close knob and Done close it.

signal opened
signal closed

const TITLE := "Settings"
const DONE_TEXT := "Done"
const RESET_TEXT := "Restore defaults"
## What the presets' select shows when the settings are no preset's.
const CUSTOM := ""
const CUSTOM_LABEL := "Custom"
## The width of the fields, and their height when the screen has room.
const PAGE_WIDTH := 420
const PAGE_HEIGHT := 640
const MIN_PAGE_HEIGHT := 200
## Room for the fields' focus rings and the scroll bar.
const PAGE_MARGIN := UiTokens.SPACE_3

var player: Player
## The settings shown; null uses the GameSettings autoload.
var settings: Node
## The clock to pause; null uses the GameClock autoload.
var clock: Node
## Setting id -> its field.
var fields: Dictionary[String, BvField] = {}
## The presets' select.
var preset_field: BvField

var _window: BvWindow
var _tabs: BvTabs
var _scrolls: Array[ScrollContainer] = []
var _mouse_mode_before := Input.MOUSE_MODE_VISIBLE
var _clock_was_paused := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if settings == null:
		settings = get_node("/root/GameSettings")
	_window = BvWindow.create(TITLE)
	_window.name = "Window"
	_window.hide()
	_window.closed.connect(_on_window_closed)
	add_child(_window)
	_tabs = BvTabs.new()
	_tabs.name = "Tabs"
	var pages: Dictionary[String, VBoxContainer] = {}
	var sections: Dictionary[String, String] = {}
	for setting in SettingsCatalog.SETTINGS:
		var tab: String = setting.tab
		if not pages.has(tab):
			pages[tab] = _add_page(tab)
			sections[tab] = ""
			if tab == SettingsCatalog.GRAPHICS:
				_add_presets(pages[tab])
		if setting.section != sections[tab]:
			sections[tab] = setting.section
			pages[tab].add_child(_heading(setting.section))
		var field := _field(setting)
		field.name = setting.id.to_pascal_case()
		field.changed.connect(func(value: Variant) -> void: settings.set_value(setting.id, value))
		pages[tab].add_child(field)
		fields[setting.id] = field
	_window.set_tabs(_tabs)
	_window.set_actions(DONE_TEXT, RESET_TEXT)
	_window.primary_pressed.connect(close)
	_window.safe_pressed.connect(settings.reset)
	settings.changed.connect(func(_ids: Array[String]) -> void: refresh())
	get_viewport().size_changed.connect(_place_window)
	refresh()


## Lets the settings action open the window for [param the_player].
func setup(the_player: Player) -> void:
	player = the_player


func is_open() -> bool:
	return _window.visible


## Opens the window; it takes the player's controls. Returns false (and does
## nothing) when it is open already or the player has no controls (in a
## conversation, say).
func open() -> bool:
	if is_open() or (player != null and not player.controls_enabled):
		return false
	if player != null:
		player.set_controls_enabled(false)
		_mouse_mode_before = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var the_clock := _clock()
		if the_clock != null:
			_clock_was_paused = the_clock.paused
			the_clock.paused = true
	_window.modal = player == null
	refresh()
	_place_window()
	_window.open()
	opened.emit()
	return true


## Closes the window (as Done, the close knob and Esc do).
func close() -> void:
	if is_open():
		_window.close()


## Shows the settings as they are now.
func refresh() -> void:
	for id in fields:
		var field := fields[id]
		var setting := SettingsCatalog.find(id)
		if setting.kind == SettingsCatalog.CHOICE:
			var choices := available_choices(setting)
			if choices.map(func(choice: Array) -> String: return choice[0]) != field.get_choice_values():
				field.set_choices(choices)
		field.value = settings.get_value(id)
	fields.gi_quality.disabled = settings.get_value("gi") == SettingsCatalog.OFF
	fields.upscaler.disabled = settings.get_value("render_scale") >= 1.0
	fields.resolution.disabled = settings.get_value("window_mode") != SettingsCatalog.WINDOWED
	var preset: String = settings.current_preset()
	var presets := SettingsCatalog.PRESET_LABELS.duplicate()
	if preset == CUSTOM:
		presets.append([CUSTOM, CUSTOM_LABEL])
	if preset_field.get_choice_values().size() != presets.size():
		preset_field.set_choices(presets)
	preset_field.value = preset


## The choices of [param setting] that make sense here: VoxelGI only where
## the scene has one, and only window sizes the screen has room for. The
## value in use is always there.
func available_choices(setting: Dictionary) -> Array:
	var current: Variant = settings.get_value(setting.id)
	return setting.choices.filter(func(choice: Array) -> bool:
		if choice[0] == current:
			return true
		if choice[0] == SettingsCatalog.VOXEL_GI:
			return not get_tree().root.find_children("*", "VoxelGI", true, false).is_empty()
		if setting.id == "resolution":
			var screen := DisplayServer.screen_get_size()
			var wanted := GraphicsApplier.resolution_size(choice[0])
			return screen.x <= 0 or (wanted.x <= screen.x and wanted.y <= screen.y)
		return true)


func get_tabs() -> BvTabs:
	return _tabs


func get_bv_window() -> BvWindow:
	return _window


func _input(event: InputEvent) -> void:
	if is_open() and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if player != null and event.is_action_pressed(&"settings") and open():
		get_viewport().set_input_as_handled()


## A tab called [param title]: a scrolling column of fields.
func _add_page(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_window.body.add_child(scroll)
	_scrolls.append(scroll)
	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: StringName in [&"margin_left", &"margin_top", &"margin_right", &"margin_bottom"]:
		margin.add_theme_constant_override(side, PAGE_MARGIN)
	scroll.add_child(margin)
	var column := VBoxContainer.new()
	column.name = "Fields"
	column.add_theme_constant_override(&"separation", UiTokens.SPACE_4)
	margin.add_child(column)
	_tabs.add_tab(title, scroll)
	return column


func _add_presets(page: VBoxContainer) -> void:
	preset_field = BvField.create_select("Preset", SettingsCatalog.PRESET_LABELS,
			"Sets the lighting, shadows and quality below in one go.")
	preset_field.name = "Preset"
	preset_field.changed.connect(func(preset: String) -> void:
		if preset != CUSTOM:
			settings.apply_preset(preset))
	page.add_child(preset_field)


func _heading(text: String) -> Label:
	var heading := Label.new()
	heading.name = text + "Heading"
	heading.theme_type_variation = UiTokens.TYPE_TITLE_MD
	heading.text = text
	return heading


func _field(setting: Dictionary) -> BvField:
	var hint: String = setting.get("hint", "")
	match setting.kind:
		SettingsCatalog.TOGGLE:
			return BvField.create_toggle(setting.label, hint)
		SettingsCatalog.RANGE:
			return BvField.create_range(setting.label, setting.min, setting.max, setting.step,
					func(value: float) -> String: return setting.at_min if setting.has("at_min") and value <= setting.min else "%d%%" % roundi(value * 100.0), hint)
	return BvField.create_select(setting.label, setting.choices, hint)


## Fits the window to the screen: at the right, or in the middle when modal.
func _place_window() -> void:
	var screen := _window.get_viewport_rect().size
	for scroll in _scrolls:
		scroll.custom_minimum_size = Vector2(PAGE_WIDTH + 2 * PAGE_MARGIN, 0)
	var chrome := _window.get_combined_minimum_size().y
	var height := clampf(screen.y - 2 * UiTokens.SPACE_6 - chrome, MIN_PAGE_HEIGHT, PAGE_HEIGHT)
	for scroll in _scrolls:
		scroll.custom_minimum_size.y = height
	var wanted := _window.get_combined_minimum_size()
	_window.size = wanted
	var room := screen - wanted
	_window.position = Vector2(room.x * 0.5 if _window.modal else room.x - UiTokens.SPACE_7, room.y * 0.5).floor()
	_window.get_scrim().position = Vector2.ZERO
	_window.get_scrim().size = screen


func _on_window_closed() -> void:
	if is_instance_valid(player):
		player.set_controls_enabled(true)
		Input.mouse_mode = _mouse_mode_before
		var the_clock := _clock()
		if the_clock != null:
			the_clock.paused = _clock_was_paused
	closed.emit()


func _clock() -> Node:
	return clock if clock != null else get_node_or_null("/root/GameClock")
