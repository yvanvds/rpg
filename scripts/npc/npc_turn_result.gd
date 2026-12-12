class_name NpcTurnResult
extends RefCounted
## What came of one NPC conversation turn (see NpcBrain.take_turn).

## What the NPC says. On a fallback, a narration line such as
## "Fizzwick seems lost in thought."
var speech := ""
## One of NpcBrain.MOODS.
var mood := "neutral"
## Actions that passed validation and were applied, as the model sent them.
var accepted: Array[Dictionary] = []
## Actions that were dropped: [code]{"action": <as sent>, "reason": String}[/code].
var rejected: Array[Dictionary] = []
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
## How long the AI request took, in seconds.
var duration_sec := 0.0


func _to_string() -> String:
	return "NpcTurnResult(%s%s, %d accepted, %d rejected: %s)" % [
		mood, ", fallback: " + error if fallback else "", accepted.size(), rejected.size(),
		speech.left(80)]
