extends GutTest
## End-to-end: AI-proposed quests in the village (scenes/world/village.tscn),
## through the Conversation UI, the quest log (J) and the SaveSystem, with a
## FakeAiProvider standing in for the NPCs' replies.
##
## - Marta offers a quest (fetch three glowcaps, go to the forest edge, two
##   bowls of stew as the reward); the quest card shows it and Accept takes
##   it on. The player gathers the glowcaps from their pickups, the game is
##   saved and loaded mid-way, the player walks to the forest edge, and
##   talking to Marta hands the glowcaps over; her complete_quest gives the
##   reward once, and she keeps a fact about it. The quest log follows.
## - Agreeing in words (accept_quest) takes a quest on; Decline forgets it,
##   and the NPC sees the player said no; complete_quest before the
##   objectives are met is rejected.
## - An offer with an unknown item is rejected; the NPC's line still plays.
## - Brannoc's deliver and talk objectives: the horseshoe he hands over
##   reaches Elowen when the player talks to her, and her complete_objective
##   ticks the talk off.
##
## Saves go to a test-only folder, never the player's user://saves.

const SCENE := preload("res://scenes/world/village.tscn")
const TEST_ROOT := "user://test_saves/quests_village"
const TIMEOUT := 30.0
const MARTA_QUEST := {
	"type": "offer_quest",
	"title": "Glowcaps for the stew",
	"description": "Fetch three glowcaps from the standing stones for my harvest stew.",
	"objectives": [
		{"type": "fetch", "item_id": "glowcap", "count": 3},
		{"type": "visit", "place_id": "forest_edge"},
	],
	"reward": {"item_id": "glowcap_stew", "count": 2},
}

var _saves: Node
var _clock: Node
var _saved := {}
var _fake: FakeAiProvider
var _village: Village
var _player: Player
var _conversation: Conversation


func before_all() -> void:
	_saves = get_tree().root.get_node("SaveSystem")
	_clock = get_tree().root.get_node("GameClock")
	_saved = {"root": _saves.root_dir, "paused": _clock.paused, "hour": _clock.hour, "day": _clock.day}
	_saves.root_dir = TEST_ROOT
	_fake = FakeAiProvider.new()
	add_child(_fake)


func after_all() -> void:
	_free_village()
	_saves.delete_slot()
	_saves.new_game()
	_saves.root_dir = _saved.root
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused
	_fake.free()


func before_each() -> void:
	_saves.delete_slot()
	_saves.new_game()
	_clock.paused = true
	_clock.day = 1
	_clock.set_time(8.0)  # Marta at the tavern.
	_fake.replies.clear()
	_fake.received.clear()
	await _start_village()


func after_each() -> void:
	_free_village()


func _start_village() -> void:
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_conversation = _village.conversation
	_conversation.provider = _fake
	await UnwatchedWaits.navigation(self, _village, TIMEOUT)


func _free_village() -> void:
	if is_instance_valid(_village):
		_conversation.close()
		_village.quest_log_screen.close()
		_village.free()


func _npc(id: String) -> Npc:
	return _village.get_node("Npcs").get_npc(id)


func _reply(speech: String, actions := []) -> void:
	_fake.replies.append({"text": JSON.stringify({"speech": speech, "mood": "happy", "actions": actions}),
			"delay_sec": 0.1})


## Opens a conversation with [param npc], the player in front of it.
func _open(npc: Npc) -> void:
	_conversation.close()
	_player.global_position = npc.global_position + Vector3(0.0, 0.5, 1.5)
	_player.velocity = Vector3.ZERO
	await wait_physics_frames(2)
	assert_true(_conversation.open(npc, _player), "the conversation with %s opens" % npc.display_name())


## Says [param text] in the open conversation; returns the NPC's turn.
func _say(text: String) -> NpcTurnResult:
	# Not watched: a test frees this village (#54).
	var reply := UnwatchedWaits.record_next(_conversation.turn_finished)
	_conversation.send_message(text)
	return (await UnwatchedWaits.next_emit(self, reply, TIMEOUT, "the reply"))[0]


func _send_action(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await wait_process_frames(2)
	event = InputEventAction.new()
	event.action = action
	event.pressed = false
	Input.parse_input_event(event)
	await wait_process_frames(1)


func _press(button_name: String) -> void:
	var button: Button = _conversation.get_node("%" + button_name)
	assert_true(button.is_visible_in_tree(), "%s shows" % button_name)
	assert_false(button.disabled, "%s can be pressed" % button_name)
	button.pressed.emit()
	await wait_process_frames(1)


func test_marta_s_quest_from_offer_to_reward_across_a_save() -> void:
	var marta := _npc("marta")
	var log := _village.quest_log
	assert_eq(marta.inventory.count_of("glowcap_stew"), 2)

	# She offers it; the card shows it.
	await _open(marta)
	assert_false(_conversation.is_quest_card_shown(), "no card before an offer")
	_reply("Glowcaps, love. Three of them, from the stones. Bring them and a bowl of stew is yours.", [MARTA_QUEST])
	var turn := await _say("Hello Marta. Is there anything I can help you with?")
	assert_eq(turn.rejected, [] as Array[Dictionary], "the offer is valid")
	assert_true(_conversation.is_quest_card_shown(), "the quest card shows")
	var card := _conversation.get_quest_card_text()
	assert_string_contains(card, "Glowcaps for the stew")
	assert_string_contains(card, "Fetch three glowcaps from the standing stones")
	assert_string_contains(card, "Bring 3 × Glowcap to Marta Hollyhock")
	assert_string_contains(card, "Go to the forest edge")
	assert_string_contains(card, "Reward: 2 × Glowcap stew")
	var quest := log.pending_offer("marta")
	assert_eq(quest.state, Quest.OFFERED)
	assert_string_contains(_fake.received[-1].system_prompt, "\"type\": \"offer_quest\",\"title\"",
			"the prompt describes the offer format")
	assert_string_contains(_fake.received[-1].system_prompt, "|glowcap|", "and names the id of what she wants (#189)")
	assert_string_contains(_fake.received[-1].system_prompt, marta.sheet.quest_seed, "and her quest seed")

	# Accept on the card.
	await _press("AcceptButton")
	assert_eq(quest.state, Quest.ACTIVE)
	assert_false(_conversation.is_quest_card_shown(), "the card is gone")
	assert_string_contains(_conversation.get_transcript_text(), "You take on the quest \"Glowcaps for the stew\".")
	assert_eq(marta.inventory.count_of("glowcap_stew"), 0, "the reward is put by for the player")
	_conversation.close()

	# The quest log (J).
	await wait_physics_frames(2)
	await _send_action(&"quest_log")
	var screen := _village.quest_log_screen
	assert_true(screen.is_open(), "J opens the quest log")
	assert_false(_player.controls_enabled, "the player's controls are taken")
	assert_string_contains(screen.get_text(), "Glowcaps for the stew")
	assert_string_contains(screen.get_text(), "Given by Marta Hollyhock")
	assert_string_contains(screen.get_text(), "[ ] Bring 3 × Glowcap to Marta Hollyhock (0/3 in your pack)")
	assert_string_contains(screen.get_text(), "Reward: 2 × Glowcap stew")

	# Gather the glowcaps; the log follows the pack while it is open.
	for node_name in ["GlowcapStones1", "GlowcapStones2", "GlowcapStones3"]:
		(_village.get_node("Mossbrook/Pickups/" + node_name) as MaterialPickup).interact(_player)
	assert_eq(_player.inventory.count_of("glowcap"), 3)
	assert_eq(quest.objectives[0].progress, 3)
	assert_string_contains(screen.get_text(), "(3/3 in your pack)")
	await _send_action(&"quest_log")
	assert_false(screen.is_open(), "J closes it")
	assert_true(_player.controls_enabled)

	# Save, quit and continue part way.
	assert_eq(_saves.write_slot(_saves.collect()), OK)
	var saved_world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
			_saves.slot_path().path_join("world.json")))
	assert_eq(saved_world.quests.quests[0].title, "Glowcaps for the stew", "quests are in world.json")
	_free_village()
	_saves.new_game()
	assert_eq(_saves.load_game(), OK)
	await _start_village()
	log = _village.quest_log
	marta = _npc("marta")
	quest = log.get_quest("marta_1")
	assert_not_null(quest, "the quest came back")
	assert_eq(quest.state, Quest.ACTIVE)
	assert_eq(quest.objectives[0].progress, 3)
	assert_false(quest.objectives[1].done)
	assert_eq(_player.inventory.count_of("glowcap"), 3)
	assert_eq(marta.inventory.count_of("glowcap_stew"), 0)

	# Turning it in too early is refused.
	await _open(marta)
	assert_true(_conversation.get_transcript_text().contains("You hand Marta Hollyhock 3 × Glowcap"),
			"the glowcaps are handed over when they talk")
	assert_true(quest.objectives[0].done)
	_reply("Not yet, dear: you've not seen the forest edge.", [{"type": "complete_quest", "quest_id": "marta_1"}])
	turn = await _say("Here you are. Is that all?")
	assert_eq(turn.rejected.size(), 1, "complete_quest is rejected")
	assert_string_contains(turn.rejected[0].reason, "not every objective is done: go to forest_edge")
	assert_eq(_player.inventory.count_of("glowcap_stew"), 0, "no reward")
	_conversation.close()

	# Go to the forest edge.
	_player.global_position = _village.get_place_position("forest_edge") + Vector3(2.0, 1.0, 0.0)
	_player.velocity = Vector3.ZERO
	await wait_seconds(0.6)
	assert_true(quest.objectives[1].done, "reached the forest edge")
	assert_eq(_player.hud.last_toast(), {"eyebrow": Hud.QUEST_UPDATED, "title": "Glowcaps for the stew",
			"body": "Done: Go to the forest edge"})

	# Turn it in.
	await _open(marta)
	_reply("Bless you! Here, two bowls of my best stew.", [{"type": "complete_quest", "quest_id": "marta_1"}])
	turn = await _say("I went to the forest edge too. All done?")
	var prompt: String = _fake.received[-1].system_prompt
	assert_string_contains(prompt, "The player is on your quest \"Glowcaps for the stew\" (marta_1)")
	assert_string_contains(prompt, "Every objective is done: turn it in.")
	assert_string_contains(prompt, "\"type\": \"complete_quest\"", "complete_quest is listed now")
	assert_false(prompt.contains("\"type\": \"offer_quest\""), "and offer_quest is not, while she has a quest on")
	assert_eq(turn.rejected, [] as Array[Dictionary])
	assert_eq(quest.state, Quest.COMPLETED)
	assert_eq(_player.inventory.count_of("glowcap_stew"), 2, "the reward is in the pack")
	assert_eq(_player.inventory.count_of("glowcap"), 0)
	assert_eq(marta.inventory.count_of("glowcap"), 3, "Marta has the glowcaps")
	assert_string_contains(_conversation.get_transcript_text(),
			"Quest complete: Glowcaps for the stew. Marta Hollyhock gives you 2 × Glowcap stew.")
	assert_true(marta.memory.facts.any(func(f: Dictionary) -> bool:
		return str(f.fact).contains("Glowcaps for the stew")), "she remembers it")

	# Once only.
	_reply("Already paid you, love.", [{"type": "complete_quest", "quest_id": "marta_1"}])
	turn = await _say("And my reward?")
	assert_eq(turn.rejected.size(), 1)
	assert_eq(_player.inventory.count_of("glowcap_stew"), 2, "the reward is given exactly once")
	_conversation.close()

	await wait_physics_frames(2)
	assert_true(_village.quest_log_screen.open(), "the log opens")
	var text := _village.quest_log_screen.get_text()
	assert_eq(_village.quest_log_screen.current_tab(), QuestLogScreen.COMPLETED, "on the Completed tab")
	assert_string_contains(text, "Glowcaps for the stew — Marta Hollyhock · Mossbrook — 2/2")
	assert_string_contains(text, "[x] Bring 3 × Glowcap to Marta Hollyhock")
	assert_string_contains(text, "[x] Go to the forest edge")
	assert_string_contains(text, "Reward: 2 × Glowcap stew (received)")
	_village.quest_log_screen.close()


func test_agreeing_in_words_accepts_and_decline_forgets_the_offer() -> void:
	var marta := _npc("marta")
	var log := _village.quest_log
	await _open(marta)
	_reply("Would you fetch me three glowcaps?", [MARTA_QUEST])
	await _say("Any work going?")
	assert_true(_conversation.is_quest_card_shown())

	await _press("DeclineButton")
	assert_false(_conversation.is_quest_card_shown())
	assert_null(log.pending_offer("marta"), "the offer is forgotten")
	assert_string_contains(_conversation.get_transcript_text(), "You decline the quest \"Glowcaps for the stew\".")
	_reply("Suit yourself.")
	await _say("Sorry, not today.")
	assert_string_contains(_fake.received[-1].user_message, "(I decline your quest \"Glowcaps for the stew\".)",
			"she sees the player said no")

	_reply("Then would you fetch them after all?", [MARTA_QUEST])
	await _say("Actually, ask me again.")
	var quest := log.pending_offer("marta")
	assert_eq(quest.id, "marta_2")
	assert_false(_fake.received[-1].system_prompt.contains("accept_quest"), "no accept_quest without an offer")
	_reply("Wonderful, off you go!", [{"type": "accept_quest", "quest_id": "marta_2"}])
	var turn := await _say("Yes, I'll do it.")
	assert_string_contains(_fake.received[-1].system_prompt, "\"type\": \"accept_quest\"",
			"accept_quest is listed with an offer waiting")
	assert_string_contains(_fake.received[-1].system_prompt,
			"You offered \"Glowcaps for the stew\" (marta_2), not accepted yet")
	assert_eq(turn.rejected, [] as Array[Dictionary])
	assert_eq(quest.state, Quest.ACTIVE, "agreeing in words accepted it")
	assert_false(_conversation.is_quest_card_shown())
	assert_string_contains(_conversation.get_transcript_text(), "You take on the quest \"Glowcaps for the stew\".")

	_reply("And again!", [{"type": "accept_quest"}])
	turn = await _say("Yes, yes.")
	assert_eq(turn.rejected.size(), 1, "nothing left to accept")


func test_an_invalid_offer_is_rejected_and_the_line_still_plays() -> void:
	await _open(_npc("marta"))
	var bad := MARTA_QUEST.duplicate(true)
	bad.objectives[0].item_id = "dragon_egg"
	_reply("Bring me a dragon egg!", [bad])
	var turn := await _say("Any work?")
	assert_eq(turn.rejected.size(), 1)
	assert_eq(turn.rejected[0].reason, "objective 1: unknown item \"dragon_egg\"")
	assert_string_contains(_conversation.get_transcript_text(), "Marta Hollyhock: Bring me a dragon egg!")
	assert_false(_conversation.is_quest_card_shown())
	assert_true(_village.quest_log.quests().is_empty())


func test_brannoc_s_horseshoe_reaches_elowen_and_she_ticks_off_the_talk() -> void:
	var brannoc := _npc("brannoc")
	var elowen := _npc("elowen")
	var log := _village.quest_log
	await _open(brannoc)
	_reply("Take this horseshoe to Elowen, and ask her about the wardens' lanterns.", [{
		"type": "offer_quest",
		"title": "A shoe for the warden",
		"description": "Bring Elowen a horseshoe and ask her about the lanterns.",
		"objectives": [
			{"type": "deliver", "item_id": "horseshoe", "npc_id": "Elowen"},
			{"type": "talk", "npc_id": "elowen", "topic": "the wardens' lanterns"},
		],
		"reward": {"crafted": {"base_type": "trinket", "name": "Lucky nail", "description": "A bent nail.",
				"tint": "#888888", "stats": {"luck": 50}}},
	}])
	await _say("Need anything?")
	assert_true(_conversation.is_quest_card_shown())
	assert_string_contains(_conversation.get_quest_card_text(), "Take Horseshoe to Elowen Thistlewood")
	assert_string_contains(_conversation.get_quest_card_text(), "Reward: Lucky nail")
	await _press("AcceptButton")
	assert_string_contains(_conversation.get_transcript_text(), "Brannoc Ironvein gives you Horseshoe.")
	assert_eq(_player.inventory.count_of("horseshoe"), 1)
	var quest := log.get_quest("brannoc_1")

	await _open(elowen)
	assert_string_contains(_conversation.get_transcript_text(),
			"You hand Elowen Thistlewood Horseshoe (A shoe for the warden).")
	assert_eq(elowen.inventory.count_of("horseshoe"), 1)
	assert_true(quest.objectives[0].done)
	_reply("The lanterns? They light the way for the spirits.", [{"type": "complete_objective", "quest_id": "brannoc_1"}])
	await _say("Brannoc asked me to ask you about the wardens' lanterns.")
	var prompt: String = _fake.received[-1].system_prompt
	assert_string_contains(prompt, "Brannoc Ironvein's quest \"A shoe for the warden\" (brannoc_1) has the player "
			+ "talk with you about the wardens' lanterns")
	assert_string_contains(prompt, "\"type\": \"complete_objective\"")
	assert_true(quest.objectives[1].done)
	assert_string_contains(_conversation.get_transcript_text(),
			"Quest \"A shoe for the warden\": you have talked with Elowen Thistlewood.")

	await _open(brannoc)
	_reply("Good work. Here.", [{"type": "complete_quest", "quest_id": "brannoc_1"}])
	await _say("It's done.")
	assert_eq(quest.state, Quest.COMPLETED)
	var nail := _player.inventory.get_item("quest_brannoc_1")
	assert_not_null(nail, "the crafted reward is in the pack")
	assert_eq(nail.stats, {"luck": float(QuestLog.REWARD_BUDGET)}, "held to the reward budget")
