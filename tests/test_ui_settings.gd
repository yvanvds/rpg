extends GutTest
## UI scaling: laid out at 1920×1080 and stretched uniformly to the window,
## times the player's rpg/ui/scale (UiSettings).

const Settings := preload("res://scripts/ui/ui_settings.gd")

var _saved_scale: Variant
var _saved_factor: float


func before_each() -> void:
	_saved_scale = ProjectSettings.get_setting(Settings.SCALE_SETTING, 1.0)
	_saved_factor = get_tree().root.content_scale_factor


func after_each() -> void:
	ProjectSettings.set_setting(Settings.SCALE_SETTING, _saved_scale)
	get_tree().root.content_scale_factor = _saved_factor


func test_ui_is_designed_at_1080p_and_scales_without_reflow() -> void:
	assert_eq(ProjectSettings.get_setting("display/window/size/viewport_width"), 1920)
	assert_eq(ProjectSettings.get_setting("display/window/size/viewport_height"), 1080)
	assert_eq(ProjectSettings.get_setting("display/window/stretch/mode"), "canvas_items")
	assert_eq(ProjectSettings.get_setting("display/window/stretch/aspect"), "expand")


func test_settings_exist_with_their_defaults() -> void:
	assert_eq(ProjectSettings.get_setting("rpg/ui/scale"), 1.0)
	assert_eq(ProjectSettings.get_setting("rpg/ui/reduce_motion"), false)


func test_scale_multiplies_the_ui() -> void:
	ProjectSettings.set_setting(Settings.SCALE_SETTING, 1.25)
	_settings().apply()
	assert_eq(get_tree().root.content_scale_factor, 1.25)


func test_scale_is_clamped_to_80_to_150_percent() -> void:
	ProjectSettings.set_setting(Settings.SCALE_SETTING, 3.0)
	_settings().apply()
	assert_eq(get_tree().root.content_scale_factor, 1.5)
	ProjectSettings.set_setting(Settings.SCALE_SETTING, 0.1)
	_settings().apply()
	assert_almost_eq(get_tree().root.content_scale_factor, 0.8, 0.0001)


## The UiSettings autoload.
func _settings() -> Settings:
	return get_tree().root.get_node("UiSettings")
