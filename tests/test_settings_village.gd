extends GutTest
## End-to-end: the settings window (scenes/ui/settings_screen.tscn;
## docs/design/settings.md) in the village (scenes/world/village.tscn).
##
## - Esc opens it anywhere the player has their controls, with no scrim, at
##   the side of the screen, and pauses the clock; Esc, the close knob and
##   Done close it and give the controls back. Not during a conversation or
##   with another window open.
## - Every setting has a field that shows its value. Changing one changes the
##   village at once: its environment, its sun and the viewport.
## - The presets' select sets everything, and says "Custom" when the settings
##   are no preset's. Restore defaults goes back.
##
## Run with a display (xvfb-run at 1920×1080, not --headless) to also save
## screenshots to user://screenshots/settings_*.png.

const SCENE := preload("res://scenes/world/village.tscn")
const Keys := preload("res://tests/ui_keys.gd")

var _settings: Node
var _clock: Node
var _clock_was_paused := false
var _village: Village
var _player: Player
var _screen: SettingsScreen


func before_all() -> void:
	_settings = get_tree().root.get_node("GameSettings")
	_clock = get_tree().root.get_node("GameClock")
	_clock_was_paused = _clock.paused
	_clock.set_time(10.0)
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_screen = _village.settings_screen
	await wait_physics_frames(3)


func after_all() -> void:
	_village.free()
	_clock.paused = _clock_was_paused


func before_each() -> void:
	_clock.paused = false


func after_each() -> void:
	_screen.close()
	_settings.reset()


## Chooses [param value] in the select [param field], as a click in its list
## does.
func _choose(field: BvField, value: String) -> void:
	var select: OptionButton = field.control
	var index := field.get_choice_values().find(value)
	assert_gte(index, 0, "%s is on offer" % value)
	select.select(index)
	select.item_selected.emit(index)


func test_esc_opens_it_beside_the_world_and_closes_it() -> void:
	watch_signals(_screen)
	Keys.press(get_viewport(), KEY_ESCAPE)
	assert_true(_screen.is_open(), "Esc opens the settings")
	assert_signal_emit_count(_screen, "opened", 1)
	assert_false(_player.controls_enabled, "the window has the controls")
	assert_true(_clock.paused, "the light stands still")
	var window := _screen.get_bv_window()
	assert_eq(window.title, "Settings")
	assert_false(window.modal)
	assert_false(window.get_scrim().visible, "the world is not dimmed")
	await wait_seconds(0.3)
	var rect := window.get_global_rect()
	var screen := get_viewport().get_visible_rect()
	assert_true(screen.encloses(rect), "the whole window is on screen")
	assert_gt(rect.position.x, screen.get_center().x, "it leaves the middle of the view free")
	await _shot("settings_village")
	Keys.press(get_viewport(), KEY_ESCAPE)
	assert_false(_screen.is_open(), "Esc closes it, and does not open it again")
	assert_signal_emit_count(_screen, "closed", 1)
	assert_true(_player.controls_enabled)
	assert_false(_clock.paused)


func test_the_knob_and_done_close_it() -> void:
	for button in [_screen.get_bv_window().get_close_button(), _screen.get_bv_window().get_actions()[-1]]:
		assert_true(_screen.open())
		button.pressed.emit()
		assert_false(_screen.is_open(), "%s closes it" % button.name)
		assert_true(_player.controls_enabled)


func test_it_stays_closed_while_something_else_has_the_controls() -> void:
	assert_true(_village.quest_log_screen.open())
	assert_false(_screen.open())
	Keys.press(get_viewport(), KEY_ESCAPE)
	assert_false(_village.quest_log_screen.is_open(), "Esc closes the journal")
	assert_false(_screen.is_open(), "and only that")


func test_every_setting_has_a_field_with_its_value() -> void:
	_screen.open()
	assert_eq(_screen.fields.keys(), SettingsCatalog.SETTINGS.map(func(s: Dictionary) -> String: return s.id))
	for id in _screen.fields:
		assert_eq(_screen.fields[id].value, _settings.get_value(id), id)
	assert_eq(_screen.get_tabs().get_tabs().map(func(b: Button) -> String: return b.text), ["GRAPHICS", "SOUND", "CONTROLS", "INTERFACE"])
	assert_true(_screen.fields.gi.is_visible_in_tree())
	_screen.get_tabs().select(1)
	assert_true(_screen.fields.volume.is_visible_in_tree())
	_screen.get_tabs().select(2)
	assert_true(_screen.fields.look_to_dive.is_visible_in_tree())
	_screen.get_tabs().select(3)
	assert_true(_screen.fields.ui_scale.is_visible_in_tree())
	assert_false(_screen.fields.gi.is_visible_in_tree())
	_screen.get_tabs().select(0)


func test_changing_a_field_changes_the_village_at_once() -> void:
	_screen.open()
	var environment: Environment = _village.get_node("WorldEnvironment").environment
	var sun: DirectionalLight3D = _village.get_node("WorldEnvironment/Sun")
	_choose(_screen.fields.ssao, "high")
	assert_true(environment.ssao_enabled)
	_screen.fields.glow.control.button_pressed = true
	assert_true(environment.glow_enabled)
	_choose(_screen.fields.shadows, "high")
	assert_eq(sun.directional_shadow_max_distance, 120.0)
	_screen.fields.render_scale.control.value = 0.75
	assert_eq(get_viewport().scaling_3d_scale, 0.75)
	assert_eq(_screen.fields.render_scale.get_value_text(), "75%")
	_choose(_screen.fields.msaa, "off")
	_choose(_screen.fields.screen_aa, "smaa")
	assert_eq(get_viewport().msaa_3d, Viewport.MSAA_DISABLED)
	assert_eq(get_viewport().screen_space_aa, Viewport.SCREEN_SPACE_AA_SMAA)
	_choose(_screen.fields.ssao, "off")
	assert_false(environment.ssao_enabled)
	assert_true(environment.glow_enabled, "the others stay")


func test_the_presets_and_restore_defaults() -> void:
	_screen.open()
	var environment: Environment = _village.get_node("WorldEnvironment").environment
	assert_eq(_screen.preset_field.value, "medium")
	assert_false(SettingsScreen.CUSTOM in _screen.preset_field.get_choice_values())
	_choose(_screen.preset_field, "ultra")
	assert_true(environment.sdfgi_enabled and environment.ssil_enabled and environment.volumetric_fog_enabled)
	assert_eq(_screen.fields.gi.value, "sdfgi", "the fields follow the preset")
	assert_eq(_screen.fields.shadows.value, "ultra")
	await wait_seconds(0.3)
	await _shot("settings_ultra")
	_choose(_screen.fields.volumetric_fog, "off")
	assert_eq((_screen.preset_field.control as OptionButton).text, "Custom")
	_screen.get_bv_window().get_actions()[0].pressed.emit()
	assert_eq(_screen.preset_field.value, "medium", "back to the defaults")
	assert_false(environment.sdfgi_enabled)
	assert_eq(_settings.changed_from_defaults(), [] as Array[String])


func test_a_setting_that_does_nothing_now_is_disabled() -> void:
	_screen.open()
	assert_true(_screen.fields.gi_quality.disabled)
	_choose(_screen.fields.gi, "sdfgi")
	assert_false(_screen.fields.gi_quality.disabled)
	assert_eq(_settings.applier.renderer_state.gi_fill, 1.0, "the painterly shaders fill the shade (#251)")
	var fill: DirectionalLight3D = _village.get_node("WorldEnvironment/GiFill1")
	assert_true(fill.is_visible_in_tree(), "lights fill it for the props and the ground (#252)")
	assert_true(_screen.fields.upscaler.disabled, "nothing to upscale at 100%")
	_screen.fields.render_scale.control.value = 0.5
	assert_false(_screen.fields.upscaler.disabled)
	assert_false(_screen.fields.resolution.disabled)


func test_voxel_gi_is_offered_only_where_the_scene_has_it() -> void:
	_screen.open()
	assert_eq(_screen.fields.gi.get_choice_values(), ["off", "sdfgi"])
	_screen.close()
	var voxel_gi := VoxelGI.new()
	_village.add_child(voxel_gi)
	_screen.open()
	assert_eq(_screen.fields.gi.get_choice_values(), ["off", "sdfgi", "voxel_gi"])
	voxel_gi.free()


func test_it_fits_the_screen_at_every_interface_scale() -> void:
	_screen.open()
	for ui_scale: String in SettingsCatalog.choice_values(SettingsCatalog.find("ui_scale")):
		_settings.set_value("ui_scale", ui_scale)
		await wait_seconds(0.2)
		assert_true(get_viewport().get_visible_rect().encloses(_screen.get_bv_window().get_global_rect()),
				"on screen at %s" % ui_scale)


func _shot(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var gut_layers := get_tree().root.find_children("GutLayer", "CanvasLayer", true, false)
	for layer: CanvasLayer in gut_layers:
		layer.visible = false
	await wait_process_frames(30)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/%s.png" % file
	get_viewport().get_texture().get_image().save_png(path)
	for layer: CanvasLayer in gut_layers:
		layer.visible = true
	gut.p("screenshot: %s" % ProjectSettings.globalize_path(path))
