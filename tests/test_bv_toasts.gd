extends GutTest
## BvToasts (scripts/ui/components/bv_toasts.gd): toasts stack newest on
## top, at most 3, and expire.

var _saved_motion: Variant


func before_each() -> void:
	_saved_motion = ProjectSettings.get_setting(UiMotion.REDUCE_MOTION_SETTING, false)
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, true)


func after_each() -> void:
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, _saved_motion)


func _toasts() -> BvToasts:
	var toasts := BvToasts.new()
	toasts.size = Vector2(BvToasts.MAX_WIDTH, 400)
	add_child_autofree(toasts)
	return toasts


func test_toasts_stack_newest_on_top() -> void:
	var toasts := _toasts()
	var first := toasts.push("Quest updated", "The missing escapement", "Find the nest.")
	var second := toasts.push("Item acquired", "Glowcap", "", null, ItemRarity.UNCOMMON)
	await wait_process_frames(1)
	assert_eq(toasts.get_toasts(), [second, first] as Array[PanelContainer])
	assert_lt(second.position.y, first.position.y, "newest on top")
	assert_gte(first.position.y, second.get_rect().end.y, "they don't overlap")
	assert_almost_eq(first.get_rect().end.x, toasts.size.x, 0.5, "right-aligned")
	assert_almost_eq(second.get_rect().end.x, toasts.size.x, 0.5)


func test_at_most_three_show() -> void:
	var toasts := _toasts()
	var oldest := toasts.push("One", "First")
	for i in 3:
		toasts.push("More", "Toast %d" % i)
	await wait_process_frames(1)
	assert_eq(toasts.get_toasts().size(), BvToasts.MAX_VISIBLE)
	assert_false(is_instance_valid(oldest) and oldest in toasts.get_toasts(), "the oldest went")


func test_toasts_expire() -> void:
	var toasts := _toasts()
	toasts.lifetime_sec = 0.2
	toasts.legendary_lifetime_sec = 0.6
	var plain := toasts.push("Quest updated", "The missing escapement")
	var legendary := toasts.push("Item acquired", "Sunforged escapement", "", null, ItemRarity.LEGENDARY)
	assert_eq(toasts.get_toasts().size(), 2)
	await wait_seconds(0.4)
	assert_eq(toasts.get_toasts(), [legendary] as Array[PanelContainer], "legendary loot stays longer")
	assert_false(is_instance_valid(plain) and plain.is_inside_tree() and not plain.is_queued_for_deletion(), "the expired toast is removed")
	await wait_seconds(0.4)
	assert_eq(toasts.get_toasts().size(), 0)


func test_a_hovered_toast_waits() -> void:
	var toasts := _toasts()
	toasts.lifetime_sec = 0.2
	var toast := toasts.push("Quest updated", "The missing escapement")
	toast.mouse_entered.emit()
	await wait_seconds(0.4)
	assert_eq(toasts.get_toasts().size(), 1, "paused while the mouse is on it")
	toast.mouse_exited.emit()
	await wait_seconds(0.4)
	assert_eq(toasts.get_toasts().size(), 0)


func test_rarity_and_kind_colour_the_toast() -> void:
	var toasts := _toasts()
	var loot := toasts.push("Item acquired", "Ember shard", "", null, ItemRarity.RARE)
	assert_eq(loot.theme_type_variation, UiTokens.TYPE_TOAST_RARE)
	assert_eq((loot.get_theme_stylebox(&"panel") as BvStyleBox).border_color, UiTokens.RARITY_RARE, "a rarity edge")
	assert_eq((loot.find_child("Title", true, false) as Label).theme_type_variation, UiTokens.TYPE_ITEM_NAME_RARE)
	var warning := toasts.push("Pack full", "Too heavy to carry", "", null, &"", BvToasts.KIND_WARNING)
	assert_eq((warning.find_child("Title", true, false) as Label).theme_type_variation, UiTokens.TYPE_TITLE_WARNING)
	var plain := toasts.push("Quest updated", "The missing escapement")
	assert_eq(plain.theme_type_variation, UiTokens.TYPE_TOAST)
	assert_eq((plain.find_child("Title", true, false) as Label).theme_type_variation, UiTokens.TYPE_WINDOW_TITLE)
	assert_true((plain.find_child("Eyebrow", true, false) as Label).uppercase)
	assert_false((plain.find_child("Body", true, false) as Label).visible, "no body, no line")


func test_width_follows_the_text_within_limits() -> void:
	var toasts := _toasts()
	var short := toasts.push("Item", "Flint")
	var long := toasts.push("Quest updated", "A very long quest title that will never fit on one toast line")
	await wait_process_frames(1)
	assert_eq(short.size.x, float(BvToasts.MIN_WIDTH))
	assert_eq(long.size.x, float(BvToasts.MAX_WIDTH))
	assert_eq(toasts.z_index, UiTokens.LAYER_TOAST)
