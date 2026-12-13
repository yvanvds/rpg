extends GutTest
## BvTooltip (scripts/ui/components/bv_tooltip.gd): the type line names the
## rarity, stats carry their signs, it is at most 300 px wide, it stays on
## screen and off the cursor, and it shows after a delay on hover and at
## once on focus.

const LONG_FLAVOR := "A sliver of glowmoss-light set in wood and bound with silver wire, which the wardens give to those the spirits should know, and which hums at night."


func _tooltip() -> BvTooltip:
	var tip := BvTooltip.new()
	add_child_autofree(tip)
	return tip


func test_type_line_names_the_rarity() -> void:
	var tip := _tooltip()
	tip.set_item("Spirit charm", "Amulet", ItemRarity.UNCOMMON)
	var type_line: Label = tip.find_child("TypeLine", true, false)
	assert_string_contains(type_line.text, "Uncommon")
	assert_eq(type_line.text, "Amulet · Uncommon")
	tip.set_item("Flint", "", ItemRarity.COMMON)
	assert_eq(type_line.text, "Common", "a common item names it too")
	var name_label: Label = tip.find_child("Name", true, false)
	assert_eq(name_label.theme_type_variation, UiTokens.TYPE_ITEM_NAME_COMMON)
	tip.set_item("Ember shard", "Material", ItemRarity.RARE)
	assert_eq(name_label.theme_type_variation, UiTokens.TYPE_ITEM_NAME_RARE)
	assert_eq(name_label.get_theme_color(&"font_color"), UiTokens.RARITY_RARE)


func test_bonuses_and_penalties_carry_their_signs() -> void:
	assert_eq(BvTooltip.signed(6), "+6")
	assert_eq(BvTooltip.signed(-2), "−2")
	assert_eq(BvTooltip.signed(-2).unicode_at(0), 0x2212, "a real minus sign")
	assert_eq(BvTooltip.signed(0), "0")
	assert_eq(BvTooltip.signed(1.5), "+1.5")
	var tip := _tooltip()
	tip.set_item("Ember-forged blade", "Blade", ItemRarity.RARE, [["Damage", "12–18"], ["Speed", 2], ["Reach", -1]])
	var stats: Node = tip.find_child("Stats", true, false)
	var up: Label = stats.get_node("Speed/Value")
	var down: Label = stats.get_node("Reach/Value")
	var plain: Label = stats.get_node("Damage/Value")
	assert_eq(up.text, "+2")
	assert_eq(up.theme_type_variation, UiTokens.TYPE_STAT_UP)
	assert_eq(down.text, "−1")
	assert_eq(down.theme_type_variation, UiTokens.TYPE_STAT_DOWN)
	assert_eq(plain.text, "12–18")
	assert_eq(plain.theme_type_variation, UiTokens.TYPE_BODY_SM)


func test_is_at_most_300_px_wide() -> void:
	var tip := _tooltip()
	tip.set_item("Spirit charm", "Amulet", ItemRarity.UNCOMMON, [["Warding", 3]], LONG_FLAVOR, "Tier 2", "40 coin")
	await wait_process_frames(3)
	assert_lte(tip.size.x, float(BvTooltip.MAX_WIDTH))
	var flavor: Label = tip.find_child("FlavorText", true, false)
	assert_gt(flavor.get_line_count(), 1, "long flavour text wraps")
	assert_true(flavor.text.begins_with("“") and flavor.text.ends_with("”"), "flavour text is in quotes")
	tip.set_item("Flint", "Material")
	await wait_process_frames(3)
	assert_lt(tip.size.x, float(BvTooltip.MAX_WIDTH), "a short card is as wide as its text")


func test_placement_flips_to_stay_on_screen_and_off_the_cursor() -> void:
	var screen := Rect2(0, 0, 1920, 1080)
	var tip := Vector2(300, 200)
	var middle := Rect2(800, 400, 56, 56)
	assert_eq(BvTooltip.placement(tip, middle, screen), Vector2(864, 400), "to the right by default")
	var right_edge := Rect2(1850, 400, 56, 56)
	var flipped := BvTooltip.placement(tip, right_edge, screen)
	assert_true(screen.encloses(Rect2(flipped, tip)), "stays on screen at the right edge")
	assert_false(Rect2(flipped, tip).intersects(right_edge), "never covers the slot")
	var corner := Rect2(1850, 1010, 56, 56)
	var cornered := BvTooltip.placement(tip, corner, screen)
	assert_true(screen.encloses(Rect2(cornered, tip)), "stays on screen in the corner")
	var cursor := Vector2(870, 420)
	var placed := BvTooltip.placement(tip, Rect2(800, 400, 56, 56), screen, cursor)
	assert_false(Rect2(placed, tip).has_point(cursor), "never covers the cursor")


func test_floating_tooltip_stays_inside_the_viewport_near_an_edge() -> void:
	var tip := _tooltip()
	var screen := tip.get_viewport_rect()
	var slot := BvSlot.create(preload("res://assets/mossbrook_items/icons/blade.png"))
	slot.position = Vector2(screen.end.x - 60, screen.end.y - 60)
	add_child_autofree(slot)
	tip.set_item("Spirit charm", "Amulet", ItemRarity.UNCOMMON, [["Warding", 3]], LONG_FLAVOR, "Tier 2")
	tip.show_for(slot)
	await wait_process_frames(4)
	assert_true(tip.visible)
	assert_true(screen.grow(0.5).encloses(tip.get_global_rect()), "inside the viewport: %s in %s" % [tip.get_global_rect(), screen])
	assert_false(tip.get_global_rect().intersects(slot.get_global_rect()), "beside the slot, not over it")
	assert_eq(tip.z_index, UiTokens.LAYER_TOOLTIP)


func test_shows_after_a_delay_on_hover_and_at_once_on_focus() -> void:
	var tip := _tooltip()
	var slot := BvSlot.create(preload("res://assets/mossbrook_items/icons/blade.png"))
	slot.position = Vector2(100, 100)
	add_child_autofree(slot)
	var fills := []
	tip.bind(slot, func(t: BvTooltip) -> void:
		fills.append(1)
		t.set_item("Flint", "Material"))
	assert_false(tip.visible)
	slot.mouse_entered.emit()
	assert_false(tip.visible, "not at once on hover")
	assert_true(tip.is_pending())
	assert_between(BvTooltip.HOVER_DELAY_SEC, 0.2, 0.3)
	await wait_seconds(BvTooltip.HOVER_DELAY_SEC + 0.1)
	assert_true(tip.visible, "after about 250 ms")
	assert_eq(tip.get_target(), slot)
	slot.mouse_exited.emit()
	assert_false(tip.visible, "hides when the mouse leaves")
	slot.grab_focus()
	assert_true(tip.visible, "at once on focus")
	assert_eq(fills.size(), 2)
	slot.release_focus()
	assert_false(tip.visible)


func test_card_has_brass_corner_brackets() -> void:
	var tip := _tooltip()
	var style := tip.get_theme_stylebox(&"panel") as BvStyleBox
	assert_eq(style.bracket_top_color, UiTokens.BRASS_300)
	assert_gt(style.bracket_length, 0)
	assert_eq(tip.mouse_filter, Control.MOUSE_FILTER_IGNORE, "it never catches the mouse")


func test_set_game_item_fills_the_card_from_an_item() -> void:
	var world: Node = get_tree().root.get_node("WorldData")
	var tip := _tooltip()
	tip.set_game_item(Item.from_data(world, "glowcap"), world)
	assert_eq(tip.find_child("Name", true, false).text, "Glowcap")
	assert_eq(tip.find_child("TypeLine", true, false).text, "Material · Uncommon")
	var details: Label = tip.find_child("Details", true, false)
	assert_eq(details.text, "Tier 2 · luminous, alchemical", "tier and properties")
	assert_eq(details.theme_type_variation, UiTokens.TYPE_BODY_SM, "in body-sm")
	assert_false(tip.find_child("Stats", true, false).visible, "a material has no stats")
	var salve := Item.from_data(world, "healing_salve")
	tip.set_game_item(salve, world)
	assert_eq(tip.find_child("TypeLine", true, false).text, "Potion · Common")
	assert_eq(details.text, "Tier 1")
	assert_eq(tip.get_text(), "\n".join(["Healing salve", "Potion · Common", "Healing +%d" % int(salve.stats.healing),
			"Tier 1", "“%s”" % salve.description]))
