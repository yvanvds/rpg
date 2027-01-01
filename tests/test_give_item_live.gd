extends LlmTest
## End-to-end against the real `claude` CLI: the player asks Elowen, at her
## herb garden, for one of the healing salves she carries; she gives one
## (give_item), it moves from her inventory into the player's pack, and the
## inventory screen shows it. The transcript is printed. Skipped in CI and
## when `claude` is missing (see tests/llm_test.gd). Uses the owner's quota:
## one smart-tier request, two if the first reply gives nothing.

const SCENE := preload("res://scenes/world/village.tscn")
const AiAutoload := preload("res://scripts/ai/ai.gd")
## Real seconds to allow for a reply.
const REPLY_TIMEOUT := 90.0
const WALK_TIMEOUT := 40.0

var _village: Village
var _player: Player
var _conversation: Conversation
var _clock: Node
var _saved_clock := {}


func before_all() -> void:
	_clock = get_tree().root.get_node("GameClock")
	_saved_clock = {"paused": _clock.paused, "hour": _clock.hour}
	_clock.paused = true
	_clock.set_time(8.0)  # Elowen at her herb garden.
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_conversation = _village.conversation
	_conversation.provider = AiAutoload.create_provider(AiAutoload.PROVIDER_CLAUDE_CLI)
	add_child(_conversation.provider)
	await UnwatchedWaits.navigation(self, _village, 30.0)


func after_all() -> void:
	_conversation.close()
	_village.inventory_screen.close()
	_clock.set_time(_saved_clock.hour)
	_clock.paused = _saved_clock.paused
	var provider := _conversation.provider
	_village.free()
	provider.free()


func _say(text: String) -> NpcTurnResult:
	watch_signals(_conversation)
	_conversation.send_message(text)
	await wait_for_signal(_conversation.turn_finished, REPLY_TIMEOUT, "the reply")
	if get_signal_parameters(_conversation, "turn_finished") == null:
		return NpcTurnResult.new()
	var turn: NpcTurnResult = get_signal_parameters(_conversation, "turn_finished")[0]
	if not turn.rejected.is_empty():
		gut.p("  rejected: %s" % JSON.stringify(turn.rejected))
	return turn


func _gave_salve(turn: NpcTurnResult) -> bool:
	return turn.accepted.any(func(a: Dictionary) -> bool:
		return a.type == "give_item" and a.item_id == "healing_salve")


func test_elowen_gives_the_player_a_healing_salve() -> void:
	var elowen: Npc = _village.get_node("Npcs").get_npc("elowen")
	var salves_before := elowen.inventory.count_of("healing_salve")
	assert_gt(salves_before, 0, "Elowen carries healing salves")
	await wait_until(func() -> bool: return elowen.state == Npc.State.AT_PLACE, WALK_TIMEOUT, "Elowen at her garden")
	var offset := Vector3(0.0, 0.0, 1.5)
	_player.global_position = elowen.global_position + offset + Vector3.UP * 0.5
	_player.velocity = Vector3.ZERO
	_player.look_toward(-offset.normalized())
	await wait_physics_frames(3)
	assert_eq(_player.current_interactable, elowen.interactable, "Elowen is offered")
	_player.interact()
	assert_true(_conversation.is_open(), "talking to Elowen")

	var turn := await _say("Good morning, Elowen. I gashed my hand on a bramble at the forest edge and it "
			+ "will not stop bleeding. Could you spare me one of your healing salves?")
	assert_false(turn.fallback, turn.error)
	if not _gave_salve(turn):
		turn = await _say("Please, it really hurts. Just one salve, and I will gladly help you in return.")
		assert_false(turn.fallback, turn.error)
	gut.p("---- transcript with Elowen ----\n%s\n----" % _conversation.get_transcript_text())
	assert_true(_gave_salve(turn), "she gives a healing salve")
	var given := _player.inventory.count_of("healing_salve")
	assert_gt(given, 0, "the salve is in the player's pack")
	assert_eq(elowen.inventory.count_of("healing_salve"), salves_before - given, "and no longer Elowen's")
	assert_string_contains(_conversation.get_transcript_text(), "Elowen Thistlewood gives you")
	_conversation.close()

	# The pack is not empty when a game starts (the lantern, #507).
	var stacks := _player.inventory.stacks()
	var slot := stacks.find_custom(func(stack: Dictionary) -> bool: return stack.item.id == "healing_salve")
	assert_gte(slot, 0, "the salve has a slot")
	if slot < 0:
		return
	assert_true(_village.inventory_screen.open(), "the inventory opens")
	assert_eq(_village.inventory_screen.get_slot_icon(slot).texture.resource_path,
			"res://assets/mossbrook_items/icons/potion.png", "the salve shows with the potion icon")
	_village.inventory_screen.select(slot)
	assert_string_contains(_village.inventory_screen.get_tooltip().get_text(), "Healing salve")
	_village.inventory_screen.close()
