extends GutTest
## End-to-end test of the NPC chat debug scene with the fake provider: type a
## message, press Send, and get the reply while frames keep advancing.

const SCENE := preload("res://scenes/debug/npc_chat_debug.tscn")

var _scene: Control


func before_each() -> void:
	_scene = SCENE.instantiate()
	add_child_autofree(_scene)
	_scene.fake_delay_sec = 0.5
	_scene.use_provider("fake")


func test_typed_message_gets_a_reply_while_the_spinner_keeps_turning() -> void:
	var input: LineEdit = _scene.get_node("%MessageInput")
	var spinner: Control = _scene.get_node("%Spinner")
	var thinking: Label = _scene.get_node("%ThinkingLabel")
	watch_signals(_scene)

	input.text = "Hello, what are you working on?"
	_scene.get_node("%SendButton").pressed.emit()
	assert_eq(input.text, "", "the input is cleared")
	assert_true(thinking.visible, "the thinking indicator shows")
	assert_true(_scene.get_node("%SendButton").disabled, "Send is disabled during the request")

	var start_frames: int = spinner.frames
	var start_angle: float = spinner.angle
	var angles_seen := {}
	var deadline := Time.get_ticks_msec() + 5000
	while _scene.busy and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		angles_seen[snappedf(spinner.angle, 0.01)] = true

	assert_false(_scene.busy, "the turn finished in time")
	assert_signal_emitted(_scene, "turn_finished")
	var turn: NpcTurnResult = get_signal_parameters(_scene, "turn_finished")[0]
	assert_false(turn.fallback, turn.error)
	assert_gt(spinner.frames - start_frames, 10, "frames advanced during the request")
	assert_gt(angles_seen.size(), 10, "the spinner kept moving")
	assert_ne(spinner.angle, start_angle)
	assert_false(thinking.visible, "the thinking indicator is hidden again")

	var log_text: String = _scene.get_node("%ConversationLog").get_parsed_text()
	assert_string_contains(log_text, "You: Hello, what are you working on?")
	assert_string_contains(log_text, "%s: %s" % [_scene.brain.npc.name, turn.speech])
	assert_string_contains(_scene.get_node("%MoodLabel").text, "Mood: happy")
	var rejected: String = _scene.get_node("%RejectedList").get_parsed_text()
	assert_string_contains(rejected, "walk_to")
	assert_string_contains(rejected, NpcWorldHooks.NOT_SUPPORTED)
	assert_false(_scene.get_node("%SendButton").disabled)


func test_blank_message_is_ignored() -> void:
	_scene.send_message("   ")
	assert_false(_scene.busy)
	assert_eq(_scene.current_provider().pending_count(), 0)


func test_provider_dropdown_switches_provider() -> void:
	var select: OptionButton = _scene.get_node("%ProviderSelect")
	for i in select.item_count:
		select.select(i)
		select.item_selected.emit(i)
	assert_true(_scene.current_provider() is ClaudeCliProvider)
	select.select(0)
	select.item_selected.emit(0)
	assert_true(_scene.current_provider() is FakeAiProvider)


func test_npc_picker_lists_every_npc_in_the_world_data() -> void:
	var select: OptionButton = _scene.get_node("%NpcSelect")
	var world: Node = get_tree().root.get_node("WorldData")
	assert_eq(select.item_count, world.npc_ids().size())
	for i in select.item_count:
		assert_eq(select.get_item_text(i), world.get_npc(select.get_item_metadata(i)).name)
	assert_eq(_scene.brain.npc_id, select.get_item_metadata(select.selected), "the first NPC is picked")


func test_picking_each_npc_starts_a_conversation_with_that_npc() -> void:
	_scene.fake_delay_sec = 0.0
	var select: OptionButton = _scene.get_node("%NpcSelect")
	var fake: FakeAiProvider = _scene.current_provider()
	watch_signals(_scene)
	for i in select.item_count:
		var npc_id: String = select.get_item_metadata(i)
		select.select(i)
		select.item_selected.emit(i)
		assert_eq(_scene.brain.npc_id, npc_id)
		assert_eq(_scene.current_provider(), fake, "the provider is kept")
		var npc: Dictionary = _scene.brain.npc
		var log_label: RichTextLabel = _scene.get_node("%ConversationLog")
		assert_string_contains(log_label.get_parsed_text(), "You find %s at" % npc.name)

		_scene.get_node("%MessageInput").text = "Who are you?"
		_scene.get_node("%SendButton").pressed.emit()
		assert_true(select.disabled, "the NPC picker is locked during a turn")
		var deadline := Time.get_ticks_msec() + 5000
		while _scene.busy and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
		assert_false(_scene.busy)
		assert_false(select.disabled)

		var job: AiJob = fake.received[-1]
		assert_string_contains(job.system_prompt, "You are %s," % npc.name)
		assert_string_contains(job.system_prompt, npc.personality)
		var log_text := log_label.get_parsed_text()
		assert_string_contains(log_text, "%s: Well met, traveller! I'm %s." % [npc.name, npc.name])
		assert_eq(log_text.count("You: Who are you?"), 1, "the log was cleared for the new NPC")
	assert_signal_emit_count(_scene, "turn_finished", select.item_count)
