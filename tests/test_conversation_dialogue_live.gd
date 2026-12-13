extends LlmTest
## End-to-end against the real `claude` CLI: the conversation panel as the
## Brass & Vellum Dialogue (scenes/ui/conversation.tscn) in the village.
## The player talks to Marta, the quest giver, and asks for work: the
## thinking dots show while she thinks, her reply streams into the line, and
## her offer shows as a parchment card with Accept and Decline under it.
## The player accepts, then opens the History window, which lists the whole
## conversation in order.
##
## Skipped in CI and when `claude` is missing (see tests/llm_test.gd). Uses
## the owner's quota: one to three smart-tier requests. Run with a display
## (xvfb-run at 1920×1080, not --headless) to also save screenshots of the
## thinking state, a streamed reply, the quest card and the History window
## to user://screenshots/dialogue_live_*.png. Saves go to a test-only folder.

const SCENE := preload("res://scenes/world/village.tscn")
const AiAutoload := preload("res://scripts/ai/ai.gd")
const TEST_ROOT := "user://test_saves/conversation_dialogue_live"
## Real seconds to allow for a reply.
const REPLY_TIMEOUT := 120.0
const WALK_TIMEOUT := 40.0
## How many times the player asks for work before giving up.
const TRIES := 3
## How much of the reply must have streamed in before the streaming shot.
const STREAMED_CHARS := 40

var _saves: Node
var _clock: Node
var _saved := {}
var _provider: AiProvider
var _village: Village
var _player: Player
var _conversation: Conversation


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
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_conversation = _village.conversation
	_conversation.provider = _provider
	_conversation.timeout_sec = REPLY_TIMEOUT - 10.0
	if not _village.is_navigation_ready():
		await wait_for_signal(_village.navigation_ready, 30.0, "navigation mesh baked")


func after_all() -> void:
	if is_instance_valid(_village):
		_conversation.close()
		_village.free()
	_saves.delete_slot()
	_saves.new_game()
	_saves.root_dir = _saved.root
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused
	_provider.free()


func _shot(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var gut_layers := get_tree().root.find_children("GutLayer", "CanvasLayer", true, false)
	for layer: CanvasLayer in gut_layers:
		layer.visible = false
	await wait_process_frames(2)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/dialogue_live_%s.png" % file
	get_viewport().get_texture().get_image().save_png(path)
	for layer: CanvasLayer in gut_layers:
		layer.visible = true
	gut.p("screenshot: %s" % ProjectSettings.globalize_path(path))


## Says [param text], photographing the thinking dots and the streaming
## reply on the way ([param shots]); returns the turn.
func _say(text: String, shots := false) -> NpcTurnResult:
	watch_signals(_conversation)
	_conversation.send_message(text)
	var thinking: BvThinking = _conversation.get_node("%Thinking")
	assert_true(thinking.is_visible_in_tree(), "the thinking dots show")
	assert_eq(thinking.label, "Marta is thinking")
	assert_false(_conversation.get_node("%MessageInput").editable, "the field is disabled")
	assert_true(_conversation.get_node("%SpeakButton").disabled, "and Speak")
	if shots:
		await _shot("thinking")
	await wait_until(func() -> bool:
		return not _conversation.busy or _conversation.get_line_text().length() >= STREAMED_CHARS,
		REPLY_TIMEOUT, "the reply streams in")
	if _conversation.busy:
		assert_false(thinking.visible, "the streamed speech replaces the dots")
		if shots:
			gut.p("streamed so far: %s" % _conversation.get_line_text())
			await _shot("streamed")
	await wait_until(func() -> bool: return not _conversation.busy, REPLY_TIMEOUT, "the reply")
	assert_signal_emitted(_conversation, "turn_finished", "a reply came")
	if get_signal_parameters(_conversation, "turn_finished") == null:
		return NpcTurnResult.new()
	var turn: NpcTurnResult = get_signal_parameters(_conversation, "turn_finished")[0]
	assert_false(turn.fallback, turn.error)
	assert_eq(_conversation.get_line_text(), turn.speech, "her line is the reply")
	if not turn.rejected.is_empty():
		gut.p("  rejected: %s" % JSON.stringify(turn.rejected))
	return turn


static func _offered(turn: NpcTurnResult) -> bool:
	return turn.accepted.any(func(a: Dictionary) -> bool: return a.type == NpcActionRegistry.OFFER_QUEST)


func test_talking_to_marta_in_the_dialogue_panel() -> void:
	var marta: Npc = _village.get_node("Npcs").get_npc("marta")
	await wait_until(func() -> bool: return marta.state == Npc.State.AT_PLACE, WALK_TIMEOUT, "Marta at the tavern")
	_player.global_position = marta.global_position + Vector3(0.0, 0.5, 1.5)
	_player.velocity = Vector3.ZERO
	_player.look_toward(Vector3(0.0, 0.0, -1.0))
	await wait_physics_frames(3)
	assert_true(_conversation.open(marta, _player), "talking to Marta")
	assert_eq((_conversation.get_node("%Porthole") as BvPorthole).texture.resource_path,
			NpcPortrait.path_for("marta"), "her portrait")

	var said := PackedStringArray(["Good morning, Marta. I'm new to Mossbrook and looking for honest work. "
			+ "Is there anything I could help you with?"])
	var turn := await _say(said[0], true)
	for i in TRIES - 1:
		if _offered(turn):
			break
		said.append("I mean it: I'd gladly run an errand for you. What do you need done?")
		turn = await _say(said[-1])
	assert_true(_offered(turn), "Marta offers a quest")
	var quest := _village.quest_log.pending_offer("marta")
	if quest != null:
		gut.p("offered: %s" % JSON.stringify(quest.to_dict(), "  "))
		assert_true(_conversation.is_quest_card_shown(), "the quest card shows")
		var card: BvParchment = _conversation.get_node("%QuestCard")
		assert_eq(card.title, quest.title)
		assert_eq(card.get_objectives().size(), quest.objectives.size(), "with its objectives")
		var accept: Button = _conversation.get_node("%AcceptButton")
		assert_false(card.is_ancestor_of(accept), "Accept is not on the parchment")
		await _shot("quest")
		accept.pressed.emit()
		assert_eq(quest.state, Quest.ACTIVE, "accepted")

	_conversation.open_history()
	await wait_process_frames(2)
	assert_true(_conversation.is_history_open(), "the History window opens")
	var transcript := _conversation.get_transcript_text()
	gut.p("---- history ----\n%s\n----" % transcript)
	var at := -1
	for line in said:
		var found := transcript.find("You: " + line)
		assert_gt(found, at, "the player's lines in order")
		at = found
	await _shot("history")
	_conversation.close()
