extends Node
## Autoload "GameSettings": the player's settings (docs/design/settings.md). It
## holds a value for every setting of [SettingsCatalog], saves them per player
## in [constant DEFAULT_PATH], and applies them at start and whenever one
## changes: the graphics through its [GraphicsApplier], the interface ones as
## the project settings that UiSettings and UiMotion read, and how loud the game
## is on the bus that all sound goes through.
##
## The file is JSON, [code]{"version": 1, "settings": {id: value}}[/code],
## and holds only what differs from the defaults. A value it can't use
## falls back to its default, and so does everything when the file is
## damaged.
##
## A script run with [code]godot -s[/code] (the build tools and the tests)
## neither reads nor writes the player's file: it gets the defaults, so what
## it renders or checks never depends on who runs it. It can still set
## values; they last until it quits.

## The settings [param ids] changed, and are applied.
signal changed(ids: Array[String])

const UiSettings := preload("res://scripts/ui/ui_settings.gd")
const DEFAULT_PATH := "user://settings.json"
const VERSION := 1
## A change is saved this long after the last one, so that dragging a slider
## doesn't write the file at every step.
const SAVE_DELAY_SEC := 0.5
## The bus that all others go to (default_bus_layout.tres).
const MASTER := &"Master"

## Where the settings are saved.
var path := DEFAULT_PATH
## Whether changes are saved to [member path].
var persistent := false
## Applies the graphics settings to the renderer, the window and the scenes.
var applier: GraphicsApplier

var _values := SettingsCatalog.defaults()
var _save_timer: Timer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_save_timer = Timer.new()
	_save_timer.name = "SaveTimer"
	_save_timer.one_shot = true
	_save_timer.wait_time = SAVE_DELAY_SEC
	_save_timer.timeout.connect(save_settings)
	add_child(_save_timer)
	# With -s, the main loop is the script.
	persistent = get_tree().get_script() == null
	if persistent:
		_values = read_file(path)
	applier = GraphicsApplier.new()
	applier.name = "GraphicsApplier"
	applier.settings = self
	add_child(applier)
	_apply(changed_from_defaults())


func _exit_tree() -> void:
	if _save_timer != null and not _save_timer.is_stopped():
		save_settings()


## The value of setting [param id]: a String (a choice), a bool (a toggle)
## or a float (a range).
func get_value(id: String) -> Variant:
	return _values[id]


## Every setting's value, by id.
func get_values() -> Dictionary:
	return _values.duplicate()


## Sets setting [param id] and applies it at once. Returns false, and
## changes nothing, when [param value] is not one it can have.
func set_value(id: String, value: Variant) -> bool:
	return set_values({id: value})


## Sets several settings (id -> value) and applies them together. Returns
## false, and changes nothing, when one of them can't have its value.
func set_values(values: Dictionary) -> bool:
	var cleaned := {}
	for id: String in values:
		var value: Variant = SettingsCatalog.clean(id, values[id])
		if value == null:
			push_error("GameSettings: \"%s\" can't be %s" % [id, values[id]])
			return false
		cleaned[id] = value
	var ids: Array[String] = []
	for id: String in cleaned:
		if _values[id] != cleaned[id]:
			_values[id] = cleaned[id]
			ids.append(id)
	if ids.is_empty():
		return true
	_apply(ids)
	if persistent:
		_save_timer.start()
	changed.emit(ids)
	return true


## Sets everything [param preset] sets (SettingsCatalog.PRESETS).
func apply_preset(preset: String) -> bool:
	if not SettingsCatalog.PRESETS.has(preset):
		push_error("GameSettings: no preset \"%s\"" % preset)
		return false
	return set_values(SettingsCatalog.PRESETS[preset])


## The preset the settings are now, or "" when they are none.
func current_preset() -> String:
	return SettingsCatalog.preset_of(_values)


## Puts every setting back to its default.
func reset() -> void:
	set_values(SettingsCatalog.defaults())


## The ids of the settings that are not at their default.
func changed_from_defaults() -> Array[String]:
	var defaults := SettingsCatalog.defaults()
	var ids: Array[String] = []
	for id: String in _values:
		if _values[id] != defaults[id]:
			ids.append(id)
	return ids


## Reads [member path] again and applies what changed.
func load_settings() -> void:
	var was := persistent
	persistent = false  # What comes from the file needs no saving.
	set_values(read_file(path))
	persistent = was


## Writes the settings that differ from the defaults to [member path]. The
## file is written beside it first, so a crash can't leave half of one.
func save_settings() -> Error:
	_save_timer.stop()
	var stored := {}
	for id in changed_from_defaults():
		stored[id] = _values[id]
	var draft := path + ".tmp"
	var file := FileAccess.open(draft, FileAccess.WRITE)
	var err := FileAccess.get_open_error()
	if file != null:
		file.store_string(JSON.stringify({"version": VERSION, "settings": stored}, "\t") + "\n")
		err = file.get_error()
		file.close()
		if err == OK:
			err = DirAccess.rename_absolute(draft, path)
	if err != OK:
		push_error("GameSettings: could not save %s (%s)" % [path, error_string(err)])
	return err


## Every setting's value as the file at [param file_path] has it: the
## default for what it doesn't hold or holds wrongly, and for everything when
## there is no file or it can't be read.
static func read_file(file_path: String) -> Dictionary:
	var values := SettingsCatalog.defaults()
	if not FileAccess.file_exists(file_path):
		return values
	var json := JSON.new()
	var stored: Variant = null
	if json.parse(FileAccess.get_file_as_string(file_path)) == OK and json.data is Dictionary:
		stored = json.data.get("settings")
	if not stored is Dictionary:
		push_warning("GameSettings: %s is damaged; using the default settings" % file_path)
		return values
	for id: Variant in stored:
		var value: Variant = SettingsCatalog.clean(str(id), stored[id])
		if value != null:
			values[id] = value
		else:
			push_warning("GameSettings: %s: no setting \"%s\" that can be %s; ignored" % [file_path, id, stored[id]])
	return values


func _apply(ids: Array[String]) -> void:
	applier.apply(ids)
	if "ui_scale" in ids:
		ProjectSettings.set_setting(UiSettings.SCALE_SETTING, float(_values.ui_scale))
		get_tree().root.content_scale_factor = UiSettings.ui_scale()
	if "reduce_motion" in ids:
		ProjectSettings.set_setting(UiSettings.REDUCE_MOTION_SETTING, _values.reduce_motion)
	if "volume" in ids:
		_set_volume(_values.volume)


## How loud all sound is, 0 (silent) to 1. Squared, because one hears half the
## amplitude as only a little softer: this way half the slider sounds about half
## as loud (-12 dB).
func _set_volume(volume: float) -> void:
	var bus := AudioServer.get_bus_index(MASTER)
	AudioServer.set_bus_mute(bus, volume <= 0.0)
	AudioServer.set_bus_volume_linear(bus, volume * volume)
