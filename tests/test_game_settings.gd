extends GutTest
## The GameSettings autoload (scripts/settings/game_settings.gd): each
## setting is saved and loaded, a preset sets its values, an unknown or
## damaged file falls back to the defaults, the settings survive a restart of
## the game, and a script run with -s, as these tests are, leaves the
## player's file alone.

const GameSettings := preload("res://scripts/settings/game_settings.gd")
const SCRATCH := "user://test_game_settings"
const FILE := SCRATCH + "/settings.json"
const PROBE := "res://tests/fixtures/settings/probe.tscn"

var _settings: GameSettings


func before_all() -> void:
	_settings = get_tree().root.get_node("GameSettings")


func before_each() -> void:
	DirAccess.make_dir_recursive_absolute(SCRATCH)
	DirAccess.remove_absolute(FILE)
	_settings.path = FILE


func after_each() -> void:
	_settings.persistent = false
	_settings.reset()
	_settings.path = GameSettings.DEFAULT_PATH


func after_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", ProjectSettings.globalize_path(SCRATCH)]))


## A value of [param setting] that is not its default.
static func _other_value(setting: Dictionary) -> Variant:
	match setting.kind:
		SettingsCatalog.TOGGLE:
			return not setting.default
		SettingsCatalog.RANGE:
			return setting.min
	return SettingsCatalog.choice_values(setting).filter(
			func(value: String) -> bool: return value != setting.default)[0]


func _write(text: String) -> void:
	var file := FileAccess.open(FILE, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_a_script_run_with_s_leaves_the_players_file_alone() -> void:
	assert_false(_settings.persistent)
	_settings.set_value("ssao", "high")
	await wait_seconds(GameSettings.SAVE_DELAY_SEC + 0.2)
	assert_false(FileAccess.file_exists(FILE), "nothing is saved")


func test_each_setting_is_saved_and_loaded() -> void:
	for setting in SettingsCatalog.SETTINGS:
		var value: Variant = _other_value(setting)
		watch_signals(_settings)
		assert_true(_settings.set_value(setting.id, value), setting.id)
		assert_eq(_settings.get_value(setting.id), value)
		assert_signal_emitted_with_parameters(_settings, "changed", [[setting.id] as Array[String]])
		assert_eq(_settings.save_settings(), OK)
		_settings.reset()
		assert_eq(_settings.get_value(setting.id), setting.default)
		_settings.load_settings()
		assert_eq(_settings.get_value(setting.id), value, "%s comes back" % setting.id)
		_settings.reset()


func test_only_what_differs_from_the_defaults_is_saved() -> void:
	_settings.set_values({"ssao": "high", "render_scale": 0.75})
	_settings.save_settings()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	assert_eq_deep(data.settings, {"ssao": "high", "render_scale": 0.75})
	assert_false(FileAccess.file_exists(FILE + ".tmp"), "no draft is left behind")


func test_a_change_saves_itself_a_moment_later() -> void:
	_settings.persistent = true
	_settings.set_value("glow", true)
	assert_false(FileAccess.file_exists(FILE), "not at every step of a slider")
	await wait_seconds(GameSettings.SAVE_DELAY_SEC + 0.3)
	assert_eq(GameSettings.read_file(FILE).glow, true)


func test_a_preset_sets_its_values_and_leaves_the_display_alone() -> void:
	_settings.set_value("max_fps", "120")
	for preset: String in SettingsCatalog.PRESETS:
		assert_true(_settings.apply_preset(preset))
		assert_eq(_settings.current_preset(), preset)
		for id: String in SettingsCatalog.PRESETS[preset]:
			assert_eq(_settings.get_value(id), SettingsCatalog.PRESETS[preset][id], "%s: %s" % [preset, id])
		assert_eq(_settings.get_value("max_fps"), "120")
	_settings.set_value("glow", false)
	assert_eq(_settings.current_preset(), "", "no preset any more")
	assert_false(_settings.apply_preset("unheard of"))
	assert_push_error("no preset")


func test_a_wrong_value_changes_nothing() -> void:
	watch_signals(_settings)
	assert_false(_settings.set_values({"glow": true, "ssao": "enormous"}))
	assert_push_error("can't be enormous")
	assert_eq(_settings.get_value("glow"), false, "not half of it either")
	assert_signal_not_emitted(_settings, "changed")
	_settings.set_value("ssao", "off")
	assert_signal_not_emitted(_settings, "changed", "the same value is no change")


func test_a_missing_file_is_the_defaults() -> void:
	assert_eq_deep(GameSettings.read_file(FILE), SettingsCatalog.defaults())


func test_a_damaged_file_is_the_defaults() -> void:
	for text in ["", "{\"settings\": {\"ssao\": \"hi", "[1, 2]", "null", "{}", "{\"settings\": 3}", "\u0001\u0002"]:
		_write(text)
		assert_eq_deep(GameSettings.read_file(FILE), SettingsCatalog.defaults())
	assert_push_warning_count(7)


func test_a_file_that_is_wrong_in_part_keeps_the_rest() -> void:
	_write(JSON.stringify({"version": 99, "settings": {"ssao": "enormous", "ray_tracing": true, "glow": 1,
			"render_scale": 0.1, "ssil": "low"}}))
	var expected := SettingsCatalog.defaults()
	expected.ssil = "low"
	expected.render_scale = 0.5
	assert_eq_deep(GameSettings.read_file(FILE), expected)
	assert_push_warning_count(3)


func test_the_interface_settings_reach_the_ui_at_once() -> void:
	var before := get_tree().root.content_scale_factor
	_settings.set_values({"ui_scale": "1.25", "reduce_motion": true})
	assert_eq(get_tree().root.content_scale_factor, 1.25)
	assert_true(UiMotion.reduce_motion())
	_settings.reset()
	assert_eq(get_tree().root.content_scale_factor, before)
	assert_false(UiMotion.reduce_motion())


func test_the_volume_is_that_of_all_sound() -> void:
	var before := 1.0
	for volume: float in [0.95, 0.5, 0.05]:
		_settings.set_value("volume", volume)
		var loud := AudioServer.get_bus_volume_linear(0)
		assert_lt(loud, before, "softer at %s" % volume)
		assert_false(AudioServer.is_bus_mute(0), "still heard at %s" % volume)
		before = loud
	_settings.set_value("volume", 0.0)
	assert_true(AudioServer.is_bus_mute(0), "off")
	_settings.reset()
	assert_false(AudioServer.is_bus_mute(0))
	assert_almost_eq(AudioServer.get_bus_volume_db(0), 0.0, 0.001)


## The game itself, in processes of its own with a user:// of their own: what
## one run changes, the next has from its first scene on.
func test_the_settings_survive_a_restart() -> void:
	if OS.get_name() != "Linux":
		pending("XDG_DATA_HOME places user:// on Linux only")
		return
	var first := _run_game(["ssao=high", "max_fps=120", "volume=0.5", "ui_scale=1.25"])
	assert_true(first.persistent, "the game reads and writes the player's file")
	assert_string_starts_with(first.path, ProjectSettings.globalize_path(SCRATCH))
	assert_eq(first.changed, [], "a new player has the defaults")
	assert_eq([first.ssao, first.max_fps, first.volume_db, first.ui_scale], [false, 60.0, 0.0, 1.0])
	var second := _run_game([])
	assert_eq(second.changed, ["ssao", "max_fps", "volume", "ui_scale"], "saved though the game quit at once")
	assert_eq([second.ssao, second.max_fps, second.ui_scale], [true, 120.0, 1.25], "and applied")
	assert_almost_eq(second.volume_db as float, -12.04, 0.01, "it is as loud as one left it")


func _run_game(args: Array) -> Dictionary:
	var output := []
	OS.execute("env", PackedStringArray(["XDG_DATA_HOME=" + ProjectSettings.globalize_path(SCRATCH),
			OS.get_executable_path(), "--headless", "--path", ProjectSettings.globalize_path("res://"), "--quit-after", "600",
			PROBE, "--"]
			+ args), output, true)
	for line in "".join(output).split("\n"):
		if line.begins_with("PROBE="):
			return JSON.parse_string(line.trim_prefix("PROBE="))
	fail_test("the game printed no PROBE line:\n%s" % "".join(output))
	return {"persistent": false, "path": "", "changed": [], "ssao": null, "max_fps": 0, "volume_db": 0.0, "ui_scale": 0}
