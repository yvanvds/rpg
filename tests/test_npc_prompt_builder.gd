extends GutTest
## Tests for NpcPromptBuilder.

const NPC := {
	"name": "Fizzwick",
	"race": "gnome",
	"personality": "Eccentric and proud of his patents.",
	"backstory": "Feuds with the tinkerer next door.",
	"goal": "Fixing a weather vane.",
	"knows_about_player": ["Helped fix the boiler yesterday.", "Is an elf."],
}


func test_system_prompt_has_the_npc_identity() -> void:
	var prompt := NpcPromptBuilder.build_system_prompt(NPC, "- {\"type\": \"none\"}")
	assert_string_contains(prompt, "You are Fizzwick, a gnome")
	assert_string_contains(prompt, "Eccentric and proud of his patents.")
	assert_string_contains(prompt, "Feuds with the tinkerer next door.")
	assert_string_contains(prompt, "Fixing a weather vane.")
	assert_string_contains(prompt, "- Helped fix the boiler yesterday.\n- Is an elf.")


func test_system_prompt_describes_the_reply_format_and_actions() -> void:
	var prompt := NpcPromptBuilder.build_system_prompt(NPC, "- ACTION_LIST_MARKER")
	assert_string_contains(prompt, "\"speech\"")
	assert_string_contains(prompt, "\"mood\"")
	assert_string_contains(prompt, "\"actions\"")
	assert_string_contains(prompt, ", ".join(NpcBrain.MOODS))
	assert_string_contains(prompt, "- ACTION_LIST_MARKER")


func test_system_prompt_with_only_a_name() -> void:
	var prompt := NpcPromptBuilder.build_system_prompt({"name": "Mira"}, "")
	assert_string_contains(prompt, "You are Mira, a character")
	assert_false(prompt.contains("Personality:"), "empty sections are left out")
	assert_string_contains(prompt, "Nothing; you have not met before.")


func test_user_message_has_the_player_message() -> void:
	var msg := NpcPromptBuilder.build_user_message(NPC, "Hello, what are you working on?")
	assert_string_contains(msg, "Hello, what are you working on?")
	assert_false(msg.contains("conversation so far"))


func test_user_message_includes_recent_lines() -> void:
	var lines := [
		{"speaker": "player", "text": "Nice gears."},
		{"speaker": "npc", "text": "Patented, every one."},
	]
	var msg := NpcPromptBuilder.build_user_message(NPC, "Can I see?", lines)
	assert_string_contains(msg, "Player: Nice gears.\nFizzwick: Patented, every one.")
	assert_true(msg.find("Patented") < msg.find("Can I see?"), "history comes before the new line")
