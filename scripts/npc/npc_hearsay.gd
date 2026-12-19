class_name NpcHearsay
extends RefCounted
## What an NPC has only heard of: a text it has no first-hand knowledge of is
## blurred once, for that NPC, and the result (its telling) is kept in its
## memory (docs/DESIGN.md, "Rumours"). All static.
##
## The NPC's prompt then holds the telling and never the full text, so the
## NPC is vague because it knows no better, and says the same every time.
##
## Nothing here is about lore: [method telling_of] takes any text under an id
## of the caller's choosing. Rumours of lore entries use
## [method NpcKnowledge.telling_id], news of events
## [method NpcNews.telling_id].

## How long a blur may take, in seconds. Shorter than the provider's
## default, because the player is waiting for an answer behind it.
const TIMEOUT_SEC := 20.0

## The reply format of the blur call.
const SCHEMA := {
	"type": "object",
	"properties": {"telling": {"type": "string"}},
	"required": ["telling"],
	"additionalProperties": false,
}


## What the NPC of [param memory] tells of [param text], which it knows only
## by hearsay: the telling it keeps under [param id], or else a new one,
## blurred from [param text] with one fast-tier request to
## [param provider] and then kept. [param subject] is what the text is about
## ("Gearhaven"), and [param npc_sheet] the NPC's sheet. Must be awaited.
## "" when the request failed: nothing is kept, and the next call tries
## again.
static func telling_of(id: String, subject: String, text: String, npc_sheet: Dictionary, memory: NpcMemory,
		provider: AiProvider, timeout_sec := 0.0) -> String:
	var kept := memory.recall_telling(id)
	if kept != "":
		return kept
	var result: AiResult = await provider.request(blur_system_prompt(npc_sheet), blur_message(subject, text),
			AiProvider.TIER_FAST, SCHEMA, minf(timeout_sec, TIMEOUT_SEC) if timeout_sec > 0.0 else TIMEOUT_SEC)
	# Another conversation may have had it blurred meanwhile: the first stands.
	kept = memory.recall_telling(id)
	if kept != "":
		return kept
	var telling := tidy(str(result.json.telling)) if result.ok else ""
	var why := result.error
	if result.ok and telling == "":
		why = "the telling is empty"
	elif telling.begins_with("{"):
		why = "the telling is wrapped in JSON"  # A fast model does this now and then.
	if why != "":
		push_warning("NPC %s: no telling of \"%s\" (%s)" % [NpcPromptBuilder.npc_display_name(npc_sheet), id, why])
		return ""
	memory.add_telling(id, telling)
	return telling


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


static func blur_message(subject: String, text: String) -> String:
	return "The truth about %s:\n%s" % [subject, text]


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
