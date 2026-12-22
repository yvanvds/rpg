class_name NpcGrievances
extends RefCounted
## What an NPC holds against the player (docs/design/law.md, "Ways back"): a crime
## or serious conduct against the NPC itself or someone it cares about leaves a
## grievance in its memory (NpcMemory.grievances). It is a ceiling on the NPC's
## attitude, lower the graver the event and the closer the victim. Time does not
## lift it, nor do words, a fine or penance; only what the player does for the NPC
## does, a step at a time (NpcMemory.deed_done). All static.

# --- The numbers: first guesses ----------------------------------------------

## The ceiling is this, less [constant PER_CARE] for each point of the event's
## weight, times how much the NPC cares about whom it happened to
## (WorldEvents.care_for).
const FROM := 20.0
const PER_CARE := 0.5

# -----------------------------------------------------------------------------


## Adds what [param npc_id] holds against the player by now, from what it knows of
## in [param events], to its [param memory].
static func note(npc_id: String, memory: NpcMemory, events: WorldEvents) -> void:
	for event in events.events:
		if event.target == npc_id or events.care_for(npc_id, event.target) >= WorldEvents.CARE_KNOWN:
			if blames(event, npc_id, events):
				memory.add_grievance(event.id, events.title(event, npc_id), ceiling(event, npc_id, events))


## Whether [param npc_id] holds the player to have done [param event]: it saw them
## do it, was told that it was them and believes it, or is all but sure. Lighter
## matters than NpcSuspicion.MIN_WEIGHT it does not hold against anyone.
static func blames(event: Dictionary, npc_id: String, events: WorldEvents) -> bool:
	var suspicion := NpcSuspicion.of(event, npc_id, events)
	return suspicion >= NpcSuspicion.CONFRONT \
			or (suspicion >= NpcSuspicion.REFUSE_TRADE and WorldEvents.knows_who(event, npc_id))


## The best [param npc_id] can feel about whoever did [param event], before they
## have done anything to make up for it.
static func ceiling(event: Dictionary, npc_id: String, events: WorldEvents) -> int:
	return clampi(roundi(FROM - PER_CARE * event.weight * events.care_for(npc_id, event.target)),
			NpcMemory.ATTITUDE_MIN, NpcMemory.ATTITUDE_MAX)


## The player has just talked [param npc_id] out of suspecting them of
## [param event], if it does not any more: then it holds nothing against them.
## Words only ever do this for what it did not see itself.
static func reconsider(event: Dictionary, npc_id: String, memory: NpcMemory, events: WorldEvents) -> void:
	if NpcSuspicion.of(event, npc_id, events) < NpcSuspicion.REFUSE_TRADE:
		memory.drop_grievance(event.id)


## What the NPC's prompt says of the worst it holds against the player; "" for
## nothing.
static func text(memory: NpcMemory) -> String:
	var held := memory.worst_grievance()
	if held.is_empty():
		return ""
	return "You hold %s against them. No words mend that, only deeds%s." % [held.what,
			", and they have begun to" if held.deeds > 0 else ""]
