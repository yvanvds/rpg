extends GutTest
## UiMotion: the standard UI timings, instant under rpg/ui/reduce_motion.

var _saved: Variant


func before_each() -> void:
	_saved = ProjectSettings.get_setting(UiMotion.REDUCE_MOTION_SETTING, false)


func after_each() -> void:
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, _saved)


func _window() -> Control:
	var window := PanelContainer.new()
	window.position = Vector2(100, 200)
	window.hide()
	add_child_autofree(window)
	return window


func test_timings_follow_the_design_system() -> void:
	assert_between(UiMotion.PRESS_SEC, 0.08, 0.12)
	assert_between(UiMotion.HOVER_SEC, 0.08, 0.12)
	assert_between(UiMotion.TOGGLE_SEC, 0.18, 0.32)
	assert_between(UiMotion.TOAST_SEC, 0.18, 0.32)
	assert_eq(UiMotion.WINDOW_OPEN_SEC, 0.16)
	assert_eq(UiMotion.WINDOW_RISE, 8)


func test_window_opens_with_a_fade_and_rise() -> void:
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, false)
	var window := _window()
	var tween := UiMotion.open_window(window)
	assert_not_null(tween)
	assert_true(window.visible)
	assert_eq(window.modulate.a, 0.0, "starts transparent")
	assert_eq(window.position, Vector2(100, 208), "starts 8 px low")
	await wait_seconds(UiMotion.WINDOW_OPEN_SEC + 0.1)
	assert_eq(window.modulate.a, 1.0)
	assert_eq(window.position, Vector2(100, 200))


func test_reduce_motion_makes_it_instant() -> void:
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, true)
	assert_true(UiMotion.reduce_motion())
	assert_eq(UiMotion.duration(UiMotion.TOAST_SEC), 0.0)
	var window := _window()
	assert_null(UiMotion.open_window(window))
	assert_true(window.visible)
	assert_eq(window.modulate.a, 1.0)
	assert_eq(window.position, Vector2(100, 200))
	assert_null(UiMotion.animate(window, ^"modulate:a", 0.5, UiMotion.TOGGLE_SEC))
	assert_eq(window.modulate.a, 0.5)


func test_animate_tweens_without_reduce_motion() -> void:
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, false)
	assert_eq(UiMotion.duration(UiMotion.TOAST_SEC), UiMotion.TOAST_SEC)
	var window := _window()
	assert_not_null(UiMotion.animate(window, ^"modulate:a", 0.5, UiMotion.PRESS_SEC))
	assert_eq(window.modulate.a, 1.0, "not there yet")
	await wait_seconds(UiMotion.PRESS_SEC + 0.1)
	assert_almost_eq(window.modulate.a, 0.5, 0.001)
