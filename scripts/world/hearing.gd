class_name Hearing
extends RefCounted
## One hearing (docs/design/law.md, "The council hearing"): the player answers a
## summons before those who keep the law in a village, all of them together. The
## Conversation shows it; the village opens it.
##
## [codeblock]
## var hearing := Hearing.new(law, case, {"marta": her_brain, "fizzwick": his_brain})
## var turn := await hearing.say("I was at the well all morning.")  # One of them answers.
## await hearing.conclude()  # The others give their last word, and the verdict falls.
## [/codeblock]
##
## All of them hear what the player says, and one answers: the one the player names,
## or else the one who has been silent longest ([method speaker_for]). Each thinks
## with a NpcBrain of its own, so each goes only by its own knowledge of the matter,
## its own suspicion and its own memory, beside the reports the council was given
## ([method brief]).
##
## Every reply carries a lean, one of [constant LEANS]. What counts is the lean of
## each after the player's last words: when the hearing is over ([method is_over]), or
## the player leaves ([method leave]), whoever has not answered those gives a closing
## word with its lean. LawBook makes the verdict of them (LawBook.pronounce). Someone
## whose closing word fails leans as far as it suspects the player, so that a
## hearing always ends in a verdict.

## Emitted when the hearing is over and the verdict has been applied.
signal concluded
## Emitted when the turn that was running is done, and when a closing word is in.
signal _moved_on

## What a member can be for, the mildest first.
const ACQUIT := "acquit"
const MILD := "mild"
const HARSH := "harsh"
const LEANS: Array[String] = [ACQUIT, MILD, HARSH]
## How many times the player speaks for each member there is; then the council has
## heard enough.
const STATEMENTS_EACH := 2
## What the prompt says of the reply's lean.
const REPLY_TEXT := "- \"lean\": what you are for now, always: \"acquit\" (let it rest: you do not believe they did " \
		+ "it, or it is made good), \"mild\" (a mild penalty) or \"harsh\" (a harsh one)."

## The case the player answers for (LawBook.cases).
var case: Dictionary
## The ids of the members who sit there.
var members: Array[String] = []
## What each member who has spoken since the player's last words is for: id -> lean.
var leans := {}
## The closing words that were given: id -> what that member said.
var words := {}
## Whether the player has left.
var left := false

var _law: LawBook
## Member id -> NpcBrain.
var _brains: Dictionary
## How many times the player has spoken, and after which of them each member
## answered last.
var _statements := 0
var _answered := {}
var _speaking: NpcBrain
var _concluding := false


## [param brains] are the members' (id -> NpcBrain), the one who opens first.
func _init(law: LawBook, the_case: Dictionary, brains: Dictionary) -> void:
	_law = law
	case = the_case
	_brains = brains
	members.assign(brains.keys())
	for id in members:
		_brains[id].hearing = {"text": brief(id), "about": case.about}


## The reply format: that of any talk, with the lean.
static func schema() -> Dictionary:
	var result := NpcBrain.RESPONSE_SCHEMA.duplicate(true)
	result.properties["lean"] = {"type": "string", "enum": LEANS}
	result.required.append("lean")
	return result


## What the prompt of [param id] says of the hearing: who sits there, what the
## council was told, and how to judge. What it knows itself is elsewhere in its
## prompt (NpcNews).
func brief(id: String) -> String:
	var law := _law.law_of(case.village)
	var others := members.filter(func(other: String) -> bool: return other != id).map(_name)
	return """You are one of %s, sitting in judgement%s. You summoned the player, and they stand before you to answer \
for this.
How you keep the law: %s

What was reported to all of you:
%s

Hear them out, question them, and weigh what they say against the reports and what you know yourself: an account \
that is plausible, or that someone can vouch for, counts for them; silence, or a story that does not hold together, \
counts against them. You speak for yourself alone. Do not announce a penalty: the verdict is made of what each of \
you is for, at the end.""" % [law.called, " with " + " and ".join(others) if not others.is_empty() else "", law.manner,
			_law.case_text(case)]


## Who answers [param text]: the member it names, or the one who has been silent
## longest.
func speaker_for(text: String) -> String:
	var asked := members.filter(func(id: String) -> bool:
		return NpcKnowledge.has_word(text, _name(id).get_slice(" ", 0)))
	if asked.is_empty():
		asked = members
	var speaker: String = asked[0]
	for id: String in asked:
		if _answered.get(id, 0) < _answered.get(speaker, 0):
			speaker = id
	return speaker


## The player says [param text]; all of them hear it, and [method speaker_for]
## answers. Like NpcBrain.take_turn, which [param on_speech] and [param on_mood] are for. An answer that
## fails does not count: the player may say it again. Must be awaited.
func say(text: String, on_speech := Callable(), on_mood := Callable()) -> NpcTurnResult:
	var id := speaker_for(text)
	_speaking = _brains[id]
	var turn: NpcTurnResult = await _speaking.take_turn(text, on_speech, Callable(), on_mood)
	if not turn.fallback:
		_statements += 1
		_answered[id] = _statements
		leans = {id: turn.lean}  # The others have yet to make up their minds about this.
		for other in members:
			if other != id:
				_brains[other].overhear(text)
				if not left:
					_brains[other].overhear(turn.speech, _name(id))
	_speaking = null
	_moved_on.emit()
	return turn


## Whether the council has heard enough.
func is_over() -> bool:
	return statements_left() <= 0


## How many times the player may still speak.
func statements_left() -> int:
	return STATEMENTS_EACH * members.size() - _statements


## The player leaves: they are judged by what was said so far.
func leave() -> void:
	left = true
	if _speaking != null:
		_speaking.abandon_turn()
	conclude()


## Ends the hearing: has the members who have not answered the player's last words
## give a closing word, all at once, and the law pronounce the verdict. Must be
## awaited; does nothing when it is ending already.
func conclude() -> void:
	if _concluding:
		return
	_concluding = true
	while _speaking != null:
		await _moved_on
	var asked := members.filter(func(id: String) -> bool: return not leans.has(id))
	for id: String in asked:
		_close(id)
	while leans.size() < members.size():
		await _moved_on
	for id in members:
		_brains[id].finish()
	var in_order := {}
	for id in members:
		in_order[id] = leans[id]
	leans = in_order
	var first: NpcBrain = _brains[members[0]]
	_law.pronounce(case, leans, first.registry.hooks.bystanders(first.npc))
	concluded.emit()


func _close(id: String) -> void:
	var turn: NpcTurnResult = await _brains[id].closing_word(_cue(), left)
	if not turn.fallback:
		words[id] = turn.speech
	leans[id] = turn.lean if turn.lean in LEANS else _lean_by_suspicion(id)
	_moved_on.emit()


func _cue() -> String:
	var why := "You have all heard enough."
	if left:
		why = "The player has left%s." % ("" if _statements > 0 else " without a word in their defence")
	return "%s The hearing is over. Say in one or two sentences what you make of it, and give your lean." % why


## How [param id] leans when there is no answer to go by: as far as it suspects the
## player.
func _lean_by_suspicion(id: String) -> String:
	var brain: NpcBrain = _brains[id]
	var event := brain.events.get_event(case.about)
	var suspicion := NpcSuspicion.of(event, id, brain.events) if not event.is_empty() else 0
	if suspicion >= NpcSuspicion.CONFRONT:
		return HARSH
	return MILD if suspicion >= NpcSuspicion.REFUSE_TRADE else ACQUIT


func _name(id: String) -> String:
	return NpcPromptBuilder.npc_display_name(_brains[id].npc)
