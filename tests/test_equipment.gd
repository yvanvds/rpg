extends GutTest
## What the player wears (Equipment; docs/design/items.md): equipping
## and unequipping move an item between the pack and its slot, all or
## nothing; a filled slot swaps; a full pack refuses to take gear off, with
## a reason; the equipment saves and loads whole. An NPC wears what its
## sheet gives, without a pack (Equipment.from_entries). Everyone starts with
## plain underwear on (#299): the player may take it off, and a save remembers
## that; an NPC keeps some on.

const WorldDataScript := preload("res://scripts/world/world_data.gd")

var _world: WorldDataScript
var _pack: Inventory
var _equipment: Equipment


func before_all() -> void:
	_world = WorldDataScript.new()
	_world.load_dir(WorldDataScript.DEFAULT_DIR)


func after_all() -> void:
	_world.free()


func before_each() -> void:
	_pack = Inventory.new(4)
	_equipment = Equipment.new(_world)


func _add(id: String, count := 1) -> void:
	assert_true(_pack.add(Item.from_data(_world, id), count), "%d × %s in the pack" % [count, id])


## Fills the pack's free slots with different materials.
func _fill_pack() -> void:
	for id in ["flint", "oak_branch", "river_reed", "river_clay"]:
		if _pack.used_slots() < _pack.max_slots:
			_add(id)
	assert_eq(_pack.used_slots(), _pack.max_slots, "the pack is full")


func test_equip_and_unequip_move_the_item_between_the_pack_and_its_slot() -> void:
	_add("leather_jerkin")
	_add("open_helmet")
	_add("iron_sword")
	watch_signals(_equipment)
	assert_eq(_equipment.equip(_pack, "leather_jerkin"), "")
	assert_false(_pack.has("leather_jerkin"), "out of the pack")
	assert_eq(_equipment.get_item("chest").id, "leather_jerkin", "into the chest slot")
	assert_signal_emitted(_equipment, "changed")
	assert_eq(_equipment.equip(_pack, "open_helmet"), "")
	assert_eq(_equipment.equip(_pack, "iron_sword"), "")
	assert_eq(_equipment.get_item("head").id, "open_helmet")
	assert_eq(_equipment.get_item("weapon").id, "iron_sword")
	assert_true(_pack.is_empty())

	assert_eq(_equipment.unequip(_pack, "head"), "")
	assert_null(_equipment.get_item("head"), "the slot is empty")
	assert_eq(_pack.count_of("open_helmet"), 1, "the helmet is back in the pack")
	assert_eq(_equipment.unequip(_pack, "head"), "Nothing is worn there.")


func test_taking_gear_off_into_a_full_pack_is_refused_with_a_reason() -> void:
	_add("leather_jerkin")
	assert_eq(_equipment.equip(_pack, "leather_jerkin"), "")
	_fill_pack()
	var before := _pack.to_dict()
	var problem := _equipment.unequip(_pack, "chest")
	assert_eq(problem, "Your pack is full: make room to take off the Leather jerkin.")
	assert_true(problem.begins_with(Equipment.PACK_FULL_PREFIX))
	assert_eq(_equipment.unequip_problem(_pack, "chest"), problem, "said before trying, too")
	assert_eq(_equipment.get_item("chest").id, "leather_jerkin", "it stays on")
	assert_eq(_pack.to_dict(), before, "the pack is as it was")


func test_equipping_into_a_filled_slot_swaps_the_items() -> void:
	_add("open_helmet")
	_add("full_helm")
	assert_eq(_equipment.equip(_pack, "open_helmet"), "")
	assert_eq(_equipment.equip(_pack, "full_helm"), "")
	assert_eq(_equipment.get_item("head").id, "full_helm", "the new one is worn")
	assert_eq(_pack.count_of("open_helmet"), 1, "the old one is back in the pack")
	assert_false(_pack.has("full_helm"))


func test_a_swap_with_a_full_pack_works_when_the_new_item_frees_its_slot() -> void:
	_add("open_helmet")
	assert_eq(_equipment.equip(_pack, "open_helmet"), "")
	_add("full_helm")
	_fill_pack()
	assert_eq(_equipment.equip(_pack, "full_helm"), "", "the full helm's slot takes the open helmet")
	assert_eq(_equipment.get_item("head").id, "full_helm")
	assert_eq(_pack.count_of("open_helmet"), 1)


func test_a_swap_with_no_room_for_the_old_item_is_refused() -> void:
	_add("open_helmet")
	assert_eq(_equipment.equip(_pack, "open_helmet"), "")
	_add("full_helm", 2)  # Taking one of two frees no slot.
	_fill_pack()
	var before := _pack.to_dict()
	assert_eq(_equipment.equip_problem(_pack, "full_helm"),
			"Your pack is full: make room to take off the Open helmet.")
	assert_eq(_equipment.equip(_pack, "full_helm"), "Your pack is full: make room to take off the Open helmet.")
	assert_eq(_equipment.get_item("head").id, "open_helmet", "nothing changed")
	assert_eq(_pack.to_dict(), before)


func test_only_gear_can_be_equipped() -> void:
	_add("bread")
	_add("glowcap")
	assert_eq(_equipment.equip(_pack, "bread"), "Bread cannot be worn.")
	assert_eq(_equipment.equip(_pack, "glowcap"), "Glowcap cannot be worn.")
	assert_eq(_equipment.equip(_pack, "iron_sword"), "It is not in your pack.")
	assert_true(_equipment.is_empty())
	assert_eq(_pack.count_of("bread"), 1)


func test_equipping_from_a_stack_takes_one() -> void:
	_add("iron_sword", 3)
	assert_eq(_equipment.equip(_pack, "iron_sword"), "")
	assert_eq(_pack.count_of("iron_sword"), 2)
	assert_eq(_equipment.get_item("weapon").id, "iron_sword")


func test_the_equipment_saves_and_loads_whole_with_its_colours() -> void:
	var jerkin := Item.from_data(_world, "leather_jerkin")
	jerkin.id = "crafted_red_jerkin"
	jerkin.tint = Color.html("#aa2020")
	jerkin.tints = {"secondary": Color.html("#202020"), "trim": Color.html("#d0a050")}
	_pack.add(jerkin)
	_add("iron_sword")
	_equipment.equip(_pack, "crafted_red_jerkin")
	_equipment.equip(_pack, "iron_sword")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_equipment.to_dict()))
	assert_eq(saved.slots.keys(), ["chest", "under_bottom", "under_top", "weapon"])

	var again := Equipment.new(_world)
	watch_signals(again)
	again.load_dict(saved)
	assert_signal_emitted(again, "changed")
	assert_eq(again.get_item("chest").to_dict(), _equipment.get_item("chest").to_dict(), "the jerkin, whole")
	assert_eq(again.get_item("chest").gear_tints(), jerkin.gear_tints(), "in its colours")
	assert_eq(again.get_item("weapon").id, "iron_sword")
	assert_null(again.get_item("head"))

	again.load_dict({})
	assert_eq(again.worn().keys(), Equipment.UNDER_SLOTS, "an empty section is the plain underwear and no more")


func test_a_broken_save_entry_is_skipped() -> void:
	var again := Equipment.new(_world)
	again.load_dict({"slots": {"feet": Item.from_data(_world, "iron_sword").to_dict(), "head": {"id": "x"},
			"weapon": Item.from_data(_world, "iron_sword").to_dict()}})
	assert_push_error_count(2, "an unknown slot and an unreadable item")
	assert_eq(again.worn().keys(), ["weapon"] + Equipment.UNDER_SLOTS, "the rest loads")


func test_an_npcs_equipment_is_worn_from_its_sheet_without_a_pack() -> void:
	var worn := Equipment.from_entries(_world, {"chest": "homespun_tunic", "head": "red_headscarf"})
	assert_eq(worn.get_item("chest").id, "homespun_tunic")
	assert_eq(worn.get_item("head").id, "red_headscarf")
	assert_null(worn.get_item("weapon"), "the weapon slot stays empty")
	assert_eq(worn.world, _world)


func test_an_npcs_equipment_leaves_out_what_does_not_fit() -> void:
	var worn := Equipment.from_entries(_world, {"chest": "red_headscarf", "head": "crown", "feet": "smiths_jerkin"})
	assert_push_error_count(3, "each misfit is an error")
	assert_eq(worn.worn().keys(), Equipment.UNDER_SLOTS, "nothing but underwear is worn")


func test_underwear_comes_off_and_a_save_remembers_it() -> void:
	_equipment.wear_underwear()
	for slot: String in Equipment.UNDERWEAR:
		assert_eq(_equipment.get_item(slot).id, Equipment.UNDERWEAR[slot], "the plain set is on")
	assert_eq(_equipment.unequip(_pack, "under_top"), "")
	assert_eq(_pack.count_of("linen_chest_band"), 1, "it goes in the pack")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_equipment.to_dict()))
	var again := Equipment.new(_world)
	again.load_dict(saved)
	assert_null(again.get_item("under_top"), "what was off stays off")
	assert_eq(again.get_item("under_bottom").id, "linen_drawers", "what was on stays on")
	assert_eq(_equipment.equip(_pack, "linen_chest_band"), "")
	assert_eq(_equipment.get_item("under_top").id, "linen_chest_band", "on again")
	assert_true(_pack.is_empty())


func test_the_top_is_left_off_when_the_body_has_no_bust() -> void:
	_equipment.wear_underwear(false)
	assert_eq(_equipment.worn().keys(), ["under_bottom"], "only the drawers")
	var again := Equipment.new(_world)
	again.load_dict(JSON.parse_string(JSON.stringify(_equipment.to_dict())))
	assert_eq(again.worn().keys(), ["under_bottom"], "after a load too")
	_pack.add(Item.from_data(_world, "linen_chest_band"))
	assert_eq(again.equip(_pack, "linen_chest_band"), "", "the player may put one on")
	for entry: Variant in [null, ""]:
		var npc := Equipment.from_entries(_world, {"under_top": entry}, false)
		assert_eq(npc.worn().keys(), ["under_bottom"], "a sheet may say that there is none")
		assert_not_null(Equipment.from_entries(_world, {"under_top": entry}, true).get_item("under_top"), "but not with a bust")
	assert_eq(Equipment.from_entries(_world, {"under_top": "linen_chest_band"}, false).get_item("under_top").id,
			"linen_chest_band", "or name one, on any body")


func test_a_new_character_can_start_in_another_set() -> void:
	var dye := Color.html("#4d6a8a")
	_equipment.wear_underwear(true, UnderwearSets.items("wrap", _world, dye))
	assert_eq(_equipment.get_item("under_top").id, "chest_wrap")
	assert_eq(_equipment.get_item("under_bottom").id, "hip_wrap")
	var again := Equipment.new(_world)
	again.load_dict(JSON.parse_string(JSON.stringify(_equipment.to_dict())))
	var bottom := again.get_item("under_bottom")
	assert_eq(bottom.id, "hip_wrap", "a save keeps it")
	assert_eq(bottom.gear_tints().primary.to_html(false), dye.to_html(false), "and its dye")
	_pack.add(Item.from_data(_world, "undershirt"))
	assert_eq(again.equip(_pack, "undershirt"), "", "a top of one set goes with the bottom of another")
	assert_eq(again.get_item("under_bottom").id, "hip_wrap")


func test_a_save_from_before_there_was_underwear_has_the_plain_set_on() -> void:
	var old := {"slots": {"chest": Item.from_data(_world, "leather_jerkin").to_dict()}}
	_equipment.load_dict(old)
	assert_eq(_equipment.worn().keys(), ["chest", "under_top", "under_bottom"])
	assert_eq(_equipment.get_item("under_bottom").id, "linen_drawers")


func test_an_npc_never_goes_without_underwear() -> void:
	var worn := Equipment.from_entries(_world, {"chest": "homespun_tunic"})
	for slot: String in Equipment.UNDERWEAR:
		assert_eq(worn.get_item(slot).id, Equipment.UNDERWEAR[slot], "%s: the plain one" % slot)
		assert_ne(worn.unequip(_pack, slot), "", "it stays on")
		assert_not_null(worn.get_item(slot))
	assert_true(_pack.is_empty())
	assert_eq(worn.unequip(_pack, "chest"), "", "the rest comes off")
	var dyed := Item.from_data(_world, "linen_drawers")
	dyed.id = "dyed_drawers"
	_pack.add(dyed)
	assert_eq(worn.equip(_pack, "dyed_drawers"), "", "and it can be changed for another")
	assert_eq(worn.get_item("under_bottom").id, "dyed_drawers")
	worn.load_dict({"slots": {"under_top": null, "under_bottom": null}})
	assert_eq(worn.worn().keys(), Equipment.UNDER_SLOTS, "nor does a save take it off")


func test_the_one_that_is_put_on_is_the_one_that_was_chosen() -> void:
	_pack.add(Item.from_data(_world, "iron_sword"), 1)
	_pack.add(Item.from_data(_world, "iron_sword").owned_by("brannoc"), 1)
	assert_eq(_equipment.equip(_pack, "iron_sword", "brannoc"), "")
	assert_eq(_equipment.get_item("weapon").owner, "brannoc")
	assert_eq(_pack.get_item("iron_sword").owner, "", "the player's own is still in the pack")
	var copy := Equipment.new(_world)
	copy.load_dict(JSON.parse_string(JSON.stringify(_equipment.to_dict())))
	assert_eq(copy.get_item("weapon").owner, "brannoc")
	assert_eq(_equipment.equip(_pack, "iron_sword"), "", "they swap")
	assert_eq([_equipment.get_item("weapon").owner, _pack.get_item("iron_sword").owner], ["", "brannoc"])
