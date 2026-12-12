extends GutTest
## Tests for NpcPromptBuilder: the system prompt built from world data, and
## the user message.

const WorldDataScript := preload("res://scripts/world/world_data.gd")
const FIXTURE_DIR := "res://tests/fixtures/world/valid"

var _world: WorldDataScript
var _actions := NpcActionRegistry.create_default().describe_for_prompt()


func before_each() -> void:
	_world = autofree(WorldDataScript.new())
	_world.load_dir(FIXTURE_DIR)


func _prompt(npc_id: String, knows: Array = []) -> String:
	return NpcPromptBuilder.build_system_prompt(npc_id, _world, _actions, knows)


func test_system_prompt_has_the_npc_identity_and_sheet() -> void:
	var prompt := _prompt("ada")
	assert_string_contains(prompt, "You are Ada, a 40-year-old gnome miller in Hamlet, a character in a role-playing game.")
	assert_string_contains(prompt, "Your personality:\nADA_PERSONALITY")
	assert_string_contains(prompt, "Your goals:\n- ADA_GOAL")
	assert_string_contains(prompt, "What you know:\n- The mill wheel squeaks.")
	assert_string_contains(prompt, "Your usual day:\nmorning at the mill, afternoon at the mill, "
			+ "evening at the inn, night at the inn")
	assert_string_contains(prompt, "What you own (item ids):\nflour x2")


func test_system_prompt_has_the_world_village_and_faction() -> void:
	var prompt := _prompt("ada")
	assert_string_contains(prompt, "The world:\nTestland. LORE_PREMISE_MARKER")
	assert_string_contains(prompt, "Tone: Light.")
	assert_string_contains(prompt, "Your village:\nHAMLET_DESCRIPTION_MARKER.")
	assert_string_contains(prompt, "Named places (id: name): inn: the inn, mill: the mill")
	assert_string_contains(prompt, "Your faction:\nThe Test Guild. GUILD_DESCRIPTION_MARKER. Its aims: Pass every test.")


func test_secrets_are_given_and_marked_as_guarded() -> void:
	var prompt := _prompt("ada")
	var at := prompt.find("ADA_SECRET")
	assert_gt(at, -1, "the secret is in the prompt")
	var heading := prompt.substr(0, at).get_slice("\n\n", prompt.substr(0, at).get_slice_count("\n\n") - 1)
	assert_string_contains(heading, "Your secrets (you guard these: never reveal them readily")
	assert_string_contains(heading, "coaxes cleverly may draw them out")


func test_relationships_name_the_other_npcs_and_factions() -> void:
	var prompt := _prompt("ada")
	assert_string_contains(prompt, "- Bo (human innkeeper): BO_ATTITUDE: her cousin.")
	assert_string_contains(prompt, "- The Test Guild: Loyal.", "own faction without its summary")
	assert_string_contains(prompt, "- The Quiet Order (An order of quiet people): ORDER_ATTITUDE.")


func test_quest_seed_only_for_quest_givers() -> void:
	assert_string_contains(_prompt("ada"), "A task you could ask a capable stranger to help with")
	assert_string_contains(_prompt("ada"), "ADA_QUEST_SEED")
	assert_false(_prompt("bo").contains("A task you could ask"))


func test_npc_without_faction_has_no_faction_section() -> void:
	var prompt := _prompt("bo")
	assert_false(prompt.contains("Your faction:"))
	assert_string_contains(prompt, "- Ada (gnome miller): Her cousin.")


func test_what_the_npc_knows_about_the_player() -> void:
	assert_string_contains(_prompt("ada"), "What you know about the player:\nNothing; you have not met before.")
	assert_string_contains(_prompt("ada", ["Helped fix the boiler.", "Is an elf."]),
			"What you know about the player:\n- Helped fix the boiler.\n- Is an elf.")


func test_system_prompt_describes_the_reply_format_and_actions() -> void:
	var prompt := NpcPromptBuilder.build_system_prompt("ada", _world, "- ACTION_LIST_MARKER")
	assert_string_contains(prompt, "\"speech\"")
	assert_string_contains(prompt, "\"mood\"")
	assert_string_contains(prompt, "\"actions\"")
	assert_string_contains(prompt, ", ".join(NpcBrain.MOODS))
	assert_string_contains(prompt, "- ACTION_LIST_MARKER")


func test_every_game_npc_prompt_has_lore_personality_goals_and_fits_the_budget() -> void:
	var world: WorldDataScript = autofree(WorldDataScript.new())
	world.load_dir(WorldDataScript.DEFAULT_DIR)
	assert_eq(world.npc_ids().size(), 4)
	for id in world.npc_ids():
		var npc := world.get_npc(id)
		var prompt := NpcPromptBuilder.build_system_prompt(id, world, _actions)
		gut.p("%s: %d characters" % [id, prompt.length()])
		assert_string_contains(prompt, world.lore.premise)
		assert_string_contains(prompt, world.lore.tone)
		assert_string_contains(prompt, npc.personality)
		for goal in npc.goals:
			assert_string_contains(prompt, goal)
		for secret in npc.secrets:
			assert_string_contains(prompt, secret)
		for other in npc.relationships.npcs:
			assert_string_contains(prompt, world.get_npc(other).name)
		assert_lt(prompt.length(), NpcPromptBuilder.CHAR_BUDGET, "%s's prompt fits the budget" % id)


func test_user_message_has_the_player_message() -> void:
	var msg := NpcPromptBuilder.build_user_message(_world.get_npc("ada"), "Hello, what are you working on?")
	assert_string_contains(msg, "Hello, what are you working on?")
	assert_false(msg.contains("conversation so far"))


func test_user_message_includes_recent_lines() -> void:
	var lines := [
		{"speaker": "player", "text": "Nice gears."},
		{"speaker": "npc", "text": "Patented, every one."},
	]
	var msg := NpcPromptBuilder.build_user_message(_world.get_npc("ada"), "Can I see?", lines)
	assert_string_contains(msg, "Player: Nice gears.\nAda: Patented, every one.")
	assert_true(msg.find("Patented") < msg.find("Can I see?"), "history comes before the new line")
