class_name NpcConduct
extends RefCounted
## How the player treats an NPC in one conversation (docs/design/law.md,
## "Conduct"). The model tags what it notices: a reply may carry a
## [code]conduct[/code], [code]{"kind": one of KINDS, "severity": 1 to 3}[/code],
## and a [code]will_tell[/code], one of [constant TELLS]. The engine checks both
## ([method problem], [method read]) and records the conduct in the event log
## (WorldEvents), with the NPC and everyone within earshot as witnesses.
##
## NpcBrain holds one for the conversation. The same conduct in several turns
## is one event that happened several times: one piece of news, while the
## patterns ([method pattern_text]) count every time.
##
## News of a threat or of extortion is held back while the player is near
## (WorldEvents.hold; the village releases it), and the NPC tells only those
## it said it would. Whether extortion worked is an engine fact too: what the
## NPC handed over (give_item) goes into the event, and, when the conversation
## is over ([method finish]), into the NPC's memory.

const INSULT := "insult"
const THREAT := "threat"
const EXTORTION := "extortion"
const KINDNESS := "kindness"
const KINDS: Array[String] = [INSULT, THREAT, EXTORTION, KINDNESS]
## The conduct that puts the NPC in fear of telling.
const PRESSURE: Array[String] = [THREAT, EXTORTION]
## What a reply's will_tell may be.
const TELLS: Array[String] = [WorldEvents.TELLS_NO_ONE, WorldEvents.TELLS_FRIENDS, WorldEvents.TELLS_EVERYONE]

# --- The numbers: first guesses ----------------------------------------------

## Severity goes from 1 to this; a reply that gives none means 2.
const MAX_SEVERITY := 3
const DEFAULT_SEVERITY := 2
## What each severity makes of the kind's weight (WorldEvents.KINDS). A mild
## insult weighs so little that nobody passes it on.
const SEVERITY_WEIGHTS: Array[float] = [0.5, 1.0, 1.5]
## Conduct that happened this often is a pattern.
const PATTERN_COUNT := 3

# -----------------------------------------------------------------------------

## The patterns: the kinds of conduct counted together, and what the NPC's
## prompt says of it.
const PATTERNS: Array[Dictionary] = [
	{"kinds": PRESSURE, "text": "They keep threatening you."},
	{"kinds": [INSULT], "text": "They keep picking on you."},
	{"kinds": [KINDNESS], "text": "They have been kind to you time and again."},
]
## The most characters of what was handed over that an event or a fact names.
const HANDED_MAX_CHARS := 80

## kind -> the event recorded for it in this conversation.
var _events := {}
## What the NPC handed over after the player extorted it: item name -> count.
var _handed := {}


## Why [param value] is not a reply's "conduct", or "".
static func problem(value: Variant) -> String:
	if not value is Dictionary:
		return "it must be an object, got %s" % JSON.stringify(value)
	if not value.get("kind") is String or not value.kind in KINDS:
		return "\"kind\" must be one of %s, got %s" % [", ".join(KINDS), JSON.stringify(value.get("kind"))]
	var severity: Variant = value.get("severity", DEFAULT_SEVERITY)
	if not (severity is int or severity is float) or not is_finite(severity):
		return "\"severity\" must be a number, got %s" % JSON.stringify(severity)
	return ""


## The conduct in [param value], which [method problem] has nothing against,
## with the severity rounded and bounded:
## [code]{"kind": String, "severity": int}[/code].
static func read(value: Dictionary) -> Dictionary:
	return {"kind": value.kind,
			"severity": clampi(roundi(float(value.get("severity", DEFAULT_SEVERITY))), 1, MAX_SEVERITY)}


## Records what [param turn] shows of the player's conduct to [param npc] (its
## sheet) in [param log]. [param hooks] say where it is and who hears it.
func note(turn: NpcTurnResult, npc: Dictionary, log: WorldEvents, world: NpcPromptBuilder.WorldDataScript,
		hooks: NpcWorldHooks) -> void:
	if not turn.conduct.is_empty():
		_record(turn.conduct, npc, log, world, hooks)
	if turn.will_tell != "":
		for kind in PRESSURE:
			if _events.has(kind):
				log.set_tells(_events[kind], str(npc.id), turn.will_tell)
		if is_pressed():
			NpcSuspicion.set_tells(str(npc.id), turn.will_tell, log)
	if not _events.has(EXTORTION):
		return
	for action in turn.accepted:
		if action.type == NpcActionRegistry.GIVE_ITEM:
			var item_name := world.item_name(action.item_id)
			_handed[item_name] = int(_handed.get(item_name, 0)) + NpcActionRegistry.item_count(action)
	if not _handed.is_empty():
		_events[EXTORTION].detail = "Handed over: %s." % _handed_text()


func _record(conduct: Dictionary, npc: Dictionary, log: WorldEvents, world: NpcPromptBuilder.WorldDataScript,
		hooks: NpcWorldHooks) -> void:
	var kind: String = conduct.kind
	var weight: float = WorldEvents.KINDS[kind].weight * SEVERITY_WEIGHTS[conduct.severity - 1]
	var witnesses := {str(npc.id): true}
	for id in hooks.bystanders(npc):
		witnesses[id] = true
	if _events.has(kind):
		log.repeat(_events[kind], weight)
		for id: String in witnesses:
			log.add_witness(_events[kind], id, true)
		return
	var place := hooks.whereabouts(npc)
	if place == "":
		place = str(world.village_of(npc).get("id", ""))
	var event := log.record(kind, WorldEvents.PLAYER, str(npc.id), place, witnesses, weight)
	if event.is_empty():
		return
	_events[kind] = event
	if kind in PRESSURE:
		log.hold(event)


## Whether the player threatened or extorted the NPC in this conversation,
## before now.
func is_pressed() -> bool:
	return PRESSURE.any(func(kind: String) -> bool: return _events.has(kind))


## The conversation is over: when the player extorted the NPC in it, whether
## the NPC gave in or stood firm goes into [param memory], through remember's
## checks, so that it is consistent next time.
func finish(memory: NpcMemory) -> void:
	if not _events.has(EXTORTION):
		return
	var fact := "They threatened you until you gave in and handed over %s." % _handed_text()
	if _handed.is_empty():
		_events[EXTORTION].detail = "Nothing was handed over."
		fact = "They threatened you to make you hand something over; you stood firm and gave nothing."
	if NpcActionRegistry.remember_error({"fact": fact}, memory) == "":
		memory.add_fact(fact)
	_events.clear()
	_handed.clear()


func _handed_text() -> String:
	var things := PackedStringArray()
	for item_name: String in _handed:
		things.append("%s x%d" % [item_name, _handed[item_name]])
	var text := ", ".join(things)
	return text if text.length() <= HANDED_MAX_CHARS else text.left(HANDED_MAX_CHARS - 1) + "…"


## What [param npc_id]'s prompt says of how the player keeps treating it, from
## every conversation in [param log]; "" without a pattern.
static func pattern_text(log: WorldEvents, npc_id: String) -> String:
	var lines := PackedStringArray()
	for pattern in PATTERNS:
		if log.count(pattern.kinds, WorldEvents.PLAYER, npc_id) >= PATTERN_COUNT:
			lines.append(pattern.text)
	return " ".join(lines)


## What every prompt in [param village] (its world data) says of the player:
## "People in Mossbrook say they bully folk." "" when they have no name there.
static func reputation_text(log: WorldEvents, village: Dictionary) -> String:
	var kind := log.reputation(str(village.get("id", "")))
	return "People in %s say they %s." % [village.name, WorldEvents.KINDS[kind].said] if kind != "" else ""
