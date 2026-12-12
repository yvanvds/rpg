extends GutTest
## ItemRarity: the one mapping from an item's tier to the rarity the UI
## shows (docs/DESIGN.md, "Items").


func test_tiers_map_to_common_uncommon_and_rare() -> void:
	assert_eq(ItemRarity.for_tier(1), ItemRarity.COMMON)
	assert_eq(ItemRarity.for_tier(2), ItemRarity.UNCOMMON)
	assert_eq(ItemRarity.for_tier(3), ItemRarity.RARE)


func test_an_unknown_tier_is_common() -> void:
	for tier in [0, -1, 4, 99]:
		assert_eq(ItemRarity.for_tier(tier), ItemRarity.COMMON, "tier %d" % tier)


func test_every_world_tier_has_a_rarity_and_epic_and_legendary_are_unused() -> void:
	var used := []
	for tier in range(1, 4):
		used.append(ItemRarity.for_tier(tier))
	assert_does_not_have(used, ItemRarity.EPIC)
	assert_does_not_have(used, ItemRarity.LEGENDARY)


func test_an_item_takes_its_tiers_rarity() -> void:
	var item := Item.new()
	item.tier = 2
	assert_eq(ItemRarity.of(item), ItemRarity.UNCOMMON)


func test_rarity_names_are_words_for_the_player() -> void:
	assert_eq(ItemRarity.label(ItemRarity.LEGENDARY), "Legendary")
	assert_eq(ItemRarity.label(&"nonsense"), "Common")
	assert_eq(ItemRarity.normalized(&"nonsense"), ItemRarity.COMMON)
