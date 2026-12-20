extends GutTest
## End-to-end: suspicion in the village (scenes/world/village.tscn), through
## the interact action and the Conversation UI with a FakeAiProvider. The player
## takes the sword from Brannoc's rack, unseen but for Elowen, who sees from afar
## what the thief looks like. She compares that with the player she talks to; a
## plausible word calms her. Brannoc, who finds his rack empty and then his sword
## in the player's hand, gives them nothing, has it out with them, and reports
## them once they have left. The GameClock is held.

const SCENE := preload("res://scenes/world/village.tscn")
const TIMEOUT := 30.0

var _clock: Node
var _saved := {}
var _fake: FakeAiProvider
var _village: Village
var _player: Player


func before_all() -> void:
	_clock = get_tree().root.get_node("GameClock")
	_saved = {"paused": _clock.paused, "hour": _clock.hour, "day": _clock.day}
	_clock.paused = true
	_clock.day = 1
	_clock.set_time(10.0)
	_fake = FakeAiProvider.new()
	_fake.responder = func(_job: AiJob) -> Dictionary:
		return {"text": JSON.stringify({"telling": "Brannoc was robbed, they say."})}
	add_child(_fake)
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_village.conversation.provider = _fake
	for npc: Npc in _village.npc_spawner.get_npcs():
		npc.set_physics_process(false)
		_place(npc, -8.0, 120.0)  # Out of sight and earshot.
	await UnwatchedWaits.navigation(self, _village, TIMEOUT)


func after_all() -> void:
	_village.free()
	_fake.free()
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused


func _npc(id: String) -> Npc:
	return _village.npc_spawner.get_npc(id)


func _place(body: Node3D, x: float, z: float) -> void:
	var terrain: Terrain = _village.get_node("Mossbrook/Terrain")
	body.global_position = Vector3(x, terrain.get_height(x, z) + 0.05, z)


func _take(goods: OwnedGoods) -> void:
	var rack: Node3D = goods.get_parent()
	var at := goods.global_position + rack.global_basis.z * 1.1
	_place(_player, at.x, at.z)
	_player.velocity = Vector3.ZERO
	_player.look_toward(goods.global_position - at)
	await wait_physics_frames(3)
	assert_eq(_player.current_interactable, goods)
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = &"interact"
		event.pressed = pressed
		Input.parse_input_event(event)
		await wait_process_frames(2)


func _open(id: String) -> void:
	var npc := _npc(id)
	_player.global_position = npc.global_position + Vector3(0.0, 0.05, 1.5)
	_player.velocity = Vector3.ZERO
	await wait_physics_frames(2)
	assert_true(_village.conversation.open(npc, _player))


## Says [param text]; the NPC's reply has [param reply]'s keys.
func _say(text: String, reply: Dictionary) -> NpcTurnResult:
	_fake.replies.append({"text": JSON.stringify({"speech": "Hm.", "mood": "neutral", "actions": []}.merged(
			reply, true))})
	var done := UnwatchedWaits.record_next(_village.conversation.turn_finished)
	_village.conversation.send_message(text)
	var args: Variant = await UnwatchedWaits.next_emit(self, done, TIMEOUT, "the reply")
	return args[0] if args != null else NpcTurnResult.new()


func _prompt() -> String:
	return _fake.received[-1].system_prompt


func _reports() -> Array:
	return _village.events.events.filter(func(e: Dictionary) -> bool: return e.kind == WorldEvents.REPORT)


func test_suspicion_from_the_evidence_to_the_report() -> void:
	var events := _village.events
	_place(_npc("elowen"), -8.0, -10.0)  # Across the square, 26 m off.
	await _take(_village.get_node("Mossbrook/Props/SmithyRack/IronSword"))
	_village.witnesses.look_round()  # She sees them still standing there.
	var theft := events.events[0]
	assert_eq(theft.known.keys(), ["elowen"])

	# Elowen saw someone who looked like this.
	await _open("elowen")
	await _say("Good day.", {})
	assert_string_contains(_prompt(), "The player looks like that. You half suspect the player, but are not sure. "
			+ "[event_1]")
	var sure := NpcSuspicion.of(theft, "elowen", events)
	assert_eq(sure, 40)
	var turn := await _say("I was at the tavern all morning. Ask Marta.",
			{"suspicion_delta": {"event": "event_1", "delta": -15}})
	assert_eq(turn.suspicion_delta.delta, -15)
	assert_eq(NpcSuspicion.of(theft, "elowen", events), sure - 15)
	_village.conversation.close()

	# Brannoc finds the empty rack, and then sees his sword.
	_place(_player, 0.0, 60.0)
	_place(_npc("brannoc"), 16.5, -4.0)
	_village.witnesses.look_round()
	assert_eq(NpcSuspicion.of(theft, "brannoc", events), 0)
	assert_true(_player.equip("iron_sword", "brannoc"))
	await _open("brannoc")
	var before := _player.inventory.count_of("horseshoe")
	turn = await _say("Could you spare a horseshoe?", {"actions": [{"type": "give_item", "item_id": "horseshoe"}]})
	assert_string_contains(_prompt(), "Before anything else, bring up the theft from you")
	assert_string_contains(_prompt(), "You are all but sure it was the player.")
	assert_eq(turn.accepted, [] as Array[Dictionary])
	assert_string_contains(turn.rejected[0].reason, "does not trade with them")
	assert_eq(_player.inventory.count_of("horseshoe"), before)
	await _say("Please?", {})
	assert_false(_prompt().contains("Before anything else"), "he has had it out")
	_village.conversation.close()

	_clock.set_time(11.0)
	assert_eq(_reports(), [], "the player still stands there")
	_place(_player, 0.0, 60.0)
	_clock.set_time(12.0)
	assert_eq(_reports().map(func(r: Dictionary) -> Array: return [r.actor, r.target, r.place, r.about]),
			[["brannoc", "player", "mossbrook", "event_1"]], "Elowen is not sure enough")
	_clock.set_time(13.0)
	assert_eq(_reports().size(), 1, "once")
