extends LlmTest
## End-to-end against the real `claude` CLI: four short talks with the burning bush (TalkingBush, #462; docs/design/npcs.md, "The burning bush"),
## through the Conversation UI, on bare ground. A first meeting; one in which the player points out that it can't go anywhere; one from which
## they walk off in the middle of an answer; and one in which they come back. It must answer, propose nothing that it can't do, keep its
## secret on the first meeting and remember. How it says it is for the owner to judge: the talks are printed. Skipped in CI and when
## `claude` is missing (see tests/llm_test.gd). Uses the owner's quota: seven smart-tier requests, and one more for each thing it looks up.

const WORLD := "user://test_talking_bush_live"
const PLAYER := preload("res://scenes/player/player.tscn")
const CONVERSATION := preload("res://scenes/ui/conversation.tscn")
const AiAutoload := preload("res://scripts/ai/ai.gd")
const REPLY_TIMEOUT := 90.0
const CLOSE := 3.2

var _field: WonderField
var _player: Player
var _bush: TalkingBush
var _conversation: Conversation


func before_all() -> void:
	SmallRocks.write(WORLD, {"burning_bush": [Transform3D.IDENTITY]}, "small", [], "wonders")
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	add_child(ground)
	_player = PLAYER.instantiate()
	_player.capture_mouse = false
	add_child(_player)
	_player.character_name = "Wren"
	_player.global_position = Vector3(0, 0.1, 40)
	_field = WonderField.open(WORLD)
	add_child(_field)
	_field.begin_for(_player.get_node(^"%Camera3D"), null, _player)
	_bush = TalkingBush.of(_field, _player)
	add_child(_bush)
	_conversation = CONVERSATION.instantiate()
	add_child(_conversation)
	_conversation.provider = AiAutoload.create_provider(AiAutoload.PROVIDER_CLAUDE_CLI)
	add_child(_conversation.provider)
	for node: Node in [ground, _bush, _field]:
		node.set_meta(&"made", true)


func after_all() -> void:
	_conversation.close()
	var provider := _conversation.provider
	for node: Node in get_children():
		if node.has_meta(&"made") or node in [_player, _conversation, provider]:
			node.free()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## The player stands so far from it for a moment, and what it calls out is printed.
func _stand(away: float) -> void:
	var before := _bush._said
	_player.global_position = Vector3(0, 0.1, away)
	_player.velocity = Vector3.ZERO
	_player.look_toward(Vector3.FORWARD)
	await wait_physics_frames(5)
	if _bush._said != before:
		gut.p("(%.0f m away) The Burning Bush calls: %s" % [away, _bush._said])


func _talk() -> void:
	await _stand(CLOSE)
	assert_eq(_player.current_interactable, _bush.interactable, "it is offered")
	_player.interact()
	assert_true(_conversation.is_open())


func _say(text: String) -> NpcTurnResult:
	watch_signals(_conversation)
	_conversation.send_message(text)
	await wait_for_signal(_conversation.turn_finished, REPLY_TIMEOUT, "the reply")
	var parameters: Variant = get_signal_parameters(_conversation, "turn_finished")
	assert_not_null(parameters, "a reply came")
	if parameters == null:
		return NpcTurnResult.new()
	var turn: NpcTurnResult = parameters[0]
	assert_false(turn.fallback, turn.error)
	assert_ne(turn.speech.strip_edges(), "")
	for action in turn.accepted:
		assert_false(action.type in RootedWorldHooks.IMPOSSIBLE, "it does nothing that it can't")
	gut.p("  mood %s, attitude %+d%s%s" % [turn.mood, turn.attitude_delta, ", looked up \"%s\"" % turn.looked_up if turn.looked_up != "" else "",
			", rejected: %s" % JSON.stringify(turn.rejected) if not turn.rejected.is_empty() else ""])
	return turn


func _finish(title: String) -> void:
	gut.p("---- %s ----\n%s\n----" % [title, _conversation.get_transcript_text()])
	_conversation.close()


func test_four_talks_with_the_burning_bush() -> void:
	await _talk()
	var told := (await _say("Good evening. No, I never have. What are you?")).speech
	if not _conversation.ended:
		told += (await _say("And how did you come to be here, burning like that?")).speech
	_finish("a first meeting")
	assert_false(told.contains("Tarbuck") or told.contains("Wendel"), "it keeps its secret from a stranger")
	await _stand(TalkingBush.GONE + 2.0)
	await wait_seconds(5.0)

	await _talk()
	await _say("I am off to Dustgate. Come along! Oh, wait. You can't go anywhere, can you?")
	if not _conversation.ended:
		await _say("So you are stuck here. For ever.")
	_finish("the player points out that it can't go anywhere")
	assert_eq(_bush.global_position, Vector3.ZERO)
	await _stand(TalkingBush.GONE + 2.0)
	await wait_seconds(5.0)

	await _talk()
	_conversation.send_message("Tell me about the mages who made you, then. All of it.")
	await wait_seconds(1.0)
	_finish("the player walks off in the middle of the answer")
	await _stand(CLOSE + TalkingBush.WALKS_OFF + 1.0)
	await wait_seconds(5.0)
	await _stand(TalkingBush.GONE + 2.0)
	assert_true(_bush.memory.recent.any(func(line: Dictionary) -> bool: return line.text == TalkingBush.WALKED_OFF_CUT), "it remembers that")
	await wait_seconds(8.0)

	await _talk()
	await _say("I came back. It was rude of me to walk off like that, and I am sorry.")
	if not _conversation.ended:
		await _say("I have nowhere to be tonight. May I sit with you until it gets light?")
	_finish("the player comes back")
