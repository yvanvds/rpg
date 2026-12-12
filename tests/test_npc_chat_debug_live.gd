extends LlmTest
## End-to-end run of the NPC chat debug scene against the real `claude` CLI:
## the CLI bridge proof. Skipped in CI and when `claude` is missing (see
## tests/llm_test.gd). Uses the owner's quota: one smart-tier request, plus
## one per NPC in the world data.

const SCENE := preload("res://scenes/debug/npc_chat_debug.tscn")
const TIMEOUT_MSEC := 90000
const QUESTION := "Who are you, and what do you think of your neighbours?"


func test_cli_reply_arrives_while_frames_advance() -> void:
	var scene: Control = SCENE.instantiate()
	add_child_autofree(scene)
	scene.use_provider("claude_cli")
	assert_true(scene.current_provider() is ClaudeCliProvider)
	var spinner: Control = scene.get_node("%Spinner")
	watch_signals(scene)

	scene.get_node("%MessageInput").text = "Hello, what are you working on?"
	scene.get_node("%SendButton").pressed.emit()

	var start_frames: int = spinner.frames
	var start_msec := Time.get_ticks_msec()
	var last := start_msec
	var longest_gap_msec := 0
	while scene.busy and Time.get_ticks_msec() - start_msec < TIMEOUT_MSEC:
		await get_tree().process_frame
		var now := Time.get_ticks_msec()
		longest_gap_msec = maxi(longest_gap_msec, now - last)
		last = now

	assert_false(scene.busy, "the reply arrived within the timeout")
	assert_signal_emitted(scene, "turn_finished")
	var turn: NpcTurnResult = get_signal_parameters(scene, "turn_finished")[0]
	var frames: int = spinner.frames - start_frames
	gut.p("reply in %.1f s over %d spinner frames, longest frame gap %d ms: %s"
			% [turn.duration_sec, frames, longest_gap_msec, turn.speech])
	assert_false(turn.fallback, turn.error)
	assert_string_contains(scene.get_node("%ConversationLog").get_parsed_text(),
			"%s: %s" % [scene.brain.npc.name, turn.speech])
	assert_gt(frames, 30, "the spinner kept animating during the request")
	assert_lt(longest_gap_msec, 250, "no frame waited on the CLI")


## Picks each NPC in turn and asks about the neighbours: the reply must name
## at least one NPC or faction the NPC has a relationship with.
func test_each_npc_answers_in_character_about_the_neighbours() -> void:
	var scene: Control = SCENE.instantiate()
	add_child_autofree(scene)
	scene.use_provider("claude_cli")
	var select: OptionButton = scene.get_node("%NpcSelect")
	var world: Node = get_tree().root.get_node("WorldData")
	watch_signals(scene)
	for i in select.item_count:
		select.select(i)
		select.item_selected.emit(i)
		var npc: Dictionary = scene.brain.npc
		scene.send_message(QUESTION)
		var start_msec := Time.get_ticks_msec()
		while scene.busy and Time.get_ticks_msec() - start_msec < TIMEOUT_MSEC:
			await get_tree().process_frame
		assert_false(scene.busy, "%s replied within the timeout" % npc.name)
		var turn: NpcTurnResult = get_signal_parameters(scene, "turn_finished")[0]
		gut.p("%s (%s, %.1f s): %s" % [npc.name, turn.mood, turn.duration_sec, turn.speech])
		assert_false(turn.fallback, "%s: %s" % [npc.name, turn.error])
		var mentioned := relationship_names(npc, world).filter(func(name: String) -> bool:
			return turn.speech.to_lower().contains(name.to_lower()))
		assert_false(mentioned.is_empty(), "%s mentions at least one relationship" % npc.name)


## The words a reply may use to name one of [param npc]'s relationships: each
## related NPC's first and last name, and each related faction's name without
## its leading "The".
static func relationship_names(npc: Dictionary, world: Node) -> Array:
	var names := []
	for other_id in npc.relationships.get("npcs", {}):
		names.append_array(str(world.get_npc(other_id).name).split(" ", false))
	for faction_id in npc.relationships.get("factions", {}):
		names.append(str(world.get_faction(faction_id).name).trim_prefix("The "))
	return names
