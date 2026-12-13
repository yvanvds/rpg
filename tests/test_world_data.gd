extends GutTest
## Tests for the world data loader (scripts/world/world_data.gd), the authored
## world under data/, and docs/WORLD.md.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const VALID_DIR := "res://tests/fixtures/world/valid"
const BROKEN_DIR := "res://tests/fixtures/world/broken"
const LORE_WORD_LIMIT := 400


func _load(dir: String) -> WorldDataScript:
	var world: WorldDataScript = autofree(WorldDataScript.new())
	world.load_dir(dir)
	return world


func test_autoload_loaded_the_game_data_without_errors() -> void:
	var world: WorldDataScript = get_tree().root.get_node_or_null("WorldData")
	assert_not_null(world, "WorldData autoload is registered")
	assert_eq(world.data_dir, WorldDataScript.DEFAULT_DIR)
	assert_eq(world.errors, PackedStringArray())
	assert_false(world.lore.is_empty())


func test_game_data_has_the_first_village() -> void:
	var world := _load(WorldDataScript.DEFAULT_DIR)
	assert_eq(world.errors, PackedStringArray())
	assert_eq(world.npcs.size(), 4, "four NPCs")
	assert_between(world.factions.size(), 2, 3, "two or three factions")
	assert_eq(world.villages.size(), 1)
	for place_id in ["smithy", "tavern", "well", "workshop", "crafting_bench", "forest_edge"]:
		assert_false(world.get_place(place_id).is_empty(), "place \"%s\" exists" % place_id)
	var quest_givers := world.npcs.values().filter(func(npc: Dictionary) -> bool:
		return npc.get("quest_giver", false))
	assert_eq(quest_givers.size(), 1, "one quest giver")


func test_every_npc_relates_to_every_other_npc() -> void:
	var world := _load(WorldDataScript.DEFAULT_DIR)
	for id in world.npc_ids():
		var others: Array = world.npc_ids().filter(func(other: String) -> bool: return other != id)
		var related: Array = world.get_npc(id).relationships.npcs.keys()
		related.sort()
		others.sort()
		assert_eq(related, others, "%s relates to every other NPC" % id)


func test_lore_bible_stays_short() -> void:
	var world := _load(WorldDataScript.DEFAULT_DIR)
	var words := 0
	for key in world.lore:
		words += str(world.lore[key]).split(" ", false).size()
	gut.p("lore bible: %d words" % words)
	assert_lt(words, LORE_WORD_LIMIT)


func test_valid_fixture_loads_and_resolves() -> void:
	var world := _load(VALID_DIR)
	assert_eq(world.errors, PackedStringArray())
	assert_eq(world.npc_ids(), ["ada", "bo"])
	assert_eq(world.lore.name, "Testland")
	assert_eq(world.get_faction("guild").name, "The Test Guild")
	assert_eq(world.get_place("inn").village, "hamlet", "places know their village")
	assert_eq(world.village_of(world.get_npc("ada")).name, "Hamlet")
	assert_eq(world.get_npc("nobody"), {})
	assert_eq(world.get_material("flour").tier, 1.0)
	assert_eq(world.get_item("loaf").base_type, "food")
	assert_eq(world.get_base_type("tool").usage, "main_hand")
	assert_true(world.has_item("flour") and world.has_item("loaf"), "materials and items are items")
	assert_false(world.has_item("tool"), "a base type is not an item")
	assert_eq(world.item_name("flour"), "Flour")
	assert_eq(world.item_name("nothing"), "nothing", "an unknown item is named by its id")


func test_broken_fixture_reports_specific_errors() -> void:
	var world := _load(BROKEN_DIR)
	var expected := PackedStringArray([
		"factions/misnamed.json: id \"other\" does not match the file name",
		"npcs/bo.json: missing required field \"personality\"",
		"npcs/bo.json: \"age\" must be a whole number >= 0",
		"npcs/ada.json: relationship to unknown NPC \"nobody\"",
		"npcs/cy.json: \"faction\" names unknown faction \"cult\"",
		"npcs/cy.json: schedule \"evening\" names unknown place \"moon\"",
		"npcs/cy.json: inventory[0].count must be a whole number >= 1",
		"npcs/cy.json: \"model\" names unknown model \"Wizard\" (no res://assets/kaykit_adventurers/Wizard.glb)",
		"npcs/cy.json: a quest giver needs a \"quest_seed\"",
		"npcs/ada.json: inventory[1].item_id names unknown item \"gold\"",
		"items/base_types.json: base type \"tool\": unknown usage \"belt\" (expected one of main_hand)",
		"items/base_types.json: base type \"tool\": unknown stat \"charm\"",
		"items/base_types.json: base type \"tool\": mesh \"res://nope.glb\" does not exist",
		"items/base_types.json: duplicate base type id \"tool\" (also in items/base_types.json)",
		"items/base_types.json: base_types[2]: \"tint\" must be a colour such as \"#a8603e\"",
		"items/materials.json: materials[1]: \"tier\" must be a whole number from 1 to 3",
		"items/materials.json: material \"goo\": unknown property \"sticky\"",
		"items/materials.json: material \"goo\": icon has no tint mask "
				+ "\"res://assets/kenney_survival_kit/Textures/colormap_mask.png\"",
		"items/items.json: duplicate item id \"flour\" (also in items/materials.json)",
		"items/items.json: item \"cake\": unknown base type \"pastry\"",
		"items/items.json: item \"pick\": base type \"tool\" has no stat \"luck\" (it has damage, charm)",
		"items/items.json: item \"pick\": stat \"damage\" must be a number",
		"items/base_types.json: base type \"helm\": gear piece \"sword\" is worn on the weapon, not the head",
		"items/base_types.json: base type \"cloak\": unknown slot \"back\" (expected one of chest, head, weapon)",
		"items/base_types.json: base type \"boots\": a worn base type needs both \"slot\" and \"gear\"",
		"items/base_types.json: base type \"hat\": unknown gear piece \"nope\" (no res://assets/gear/nope.json)",
		"items/items.json: item \"dyed_pick\": \"tints\" is only for gear, and base type \"tool\" is not worn",
		"items/items.json: item \"visor\": give either \"tint\" or \"tints\"",
		"items/items.json: item \"visor\": \"tints\" has unknown channel \"glow\" (expected primary, secondary, trim)",
		"items/items.json: item \"hood\": \"tints\" needs a \"primary\" colour",
		"items/items.json: item \"plain\": give either \"tint\" or \"tints\"",
	])
	for e in expected:
		assert_has(world.errors, e)
	var json_errors := Array(world.errors).filter(func(e: String) -> bool:
		return e.begins_with("npcs/dee.json: invalid JSON at line"))
	assert_eq(json_errors.size(), 1, "the malformed file is named: %s" % "\n".join(world.errors))
	assert_eq(world.errors.size(), expected.size() + 1, "no other errors:\n" + "\n".join(world.errors))
	assert_eq(world.npc_ids(), ["ada", "cy"], "files with field errors are left out")


func test_missing_directory_is_reported() -> void:
	var world := _load("res://tests/fixtures/world/does_not_exist")
	assert_has(world.errors, "lore/world.json: file not found")
	assert_has(world.errors, "npcs/: directory not found")
	assert_has(world.errors, "items/materials.json: file not found")


func test_world_doc_matches_the_data() -> void:
	var doc := FileAccess.get_file_as_string("res://docs/WORLD.md")
	assert_ne(doc, "", "docs/WORLD.md exists")
	var world := _load(WorldDataScript.DEFAULT_DIR)
	assert_string_contains(doc, world.lore.name)
	for village in world.villages.values():
		assert_string_contains(doc, village.name)
	for place in world.places.values():
		assert_string_contains(doc, "`%s`" % place.id, "place id %s is listed" % place.id)
	for faction in world.factions.values():
		assert_string_contains(doc, faction.name)
	for npc in world.npcs.values():
		assert_string_contains(doc, npc.name)
		assert_string_contains(doc, "`%s`" % npc.id)
		assert_string_contains(doc, npc.race)
