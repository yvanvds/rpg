extends GutTest
## End-to-end: news in the village (scenes/world/village.tscn), with a
## FakeAiProvider. Elowen sees Brannoc being killed; as the GameClock runs,
## Marta, her friend, hears of it, and her telling is made in the background.
## The game is saved and loaded, and when the player then talks to Marta, her
## prompt has the news and no second telling is made. While a conversation is
## open, no telling is.
##
## Saves go to a test-only folder, never the player's user://saves.

const SCENE := preload("res://scenes/world/village.tscn")
const TEST_ROOT := "user://test_saves/world_events_village"
const TIMEOUT := 30.0
const TELLING := "Brannoc, struck down at his own forge."

var _saves: Node
var _clock: Node
var _saved := {}
var _fake: FakeAiProvider
var _village: Village


func before_all() -> void:
	_saves = get_tree().root.get_node("SaveSystem")
	_clock = get_tree().root.get_node("GameClock")
	_saved = {"root": _saves.root_dir, "paused": _clock.paused, "hour": _clock.hour, "day": _clock.day}
	_saves.root_dir = TEST_ROOT
	_fake = FakeAiProvider.new()
	_fake.responder = func(job: AiJob) -> Dictionary:
		if job.schema == NpcHearsay.SCHEMA:
			return {"text": JSON.stringify({"telling": TELLING})}
		return {"text": JSON.stringify({"speech": "Oh, love.", "mood": "sad", "actions": []})}
	add_child(_fake)


func after_all() -> void:
	_village.free()
	_saves.delete_slot()
	_saves.end_session()
	_saves.new_game()
	_saves.root_dir = _saved.root
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused
	_fake.free()


func _start_village() -> void:
	_village = SCENE.instantiate()
	_village.get_node("%Player").capture_mouse = false
	add_child(_village)
	_village.conversation.provider = _fake
	await UnwatchedWaits.navigation(self, _village, TIMEOUT)


func _pass_hours(hours: float) -> void:
	_clock.advance(hours / _clock.hours_per_second())


## Puts the player in front of the NPC [param npc_id] and talks to it: from
## further off the NPC would end the talk.
func _open_conversation(npc_id: String) -> void:
	var npc: Npc = _village.npc_spawner.get_npc(npc_id)
	_village.player.global_position = npc.global_position + Vector3(0.0, 0.5, 1.5)
	_village.player.velocity = Vector3.ZERO
	await wait_physics_frames(2)
	assert_true(_village.conversation.open(npc, _village.player))


func _memory(npc_id: String) -> NpcMemory:
	return _village.npc_spawner.get_npc(npc_id).memory


func _tellings_made() -> int:
	return _fake.received.filter(func(job: AiJob) -> bool: return job.schema == NpcHearsay.SCHEMA).size()


func test_news_spreads_with_the_clock_is_told_in_advance_and_survives_a_save() -> void:
	_saves.delete_slot()
	_saves.new_game()
	_clock.paused = true
	_clock.day = 1
	_clock.set_time(8.0)
	await _start_village()
	var id: String = _village.events.record("killing", WorldEvents.PLAYER, "brannoc", "smithy", {"elowen": false}).id
	_pass_hours(4.0)
	assert_true(await wait_until(func() -> bool: return not _memory("marta").tellings.is_empty(), TIMEOUT),
			"Marta hears of it, and has it in her own words")
	assert_eq(_memory("marta").tellings_by_id(), {"event:" + id: TELLING})
	assert_eq(_memory("fizzwick").tellings, [], "the rest of the village has not heard yet")

	# Fizzwick hears while the player talks to Elowen: his telling waits.
	await _open_conversation("elowen")
	_pass_hours(8.0)
	assert_true(_village.events.get_event(id).known.has("fizzwick"))
	await wait_process_frames(10)
	assert_true(_village.conversation.is_open())
	assert_eq(_tellings_made(), 1, "none is made while a conversation is open")
	_village.conversation.close()
	assert_true(await wait_until(func() -> bool: return not _memory("fizzwick").tellings.is_empty(), TIMEOUT))

	_saves.begin_session()
	assert_eq(_saves.save_game(), OK)
	var expected: Array = _village.events.to_dict().events
	_village.free()
	_saves.new_game()
	assert_eq(_saves.load_game(), OK)
	await _start_village()
	assert_eq(_village.events.to_dict().events, expected, "the log and who knows what are back")

	_fake.received.clear()
	await _open_conversation("marta")
	var reply := UnwatchedWaits.record_next(_village.conversation.turn_finished)
	_village.conversation.send_message("Good evening.")
	assert_not_null(await UnwatchedWaits.next_emit(self, reply, TIMEOUT, "the reply"))
	assert_eq(_tellings_made(), 0, "she has her telling already: the player does not wait for one")
	assert_string_contains(_fake.received[0].system_prompt,
			"- day 1, told by Elowen Thistlewood: %s Brannoc Ironvein is dead. You do not know who did it. [event_1]" % TELLING)
	_village.conversation.close()
