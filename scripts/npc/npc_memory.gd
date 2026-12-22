class_name NpcMemory
extends RefCounted
## What one NPC remembers of the player, across conversations and play
## sessions (docs/design/npcs.md, "NPC memory"). It is saved as
## npc_memory/<npc id>.json in a save slot (see SaveSystem).
##
## Three layers:
## 1. [member recent]: the last interactions, verbatim, with the game time
##    they happened at. NpcBrain adds a line for everything said.
## 2. [member summary]: the older history, in the NPC's own words. When
##    [member recent] grows past [member recent_threshold_chars],
##    [method compact] folds its oldest lines into the summary with a
##    fast-tier LLM call, and drops them from [member recent]. Compaction
##    runs in the background after a conversation closes, never during one.
## 3. [member facts] and [member attitude]: up to [constant MAX_FACTS]
##    permanent facts about the player, which the NPC adds itself with the
##    `remember` action, and a score of how the NPC feels about the player,
##    moved a bounded step each turn. Facts are never folded into the
##    summary. When there are more than [constant MAX_FACTS] (up to
##    [constant FACT_OVERFLOW] more may wait), the next compaction asks which
##    are the least important and forgets those.
##
## Beside them, [member tellings]: what the NPC has only heard of (a far
## place, say), in the words it keeps telling it in (NpcHearsay). They are
## not about the player, and compaction leaves them alone.
##
## And [member grievances]: what the player did to the NPC, or to someone it cares
## about (NpcGrievances). Each is a ceiling on the attitude that neither words nor
## time lift; only what the player does for the NPC raises it
## ([method deed_done]).
##
## A line in [member recent]:
## [code]{"speaker": "player" or "npc", "text": String, "day": int, "time": "HH:MM"}[/code].
## A fact: [code]{"fact": String, "day": int, "time": "HH:MM"}[/code].
## A telling: [code]{"id": String, "telling": String, "day": int, "time": "HH:MM"}[/code].
## A grievance: [code]{"about": event id, "what": String, "base": int, "deeds": int,
## "day": int, "time": "HH:MM"}[/code], "base" being its ceiling before any deeds.
## Each may carry an optional [code]"source"[/code] (an NPC id), for facts
## and lines heard from someone else rather than first-hand (gossip, later);
## when it is absent the NPC was there.

## Emitted when a compaction is done; [param ok] is false when it failed
## (the memory is then unchanged and is compacted again next time).
signal compacted(ok: bool)

const SETTING_RECENT_THRESHOLD := "rpg/memory/recent_threshold_chars"
## How many characters of verbatim lines [member recent] holds before it is
## compacted.
const DEFAULT_RECENT_THRESHOLD := 1500
## The most facts the NPC keeps for good.
const MAX_FACTS := 8
## How many facts may wait above [constant MAX_FACTS] for the next
## compaction to pick the ones to forget; beyond that, `remember` is refused.
const FACT_OVERFLOW := 2
## The longest fact, in characters.
const MAX_FACT_CHARS := 140
## The longest summary, in characters; a longer one from the model is cut.
const SUMMARY_MAX_CHARS := 1000
## The most tellings the NPC keeps; one more makes it forget the one that has
## not come up for longest.
const MAX_TELLINGS := 24
## The longest telling, in characters.
const MAX_TELLING_CHARS := 280
const ATTITUDE_MIN := -100
const ATTITUDE_MAX := 100
## The most the attitude moves in one turn, either way.
const MAX_ATTITUDE_DELTA := 10
## How a turn's mood moves the attitude when the reply has no
## attitude_delta.
const MOOD_NUDGE := {"happy": 1, "annoyed": -1, "angry": -2}
## How far one deed raises the ceiling of every grievance.
const DEED_STEP := 10
## A grievance whose ceiling has come up to this is made up for, and no ceiling
## any more: from here on an NPC is devoted.
const FORGIVEN_FROM := 60

## The reply format of the compaction call.
const COMPACTION_SCHEMA := {
	"type": "object",
	"properties": {
		"summary": {"type": "string"},
		"drop_facts": {"type": "array", "items": {"type": "integer"}},
	},
	"required": ["summary", "drop_facts"],
	"additionalProperties": false,
}

## The NPC this memory belongs to.
var npc_id := ""
## Layer 1: verbatim lines, oldest first.
var recent: Array[Dictionary] = []
## Layer 2: the older history in the NPC's words; "" before the first
## compaction.
var summary := ""
## Layer 3: permanent facts about the player, oldest first.
var facts: Array[Dictionary] = []
## Layer 3: how the NPC feels about the player, from [constant ATTITUDE_MIN]
## (hostile) to [constant ATTITUDE_MAX] (devoted). 0 is a stranger.
var attitude := 0
## What the NPC knows by hearsay, as it tells it; the one that came up last
## is at the end.
var tellings: Array[Dictionary] = []
## What the NPC holds against the player, oldest first, those that are made up for
## included: they do not come back.
var grievances: Array[Dictionary] = []
## The gifts that counted as a deed ([method note_gift]):
## [code]{"id": item id, "day": int}[/code].
var gifts: Array[Dictionary] = []
## The NPC's mood when it last spoke to the player.
var last_mood := "neutral"
## When [member recent] holds more characters than this, it needs compacting.
var recent_threshold_chars := DEFAULT_RECENT_THRESHOLD
## Where timestamps come from: the GameClock or a stand-in with "day" and
## "hour"; null stamps day 0, "".
var clock: Object
## True while a compaction is running.
var compacting := false


func _init(id := "") -> void:
	npc_id = id
	recent_threshold_chars = int(ProjectSettings.get_setting(SETTING_RECENT_THRESHOLD,
			DEFAULT_RECENT_THRESHOLD))


## True when the NPC knows nothing of the player (whatever it has heard of
## the world: [member tellings] do not count).
func is_empty() -> bool:
	return recent.is_empty() and summary == "" and facts.is_empty() and attitude == 0 and grievances.is_empty()


## Forgets everything.
func clear() -> void:
	recent.clear()
	summary = ""
	facts.clear()
	attitude = 0
	tellings.clear()
	grievances.clear()
	gifts.clear()
	last_mood = "neutral"


## The game time now, as [code]{"day": int, "time": "HH:MM"}[/code].
func timestamp() -> Dictionary:
	if clock == null:
		return {"day": 0, "time": ""}
	return {"day": int(clock.day), "time": TimeOfDay.format(clock.hour)}


## Adds a verbatim line to [member recent] and returns it. [param speaker] is
## "player" or "npc".
func add_line(speaker: String, text: String, source := "") -> Dictionary:
	var line := {"speaker": speaker, "text": text}
	line.merge(timestamp())
	if source != "":
		line.source = source
	recent.append(line)
	return line


## How many characters of text [member recent] holds.
func recent_chars() -> int:
	var n := 0
	for line in recent:
		n += str(line.get("text", "")).length()
	return n


## "" when [param fact] may be remembered, otherwise why not: it must be a
## non-blank string of at most [constant MAX_FACT_CHARS] characters, not a
## fact the NPC holds already, and there must be room.
func check_fact(fact: Variant) -> String:
	var err := fact_shape_error(fact)
	if err != "":
		return err
	var text: String = fact.strip_edges()
	for held in facts:
		if str(held.fact).strip_edges().to_lower() == text.to_lower():
			return "already remembered"
	if facts.size() >= MAX_FACTS + FACT_OVERFLOW:
		return "memory is full until it is tidied"
	return ""


## "" when [param fact] is a non-blank string of at most
## [constant MAX_FACT_CHARS] characters, otherwise why not. Pure.
static func fact_shape_error(fact: Variant) -> String:
	if not fact is String:
		return "\"fact\" must be a string, got %s" % JSON.stringify(fact)
	var text: String = fact.strip_edges()
	if text == "":
		return "\"fact\" is empty"
	if text.length() > MAX_FACT_CHARS:
		return "\"fact\" is %d characters long; the most is %d" % [text.length(), MAX_FACT_CHARS]
	return ""


## Adds a fact that [method check_fact] accepted; returns it.
func add_fact(fact: String, source := "") -> Dictionary:
	var entry := {"fact": fact.strip_edges()}
	entry.merge(timestamp())
	if source != "":
		entry.source = source
	facts.append(entry)
	return entry


## The telling the NPC keeps under [param id], or "". It counts as having
## come up now, so it is the last to be forgotten.
func recall_telling(id: String) -> String:
	for i in tellings.size():
		if tellings[i].id == id:
			tellings.append(tellings.pop_at(i))
			return tellings[-1].telling
	return ""


## Keeps [param telling] (cut at [constant MAX_TELLING_CHARS]) under
## [param id], in place of an earlier one; see [constant MAX_TELLINGS].
func add_telling(id: String, telling: String) -> void:
	tellings.assign(tellings.filter(func(held: Dictionary) -> bool: return held.id != id))
	var entry := {"id": id, "telling": telling.left(MAX_TELLING_CHARS)}
	entry.merge(timestamp())
	tellings.append(entry)
	while tellings.size() > MAX_TELLINGS:
		tellings.pop_front()


## Every telling by its id: [code]{id: telling}[/code].
func tellings_by_id() -> Dictionary:
	var by_id := {}
	for entry in tellings:
		by_id[entry.id] = entry.telling
	return by_id


## Moves the attitude after a turn: by [param delta] (the reply's
## attitude_delta: a number, rounded) when it is one, otherwise by the
## [param mood]'s nudge; at most [constant MAX_ATTITUDE_DELTA] either way,
## and never out of [[constant ATTITUDE_MIN], [method attitude_ceiling]].
## Also records the mood. Returns how far the attitude moved.
func change_attitude(delta: Variant, mood: String) -> int:
	var step: int
	if (delta is float or delta is int) and is_finite(float(delta)):
		step = roundi(float(delta))
	else:
		step = int(MOOD_NUDGE.get(mood, 0))
	step = clampi(step, -MAX_ATTITUDE_DELTA, MAX_ATTITUDE_DELTA)
	var before := attitude
	attitude = clampi(attitude + step, ATTITUDE_MIN, attitude_ceiling())
	last_mood = mood
	return attitude - before


## The best the NPC can feel about the player now: the lowest ceiling of its
## grievances.
func attitude_ceiling() -> int:
	var held := worst_grievance()
	return ATTITUDE_MAX if held.is_empty() else ceiling_of(held)


## The ceiling [param grievance] sets on the attitude.
static func ceiling_of(grievance: Dictionary) -> int:
	return clampi(grievance.base + grievance.deeds * DEED_STEP, ATTITUDE_MIN, ATTITUDE_MAX)


## The grievance with the lowest ceiling that is not made up for, or {}.
func worst_grievance() -> Dictionary:
	var worst := {}
	for held in grievances:
		if ceiling_of(held) < FORGIVEN_FROM and (worst.is_empty() or ceiling_of(held) < ceiling_of(worst)):
			worst = held
	return worst


## The NPC holds the event [param about] ([param what], in words) against the
## player: at once, its attitude is no better than [param base]. An event it holds
## against them already stays as it is, unless it has become worse.
func add_grievance(about: String, what: String, base: int) -> void:
	var known := grievances.filter(func(held: Dictionary) -> bool: return held.about == about)
	if known.is_empty():
		var held := {"about": about, "what": what, "base": base, "deeds": 0}
		held.merge(timestamp())
		grievances.append(held)
	else:
		known[0].base = mini(known[0].base, base)
	attitude = mini(attitude, attitude_ceiling())


## The NPC no longer thinks the player did [param about].
func drop_grievance(about: String) -> void:
	grievances.assign(grievances.filter(func(held: Dictionary) -> bool: return held.about != about))


## The player did something for the NPC that the engine saw done: every grievance's
## ceiling is a step higher. The attitude itself is still the NPC's to change.
func deed_done() -> void:
	for held in grievances:
		if ceiling_of(held) < FORGIVEN_FROM:
			held.deeds += 1


## Whether [param item] is a gift that counts as a deed, if the player gives it to
## the NPC now: something better than the commonest goods (tier 2), that is
## nobody else's, of a kind they have not given it before, once a day. Notes it if so.
func note_gift(item: Item) -> bool:
	var day: int = timestamp().day
	if item.tier < 2 or item.owner != "" or gifts.any(func(gift: Dictionary) -> bool:
			return gift.id == item.id or gift.day == day):
		return false
	gifts.append({"id": item.id, "day": day})
	return true


## The attitude in a word.
func attitude_label() -> String:
	return label_for_attitude(attitude)


static func label_for_attitude(score: int) -> String:
	if score <= -60:
		return "hostile"
	if score <= -20:
		return "wary"
	if score < 20:
		return "neutral"
	if score < 60:
		return "friendly"
	return "devoted"


## Whether [method compact] has work to do: too many characters in
## [member recent], or too many facts.
func needs_compaction() -> bool:
	return recent_chars() > recent_threshold_chars or facts.size() > MAX_FACTS


## How many of the oldest lines a compaction folds into the summary: enough
## to bring [member recent] down to half of [member recent_threshold_chars];
## 0 while it is under the threshold.
func lines_to_fold() -> int:
	var total := recent_chars()
	if total <= recent_threshold_chars:
		return 0
	var keep := recent_threshold_chars / 2
	var count := 0
	while count < recent.size() and total > keep:
		total -= str(recent[count].get("text", "")).length()
		count += 1
	return count


## Compacts the memory with a fast-tier call to [param provider], when it
## needs it ([method needs_compaction]): the oldest lines of [member recent]
## are folded into a rewritten [member summary] and removed, and if there
## are more than [constant MAX_FACTS] facts, the ones the model calls least
## important are forgotten. [param npc_sheet] is the NPC's sheet, for the
## prompt. Must be awaited (or left running in the background). Returns
## true when the memory was compacted; on a failed call nothing changes.
func compact(provider: AiProvider, npc_sheet: Dictionary, timeout_sec := 0.0) -> bool:
	if compacting or not needs_compaction():
		return false
	compacting = true
	var folded := recent.slice(0, lines_to_fold())
	var held_facts := facts.duplicate()
	var excess := maxi(held_facts.size() - MAX_FACTS, 0)
	var result: AiResult = await provider.request(
			compaction_system_prompt(npc_sheet),
			compaction_message(npc_sheet, summary, folded, held_facts, excess),
			AiProvider.TIER_FAST, COMPACTION_SCHEMA, timeout_sec)
	compacting = false

	var new_summary := str(result.json.summary).strip_edges() if result.ok else ""
	var why := ""
	if not result.ok:
		why = result.error
	elif new_summary == "" and not folded.is_empty():
		why = "the summary is empty"
	elif new_summary.begins_with("{"):
		why = "the summary is wrapped in JSON"  # A fast model does this now and then.
	else:
		# Only compaction removes lines, so the folded ones are still the
		# first; unless the memory was replaced meanwhile (a save was loaded).
		for i in folded.size():
			if i >= recent.size() or not is_same(recent[i], folded[i]):
				why = "the memory changed while it was being compacted"
				break
	if why != "":
		push_warning("NpcMemory %s: compaction failed (%s)" % [npc_id, why])
		compacted.emit(false)
		return false

	summary = new_summary.left(SUMMARY_MAX_CHARS)
	for i in folded.size():
		recent.pop_front()
	if excess > 0:
		for fact in facts_to_drop(held_facts, result.json.drop_facts, excess):
			var at := -1
			for i in facts.size():
				if is_same(facts[i], fact):
					at = i
			if at >= 0:
				facts.remove_at(at)
	compacted.emit(true)
	return true


## The [param count] facts of [param held] to forget: the ones the model
## named in [param drop_numbers] (1-based, as the prompt numbers them),
## ignoring repeats and numbers out of range, then the oldest others if it
## named too few. Pure.
static func facts_to_drop(held: Array, drop_numbers: Variant, count: int) -> Array:
	var chosen: Array = []
	if drop_numbers is Array:
		for n in drop_numbers:
			if chosen.size() >= count:
				break
			if not (n is float or n is int):
				continue
			var i := int(n) - 1
			if i >= 0 and i < held.size() and not chosen.any(func(f: Variant) -> bool: return is_same(f, held[i])):
				chosen.append(held[i])
	for fact in held:
		if chosen.size() >= count:
			break
		if not chosen.any(func(f: Variant) -> bool: return is_same(f, fact)):
			chosen.append(fact)
	return chosen


static func compaction_system_prompt(npc_sheet: Dictionary) -> String:
	var npc_name := NpcPromptBuilder.npc_display_name(npc_sheet)
	var who := npc_name
	if npc_sheet.has("race") and npc_sheet.has("role"):
		who += ", a %s %s" % [npc_sheet.race, npc_sheet.role]
	var text := ("You keep the private memory of %s, a character in a role-playing game. " % who
			+ "You rewrite their summary of their dealings with the player.\n\n")
	var personality := str(npc_sheet.get("personality", "")).strip_edges()
	if personality != "":
		text += "Their personality: %s\n\n" % personality
	text += ("""Write the summary in the first person, as %s, in their own voice: what happened between you \
and the player, what the player said and did, and how you felt about it. Keep what will matter later \
(names, promises, deeds, quarrels, favours); leave out small talk. Keep everything that is in the old \
summary and still matters. At most %d characters.

"summary" is only the text of the new summary. "drop_facts" holds the numbers of the facts \
to forget, when you are asked to; otherwise it is empty.""" % [npc_name, SUMMARY_MAX_CHARS * 4 / 5])
	return text


static func compaction_message(npc_sheet: Dictionary, old_summary: String, folded: Array,
		held_facts: Array, excess: int) -> String:
	var npc_name := NpcPromptBuilder.npc_display_name(npc_sheet)
	var parts := PackedStringArray()
	parts.append("Your summary so far:\n" + (old_summary if old_summary.strip_edges() != "" else "(none yet)"))
	if folded.is_empty():
		parts.append("There are no new talks to fold in: keep the summary as it is.")
	else:
		var lines := PackedStringArray()
		for line in folded:
			lines.append("[%s] %s: %s" % [when_text(line),
					npc_name if str(line.get("speaker", "")) == "npc" else "Player", str(line.get("text", ""))])
		parts.append("Older talks with the player, to fold into the summary (oldest first):\n" + "\n".join(lines))
	if not held_facts.is_empty():
		var listed := PackedStringArray()
		for i in held_facts.size():
			listed.append("%d. %s" % [i + 1, held_facts[i].fact])
		parts.append("Facts you hold on to for good (they are kept apart; do not repeat them in the summary):\n"
				+ "\n".join(listed))
	if excess > 0:
		parts.append("You can only hold %d facts. In \"drop_facts\", name the numbers of the %d least important ones, to forget."
				% [MAX_FACTS, excess])
	else:
		parts.append("Leave \"drop_facts\" empty.")
	return "\n\n".join(parts)


## "day 3, 14:05" for a line or fact; "" when it has no game time.
static func when_text(entry: Dictionary) -> String:
	var day := int(entry.get("day", 0))
	var time := str(entry.get("time", ""))
	if day <= 0:
		return time
	return "day %d, %s" % [day, time] if time != "" else "day %d" % day


## The memory as JSON-ready data (the npc_memory/<id>.json file).
func to_dict() -> Dictionary:
	return {
		"npc_id": npc_id,
		"attitude": attitude,
		"attitude_label": attitude_label(),
		"last_mood": last_mood,
		"facts": facts.duplicate(true),
		"summary": summary,
		"recent": recent.duplicate(true),
		"tellings": tellings.duplicate(true),
		"grievances": grievances.duplicate(true),
		"gifts": gifts.duplicate(true),
	}


## Replaces the memory with [param data] from [method to_dict] (or a
## hand-edited file): unknown keys are ignored, missing ones start empty,
## and numbers come back as ints (JSON has only floats).
func from_dict(data: Dictionary) -> void:
	clear()
	attitude = clampi(int(data.get("attitude", 0)), ATTITUDE_MIN, ATTITUDE_MAX)
	last_mood = str(data.get("last_mood", "neutral"))
	summary = str(data.get("summary", "")).left(SUMMARY_MAX_CHARS)
	for entry in data.get("facts", []):
		if entry is Dictionary and entry.has("fact"):
			facts.append(_entry(entry, "fact"))
	for entry in data.get("recent", []):
		if entry is Dictionary and entry.has("text"):
			var line := {"speaker": "npc" if str(entry.get("speaker", "")) == "npc" else "player"}
			line.merge(_entry(entry, "text"))
			recent.append(line)
	for entry in data.get("tellings", []):
		if entry is Dictionary and str(entry.get("id", "")) != "" and str(entry.get("telling", "")) != "":
			var telling := {"id": str(entry.id)}
			telling.merge(_entry(entry, "telling"))
			telling.telling = telling.telling.left(MAX_TELLING_CHARS)
			tellings.append(telling)
	tellings = tellings.slice(-MAX_TELLINGS)
	for entry in data.get("grievances", []):
		if entry is Dictionary and str(entry.get("about", "")) != "" and entry.has("what"):
			var held := {"about": str(entry.about), "base": int(entry.get("base", 0)),
					"deeds": maxi(int(entry.get("deeds", 0)), 0)}
			held.merge(_entry(entry, "what"))
			grievances.append(held)
	for entry in data.get("gifts", []):
		if entry is Dictionary and entry.has("id"):
			gifts.append({"id": str(entry.id), "day": int(entry.get("day", 0))})
	attitude = mini(attitude, attitude_ceiling())


static func _entry(data: Dictionary, text_key: String) -> Dictionary:
	var entry := {text_key: str(data[text_key]), "day": int(data.get("day", 0)), "time": str(data.get("time", ""))}
	if str(data.get("source", "")) != "":
		entry.source = str(data.source)
	return entry
