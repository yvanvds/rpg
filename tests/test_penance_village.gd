extends GutTest
## End-to-end: the ways back in the village (scenes/world/village.tscn), through the
## Conversation UI (the quest card and the Give window), with a FakeAiProvider. The
## player robbed Brannoc before his eyes, and the council has decided. The GameClock
## is held, the NPCs stand where each test puts them, and saves go to a test-only
## folder.
##
## Run with a display (xvfb-run at 1920×1080, not --headless) to also save
## screenshots of the penance card and the Give window to user://screenshots/.

const SCENE := preload("res://scenes/world/village.tscn")
const TEST_ROOT := "user://test_saves/penance_village"
const TIMEOUT := 30.0
const PENANCE := {"type": "offer_quest", "title": "Glowcaps for the widow", "description": "Fetch her some supper.",
		"objectives": [{"type": "fetch", "item_id": "glowcap", "count": 2}]}

var _saves: Node
var _clock: Node
var _world: Node
var _saved := {}
var _fake: FakeAiProvider
var _village: Village
var _player: Player
## What the NPC answers, over a plain greeting.
var _reply := {}


func before_all() -> void:
	_saves = get_tree().root.get_node("SaveSystem")
	_clock = get_tree().root.get_node("GameClock")
	_world = get_tree().root.get_node("WorldData")
	_saved = {"root": _saves.root_dir, "paused": _clock.paused, "hour": _clock.hour, "day": _clock.day}
	_saves.root_dir = TEST_ROOT
	_clock.paused = true
	_fake = FakeAiProvider.new()
	_fake.responder = func(job: AiJob) -> Dictionary:
		if job.schema == NpcHearsay.SCHEMA:
			return {"text": JSON.stringify({"telling": "Brannoc was robbed, they say."})}
		if job.schema.properties.has("penalty"):
			return {"error": "the council is not asked here"}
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
	_village.events.load_dict({})
	_village.law.load_dict({})
	_village.quest_log.clear()
	_player.inventory.clear()
	_player.equipment.clear()
	_fake.received.clear()
	_reply = {}
	_clock.day = 1
	_clock.set_time(10.0)
	var away := -8.0
	for npc: Npc in _village.npc_spawner.get_npcs():
		npc.memory.clear()
		_place(npc, away, 120.0)  # Out of sight and earshot, also of each other.
		away += 15.0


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


## The player took Brannoc's horseshoe, and for that [param penalty] is in force.
func _judged(penalty: String) -> Dictionary:
	var event := _village.events.record("theft", WorldEvents.PLAYER, "brannoc", "smithy", {"brannoc": true})
	_village.law.cases.append({"id": "case_1", "village": "mossbrook", "about": event.id, "reports": [], "opened": 10.0})
	_village.law.apply(_village.law.cases[0], penalty, "Enough is enough.")
	return _village.law.cases[0]


func _open(id: String) -> void:
	_village.conversation.close()
	_player.global_position = _npc(id).global_position + Vector3(0.0, 0.05, 1.5)
	_player.velocity = Vector3.ZERO
	await wait_physics_frames(2)
	assert_true(_village.conversation.open(_npc(id), _player))


func _say(text: String, reply := {}) -> NpcTurnResult:
	_reply = reply
	var done := UnwatchedWaits.record_next(_village.conversation.turn_finished)
	_village.conversation.send_message(text)
	var args: Variant = await UnwatchedWaits.next_emit(self, done, TIMEOUT, "the reply")
	return args[0] if args != null else NpcTurnResult.new()


func _press(node: String) -> void:
	(_village.conversation.get_node("%" + node) as Button).pressed.emit()


func _carry(item_id: String, count := 1) -> void:
	_player.inventory.add(Item.from_data(_world, item_id), count)


func _shot(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await wait_process_frames(40)
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	get_viewport().get_texture().get_image().save_png("user://screenshots/" + file)


## The player gets a penance from [param id], does it and turns it in.
func _do_penance(id: String) -> void:
	var talk := _village.conversation
	await _open(id)
	var turn := await _say("What can I do to make up for it?", {"actions": [PENANCE]})
	assert_eq(turn.rejected, [] as Array[Dictionary])
	assert_true(talk.is_quest_card_shown())
	assert_string_contains(talk.get_quest_card_text(), "Penance, offered by %s" % _npc(id).display_name())
	assert_string_contains(talk.get_quest_card_text(), "Bring 2 × Glowcap (or 8 × Oak branch)")
	await _shot("penance_card_%s.png" % id)
	_press("AcceptButton")
	var quest := _village.quest_log.active_penance_from(id)
	var done := {"actions": [{"type": "complete_quest", "quest_id": quest.id}]}
	assert_eq((await _say("Is it lifted now?", done)).accepted, [] as Array[Dictionary], "not before it is done")
	assert_false(_village.law.cases[0].settled)
	_carry("glowcap", 2)
	await _open(id)
	assert_eq((await _say("Here they are.", done)).accepted.size(), 1)
	assert_true(_village.law.cases[0].settled)
	assert_string_contains(talk.get_transcript_text(), "Your penance is done: Glowcaps for the widow.")


func test_marta_s_penance_lifts_the_trade_ban_and_time_does_not() -> void:
	_judged("trade_ban")
	assert_string_contains(_player.hud.last_toast().body, "ask Marta Hollyhock or Fizzwick Brassbottom for a penance")
	_clock.day = 300
	_clock.set_time(11.0)
	var gives := {"actions": [{"type": "give_item", "item_id": "bread"}]}
	await _open("marta")
	assert_eq((await _say("A loaf, please.", gives)).accepted, [] as Array[Dictionary])
	await _do_penance("marta")
	assert_eq(_player.hud.last_toast(), {"eyebrow": "Decided by the village council",
			"title": "You may trade in Mossbrook again", "body": "You have made up for the theft from Brannoc Ironvein."})
	assert_eq((await _say("A loaf, please.", gives)).accepted.size(), 1)
	assert_eq(_player.inventory.count_of("bread"), 1)


func test_the_banished_can_go_to_elowen_at_the_forest_edge_for_penance() -> void:
	var case := _judged("banish")
	var edge := _village.get_place_position("forest_edge")
	assert_has(_npc("elowen").sheet.schedule.values(), "forest_edge", "she comes there every day")
	var path := NavigationServer3D.map_get_path(_village.get_navigation_map(), _village.player_spawn.global_position,
			edge, true)
	assert_gt(path.size(), 1)
	assert_lt(Vector2(path[-1].x, path[-1].z).distance_to(Vector2(edge.x, edge.z)), 2.0, "it can be walked to")
	_clock.day = 300
	_clock.set_time(14.0)
	assert_true(_village.law.turns_away("marta", "tavern"), "time does not lift it")
	_npc("elowen").global_position = edge
	await _do_penance("elowen")
	assert_true(case.settled)
	assert_eq(_player.hud.last_toast().title, "You may come back to Mossbrook")
	await _open("marta")
	assert_false((await _say("Good day.")).sent_away)


func test_brannoc_comes_round_by_quests_and_gifts_across_a_save() -> void:
	_saves.delete_slot()
	_saves.new_game()
	_village.events.record("theft", WorldEvents.PLAYER, "brannoc", "smithy", {"brannoc": true, "fizzwick": true, "marta": true})
	_clock.set_time(11.0)
	var memory := _npc("brannoc").memory
	assert_eq([memory.attitude_ceiling(), _npc("fizzwick").memory.attitude_ceiling(), _npc("marta").memory.attitude_ceiling()],
			[-40, -20, 0], "himself, his friend, a neighbour; before any of them has talked with the player")
	assert_eq(memory.attitude, -40)
	await _open("brannoc")
	await _say("I am truly sorry.", {"attitude_delta": 10})
	assert_eq(memory.attitude, -40)

	# A gift, from the Give window; a second one the same day is kind, and no more.
	var talk := _village.conversation
	_press("GiveButton")
	assert_string_contains(talk.get_transcript_text(), "You have nothing to give.")
	_carry("owl_feather")
	_carry("glowmoss")
	_carry("oak_branch", 2)
	_press("GiveButton")
	assert_true(talk.get_gift_window().is_open())
	assert_eq(talk.get_gift_rows().map(func(row: BvListRow) -> String: return row.title),
			["Owl feather", "Glowmoss", "Oak branch"])
	await _shot("give_window.png")
	talk.get_gift_window().get_actions()[-1].pressed.emit()
	assert_false(talk.get_gift_window().is_open())
	assert_true(talk.is_open())
	assert_eq([_player.inventory.count_of("owl_feather"), _npc("brannoc").inventory.count_of("owl_feather")], [0, 1])
	assert_string_contains(talk.get_transcript_text(), "You give Brannoc Ironvein Owl feather.")
	assert_eq(memory.attitude_ceiling(), -30)
	assert_true(talk.give(_player.inventory.get_item("glowmoss")))
	assert_eq(memory.attitude_ceiling(), -30)
	await _say("For you.", {"attitude_delta": 10})
	assert_string_contains(_fake.received[-1].user_message, "(I give you a gift: Owl feather.)")
	assert_eq(memory.attitude, -30)

	# And a quest.
	await _say("Any work?", {"actions": [PENANCE.merged({"reward": {"item_id": "horseshoe", "count": 1}})]})
	_press("AcceptButton")
	_carry("glowcap", 2)
	await _open("brannoc")
	await _say("Here.", {"attitude_delta": 10, "actions": [{"type": "complete_quest",
			"quest_id": _village.quest_log.active_quest_from("brannoc").id}]})
	assert_eq([memory.attitude_ceiling(), memory.attitude], [-20, -20])
	assert_eq(_player.inventory.count_of("horseshoe"), 1)
	talk.close()

	_saves.begin_session()
	assert_eq(_saves.save_game(), OK)
	_village.free()
	_saves.new_game()
	assert_eq(_saves.load_game(), OK)
	await _start_village()
	assert_eq([_npc("brannoc").memory.attitude_ceiling(), _npc("brannoc").memory.attitude], [-20, -20])
	_clock.day = 300
	_clock.set_time(9.0)
	assert_eq(_npc("brannoc").memory.attitude_ceiling(), -20)


func test_one_of_two_stolen_things_given_back_leaves_one_to_bring() -> void:
	var horseshoe := Item.from_data(_world, "horseshoe").owned_by("brannoc")
	var event := _village.events.record("theft", WorldEvents.PLAYER, "brannoc", "smithy", {"brannoc": true})
	_village.events.add_taken(event, horseshoe, 2)
	_village.law.cases.append({"id": "case_1", "village": "mossbrook", "about": event.id, "reports": [], "opened": 10.0})
	_village.law.apply(_village.law.cases[0], "restitution", "Give them back.")
	_player.inventory.add(horseshoe)
	await _open("brannoc")
	_press("GiveButton")
	_village.conversation.get_gift_window().get_actions()[-1].pressed.emit()
	assert_eq(_player.inventory.count_of("horseshoe"), 0)
	assert_eq(WorldEvents.still_gone(event), {"horseshoe": 1})
	_village.conversation.close()
	_village.quest_log_screen.open()
	assert_string_contains(_village.quest_log_screen.get_text(), "[ ] Bring Horseshoe (or 4 × Oak branch) to Brannoc Ironvein")
	_village.quest_log_screen.close()
	_carry("oak_branch", 4)
	await _open("brannoc")
	assert_eq(_player.inventory.count_of("oak_branch"), 0)
	assert_true(_village.law.cases[0].settled)


func test_a_stolen_gift_is_no_gift_and_the_banished_give_nothing() -> void:
	var sword := Item.from_data(_world, "iron_sword").owned_by("brannoc")
	var event := _village.events.record("theft", WorldEvents.PLAYER, "brannoc", "smithy", {"brannoc": true})
	_village.events.add_taken(event, sword, 1)
	_clock.set_time(11.0)
	_player.inventory.add(sword)
	_carry("owl_feather")
	await _open("brannoc")
	assert_true(_village.conversation.give(sword))
	assert_eq(WorldEvents.still_gone(event), {}, "he has it back")
	assert_eq(_npc("brannoc").inventory.get_item("iron_sword").owner, "")
	assert_eq(_npc("brannoc").memory.attitude_ceiling(), -40)
	_judged("banish")
	await _open("marta")
	assert_false(_village.conversation.give(_player.inventory.get_item("owl_feather")))
	_press("GiveButton")
	assert_false(_village.conversation.get_gift_window().is_open())
