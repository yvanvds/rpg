extends GutTest
## BvParchment, BvObjective and BvDivider (scripts/ui/components/).


func _page() -> BvParchment:
	var page := BvParchment.new()
	page.title = "The Missing Escapement"
	page.meta = "Given by Fizzwick"
	page.text = "The clock in the square has stopped."
	page.size = Vector2(480, 0)
	add_child_autofree(page)
	return page


func test_a_done_objective_is_struck_and_crossed() -> void:
	var page := _page()
	var done := page.add_objective("Ask Fizzwick about the clock", true)
	var open := page.add_objective("Find the magpie's nest")
	await wait_process_frames(2)
	assert_true(done.is_struck(), "struck through")
	assert_true(done.is_crossed(), "and crossed in its box")
	assert_true(done.get_strike().is_visible_in_tree())
	assert_eq(done.get_strike().get_theme_color(&"strike_color", UiTokens.TYPE_OBJECTIVE_DONE), UiTokens.WAX_RED)
	assert_false(open.is_struck())
	assert_false(open.is_crossed())
	open.done = true
	assert_true(open.is_struck() and open.is_crossed())


func test_objectives_from_a_list() -> void:
	var page := _page()
	page.set_objectives([{"text": "One", "done": true}, {"text": "Two"}])
	assert_eq(page.get_objectives().size(), 2)
	assert_true(page.get_objectives()[0].done)
	assert_false(page.get_objectives()[1].done)


func test_text_is_vellum_ink_and_there_are_no_buttons() -> void:
	var page := _page()
	page.add_objective("Find the nest")
	await wait_process_frames(1)
	for label: Label in page.find_children("*", "Label", true, false):
		var colour := label.get_theme_color(&"font_color")
		assert_true(colour == UiTokens.VELLUM_INK or colour == UiTokens.VELLUM_INK_MUTED, "%s is vellum ink" % label.name)
	assert_eq(page.find_children("*", "BaseButton", true, false).size(), 0)


func test_the_seal_is_optional() -> void:
	var page := _page()
	assert_false(page.seal)
	page.seal = true
	await wait_process_frames(1)
	var seal := page.get_seal_rect()
	assert_eq(seal.size, Vector2(56, 56))
	assert_gt(seal.end.y, page.size.y, "it hangs over the bottom edge")
	assert_not_null(page.get_theme_stylebox(&"seal"))


func test_divider_turns_ink_brown_on_parchment() -> void:
	var dark := BvDivider.new()
	add_child_autofree(dark)
	assert_eq(dark.theme_type_variation, UiTokens.TYPE_DIVIDER)
	assert_eq(dark.get_theme_color(&"gem_color"), UiTokens.BRASS_500)
	var page := _page()
	var on_page := BvDivider.new()
	page.add_content(on_page)
	assert_true(on_page.on_parchment())
	assert_eq(on_page.theme_type_variation, UiTokens.TYPE_DIVIDER_VELLUM)
	assert_eq(on_page.get_theme_color(&"gem_color"), UiTokens.WAX_RED)
	assert_eq(on_page.get_theme_color(&"line_color"), UiTokens.VELLUM_INK_MUTED)


func test_content_goes_before_the_objectives_and_a_footer_after() -> void:
	var page := _page()
	page.add_objective("Find the nest")
	var footer := Label.new()
	footer.name = "Reward"
	page.add_footer(footer)
	var content := BvDivider.new()
	content.name = "Content"
	page.add_content(content)
	page.set_objectives([{"text": "One"}, {"text": "Two", "done": true}])
	var order := page.get_node("Page").get_children().map(func(child: Node) -> String: return child.name)
	assert_eq(order.slice(-3), ["Content", "Objectives", "Reward"])


func test_plain_divider_and_size() -> void:
	var divider := BvDivider.new()
	divider.plain = true
	add_child_autofree(divider)
	assert_true(divider.plain)
	assert_gt(divider.get_combined_minimum_size().y, 0.0)
	assert_eq(divider.size_flags_horizontal, Control.SIZE_EXPAND_FILL)
