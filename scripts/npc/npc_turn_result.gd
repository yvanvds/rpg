class_name NpcTurnResult
extends RefCounted
## What came of one NPC conversation turn (see NpcBrain.take_turn).

## What the NPC says. On a fallback, a narration line such as
## "Fizzwick seems lost in thought."
var speech := ""
## In a turn with a lookup, the line the NPC said first, while it thought;
## [member speech] is then the answer (or the fallback line). "" otherwise.
var stall := ""
## The id of the lore entry the NPC looked up; "" for none.
var looked_up := ""
## One of NpcBrain.MOODS.
var mood := "neutral"
## Actions that passed validation and were applied, as the model sent them
## (from both replies, in a turn with a lookup).
var accepted: Array[Dictionary] = []
## Actions that were dropped: [code]{"action": <as sent>, "reason": String}[/code].
var rejected: Array[Dictionary] = []
## How the player treated the NPC this turn, as the NPC took it:
## [code]{"kind": String, "severity": int}[/code] (NpcConduct), or {} for
## nothing out of the ordinary.
var conduct := {}
## Whom the NPC means to tell of it once the player has gone (one of
## NpcConduct.TELLS), or "" when it did not say.
var will_tell := ""
## How the player's account of something moved the NPC's suspicion of them
## (NpcSuspicion): [code]{"event": event id, "delta": int}[/code], the delta as
## far as it took effect; {} for nothing.
var suspicion_delta := {}
## True when the NPC does not talk with the player (they are banished, LawBook):
## what it said is all it says, and the conversation is over.
var sent_away := false
## At a hearing (Hearing), what the NPC is for now, one of Hearing.LEANS; "" outside
## one.
var lean := ""
## How far the turn moved the NPC's attitude to the player (NpcMemory);
## 0 without a memory.
var attitude_delta := 0
## True when the reply could not be used (provider error, timeout, malformed
## or empty reply) and [member speech] is the fallback line.
var fallback := false
## Why the turn fell back; "" otherwise.
var error := ""
## The parsed, schema-checked reply; null on a provider failure.
var reply: Variant = null
## How long the AI requests took, in seconds (both, in a turn with a
## lookup, and the blurring of a rumour that came up first).
var duration_sec := 0.0


## Everything the NPC said this turn, in order: the stall, if there was one,
## and the speech.
func lines() -> PackedStringArray:
	return PackedStringArray([stall, speech] if stall != "" else [speech])


func _to_string() -> String:
	return "NpcTurnResult(%s%s, %d accepted, %d rejected: %s)" % [
		mood, ", fallback: " + error if fallback else "", accepted.size(), rejected.size(),
		speech.left(80)]
