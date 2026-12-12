extends Control
## Debug scene for the CLI bridge proof (docs/DESIGN.md, "First milestone"):
## free-text chat with one hard-coded NPC through NpcBrain.
##
## The provider dropdown switches between a fake provider (canned in-character
## replies after a short delay) and the Claude CLI provider. The spinner turns
## every frame; it keeps turning while a request runs, which shows the game
## loop does not wait on the AI.

## Emitted when a turn is done and shown.
signal turn_finished(turn: NpcTurnResult)

const AiAutoload := preload("res://scripts/ai/ai.gd")

## The hard-coded NPC: a gnome tinkerer from the design's tone examples.
const NPC := {
	"name": "Fizzwick Brassbottom",
	"race": "gnome",
	"personality": "Eccentric, quick-talking and proud. Easily distracted by a clever mechanism. "
			+ "Warm underneath, but touchy about credit for inventions.",
	"backstory": "Runs a cluttered workshop at the edge of the village. Has been feuding with "
			+ "the tinkerer next door over who invented the self-winding spoon, and has filed "
			+ "three patents about it.",
	"goal": "Getting a steam-powered weather vane to stop pointing at the tavern.",
	"knows_about_player": "Nothing; this traveller just walked into the workshop.",
}

const PROVIDERS := [
	{"kind": AiAutoload.PROVIDER_FAKE, "label": "Fake (canned replies)"},
	{"kind": AiAutoload.PROVIDER_CLAUDE_CLI, "label": "Claude CLI"},
]

## How long the fake provider "thinks", in seconds.
@export var fake_delay_sec := 1.5

var brain: NpcBrain
## True while a turn is running.
var busy := false

## kind -> AiProvider, created on first use.
var _providers := {}

@onready var _provider_select: OptionButton = %ProviderSelect
@onready var _spinner: Control = %Spinner
@onready var _thinking_label: Label = %ThinkingLabel
@onready var _log: RichTextLabel = %ConversationLog
@onready var _mood_label: Label = %MoodLabel
@onready var _accepted_list: RichTextLabel = %AcceptedList
@onready var _rejected_list: RichTextLabel = %RejectedList
@onready var _input: LineEdit = %MessageInput
@onready var _send_button: Button = %SendButton


func _ready() -> void:
	brain = NpcBrain.new(NPC.duplicate(true), null)
	for i in PROVIDERS.size():
		_provider_select.add_item(PROVIDERS[i].label, i)
	_provider_select.item_selected.connect(func(index: int) -> void: use_provider(PROVIDERS[index].kind))
	_send_button.pressed.connect(_on_send)
	_input.text_submitted.connect(func(_text: String) -> void: _on_send())
	_thinking_label.hide()
	_append_line("[i]You walk into a cluttered workshop. %s looks up from a hissing brass contraption.[/i]"
			% NPC.name)
	use_provider(str(ProjectSettings.get_setting(AiAutoload.SETTING_PROVIDER, AiAutoload.PROVIDER_FAKE)))
	_input.grab_focus()


## Switches the NPC to the provider of [param kind] ("fake" or "claude_cli").
func use_provider(kind: String) -> void:
	if not _providers.has(kind):
		var p := AiAutoload.create_provider(kind)
		if p is FakeAiProvider:
			p.responder = _fake_reply
		add_child(p)
		_providers[kind] = p
	brain.provider = _providers[kind]
	for i in PROVIDERS.size():
		if PROVIDERS[i].kind == kind:
			_provider_select.select(i)


## The active provider.
func current_provider() -> AiProvider:
	return brain.provider


## Says [param text] to the NPC and shows the reply. Ignored while a turn is
## running or when [param text] is blank.
func send_message(text: String) -> void:
	text = text.strip_edges()
	if busy or text == "":
		return
	busy = true
	_set_controls_enabled(false)
	_thinking_label.text = "%s is thinking…" % NPC.name
	_thinking_label.show()
	_append_line("[b]You:[/b] %s" % _escape(text))

	var turn: NpcTurnResult = await brain.take_turn(text)

	_thinking_label.hide()
	if turn.fallback:
		_append_line("[i]%s[/i] [color=gray](%s)[/color]" % [_escape(turn.speech), _escape(turn.error)])
	else:
		_append_line("[b]%s:[/b] %s" % [NPC.name, _escape(turn.speech)])
	_show_turn(turn)
	busy = false
	_set_controls_enabled(true)
	_input.grab_focus()
	turn_finished.emit(turn)


func _on_send() -> void:
	var text := _input.text
	_input.clear()
	send_message(text)


func _show_turn(turn: NpcTurnResult) -> void:
	_mood_label.text = "Mood: %s   (%.1f s)" % [turn.mood, turn.duration_sec]
	_accepted_list.clear()
	for action in turn.accepted:
		_accepted_list.append_text("%s\n" % _escape(JSON.stringify(action)))
	if turn.accepted.is_empty():
		_accepted_list.append_text("[color=gray](none)[/color]")
	_rejected_list.clear()
	for entry in turn.rejected:
		_rejected_list.append_text("%s\n  [color=salmon]%s[/color]\n"
				% [_escape(JSON.stringify(entry.action)), _escape(entry.reason)])
	if turn.rejected.is_empty():
		_rejected_list.append_text("[color=gray](none)[/color]")


func _set_controls_enabled(enabled: bool) -> void:
	_input.editable = enabled
	_send_button.disabled = not enabled
	_provider_select.disabled = not enabled


func _append_line(bbcode: String) -> void:
	_log.append_text(bbcode + "\n\n")


static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")


## Canned in-character replies for the fake provider.
func _fake_reply(job: AiJob) -> Dictionary:
	var message := job.user_message.get_slice("The player says to you:\n", 1).to_lower()
	var reply: Dictionary
	if message.contains("work"):
		reply = {
			"speech": "Working on? Only the finest steam-powered weather vane this side of the river! "
					+ "It keeps pointing at the tavern, which is either a fault or very good advice. "
					+ "Come, I'll show you the boiler.",
			"mood": "happy",
			"actions": [{"type": "walk_to", "target": "workshop_boiler"}],
		}
	elif message.contains("give") or message.contains("spare"):
		reply = {
			"speech": "Hmm, a spare cog? I suppose one won't be missed. Don't tell Grindle next door.",
			"mood": "curious",
			"actions": [{"type": "give_item", "item_id": "brass_cog", "count": 1}],
		}
	else:
		reply = {
			"speech": "Mind the sprockets, traveller! Was there something you needed, or did "
					+ "you come to admire the patents?",
			"mood": "curious",
			"actions": [{"type": "none"}],
		}
	return {"text": JSON.stringify(reply), "delay_sec": fake_delay_sec}
