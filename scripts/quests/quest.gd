class_name Quest
extends RefCounted
## One quest (docs/DESIGN.md, "Quests"): a task an NPC proposed with the
## offer_quest action, which the engine checked and keeps (QuestLog).
##
## Objectives are Dictionaries, one per step, by [code]"type"[/code]:
## [codeblock]
## {"type": "fetch", "item_id": "glowcap", "count": 3, "npc_id": "marta", "progress": 2, "done": false}
## {"type": "deliver", "item_id": "bread", "count": 1, "npc_id": "brannoc", "done": false}
## {"type": "visit", "place_id": "forest_edge", "done": false}
## {"type": "talk", "npc_id": "elowen", "topic": "the wardens' lanterns", "done": false}
## [/codeblock]
## - fetch: bring [code]count[/code] of an item or material to an NPC (the
##   giver unless another is named). [code]progress[/code] is how many the
##   player carries; it is done once they are handed over.
## - deliver: the giver hands the player an item when the quest is accepted;
##   done once it is handed to [code]npc_id[/code].
## - visit: done when the player comes near the place.
## - talk: done when [code]npc_id[/code], in a conversation, proposes a
##   validated complete_objective for the quest.
##
## The reward is [code]{"item": Item.to_dict(), "count": int, "source":
## "inventory" or "crafted", "held": bool}[/code]: items from the giver's
## inventory (taken from it, and held by the quest, when the quest is
## accepted), or an item made for the quest within a small power budget
## (held from the start).
##
## An order ([member ordered_by]) is a quest nobody offered: whoever keeps the law
## put it on the player (LawBook, QuestLog.impose). It is under way at once, has
## no reward, and is completed as soon as its objectives are done. A fetch in it
## may have an [code]"or"[/code], [code]{"item_id", "count"}[/code]: what will do
## instead. A summons has an objective only an order can have,
## [code]{"type": "hearing", "place_id": "tavern"}[/code]: it is done once the
## hearing there is over (Hearing, QuestLog.fulfil).
##
## A penance ([member penance]) is a quest like any other, offered by someone who can
## lift a ban in return (LawBook.penance_terms): it has no reward, and a fetch in it
## may have an "or" too.

const OFFERED := "offered"
const ACTIVE := "active"
const COMPLETED := "completed"
const FAILED := "failed"
const STATES: Array[String] = [OFFERED, ACTIVE, COMPLETED, FAILED]

const FETCH := "fetch"
const DELIVER := "deliver"
const VISIT := "visit"
const TALK := "talk"
## What an NPC may ask for in a quest it offers.
const OBJECTIVE_TYPES: Array[String] = [FETCH, DELIVER, VISIT, TALK]
## Only in an order; see the class description.
const HEARING := "hearing"

const REWARD_INVENTORY := "inventory"
const REWARD_CRAFTED := "crafted"

## Unique in the QuestLog, e.g. "marta_1".
var id := ""
## The id of the NPC who offered it.
var giver := ""
## For an order, who gave it ("the village council"); [member giver] is then the
## first of them. "" for a quest.
var ordered_by := ""
## For a penance, the id of the case it settles (LawBook.cases); "" for any other.
var penance := ""
var title := ""
var description := ""
## One of [constant STATES].
var state := OFFERED
## See the class description.
var objectives: Array[Dictionary] = []
## See the class description.
var reward := {}
## The game day it was offered and completed on (0: not yet, or no clock).
var offered_day := 0
var completed_day := 0


## Whether the quest is still under way: offered or active.
func is_open() -> bool:
	return state == OFFERED or state == ACTIVE


## Whether every objective is done.
func all_done() -> bool:
	return objectives.all(func(o: Dictionary) -> bool: return o.get("done", false))


## Whether whoever keeps the law put it on the player.
func is_order() -> bool:
	return ordered_by != ""


func is_penance() -> bool:
	return penance != ""


## The reward as an Item, or null.
func reward_item() -> Item:
	return Item.from_dict(reward.get("item")) if reward.has("item") else null


func reward_count() -> int:
	return int(reward.get("count", 1))


## "2 × Glowcap stew": the reward, for the player.
func reward_text() -> String:
	var item := reward_item()
	if item == null:
		return "nothing"
	return item.display_name if reward_count() == 1 else "%d × %s" % [reward_count(), item.display_name]


## The objective [param objective] in words: "Bring 3 × Glowcap to Marta
## Hollyhock". With [param ids] the ids are used instead of names (for an
## NPC's prompt, where the ids are what the actions take).
static func objective_text(objective: Dictionary, world: Object, ids := false) -> String:
	var npc_name := func(id: String) -> String:
		return id if ids else NpcPromptBuilder.npc_display_name(world.get_npc(id))
	var things := func() -> String: return things_text(objective, world, ids)
	match str(objective.get("type", "")):
		FETCH:
			var instead := " (or %s)" % things_text(objective["or"], world, ids) if objective.has("or") else ""
			return "Bring %s%s to %s" % [things.call(), instead, npc_name.call(str(objective.get("npc_id", "")))]
		DELIVER:
			return "Take %s to %s" % [things.call(), npc_name.call(str(objective.get("npc_id", "")))]
		VISIT:
			var place_id := str(objective.get("place_id", ""))
			return "Go to %s" % (place_id if ids else str(world.get_place(place_id).get("name", place_id)))
		HEARING:
			return "Answer for it at %s" % world.get_place(str(objective.get("place_id", ""))).get("name", "")
		TALK:
			return "Talk to %s about %s" % [npc_name.call(str(objective.get("npc_id", ""))),
					objective.get("topic", "")]
	return "?"


## "3 × Glowcap": the "item_id" and "count" of [param entry].
static func things_text(entry: Dictionary, world: Object, ids := false) -> String:
	var id := str(entry.get("item_id", ""))
	var thing: String = id if ids else world.item_name(id)
	var count := int(entry.get("count", 1))
	return thing if count == 1 else "%d × %s" % [count, thing]


## The quest as plain JSON data, for a save. [method from_dict] reads it back.
func to_dict() -> Dictionary:
	return {
		"id": id,
		"giver": giver,
		"ordered_by": ordered_by,
		"penance": penance,
		"title": title,
		"description": description,
		"state": state,
		"objectives": objectives.duplicate(true),
		"reward": reward.duplicate(true),
		"offered_day": offered_day,
		"completed_day": completed_day,
	}


## The quest [method to_dict] saved, or null (with an error) when
## [param data] is not one. Numbers come back as ints.
static func from_dict(data: Variant) -> Quest:
	if not data is Dictionary or str(data.get("id", "")) == "" or str(data.get("giver", "")) == "" \
			or not str(data.get("state", "")) in STATES or not data.get("objectives") is Array:
		push_error("Quest: cannot read %s" % JSON.stringify(data))
		return null
	var quest := Quest.new()
	quest.id = str(data.id)
	quest.giver = str(data.giver)
	quest.ordered_by = str(data.get("ordered_by", ""))
	quest.penance = str(data.get("penance", ""))
	quest.title = str(data.get("title", ""))
	quest.description = str(data.get("description", ""))
	quest.state = str(data.state)
	quest.offered_day = int(data.get("offered_day", 0))
	quest.completed_day = int(data.get("completed_day", 0))
	for entry in data.objectives:
		if not entry is Dictionary or not str(entry.get("type", "")) in OBJECTIVE_TYPES + [HEARING]:
			push_error("Quest %s: skipped objective %s" % [quest.id, JSON.stringify(entry)])
			continue
		var objective: Dictionary = entry.duplicate(true)
		for key in ["count", "progress"]:
			if objective.has(key):
				objective[key] = int(objective[key])
		if objective.get("or") is Dictionary:
			objective["or"].count = int(objective["or"].get("count", 1))
		else:
			objective.erase("or")
		objective.done = bool(objective.get("done", false))
		quest.objectives.append(objective)
	if data.get("reward") is Dictionary and not data.reward.is_empty():
		quest.reward = data.reward.duplicate(true)
		quest.reward.count = int(quest.reward.get("count", 1))
		quest.reward.held = bool(quest.reward.get("held", false))
		var item := Item.from_dict(quest.reward.get("item"))
		if item != null:
			quest.reward.item = item.to_dict()  # Its numbers as ints again.
	return quest
