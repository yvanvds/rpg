extends GutTest
## End-to-end: the quest log as the Brass & Vellum Journal
## (scenes/ui/quest_log_screen.tscn; docs/DESIGN.md, "Quests") in the
## village (scenes/world/village.tscn), with a FakeAiProvider.
##
## - A BvWindow "Journal" with BvTabs: "Active" with its count and
##   "Completed"; switching tabs (also with the arrow keys) swaps the lists.
## - Each quest is a BvList row (title, giver and village, objectives done);
##   the selected one is on a BvParchment: "Given by <NPC>", the
##   description, the objectives (a done one struck through and crossed in
##   its box) and the reward line, and no buttons.
## - With no quests, each tab says so in words.
## - Accepting Marta's quest in a conversation and walking to the forest
##   edge, then opening the journal with J, shows that objective struck.
##
## Run with a display (xvfb-run at 1920×1080, not --headless) to also save
## a screenshot to user://screenshots/journal_quest.png. Saves go to a
## test-only folder.

const SCENE := preload("res://scenes/world/village.tscn")
const Keys := preload("res://tests/ui_keys.gd")
const TEST_ROOT := "user://test_saves/journal_village"
const TIMEOUT := 30.0
const MARTA_QUEST := {
	"type": "offer_quest",
	"title": "Glowcaps for the stew",
	"description": "Fetch three glowcaps from the standing stones for my harvest stew.",
	"objectives": [
		{"type": "fetch", "item_id": "glowcap", "count": 3},
		{"type": "visit", "place_id": "forest_edge"},
	],
	"reward": {"item_id": "glowcap_stew", "count": 2},
}

var _saves: Node
var _clock: Node
var _saved := {}
var _fake: FakeAiProvider
var _village: Village
var _player: Player
var _conversation: Conversation
var _log: QuestLog
var _journal: QuestLogScreen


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
	_fake = FakeAiProvider.new()
	add_child(_fake)
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_conversation = _village.conversation
	_conversation.provider = _fake
	_log = _village.quest_log
	_journal = _village.quest_log_screen
	if not _village.is_navigation_ready():
		await wait_for_signal(_village.navigation_ready, TIMEOUT, "navigation mesh baked")


func after_all() -> void:
	_conversation.close()
	_journal.close()
	_village.free()
	_saves.delete_slot()
	_saves.new_game()
	_saves.root_dir = _saved.root
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused
	_fake.free()
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, false)


func before_each() -> void:
	_conversation.close()
	_journal.close()
	_fake.replies.clear()
	_log.clear()
	_player.inventory.clear()
	var marta := _npc("marta")
	var stew := marta.inventory.count_of("glowcap_stew")
	if stew < 2:
		marta.inventory.add(Item.from_data(_world(), "glowcap_stew"), 2 - stew)
	_player.global_position = _village.player_spawn.global_position
	_player.velocity = Vector3.ZERO
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, true)
	await wait_physics_frames(2)


func _world() -> Node:
	return get_tree().root.get_node("WorldData")


func _npc(id: String) -> Npc:
	return _village.get_node("Npcs").get_npc(id)


## Offers and accepts [param proposal] from [param npc_id]; returns the
## quest.
func _take(npc_id: String, proposal: Dictionary) -> Quest:
	var quest := _log.offer(npc_id, proposal)
	assert_not_null(quest, "%s's offer is valid: %s" % [npc_id, _log.check_offer(npc_id, proposal)])
	_log.accept(quest.id)
	assert_eq(quest.state, Quest.ACTIVE)
	return quest


func _crafted_quest(title: String, place_id: String) -> Dictionary:
	return {
		"type": "offer_quest",
		"title": title,
		"description": "Look in at %s for me." % place_id,
		"objectives": [{"type": "visit", "place_id": place_id}],
		"reward": {"crafted": {"base_type": "trinket", "name": "Warden's token", "description": "A carved acorn.",
				"tint": "#88aa66", "stats": {"luck": 5}}},
	}


func _send_action(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await wait_process_frames(2)
	event = InputEventAction.new()
	event.action = action
	event.pressed = false
	Input.parse_input_event(event)
	await wait_process_frames(1)


func _shot(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var gut_layers := get_tree().root.find_children("GutLayer", "CanvasLayer", true, false)
	for layer: CanvasLayer in gut_layers:
		layer.visible = false
	await wait_process_frames(3)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/journal_%s.png" % file
	get_viewport().get_texture().get_image().save_png(path)
	for layer: CanvasLayer in gut_layers:
		layer.visible = true
	gut.p("screenshot: %s" % ProjectSettings.globalize_path(path))


func test_the_active_count_matches_and_switching_tabs_swaps_the_lists() -> void:
	_take("marta", MARTA_QUEST)
	_take("brannoc", _crafted_quest("A look at the mill", "forest_edge"))
	var done := _take("elowen", _crafted_quest("The square at dawn", "forest_edge"))
	_log.visit("forest_edge")
	assert_eq(_log.complete("elowen", done.id), done, "Elowen's quest is turned in")

	assert_true(_journal.open(), "the journal opens")
	var window := _journal.get_bv_window()
	assert_true(window is BvWindow and window.is_visible_in_tree(), "a BvWindow")
	assert_eq(window.title, "Journal")
	await wait_process_frames(2)
	assert_almost_eq(window.get_global_rect().get_center(), window.get_viewport_rect().get_center(), Vector2(2, 2),
			"in the middle of the screen")
	var tabs := _journal.get_tabs()
	assert_eq(tabs.get_tabs().map(func(tab: Button) -> String: return tab.text), ["ACTIVE 2", "COMPLETED"])
	assert_eq(_log.quests_in(Quest.ACTIVE).size(), 2)
	assert_eq(_journal.current_tab(), QuestLogScreen.ACTIVE, "it opens on Active")
	var active := _journal.get_rows(QuestLogScreen.ACTIVE)
	assert_eq(active.map(func(row: BvListRow) -> String: return row.title), ["Glowcaps for the stew", "A look at the mill"])
	assert_eq(active[0].meta, "Marta Hollyhock · Mossbrook", "giver and place")
	assert_eq(active[0].aside, "1/2", "the forest edge was visited")
	assert_eq(active[1].aside, "1/1")
	assert_true(_journal.get_list(QuestLogScreen.ACTIVE).is_visible_in_tree())
	assert_false(_journal.get_list(QuestLogScreen.COMPLETED).is_visible_in_tree())
	assert_true(active[0].has_focus(), "the first quest has the focus")

	# The right arrow on a row goes to the Completed tab.
	Keys.press(get_viewport(), KEY_RIGHT)
	await wait_process_frames(1)
	assert_eq(_journal.current_tab(), QuestLogScreen.COMPLETED)
	assert_false(_journal.get_list(QuestLogScreen.ACTIVE).is_visible_in_tree(), "the lists swap")
	assert_true(_journal.get_list(QuestLogScreen.COMPLETED).is_visible_in_tree())
	var completed := _journal.get_rows()
	assert_eq(completed.size(), 1)
	assert_eq(completed[0].title, "The square at dawn")
	assert_true(completed[0].has_focus())
	assert_eq(_journal.get_selected_quest(), done, "the parchment follows the tab")
	assert_eq(_journal.get_reward_label().text, "Reward: Warden's token (received)")

	# And back with the left arrow; the selection is kept.
	Keys.press(get_viewport(), KEY_DOWN)  # Clamped: one row.
	Keys.press(get_viewport(), KEY_LEFT)
	await wait_process_frames(1)
	assert_eq(_journal.current_tab(), QuestLogScreen.ACTIVE)
	assert_eq(_journal.get_selected_quest().title, "Glowcaps for the stew")

	# Accepting another quest while it is open updates the count.
	_take("fizzwick", _crafted_quest("Gears for Fizzwick", "forest_edge"))
	assert_eq(tabs.get_tabs()[0].text, "ACTIVE 3")
	assert_eq(_journal.get_rows(QuestLogScreen.ACTIVE).size(), 3)
	_journal.close()
	assert_true(_player.controls_enabled, "closing gives the controls back")


func test_the_selected_quest_is_on_a_parchment_with_its_giver_and_a_struck_objective() -> void:
	var quest := _take("marta", MARTA_QUEST)
	_take("brannoc", _crafted_quest("A look at the mill", "forest_edge"))
	_log.visit("forest_edge")
	assert_true(quest.objectives[1].done)

	await _send_action(&"quest_log")
	assert_true(_journal.is_open(), "J opens the journal")
	await wait_process_frames(2)
	var page := _journal.get_parchment()
	assert_true(page.is_visible_in_tree(), "the parchment shows")
	assert_eq(_journal.get_selected_quest(), quest, "the first quest is selected")
	assert_eq(page.title, "Glowcaps for the stew")
	assert_eq(page.meta, "Given by Marta Hollyhock")
	assert_eq(page.text, MARTA_QUEST.description)
	var objectives := page.get_objectives()
	assert_eq(objectives.size(), 2)
	assert_eq(objectives[0].text, "Bring 3 × Glowcap to Marta Hollyhock (0/3 in your pack)")
	assert_false(objectives[0].is_struck() or objectives[0].is_crossed(), "the fetch is still to do")
	assert_eq(objectives[1].text, "Go to the forest edge")
	assert_true(objectives[1].is_struck(), "the visit is struck through")
	assert_true(objectives[1].is_crossed(), "and crossed in its box")
	assert_true(objectives[1].get_strike().is_visible_in_tree())
	assert_eq(_journal.get_reward_label().text, "Reward: 2 × Glowcap stew")
	assert_true(page.is_ancestor_of(_journal.get_reward_label()))
	assert_eq(page.find_children("*", "BaseButton", true, false).size(), 0, "no buttons on the parchment")
	assert_string_contains(_journal.get_text(), "[x] Go to the forest edge")

	# Down selects the next quest; its page replaces the first.
	Keys.press(get_viewport(), KEY_DOWN)
	await wait_process_frames(1)
	assert_eq(page.title, "A look at the mill")
	assert_eq(page.meta, "Given by Brannoc Ironvein")
	assert_eq(page.get_objectives().size(), 1)
	assert_true(page.get_objectives()[0].done)

	# A click selects too.
	var first := _journal.get_rows()[0]
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	first.gui_input.emit(click)
	assert_eq(page.title, "Glowcaps for the stew")

	# The pack changing moves the fetch on while it is open.
	_player.inventory.add(Item.from_data(_world(), "glowcap"), 2)
	assert_eq(page.get_objectives()[0].text, "Bring 3 × Glowcap to Marta Hollyhock (2/3 in your pack)")
	await _send_action(&"quest_log")
	assert_false(_journal.is_open(), "J closes it")


func test_with_no_quests_each_tab_says_so() -> void:
	assert_true(_journal.open())
	assert_eq(_journal.get_tabs().get_tabs()[0].text, "ACTIVE 0")
	assert_true(_journal.get_empty_label().is_visible_in_tree(), "the empty state shows")
	assert_eq(_journal.get_empty_label().text, "No quests yet. Talk to the villagers — someone may need a hand.")
	assert_true(_journal.get_rows().is_empty())
	assert_false(_journal.get_parchment().visible, "no parchment")
	assert_true(_journal.get_tabs().get_tabs()[0].has_focus(), "the tab has the focus")
	_journal.select_tab(QuestLogScreen.COMPLETED)
	assert_true(_journal.get_empty_label().is_visible_in_tree())
	assert_eq(_journal.get_empty_label().text, QuestLogScreen.EMPTY_TEXT)
	_journal.close()

	# Under way but nothing done: Completed says that.
	_take("marta", MARTA_QUEST)
	assert_true(_journal.open())
	assert_false(_journal.get_empty_label().visible)
	_journal.select_tab(QuestLogScreen.COMPLETED)
	assert_eq(_journal.get_empty_label().text, QuestLogScreen.NO_COMPLETED_TEXT)
	assert_false(_journal.get_parchment().visible)
	_journal.close()


## The screenshot for the PR: Marta's quest accepted in a conversation, the
## forest edge visited, then the journal (J) with it selected.
func test_accept_a_quest_do_an_objective_and_read_it_in_the_journal() -> void:
	# Only this test's toasts in the screenshot.
	for node in _player.hud.find_children("*", "", true, false):
		if node is BvToasts:
			for toast in node.get_toasts():
				node.dismiss(toast)
	var marta := _npc("marta")
	_player.global_position = marta.global_position + Vector3(0.0, 0.5, 1.5)
	_player.velocity = Vector3.ZERO
	await wait_physics_frames(2)
	assert_true(_conversation.open(marta, _player), "the conversation with Marta opens")
	_fake.replies.append({"text": JSON.stringify({"speech": "Glowcaps, love. Three of them, from the stones.",
			"mood": "happy", "actions": [MARTA_QUEST]}), "delay_sec": 0.1})
	watch_signals(_conversation)
	_conversation.send_message("Is there anything I can help you with?")
	await wait_for_signal(_conversation.turn_finished, TIMEOUT, "the reply")
	assert_true(_conversation.is_quest_card_shown(), "the quest card shows")
	var accept: Button = _conversation.get_node("%AcceptButton")
	accept.pressed.emit()
	await wait_process_frames(1)
	var quest := _log.get_quest("marta_1")
	assert_eq(quest.state, Quest.ACTIVE, "accepted")
	_conversation.close()

	_player.global_position = _village.get_place_position("forest_edge") + Vector3(2.0, 1.0, 0.0)
	_player.velocity = Vector3.ZERO
	await wait_seconds(0.6)
	assert_true(quest.objectives[1].done, "reached the forest edge")

	await wait_physics_frames(2)
	await _send_action(&"quest_log")
	assert_true(_journal.is_open(), "J opens the journal")
	assert_true(_journal.select_quest(quest.id))
	await wait_process_frames(3)
	var objectives := _journal.get_parchment().get_objectives()
	assert_false(objectives[0].is_struck())
	assert_true(objectives[1].is_struck() and objectives[1].is_crossed(), "the visit is struck through")
	gut.p("---- journal ----\n%s" % _journal.get_text())
	await _shot("quest")
	await _send_action(&"quest_log")
	assert_false(_journal.is_open())
