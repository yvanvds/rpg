extends GutTest
## The recipe book (RecipeBook; docs/DESIGN.md, "Crafting"): recipes found
## by their materials, and saved per save slot through the SaveSystem (the
## "recipes" section of world.json), to a test-only folder.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const TEST_ROOT := "user://test_saves/recipe_book"

var _world: WorldDataScript
var _saves: Node
var _saved_root := ""


func before_all() -> void:
	_world = WorldDataScript.new()
	_world.load_dir(WorldDataScript.DEFAULT_DIR)
	_saves = get_tree().root.get_node("SaveSystem")
	_saved_root = _saves.root_dir
	_saves.root_dir = TEST_ROOT


func after_all() -> void:
	_saves.unregister_section("recipes")
	_saves.delete_slot()
	_saves.new_game()
	_saves.root_dir = _saved_root
	_world.free()


func _item(item_name: String, base_type: String, tint: String, stats: Dictionary) -> Item:
	var item := Item.new()
	item.kind = Item.KIND_ITEM
	item.display_name = item_name
	item.id = CraftingRules.item_id_for(item_name)
	item.base_type = base_type
	item.tier = 2
	item.tint = Color.html(tint)
	item.stats = stats
	item.description = "Made at the bench."
	return item


func _filled_book() -> RecipeBook:
	var book := RecipeBook.new()
	book.add({"brass_cog": 1, "glowmoss": 1}, {"brass_cog": 1, "glowmoss": 1},
			_item("Glowmoss goggles", "goggles", "#78e090", {"insight": 9.0, "defense": 3.0}), "see in the dark")
	book.add({"glowcap": 2, "dried_herbs": 1}, {"glowcap": 2, "dried_herbs": 1},
			_item("Glowcap tonic", "potion", "#9ee0cc", {"healing": 12.0}), "a tonic that glows")
	book.add({"brass_cog": 1, "glowmoss": 1}, {"brass_cog": 1},
			_item("Cog charm", "trinket", "#d0a050", {"luck": 4.0}), "a lucky charm")
	return book


func test_recipes_are_found_by_their_materials() -> void:
	var book := _filled_book()
	assert_eq(book.size(), 3)
	var names := book.find({"glowmoss": 1, "brass_cog": 1}).map(func(r: Dictionary) -> String: return r.item.name)
	assert_eq(names, ["Glowmoss goggles", "Cog charm"], "one key, two recipes")
	assert_eq(book.find({"glowcap": 2, "dried_herbs": 1})[0].item.name, "Glowcap tonic")
	assert_eq(book.find({"glowcap": 1, "dried_herbs": 1}), [] as Array[Dictionary])
	assert_eq(book.find_item("crafted_cog_charm").consumed, {"brass_cog": 1})


func test_the_same_invention_is_not_added_twice() -> void:
	var book := _filled_book()
	book.add({"brass_cog": 1, "glowmoss": 1}, {"brass_cog": 1, "glowmoss": 1},
			_item("Glowmoss goggles", "goggles", "#78e090", {"insight": 9.0, "defense": 3.0}))
	assert_eq(book.size(), 3)


func test_the_recipe_book_round_trips_through_save_and_load() -> void:
	var book := _filled_book()
	_saves.new_game()
	_saves.register_section("recipes", book.to_dict, book.load_dict)
	var expected := book.to_dict()
	assert_eq(_saves.save_game(), OK)

	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
			_saves.slot_path().path_join("world.json")))
	assert_has(world, "recipes", "saved as the \"recipes\" section of world.json")
	assert_eq(world.recipes.recipes.size(), 3)
	assert_eq(world.recipes.recipes[0].item.name, "Glowmoss goggles")
	assert_eq(world.recipes.recipes[0].materials, {"brass_cog": 1.0, "glowmoss": 1.0})

	# A new game forgets it; loading the slot brings it back.
	var loaded := RecipeBook.new()
	_saves.new_game()
	_saves.register_section("recipes", loaded.to_dict, loaded.load_dict)
	assert_true(loaded.is_empty())
	assert_eq(_saves.load_game(), OK)
	assert_eq(loaded.to_dict(), expected, "every recipe exactly as saved")
	assert_eq(loaded.recipes()[0].key, "brass_cog,glowmoss", "keys rebuilt")
	assert_eq(loaded.find({"brass_cog": 1, "glowmoss": 1}).size(), 2)
	var made := RecipeBook.make_item(loaded.find_item("crafted_glowcap_tonic"))
	assert_eq(made.stats, {"healing": 12.0})
	assert_eq(made.tint.to_html(false), "9ee0cc")
	assert_eq(made.tier, 2)


func test_unreadable_recipes_are_skipped() -> void:
	var book := RecipeBook.new()
	book.load_dict({"recipes": [
		"nonsense",
		{"materials": {"flint": 1}, "consumed": {"flint": 1}, "item": {"id": "x"}},
		{"materials": {}, "consumed": {"flint": 1}, "item": _item("Knife", "blade", "#4e535c", {}).to_dict()},
		{"materials": {"flint": 1}, "consumed": {"flint": 1}, "item": _item("Knife", "blade", "#4e535c", {}).to_dict()},
	]})
	assert_push_error("RecipeBook: cannot read \"nonsense\"")
	assert_push_error("Item: cannot read")
	assert_push_error("\"item\":{\"id\":\"x\"}")
	assert_push_error("\"materials\":{}")
	assert_eq(book.size(), 1)
	assert_eq(book.recipes()[0].item.name, "Knife")
