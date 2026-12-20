extends GutTest
## End-to-end: the law in the village (scenes/world/village.tscn), through the
## interact action, the Journal (J) and the Conversation UI with a
## FakeAiProvider, whose council decides what each test has it decide. Brannoc sees
## the player take the sword from his rack, and reports it once they have left.
## The GameClock is held, the NPCs stand where each test puts them, and saves go to
## a test-only folder.
##
## Run with a display (xvfb-run at 1920×1080, not --headless) to also save a
## screenshot of the summons to user://screenshots/journal_summons.png.

const SCENE := preload("res://scenes/world/village.tscn")
const TEST_ROOT := "user://test_saves/law_village"
const TIMEOUT := 30.0
const REASONS := "Come to the Kettle and answer for Brannoc's sword, if you please."

var _saves: Node
var _clock: Node
var _saved := {}
var _fake: FakeAiProvider
var _village: Village
var _player: Player
## What the council decides.
var _penalty := ""
## What the NPC answers, over a plain greeting.
var _reply := {}


func before_all() -> void:
	_saves = get_tree().root.get_node("SaveSystem")
	_clock = get_tree().root.get_node("GameClock")
	_saved = {"root": _saves.root_dir, "paused": _clock.paused, "hour": _clock.hour, "day": _clock.day}
	_saves.root_dir = TEST_ROOT
	_clock.paused = true
	_fake = FakeAiProvider.new()
	_fake.responder = func(job: AiJob) -> Dictionary:
		if job.schema == NpcHearsay.SCHEMA:
			return {"text": JSON.stringify({"telling": "Brannoc was robbed, they say."})}
		if job.schema.properties.has("penalty"):
			return {"text": JSON.stringify({"penalty": _penalty, "reasons": REASONS})}
		return {"text": JSON.stringify({"speech": "Hm.", "mood": "neutral", "actions": []}.merged(_reply, true))}
	add_child(_fake)
	await _start_village()


func after_all() -> void:
	_village.free()
	_fake.free()
	_saves.delete_slot()
	_saves.end_session()
	_saves.new_game()
	_saves.root_dir = _saved.root
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused


func before_each() -> void:
	_village.conversation.close()
	_village.quest_log_screen.close()
	_village.load_goods({})
	_village.events.load_dict({})
	_village.law.load_dict({})
	_village.quest_log.clear()
	_player.inventory.clear()
	_player.equipment.clear()
	_fake.received.clear()
	_reply = {}
	_clock.day = 1
	_clock.set_time(10.0)
	for npc: Npc in _village.npc_spawner.get_npcs():
		npc.memory.clear()
		_place(npc, -8.0, 120.0)  # Out of sight and earshot.


func _start_village() -> void:
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_village.conversation.provider = _fake
	_village.conversation.end_delay_sec = 0.1
	for npc: Npc in _village.npc_spawner.get_npcs():
		npc.set_physics_process(false)
	await UnwatchedWaits.navigation(self, _village, TIMEOUT)


func _npc(id: String) -> Npc:
	return _village.npc_spawner.get_npc(id)


func _place(body: Node3D, x: float, z: float) -> void:
	var terrain: Terrain = _village.get_node("Mossbrook/Terrain")
	body.global_position = Vector3(x, terrain.get_height(x, z) + 0.05, z)


func _press(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
		await wait_process_frames(2)


## The player takes Brannoc's sword before his eyes and walks off; he reports it,
## and the council decides [param penalty].
func _steal_and_be_judged(penalty: String) -> void:
	_penalty = penalty
	_place(_npc("brannoc"), 14.0, -6.0)
	var sword: OwnedGoods = _village.get_node("Mossbrook/Props/SmithyRack/IronSword")
	var at: Vector3 = sword.global_position + sword.get_parent().global_basis.z * 1.1
	_place(_player, at.x, at.z)
	_player.velocity = Vector3.ZERO
	_player.look_toward(sword.global_position - at)
	await wait_physics_frames(3)
	assert_eq(_player.current_interactable, sword)
	await _press(&"interact")
	assert_eq(_player.inventory.count_of("iron_sword"), 1)
	_clock.set_time(11.0)
	assert_eq(_village.law.cases, [] as Array[Dictionary], "the player still stands there")
	_place(_player, 0.0, 60.0)
	var decided := UnwatchedWaits.record_next(_village.law.decided)
	_clock.set_time(12.0)
	assert_not_null(await UnwatchedWaits.next_emit(self, decided, TIMEOUT, "the decision"))


func _open(id: String) -> void:
	_player.global_position = _npc(id).global_position + Vector3(0.0, 0.05, 1.5)
	_player.velocity = Vector3.ZERO
	await wait_physics_frames(2)
	assert_true(_village.conversation.open(_npc(id), _player))


func _say(text: String) -> NpcTurnResult:
	var done := UnwatchedWaits.record_next(_village.conversation.turn_finished)
	_village.conversation.send_message(text)
	var args: Variant = await UnwatchedWaits.next_emit(self, done, TIMEOUT, "the reply")
	return args[0] if args != null else NpcTurnResult.new()


func test_a_seen_theft_leads_to_a_summons_in_the_journal() -> void:
	await _steal_and_be_judged("summon")
	var request: AiJob = _fake.received.filter(func(job: AiJob) -> bool: return job.schema.properties.has("penalty"))[0]
	assert_string_contains(request.system_prompt, "You are the village council of Mossbrook")
	assert_string_contains(request.user_message, "- Brannoc Ironvein, blacksmith (to whom it happened), is certain.")
	assert_eq(_player.hud.last_toast(), {"eyebrow": "By order of the village council",
			"title": "A summons over the theft from Brannoc Ironvein", "body": "It is in your journal."})

	await _press(&"quest_log")
	var journal := _village.quest_log_screen
	assert_true(journal.is_open())
	assert_eq(journal.get_text(), "\n".join([
			"A summons over the theft from Brannoc Ironvein — The village council · Mossbrook — 0/1",
			"A summons over the theft from Brannoc Ironvein", "By order of the village council", REASONS,
			"[ ] Go to The Tipsy Kettle", "No reward: this is an order"]))
	if DisplayServer.get_name() != "headless":
		await wait_process_frames(30)
		DirAccess.make_dir_recursive_absolute("user://screenshots")
		get_viewport().get_texture().get_image().save_png("user://screenshots/journal_summons.png")
	journal.close()

	_player.global_position = _village.get_place_position("tavern")
	_village.check_visits()
	assert_eq(_village.quest_log.quests()[0].state, Quest.COMPLETED)
	assert_eq(_player.hud.last_toast().eyebrow, "Order fulfilled")
	assert_true(_village.law.cases[0].settled)


func test_restitution_goes_back_to_brannoc_and_not_from_the_hand() -> void:
	await _steal_and_be_judged("restitution")
	assert_true(_player.equip("iron_sword", "brannoc"))
	_player.inventory.add(Item.from_data(_village.get_node("/root/WorldData"), "oak_branch"), 8)
	await _open("brannoc")
	assert_eq(_player.inventory.count_of("oak_branch"), 8, "not while the player wears what he wants back")
	_village.conversation.close()
	assert_true(_player.unequip("weapon"))
	await _open("brannoc")
	assert_string_contains(_village.conversation.get_transcript_text(), "You hand Brannoc Ironvein Iron sword")
	assert_eq([_player.inventory.count_of("iron_sword"), _npc("brannoc").inventory.count_of("iron_sword")], [0, 1])
	assert_true(_village.law.cases[0].settled)
	assert_eq(WorldEvents.still_gone(_village.events.events[0]), {})


func test_under_a_trade_ban_marta_sells_nothing() -> void:
	await _steal_and_be_judged("trade_ban")
	assert_eq(_player.hud.last_toast(), {"eyebrow": "Decided by the village council",
			"title": "Nobody in Mossbrook may trade with you", "body": "For the theft from Brannoc Ironvein."})
	_reply = {"actions": [{"type": "give_item", "item_id": "bread"}]}
	await _open("marta")
	var turn := await _say("A loaf, please.")
	assert_string_contains(turn.rejected[0].reason, "forbidden all trade")
	assert_eq(_player.inventory.count_of("bread"), 0)
	assert_true(_village.conversation.is_open())


func test_the_banished_are_sent_away_but_elowen_hears_them_at_the_forest_edge() -> void:
	await _steal_and_be_judged("banish")
	await _open("marta")
	var closed := UnwatchedWaits.record_next(_village.conversation.closed)
	assert_true((await _say("Good day.")).sent_away)
	assert_not_null(await UnwatchedWaits.next_emit(self, closed, TIMEOUT, "the end of the talk"))
	_npc("elowen").global_position = _village.get_place_position("forest_edge")
	await _open("elowen")
	assert_false((await _say("Speak for me, please.")).sent_away)
	assert_string_contains(_fake.received[-1].system_prompt, "Here you may hear them out")


func test_what_was_decided_survives_save_and_load() -> void:
	_saves.delete_slot()
	_saves.new_game()
	await _steal_and_be_judged("summon")
	_saves.begin_session()
	assert_eq(_saves.save_game(), OK)
	var cases := _village.law.to_dict()
	_village.free()
	_saves.new_game()
	assert_eq(_saves.load_game(), OK)
	await _start_village()
	assert_eq(_village.law.to_dict(), cases)
	assert_eq(_village.quest_log.quests()[0].ordered_by, "the village council")
	_village.quest_log.visit("tavern")
	assert_true(_village.law.cases[0].settled)
