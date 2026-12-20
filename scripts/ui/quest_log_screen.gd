class_name QuestLogScreen
extends CanvasLayer
## The quest log (scenes/ui/quest_log_screen.tscn): the player's quests
## (docs/DESIGN.md, "Quests"), as a Brass & Vellum window (BvWindow
## "Journal").
##
## BvTabs under the title bar: "Active" (with its count) and "Completed"
## (completed and failed quests). Each tab is a BvList of its quests: the
## title, the giver and their village in italics, and the objectives done
## ("1/2"). Beside the list a BvParchment shows the selected quest: its
## title, "Given by <NPC>", the description, the objectives (a done one is
## struck through in wax red and crossed in its box) and the reward line.
## Up and down move the selection; left and right (keys or d-pad) and the
## shoulder buttons switch tabs. A tab with no quests says so in words.
##
## The quest_log action (J) opens and closes it anywhere the player has
## their controls; Esc and the close knob close it too. Offers not yet
## answered are not listed: they wait in the conversation with their giver.

signal opened
signal closed

const TITLE := "Journal"
## The tabs.
const ACTIVE := 0
const COMPLETED := 1
const EMPTY_TEXT := "No quests yet. Talk to the villagers — someone may need a hand."
const NO_ACTIVE_TEXT := "No quests under way. Talk to the villagers — someone may need a hand."
const NO_COMPLETED_TEXT := "No quests completed yet."
## The list column, and the width of the parchment beside it.
const LIST_SIZE := Vector2(380, 440)
const DETAIL_WIDTH := 380

## The world data names come from; null uses the WorldData autoload.
var world: Node
var player: Player
var quest_log: QuestLog

var _mouse_mode_before := Input.MOUSE_MODE_VISIBLE
var _window: BvWindow
var _tabs: BvTabs
## Per tab: its list, its empty-state label and its quests in list order.
var _lists: Array[BvList] = []
var _empty_labels: Array[Label] = []
var _quests: Array[Array] = [[], []]
var _parchment: BvParchment
var _reward: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_window = BvWindow.create(TITLE)
	_window.name = "Window"
	_window.hide()
	_window.closed.connect(_on_window_closed)
	add_child(_window)

	var content := HBoxContainer.new()
	content.name = "Content"
	_window.body.add_child(content)
	_tabs = BvTabs.new()
	_tabs.name = "Tabs"
	for tab in [ACTIVE, COMPLETED]:
		var tab_name := "Active" if tab == ACTIVE else "Completed"
		var panel := VBoxContainer.new()
		panel.name = tab_name + "Quests"
		panel.custom_minimum_size = LIST_SIZE
		content.add_child(panel)
		var empty := Label.new()
		empty.name = "EmptyLabel"
		empty.theme_type_variation = UiTokens.TYPE_FLAVOR
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.hide()
		panel.add_child(empty)
		_empty_labels.append(empty)
		var scroll := ScrollContainer.new()
		scroll.name = "Scroll"
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		panel.add_child(scroll)
		var list := BvList.new()
		list.name = "List"
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.selection_changed.connect(_show_quest.bind(tab))
		list.activated.connect(_show_quest.bind(tab))
		scroll.add_child(list)
		_lists.append(list)
		_tabs.add_tab(tab_name, panel, 0 if tab == ACTIVE else -1)
	_tabs.tab_changed.connect(_on_tab_changed)
	_window.set_tabs(_tabs)

	# The page scrolls when it is long, so the window keeps its size. The
	# scroll clips, so a margin leaves room for the page's drop shadow.
	var detail := ScrollContainer.new()
	detail.name = "Detail"
	detail.custom_minimum_size = Vector2(DETAIL_WIDTH + 2 * UiTokens.SPACE_5, LIST_SIZE.y)
	detail.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(detail)
	var room := MarginContainer.new()
	room.name = "ShadowRoom"
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: StringName in [&"margin_left", &"margin_right"]:
		room.add_theme_constant_override(side, UiTokens.SPACE_5)
	room.add_theme_constant_override(&"margin_top", 0)
	room.add_theme_constant_override(&"margin_bottom", UiTokens.SPACE_7)
	detail.add_child(room)
	_parchment = BvParchment.new()
	_parchment.name = "Parchment"
	_parchment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_parchment.hide()
	room.add_child(_parchment)
	var divider := BvDivider.new()
	divider.name = "RewardDivider"
	_parchment.add_footer(divider)
	_reward = Label.new()
	_reward.name = "Reward"
	_reward.theme_type_variation = UiTokens.TYPE_PARCHMENT_BODY
	_reward.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_parchment.add_footer(_reward)


## Shows [param the_log]'s quests to [param the_player].
func setup(the_player: Player, the_log: QuestLog) -> void:
	player = the_player
	quest_log = the_log
	quest_log.changed.connect(_on_changed)


func is_open() -> bool:
	return _window.visible


## Opens the journal; it takes the player's controls. It opens on the
## Active tab, or on Completed when nothing is under way but something is
## done, with the first quest selected. Returns false (and does nothing)
## when it is open already or the player has no controls (in a
## conversation, say).
func open() -> bool:
	if is_open() or player == null or not player.controls_enabled:
		return false
	player.set_controls_enabled(false)
	_mouse_mode_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for list in _lists:
		list.clear()
	refresh()
	_tabs.select(COMPLETED if _quests[ACTIVE].is_empty() and not _quests[COMPLETED].is_empty() else ACTIVE)
	_show_current()
	_centre_window()
	_window.open()
	_focus_tab_content()
	opened.emit()
	return true


## Closes the journal (as the close knob and Esc do).
func close() -> void:
	if is_open():
		_window.close()


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


## Rebuilds the lists from the log, keeping each tab's selected quest.
func refresh() -> void:
	if quest_log == null:
		return
	var done: Array[Quest] = quest_log.quests_in(Quest.COMPLETED)
	done.append_array(quest_log.quests_in(Quest.FAILED))
	_fill(ACTIVE, quest_log.quests_in(Quest.ACTIVE))
	_fill(COMPLETED, done)
	_tabs.set_count(ACTIVE, _quests[ACTIVE].size())
	var nothing := _quests[ACTIVE].is_empty() and _quests[COMPLETED].is_empty()
	_empty_labels[ACTIVE].text = EMPTY_TEXT if nothing else NO_ACTIVE_TEXT
	_empty_labels[COMPLETED].text = EMPTY_TEXT if nothing else NO_COMPLETED_TEXT
	_show_current()


## The tabs (Active, Completed).
func get_tabs() -> BvTabs:
	return _tabs


## The selected tab: [constant ACTIVE] or [constant COMPLETED].
func current_tab() -> int:
	return _tabs.current


## Selects tab [param tab] ([constant ACTIVE] or [constant COMPLETED]);
## with [param focus] its selected quest (or, with none, the tab) takes the
## focus.
func select_tab(tab: int, focus := false) -> void:
	_tabs.select(tab)
	_show_current()
	if focus:
		_focus_tab_content()


## Tab [param tab]'s quest list.
func get_list(tab: int) -> BvList:
	return _lists[tab]


## The rows of tab [param tab] (-1: the selected tab), one per quest.
func get_rows(tab := -1) -> Array[BvListRow]:
	return _lists[_tab_or_current(tab)].get_rows()


## Tab [param tab]'s quests (-1: the selected tab), in list order.
func get_quests(tab := -1) -> Array[Quest]:
	var result: Array[Quest] = []
	result.assign(_quests[_tab_or_current(tab)])
	return result


## The label that says tab [param tab] (-1: the selected tab) has no quests.
func get_empty_label(tab := -1) -> Label:
	return _empty_labels[_tab_or_current(tab)]


## The page of the selected quest (hidden when there is none).
func get_parchment() -> BvParchment:
	return _parchment


## The reward line on the parchment.
func get_reward_label() -> Label:
	return _reward


## The quest on the parchment, or null.
func get_selected_quest() -> Quest:
	var tab := _tabs.current
	var index := _lists[tab].selected
	return _quests[tab][index] if index >= 0 and index < _quests[tab].size() else null


## Selects the quest [param quest_id], on its tab. Returns false when the
## journal does not list it.
func select_quest(quest_id: String) -> bool:
	for tab in [ACTIVE, COMPLETED]:
		for i in _quests[tab].size():
			if _quests[tab][i].id == quest_id:
				_tabs.select(tab)
				_lists[tab].select(i, is_open())
				_show_current()
				return true
	return false


func get_bv_window() -> BvWindow:
	return _window


## The journal as text, for tests and the debug console: the selected tab's
## rows ("title — giver · village — 1/2") or its empty state, then the
## parchment, with "[x]" before a done objective and "[ ]" before one to do.
func get_text() -> String:
	var lines := PackedStringArray()
	var tab := _tabs.current
	if _empty_labels[tab].visible:
		lines.append(_empty_labels[tab].text)
	for row in get_rows():
		lines.append(" — ".join(PackedStringArray([row.title, row.meta, row.aside])))
	if _parchment.visible:
		lines.append_array([_parchment.title, _parchment.meta, _parchment.text])
		for objective in _parchment.get_objectives():
			lines.append("%s %s" % ["[x]" if objective.done else "[ ]", objective.text])
		lines.append(_reward.text)
	return "\n".join(lines)


## How [param objective] reads on the parchment: "Bring 3 × Glowcap to
## Marta Hollyhock (2/3 in your pack)" while a fetch is under way, else
## Quest.objective_text ("Go to the forest edge").
static func objective_line(objective: Dictionary, world_data: Object) -> String:
	var text := Quest.objective_text(objective, world_data)
	if objective.type == Quest.FETCH and not objective.done:
		return text + " (%d/%d in your pack)" % [int(objective.get("progress", 0)), int(objective.count)]
	return text


## "Reward: 2 × Glowcap stew", with "(received)" once the quest is turned
## in and "(not earned)" when it failed. An order (Quest.is_order) and a penance
## have none.
static func reward_line(quest: Quest) -> String:
	if quest.is_order():
		return "Fulfilled" if quest.state == Quest.COMPLETED else "No reward: this is an order"
	if quest.is_penance():
		return "Your penance is done" if quest.state == Quest.COMPLETED else "No reward: this is a penance"
	var line := "Reward: %s" % quest.reward_text()
	if quest.state == Quest.COMPLETED:
		return line + " (received)"
	if quest.state == Quest.FAILED:
		return line + " (not earned)"
	return line


## The list row's aside: the objectives done of all ("1/2"), or "Failed".
static func progress_text(quest: Quest) -> String:
	if quest.state == Quest.FAILED:
		return "Failed"
	var done := quest.objectives.filter(func(o: Dictionary) -> bool: return o.get("done", false)).size()
	return "%d/%d" % [done, quest.objectives.size()]


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
		return
	var step := 0
	if event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_LEFT_SHOULDER:
			step = -1
		elif event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			step = 1
	elif _row_has_focus():
		if event.is_action_pressed(&"ui_left", true):
			step = -1
		elif event.is_action_pressed(&"ui_right", true):
			step = 1
	if step != 0:
		select_tab(posmod(_tabs.current + step, _tabs.tab_count()), true)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"quest_log"):
		return
	if is_open():
		close()
		get_viewport().set_input_as_handled()
	elif player != null and player.controls_enabled:
		open()
		get_viewport().set_input_as_handled()


## Fills tab [param tab]'s list with [param quests], keeping its selected
## quest when it is still there.
func _fill(tab: int, quests: Array[Quest]) -> void:
	var list := _lists[tab]
	var before: Quest = _quests[tab][list.selected] if list.selected >= 0 and list.selected < _quests[tab].size() else null
	var had_focus := _row_has_focus(tab)
	list.clear()
	_quests[tab] = quests
	_empty_labels[tab].visible = quests.is_empty()
	for quest in quests:
		var row := list.add_row(quest.title, _meta(quest), progress_text(quest))
		row.name = "Quest_%s" % quest.id
		row.accessibility_name = quest.title
	if not quests.is_empty():
		list.select(maxi(quests.find(before), 0), had_focus)


## "Marta Hollyhock · Mossbrook": the giver, or who gave the order, and their
## village.
func _meta(quest: Quest) -> String:
	var npc: Dictionary = _world().get_npc(quest.giver)
	var giver := WorldEvents.sentence_start(quest.ordered_by) if quest.is_order() else NpcPromptBuilder.npc_display_name(npc)
	var village := str(_world().village_of(npc).get("name", ""))
	return giver if village == "" else "%s · %s" % [giver, village]


func _show_current() -> void:
	_show_quest(_lists[_tabs.current].selected, _tabs.current)


## Shows quest [param index] of tab [param tab] on the parchment, when
## that tab is the selected one (-1: none).
func _show_quest(index: int, tab: int) -> void:
	if tab != _tabs.current:
		return
	if index < 0 or index >= _quests[tab].size():
		_parchment.hide()
		return
	var quest: Quest = _quests[tab][index]
	_parchment.title = quest.title
	_parchment.meta = "By order of %s" % quest.ordered_by if quest.is_order() \
			else "Given by %s" % NpcPromptBuilder.npc_display_name(_world().get_npc(quest.giver))
	_parchment.text = quest.description
	var objectives := []
	for objective in quest.objectives:
		objectives.append({"text": objective_line(objective, _world()), "done": objective.get("done", false)})
	_parchment.set_objectives(objectives)
	_reward.text = reward_line(quest)
	_parchment.show()


func _on_tab_changed(_index: int) -> void:
	_show_current()


## Gives the focus to the selected tab's selected quest, or to the tab when
## it has none.
func _focus_tab_content() -> void:
	var list := _lists[_tabs.current]
	if list.get_rows().is_empty():
		_tabs.get_tabs()[_tabs.current].grab_focus()
	else:
		list.select(maxi(list.selected, 0), true)


## Whether a row of tab [param tab]'s list (-1: the selected tab's) has the
## focus.
func _row_has_focus(tab := -1) -> bool:
	return _lists[_tab_or_current(tab)].get_rows().any(func(row: BvListRow) -> bool: return row.has_focus())


func _tab_or_current(tab: int) -> int:
	return _tabs.current if tab < 0 else tab


func _on_window_closed() -> void:
	if is_instance_valid(player):
		player.set_controls_enabled(true)
		Input.mouse_mode = _mouse_mode_before
	closed.emit()


func _on_changed() -> void:
	if is_open():
		refresh()


## Puts the window, at its content's size, in the middle of the screen.
func _centre_window() -> void:
	_window.reset_size()
	var screen := _window.get_viewport_rect().size
	_window.position = ((screen - _window.get_combined_minimum_size()) * 0.5).floor()


func _world() -> Node:
	return world if world != null else get_node("/root/WorldData")
