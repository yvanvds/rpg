extends GutTest
## End-to-end: the council hearing in the village (scenes/world/village.tscn).
## Brannoc sees the player take his sword, the council summons them (a
## FakeAiProvider decides), and the player walks to the tavern, with the move
## action. The GameClock is held. Marta and Fizzwick walk there by themselves where
## a test lets them, and stand where it puts them otherwise.
##
## Run with a display (xvfb-run at 1920×1080, not --headless) to also save
## screenshots to user://screenshots/hearing.png and hearing_verdict.png.

const SCENE := preload("res://scenes/world/village.tscn")
const TIMEOUT := 60.0

var _clock: Node
var _saved := {}
var _fake: FakeAiProvider
var _village: Village
var _player: Player
var _leans := {"Marta": "mild", "Fizzwick": "mild"}


func before_all() -> void:
	_clock = get_tree().root.get_node("GameClock")
	_saved = {"paused": _clock.paused, "hour": _clock.hour, "day": _clock.day}
	_clock.paused = true
	_fake = FakeAiProvider.new()
	_fake.responder = func(job: AiJob) -> Dictionary:
		if job.schema == NpcHearsay.SCHEMA:
			return {"text": JSON.stringify({"telling": "Brannoc was robbed, they say."})}
		if job.schema.properties.has("penalty"):
			return {"text": JSON.stringify({"penalty": "summon", "reasons": "Come and answer for Brannoc's sword."})}
		var who := "Marta" if job.system_prompt.begins_with("You are Marta") else "Fizzwick"
		var speech := "Brannoc is a neighbour, and he wants his sword back. Where were you that morning, dear?" \
				if who == "Marta" else "Hm! A sword doesn't walk off by itself. I'd know: I have tried to build one that does."
		return {"text": JSON.stringify({"speech": speech, "mood": "curious", "actions": [], "lean": _leans[who]})}
	add_child(_fake)
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_village.conversation.provider = _fake
	await UnwatchedWaits.navigation(self, _village, TIMEOUT)


func after_all() -> void:
	_village.free()
	_fake.free()
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused


func before_each() -> void:
	_village.conversation.close()
	_village.load_goods({})
	_village.events.load_dict({})
	_village.law.load_dict({})
	_village.quest_log.clear()
	_player.inventory.clear()
	_fake.received.clear()
	_leans = {"Marta": "mild", "Fizzwick": "mild"}
	_clock.day = 1
	_clock.set_time(10.0)
	for npc: Npc in _village.npc_spawner.get_npcs():
		npc.set_physics_process(false)
		npc.clear_goal()
		npc.memory.clear()
		_place(npc, -8.0, 120.0)  # Out of sight and earshot.


func after_each() -> void:
	Input.action_release(&"move_forward")


func _npc(id: String) -> Npc:
	return _village.npc_spawner.get_npc(id)


func _place(body: Node3D, x: float, z: float) -> void:
	var terrain: Terrain = _village.get_node("Mossbrook/Terrain")
	body.global_position = Vector3(x, terrain.get_height(x, z) + 0.05, z)
	body.velocity = Vector3.ZERO


## The player takes the sword before Brannoc's eyes and leaves, and is summoned.
func _steal_and_be_summoned() -> void:
	_place(_npc("brannoc"), 14.0, -6.0)
	var sword: OwnedGoods = _village.get_node("Mossbrook/Props/SmithyRack/IronSword")
	var at: Vector3 = sword.global_position + sword.get_parent().global_basis.z * 1.1
	_place(_player, at.x, at.z)
	_player.look_toward(sword.global_position - at)
	await wait_physics_frames(3)
	assert_true(_player.interact())
	assert_eq(_player.inventory.count_of("iron_sword"), 1)
	_place(_player, 0.0, 60.0)
	var decided := UnwatchedWaits.record_next(_village.law.decided)
	_clock.set_time(11.0)
	assert_not_null(await UnwatchedWaits.next_emit(self, decided, TIMEOUT, "the summons"))
	assert_eq(_village.quest_log.quests()[0].state, Quest.ACTIVE)
	_fake.received.clear()


## The player walks up to the tavern from [param distance] metres off.
func _walk_to_the_tavern(distance: float) -> void:
	var tavern := _village.get_place_position("tavern")
	_place(_player, tavern.x + distance, tavern.z)
	var ahead := (tavern - _player.global_position).normalized()
	_player.look_toward(ahead)
	_player.camera_yaw = atan2(-ahead.x, -ahead.z)
	_player.rotate_camera(Vector2.ZERO)
	Input.action_press(&"move_forward")


func _council_at_the_tavern() -> void:
	var tavern := _village.get_place_position("tavern")
	_place(_npc("marta"), tavern.x + 1.5, tavern.z - 1.5)
	_place(_npc("fizzwick"), tavern.x + 1.5, tavern.z + 1.5)


func _say(text: String) -> void:
	var done := UnwatchedWaits.record_next(_village.conversation.turn_finished)
	_village.conversation.send_message(text)
	assert_not_null(await UnwatchedWaits.next_emit(self, done, TIMEOUT, "the reply"))


func _screenshot(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await wait_process_frames(30)
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	get_viewport().get_texture().get_image().save_png("user://screenshots/%s.png" % file)


func test_summoned_after_a_theft_the_player_is_heard_at_the_tavern_and_judged() -> void:
	await _steal_and_be_summoned()
	var conversation := _village.conversation
	_council_at_the_tavern()
	_walk_to_the_tavern(12.0)
	assert_false(conversation.is_open(), "not from afar")
	assert_true(await wait_until(conversation.is_open, TIMEOUT, "the hearing opens"))
	Input.action_release(&"move_forward")
	assert_not_null(conversation.hearing)
	assert_false(_player.controls_enabled)
	assert_string_contains(conversation.get_transcript_text(), "The village council hears you over the theft from "
			+ "Brannoc Ironvein. Speak for yourself, or leave and be judged without your word.")
	assert_true(_npc("marta").is_talking() and _npc("fizzwick").is_talking())
	assert_eq(_village.quest_log.quests()[0].state, Quest.ACTIVE, "coming is not enough")

	await _say("I only borrowed it.")
	assert_eq(conversation.npc, _npc("marta"))
	await _say("What do you think?")
	assert_eq(conversation.npc, _npc("fizzwick"), "the panel turns to who speaks")
	assert_eq((conversation.get_node("%NameLabel") as Label).text, "Fizzwick Brassbottom")
	await _screenshot("hearing")
	await _say("I was going to ask.")
	assert_string_contains(conversation.get_transcript_text(), "They will hear one thing more.")
	await _say("I am sorry.")
	var told := "The verdict: Bring Iron sword (or 8 × Oak branch) to Brannoc Ironvein."
	assert_true(await wait_until(func() -> bool: return conversation.get_transcript_text().contains(told), TIMEOUT,
			"the verdict shows"))
	await _screenshot("hearing_verdict")
	assert_true(conversation.is_open() and conversation.ended, "it stays to be read")
	assert_false((conversation.get_node("%MessageInput") as LineEdit).editable)
	assert_eq(_fake.received.size(), 5, "four answers and a closing word")

	var case := _village.law.cases[0]
	assert_eq([case.penalty, case.heard, case.settled], ["restitution", true, false])
	assert_eq(_village.quest_log.quests().map(func(q: Quest) -> Array: return [q.title, q.state]),
			[["A summons over the theft from Brannoc Ironvein", "completed"],
			["Amends for the theft from Brannoc Ironvein", "active"]])
	assert_eq(_player.hud.last_toast().title, "Amends for the theft from Brannoc Ironvein")
	assert_eq(_village.events.events[-1].kind, "hearing")
	conversation.close()
	assert_true(_player.controls_enabled)
	assert_false(_npc("marta").is_talking() or _npc("fizzwick").is_talking())
	await wait_seconds(Village.VISIT_CHECK_SEC * 3.0)
	assert_false(conversation.is_open(), "they are heard once")
	assert_null(_village.hearing)


func test_the_council_is_sent_for_and_walks_there() -> void:
	await _steal_and_be_summoned()
	var workshop := _village.get_place_position("workshop")
	for id: String in ["marta", "fizzwick"]:
		_place(_npc(id), workshop.x, workshop.z + (1.5 if id == "marta" else 0.0))
		_npc(id).set_physics_process(true)
	var tavern := _village.get_place_position("tavern")
	_place(_player, tavern.x + 3.0, tavern.z)
	_village.check_hearing()
	assert_false(_village.conversation.is_open())
	assert_eq(_npc("fizzwick").wanted_place(), "tavern")
	assert_eq(_player.hud.last_toast(), {"eyebrow": "Summoned by the village council", "title": "They are on their way",
			"body": "Wait here to be heard."})
	assert_true(await wait_until(_village.conversation.is_open, TIMEOUT, "they come, and the hearing opens"))
	assert_not_null(_village.conversation.hearing)


func test_who_leaves_is_judged_without_their_word() -> void:
	await _steal_and_be_summoned()
	_leans = {"Marta": "harsh", "Fizzwick": "harsh"}
	_council_at_the_tavern()
	var tavern := _village.get_place_position("tavern")
	_place(_player, tavern.x + 3.0, tavern.z)
	_village.check_hearing()
	assert_true(_village.conversation.is_open())
	var decided := UnwatchedWaits.record_next(_village.law.decided)
	_village.conversation.close()
	assert_true(_player.controls_enabled)
	_village.check_hearing()
	assert_false(_village.conversation.is_open(), "it does not start again while they decide")
	assert_not_null(await UnwatchedWaits.next_emit(self, decided, TIMEOUT, "the verdict"))
	assert_eq(_village.law.cases[0].penalty, "trade_ban")
	assert_eq(_player.hud.last_toast().title, "Nobody in Mossbrook may trade with you")
