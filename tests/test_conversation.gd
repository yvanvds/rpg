extends GutTest
## End-to-end: talking to an NPC in the village (scenes/world/village.tscn)
## through the Conversation UI (scenes/ui/conversation.tscn), with a
## FakeAiProvider. The interact action opens the conversation; Enter sends a
## message and the scripted reply shows in the transcript; an accepted
## walk_to moves the NPC once the conversation is closed; a provider timeout
## gives the fallback line and leaves the UI usable; the game clock is paused
## while the conversation is open; streamed speech shows before the turn is
## done; the NPC can end the conversation; the NPC remembers the player in
## the next conversation, and its memory is compacted once the conversation
## has closed; the NPC sees the player's race, and their name only once
## told.
##
## The GameClock autoload is held at 08:00 (Marta is at the tavern). Runs at
## twice the game speed (Engine.time_scale), to keep the walks short.

const SCENE := preload("res://scenes/world/village.tscn")
const TIME_SCALE := 2.0
const ARRIVAL_RADIUS := 3.0
## Real seconds to allow for a walk or a turn.
const TIMEOUT := 30.0

var _village: Village
var _spawner: NpcSpawner
var _player: Player
var _conversation: Conversation
var _fake: FakeAiProvider
var _marta: Npc
var _clock: Node
var _saved_clock := {}
## The answers that came in and that no test has waited for yet.
var _turns: Array[NpcTurnResult] = []


func before_all() -> void:
	_clock = get_tree().root.get_node("GameClock")
	_saved_clock = {"paused": _clock.paused, "hour": _clock.hour}
	_clock.paused = true
	_clock.set_time(8.0)
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_spawner = _village.get_node("Npcs")
	_conversation = _village.conversation
	_conversation.turn_finished.connect(func(turn: NpcTurnResult) -> void: _turns.append(turn))
	_fake = FakeAiProvider.new()
	add_child(_fake)
	_conversation.provider = _fake
	_marta = _spawner.get_npc("marta")
	await UnwatchedWaits.navigation(self, _village, 30.0)
	Engine.time_scale = TIME_SCALE
	await wait_until(func() -> bool: return _marta.state == Npc.State.AT_PLACE, TIMEOUT, "Marta at the tavern")


func after_all() -> void:
	Engine.time_scale = 1.0
	_conversation.close()
	_clock.set_time(_saved_clock.hour)
	_clock.paused = _saved_clock.paused
	_village.free()
	_fake.free()


func before_each() -> void:
	_conversation.close()
	_turns.clear()
	_conversation.timeout_sec = 0.0
	_conversation.provider = _fake
	_fake.replies.clear()
	_clock.paused = true
	for npc in _spawner.get_npcs():
		npc.memory.clear()
		npc.memory.recent_threshold_chars = NpcMemory.DEFAULT_RECENT_THRESHOLD


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


## Puts the player 1.5 m in front of [param npc], facing it.
func _stand_before(npc: Npc) -> void:
	var offset := Vector3(0.0, 0.0, 1.5)
	_player.global_position = npc.global_position + offset + Vector3.UP * 0.5
	_player.velocity = Vector3.ZERO
	_player.look_toward(-offset.normalized())
	await wait_physics_frames(3)


func _open_with(npc: Npc) -> void:
	await _stand_before(npc)
	assert_true(_conversation.open(npc, _player), "the conversation opens")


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


## Types [param text] into the message input and presses Enter.
func _say(text: String) -> void:
	var input: LineEdit = _conversation.get_node("%MessageInput")
	assert_true(input.has_focus(), "the input has the focus")
	input.text = text
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.physical_keycode = KEY_ENTER
	enter.pressed = true
	Input.parse_input_event(enter)
	await wait_process_frames(1)
	enter = enter.duplicate()
	enter.pressed = false
	Input.parse_input_event(enter)
	await wait_process_frames(1)


func _reply(speech: String, mood := "neutral", actions := [], delay_sec := 0.3, stream := false) -> void:
	_fake.replies.append({
		"text": JSON.stringify({"mood": mood, "speech": speech, "actions": actions}, "", false),  # In this order.
		"delay_sec": delay_sec,
		"stream": stream,
	})


## The NPC's next answer that no test has waited for yet. A quick one can be in already as this is called.
func _wait_turn() -> NpcTurnResult:
	assert_true(await wait_until(func() -> bool: return not _turns.is_empty(), TIMEOUT), "the NPC answers")
	return _turns.pop_front()


func test_the_interact_action_opens_the_conversation_and_esc_closes_it() -> void:
	await _stand_before(_marta)
	assert_eq(_player.current_interactable, _marta.interactable, "Marta is offered")
	var panel: Control = _conversation.get_node("%Panel")
	assert_false(panel.visible, "no conversation yet")

	await _send_action(&"interact")
	assert_true(_conversation.is_open(), "the interact action opened the conversation")
	assert_eq(_conversation.npc, _marta)
	assert_true(panel.visible, "the panel shows")
	assert_eq(_conversation.get_node("%NameLabel").text, "Marta Hollyhock")
	assert_eq(_conversation.get_node("%MoodLabel").text, "neutral")
	assert_string_contains(_conversation.get_transcript_text(), "You approach Marta Hollyhock.")
	assert_true(_marta.is_talking(), "she stops to talk")
	assert_false(_player.controls_enabled, "the player's controls are taken")
	assert_null(_player.current_interactable, "no interact prompt while talking")
	assert_false(_player.hud.is_prompt_visible())
	assert_true(_conversation.get_node("%MessageInput").has_focus(), "the input has the focus")
	if DisplayServer.get_name() != "headless":
		assert_eq(Input.mouse_mode, Input.MOUSE_MODE_VISIBLE, "the mouse is freed")

	# Typing does not move the player, who has stepped up to her first (#329).
	assert_true(await wait_until(func() -> bool:
		return _player._talk_step == null and _player.velocity.length() < 0.01, TIMEOUT))
	assert_lt(_flat(_marta.global_position - _player.global_position).length(), 1.4, "nearer than the 1.5 m of before")
	var at := _player.global_position
	Input.action_press(&"move_forward")
	await wait_physics_frames(20)
	Input.action_release(&"move_forward")
	assert_lt(_flat(_player.global_position - at).length(), 0.05, "the player stands still")

	await _send_action(&"ui_cancel")
	assert_false(_conversation.is_open(), "Esc closed it")
	assert_false(panel.visible)
	assert_false(_marta.is_talking(), "she goes back to her day")
	assert_true(_player.controls_enabled, "the player has the controls back")
	await wait_physics_frames(3)
	assert_eq(_player.current_interactable, _marta.interactable, "she is offered again")


func test_a_message_gets_the_scripted_reply_and_walk_to_happens_after_closing() -> void:
	await _open_with(_marta)
	var thinking: BvThinking = _conversation.get_node("%Thinking")
	var input: LineEdit = _conversation.get_node("%MessageInput")
	_reply("To the well? Aye, I was going that way. Off you go, I'll follow.", "happy", [
		{"type": "walk_to", "target": "well"},
		{"type": "offer_quest", "description": "Fetch glowcaps."},
	], 0.5)

	await _say("Could you meet me at the well?")
	assert_true(_conversation.busy, "the turn is running")
	assert_true(thinking.visible, "the thinking indicator shows")
	assert_eq(thinking.label, "Marta is thinking")
	assert_false(input.editable, "no second message while she thinks")
	assert_eq(input.text, "", "the input is cleared")
	var turn := await _wait_turn()

	assert_false(turn.fallback, turn.error)
	assert_false(thinking.visible)
	var transcript := _conversation.get_transcript_text()
	assert_string_contains(transcript, "You: Could you meet me at the well?")
	assert_string_contains(transcript, "Marta Hollyhock: To the well? Aye, I was going that way.")
	assert_eq(_conversation.get_node("%MoodLabel").text, "happy")
	assert_true(_marta.is_gesturing(), "she gestures as she speaks")
	assert_false(transcript.contains("offer_quest"), "rejected actions are not shown to the player")
	assert_false(transcript.contains("not supported"), "rejected actions are not shown to the player")
	assert_eq(turn.rejected.size(), 1, "offer_quest was rejected")
	assert_true(input.editable, "the player can answer")
	assert_eq(_fake.received[-1].tier, AiProvider.TIER_SMART, "dialogue uses the smart tier")

	assert_eq(_marta.goal, {"type": "walk_to", "place": "well"}, "walk_to was accepted")
	var stood_at := _marta.global_position
	await wait_physics_frames(60)
	assert_lt(_flat(_marta.global_position - stood_at).length(), 0.05,
			"she waits for the conversation to end")

	await _send_action(&"ui_cancel")
	assert_true(await wait_until(func() -> bool:
		return _marta.current_place == "well" and _marta.state == Npc.State.AT_PLACE \
				and _flat(_marta.global_position - _village.get_place_position("well")).length() < ARRIVAL_RADIUS,
		TIMEOUT, "Marta walks to the well"), "after the conversation she walked to the well")


func test_a_timeout_gives_the_fallback_line_and_the_ui_stays_usable() -> void:
	await _open_with(_marta)
	_conversation.timeout_sec = 0.3
	_fake.replies.append({"text": "{}", "delay_sec": 10.0})
	var input: LineEdit = _conversation.get_node("%MessageInput")

	await _say("Are you there?")
	var turn := await _wait_turn()
	assert_true(turn.fallback)
	assert_string_contains(turn.error, "timed out")
	assert_string_contains(_conversation.get_transcript_text(), "Marta Hollyhock seems lost in thought.")
	assert_false(_conversation.busy)
	assert_true(input.editable, "the input is usable again")
	assert_eq(input.text, "Are you there?", "the message is back in the input, to retry")
	assert_true(input.has_focus())

	# Enter retries.
	_reply("Sorry, love, miles away. What was that?", "neutral", [], 0.05)
	await _say(input.text)
	turn = await _wait_turn()
	assert_false(turn.fallback, turn.error)
	assert_string_contains(_conversation.get_transcript_text(), "Marta Hollyhock: Sorry, love, miles away.")


## The real provider with a stand-in `claude` that stays after its reply, as the
## real one does for about 0.7 s (#565): the player can answer at once.
func test_the_player_can_answer_while_the_claude_process_is_still_there() -> void:
	var dir := OS.get_user_data_dir().path_join("test_conversation_cli_%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(dir)
	var envelope := {"type": "result", "subtype": "success", "is_error": false, "result": "",
			"structured_output": {"mood": "happy", "speech": "Morning, love.", "actions": []}}
	var file := FileAccess.open(dir.path_join("reply.jsonl"), FileAccess.WRITE)
	file.store_line(JSON.stringify(envelope))
	file.close()
	var script := dir.path_join("claude")
	file = FileAccess.open(script, FileAccess.WRITE)
	file.store_string("#!/bin/sh\ncat \"%s/reply.jsonl\"\nexec sleep 30\n" % dir)
	file.close()
	FileAccess.set_unix_permissions(script, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_EXECUTE_OWNER)
	var cli := ClaudeCliProvider.new()
	cli.path_env = dir
	add_child_autofree(cli)
	_conversation.provider = cli  # before_each() puts the fake one back.

	await _open_with(_marta)
	for text: String in ["Good morning!", "And how is the tavern?"]:
		await _say(text)
		var turn := await _wait_turn()
		assert_false(turn.fallback, turn.error)
		assert_eq(turn.speech, "Morning, love.")
		assert_false(_conversation.busy)
		assert_true(_conversation.get_node("%MessageInput").editable, "the player can answer")
		assert_true(cli._ending.any(func(ending: Dictionary) -> bool:
			return ending.pid > 0 and OS.is_process_running(ending.pid)), "while the process is still there")

	_conversation.close()
	for path in ["claude", "reply.jsonl"]:
		DirAccess.remove_absolute(dir.path_join(path))
	DirAccess.remove_absolute(dir)


func test_the_clock_is_paused_while_the_conversation_is_open() -> void:
	_clock.paused = false
	await _open_with(_marta)
	var before: float = _clock.hour
	assert_true(_clock.paused, "opening pauses the clock")
	await wait_seconds(1.0)
	assert_eq(_clock.hour, before, "no time passes while talking")
	_conversation.close()
	assert_false(_clock.paused, "closing restores it")
	await wait_seconds(0.5)
	assert_gt(_clock.hour, before, "time moves on again")

	# A clock that was paused already stays paused.
	_clock.paused = true
	await _open_with(_marta)
	_conversation.close()
	assert_true(_clock.paused)
	_clock.set_time(8.0)


func test_streamed_speech_shows_before_the_turn_is_done() -> void:
	await _open_with(_marta)
	var speech := "Well now, the stew's on and the ale is cold, and that is all a body needs."
	_reply(speech, "happy", [], 1.0, true)
	await _say("How is business?")
	var thinking: BvThinking = _conversation.get_node("%Thinking")
	assert_true(await wait_until(func() -> bool:
		return _conversation.get_transcript_text().contains("Marta Hollyhock: Well"),
		TIMEOUT, "speech starts to show"), "the speech shows as it streams in")
	assert_true(_conversation.busy, "before the turn is done")
	assert_false(thinking.visible, "the thinking indicator gives way to the speech")
	assert_false(_conversation.get_transcript_text().contains(speech), "only part of it so far")
	var turn := await _wait_turn()
	assert_false(turn.fallback, turn.error)
	var transcript := _conversation.get_transcript_text()
	assert_string_contains(transcript, "Marta Hollyhock: " + speech)
	assert_eq(transcript.count("Marta Hollyhock: Well"), 1, "the streamed line became the final one")


func test_the_npc_gestures_only_while_it_speaks() -> void:
	await _open_with(_marta)
	await wait_seconds(0.5)
	assert_false(_marta.is_gesturing(), "nobody speaks yet")

	# A long answer: she gestures until it is all there, longer than her clip takes.
	_reply("Well now, the stew's on and the ale is cold, and that is all a body needs.", "happy", [], 2.5, true)
	await _say("How is business?")
	assert_true(await wait_until(_marta.is_speaking, TIMEOUT))
	assert_true(_marta.is_gesturing())
	var turn := await _wait_turn()
	assert_false(turn.fallback, turn.error)
	assert_false(_marta.is_speaking(), "that was all")
	await wait_physics_frames(5)
	assert_false(_marta.is_gesturing(), "she listens while the player types")

	# An answer that comes in at once: one whole gesture.
	_reply("Aye.", "neutral", [], 0.05)
	await _say("Is it hot?")
	await _wait_turn()
	assert_false(_marta.is_speaking())
	await wait_physics_frames(5)
	assert_true(_marta.is_gesturing(), "she gestures for a short answer too")
	assert_true(await wait_until(func() -> bool: return not _marta.is_gesturing(), 4.0), "once")


func test_the_npc_s_feet_stay_where_they_are_as_it_gestures() -> void:
	await _open_with(_marta)
	await wait_seconds(1.0)  # She has turned to the player.
	var skeleton := Gaze.skeleton_of(_marta)
	var feet: Array[int] = [skeleton.find_bone("LeftFoot"), skeleton.find_bone("RightFoot")]
	var hand := skeleton.find_bone("RightHand")
	var seen := {"feet": [], "furthest": 0.0, "low": INF, "high": -INF}
	# As she is drawn: outside of its update a skeleton has the clip's pose.
	var look := func() -> void:
		var now := feet.map(func(bone: int) -> Vector3: return skeleton.get_bone_global_pose(bone).origin)
		if seen.feet.is_empty():
			seen.feet = now
		for i in feet.size():
			seen.furthest = maxf(seen.furthest, now[i].distance_to(seen.feet[i]))
		seen.low = minf(seen.low, skeleton.get_bone_global_pose(hand).origin.y)
		seen.high = maxf(seen.high, skeleton.get_bone_global_pose(hand).origin.y)
	_marta.gaze.modification_processed.connect(look)
	_reply("Aye.", "neutral", [], 0.05)
	await _say("Is it hot?")
	await _wait_turn()
	assert_true(_marta.is_gesturing())
	assert_true(await wait_until(func() -> bool: return not _marta.is_gesturing(), 4.0))
	await wait_seconds(Gesture.BLEND_SEC + 0.2)
	_marta.gaze.modification_processed.disconnect(look)
	assert_eq(_marta.current_animation, &"idle", "on the idle's legs")
	assert_gt(seen.high - seen.low, 0.1, "her hand goes up")
	assert_lt(seen.furthest, 0.01, "and her feet stay")
	assert_true(_marta.gaze.is_looking(), "she looks at the player meanwhile")


func test_an_npc_with_a_staff_gestures_with_its_free_hand() -> void:
	var elowen := _spawner.get_npc("elowen")
	await _open_with(elowen)
	await wait_seconds(1.0)  # She has turned to the player.
	var skeleton := Gaze.skeleton_of(elowen)
	var bones: Array[int] = [skeleton.find_bone("LeftHand"), skeleton.find_bone("RightHand")]
	var seen := {"nearest": INF, "places": [[], []]}
	var look := func() -> void:
		var hands := bones.map(func(bone: int) -> Vector3: return skeleton.get_bone_global_pose(bone).origin)
		for i in hands.size():
			seen.places[i].append(hands[i])
		seen.nearest = minf(seen.nearest, hands[0].distance_to(hands[1]))
	elowen.gaze.modification_processed.connect(look)
	_reply("Well met.", "neutral", [], 0.05)
	await _say("Good day.")
	await _wait_turn()
	assert_true(elowen.is_gesturing())
	assert_true(await wait_until(func() -> bool: return not elowen.is_gesturing(), 4.0))
	elowen.gaze.modification_processed.disconnect(look)
	var furthest: Array = seen.places.map(func(places: Array) -> float:
		return places.map(func(place: Vector3) -> float: return place.distance_to(places[0])).max())
	assert_gt(furthest[0], 0.15, "her free hand goes up")
	assert_lt(furthest[1], 0.06, "the one on the staff stays")
	assert_gt(seen.nearest, 0.5, "and they stay well apart")


func test_the_npc_stops_gesturing_when_the_talk_ends() -> void:
	await _open_with(_marta)
	_reply("Well now, that is a long story, and it begins with my grandmother.", "happy", [], 5.0, true)
	await _say("Tell me about the tavern.")
	assert_true(await wait_until(_marta.is_speaking, TIMEOUT))
	_conversation.close()
	assert_false(_marta.is_speaking())
	await wait_physics_frames(5)
	assert_false(_marta.is_gesturing(), "not at nobody")


func test_the_npc_does_not_gesture_again_when_the_actions_have_come_in_too() -> void:
	await _open_with(_marta)
	# Her words are there at once; what she does takes the rest of the time.
	_reply("Aye.", "neutral", [{"type": "offer_quest", "description": "Fetch glowcaps. ".repeat(60)}], 3.0, true)
	await _say("Have you work for me?")
	assert_true(await wait_until(_marta.is_speaking, TIMEOUT))
	assert_true(await wait_until(func() -> bool: return not _marta.is_gesturing(), 4.0))
	assert_true(_conversation.busy, "the turn still runs")
	var turn := await _wait_turn()
	assert_false(turn.fallback, turn.error)
	await wait_physics_frames(5)
	assert_false(_marta.is_gesturing(), "she has said it already")


func test_the_npc_falls_silent_when_no_more_speech_comes_in() -> void:
	await _open_with(_marta)
	_marta.speak()
	assert_true(_marta.is_speaking())
	assert_true(await wait_until(func() -> bool: return not _marta.is_speaking(), 2.0),
			"the actions of a reply come in after its words")
	_conversation.close()
	_marta.speak()
	assert_false(_marta.is_speaking(), "only in a talk")


func test_a_stand_in_gestures_once() -> void:
	# Nobody in the village is one any more (#384), so this is an NPC whose sheet has no body.
	var sheet: Dictionary = _spawner.get_npc("fizzwick").sheet.duplicate(true)
	sheet.erase("body")
	var stand_in: Npc = load("res://scenes/npc/npc.tscn").instantiate()
	stand_in.setup("stand_in", sheet, null, null, null)
	add_child_autofree(stand_in)
	stand_in.global_position = _player.global_position + Vector3(2.0, 0.0, 0.0)
	stand_in.start_talk(_player, INF)
	await wait_physics_frames(30)
	stand_in.speak()
	assert_eq(stand_in.current_animation, &"talk")
	var speaks_on := func() -> bool:
		stand_in.speak()
		return stand_in.current_animation == &"idle"
	assert_true(await wait_until(speaks_on, 4.0), "its clip doesn't loop")
	assert_true(stand_in.is_speaking())
	await wait_physics_frames(5)
	assert_eq(stand_in.current_animation, &"idle", "nor start again while it speaks on")
	stand_in.end_talk()


func test_the_conversation_keeps_its_context_and_remembers_it_next_time() -> void:
	await _open_with(_marta)
	_reply("Brannoc? Drinks too much and pays too little.", "annoyed", [], 0.05)
	await _say("What do you think of Brannoc?")
	await _wait_turn()
	_reply("Him, aye.", "neutral", [], 0.05)
	await _say("And does he pay you back?")
	await _wait_turn()
	assert_string_contains(_fake.received[-1].user_message,
			"Player: What do you think of Brannoc?\nMarta Hollyhock: Brannoc? Drinks too much and pays too little.")
	_conversation.close()

	await _open_with(_marta)
	assert_eq(_conversation.brain.history, [] as Array[Dictionary], "a new conversation starts afresh")
	assert_false(_conversation.get_transcript_text().contains("Brannoc"), "and with a clean transcript")
	_reply("You asked me about Brannoc before.", "neutral", [], 0.05)
	await _say("Hello again.")
	await _wait_turn()
	assert_string_contains(_fake.received[-1].system_prompt,
			"Player: What do you think of Brannoc?\n[day %d, 08:00] Marta Hollyhock: Brannoc? Drinks too much" % _clock.day,
			"but she remembers the last one")
	assert_false(_fake.received[-1].user_message.contains("Brannoc"), "as memory, not as this conversation")


func test_remember_and_attitude_change_her_memory() -> void:
	await _open_with(_marta)
	_fake.replies.append({"text": JSON.stringify({"speech": "Tamsin, is it? I'll remember that.", "mood": "happy",
			"attitude_delta": 99, "actions": [{"type": "remember", "fact": "Their name is Tamsin."},
			{"type": "remember", "fact": ""}]}), "delay_sec": 0.05})
	await _say("I'm Tamsin.")
	var turn := await _wait_turn()
	assert_eq(turn.accepted.size(), 1)
	assert_eq(turn.rejected.size(), 1, "the empty fact is dropped")
	assert_false(_conversation.get_transcript_text().contains("Their name is"), "the fact is not shown")
	assert_eq(_marta.memory.facts.map(func(f: Dictionary) -> String: return f.fact), ["Their name is Tamsin."])
	assert_eq(_marta.memory.attitude, NpcMemory.MAX_ATTITUDE_DELTA, "clamped per turn")


func test_she_sees_the_player_s_race_and_learns_their_name_only_when_told() -> void:
	var saved_name := _player.character_name
	_player.character_name = "Tamsin"
	assert_true(_player.set_appearance(CharacterAppearance.preset("elf")), "the player is an elf")
	await _open_with(_marta)
	_reply("Morning, stranger.", "neutral", [], 0.05)
	await _say("Good morning.")
	await _wait_turn()
	var prompt: String = _fake.received[-1].system_prompt
	assert_string_contains(prompt, "The player, as you see them:\nThey are an elf. "
			+ "You do not know their name, unless they tell you.")
	assert_false(prompt.contains("Tamsin"), "she has not been told the name")
	_reply("Tamsin it is.", "happy", [], 0.05)
	await _say("I'm Tamsin.")
	await _wait_turn()
	_conversation.close()

	await _open_with(_marta)
	_reply("Back again, Tamsin?", "happy", [], 0.05)
	await _say("Hello again.")
	await _wait_turn()
	assert_string_contains(_fake.received[-1].system_prompt, "They are an elf. You have learnt their name: Tamsin.",
			"she remembers being told")
	_player.character_name = saved_name


func test_closing_while_she_thinks_keeps_what_she_heard_but_not_her_unseen_reply() -> void:
	await _open_with(_marta)
	_fake.replies.append({"text": JSON.stringify({"speech": "UNSEEN_REPLY", "mood": "happy", "attitude_delta": 3,
			"actions": [{"type": "remember", "fact": "Their name is Tamsin."}]}), "delay_sec": 0.3})
	await _say("I'm Tamsin. Bye!")
	_conversation.close()
	await wait_until(func() -> bool: return _fake.pending_count() == 0, 5.0, "the reply arrives anyway")
	await wait_process_frames(2)
	assert_eq(_marta.memory.facts.size(), 1, "she heard the name")
	assert_eq(_marta.memory.attitude, 3)
	var said := _marta.memory.recent.map(func(l: Dictionary) -> String: return l.text)
	assert_eq(said, ["I'm Tamsin. Bye!"], "the reply the player never saw is not remembered")


func test_the_memory_is_compacted_after_the_conversation_closes_not_during_it() -> void:
	var memory := _marta.memory
	memory.recent_threshold_chars = 200
	memory.add_fact("Their name is Tamsin.")
	var facts_before := memory.facts.duplicate(true)
	watch_signals(_conversation)
	await _open_with(_marta)
	for i in 3:
		_reply("A long answer, number %d, about the price of ale and the state of the roads to the south." % i,
				"neutral", [], 0.05)
		await _say("A long question, number %d, about the mine, the forest and everything else in between." % i)
		await _wait_turn()
	assert_gt(memory.recent_chars(), memory.recent_threshold_chars, "past the threshold")
	assert_true(memory.needs_compaction())
	assert_eq(_fake.received.filter(func(j: AiJob) -> bool: return j.tier == AiProvider.TIER_FAST), [],
			"no compaction while the conversation is open")
	assert_signal_not_emitted(_conversation, "memory_compaction_started")
	var lines_before := memory.recent.size()

	_fake.replies.append({"text": JSON.stringify({"summary": "COMPACTED_SUMMARY", "drop_facts": []}), "delay_sec": 0.1})
	watch_signals(memory)
	_conversation.close()
	assert_signal_emitted_with_parameters(_conversation, "memory_compaction_started", [_marta])
	await wait_for_signal(memory.compacted, 5.0, "the compaction")
	assert_signal_emitted_with_parameters(memory, "compacted", [true])
	assert_eq(_fake.received[-1].tier, AiProvider.TIER_FAST, "a fast-tier call")
	assert_eq(memory.summary, "COMPACTED_SUMMARY", "the summary is the fake model's")
	assert_lt(memory.recent.size(), lines_before, "the recent layer shrank")
	assert_lte(memory.recent_chars(), memory.recent_threshold_chars / 2)
	assert_eq(memory.facts, facts_before, "core facts are untouched")


func test_the_npc_can_end_the_conversation() -> void:
	_conversation.end_delay_sec = 0.5
	await _open_with(_marta)
	_reply("That's quite enough of that. Good day to you.", "annoyed", [{"type": "end_conversation"}], 0.05)
	await _say("Tell me your secrets.")
	var turn := await _wait_turn()
	assert_eq(turn.accepted, [{"type": "end_conversation"}])
	assert_true(_conversation.ended)
	assert_false(_conversation.get_node("%MessageInput").editable, "nothing more to say")
	assert_string_contains(_conversation.get_transcript_text(), "Marta Hollyhock has ended the conversation.")
	watch_signals(_conversation)
	await wait_for_signal(_conversation.closed, 5.0, "the conversation closes by itself")
	assert_false(_conversation.is_open())
	assert_false(_marta.is_talking(), "she goes back to her day")
	assert_true(_player.controls_enabled)
	_conversation.end_delay_sec = 3.0


func test_closing_while_the_npc_thinks_drops_the_reply() -> void:
	await _open_with(_marta)
	_reply("You'll never hear this.", "neutral", [], 0.3)
	await _say("Hello?")
	_conversation.close()
	assert_true(await wait_until(func() -> bool: return _fake.pending_count() == 0, TIMEOUT), "the request finished")
	await wait_process_frames(2)  # Its result is handed over deferred.
	assert_false(_conversation.is_open())
	await _open_with(_marta)
	assert_false(_conversation.get_transcript_text().contains("never hear"))
	assert_false(_conversation.busy)
