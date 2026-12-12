class_name QuestLogScreen
extends CanvasLayer
## The quest log (scenes/ui/quest_log_screen.tscn): the player's quests
## (docs/DESIGN.md, "Quests").
##
## The quest_log action (J) opens and closes it anywhere the player has
## their controls; Esc closes it too. Active quests come first, then
## completed (and failed) ones, each with who gave it, its description, its
## objectives with their progress (done ones in green), and the reward. Offers not yet answered
## are not listed: they wait in the conversation with their giver.

signal opened
signal closed

## What an objective line starts with (the default font has no check
## marks).
const MARK := "•"

## The world data names come from; null uses the WorldData autoload.
var world: Node
var player: Player
var quest_log: QuestLog

var _mouse_mode_before := Input.MOUSE_MODE_VISIBLE

@onready var _panel: Control = %Panel
@onready var _title: Label = %TitleLabel
@onready var _list: VBoxContainer = %List
@onready var _empty_label: Label = %EmptyLabel


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel.hide()


## Shows [param the_log]'s quests to [param the_player].
func setup(the_player: Player, the_log: QuestLog) -> void:
	player = the_player
	quest_log = the_log
	quest_log.changed.connect(_on_changed)


func is_open() -> bool:
	return _panel.visible


## Opens the log; it takes the player's controls. Returns false (and does
## nothing) when it is open already or the player has no controls (in a
## conversation, say).
func open() -> bool:
	if is_open() or player == null or not player.controls_enabled:
		return false
	player.set_controls_enabled(false)
	_mouse_mode_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh()
	_panel.show()
	opened.emit()
	return true


func close() -> void:
	if not is_open():
		return
	_panel.hide()
	if is_instance_valid(player):
		player.set_controls_enabled(true)
		Input.mouse_mode = _mouse_mode_before
	closed.emit()


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


## Rebuilds the list from the log.
func refresh() -> void:
	for child in _list.get_children():
		child.free()
	if quest_log == null:
		return
	var shown: Array[Quest] = quest_log.quests_in(Quest.ACTIVE)
	shown.append_array(quest_log.quests_in(Quest.COMPLETED))
	shown.append_array(quest_log.quests_in(Quest.FAILED))
	var active := quest_log.quests_in(Quest.ACTIVE).size()
	_title.text = "Quests (%d active)" % active if not shown.is_empty() else "Quests"
	_empty_label.visible = shown.is_empty()
	for quest in shown:
		_list.add_child(_make_row(quest))


## The rows, one per quest shown, active first.
func get_rows() -> Array[Node]:
	return _list.get_children()


## The text of every row, for tests and the debug console.
func get_text() -> String:
	var lines := PackedStringArray()
	for row in get_rows():
		for label in row.find_children("*", "Label", true, false):
			lines.append(label.text)
	return "\n".join(lines)


## How [param objective] reads in the log: "• Bring 3 × Glowcap to Marta
## Hollyhock (2/3 in your pack)", "• Go to the forest edge (done)".
static func objective_line(objective: Dictionary, world_data: Object) -> String:
	var text := "%s %s" % [MARK, Quest.objective_text(objective, world_data)]
	if objective.done:
		return text + " (done)"
	if objective.type == Quest.FETCH:
		return text + " (%d/%d in your pack)" % [int(objective.get("progress", 0)), int(objective.count)]
	return text


func _input(event: InputEvent) -> void:
	if is_open() and event.is_action_pressed(&"ui_cancel"):
		close()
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


func _make_row(quest: Quest) -> Control:
	var row := VBoxContainer.new()
	row.name = "Quest_%s" % quest.id
	row.add_theme_constant_override(&"separation", 2)
	var title := Label.new()
	title.name = "Title"
	title.text = quest.title if quest.state == Quest.ACTIVE else "%s (%s)" % [quest.title, quest.state]
	title.add_theme_font_size_override(&"font_size", 20)
	title.add_theme_color_override(&"font_color",
			Color(1, 0.92, 0.75) if quest.state == Quest.ACTIVE else Color(0.72, 0.68, 0.6))
	row.add_child(title)
	row.add_child(_label("Giver", "From %s" % NpcPromptBuilder.npc_display_name(_world().get_npc(quest.giver)),
			Color(0.8, 0.76, 0.68)))
	var description := _label("Description", quest.description, Color(0.9, 0.87, 0.8))
	row.add_child(description)
	for i in quest.objectives.size():
		var objective := quest.objectives[i]
		row.add_child(_label("Objective%d" % (i + 1), objective_line(objective, _world()),
				Color(0.6, 0.85, 0.55) if objective.done else Color(0.95, 0.93, 0.88)))
	row.add_child(_label("Reward", "Reward: %s%s" % [quest.reward_text(),
			" (received)" if quest.state == Quest.COMPLETED else ""], Color(1, 0.85, 0.5)))
	return row


static func _label(node_name: String, text: String, colour: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override(&"font_size", 16)
	label.add_theme_color_override(&"font_color", colour)
	return label


func _on_changed() -> void:
	if is_open():
		refresh()


func _world() -> Node:
	return world if world != null else get_node("/root/WorldData")
