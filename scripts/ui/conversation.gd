class_name Conversation
extends CanvasLayer
## The conversation UI (scenes/ui/conversation.tscn): free-text talk with an
## NPC in the world (docs/DESIGN.md, "Conversation").
##
## [method open] starts a conversation with an Npc: the NPC stops and faces
## the player, the player's controls are taken away and the mouse is freed,
## and the game clock is paused (the world goes on around the player: other
## NPCs keep idling, but nobody's schedule moves on). The panel shows the
## NPC's name and mood, the transcript and a text input. Enter sends what the
## player typed to the NPC's NpcBrain; Esc closes.
##
## Each message is one NPC turn: "<name> is thinking…" shows while the AI
## works, and the reply's speech appears as it streams in (when the provider
## streams), while the NPC plays its talk gesture. The NPC's accepted actions
## are applied through the action registry with the village's world hooks:
## a walk_to sets a goal the NPC walks to once the conversation is over, and
## a give_item moves the items into the player's pack at once, with a line
## in the transcript ("Marta Hollyhock gives you 2 × Bread.").
## Rejected actions only go to the debug console.
##
## Quests (docs/DESIGN.md, "Quests") come out of the talk: an accepted
## offer_quest shows a quest card above the input, with the title, the
## description, the objectives, the reward, and Accept and Decline. The
## player may also agree in words: the NPC's accept_quest accepts it. Talking
## to an NPC hands over what active quests have the player bring to it
## (QuestLog.hand_over), when the conversation opens and after each turn,
## and the NPC's complete_objective and complete_quest move quests on and
## give the reward; each with a line in the transcript.
##
## If the reply cannot be used
## (provider error, timeout), the NPC's fallback line is shown and the
## message is put back in the input, so Enter tries again.
##
## The conversation ends when the player closes it, when the NPC proposes
## end_conversation (the panel then closes by itself after
## [member end_delay_sec]), or when the NPC stops talking for another reason.
## The NPC then goes back to its schedule.
##
## The brain lives as long as one conversation: within it the NPC sees the
## last exchanges (NpcBrain.history). Across conversations it remembers the
## player through its NpcMemory (Npc.memory): every exchange is added to it,
## and the remember action and the reply's attitude_delta change it. When a
## conversation closes and the memory has grown past its threshold, it is
## compacted in the background (a fast-tier call), never while talking.

## Emitted when a conversation with [param npc] starts.
signal opened(npc: Npc)
## Emitted when the conversation with [param npc] is over.
signal closed(npc: Npc)
## Emitted when an NPC turn is done and shown.
signal turn_finished(turn: NpcTurnResult)
## Emitted while a reply streams in, each time more of its speech is shown.
signal speech_streamed(speech_so_far: String)
## Emitted when the quest card shows [param quest], an offer.
signal quest_card_shown(quest: Quest)
## Emitted when the player answers the offer [param quest] on the card.
signal quest_answered(quest: Quest, accepted: bool)
## Emitted when, after a conversation closed, [param npc]'s memory starts
## compacting in the background (see NpcMemory.compacted for the end).
signal memory_compaction_started(npc: Npc)

## The village holds one Conversation in this group; NpcInteractable looks
## there.
const GROUP := &"conversation"

## How long the panel stays up after the NPC ends the conversation, in
## seconds, so its last words can be read.
@export var end_delay_sec := 3.0
## How far the camera swings round the player when a conversation opens, in
## degrees, so the NPC is not hidden behind the player's head.
@export var camera_turn_deg := 30.0

## The AI provider the NPCs think with; null uses the `AI` autoload's.
var provider: AiProvider
## Per-turn AI timeout in seconds; 0 or less uses the provider's default.
var timeout_sec := 0.0
## The world data the NPCs' context comes from; null uses the `WorldData`
## autoload.
var world: Node
## The clock to pause; null uses the `GameClock` autoload.
var clock: Node

## The NPC being talked to, or null when no conversation is open.
var npc: Npc
## The player talking.
var player: Player
## The NPC's side of this conversation.
var brain: NpcBrain
## True while an NPC turn is running.
var busy := false
## True once the NPC has ended the conversation.
var ended := false
## The player's quests (the village's QuestLog), or null where there are
## none.
var quest_log: QuestLog
## The offer on the quest card, or null when the card is hidden.
var offered_quest: Quest

## The transcript, one BBCode paragraph per line.
var _lines: PackedStringArray = []
## Index in _lines of the NPC line being streamed in, or -1.
var _live_line := -1
## Counts conversations, so a reply arriving after its conversation closed
## is dropped.
var _session := 0
var _clock_was_paused := false
var _mouse_mode_before := Input.MOUSE_MODE_VISIBLE

@onready var _panel: Control = %Panel
@onready var _name_label: Label = %NameLabel
@onready var _mood_label: Label = %MoodLabel
@onready var _transcript: RichTextLabel = %Transcript
@onready var _thinking_label: Label = %ThinkingLabel
@onready var _message_input: LineEdit = %MessageInput
@onready var _hint: Label = %HintLabel
@onready var _quest_card: Control = %QuestCard
@onready var _quest_title: Label = %QuestTitle
@onready var _quest_details: Label = %QuestDetails
@onready var _accept_button: Button = %AcceptButton
@onready var _decline_button: Button = %DeclineButton


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel.hide()
	_thinking_label.hide()
	_message_input.text_submitted.connect(func(text: String) -> void:
		_message_input.clear()
		send_message(text))
	_quest_card.hide()
	_accept_button.pressed.connect(accept_offer)
	_decline_button.pressed.connect(decline_offer)


## Whether a conversation is open.
func is_open() -> bool:
	return npc != null


## Starts a conversation between [param the_player] and [param the_npc].
## Returns false (and does nothing) when one is open already.
func open(the_npc: Npc, the_player: Player) -> bool:
	if is_open() or the_npc == null or the_player == null:
		return false
	_session += 1
	npc = the_npc
	player = the_player
	busy = false
	ended = false
	# The NpcSpawner's hooks (untyped: naming NpcSpawner here would make a
	# preload cycle through scenes/npc/npc.tscn).
	var hooks := npc.get_parent().get("world_hooks") as NpcWorldHooks
	brain = NpcBrain.new(npc.npc_id, _world(), _provider(), NpcActionRegistry.create_default(hooks, npc.memory),
			npc.memory)
	brain.inventory = npc.inventory
	# Duck-typed, for the same reason: VillageWorldHooks names NpcSpawner.
	quest_log = hooks.call("get_quest_log") as QuestLog if hooks != null and hooks.has_method("get_quest_log") \
			else null

	var the_clock := _clock()
	if the_clock != null:
		_clock_was_paused = the_clock.paused
		the_clock.paused = true
	player.set_controls_enabled(false)
	var to_npc := npc.global_position - player.global_position
	to_npc.y = 0.0
	if to_npc.length() > 0.01:
		player.look_toward(to_npc.normalized())
		player.camera_yaw = wrapf(player.camera_yaw + deg_to_rad(camera_turn_deg), -PI, PI)
		player.rotate_camera(Vector2.ZERO)
	npc.start_talk(player)
	_mouse_mode_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	_lines.clear()
	_live_line = -1
	_name_label.text = npc.display_name()
	_show_mood("neutral")
	_append("[i]You approach %s.[/i]" % _escape(npc.display_name()))
	_hint.text = "Enter: say it    Esc: leave"
	_thinking_label.hide()
	_message_input.editable = true
	_message_input.clear()
	_panel.show()
	_message_input.grab_focus()
	_hand_over()
	_show_offer()
	opened.emit(npc)
	return true


## Ends the conversation: the NPC goes back to its schedule (or walks where
## it agreed to go), the player gets the controls back and the clock runs
## again. A turn still running is dropped: its speech is not shown (its
## accepted actions still happen, and so do the remember and attitude
## changes; see NpcBrain.abandon_turn). Then the NPC's memory is compacted
## in the background if it needs it.
func close() -> void:
	if not is_open():
		return
	var the_npc := npc
	if busy and brain != null:
		brain.abandon_turn()
	_session += 1
	npc = null
	busy = false
	offered_quest = null
	_quest_card.hide()
	_panel.hide()
	_message_input.release_focus()
	if is_instance_valid(the_npc):
		the_npc.end_talk()
	if is_instance_valid(player):
		player.set_controls_enabled(true)
	var the_clock := _clock()
	if the_clock != null:
		the_clock.paused = _clock_was_paused
	Input.mouse_mode = _mouse_mode_before
	closed.emit(the_npc)
	_compact_memory(the_npc)


## Says [param text] to the NPC and shows the reply. Ignored when no
## conversation is open, while a turn is running, after the NPC ended the
## conversation, or when [param text] is blank.
func send_message(text: String) -> void:
	text = text.strip_edges()
	if not is_open() or busy or ended or text == "":
		return
	var session := _session
	brain.timeout_sec = timeout_sec
	busy = true
	_message_input.editable = false
	_update_card_buttons()
	_thinking_label.text = "%s is thinking…" % npc.display_name()
	_thinking_label.show()
	_append("[b]You:[/b] %s" % _escape(text))
	_live_line = -1

	var turn: NpcTurnResult = await brain.take_turn(text, _on_speech.bind(session))
	if session != _session:
		return  # Closed meanwhile.

	busy = false
	_thinking_label.hide()
	var line: String
	if turn.fallback:
		line = "[i]%s[/i]" % _escape(turn.speech)
	else:
		line = "[b]%s:[/b] %s" % [_escape(npc.display_name()), _escape(turn.speech)]
	if _live_line >= 0:
		_lines[_live_line] = line
		_render()
	else:
		_append(line)
		if not turn.fallback:
			npc.talk_gesture()
	_live_line = -1
	_show_mood(turn.mood)
	for action in turn.accepted:
		if action.type == "give_item":
			var count := NpcActionRegistry.item_count(action)
			var item_name := _world().item_name(action.item_id)
			_append("[i]%s gives you %s.[/i]" % [_escape(npc.display_name()),
					_escape(item_name if count == 1 else "%d × %s" % [count, item_name])])
		elif action.type == NpcActionRegistry.ACCEPT_QUEST:
			_on_accepted(_accepted_from_npc())
		elif action.type == NpcActionRegistry.COMPLETE_OBJECTIVE:
			var quest: Quest = quest_log.get_quest(str(action.quest_id)) if quest_log != null else null
			if quest != null:
				_append("[i]Quest \"%s\": you have talked with %s.[/i]" % [_escape(quest.title),
						_escape(npc.display_name())])
		elif action.type == NpcActionRegistry.COMPLETE_QUEST:
			var quest: Quest = quest_log.get_quest(str(action.quest_id)) if quest_log != null else null
			if quest != null:
				_append("[i]Quest complete: %s. %s gives you %s.[/i]" % [_escape(quest.title),
						_escape(npc.display_name()), _escape(quest.reward_text())])
	for entry in turn.rejected:
		print("[Conversation] %s: rejected %s: %s"
				% [npc.display_name(), JSON.stringify(entry.action), entry.reason])
	_hand_over()
	_show_offer()

	if turn.fallback:
		print("[Conversation] %s: no usable reply (%s)" % [npc.display_name(), turn.error])
		_message_input.text = text  # Enter tries again.
	if turn.accepted.any(func(a: Dictionary) -> bool:
			return a.type == NpcActionRegistry.END_CONVERSATION):
		_end_by_npc(session)
	else:
		_message_input.editable = true
		_message_input.grab_focus()
		_message_input.caret_column = _message_input.text.length()
	turn_finished.emit(turn)


## The transcript as plain text.
func get_transcript_text() -> String:
	return _transcript.get_parsed_text()


## Whether the quest card shows.
func is_quest_card_shown() -> bool:
	return _quest_card.visible


## The quest card's title and details, as shown.
func get_quest_card_text() -> String:
	return "%s\n%s" % [_quest_title.text, _quest_details.text]


## Accepts the offer on the quest card (its Accept button). Returns whether
## it was accepted: not while the NPC is thinking, nor when the QuestLog
## refuses (the reason goes in the transcript).
func accept_offer() -> bool:
	if offered_quest == null or busy or quest_log == null:
		return false
	var quest := offered_quest
	var why := quest_log.check_accept(quest.id)
	if why != "":
		_append("[i]You cannot take this on now: %s.[/i]" % _escape(why))
		return false
	_on_accepted(quest, quest_log.accept(quest.id))
	brain.note("(I accept your quest \"%s\".)" % quest.title)
	_hand_over()
	quest_answered.emit(quest, true)
	return true


## Declines the offer on the quest card (its Decline button): the offer is
## forgotten, and the NPC sees that the player said no.
func decline_offer() -> bool:
	if offered_quest == null or busy or quest_log == null:
		return false
	var quest := offered_quest
	quest_log.decline(quest.id)
	_append("[i]You decline the quest \"%s\".[/i]" % _escape(quest.title))
	brain.note("(I decline your quest \"%s\".)" % quest.title)
	_show_offer()
	quest_answered.emit(quest, false)
	return true


func _input(event: InputEvent) -> void:
	if is_open() and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	# The NPC stopped talking by itself (the player was moved off, say).
	if is_open() and (not is_instance_valid(npc) or not npc.is_talking()):
		close()


## Shows the speech so far while the reply streams in.
func _on_speech(speech_so_far: String, session: int) -> void:
	if session != _session or speech_so_far == "":
		return
	_thinking_label.hide()
	var line := "[b]%s:[/b] %s" % [_escape(npc.display_name()), _escape(speech_so_far)]
	if _live_line < 0:
		_lines.append(line)
		_live_line = _lines.size() - 1
		npc.talk_gesture()
	else:
		_lines[_live_line] = line
	_render()
	speech_streamed.emit(speech_so_far)


## Starts compacting [param the_npc]'s memory if it has grown past its
## threshold; it runs on in the background.
func _compact_memory(the_npc: Npc) -> void:
	if not is_instance_valid(the_npc) or the_npc.memory == null or not the_npc.memory.needs_compaction():
		return
	memory_compaction_started.emit(the_npc)
	the_npc.memory.compact(_provider(), the_npc.sheet, timeout_sec)


## The quest the NPC's accept_quest just accepted: its active quest.
func _accepted_from_npc() -> Quest:
	return quest_log.active_quest_from(npc.npc_id) if quest_log != null else null


## Shows that [param quest] was accepted, and what the giver handed over
## for it ([param given], from QuestLog.accept; when null, its deliver
## objectives' items).
func _on_accepted(quest: Quest, given: Variant = null) -> void:
	if quest == null:
		return
	_append("[i]You take on the quest \"%s\".[/i]" % _escape(quest.title))
	var handed: Array = []
	if given is Array:
		handed = given
	else:
		for objective in quest.objectives:
			if objective.type == Quest.DELIVER:
				handed.append({"item_name": _world().item_name(objective.item_id), "count": int(objective.count)})
	for entry in handed:
		var item_name: String = entry.item.display_name if entry.has("item") else entry.item_name
		_append("[i]%s gives you %s.[/i]" % [_escape(npc.display_name()), _escape(_count_text(item_name, entry.count))])
	_show_offer()


## Hands over what active quests have the player bring to this NPC.
func _hand_over() -> void:
	if quest_log == null or not is_open():
		return
	for entry in quest_log.hand_over(npc.npc_id):
		_append("[i]You hand %s %s (%s).[/i]" % [_escape(npc.display_name()),
				_escape(_count_text(entry.item.display_name, entry.count)), _escape(entry.quest.title)])


## Shows the quest card for the NPC's offer, or hides it when there is none.
func _show_offer() -> void:
	var quest: Quest = quest_log.pending_offer(npc.npc_id) if quest_log != null and is_open() else null
	var was := offered_quest
	offered_quest = quest
	_quest_card.visible = quest != null
	if quest == null:
		return
	_quest_title.text = "Quest: %s" % quest.title
	var lines := PackedStringArray([quest.description])
	for objective in quest.objectives:
		lines.append("•  " + Quest.objective_text(objective, _world()))
	lines.append("Reward: " + quest.reward_text())
	_quest_details.text = "\n".join(lines)
	_update_card_buttons()
	if was != quest:
		quest_card_shown.emit(quest)


func _update_card_buttons() -> void:
	_accept_button.disabled = busy
	_decline_button.disabled = busy


static func _count_text(item_name: String, count: int) -> String:
	return item_name if count == 1 else "%d × %s" % [count, item_name]


func _end_by_npc(session: int) -> void:
	ended = true
	_message_input.editable = false
	_message_input.clear()
	_append("[i]%s has ended the conversation.[/i]" % _escape(npc.display_name()))
	_hint.text = "Esc: leave"
	await get_tree().create_timer(end_delay_sec).timeout
	if session == _session:
		close()


func _show_mood(mood: String) -> void:
	_mood_label.text = "Mood: %s" % mood


func _append(bbcode: String) -> void:
	_lines.append(bbcode)
	_render()


func _render() -> void:
	_transcript.text = "\n\n".join(_lines)


func _provider() -> AiProvider:
	if provider != null:
		return provider
	return get_node("/root/AI").provider


func _world() -> NpcPromptBuilder.WorldDataScript:
	return (world if world != null else get_node("/root/WorldData")) as NpcPromptBuilder.WorldDataScript


func _clock() -> Node:
	return clock if clock != null else get_node_or_null("/root/GameClock")


static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")
