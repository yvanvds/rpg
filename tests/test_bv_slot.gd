extends GutTest
## BvSlot, BvGrid, BvKeycap and BvKeyhint (scripts/ui/components/).

const ICON := preload("res://assets/mossbrook_items/icons/blade.png")


func _slot(texture: Texture2D = ICON, amount := 1, rarity: StringName = ItemRarity.COMMON) -> BvSlot:
	var slot := BvSlot.create(texture, amount, rarity)
	add_child_autofree(slot)
	return slot


func test_rarity_sets_the_edge_and_common_keeps_iron() -> void:
	var common := _slot()
	assert_eq(common.theme_type_variation, UiTokens.TYPE_SLOT)
	assert_eq((common.get_theme_stylebox(&"normal") as BvStyleBox).border_color, UiTokens.IRON_500, "common keeps the iron edge")
	var expected := {
		ItemRarity.UNCOMMON: UiTokens.RARITY_UNCOMMON, ItemRarity.RARE: UiTokens.RARITY_RARE,
		ItemRarity.EPIC: UiTokens.RARITY_EPIC, ItemRarity.LEGENDARY: UiTokens.RARITY_LEGENDARY,
	}
	for rarity in expected:
		var slot := _slot(ICON, 1, rarity)
		var style := slot.get_theme_stylebox(&"normal") as BvStyleBox
		assert_eq(style.border_color, expected[rarity], "%s edge" % rarity)
		assert_eq(Color(style.vignette_color, 1.0), expected[rarity], "%s glow" % rarity)
	assert_eq((common.get_theme_stylebox(&"normal") as BvStyleBox).vignette_size, 0, "no glow on common")


func test_count_shows_only_for_stacks() -> void:
	var single := _slot(ICON, 1)
	assert_false(single.get_count_label().visible, "a single item has no count")
	var stack := _slot(ICON, 12)
	assert_true(stack.get_count_label().visible)
	assert_eq(stack.get_count_label().text, "12")
	stack.count = 1
	assert_false(stack.get_count_label().visible)


func test_the_empty_variant_has_no_icon() -> void:
	var empty := _slot(null)
	assert_true(empty.is_empty())
	assert_null(empty.get_icon())
	var icon: TextureRect = empty.get_node("Icon")
	assert_false(icon.visible)
	assert_null(icon.texture)
	assert_eq(empty.theme_type_variation, UiTokens.TYPE_SLOT_EMPTY)
	assert_false(empty.get_count_label().visible)
	var filled := _slot(ICON, 3, ItemRarity.RARE)
	filled.clear()
	assert_true(filled.is_empty())
	assert_null(filled.get_icon())
	assert_eq(filled.theme_type_variation, UiTokens.TYPE_SLOT_EMPTY)


func test_sizes_and_icon_padding() -> void:
	var slot := _slot()
	await wait_process_frames(2)
	assert_eq(slot.size, Vector2(56, 56))
	var icon := slot.get_icon()
	assert_true(Rect2(Vector2.ZERO, slot.size).encloses(icon.get_rect()), "the icon sits inside the well")
	assert_gt(icon.position.x, 0.0)
	var large := BvSlot.create(ICON, 1, ItemRarity.COMMON, true)
	add_child_autofree(large)
	await wait_process_frames(2)
	assert_eq(large.size, Vector2(72, 72))


func test_selected_slot_has_a_brass_outline_and_keeps_focus_ring() -> void:
	var slot := _slot()
	var selected := slot.get_theme_stylebox(&"selected") as StyleBoxFlat
	assert_eq(selected.border_color, UiTokens.BRASS_300)
	assert_eq(selected.expand_margin_left, 4.0, "2 px, 2 px away")
	assert_eq((slot.get_theme_stylebox(&"focus") as StyleBoxFlat).border_color, UiTokens.AETHER_400)
	assert_eq(slot.focus_mode, Control.FOCUS_ALL, "slots are reachable by keyboard")


func test_set_item_takes_the_rarity_from_the_tier() -> void:
	var world: Node = get_node("/root/WorldData")
	var slot := _slot(null)
	slot.set_item(Item.from_data(world, "ember_shard"), 2, world)
	assert_eq(slot.rarity, ItemRarity.RARE, "tier 3")
	assert_not_null(slot.get_icon())
	assert_eq(slot.get_count_label().text, "2")


func test_grid_lays_slots_space_1_apart() -> void:
	var grid := BvGrid.create(4)
	add_child_autofree(grid)
	var slots := grid.add_slots(8)
	await wait_process_frames(2)
	assert_eq(grid.get_slots().size(), 8)
	assert_eq(slots[1].position.x - slots[0].get_rect().end.x, float(UiTokens.SPACE_1))
	assert_eq(slots[4].position.y - slots[0].get_rect().end.y, float(UiTokens.SPACE_1))
	assert_eq(slots[4].position.x, slots[0].position.x, "4 columns")


func test_keycap_and_keyhint() -> void:
	var key := BvKeycap.create("Esc")
	add_child_autofree(key)
	assert_eq((key.get_node("Key") as Label).text, "Esc")
	assert_eq(key.theme_type_variation, UiTokens.TYPE_KEYCAP)
	var hint := BvKeyhint.create(["Shift", "W"], "Run")
	add_child_autofree(hint)
	await wait_process_frames(1)
	assert_eq(hint.get_keycaps().size(), 2)
	var action: Label = hint.get_node("Action")
	assert_eq(action.text, "Run")
	assert_true(action.uppercase)
	assert_lt(hint.get_keycaps()[0].get_global_rect().position.x, action.get_global_rect().position.x, "the key comes first")
