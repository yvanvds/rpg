extends GutTest
## End-to-end: the conversation panel as the Brass & Vellum Dialogue
## (scenes/ui/conversation.tscn, design_system/components/Dialogue) in the
## village (scenes/world/village.tscn), with a FakeAiProvider.
##
## Opening shows the NPC's portrait (by NPC id), the nameplate with its name
## and role, its mood in words and an empty line, in a panel docked at the
## bottom centre, at most 960 px wide. Sending shows the player's line and
## the thinking indicator and disables the field and Speak; the reply
## replaces the dots. The History window lists every line in order, and Esc
## there closes the window, not the conversation. A quest offer is a
## parchment card with the title, giver and objectives, and Accept and
## Decline outside the parchment; Accept starts the quest.
##
## Run with a display (xvfb-run at 1920×1080, not --headless) to also save
## screenshots to user://screenshots/dialogue_*.png. Saves go to a test-only
## folder.

const SCENE := preload("res://scenes/world/village.tscn")
const TEST_ROOT := "user://test_saves/conversation_dialogue"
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
	_saves.delete_slot()
	_saves.new_game()
	_clock.paused = true
	_clock.day = 1
	_clock.set_time(8.0)  # Marta at the tavern.
	_fake = FakeAiProvider.new()
	add_child(_fake)
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_conversation = _village.conversation
	_conversation.provider = _fake
	await UnwatchedWaits.navigation(self, _village, TIMEOUT)


func after_all() -> void:
	_conversation.close()
	_village.free()
	_saves.delete_slot()
	_saves.new_game()
	_saves.root_dir = _saved.root
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused
	_fake.free()


func before_each() -> void:
	_conversation.close()
	_fake.replies.clear()
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, false)


func after_each() -> void:
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, false)


func _npc(id: String) -> Npc:
	return _village.get_node("Npcs").get_npc(id)


func _open(npc: Npc) -> void:
	_player.global_position = npc.global_position + Vector3(0.0, 0.5, 1.5)
	_player.velocity = Vector3.ZERO
	_player.look_toward(Vector3.FORWARD)
	await wait_physics_frames(2)
	assert_true(_conversation.open(npc, _player), "the conversation with %s opens" % npc.display_name())
	await wait_process_frames(2)


func _reply(speech: String, mood := "happy", actions := [], delay_sec := 0.3) -> void:
	_fake.replies.append({"text": JSON.stringify({"speech": speech, "mood": mood, "actions": actions}),
			"delay_sec": delay_sec})


func _wait_turn() -> NpcTurnResult:
	watch_signals(_conversation)
	await wait_for_signal(_conversation.turn_finished, TIMEOUT, "the reply")
	await wait_process_frames(2)
	return get_signal_parameters(_conversation, "turn_finished")[0]


func _node(unique_name: String) -> Node:
	return _conversation.get_node("%" + unique_name)


func _shot(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var gut_layers := get_tree().root.find_children("GutLayer", "CanvasLayer", true, false)
	for layer: CanvasLayer in gut_layers:
		layer.visible = false
	await wait_process_frames(3)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/dialogue_%s.png" % file
	get_viewport().get_texture().get_image().save_png(path)
	for layer: CanvasLayer in gut_layers:
		layer.visible = true
	gut.p("screenshot: %s" % ProjectSettings.globalize_path(path))


func test_opening_shows_the_portrait_nameplate_mood_and_an_empty_line() -> void:
	await _open(_npc("marta"))
	var porthole: BvPorthole = _node("Porthole")
	assert_eq(porthole.texture.resource_path, NpcPortrait.path_for("marta"), "Marta's own portrait")
	assert_eq(_node("NameLabel").text, "Marta Hollyhock")
	assert_true(_node("NameLabel").uppercase, "the nameplate is set in capitals")
	assert_eq(_node("RoleLabel").text, "tavern keeper and council member", "her role, from the world data")
	assert_true(_node("Nameplate").is_ancestor_of(_node("RoleLabel")), "on the nameplate")
	assert_eq(_node("MoodLabel").text, "neutral", "the mood, in words")
	assert_true(_node("MoodLabel").is_visible_in_tree())
	assert_eq(_conversation.get_line_text(), "", "nothing said yet")
	assert_false(_node("PlayerLine").visible, "nor by the player")
	assert_false(_node("Thinking").visible)
	assert_eq(_node("MessageInput").placeholder_text, "Say something in your own words…")
	assert_true(_node("MessageInput").has_focus())
	assert_false(_node("SpeakButton").disabled)

	var panel: Control = _node("Panel")
	var screen := panel.get_viewport_rect()
	var rect := panel.get_global_rect()
	assert_lte(rect.size.x, float(Conversation.PANEL_WIDTH), "at most 960 px wide")
	assert_almost_eq(rect.get_center().x, screen.get_center().x, 1.0, "docked at the centre")
	assert_gt(rect.end.y, screen.size.y - UiTokens.SPACE_7, "at the bottom")
	assert_lt(rect.size.y, screen.size.y / 2.0, "the world stays visible above it")
	assert_eq(panel.theme_type_variation, UiTokens.TYPE_DIALOGUE)

	# Another NPC, another portrait.
	_conversation.close()
	await _open(_npc("fizzwick"))
	assert_eq(porthole.texture.resource_path, NpcPortrait.path_for("fizzwick"))
	assert_eq(_node("NameLabel").text, "Fizzwick Brassbottom")
	assert_eq(_node("RoleLabel").text, "tinkerer and council member")


func test_sending_shows_the_thinking_dots_and_the_reply_replaces_them() -> void:
	await _open(_npc("marta"))
	await _shot("open")
	var input: LineEdit = _node("MessageInput")
	var thinking: BvThinking = _node("Thinking")
	_reply("Stew's on, love. Sit yourself down.", "curious", [], 1.0)
	input.text = "What's cooking tonight?"
	(_node("SpeakButton") as Button).pressed.emit()
	await wait_process_frames(2)

	assert_true(_conversation.busy)
	assert_true(thinking.is_visible_in_tree(), "the line becomes the thinking dots")
	assert_eq(thinking.label, "Marta is thinking")
	assert_true(thinking.is_animating(), "the dots pulse")
	assert_eq(_conversation.get_line_text(), "", "no line while she thinks")
	assert_false(input.editable, "the field is disabled")
	assert_true(_node("SpeakButton").disabled, "and so is Speak")
	assert_eq(input.text, "", "Speak sent what was typed")
	assert_eq(_node("PlayerLine").text, "You: What's cooking tonight?", "the player's line shows above")
	assert_true(_node("PlayerLine").visible)
	await _shot("thinking")

	await _wait_turn()
	assert_false(thinking.visible, "the reply replaces the dots")
	assert_eq(_conversation.get_line_text(), "Stew's on, love. Sit yourself down.")
	assert_eq(_node("Line").theme_type_variation, UiTokens.TYPE_BODY_LG, "the NPC's line is body-lg")
	assert_eq(_node("MoodLabel").text, "curious", "the mood, in words")
	assert_true(input.editable)
	assert_false(_node("SpeakButton").disabled)
	assert_true(input.has_focus())
	await _shot("reply")


func test_a_lookup_shows_the_stall_then_the_thinking_dots_then_the_answer() -> void:
	var stall := "Hm, a blade that thin... let me think."
	var answer := "Warm oil, never water, and watch the colours run."
	var brannoc := _npc("brannoc")
	await _open(brannoc)
	var thinking: BvThinking = _node("Thinking")
	var seen: Array[String] = []
	var watch := func(_speech: String) -> void:
		seen.append("dots" if thinking.visible else "line: " + _conversation.get_line_text())
	_conversation.speech_streamed.connect(watch)
	for reply: Array in [[stall, [{"type": "lookup", "topic": "tempering"}]], [answer, []]]:
		_fake.replies.append({"text": JSON.stringify({"speech": reply[0], "mood": "curious", "actions": reply[1]}),
				"delay_sec": 0.6, "stream": true})
	watch_signals(_conversation)
	_conversation.send_message("How do you temper a thin blade?")
	assert_true(thinking.visible)
	await wait_for_signal(_conversation.stalled, TIMEOUT, "the stall")
	assert_signal_emitted_with_parameters(_conversation, "stalled", [stall])
	assert_signal_not_emitted(_conversation, "turn_finished")
	assert_eq(seen[-1], "line: " + stall, "the stall streamed in, without the dots")
	assert_eq(_conversation.get_line_text(), stall, "the stall stays to be read")
	assert_true(thinking.is_visible_in_tree(), "and he is thinking again")
	assert_true(_conversation.busy)
	assert_false(_node("MessageInput").editable, "the answer is still to come")
	await _shot("stall")
	seen.clear()

	var turn := await _wait_turn()
	assert_eq(turn.lines(), PackedStringArray([stall, answer]))
	assert_gt(seen.size(), 1, "the answer streamed in")
	assert_true(seen[0].begins_with("line: W"), "in place of the stall and the dots: %s" % seen[0])
	assert_false(thinking.visible)
	assert_eq(_conversation.get_line_text(), answer)
	assert_true(_node("MessageInput").editable)
	assert_string_contains(_conversation.get_transcript_text(), "Brannoc Ironvein: %s\n\nBrannoc Ironvein: %s"
			% [stall, answer])
	assert_eq(_conversation.get_transcript_text().count("Brannoc Ironvein:"), 2, "both lines, once each")
	assert_string_contains(_fake.received[-1].system_prompt, "lodestone", "the entry is in the second prompt")
	await _shot("stall_answered")

	# The second request fails: the fallback line follows the stall, and the
	# message is back in the field. This provider does not stream.
	_reply(stall, "neutral", [{"type": "lookup", "topic": "tempering"}], 0.05)
	_fake.replies.append({"error": "no connection", "delay_sec": 0.05})
	_conversation.send_message("And a thick one?")
	turn = await _wait_turn()
	assert_true(turn.fallback)
	assert_eq(_conversation.get_line_text(), "Brannoc Ironvein seems lost in thought.")
	assert_string_contains(_conversation.get_transcript_text(),
			"Brannoc Ironvein: %s\n\nBrannoc Ironvein seems lost in thought." % stall)
	assert_eq(_node("MessageInput").text, "And a thick one?")
	assert_false(thinking.visible)

	# Closed while he looks it up: nothing more shows.
	brannoc.memory.clear()
	_reply(stall, "neutral", [{"type": "lookup", "topic": "tempering"}], 0.05)
	_reply("UNSEEN", "neutral", [], 0.2)
	_conversation.send_message("And a thick one?")
	watch_signals(_conversation)
	await wait_for_signal(_conversation.stalled, TIMEOUT, "the stall")
	_conversation.close()
	assert_false(thinking.visible)
	await wait_until(func() -> bool: return _fake.pending_count() == 0, TIMEOUT, "the answer arrives anyway")
	await wait_process_frames(2)
	assert_eq(brannoc.memory.recent.map(func(l: Dictionary) -> String: return l.text), ["And a thick one?", stall],
			"he remembers what was heard, not the answer nobody saw")
	assert_false(_conversation.get_transcript_text().contains("UNSEEN"))
	brannoc.memory.clear()
	_conversation.speech_streamed.disconnect(watch)


func test_a_rumour_is_waited_for_with_the_thinking_dots_once_and_is_saved() -> void:
	var telling := "So big a town that the soot never settles, or so the bargemen say."
	var marta := _npc("marta")
	marta.memory.clear()
	await _open(marta)
	var thinking: BvThinking = _node("Thinking")
	_fake.received.clear()
	_fake.replies.append({"text": JSON.stringify({"telling": telling}), "delay_sec": 0.4})
	_reply("Gearhaven, love? Never been. All soot, I hear.", "curious", [], 0.4)
	_conversation.send_message("Have you ever been to Gearhaven?")
	await wait_until(func() -> bool: return _fake.received.size() == 2, TIMEOUT, "the blur is done")
	assert_true(thinking.is_visible_in_tree(), "she is still thinking")
	assert_eq(_conversation.get_line_text(), "", "nothing is said before the reply")
	assert_false(_node("MessageInput").editable)
	var turn := await _wait_turn()
	assert_false(turn.fallback, turn.error)
	assert_eq(_conversation.get_line_text(), turn.speech)
	assert_false(thinking.visible)
	assert_eq(_fake.received.map(func(job: AiJob) -> String: return job.tier),
			[AiProvider.TIER_FAST, AiProvider.TIER_SMART])
	assert_string_contains(_fake.received[1].system_prompt, "- Gearhaven: " + telling)
	assert_false(_fake.received[1].system_prompt.contains("Piston Gate"), "the full entry stays out")
	assert_false(_conversation.get_transcript_text().contains(telling), "the telling is hers, not a line")
	_conversation.close()

	# Saved and loaded, it is the same telling, with no second request for it.
	assert_eq(_saves.save_game(), OK)
	marta.memory.clear()
	assert_eq(_saves.load_game(), OK)
	assert_eq(marta.memory.tellings_by_id(), {"lore:gearhaven": telling})
	await _open(marta)
	_reply("As I said, dearie: soot.", "neutral", [], 0.05)
	_conversation.send_message("Tell me of Gearhaven again.")
	await _wait_turn()
	assert_eq(_fake.received.size(), 3)
	assert_string_contains(_fake.received[2].system_prompt, "- Gearhaven: " + telling)
	_conversation.close()
	marta.memory.clear()


func test_the_thinking_dots_stand_still_with_reduced_motion() -> void:
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, true)
	await _open(_npc("marta"))
	_reply("Hm.", "neutral", [], 0.5)
	_conversation.send_message("Hello?")
	await wait_process_frames(2)
	var thinking: BvThinking = _node("Thinking")
	assert_true(thinking.is_visible_in_tree())
	assert_false(thinking.is_animating(), "no pulse")
	for dot in thinking.get_dots():
		assert_eq(dot.modulate.a, 1.0, "the dots stay lit")
	await _wait_turn()


func test_the_history_window_lists_every_line_in_order() -> void:
	await _open(_npc("marta"))
	_reply("Morning! Ale or stew?", "happy", [], 0.05)
	_conversation.send_message("Good morning, Marta.")
	await _wait_turn()
	_reply("Stew it is. Mind, it's hot.", "neutral", [], 0.05)
	_conversation.send_message("Stew, please.")
	await _wait_turn()
	assert_eq(_conversation.get_line_text(), "Stew it is. Mind, it's hot.", "the panel shows the last line only")
	assert_false(_conversation.is_history_open())

	(_node("HistoryButton") as Button).pressed.emit()
	await wait_process_frames(2)
	assert_true(_conversation.is_history_open(), "the History button opens it")
	var window: BvWindow = _node("History")
	assert_eq(window.title, "History")
	assert_true(window.is_visible_in_tree())
	var transcript := _conversation.get_transcript_text()
	var lines := [
		"You approach Marta Hollyhock.",
		"You: Good morning, Marta.",
		"Marta Hollyhock: Morning! Ale or stew?",
		"You: Stew, please.",
		"Marta Hollyhock: Stew it is. Mind, it's hot.",
	]
	var at := -1
	for line in lines:
		var found := transcript.find(line)
		assert_gt(found, at, "\"%s\" comes next" % line)
		at = found
	assert_true(window.is_ancestor_of(_node("Transcript")), "the transcript is in the window")
	await _shot("history")

	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	Input.parse_input_event(cancel)
	await wait_process_frames(2)
	assert_false(_conversation.is_history_open(), "Esc closes the window")
	assert_true(_conversation.is_open(), "but not the conversation")
	assert_true(_node("MessageInput").has_focus(), "the field has the focus back")


func test_a_quest_offer_is_a_parchment_card_with_accept_and_decline_outside_it() -> void:
	var marta := _npc("marta")
	await _open(marta)
	assert_false(_conversation.is_quest_card_shown())
	_reply("Glowcaps, love. Three of them, from the stones.", "happy", [MARTA_QUEST], 0.1)
	_conversation.send_message("Is there anything I can help you with?")
	var turn := await _wait_turn()
	assert_eq(turn.rejected, [] as Array[Dictionary], "the offer is valid")

	assert_true(_conversation.is_quest_card_shown(), "the card shows")
	var card: BvParchment = _node("QuestCard")
	assert_true(card.is_visible_in_tree())
	assert_eq(card.title, "Glowcaps for the stew")
	assert_eq(card.meta, "Offered by Marta Hollyhock", "and who gives it")
	var objectives := card.get_objectives().map(func(o: BvObjective) -> String: return o.text)
	assert_eq(objectives, ["Bring 3 × Glowcap to Marta Hollyhock", "Go to the forest edge"], "its objectives")
	assert_string_contains(card.text, "Reward: 2 × Glowcap stew")
	var accept: Button = _node("AcceptButton")
	var decline: Button = _node("DeclineButton")
	for button in [accept, decline]:
		assert_true(button.is_visible_in_tree())
		assert_false(card.is_ancestor_of(button), "%s is not on the parchment" % button.text)
	assert_eq(accept.theme_type_variation, &"", "Accept is the brass plate")
	assert_eq(decline.theme_type_variation, UiTokens.TYPE_GHOST_BUTTON, "Decline is a ghost button")
	assert_gt(accept.get_global_rect().position.y, card.get_global_rect().end.y - 1.0, "below the card")
	assert_eq(_conversation.get_line_text(), "Glowcaps, love. Three of them, from the stones.")
	await _shot("quest")

	var quest := _village.quest_log.pending_offer("marta")
	accept.pressed.emit()
	await wait_process_frames(1)
	assert_eq(quest.state, Quest.ACTIVE, "Accept starts the quest")
	assert_false(_conversation.is_quest_card_shown())
	assert_string_contains(_node("Narration").text, "You take on the quest \"Glowcaps for the stew\".",
			"told under the line")
	assert_string_contains(_conversation.get_transcript_text(), "You take on the quest \"Glowcaps for the stew\".")
	_conversation.close()
