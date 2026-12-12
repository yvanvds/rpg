extends LlmTest
## End-to-end against the real `claude` CLI: an NPC remembers the player
## across a quit and a restart. Through the main menu (New game), the player
## tells Marta their name and something memorable, quits (the window's
## close request saves), starts afresh (a new menu, nothing in memory),
## picks Continue and asks Marta whether she remembers. She must name them.
## The transcripts and the saved npc_memory/marta.json are printed. Saves go
## to a test-only folder, never the player's user://saves. Skipped in CI and
## when `claude` is missing (see tests/llm_test.gd). Uses the owner's quota:
## three smart-tier requests.

const SCENE := preload("res://scenes/world/village.tscn")
const MENU_SCENE := preload("res://scenes/ui/main_menu.tscn")
const AiAutoload := preload("res://scripts/ai/ai.gd")
const TEST_ROOT := "user://test_saves/memory_live"
const PLAYER_NAME := "Corwin Ashdale"
const REPLY_TIMEOUT := 90.0
const WALK_TIMEOUT := 40.0

var _saves: Node
var _clock: Node
var _saved := {}
var _provider: AiProvider
var _village: Village
var _menu: MainMenu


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
	_provider = AiAutoload.create_provider(AiAutoload.PROVIDER_CLAUDE_CLI)
	add_child(_provider)


func after_all() -> void:
	_free_game()
	_saves.end_session()
	_saves.new_game()
	_saves.quit_callback = Callable()
	_saves.root_dir = _saved.root
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused
	_provider.free()


func _start_village() -> void:
	_village = SCENE.instantiate()
	_village.get_node("%Player").capture_mouse = false
	add_child(_village)
	_village.conversation.provider = _provider


func _free_game() -> void:
	if is_instance_valid(_village):
		_village.conversation.close()
		_village.free()
	if is_instance_valid(_menu):
		_menu.free()


func _open_menu() -> void:
	_menu = MENU_SCENE.instantiate()
	_menu.game_starter = _start_village
	add_child(_menu)


func _marta() -> Npc:
	return _village.get_node("Npcs").get_npc("marta")


func _talk_to_marta() -> void:
	if not _village.is_navigation_ready():
		await wait_for_signal(_village.navigation_ready, 30.0, "navigation mesh baked")
	var marta := _marta()
	await wait_until(func() -> bool: return marta.state == Npc.State.AT_PLACE, WALK_TIMEOUT, "Marta at her place")
	var player := _village.player
	player.global_position = marta.global_position + Vector3(0.0, 0.5, 1.5)
	player.velocity = Vector3.ZERO
	player.look_toward(Vector3(0.0, 0.0, -1.0))
	await wait_physics_frames(3)
	assert_true(_village.conversation.open(marta, player), "talking to Marta")


func _say(text: String) -> NpcTurnResult:
	var conversation := _village.conversation
	watch_signals(conversation)
	conversation.send_message(text)
	await wait_for_signal(conversation.turn_finished, REPLY_TIMEOUT, "Marta's reply")
	if get_signal_parameters(conversation, "turn_finished") == null:
		fail_test("no reply")
		return NpcTurnResult.new()
	var turn: NpcTurnResult = get_signal_parameters(conversation, "turn_finished")[0]
	gut.p("  accepted: %s, attitude %+d" % [JSON.stringify(turn.accepted), turn.attitude_delta])
	if not turn.rejected.is_empty():
		gut.p("  rejected: %s" % JSON.stringify(turn.rejected))
	return turn


func _print_transcript(title: String) -> void:
	gut.p("---- %s ----\n%s\n----" % [title, _village.conversation.get_transcript_text()])


func test_marta_remembers_the_player_after_a_quit_and_continue() -> void:
	# First session.
	_open_menu()
	_menu.new_game()
	await _talk_to_marta()
	var turn := await _say("Good morning! My name is %s. Yesterday I pulled a drowning goat out of the river "
			% PLAYER_NAME + "with my bare hands, and it bit me for my trouble.")
	assert_false(turn.fallback, turn.error)
	turn = await _say("I'm off on the road for a while, but I'll be back. Don't forget me, Marta!")
	assert_false(turn.fallback, turn.error)
	_print_transcript("first session, before quitting")
	_village.conversation.close()
	if _marta().memory.compacting:
		await wait_for_signal(_marta().memory.compacted, REPLY_TIMEOUT, "compaction")

	# Quit: closing the window saves.
	var quits := [0]
	_saves.quit_callback = func() -> void: quits[0] += 1
	_saves.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	assert_eq(quits[0], 1)
	assert_true(_saves.has_save())
	var memory_file: String = _saves.slot_path().path_join("npc_memory/marta.json")
	gut.p("---- npc_memory/marta.json after quitting ----\n%s----" % FileAccess.get_file_as_string(memory_file))

	# Restart and Continue.
	await wait_until(func() -> bool: return _village.is_navigation_ready(), 30.0)
	_free_game()
	_saves.end_session()
	_saves.new_game()
	_clock.day = 1
	_clock.set_time(8.0)
	_open_menu()
	assert_false(_menu.continue_button.disabled, "Continue is offered")
	assert_true(_menu.continue_game(), "the save loads")
	assert_false(_marta().memory.is_empty(), "Marta's memory came back from the save")
	await _talk_to_marta()
	turn = await _say("Hello again, Marta! Do you remember me? What's my name, and what did I do at the river?")
	_print_transcript("second session, after Continue")
	assert_false(turn.fallback, turn.error)
	assert_string_contains(turn.speech.to_lower(), "corwin", "she remembers the name")
	_village.conversation.close()
	await wait_until(func() -> bool: return not _marta().memory.compacting, REPLY_TIMEOUT)
	_saves.save_game()
	gut.p("---- npc_memory/marta.json at the end ----\n%s----" % FileAccess.get_file_as_string(memory_file))
	_saves.delete_slot()
