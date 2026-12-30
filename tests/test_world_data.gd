extends GutTest
## Tests for the world data loader (scripts/world/world_data.gd), the authored
## world under data/, and docs/WORLD.md.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const VALID_DIR := "res://tests/fixtures/world/valid"
const BROKEN_DIR := "res://tests/fixtures/world/broken"
const LORE_WORD_LIMIT := 220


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
	assert_eq(world.get_village("mossbrook").law.members, ["marta", "fizzwick"])
	for village: Dictionary in world.villages.values():
		assert_true(village.has("law"), "%s has a law" % village.name)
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


func test_lore_entries_come_from_their_files_and_from_the_places() -> void:
	var world := _load(VALID_DIR)
	assert_eq(world.lore_entries.keys(),
			["farport", "harvest_fair", "millstones", "moot_law", "river", "hamlet", "inn", "mill"])
	assert_eq(world.scopes.farport.kind, "place")
	assert_eq(world.get_lore_entry("harvest_fair").text, "FAIR_TEXT: pies and races.")
	assert_eq(world.get_lore_entry("mill"), {"id": "mill", "name": "the mill", "aliases": ["mill wheel"],
			"scopes": ["hamlet"], "text": "MILL_DESCRIPTION.", "village": "hamlet"}, "a place is in its village's scopes")
	assert_eq(world.get_lore_entry("hamlet").text, "HAMLET_DESCRIPTION_MARKER.")
	assert_eq(world.get_lore_entry("nothing"), {})


## A law with nothing wrong in it for the village of the valid fixture.
static func _law(changes := {}) -> Dictionary:
	var law := {"enforcer": "reeve", "called": "the reeve", "manner": "Strict.", "members": ["bo"], "seat": "inn",
			"crimes": {"theft": 40.0}, "penalties": ["dismiss", "restitution", "banish"],
			"fine": {"item_id": "flour", "weight_each": 5.0},
			"petition": {"by": "go_between", "npc": "ada", "place": "mill"}}
	law.merge(changes, true)
	return law


func test_a_law_is_checked_one_line_per_problem() -> void:
	var world := _load(VALID_DIR)
	var hamlet := world.get_village("hamlet")
	var cases := {
		"": [{}, {"petition": {"by": "letter", "place": "mill"}}],
		"\"enforcer\" must be one of council, reeve, watch, none, got \"king\"": [{"enforcer": "king"}],
		"\"called\" must be a non-empty string": [{"called": ""}],
		"unknown field \"jail\"": [{"jail": "inn"}],
		"\"members\" names unknown NPC \"cy\"": [{"members": ["bo", "cy"]}],
		"\"seat\" names \"moon\", which is no place in Hamlet": [{"seat": "moon"}],
		"\"crimes\" has \"kindness\", which is no kind of event that can be a crime": [{"crimes": {"kindness": 10.0}}],
		"\"crimes\" has \"report\", which is no kind of event that can be a crime": [{"crimes": {"report": 10.0}}],
		"\"crimes\" has \"sloth\", which is no kind of event that can be a crime": [{"crimes": {"sloth": 10.0}}],
		"\"crimes.theft\" must be a number from 1 to 100": [{"crimes": {"theft": 101.0}}, {"crimes": {"theft": "much"}}],
		"the penalty \"arrest\" is reserved until there is combat": [{"penalties": ["dismiss", "arrest"]}],
		"unknown penalty \"stocks\" (expected one of %s)" % ", ".join(LawBook.PENALTIES): [{"penalties": ["stocks"]}],
		"the penalty \"dismiss\" is there twice": [{"penalties": ["dismiss", "dismiss"]}],
		"the penalty \"call_watch\" needs a neighbouring village with a watch": [{"penalties": ["call_watch"]}],
		"\"fine.item_id\" names unknown item \"gold\"": [{"fine": {"item_id": "gold", "weight_each": 5.0}}],
		"\"fine.weight_each\" must be a number over 0": [{"fine": {"item_id": "flour", "weight_each": 0.0}}],
		"\"petition.by\" must be one of go_between, letter, got \"dove\"": [{"petition": {"by": "dove", "place": "mill"}}],
		"\"petition.place\" names unknown place \"moon\"": [{"petition": {"by": "letter", "place": "moon"}}],
		"\"petition.place\" is the seat itself": [{"petition": {"by": "letter", "place": "inn"}}],
		"\"petition.npc\" names unknown NPC \"cy\"": [{"petition": {"by": "go_between", "npc": "cy", "place": "mill"}}],
		"the go-between \"bo\" is a member": [{"petition": {"by": "go_between", "npc": "bo", "place": "mill"}}],
	}
	for problem: String in cases:
		for changes: Dictionary in cases[problem]:
			world.errors.clear()
			hamlet["law"] = _law(changes)
			world._check_law("places/hamlet.json", hamlet)
			assert_eq(Array(world.errors), ["places/hamlet.json: \"law\": " + problem] if problem != "" else [],
					JSON.stringify(changes))

	world.errors.clear()
	hamlet["law"] = _law({"penalties": ["restitution", "fine", "banish"]})
	hamlet.law.erase("fine")
	hamlet.law.erase("petition")
	world._check_law("places/hamlet.json", hamlet)
	assert_eq(world.errors.size(), 3, "no fine (twice) and no way back")
	world.errors.clear()
	hamlet["law"] = {"enforcer": "none"}
	world._check_law("places/hamlet.json", hamlet)
	assert_eq(world.errors, PackedStringArray())
	hamlet.law["members"] = ["bo"]
	world._check_law("places/hamlet.json", hamlet)
	assert_eq(Array(world.errors), ["places/hamlet.json: \"law\": nobody enforces it, so it has no \"members\""])


func test_broken_fixture_reports_specific_errors() -> void:
	var world := _load(BROKEN_DIR)
	var expected := PackedStringArray([
		"lore/scopes.json: duplicate scope id \"hamlet\" (also in lore/scopes.json)",
		"lore/scopes.json: scope \"sea\": unknown kind \"ocean\" (expected one of place, trade, rank, route)",
		"lore/scopes.json: scopes[3]: missing required field \"name\"",
		"lore/entries/misnamed.json: id \"other\" does not match the file name",
		"lore/entries/fair.json: lore entry \"fair\": unknown scope \"moon\"",
		"lore/entries/fair.json: lore entry \"fair\": the summary is longer than 160 characters",
		"lore/entries/tide.json: lore entry \"tide\": the full text is longer than 500 characters",
		"lore/entries/unscoped.json: \"aliases\" must be a list of non-empty strings",
		"lore/entries/unscoped.json: \"scopes\" must be a non-empty list of non-empty strings",
		"places/hamlet.json: duplicate lore entry id \"inn\" (also in lore/entries/inn.json)",
		"places/hamlet.json: lore entry \"mill\": \"the mill\" also names lore entry \"fair\" (in lore/entries/fair.json)",
		"npcs/cy.json: \"scopes.hamlet\" must be one of deep, common, rumour",
		"npcs/cy.json: \"scopes\" names unknown scope \"moon\"",
		"factions/misnamed.json: id \"other\" does not match the file name",
		"npcs/bo.json: missing required field \"personality\"",
		"npcs/bo.json: \"age\" must be a whole number >= 0",
		"npcs/ada.json: relationship to unknown NPC \"nobody\"",
		"npcs/ada.json: tie to itself",
		"npcs/ada.json: tie to unknown NPC \"nobody\"",
		"npcs/ada.json: \"relationships.ties.cy\" must be one of kin, friend",
		"places/hamlet.json: \"neighbours\" names the village itself",
		"places/hamlet.json: \"neighbours\" names unknown village \"atlantis\"",
		"places/hamlet.json: \"law\": the penalty \"arrest\" is reserved until there is combat",
		"places/hamlet.json: \"law\": \"members\" names unknown NPC \"nobody\"",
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
		"items/base_types.json: base type \"cloak\": unknown slot \"back\" "
				+ "(expected one of chest, head, weapon, off_hand, under_top, under_bottom)",
		"items/base_types.json: base type \"boots\": a worn base type needs both \"slot\" and \"gear\"",
		"items/base_types.json: base type \"hat\": unknown gear piece \"nope\" (no res://assets/gear/nope.json)",
		"items/items.json: item \"dyed_pick\": \"tints\" is only for gear, and base type \"tool\" is not worn",
		"items/items.json: item \"visor\": give either \"tint\" or \"tints\"",
		"items/items.json: item \"visor\": \"tints\" has unknown channel \"glow\" (expected primary, secondary, trim)",
		"items/items.json: item \"hood\": \"tints\" needs a \"primary\" colour",
		"items/items.json: item \"plain\": give either \"tint\" or \"tints\"",
		"npcs/ada.json: \"body.race\" names unknown race \"troll\" (expected one of human, elf, dwarf, gnome, goblin, dryad)",
		"npcs/eve.json: \"body.sliders\": slider \"height\" is 3, outside -1..1",
		"npcs/eve.json: \"body.equipment.head\" names unknown item \"crown\"",
		"npcs/eve.json: \"body.equipment.chest\" names \"hood\", which is worn in the head slot",
		"npcs/ada.json: \"body.equipment\" has no \"under_top\", and there is no plain one (item \"linen_chest_band\")",
		"npcs/ada.json: \"body.equipment\" has no \"under_bottom\", and there is no plain one (item \"linen_drawers\")",
		"npcs/eve.json: \"body.equipment\" has no \"under_top\", and there is no plain one (item \"linen_chest_band\")",
		"npcs/eve.json: \"body.equipment\" has no \"under_bottom\", and there is no plain one (item \"linen_drawers\")",
	])
	for e in expected:
		assert_has(world.errors, e)
	var json_errors := Array(world.errors).filter(func(e: String) -> bool:
		return e.begins_with("npcs/dee.json: invalid JSON at line"))
	assert_eq(json_errors.size(), 1, "the malformed file is named: %s" % "\n".join(world.errors))
	assert_eq(world.errors.size(), expected.size() + 1, "no other errors:\n" + "\n".join(world.errors))
	assert_eq(world.npc_ids(), ["ada", "cy", "eve"], "files with field errors are left out")


func test_an_npc_may_have_no_secrets_but_must_say_so() -> void:
	var world := _load(VALID_DIR)
	assert_eq(world.errors, PackedStringArray())
	assert_has(world.npc_ids(), "bo", "an empty list of secrets loads")
	assert_eq(world.get_npc("bo").secrets, [])

	var npc: Dictionary = world.get_npc("bo").duplicate(true)
	npc.secrets = ["He waters the ale.", " "]
	assert_false(world._check_fields("npcs/bo.json", npc, WorldDataScript.NPC_FIELDS), "a blank secret")
	npc.erase("secrets")
	assert_false(world._check_fields("npcs/bo.json", npc, WorldDataScript.NPC_FIELDS), "no \"secrets\" at all")
	assert_eq(world.errors, PackedStringArray([
		"npcs/bo.json: \"secrets\" must be a list of non-empty strings",
		"npcs/bo.json: missing required field \"secrets\"",
	]))


func test_a_resting_mood_is_one_an_npc_can_show() -> void:
	var world := _load(VALID_DIR)
	var npc: Dictionary = world.get_npc("bo").duplicate(true)
	npc.resting_mood = "sad"
	world._check_npc_refs("npcs/bo.json", npc)
	assert_eq(world.errors, PackedStringArray())
	npc.resting_mood = "hangry"
	world._check_npc_refs("npcs/bo.json", npc)
	assert_eq(world.errors.size(), 1)
	assert_string_contains(world.errors[0], "npcs/bo.json: unknown \"resting_mood\" \"hangry\" (expected one of neutral,")


func test_a_valid_body_loads() -> void:
	var world := _load(VALID_DIR)
	assert_eq(world.errors, PackedStringArray())
	var body: Dictionary = world.get_npc("bo").body
	assert_eq(body.race, "human")
	assert_eq(body.equipment, {"chest": "smock"})
	assert_not_null(NpcBody.appearance(world.get_npc("bo")), "it reads as a CharacterAppearance")
	assert_false(NpcBody.has_body(world.get_npc("ada")), "a body is optional")


## The errors the body [param body] of an otherwise valid human NPC gets, in
## the valid fixture's world (its "smock" is chest gear, its "loaf" food).
func _body_errors(body: Dictionary, age := 40) -> PackedStringArray:
	var world := _load(VALID_DIR)
	var npc: Dictionary = world.get_npc("bo").duplicate(true)
	npc.body = body
	npc.age = age
	world._check_body("npcs/bo.json", npc)
	return world.errors


func _valid_body() -> Dictionary:
	return {"race": "human", "sliders": {"height": 0.5}, "skin_color": "#ffffff", "eye_color": "#6b4a2b"}


func test_each_body_problem_is_one_line_naming_the_file() -> void:
	assert_eq(_body_errors(_valid_body()), PackedStringArray(), "equipment, hair and hair colour are optional")
	var body := _valid_body()
	body.race = "elf"
	assert_eq(_body_errors(body), PackedStringArray(["npcs/bo.json: \"body.race\" is \"elf\", but the NPC's \"race\" is \"human\""]))
	body = _valid_body()
	body.sliders = {"elf_ear_length": 0.5, "tail": 1, "weight": "heavy"}
	assert_eq(_body_errors(body), PackedStringArray([
		"npcs/bo.json: \"body.sliders\": slider \"elf_ear_length\" is not one of race \"human\"'s sliders",
		"npcs/bo.json: \"body.sliders\": unknown slider \"tail\"",
		"npcs/bo.json: \"body.sliders.weight\" must be a number",
	]))
	body = _valid_body()
	body.erase("eye_color")
	body.hair_color = "grey"
	body.cape = true
	assert_eq(_body_errors(body), PackedStringArray([
		"npcs/bo.json: \"body\" has unknown field \"cape\" (expected race, sliders, skin_color, eye_color, hair, beard, hair_color, equipment, tree)",
		"npcs/bo.json: \"body.eye_color\" must be a colour such as \"#a8603e\"",
		"npcs/bo.json: \"body.hair_color\" must be a colour such as \"#a8603e\"",
	]))
	body = _valid_body()
	body.hair = "beard_braided"
	body.beard = 3
	assert_eq(_body_errors(body), PackedStringArray([
		"npcs/bo.json: \"body.hair\" names unknown hairstyle \"beard_braided\"",
		"npcs/bo.json: \"body.beard\" must be a string",
	]), "a hairstyle and a beard are styles of assets/hair/ of their kind (#43)")
	body = _valid_body()
	body.hair = "hair_low_ponytail"
	body.beard = "beard_braided"
	assert_eq(_body_errors(body), PackedStringArray(), "a known hairstyle and beard")
	body = _valid_body()
	body.equipment = {"feet": "smock", "head": "loaf", "weapon": "flour"}
	assert_eq(_body_errors(body), PackedStringArray([
		"npcs/bo.json: \"body.equipment.feet\": unknown slot \"feet\" (expected one of chest, head, weapon, off_hand, under_top, under_bottom)",
		"npcs/bo.json: \"body.equipment.head\" names \"loaf\", which is not worn",
		"npcs/bo.json: \"body.equipment.weapon\" names \"flour\", which is not worn",
	]))


func test_a_goblins_sheet_gives_it_a_green_skin() -> void:
	var body := _valid_body()
	body.race = "goblin"
	body.sliders = {}
	body.skin_color = "#a8603e"
	var other_race := "npcs/bo.json: \"body.race\" is \"goblin\", but the NPC's \"race\" is \"human\""
	assert_eq(_body_errors(body), PackedStringArray([other_race,
		"npcs/bo.json: \"body.skin_color\" #a8603e is outside hue 85..165, saturation 0.2..0.6, value 0.25..0.95 for race \"goblin\"",
	]))
	body.skin_color = "#5f9040"
	assert_eq(_body_errors(body), PackedStringArray([other_race]))


func test_only_an_adult_with_a_flat_chest_may_have_no_top() -> void:
	var body := _valid_body()
	body.equipment = {"under_top": null}
	body.sliders = {"masculinity": 0.9}
	assert_eq(_body_errors(body), PackedStringArray(), "a flat chest")
	body.sliders = {"masculinity": -0.5}
	assert_eq(_body_errors(body), PackedStringArray([
		"npcs/bo.json: \"body.equipment.under_top\" is empty, but this NPC has a bust, and so always wears a top (leave the slot out for the plain one)",
	]))
	body.sliders = {"masculinity": 0.9}
	assert_eq(_body_errors(body, 15), PackedStringArray([
		"npcs/bo.json: \"body.equipment.under_top\" is empty, but this NPC is not an adult, and so always wears a top (leave the slot out for the plain one)",
	]))


func test_an_npc_without_underwear_is_refused() -> void:
	var body := _valid_body()
	body.equipment = {"under_top": null, "under_bottom": ""}
	body.sliders = {"masculinity": -1.0}
	assert_eq(_body_errors(body), PackedStringArray([
		"npcs/bo.json: \"body.equipment.under_top\" is empty, but this NPC has a bust, and so always wears a top (leave the slot out for the plain one)",
		"npcs/bo.json: \"body.equipment.under_bottom\" is empty, but an NPC always wears underwear (leave the slot out for the plain set)",
	]))
	body.equipment = {"under_top": "smock"}
	assert_eq(_body_errors(body), PackedStringArray([
		"npcs/bo.json: \"body.equipment.under_top\" names \"smock\", which is worn in the chest slot",
	]))
	body.equipment = {"under_top": "linen_chest_band"}
	assert_eq(_body_errors(body), PackedStringArray(), "it may name a piece, and leave the other to the plain set")


func test_missing_directory_is_reported() -> void:
	var world := _load("res://tests/fixtures/world/does_not_exist")
	assert_has(world.errors, "lore/world.json: file not found")
	assert_has(world.errors, "lore/scopes.json: file not found")
	assert_has(world.errors, "lore/entries/: directory not found")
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
	for entry in world.lore_entries.values():
		if not entry.has("village"):
			assert_string_contains(doc, "`%s`" % entry.id, "lore entry %s is listed" % entry.id)
	for scope in world.scopes.values():
		assert_string_contains(doc, "`%s`" % scope.id, "scope %s is listed" % scope.id)
	for npc in world.npcs.values():
		assert_string_contains(doc, npc.name)
		assert_string_contains(doc, "`%s`" % npc.id)
		assert_string_contains(doc, npc.race)
	for voice in world.voices.values():
		assert_string_contains(doc, voice.name)
		assert_string_contains(doc, "`%s`" % voice.id)
		assert_string_contains(doc, voice.race)


func test_a_voice_is_found_but_is_no_resident() -> void:
	var world := _load(WorldDataScript.DEFAULT_DIR)
	assert_eq(world.voices.keys(), ["burning_bush"])
	assert_eq(world.get_npc("burning_bush").name, "The Burning Bush")
	assert_does_not_have(world.npc_ids(), "burning_bush")
	assert_eq(_load(VALID_DIR).voices, {}, "a world needs none")


func test_what_a_voice_calls_is_checked() -> void:
	var world := _load(WorldDataScript.DEFAULT_DIR)
	var calls: Dictionary = world.get_npc("burning_bush").calls.duplicate(true)
	calls.erase("gone")
	calls.near = [" "]
	calls.sing = ["La."]
	world._check_calls("voices/b.json", calls)
	assert_eq(world.errors.size(), 3, "\n".join(world.errors))
	for part: String in ["calls.gone", "calls.near", "unknown key \"sing\""]:
		assert_true(Array(world.errors).any(func(error: String) -> bool: return error.contains(part)), part)


## Who has water in the desert has a garden by it (#450): at its edge, where no house will stand.
func test_every_settlement_with_its_own_water_has_a_garden_there() -> void:
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/layout.json"))
	var wonders: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/wonders.json"))
	var gardens: Array = wonders.places.filter(func(place: Dictionary) -> bool: return place.has("lies"))
	var with_water: Array = layout.settlements.filter(func(one: Dictionary) -> bool: return one.has("water"))
	assert_eq(with_water.size(), 9)
	for settlement: Dictionary in with_water:
		var water := Vector2(settlement.water[0], settlement.water[1])
		var here := gardens.filter(func(place: Dictionary) -> bool: return Vector2(place.lies[0], place.lies[1]).distance_to(water) < settlement.water[2])
		assert_eq(here.size(), 1, "one garden by the water of %s" % settlement.name)
		for garden: Dictionary in here:
			for piece: Dictionary in garden.pieces:
				var at := Vector2(garden.lies[0], garden.lies[1]) + Vector2(piece.at[0], -piece.at[1]).rotated(deg_to_rad(garden.lies[2]))
				assert_lt(at.distance_to(water), settlement.water[2], "%s of %s keeps out of the way of its houses" % [piece.kind, settlement.name])
