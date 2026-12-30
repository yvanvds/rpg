class_name Conversation
extends CanvasLayer
## The conversation UI (scenes/ui/conversation.tscn): free-text talk with an
## NPC in the world (docs/design/conversation.md).
##
## It is the design system's Dialogue (design_system/components/Dialogue): a
## framed panel docked at the bottom centre, at most
## [constant PANEL_WIDTH] px wide, with the world visible above it. On the
## left the NPC's portrait in a riveted porthole (NpcPortrait, by NPC id);
## on the right a brass nameplate with the NPC's name and role and its mood
## in words beside it, the player's last line (small, muted), the NPC's
## line, and the free-text field with a Speak button. One line at a time:
## the whole conversation is in the History window (the History button).
##
## [method open] starts a conversation with an Npc: the NPC stops and faces
## the player, the player's controls are taken away and the mouse is freed,
## the camera comes near, to show both their faces, and the player steps up to the NPC
## (TalkCamera, #314, and TalkStep, #329; a setting turns both off),
## and the game clock is paused (the world goes on around the player: other
## NPCs keep idling, but nobody's schedule moves on). Enter (or Speak) sends
## what the player typed to the NPC's NpcBrain; Esc closes.
##
## Each message is one NPC turn: while the AI works the NPC's line is the
## three-dot thinking indicator ("Marta is thinking") and the field and
## buttons are disabled; the reply's speech fills the line as it streams in
## (when the provider streams), and the NPC speaks (Npc.speak), with the reply's mood on
## its face (Npc.show_mood). The
## NPC's accepted actions are applied through the action registry with the
## village's world hooks: a walk_to sets a goal the NPC walks to once the
## conversation is over, and a give_item moves the items into the player's
## pack at once, told under the line ("Marta Hollyhock gives you 2 ×
## Bread.") and in the history. Rejected actions only go to the debug
## console.
##
## Quests (docs/design/quests.md) come out of the talk: an accepted
## offer_quest shows a quest card in the panel, a parchment with the title,
## the giver, the description, the objectives and the reward, with Accept
## and Decline under it. The player may also agree in words: the NPC's
## accept_quest accepts it. Talking to an NPC hands over what active quests
## have the player bring to it (QuestLog.hand_over), when the conversation
## opens and after each turn, and the NPC's complete_objective and
## complete_quest move quests on and give the reward; each with a line
## under the NPC's line and in the history.
##
## The Give button opens a window with the player's pack, to give the NPC one thing
## of it ([method give], Village.give_gift); the NPC sees that in its next turn.
##
## A turn in which the NPC looks something up (NpcBrain, "Lookups") has two
## lines: the NPC's stalling line shows first, with the thinking indicator
## under it while the second request runs, and then the answer takes its
## place. Both are in the history.
##
## If the reply cannot be used
## (provider error, timeout), the NPC's fallback line is shown and the
## message is put back in the input, so Enter tries again.
##
## The conversation ends when the player closes it, when the NPC proposes
## end_conversation or does not talk with the player, who is banished (the panel then closes by itself after
## [member end_delay_sec]), or when the NPC stops talking for another reason.
## The NPC then goes back to its schedule.
##
## [b]A hearing[/b] (Hearing; docs/design/law.md, "The council hearing") is a
## conversation with several NPCs at once ([method open_hearing]). One of them
## answers each time: the porthole, the nameplate and the mood turn to that one, and
## [member npc] is who speaks now. There are no quests in it. When they have heard
## enough, the others say their last word and the verdict shows under it; the panel
## then stays until the player closes it. Closing it before that is leaving the
## hearing, which is then judged without them.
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
## Emitted when the NPC has said [param stall] and looks something up: the
## answer is still to come.
signal stalled(stall: String)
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
## With the close view off (the player's setting "talk_camera"; else see TalkCamera): how far
## the camera swings round the player when a conversation opens, in degrees, so the NPC
## is not hidden behind the player's head.
@export var camera_turn_deg := 30.0

## .bv-dialogue: docked at the bottom centre, at most 960 px wide.
const PANEL_WIDTH := 960
## The History window's size.
const HISTORY_SIZE := Vector2(720, 560)
## The Give window's size.
const GIFTS_SIZE := Vector2(480, 480)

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
## The NPC's side of this conversation; null at a hearing.
var brain: NpcBrain
## The hearing that is open, or null in a talk with one NPC.
var hearing: Hearing
## True while an NPC turn is running.
var busy := false
## True once the NPC has ended the conversation.
var ended := false
## The player's quests (the village's QuestLog), or null where there are
## none.
var quest_log: QuestLog
## The offer on the quest card, or null when the card is hidden.
var offered_quest: Quest

## The NPCs in the conversation: id -> Npc.
var _present := {}
## The transcript, one BBCode paragraph per line.
var _lines: PackedStringArray = []
## Index in _lines of the NPC line being streamed in, or -1.
var _live_line := -1
## The mood the reply being streamed in has shown, or "".
var _live_mood := ""
## Counts conversations, so a reply arriving after its conversation closed
## is dropped.
var _session := 0
var _clock_was_paused := false
var _mouse_mode_before := Input.MOUSE_MODE_VISIBLE

## The narration under the NPC's line since the player last spoke.
var _notes: PackedStringArray = []
## The History window and the whole conversation in it, built in _ready.
var _history: BvWindow
var _transcript: RichTextLabel
## The Give window and the player's pack in it, built in _ready.
var _gifts: BvWindow
var _gift_list: BvList

@onready var _panel: Control = %Panel
@onready var _porthole: BvPorthole = %Porthole
@onready var _name_label: Label = %NameLabel
@onready var _role_label: Label = %RoleLabel
@onready var _mood_label: Label = %MoodLabel
@onready var _player_line: Label = %PlayerLine
@onready var _line: Label = %Line
@onready var _thinking: BvThinking = %Thinking
@onready var _narration: Label = %Narration
@onready var _message_input: LineEdit = %MessageInput
@onready var _speak_button: Button = %SpeakButton
@onready var _history_button: Button = %HistoryButton
@onready var _give_button: Button = %GiveButton
@onready var _speak_hint: BvKeyhint = %SpeakHint
@onready var _quest_offer: Control = %QuestOffer
@onready var _quest_card: BvParchment = %QuestCard
@onready var _accept_button: Button = %AcceptButton
@onready var _decline_button: Button = %DeclineButton


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel.hide()
	_panel.custom_minimum_size.x = PANEL_WIDTH
	(%Row as BoxContainer).add_theme_constant_override(&"separation", UiTokens.SPACE_5)
	_thinking.hide()
	_message_input.text_submitted.connect(_speak)
	_speak_button.icon = UiGlyphs.texture("quill")
	_speak_button.pressed.connect(func() -> void: _speak(_message_input.text))
	_history_button.icon = UiGlyphs.texture("scroll")
	_history_button.pressed.connect(open_history)
	_quest_offer.hide()
	_accept_button.pressed.connect(accept_offer)
	_decline_button.pressed.connect(decline_offer)

	_history = BvWindow.create("History", true)
	_history.name = "History"
	_history.hide()
	_history.custom_minimum_size = HISTORY_SIZE
	_history.closed.connect(_on_window_closed)
	add_child(_history)
	_history.owner = self
	_history.unique_name_in_owner = true
	var well := PanelContainer.new()
	well.name = "Well"
	well.theme_type_variation = UiTokens.TYPE_WELL
	_history.body.add_child(well)
	var margin := MarginContainer.new()
	for side in [&"margin_left", &"margin_top", &"margin_right", &"margin_bottom"]:
		margin.add_theme_constant_override(side, UiTokens.SPACE_3)
	well.add_child(margin)
	_transcript = RichTextLabel.new()
	_transcript.name = "Transcript"
	_transcript.bbcode_enabled = true
	_transcript.scroll_following = true
	_transcript.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(_transcript)
	_transcript.owner = self
	_transcript.unique_name_in_owner = true
	_build_gifts()


func _build_gifts() -> void:
	_give_button.pressed.connect(open_gifts)
	_gifts = BvWindow.create("Give", true)
	_gifts.name = "Gifts"
	_gifts.hide()
	_gifts.custom_minimum_size = GIFTS_SIZE
	_gifts.closed.connect(_on_window_closed)
	add_child(_gifts)
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_gifts.body.add_child(scroll)
	_gift_list = BvList.new()
	_gift_list.name = "Pack"
	_gift_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gift_list.activated.connect(_give_row)
	scroll.add_child(_gift_list)
	_gifts.set_actions("Give")
	_gifts.primary_pressed.connect(func() -> void: _give_row(_gift_list.selected))


## Whether a conversation is open.
func is_open() -> bool:
	return npc != null


## Starts a conversation between [param the_player] and [param the_npc].
## Returns false (and does nothing) when one is open already.
func open(the_npc: Npc, the_player: Player) -> bool:
	if is_open() or the_npc == null or the_player == null:
		return false
	brain = _make_brain(the_npc, the_player)
	# Duck-typed: VillageWorldHooks names NpcSpawner.
	quest_log = brain.registry.hooks.call("get_quest_log") as QuestLog \
			if brain.registry.hooks != null and brain.registry.hooks.has_method("get_quest_log") else null
	_start([the_npc], the_player)
	_panel.accessibility_name = "Conversation with %s" % _in_sentence(npc.display_name())
	_append("[i]You approach %s.[/i]" % _escape(_in_sentence(npc.display_name())))
	var said := npc.get_opening_line()
	if said != "":
		brain.has_said(said)
		_show_line(said)
		_append("[b]%s:[/b] %s" % [_escape(npc.display_name()), _escape(said)])
	_hand_over()
	_show_offer()
	opened.emit(npc)
	return true


## Starts the hearing of [param case] (LawBook.cases) before [param judges], the one
## who opens it first. Returns the hearing, or null (and does nothing) when a
## conversation is open already. The hearing goes on after the conversation closes,
## until Hearing.concluded.
func open_hearing(case: Dictionary, judges: Array[Npc], the_player: Player) -> Hearing:
	if is_open() or judges.is_empty() or the_player == null:
		return null
	var law := judges[0].village.law
	var brains := {}
	for judge in judges:
		brains[judge.npc_id] = _make_brain(judge, the_player)
		brains[judge.npc_id].timeout_sec = timeout_sec
	brain = null
	quest_log = null
	hearing = Hearing.new(law, case, brains)
	_start(judges, the_player)
	var called: String = law.law_of(case.village).called
	_panel.accessibility_name = "Hearing before %s" % called
	_narrate("%s hears you over %s. Speak for yourself, or leave and be judged without your word."
			% [WorldEvents.sentence_start(called), law.matter_text(case)])
	opened.emit(npc)
	return hearing


## [param the_npc]'s side of a conversation with [param the_player].
func _make_brain(the_npc: Npc, the_player: Player) -> NpcBrain:
	var made := NpcBrain.new(the_npc.npc_id, _world(), _provider(),
			NpcActionRegistry.create_default(the_npc.get_world_hooks(), the_npc.memory, _world()), the_npc.memory)
	made.inventory = the_npc.inventory
	made.player_name = the_player.character_name
	made.player_looks = the_player.appearance
	made.player_equipment = the_player.equipment
	made.events = the_npc.village.events if the_npc.village != null else null
	made.law = the_npc.village.law if the_npc.village != null else null
	return made


## Opens the panel on a conversation of [param the_player] with [param npcs], the
## first of whom it shows.
func _start(npcs: Array[Npc], the_player: Player) -> void:
	_session += 1
	player = the_player
	busy = false
	ended = false
	_present.clear()
	var middle := Vector3.ZERO
	for one in npcs:
		_present[one.npc_id] = one
		middle += one.global_position / npcs.size()

	var the_clock := _clock()
	if the_clock != null:
		_clock_was_paused = the_clock.paused
		the_clock.paused = true
	player.set_controls_enabled(false)
	var close_view := _is_close_view_on()
	var to_npc := middle - player.global_position
	to_npc.y = 0.0
	if to_npc.length() > 0.01:
		if close_view:
			player.turn_toward(to_npc.normalized())
		else:
			player.look_toward(to_npc.normalized())
			player.camera_yaw = wrapf(player.camera_yaw + deg_to_rad(camera_turn_deg), -PI, PI)
			player.rotate_camera(Vector2.ZERO)
	if close_view:
		if hearing == null and npcs.size() == 1:
			player.step_up_to(npcs[0])
		player.begin_talk_view(npcs, _panel)
	for one in npcs:
		# A council may stand further off than someone the player walks up to.
		one.start_talk(player, INF if npcs.size() > 1 else 0.0)
	_mouse_mode_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	_lines.clear()
	_live_line = -1
	_turn_to(npcs[0])
	_speak_hint.show()
	_player_line.hide()
	_show_line("")
	_clear_notes()
	_set_input_enabled(true)
	_message_input.clear()
	_panel.show()
	_message_input.grab_focus()


## Shows [param the_npc] as the one who speaks.
func _turn_to(the_npc: Npc) -> void:
	if npc == the_npc:
		return
	npc = the_npc
	player.watch(npc)
	_porthole.texture = NpcPortrait.load_for(npc.npc_id)
	_name_label.text = npc.display_name()
	_role_label.text = str(npc.sheet.get("role", "")).strip_edges()
	_role_label.visible = _role_label.text != ""
	_show_mood("neutral")


## Ends the conversation: the NPC goes back to its schedule (or walks where
## it agreed to go), the player gets the controls back and the clock runs
## again. A turn still running is dropped: its speech is not shown (its
## accepted actions still happen, and so do the remember and attitude
## changes; see NpcBrain.abandon_turn). The NPC keeps in mind how it stood up
## to extortion (NpcBrain.finish). Then the NPC's memory is compacted
## in the background if it needs it. A hearing that is not over the player leaves
## (Hearing.leave); the village compacts the memories after it.
func close() -> void:
	if not is_open():
		return
	var the_npc := npc
	if busy and brain != null:
		brain.abandon_turn()
	if brain != null:
		brain.finish()
	if hearing == null and not ended and is_instance_valid(the_npc):
		the_npc.left_by_player(busy)
	var the_hearing := hearing
	hearing = null
	_session += 1
	npc = null
	busy = false
	offered_quest = null
	_quest_offer.hide()
	_history.close()
	_gifts.close()
	_thinking.hide()
	_panel.hide()
	_message_input.release_focus()
	for one: Variant in _present.values():
		if is_instance_valid(one):
			one.end_talk()
	_present.clear()
	if is_instance_valid(player):
		player.watch(null)
		player.end_talk_view()
		player.set_controls_enabled(true)
	var the_clock := _clock()
	if the_clock != null:
		the_clock.paused = _clock_was_paused
	Input.mouse_mode = _mouse_mode_before
	if the_hearing != null:
		the_hearing.leave()
	closed.emit(the_npc)
	if the_hearing == null:
		compact_memory(the_npc)


## Says [param text] to the NPC and shows the reply. Ignored when no
## conversation is open, while a turn is running, after the NPC ended the
## conversation, or when [param text] is blank.
func send_message(text: String) -> void:
	text = text.strip_edges()
	if not is_open() or busy or ended or text == "":
		return
	var session := _session
	if hearing != null:
		_turn_to(_present[hearing.speaker_for(text)])
	else:
		brain.timeout_sec = timeout_sec
	busy = true
	_set_input_enabled(false)
	_update_card_buttons()
	_player_line.text = "You: %s" % text
	_player_line.show()
	_clear_notes()
	_line.hide()
	_thinking.label = "%s is thinking" % _first_name(npc.display_name())
	_thinking.show()
	_append("[b]You:[/b] %s" % _escape(text))
	_live_line = -1
	_live_mood = ""

	var turn: NpcTurnResult
	if hearing != null:
		turn = await hearing.say(text, _on_speech.bind(session), _on_mood.bind(session))
	else:
		turn = await brain.take_turn(text, _on_speech.bind(session), _on_stall.bind(session), _on_mood.bind(session))
	if session != _session:
		return  # Closed meanwhile.

	busy = false
	_thinking.hide()
	_tell_line(turn.speech, turn.fallback)
	_end_line()
	if turn.mood != _live_mood:
		_on_mood(turn.mood, session)
	for action in turn.accepted:
		if action.type == "give_item":
			var count := NpcActionRegistry.item_count(action)
			var item_name := _world().item_name(action.item_id)
			_narrate("%s gives you %s." % [npc.display_name(), _count_text(item_name, count)])
		elif action.type == NpcActionRegistry.ACCEPT_QUEST:
			_on_accepted(_accepted_from_npc())
		elif action.type == NpcActionRegistry.COMPLETE_OBJECTIVE:
			var quest: Quest = quest_log.get_quest(str(action.quest_id)) if quest_log != null else null
			if quest != null:
				_narrate("Quest \"%s\": you have talked with %s." % [quest.title, npc.display_name()])
		elif action.type == NpcActionRegistry.COMPLETE_QUEST:
			var quest: Quest = quest_log.get_quest(str(action.quest_id)) if quest_log != null else null
			if quest != null:
				_narrate("Your penance is done: %s." % quest.title if quest.is_penance() else
						"Quest complete: %s. %s gives you %s." % [quest.title, npc.display_name(), quest.reward_text()])
	for entry in turn.rejected:
		print("[Conversation] %s: rejected %s: %s"
				% [npc.display_name(), JSON.stringify(entry.action), entry.reason])
	_hand_over()
	_show_offer()

	if turn.fallback:
		print("[Conversation] %s: no usable reply (%s)" % [npc.display_name(), turn.error])
		_message_input.text = text  # Enter tries again.
	if hearing != null and hearing.is_over():
		_hear_verdict(session)
	elif turn.sent_away or turn.accepted.any(func(a: Dictionary) -> bool:
			return a.type == NpcActionRegistry.END_CONVERSATION):
		_end_by_npc(session)
	else:
		_set_input_enabled(true)
		if not _history.is_open():
			_message_input.grab_focus()
		_message_input.caret_column = _message_input.text.length()
		if hearing != null and hearing.statements_left() == 1 and not turn.fallback:
			_narrate("They will hear one thing more.")
	turn_finished.emit(turn)


## The transcript (the History window's), as plain text.
func get_transcript_text() -> String:
	return _transcript.get_parsed_text()


## The NPC's line as shown; "" while it is thinking, unless it said a
## stalling line first.
func get_line_text() -> String:
	return _line.text if _line.visible else ""


## Opens the History window: every line of this conversation, in order.
func open_history() -> void:
	if is_open():
		_history.open()


func is_history_open() -> bool:
	return _history.is_open()


## Opens the Give window: what the player carries, to give one thing to the NPC.
func open_gifts() -> void:
	if not _can_give():
		return
	_gift_list.clear()
	for stack in player.inventory.stacks():
		var item: Item = stack.item
		_gift_list.add_row(item.display_name, item.detail_text()).set_item_slot(item, _world(), stack.count)
	if player.inventory.is_empty():
		_narrate("You have nothing to give.")
		return
	_gift_list.select(0)
	_gifts.open()


func get_gift_window() -> BvWindow:
	return _gifts


## The rows of the Give window, one for each stack in the pack.
func get_gift_rows() -> Array[BvListRow]:
	return _gift_list.get_rows()


## Gives the NPC one of [param item], which the player carries. Returns whether it
## changed hands: not while the NPC is thinking, nor when it does not deal with the
## player at all.
func give(item: Item) -> bool:
	if not _can_give() or not npc.village.give_gift(npc, item):
		return false
	_narrate("You give %s %s." % [npc.display_name(), item.display_name])
	brain.note("(I give you a gift: %s.)" % item.display_name)
	return true


## Nothing can be given at a hearing, to an NPC that sends the player away, or where
## there is no village (the NPC on its own, in a test).
func _can_give() -> bool:
	return is_open() and brain != null and not busy and not ended and npc.village != null \
			and not npc.village.law.turns_away(npc.npc_id, npc.village.nearest_place(npc.global_position))


func _give_row(index: int) -> void:
	var stacks := player.inventory.stacks()
	if index < 0 or index >= stacks.size():
		return
	var item: Item = stacks[index].item
	_gifts.close()
	give(item)


## Whether the quest card shows.
func is_quest_card_shown() -> bool:
	return _quest_offer.visible


## The quest card's text, as shown: the title, the giver, the description
## and reward, and the objectives.
func get_quest_card_text() -> String:
	var lines := PackedStringArray([_quest_card.title, _quest_card.meta, _quest_card.text])
	for objective in _quest_card.get_objectives():
		lines.append(objective.text)
	return "\n".join(lines)


## Accepts the offer on the quest card (its Accept button). Returns whether
## it was accepted: not while the NPC is thinking, nor when the QuestLog
## refuses (the reason goes in the transcript).
func accept_offer() -> bool:
	if offered_quest == null or busy or quest_log == null:
		return false
	var quest := offered_quest
	var why := quest_log.check_accept(quest.id)
	if why != "":
		_narrate("You cannot take this on now: %s." % why)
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
	_narrate("You decline the quest \"%s\"." % quest.title)
	brain.note("(I decline your quest \"%s\".)" % quest.title)
	_show_offer()
	quest_answered.emit(quest, false)
	return true


func _input(event: InputEvent) -> void:
	# Esc in the History or Give window closes the window (BvWindow), not the talk.
	if is_open() and not _history.is_open() and not _gifts.is_open() and event.is_action_pressed(&"ui_cancel"):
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
	_thinking.hide()
	_tell_line(speech_so_far)
	speech_streamed.emit(speech_so_far)


## Shows the mood of the reply, in words and on the NPC's face.
func _on_mood(mood: String, session: int) -> void:
	if session != _session:
		return
	_live_mood = mood
	_show_mood(mood)
	npc.show_mood(mood)


## Shows the NPC's stalling line, whole, and that it is thinking again.
func _on_stall(stall: String, session: int) -> void:
	if session != _session:
		return
	_tell_line(stall)
	_end_line()  # The answer is a line of its own.
	_thinking.show()
	stalled.emit(stall)


## Shows [param text] as the NPC's line, in the panel and in the history,
## where it replaces the line being streamed in or else starts one. The NPC
## speaks what is new in it, unless it is a [param fallback] line.
func _tell_line(text: String, fallback := false) -> void:
	var is_new := _live_line < 0 or text != _line.text
	_show_line(text, fallback)
	var line := "[i]%s[/i]" % _escape(text) if fallback \
			else "[b]%s:[/b] %s" % [_escape(npc.display_name()), _escape(text)]
	if _live_line < 0:
		_lines.append(line)
		_live_line = _lines.size() - 1
	else:
		_lines[_live_line] = line
	if is_new and not fallback:
		npc.speak()
	_render()


## The NPC's line is whole: it stops speaking, and what comes next is a new line.
func _end_line() -> void:
	_live_line = -1
	npc.stop_speaking()


## Starts compacting [param the_npc]'s memory if it has grown past its
## threshold; it runs on in the background.
func compact_memory(the_npc: Npc) -> void:
	if not is_instance_valid(the_npc) or the_npc.memory == null or not the_npc.memory.needs_compaction():
		return
	memory_compaction_started.emit(the_npc)
	the_npc.memory.compact(_provider(), the_npc.sheet, timeout_sec)


## The quest the NPC's accept_quest just accepted: the last one it offered.
func _accepted_from_npc() -> Quest:
	if quest_log == null:
		return null
	var penance := quest_log.active_penance_from(npc.npc_id)
	var quest := quest_log.active_quest_from(npc.npc_id)
	if penance == null or quest == null:
		return penance if quest == null else quest
	var all := quest_log.quests()
	return penance if all.find(penance) > all.find(quest) else quest


## Shows that [param quest] was accepted, and what the giver handed over
## for it ([param given], from QuestLog.accept; when null, its deliver
## objectives' items).
func _on_accepted(quest: Quest, given: Variant = null) -> void:
	if quest == null:
		return
	_narrate("You take on the quest \"%s\"." % quest.title)
	var handed: Array = []
	if given is Array:
		handed = given
	else:
		for objective in quest.objectives:
			if objective.type == Quest.DELIVER:
				handed.append({"item_name": _world().item_name(objective.item_id), "count": int(objective.count)})
	for entry in handed:
		var item_name: String = entry.item.display_name if entry.has("item") else entry.item_name
		_narrate("%s gives you %s." % [npc.display_name(), _count_text(item_name, entry.count)])
	_show_offer()


## Hands over what active quests have the player bring to this NPC.
func _hand_over() -> void:
	if quest_log == null or not is_open():
		return
	for entry in quest_log.hand_over(npc.npc_id):
		_narrate("You hand %s %s (%s)." % [npc.display_name(), _count_text(entry.item.display_name, entry.count),
				entry.quest.title])


## Shows the quest card for the NPC's offer, or hides it when there is none.
func _show_offer() -> void:
	var quest: Quest = quest_log.pending_offer(npc.npc_id) if quest_log != null and is_open() else null
	var was := offered_quest
	offered_quest = quest
	_quest_offer.visible = quest != null
	if quest == null:
		return
	_quest_card.title = quest.title
	_quest_card.meta = ("Penance, offered by %s" if quest.is_penance() else "Offered by %s") % npc.display_name()
	_quest_card.text = "%s\n%s" % [quest.description, "It lifts the ban on you." if quest.is_penance()
			else "Reward: %s" % quest.reward_text()]
	var objectives := []
	for objective in quest.objectives:
		objectives.append({"text": Quest.objective_text(objective, _world())})
	_quest_card.set_objectives(objectives)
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
	_set_input_enabled(false)
	_message_input.clear()
	_narrate("%s has ended the conversation." % npc.display_name())
	_speak_hint.hide()
	await get_tree().create_timer(end_delay_sec).timeout
	if session == _session:
		close()


## The hearing has been long enough: has it end, and shows the last words and the
## verdict. The panel stays up, for the player to read it and leave.
func _hear_verdict(session: int) -> void:
	ended = true
	_speak_hint.hide()
	_thinking.label = "The verdict is being weighed"
	_thinking.show()
	var the_hearing := hearing
	await the_hearing.conclude()
	if session != _session:
		return
	_thinking.hide()
	for id: String in the_hearing.words:
		_turn_to(_present[id])
		_tell_line(the_hearing.words[id])
		_end_line()
	_narrate("The verdict: %s" % npc.village.law.verdict_text(the_hearing.case))


func _show_mood(mood: String) -> void:
	_mood_label.text = mood
	_mood_label.accessibility_name = "Mood: %s" % mood


## Shows [param text] as the NPC's line; a [param fallback] line ("Marta
## Hollyhock seems lost in thought.") is narration, in italics.
func _show_line(text: String, fallback := false) -> void:
	_line.theme_type_variation = UiTokens.TYPE_FLAVOR if fallback else UiTokens.TYPE_BODY_LG
	_line.text = text
	_line.show()


## Makes the field and the Speak button usable, or not.
func _set_input_enabled(enabled: bool) -> void:
	_message_input.editable = enabled
	_speak_button.disabled = not enabled
	_give_button.disabled = not enabled
	# Where there is no village nothing changes hands.
	_give_button.visible = hearing == null and npc != null and npc.village != null


func _speak(text: String) -> void:
	_message_input.clear()
	send_message(text)


func _on_window_closed() -> void:
	if is_open() and _message_input.editable:
		_message_input.grab_focus()


## Tells [param text] under the NPC's line and in the history.
func _narrate(text: String) -> void:
	_append("[i]%s[/i]" % _escape(text))
	_notes.append(text)
	_narration.text = "\n".join(_notes)
	_narration.show()


func _clear_notes() -> void:
	_notes.clear()
	_narration.text = ""
	_narration.hide()


## "Marta" of "Marta Hollyhock", but all of "The Burning Bush", which is no name.
static func _first_name(full_name: String) -> String:
	return full_name if full_name.begins_with("The ") else full_name.get_slice(" ", 0)


static func _in_sentence(full_name: String) -> String:
	return "the " + full_name.trim_prefix("The ") if full_name.begins_with("The ") else full_name


func _append(bbcode: String) -> void:
	_lines.append(bbcode)
	_render()


func _render() -> void:
	_transcript.text = "\n\n".join(_lines)


## The AI provider conversations ask.
func get_provider() -> AiProvider:
	return _provider()


func _provider() -> AiProvider:
	if provider != null:
		return provider
	return get_node("/root/AI").provider


func _world() -> NpcPromptBuilder.WorldDataScript:
	return (world if world != null else get_node("/root/WorldData")) as NpcPromptBuilder.WorldDataScript


## Whether the camera comes near in a talk: the player's setting.
func _is_close_view_on() -> bool:
	var settings := get_node_or_null(^"/root/GameSettings")
	return settings == null or settings.get_value("talk_camera")


func _clock() -> Node:
	return clock if clock != null else get_node_or_null("/root/GameClock")


static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")
