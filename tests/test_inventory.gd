extends GutTest
## Inventory: stacking, the slot cap, all-or-nothing adds and removes, an
## NPC's inventory from its sheet, and saving and loading through the
## SaveSystem autoload (to a test-only folder).

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const TEST_ROOT := "user://test_saves/inventory"

var _world: WorldDataScript


func before_each() -> void:
	_world = autofree(WorldDataScript.new())
	_world.load_dir(WorldDataScript.DEFAULT_DIR)


func _item(id: String) -> Item:
	return Item.from_data(_world, id)


func test_the_same_material_stacks_in_one_slot() -> void:
	var inventory := Inventory.new(4)
	watch_signals(inventory)
	assert_true(inventory.add(_item("glowcap")))
	assert_true(inventory.add(_item("glowcap"), 2))
	assert_true(inventory.add(_item("flint")))
	assert_eq(inventory.used_slots(), 2)
	assert_eq(inventory.count_of("glowcap"), 3)
	assert_eq(inventory.stacks()[0].count, 3)
	assert_eq(inventory.stacks()[1].item.id, "flint")
	assert_signal_emit_count(inventory, "changed", 3)


func test_a_full_stack_spills_into_a_new_slot() -> void:
	var inventory := Inventory.new(3)
	assert_true(inventory.add(_item("river_reed"), Inventory.STACK_LIMIT + 5))
	assert_eq(inventory.used_slots(), 2)
	assert_eq(inventory.stacks().map(func(s: Dictionary) -> int: return s.count), [Inventory.STACK_LIMIT, 5])
	assert_eq(inventory.room_for(_item("river_reed")), Inventory.STACK_LIMIT - 5 + Inventory.STACK_LIMIT)


func test_the_slot_cap_refuses_a_new_kind_but_still_stacks() -> void:
	var inventory := Inventory.new(2)
	assert_true(inventory.add(_item("glowcap")))
	assert_true(inventory.add(_item("flint")))
	assert_false(inventory.can_add(_item("oak_branch")))
	assert_false(inventory.add(_item("oak_branch")), "no slot left")
	assert_eq(inventory.count_of("oak_branch"), 0)
	assert_true(inventory.add(_item("glowcap"), 5), "an existing stack still takes more")
	assert_false(inventory.add(_item("glowcap"), Inventory.STACK_LIMIT), "but not past its slots")
	assert_eq(inventory.count_of("glowcap"), 6, "a refused add adds none of it")


func test_an_npc_inventory_has_no_cap() -> void:
	var inventory := Inventory.new()
	for id in _world.materials:
		assert_true(inventory.add(_item(id), 500))
	assert_eq(inventory.room_for(_item("flint")), -1)


func test_remove_is_all_or_nothing() -> void:
	var inventory := Inventory.new(5)
	inventory.add(_item("bread"), 4)
	assert_false(inventory.remove("bread", 5), "not that many")
	assert_eq(inventory.count_of("bread"), 4)
	assert_false(inventory.remove("ale"), "none at all")
	assert_true(inventory.remove("bread", 3))
	assert_eq(inventory.count_of("bread"), 1)
	assert_true(inventory.remove("bread"))
	assert_true(inventory.is_empty(), "an empty stack frees its slot")


func test_an_npc_sheet_fills_an_inventory() -> void:
	var inventory := Inventory.from_entries(_world, _world.get_npc("marta").inventory)
	assert_eq(inventory.count_of("bread"), 4)
	assert_eq(inventory.count_of("ale"), 10)
	assert_eq(inventory.get_item("glowcap_stew").base_type, "food")


func test_save_and_load_round_trip_through_the_save_system() -> void:
	var saves := get_tree().root.get_node("SaveSystem")
	var saved_root: String = saves.root_dir
	saves.root_dir = TEST_ROOT
	saves.delete_slot()
	var pack := Inventory.new(24)
	pack.add(_item("glowcap"), 3)
	pack.add(_item("ember_shard"))
	pack.add(_item("healing_salve"), 2)
	pack.add(Item.from_dict({"id": "sparkblade", "kind": "item", "name": "Sparkblade", "base_type": "blade",
			"tier": 3, "tint": "#40c0ff", "stats": {"damage": 9}, "description": "It hums."}))
	saves.register_section("test_inventory", pack.to_dict, pack.load_dict)
	var before := pack.to_dict()
	assert_eq(saves.save_game(), OK)

	pack.clear()
	pack.add(_item("flint"))
	assert_eq(saves.load_game(), OK)
	assert_eq(pack.to_dict(), before, "the pack comes back exactly")
	assert_eq(pack.count_of("glowcap"), 3)
	assert_eq(pack.get_item("sparkblade").stats, {"damage": 9.0}, "a crafted item comes back whole")
	assert_eq(pack.count_of("flint"), 0)
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
			saves.slot_path().path_join("world.json")))
	assert_eq(world.test_inventory.stacks[0], {"count": 3.0, "item": {"id": "glowcap", "kind": "material",
			"name": "Glowcap", "tier": 2.0, "tint": "#9ee0cc", "properties": ["luminous", "alchemical"],
			"description": _world.get_material("glowcap").description}}, "readable in world.json")

	saves.unregister_section("test_inventory")
	saves.delete_slot()
	saves.new_game()
	saves.root_dir = saved_root


func test_a_bad_stack_in_a_save_is_skipped() -> void:
	var pack := Inventory.new(4)
	pack.load_dict({"stacks": [{"item": {"id": "x"}, "count": 2}, "junk",
			{"item": _item("flint").to_dict(), "count": 2}]})
	assert_eq(pack.used_slots(), 1)
	assert_eq(pack.count_of("flint"), 2)
	assert_push_error("cannot read")


func test_what_belongs_to_somebody_else_stays_apart_through_save_and_load() -> void:
	var pack := Inventory.new(3)
	pack.add(_item("flint").owned_by("ada"), 2)
	pack.add(_item("flint"), 3)
	pack.add(_item("flint").owned_by("ada"), 1)
	assert_eq(pack.used_slots(), 2, "Ada's and the player's own")
	assert_eq(pack.count_of("flint"), 6)
	assert_eq(pack.get_item("flint").owner, "", "the player's own comes first")
	assert_eq(pack.get_item("flint", "ada").owner, "ada")
	assert_null(pack.get_item("flint", "bo"))

	var copy := Inventory.new(3)
	copy.load_dict(JSON.parse_string(JSON.stringify(pack.to_dict())))
	assert_eq(copy.to_dict(), pack.to_dict())
	assert_eq(copy.get_item("flint", "ada").owner, "ada")

	assert_eq(copy.take("flint", 7), [] as Array[Dictionary], "all or nothing")
	var taken := copy.take("flint", 4)
	assert_eq(taken.map(func(stack: Dictionary) -> Array: return [stack.item.owner, stack.count]), [["", 3], ["ada", 1]])
	assert_eq(copy.count_of("flint"), 2)
	assert_false(copy.remove("flint", 1, ""), "none of their own is left")
	assert_true(copy.remove("flint", 1, "ada"))

	var small := Inventory.new(1)
	assert_true(small.can_add(taken[0].item, 1))
	assert_false(small.can_add_all(taken), "two owners need two slots")
	assert_true(copy.can_add_all(taken))
	assert_eq(copy.count_of("flint"), 1, "asking changes nothing")
