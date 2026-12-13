extends GutTest
## End-to-end: saving and loading the game in the village
## (scenes/world/village.tscn), through the SaveSystem autoload and the main
## menu (scenes/ui/main_menu.tscn), with a FakeAiProvider. Saves go to a
## test-only folder, never the player's user://saves.
##
## - A save and a load round-trip the clock, the player, the NPCs' positions
##   and goals and every NPC's memory layers exactly, in the documented
##   layout.
## - New game (through the character creator), a talk in which Marta
##   remembers the player's name, quitting (the window's close request
##   saves), then Continue from a fresh menu: she still knows the name, and
##   her next prompt carries it. F5 saves.
## - Outside a game session, F5 does not save.

const SCENE := preload("res://scenes/world/village.tscn")
const MENU_SCENE := preload("res://scenes/ui/main_menu.tscn")
const CREATOR_SCENE := preload("res://scenes/ui/character_creator.tscn")
const TEST_ROOT := "user://test_saves/save_game"
const TIMEOUT := 30.0

var _saves: Node
var _clock: Node
var _saved := {}
var _village: Village
var _menu: MainMenu
var _creator: CharacterCreator
var _fake: FakeAiProvider


func before_all() -> void:
	_saves = get_tree().root.get_node("SaveSystem")
	_clock = get_tree().root.get_node("GameClock")
	_saved = {"root": _saves.root_dir, "paused": _clock.paused, "hour": _clock.hour, "day": _clock.day}
	_saves.root_dir = TEST_ROOT
	_fake = FakeAiProvider.new()
	add_child(_fake)


func after_all() -> void:
	_free_game()
	_saves.delete_slot()
	_saves.end_session()
	_saves.new_game()
	_saves.quit_callback = Callable()
	_saves.root_dir = _saved.root
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused
	_fake.free()


func before_each() -> void:
	_saves.delete_slot()
	_saves.end_session()
	_saves.new_game()
	_clock.paused = true
	_clock.day = 1
	_clock.set_time(8.0)
	_fake.replies.clear()


func after_each() -> void:
	_free_game()


## Builds the village in the test's tree (what the menu's and the creator's
## game starter does), in place of the menu or the creator.
func _start_village() -> void:
	if is_instance_valid(_menu):
		_menu.queue_free()
	if is_instance_valid(_creator):
		_creator.queue_free()
	_village = SCENE.instantiate()
	_village.get_node("%Player").capture_mouse = false
	add_child(_village)
	_village.conversation.provider = _fake


func _wait_navigation() -> void:
	if not _village.is_navigation_ready():
		await wait_for_signal(_village.navigation_ready, TIMEOUT, "navigation mesh baked")


func _free_game() -> void:
	if is_instance_valid(_village):
		_village.conversation.close()
		_village.free()
	if is_instance_valid(_menu):
		_menu.free()
	if is_instance_valid(_creator):
		_creator.free()


func _open_menu() -> void:
	_menu = MENU_SCENE.instantiate()
	_menu.game_starter = _start_village
	_menu.creator_opener = func() -> void:
		_creator = CREATOR_SCENE.instantiate()
		_creator.game_starter = _start_village
		add_child(_creator)
	add_child(_menu)


func _read_json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(_saves.slot_path().path_join(path)))


## Talks to [param npc]: puts the player in front, opens the conversation,
## says [param text] and waits for the fake's reply.
func _talk(npc: Npc, text: String) -> NpcTurnResult:
	var player := _village.player
	player.global_position = npc.global_position + Vector3(0.0, 0.5, 1.5)
	player.velocity = Vector3.ZERO
	await wait_physics_frames(2)
	if not _village.conversation.is_open():
		assert_true(_village.conversation.open(npc, player), "the conversation opens")
	watch_signals(_village.conversation)
	_village.conversation.send_message(text)
	await wait_for_signal(_village.conversation.turn_finished, TIMEOUT, "the reply")
	return get_signal_parameters(_village.conversation, "turn_finished")[0]


func _fill_memory(npc: Npc, i: int) -> void:
	var memory := npc.memory
	memory.add_line("player", "Hello %s, I'm Tamsin." % npc.display_name())
	memory.add_line("npc", "Well met, Tamsin. Line %d." % i)
	memory.add_line("npc", "Bo told me you owe him a coin.", "bo")
	memory.add_fact("Their name is Tamsin.")
	memory.add_fact("Owes Bo a coin.", "bo")
	memory.summary = "I, %s, have met Tamsin %d times." % [npc.display_name(), i + 2]
	memory.change_attitude(i * 3 - 4, "curious")


func test_save_and_load_round_trip_the_clock_npcs_and_every_memory_exactly() -> void:
	_start_village()
	await _wait_navigation()
	_clock.paused = false
	await wait_seconds(1.0)  # Let the NPCs walk a little.
	_clock.paused = true
	_clock.day = 4
	_clock.set_time(15.123456789)
	var spawner: NpcSpawner = _village.get_node("Npcs")
	var npcs := spawner.get_npcs()
	assert_eq(npcs.size(), 4)
	for i in npcs.size():
		_fill_memory(npcs[i], i)
	assert_eq(spawner.get_npc("marta").set_goal({"type": "walk_to", "place": "well"}), "")
	var marta_index := npcs.find(spawner.get_npc("marta"))

	_saves.begin_session()
	var expected: Dictionary = _saves.collect()
	assert_eq(_saves.save_game(), OK)

	# The documented layout, readable.
	assert_true(_saves.has_save())
	var world: Dictionary = _read_json("world.json")
	assert_has(world, "clock")
	assert_has(world, "player")
	assert_has(world, "npcs")
	assert_eq(world.npcs.marta.goal, {"type": "walk_to", "place": "well"})
	assert_eq(world.clock.hour, 15.123456789)
	for npc in npcs:
		var file: Dictionary = _read_json("npc_memory/%s.json" % npc.npc_id)
		assert_eq(file.npc_id, npc.npc_id)
		assert_eq(file.facts[1], {"fact": "Owes Bo a coin.", "day": 4.0, "time": "15:07", "source": "bo"})
		assert_string_contains(FileAccess.get_file_as_string(
				_saves.slot_path().path_join("npc_memory/%s.json" % npc.npc_id)), "\n\t\"summary\": ")
	var meta: Dictionary = _read_json("meta.json")
	assert_eq(meta.save_version, 1.0)

	# A fresh start: nothing in memory, the clock back at the start.
	_village.free()
	_saves.new_game()
	_clock.day = 1
	_clock.set_time(8.0)

	assert_eq(_saves.load_game(), OK)
	_start_village()
	var actual: Dictionary = _saves.collect()
	assert_eq(actual.world, expected.world, "clock, player and NPCs round-trip exactly")
	assert_eq(actual.directories, expected.directories, "every NPC's memory round-trips exactly")
	assert_eq(_clock.day, 4)
	assert_eq(_clock.hour, 15.123456789)
	var marta: Npc = _village.get_node("Npcs").get_npc("marta")
	assert_eq(marta.goal, {"type": "walk_to", "place": "well"})
	assert_eq(marta.memory.summary, "I, Marta Hollyhock, have met Tamsin %d times." % (marta_index + 2))
	assert_eq(marta.memory.facts[1].source, "bo", "a fact's source is kept")
	await _wait_navigation()  # Freeing a village mid-bake would break the next one's.


func test_continue_after_quitting_brings_back_what_marta_remembers() -> void:
	_open_menu()
	assert_true(_menu.continue_button.disabled, "no save yet: no Continue")
	assert_eq(_menu.save_info.text, MainMenu.NO_SAVE)
	_menu.new_game_button.pressed.emit()
	assert_not_null(_creator, "New game opens the character creator")
	assert_false(_saves.session_active, "which starts nothing yet")
	_creator.name_edit.text = "Tamsin"
	assert_true(_creator.confirm(), "Confirm starts the game")
	assert_true(_saves.session_active, "in a session")
	assert_not_null(_village, "the village was started")
	await _wait_navigation()
	var marta: Npc = _village.get_node("Npcs").get_npc("marta")
	assert_true(marta.memory.is_empty(), "a new game starts with no memories")

	_fake.replies.append({"text": JSON.stringify({"speech": "Tamsin! A name to remember.", "mood": "happy",
			"attitude_delta": 6, "actions": [{"type": "remember", "fact": "Their name is Tamsin; she tamed a goose."}]}),
			"delay_sec": 0.05})
	var turn := await _talk(marta, "Hello! I'm Tamsin, and I once tamed a goose.")
	assert_eq(turn.accepted.size(), 1, "she remembers the name")
	_village.conversation.close()

	# Closing the window saves, then quits.
	var quits := [0]
	_saves.quit_callback = func() -> void: quits[0] += 1
	_saves.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	assert_eq(quits[0], 1, "it quit")
	assert_true(_saves.has_save(), "and saved first")
	var on_disk: Dictionary = _read_json("npc_memory/marta.json")
	assert_eq(on_disk.facts[0].fact, "Their name is Tamsin; she tamed a goose.")
	assert_eq(on_disk.attitude, 6.0)

	# Restart: a fresh menu, nothing in memory.
	_free_game()
	_saves.end_session()
	_saves.new_game()
	_clock.day = 1
	_clock.set_time(8.0)
	_open_menu()
	assert_false(_menu.continue_button.disabled, "Continue is offered")
	assert_string_contains(_menu.save_info.text, "Saved ")
	_menu.continue_button.pressed.emit()
	assert_true(_saves.session_active)
	await _wait_navigation()
	marta = _village.get_node("Npcs").get_npc("marta")
	assert_eq(marta.memory.facts.map(func(f: Dictionary) -> String: return f.fact),
			["Their name is Tamsin; she tamed a goose."], "she still knows")
	assert_eq(marta.memory.attitude, 6)

	_fake.replies.append({"text": JSON.stringify({"speech": "Tamsin, the goose tamer!", "mood": "happy",
			"actions": []}), "delay_sec": 0.05})
	await _talk(marta, "Do you remember me?")
	var prompt := _fake.received[-1].system_prompt
	assert_string_contains(prompt, "- Their name is Tamsin; she tamed a goose.")
	assert_string_contains(prompt, "Player: Hello! I'm Tamsin, and I once tamed a goose.")
	assert_string_contains(prompt, "How you feel about them: neutral (6,")
	_village.conversation.close()

	# F5 saves the new lines.
	var event := InputEventAction.new()
	event.action = &"save_game"
	event.pressed = true
	Input.parse_input_event(event)
	await wait_process_frames(2)
	event = event.duplicate()
	event.pressed = false
	Input.parse_input_event(event)
	await wait_process_frames(1)
	assert_eq(_village.player.hud.last_toast().eyebrow, "Game saved")
	on_disk = _read_json("npc_memory/marta.json")
	assert_eq(on_disk.recent[-1].text, "Tamsin, the goose tamer!")


func test_outside_a_session_f5_does_not_save() -> void:
	_start_village()
	await _wait_navigation()
	assert_false(_village.save_game())
	assert_eq(_village.player.hud.last_toast().eyebrow, "Saving is off")
	assert_false(_saves.has_save())
