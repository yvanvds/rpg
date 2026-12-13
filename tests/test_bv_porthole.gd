extends GutTest
## BvPorthole and BvThinking (scripts/ui/components/), the Dialogue's
## portrait and thinking indicator.


func before_each() -> void:
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, false)


func after_each() -> void:
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, false)


func _porthole() -> BvPorthole:
	var porthole := BvPorthole.new()
	add_child_autofree(porthole)
	return porthole


func test_the_porthole_is_132_px_with_a_10_px_bezel() -> void:
	var porthole := _porthole()
	await wait_process_frames(1)
	assert_eq(porthole.get_combined_minimum_size(), Vector2(BvPorthole.SIZE, BvPorthole.SIZE))
	assert_eq(porthole.get_window_rect(), Rect2(10, 10, 112, 112), "the portrait shows inside the bezel")
	assert_eq(porthole.get_theme_constant(&"bezel"), UiThemeBuilder.PORTHOLE_BEZEL)
	for item in [&"bezel", &"well", &"gloss", &"rivet"]:
		assert_true(porthole.has_theme_icon(item), "the theme draws its %s" % item)
	assert_eq(porthole.get_theme_color(&"line_color"), UiTokens.BRASS_900)
	assert_eq(BvPorthole.RIVETS.size(), 8, "eight rivets")


func test_the_portrait_fills_the_well_cut_to_a_circle() -> void:
	var porthole := _porthole()
	var portrait: TextureRect = porthole.get_node("Portrait")
	assert_false(portrait.visible, "no portrait: the empty well")
	porthole.texture = NpcPortrait.load_for("marta")
	await wait_process_frames(1)
	assert_true(portrait.visible)
	assert_eq(portrait.texture, porthole.texture)
	assert_eq(Rect2(portrait.position, portrait.size), porthole.get_window_rect())
	assert_not_null(portrait.material, "cut to a circle")
	porthole.texture = null
	assert_false(portrait.visible)


func test_the_porthole_scales_with_its_size() -> void:
	var porthole := _porthole()
	porthole.size = Vector2(264, 264)
	await wait_process_frames(1)
	assert_eq(porthole.get_window_rect(), Rect2(20, 20, 224, 224))


func test_the_thinking_dots_pulse_one_after_the_other() -> void:
	var thinking := BvThinking.new()
	thinking.label = "Marta is thinking"
	add_child_autofree(thinking)
	await wait_process_frames(1)
	assert_eq(thinking.get_dots().size(), 3)
	assert_eq(thinking.accessibility_name, "Marta is thinking", "said in words")
	assert_eq(thinking.tooltip_text, "Marta is thinking")
	assert_true(thinking.is_animating())
	assert_eq(thinking.get_combined_minimum_size().y, float(UiThemeBuilder.THINKING_HEIGHT), "a line of body-lg")
	await wait_seconds(0.3)
	var alphas := thinking.get_dots().map(func(dot: Panel) -> float: return dot.modulate.a)
	assert_gt(alphas[0], alphas[1], "the first dot leads")
	assert_gt(alphas[1], alphas[2], "the second follows")
	thinking.hide()
	assert_false(thinking.is_animating(), "hidden, the dots stop")


func test_the_pulse_rises_to_its_peak_at_40_percent_and_rests_after_80() -> void:
	assert_eq(BvThinking.pulse(0.0), 0.0)
	assert_almost_eq(BvThinking.pulse(BvThinking.PEAK), 1.0, 0.001)
	assert_almost_eq(BvThinking.pulse(BvThinking.REST), 0.0, 0.001)
	assert_eq(BvThinking.pulse(0.9), 0.0)


func test_the_thinking_dots_stand_still_with_reduced_motion() -> void:
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, true)
	var thinking := BvThinking.new()
	add_child_autofree(thinking)
	await wait_process_frames(2)
	assert_false(thinking.is_animating())
	var y := thinking.get_dots()[0].position.y
	for dot in thinking.get_dots():
		assert_eq(dot.modulate.a, 1.0, "lit")
		assert_eq(dot.position.y, y, "level")
	assert_eq(thinking.get_dots()[0].get_theme_stylebox(&"panel").bg_color, UiTokens.ACCENT_TEXT)
