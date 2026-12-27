extends GutTest
## Tests for the knowledge scopes (NpcKnowledge): which lore entries an
## NPC's prompt carries. In the fixture world Ada holds Hamlet at common
## depth, milling deep and Farport as a rumour; Bo holds only Hamlet.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const FIXTURE_DIR := "res://tests/fixtures/world/valid"
const GROWN_DIR := "user://test_npc_knowledge_world"

var _world: WorldDataScript
var _game: WorldDataScript


func before_each() -> void:
	_world = _load(FIXTURE_DIR)
	_game = _load(WorldDataScript.DEFAULT_DIR)


func after_all() -> void:
	_remove_dir(GROWN_DIR)


func _load(dir: String) -> WorldDataScript:
	var world: WorldDataScript = autofree(WorldDataScript.new())
	world.load_dir(dir)
	return world


func _prompt(world: WorldDataScript, npc_id: String, heard: PackedStringArray = []) -> String:
	return NpcPromptBuilder.build_system_prompt(npc_id, world, "- none", null, [], null, "", "", null, heard)


func _depth(npc_id: String, entry_id: String) -> String:
	return NpcKnowledge.depth_of(_world.get_npc(npc_id), _world.get_lore_entry(entry_id))


func test_the_depth_of_an_entry_follows_from_the_scopes() -> void:
	assert_eq(_depth("ada", "harvest_fair"), "common")
	assert_eq(_depth("ada", "millstones"), "deep")
	assert_eq(_depth("ada", "farport"), "rumour")
	assert_eq(_depth("ada", "moot_law"), "", "outside her scopes")
	assert_eq(_depth("ada", "river"), "common", "common in one scope wins over deep in another")
	assert_eq(_depth("ada", "mill"), "common", "a place is known like its village")
	assert_eq(_depth("bo", "millstones"), "")


func test_the_prompt_has_common_entries_in_brief_and_nothing_else() -> void:
	var prompt := _prompt(_world, "ada")
	assert_string_contains(prompt, "What you know of the world:\n"
			+ "- the Harvest Fair: FAIR_SUMMARY.\n- the river: RIVER_TEXT.\n\n")
	for absent in ["FAIR_TEXT", "MILLSTONES", "FARPORT", "MOOT", "MILL_DESCRIPTION"]:
		assert_false(prompt.contains(absent), absent)
	assert_string_contains(prompt, "What you know:\n- The mill wheel squeaks.\n- You know milling in depth. "
			+ "Topics to look up: millstones.")
	assert_eq(prompt.count("HAMLET_DESCRIPTION_MARKER"), 1, "the village is described once")


func test_naming_an_entry_in_scope_gives_it_in_full() -> void:
	var prompt := _prompt(_world, "bo", ["Are you going to THE FAIR, then?"])
	assert_string_contains(prompt, "- the Harvest Fair: FAIR_TEXT: pies and races.", "by an alias, in any case")
	assert_false(prompt.contains("FAIR_SUMMARY"), "instead of the summary")
	assert_false(prompt.contains("MILL_DESCRIPTION"))
	prompt = _prompt(_world, "bo", ["And then?", "That harvest fair sounds fun.", "The mill wheel squeaks."])
	assert_string_contains(prompt, "FAIR_TEXT", "by its name without \"the\", in an earlier line")
	assert_string_contains(prompt, "- the mill: MILL_DESCRIPTION.", "a place of the own village too")
	assert_false(_prompt(_world, "bo", ["How fair of you."]).contains("FAIR_TEXT"), "only the whole alias")


func test_naming_an_entry_out_of_scope_deep_or_rumour_changes_nothing() -> void:
	assert_eq(_prompt(_world, "bo", ["Tell me of Farport, millstones and the bylaws."]), _prompt(_world, "bo"))
	assert_eq(_prompt(_world, "ada", ["Tell me of Farport, millstones and the bylaws."]), _prompt(_world, "ada"),
			"a deep entry waits for a lookup, a rumour for her telling of it (test_npc_hearsay.gd)")


func test_the_entries_in_full_are_capped_newest_mention_first() -> void:
	var size := int(NpcKnowledge.MENTIONED_MAX_CHARS * 0.6)
	assert_gte(NpcKnowledge.MENTIONED_MAX_CHARS, WorldDataScript.LORE_TEXT_MAX, "any one entry fits")
	_world.get_lore_entry("harvest_fair").text = "F".repeat(size)
	_world.get_lore_entry("mill").text = "M".repeat(size)
	var prompt := _prompt(_world, "bo", ["The mill?", "The fair?"])
	assert_string_contains(prompt, "M".repeat(size))
	assert_string_contains(prompt, "FAIR_SUMMARY", "the older mention stays in brief")
	assert_false(prompt.contains("F".repeat(size)))


func test_naming_the_own_village_takes_nothing_from_the_cap() -> void:
	_world.get_lore_entry("hamlet").text = "H".repeat(WorldDataScript.LORE_TEXT_MAX)
	assert_string_contains(_prompt(_world, "bo", ["Hamlet?", "The fair?"]), "FAIR_TEXT",
			"the village has its own section")


func test_a_longer_name_does_not_also_name_a_shorter_one_in_it() -> void:
	var known := NpcKnowledge.entries_at(_game.get_npc("marta"), _game, NpcKnowledge.COMMON)
	var ids := func(line: String) -> Array:
		return NpcKnowledge.mentioned(known, [line]).map(func(entry: Dictionary) -> String: return entry.id)
	assert_eq(ids.call("What is at the forest edge?"), ["forest_edge"], "not the Elderwood, also \"the forest\"")
	assert_eq(ids.call("What is in the forest?"), ["elderwood"])
	assert_eq(ids.call("The forest, or the Forest Edge?"), ["forest_edge", "elderwood"], "both, the longest name first")


func test_the_brain_passes_the_players_line_and_the_recent_lines() -> void:
	var provider := FakeAiProvider.new()
	add_child_autofree(provider)
	var brain := NpcBrain.new("bo", _world, provider)
	for speech in ["Aye, the mill is mine.", "Hm."]:
		provider.replies.append({"text": JSON.stringify({"speech": speech, "mood": "neutral", "actions": []})})
	await brain.take_turn("Will you be at the fair?")
	assert_string_contains(provider.received[0].system_prompt, "FAIR_TEXT")
	assert_false(provider.received[0].system_prompt.contains("MILL_DESCRIPTION"))
	await brain.take_turn("Good.")
	assert_string_contains(provider.received[1].system_prompt, "FAIR_TEXT", "from the player's earlier line")
	assert_string_contains(provider.received[1].system_prompt, "MILL_DESCRIPTION", "from the NPC's own line")


func test_each_mossbrook_npc_has_its_common_entries_and_none_outside_its_scopes() -> void:
	var expected := {
		"brannoc": ["cities", "elderwood", "ember_crystal", "peoples", "strange_weather"],
		"elowen": ["cities", "elder_pact", "elderwood", "forest_spirits", "old_grove", "peoples", "strange_weather"],
		"fizzwick": ["cities", "council", "elderwood", "gearhaven", "peoples", "strange_weather"],
		"marta": ["cities", "council", "elderwood", "peoples", "strange_weather"],
	}
	assert_eq(_game.npc_ids(), expected.keys())
	var every_name := PackedStringArray(_game.lore_entries.values().map(
			func(entry: Dictionary) -> String: return entry.name))
	for id: String in expected:
		var npc := _game.get_npc(id)
		var quiet := _prompt(_game, id)
		var briefs := []
		for entry: Dictionary in _game.lore_entries.values():
			if NpcKnowledge.depth_of(npc, entry) == NpcKnowledge.COMMON:
				assert_string_contains(quiet, entry.name)
				if not entry.has("village"):
					briefs.append(entry.id)
					assert_string_contains(quiet, entry.summary)
				# Naming it, alone, gives it in full.
				assert_string_contains(_prompt(_game, id, [entry.name]), entry.text)
			else:
				for prompt in [quiet, _prompt(_game, id, every_name)]:
					assert_false(prompt.contains(entry.text), "%s's prompt has no %s" % [id, entry.id])
					assert_false(prompt.contains(entry.get("summary", entry.text)), "%s: no %s" % [id, entry.id])
		assert_eq(briefs, expected[id], "%s's common lore" % id)
	for id in ["brannoc", "elowen", "marta"]:
		assert_eq(NpcKnowledge.depth_of(_game.get_npc(id), _game.get_lore_entry("gearhaven")), NpcKnowledge.RUMOUR)


func test_a_new_far_region_leaves_every_mossbrook_prompt_byte_identical() -> void:
	_remove_dir(GROWN_DIR)
	_copy_dir(WorldDataScript.DEFAULT_DIR, GROWN_DIR)
	var scopes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GROWN_DIR + "/lore/scopes.json"))
	scopes.scopes.append({"id": "saltmere", "kind": "place", "name": "Saltmere"})
	_write(GROWN_DIR + "/lore/scopes.json", scopes)
	_write(GROWN_DIR + "/lore/entries/drowned_tower.json", {"id": "drowned_tower", "name": "the Drowned Tower",
			"aliases": ["the tower"], "scopes": ["saltmere"], "summary": "A tower in the sea.", "text": "It leans."})
	_write(GROWN_DIR + "/places/saltmere.json", {"id": "saltmere", "name": "Saltmere", "scopes": ["saltmere"],
			"description": "A salt town.", "places": [
				{"id": "salt_well", "name": "the old well", "aliases": ["the well"], "description": "Brackish."}]})
	var grown := _load(GROWN_DIR)
	assert_eq(grown.errors, PackedStringArray())
	assert_eq(grown.lore_entries.size(), _game.lore_entries.size() + 3, "the region is in the world")
	var heard := PackedStringArray(["Have you been to Saltmere, or the tower? Or the well?"])
	for id in _game.npc_ids():
		assert_true(_prompt(grown, id) == _prompt(_game, id), "%s's prompt is unchanged" % id)
		assert_true(_prompt(grown, id, heard) == _prompt(_game, id, heard), "%s's, with the region named" % id)


func _write(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))


func _copy_dir(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to)
	for file in DirAccess.get_files_at(from):
		DirAccess.copy_absolute(from.path_join(file), to.path_join(file))
	for dir in DirAccess.get_directories_at(from):
		_copy_dir(from.path_join(dir), to.path_join(dir))


func _remove_dir(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	for dir in DirAccess.get_directories_at(path):
		_remove_dir(path.path_join(dir))
	DirAccess.remove_absolute(path)
