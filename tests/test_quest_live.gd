extends LlmTest
## End-to-end against the real `claude` CLI: an AI-proposed quest from offer
## to reward (docs/DESIGN.md, "Quests"). The player asks Marta, the quest
## giver, for work; she offers a quest (offer_quest), which the player
## accepts on the quest card. The player then does what she proposed,
## whatever it is: gathers materials from the village's pickups (fetch),
## walks to a place (visit), takes things to an NPC (deliver), or asks an
## NPC about a topic (talk, ticked off by that NPC's complete_objective).
## Part way through the first objective (a fetch: once the things are
## gathered, before they are handed over; otherwise once it is done) the
## game is saved, the village is thrown away and the save is loaded, to
## prove the quest survives a quit and continue.
## Then the player turns the quest in with Marta (complete_quest) and gets
## the reward. Every transcript, the quest and the reward are printed.
##
## Skipped in CI and when `claude` is missing (see tests/llm_test.gd). Uses
## the owner's quota: about four to eight smart-tier requests. Run with a
## display (xvfb-run, not --headless) to also save screenshots to
## user://screenshots/quest_*.png. Saves go to a test-only folder.

const SCENE := preload("res://scenes/world/village.tscn")
const AiAutoload := preload("res://scripts/ai/ai.gd")
const TEST_ROOT := "user://test_saves/quest_live"
## Real seconds to allow for a reply.
const REPLY_TIMEOUT := 120.0
const WALK_TIMEOUT := 40.0
## How many times the player asks before giving up on an action.
const TRIES := 3

var _saves: Node
var _clock: Node
var _saved := {}
var _provider: AiProvider
var _village: Village
var _player: Player
var _conversation: Conversation
var _transcripts := PackedStringArray()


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
	_free_village()
	_saves.delete_slot()
	_saves.new_game()
	_saves.root_dir = _saved.root
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused
	_provider.free()


func _start_village() -> void:
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_conversation = _village.conversation
	_conversation.provider = _provider
	_conversation.timeout_sec = REPLY_TIMEOUT - 10.0
	if not _village.is_navigation_ready():
		await wait_for_signal(_village.navigation_ready, 30.0, "navigation mesh baked")


func _free_village() -> void:
	if is_instance_valid(_village):
		_close()
		_village.quest_log_screen.close()
		_village.free()


func _npc(id: String) -> Npc:
	return _village.get_node("Npcs").get_npc(id)


func _world() -> Node:
	return get_tree().root.get_node("WorldData")


func _open(npc: Npc) -> void:
	_close()
	_player.global_position = npc.global_position + Vector3(0.0, 0.5, 1.5)
	_player.velocity = Vector3.ZERO
	_player.look_toward(Vector3(0.0, 0.0, -1.0))
	await wait_physics_frames(3)
	assert_true(_conversation.open(npc, _player), "talking to %s" % npc.display_name())


## Closes the conversation, keeping its transcript.
func _close() -> void:
	if is_instance_valid(_conversation) and _conversation.is_open():
		_transcripts.append("---- with %s ----\n%s" % [_conversation.npc.display_name(),
				_conversation.get_transcript_text()])
		_conversation.close()


func _say(text: String) -> NpcTurnResult:
	watch_signals(_conversation)
	_conversation.send_message(text)
	await wait_for_signal(_conversation.turn_finished, REPLY_TIMEOUT, "the reply")
	if get_signal_parameters(_conversation, "turn_finished") == null:
		return NpcTurnResult.new()
	var turn: NpcTurnResult = get_signal_parameters(_conversation, "turn_finished")[0]
	assert_false(turn.fallback, turn.error)
	if not turn.rejected.is_empty():
		gut.p("  rejected: %s" % JSON.stringify(turn.rejected))
	return turn


static func _did(turn: NpcTurnResult, type: String) -> bool:
	return turn.accepted.any(func(a: Dictionary) -> bool: return a.type == type)


func _shot(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var gut_layers := get_tree().root.find_children("GutLayer", "CanvasLayer", true, false)
	for layer: CanvasLayer in gut_layers:
		layer.visible = false
	await wait_process_frames(3)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/quest_%s.png" % file
	get_viewport().get_texture().get_image().save_png(path)
	for layer: CanvasLayer in gut_layers:
		layer.visible = true
	gut.p("screenshot: %s" % ProjectSettings.globalize_path(path))


## Saves the game, throws the village away, loads the save into a new one,
## and checks [param quest_id] came back as it was.
func _save_and_continue(quest_id: String) -> void:
	var before := _village.quest_log.get_quest(quest_id).to_dict()
	var pack := _player.inventory.to_dict()
	assert_eq(_saves.write_slot(_saves.collect()), OK, "saved part way")
	_free_village()
	_saves.new_game()
	assert_eq(_saves.load_game(), OK, "loaded")
	await _start_village()
	var quest := _village.quest_log.get_quest(quest_id)
	assert_not_null(quest, "the quest is back after the load")
	if quest == null:
		return
	assert_eq(quest.to_dict(), before, "as it was")
	assert_eq(_player.inventory.to_dict(), pack, "and the pack too")
	gut.p("continued after a save and load: %s" % JSON.stringify(quest.objectives))


## Does objective [param index] of quest [param quest_id] the way a player
## would; with [param save_part_way], saves and loads part way.
func _do_objective(quest_id: String, index: int, save_part_way: bool) -> void:
	var objective := _village.quest_log.get_quest(quest_id).objectives[index]
	gut.p("objective %d: %s" % [index + 1, Quest.objective_text(objective, _world())])
	match objective.type:
		Quest.FETCH:
			_gather(objective.item_id, int(objective.count))
			if save_part_way:
				await wait_physics_frames(3)
				assert_true(_village.quest_log_screen.open(), "the quest log opens")
				gut.p("---- quest log ----\n%s" % _village.quest_log_screen.get_text())
				await _shot("log_active")
				_village.quest_log_screen.close()
				await _save_and_continue(quest_id)
				save_part_way = false
				objective = _village.quest_log.get_quest(quest_id).objectives[index]
			await _open(_npc(objective.npc_id))  # Talking hands it over.
		Quest.DELIVER:
			await _open(_npc(objective.npc_id))
		Quest.VISIT:
			_player.global_position = _village.get_place_position(objective.place_id) + Vector3(1.5, 1.0, 0.0)
			_player.velocity = Vector3.ZERO
			await wait_seconds(0.6)
			gut.p("  %s" % _player.hud.last_toast())
		Quest.TALK:
			await _open(_npc(objective.npc_id))
			var giver := NpcPromptBuilder.npc_display_name(_world().get_npc(
					_village.quest_log.get_quest(quest_id).giver))
			var turn := await _say("Good day. %s sent me to talk with you about %s. What can you tell me?"
					% [giver, objective.topic])
			for i in TRIES - 1:
				if _did(turn, NpcActionRegistry.COMPLETE_OBJECTIVE):
					break
				turn = await _say("Thank you. Is there anything more about %s I should pass on to %s?"
						% [objective.topic, giver])
	_close()
	assert_true(objective.done, "objective %d is done" % (index + 1))
	if save_part_way:
		await _save_and_continue(quest_id)


## Picks up [param material_id] from the village's pickups until the pack
## holds [param count]; anything the village does not grow is added by the
## test, and said so.
func _gather(material_id: String, count: int) -> void:
	for pickup in _village.get_pickups():
		if _player.inventory.count_of(material_id) >= count:
			break
		if pickup.material_id == material_id and pickup.is_available():
			_player.global_position = pickup.global_position + Vector3(0.0, 0.6, 1.0)
			pickup.interact(_player)
			gut.p("  %s" % _player.hud.last_toast())
	var missing := count - _player.inventory.count_of(material_id)
	if missing > 0:
		gut.p("  (not enough %s to gather in the village: the test adds %d)" % [material_id, missing])
		_player.inventory.add(Item.from_data(_world(), material_id), missing)


func test_marta_offers_a_quest_the_player_does_it_and_is_rewarded() -> void:
	await _start_village()
	var marta := _npc("marta")
	await wait_until(func() -> bool: return marta.state == Npc.State.AT_PLACE, WALK_TIMEOUT, "Marta at the tavern")
	var log := _village.quest_log

	# The offer.
	await _open(marta)
	var turn := await _say("Good morning, Marta. I'm new to Mossbrook and looking for honest work. "
			+ "Is there anything I could help you with?")
	for i in TRIES - 1:
		if _did(turn, NpcActionRegistry.OFFER_QUEST):
			break
		turn = await _say("I mean it: I'd gladly run an errand for you. What do you need done?")
	assert_true(_did(turn, NpcActionRegistry.OFFER_QUEST), "Marta offers a quest")
	var quest := log.pending_offer("marta")
	if quest == null:
		_close()
		gut.p("\n".join(_transcripts))
		return
	gut.p("offered: %s" % JSON.stringify(quest.to_dict(), "  "))
	assert_true(_conversation.is_quest_card_shown(), "the quest card shows")
	await _shot("card")
	_conversation.get_node("%AcceptButton").pressed.emit()
	assert_eq(quest.state, Quest.ACTIVE, "accepted")
	_close()
	var quest_id := quest.id

	# The objectives; save, quit and continue part way through the first.
	for index in quest.objectives.size():
		await _do_objective(quest_id, index, index == 0)
	quest = _village.quest_log.get_quest(quest_id)
	assert_true(quest.all_done(), "every objective is done")

	# The turn-in.
	marta = _npc("marta")
	await _open(marta)
	var done := PackedStringArray()
	for objective in quest.objectives:
		done.append(Quest.objective_text(objective, _world()).to_lower())
	turn = await _say("Marta, I've done what you asked for \"%s\": %s. Here I am." % [quest.title, "; ".join(done)])
	for i in TRIES - 1:
		if _did(turn, NpcActionRegistry.COMPLETE_QUEST):
			break
		turn = await _say("It's all done, truly. May I have the reward you promised?")
	assert_true(_did(turn, NpcActionRegistry.COMPLETE_QUEST), "Marta takes the quest as done")
	assert_eq(quest.state, Quest.COMPLETED)
	var reward := quest.reward_item()
	assert_gt(_player.inventory.count_of(reward.id), 0, "the reward is in the pack")
	gut.p("reward: %s (%s)" % [quest.reward_text(), reward.tooltip_text().replace("\n", "; ")])
	assert_true(marta.memory.facts.any(func(f: Dictionary) -> bool: return str(f.fact).contains(quest.title)),
			"Marta remembers it")
	_close()

	await wait_physics_frames(3)
	assert_true(_village.quest_log_screen.open(), "the quest log opens")
	gut.p("---- quest log ----\n%s" % _village.quest_log_screen.get_text())
	await _shot("log")
	_village.quest_log_screen.close()
	gut.p("\n\n".join(_transcripts))
