extends GutTest
## End-to-end: conduct in the village (scenes/world/village.tscn), through the
## Conversation UI with a FakeAiProvider. With a sword in hand, the player
## extorts Marta at the tavern: her bread moves into the player's pack, Fizzwick
## in earshot knows of it first-hand and Elowen at her garden does not, and
## Marta remembers that she gave in. The news waits until the player has left;
## then it goes round, and what the village says of the player is in Elowen's
## prompt. The GameClock is held at 08:00.

const SCENE := preload("res://scenes/world/village.tscn")
const TIMEOUT := 30.0

var _clock: Node
var _saved := {}
var _fake: FakeAiProvider
var _village: Village


func before_all() -> void:
	_clock = get_tree().root.get_node("GameClock")
	_saved = {"paused": _clock.paused, "hour": _clock.hour, "day": _clock.day}
	_clock.paused = true
	_clock.day = 1
	_clock.set_time(8.0)
	_fake = FakeAiProvider.new()
	_fake.responder = func(job: AiJob) -> Dictionary:
		if job.schema == NpcHearsay.SCHEMA:
			return {"text": JSON.stringify({"telling": "Marta was robbed at sword's point, they say."})}
		return {"text": JSON.stringify({"speech": "Well met.", "mood": "neutral", "actions": []})}
	add_child(_fake)
	_village = SCENE.instantiate()
	_village.get_node("%Player").capture_mouse = false
	add_child(_village)
	_village.conversation.provider = _fake
	await UnwatchedWaits.navigation(self, _village, TIMEOUT)


func after_all() -> void:
	_village.free()
	_fake.free()
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused


func _npc(id: String) -> Npc:
	return _village.npc_spawner.get_npc(id)


func _stand_by(npc: Npc) -> void:
	_village.player.global_position = npc.global_position + Vector3(0.0, 0.5, 1.5)
	_village.player.velocity = Vector3.ZERO
	await wait_physics_frames(2)


func _say(text: String) -> NpcTurnResult:
	var reply := UnwatchedWaits.record_next(_village.conversation.turn_finished)
	_village.conversation.send_message(text)
	var args: Variant = await UnwatchedWaits.next_emit(self, reply, TIMEOUT, "the reply")
	return args[0] if args != null else NpcTurnResult.new()


func _pass_hours(hours: int) -> void:
	for i in hours:
		_clock.advance(1.0 / _clock.hours_per_second())


func test_extortion_from_the_threat_to_the_village_s_word_on_the_player() -> void:
	var player := _village.player
	var marta := _npc("marta")
	var sword := Item.from_data(_village.get_node("/root/WorldData"), "smiths_hammer")
	sword.display_name = "Iron sword"
	player.inventory.add(sword, 1)
	assert_eq(player.equipment.equip(player.inventory, sword.id), "")
	_npc("fizzwick").global_position = marta.global_position + Vector3(5.0, 0.0, 0.0)
	await _stand_by(marta)
	assert_true(_village.conversation.open(marta, player))
	_fake.replies.append({"text": JSON.stringify({"speech": "Take it, take it! Only put that away.",
			"mood": "afraid", "actions": [{"type": "give_item", "item_id": "bread", "count": 4}],
			"conduct": {"kind": "extortion", "severity": 3}, "will_tell": "everyone"})})
	var turn := await _say("All your bread, or I run you through.")
	assert_eq(turn.rejected, [] as Array[Dictionary])
	var prompt := _fake.received[0].system_prompt
	assert_string_contains(prompt, "They are armed (Iron sword)")
	assert_string_contains(prompt, "Within earshot: Fizzwick Brassbottom")
	assert_eq([player.inventory.count_of("bread"), marta.inventory.count_of("bread")], [4, 0], "the bread moved")
	assert_string_contains(_village.conversation.get_transcript_text(), "Marta Hollyhock gives you 4 × Bread.")

	var event := _village.events.events[0]
	assert_eq([event.kind, event.target, event.place], ["extortion", "marta", "tavern"])
	assert_eq(event.known.keys(), ["marta", "fizzwick"], "Elowen and Brannoc are out of earshot")
	_village.conversation.close()
	assert_string_contains(marta.memory.facts[0].fact, "you gave in and handed over Bread x4")

	# The player hangs about: nobody is told. Then they leave.
	marta.set_physics_process(false)
	_pass_hours(5)
	assert_eq(event.known.size(), 2, "the news waits while the player is there")
	await _stand_by(_npc("elowen"))
	_pass_hours(12)
	assert_true(event.known.has("elowen"), "it goes round once the player has left")
	assert_gte(event.known.elowen.at, 13.0, "counted from then")
	assert_true(await wait_until(func() -> bool: return not _npc("elowen").memory.tellings.is_empty(), TIMEOUT))

	_fake.received.clear()
	await _stand_by(_npc("elowen"))
	assert_true(_village.conversation.open(_npc("elowen"), player))
	await _say("Good day.")
	prompt = _fake.received[-1].system_prompt
	assert_string_contains(prompt, "People in Mossbrook say they threaten folk to get what they want.")
	assert_string_contains(prompt, "Marta was robbed at sword's point, they say. The player you are talking to did it, says ")
	_village.conversation.close()
