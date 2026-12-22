class_name NpcHearsay
extends RefCounted
## What an NPC has only heard of: a text it has no first-hand knowledge of is
## blurred once, for that NPC, and the result (its telling) is kept in its
## memory (docs/design/knowledge.md, "Rumours"). All static.
##
## The NPC's prompt then holds the telling and never the full text, so the
## NPC is vague because it knows no better, and says the same every time.
##
## A fast model that answers without thinking first tends to retell the text
## with its particulars, so the engine checks each telling ([method
## is_too_exact]) and asks once more for one that is.
##
## Nothing here is about lore: [method telling_of] takes any text under an id
## of the caller's choosing. Rumours of lore entries use
## [method NpcKnowledge.telling_id], news of events
## [method NpcNews.telling_id].

## How long a blur may take, in seconds, a second try included. Shorter than
## the provider's default, because the player is waiting for an answer behind
## it.
const TIMEOUT_SEC := 20.0
## How often a telling is asked for when the ones before were too exact.
const MAX_TRIES := 2
## The most words in a row a telling may have in common with a long text.
const COPIED_MAX := 4
## A telling with this share of the words that carry meaning in a long text
## has kept too much of it. Set on 170 tellings of Gearhaven (#185): the good
## ones that the model thought about first had at most 0.21, and each that
## recited the entry has more or copies it.
const SHARED_LIMIT := 0.22

## The reply format of the blur call.
const SCHEMA := {
	"type": "object",
	"properties": {"telling": {"type": "string"}},
	"required": ["telling"],
	"additionalProperties": false,
}


## What the NPC of [param memory] tells of [param text], which it knows only
## by hearsay: the telling it keeps under [param id], or else a new one,
## blurred from [param text] with a fast-tier request to [param provider] and
## then kept. One that is too exact is thrown away and asked for once more, in
## what is left of the time. [param subject] is what the text is about
## ("Gearhaven"), and [param npc_sheet] the NPC's sheet. Must be awaited.
## "" when there is none: nothing is kept, and the next call tries again.
static func telling_of(id: String, subject: String, text: String, npc_sheet: Dictionary, memory: NpcMemory,
		provider: AiProvider, timeout_sec := 0.0) -> String:
	var kept := memory.recall_telling(id)
	if kept != "":
		return kept
	var time_left := minf(timeout_sec, TIMEOUT_SEC) if timeout_sec > 0.0 else TIMEOUT_SEC
	var why := ""
	for i in MAX_TRIES:
		var start := Time.get_ticks_msec()
		var result: AiResult = await provider.request(blur_system_prompt(npc_sheet),
				blur_message(subject, text, npc_sheet), AiProvider.TIER_FAST, SCHEMA, time_left)
		time_left -= (Time.get_ticks_msec() - start) / 1000.0
		# Another conversation may have had it blurred meanwhile: the first stands.
		kept = memory.recall_telling(id)
		if kept != "":
			return kept
		var telling := tidy(str(result.json.telling)) if result.ok else ""
		why = result.error
		if result.ok and telling == "":
			why = "the telling is empty"
		elif telling.begins_with("{"):
			why = "the telling is wrapped in JSON"  # A fast model does this now and then.
		elif why == "" and is_too_exact(telling, subject, text):
			why = "the telling is too exact"
			if time_left > 0.0:
				continue
		if why == "":
			memory.add_telling(id, telling)
			return telling
		break
	push_warning("NPC %s: no telling of \"%s\" (%s)" % [NpcPromptBuilder.npc_display_name(npc_sheet), id, why])
	return ""


static func blur_system_prompt(npc_sheet: Dictionary) -> String:
	var npc_name := NpcPromptBuilder.npc_display_name(npc_sheet)
	var who := npc_name
	if npc_sheet.has("race") and npc_sheet.has("role"):
		who += ", a %s %s" % [npc_sheet.race, npc_sheet.role]
	var text := ("You work out what hearsay has reached %s, a character in a role-playing game, of something " % who
			+ "they never saw themselves.\n\n")
	var personality := str(npc_sheet.get("personality", "")).strip_edges()
	if personality != "":
		text += "Their personality: %s\n\n" % personality
	text += ("""You are given the truth. Write what is left of it when it reaches %s at tenth hand, \
in one to three short sentences, at most %d characters:
- Vague: most of it is lost on the way. Keep one or two striking things, and the name of the subject; no \
other names, no numbers, no particulars.
- In other words: never reuse a phrase of the truth.
- A little wrong: one of the things you keep has grown in the telling, or got muddled. Invent nothing else.
- Coloured by who tells it: what would stick in the mind of %s, and what they make of it.
For example, "The abbey of Holm has forty monks, who brew a black beer with heather and sell it at the \
midsummer fair" might become "Holm? Some sort of holy house. They say the monks there drink from dawn to dusk."

"telling" is only those sentences, as what they believe; it is not a reply to anyone.""" % [npc_name,
			NpcMemory.MAX_TELLING_CHARS * 4 / 5, npc_name])
	return text


## The truth. After one with particulars to lose comes once more what to do
## with it: with the truth last, the model often answered at once, without
## thinking, and then recited it. A short one (news of an event) goes without:
## there the same words made the telling so vague that a killing became
## "something dreadful" (#185).
static func blur_message(subject: String, text: String, npc_sheet: Dictionary) -> String:
	var message := "The truth about %s:\n%s" % [subject, text]
	if _has_particulars(text):
		message += "\n\nNow write what is left of it when it reaches %s at tenth hand: " % (
				NpcPromptBuilder.npc_display_name(npc_sheet))
		message += "one or two things at most, in other words, the rest lost."
	return message


## Whether [param telling] keeps more of [param text] than hearsay would: more
## than [constant COPIED_MAX] words in a row, or [constant SHARED_LIMIT] of
## its words. Never so for a text without particulars to lose. Pure.
static func is_too_exact(telling: String, subject: String, text: String) -> bool:
	if not _has_particulars(text):
		return false
	var told := _words(telling)
	var in_text := " %s " % " ".join(_words(text))
	for i in told.size() - COPIED_MAX:
		if in_text.contains(" %s " % " ".join(told.slice(i, i + COPIED_MAX + 1))):
			return true
	var ignored := _stems(subject)
	var stems := _stems(text).filter(func(stem: String) -> bool: return not stem in ignored)
	var in_telling := _stems(telling)
	var shared := stems.filter(func(stem: String) -> bool: return stem in in_telling)
	return not stems.is_empty() and shared.size() >= SHARED_LIMIT * stems.size()


## Whether [param text] is longer than a telling may be, as each lore entry
## is; news of an event is one or two plain sentences.
static func _has_particulars(text: String) -> bool:
	return text.length() > NpcMemory.MAX_TELLING_CHARS


## The words of [param text], in lower case and without punctuation.
static func _words(text: String) -> PackedStringArray:
	var plain := ""
	for c in text.to_lower():
		if c.to_upper() != c:
			plain += c
		elif c not in ["'", "’"]:  # "gnomes'" is "gnomes", but "ember-crystal" two words.
			plain += " "
	return plain.split(" ", false)


## The first five letters of each word of [param text] that is long enough to
## carry meaning, once each.
static func _stems(text: String) -> Array[String]:
	var stems: Array[String] = []
	for word in _words(text):
		if word.length() > 3 and not word.left(5) in stems:
			stems.append(word.left(5))
	return stems


## [param telling] on one line and within NpcMemory.MAX_TELLING_CHARS: a
## longer one loses its last sentences, or is cut when its first is too long
## by itself. Pure.
static func tidy(telling: String) -> String:
	var line := " ".join(telling.split("\n", false)).strip_edges()
	if line.length() <= NpcMemory.MAX_TELLING_CHARS:
		return line
	var cut := line.left(NpcMemory.MAX_TELLING_CHARS)
	var end := maxi(cut.rfind(". "), maxi(cut.rfind("! "), cut.rfind("? ")))
	if cut[-1] in [".", "!", "?"]:
		end = cut.length() - 1
	return cut.left(end + 1) if end > 0 else cut.left(-1) + "…"
