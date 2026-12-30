class_name NpcWorldHooks
extends RefCounted
## The game-state checks and effects behind NPC actions (see NpcActionRegistry).
##
## The action validators only check an action's shape; whether the action is
## possible in the world (does this place exist, does the NPC own this item)
## is asked here. Every check in this base class answers
## [constant NOT_SUPPORTED] and the action is dropped: it is what an NPC
## outside the world gets (the debug chat). The village's VillageWorldHooks
## overrides the methods it can answer (walk_to, give_item, and the quest
## actions through its QuestLog).
##
## A check returns "" when the action is allowed, otherwise the reason it is
## not. An apply method is only called for an action whose check returned "".

const NOT_SUPPORTED := "not supported yet"


## Can [param npc] walk to the named place [param place_id]?
func check_walk_to(_npc: Dictionary, _place_id: String) -> String:
	return "places are " + NOT_SUPPORTED


## Can [param npc] give [param count] of [param item_id] to the player?
func check_give_item(_npc: Dictionary, _item_id: String, _count: int) -> String:
	return "inventories are " + NOT_SUPPORTED


## Can [param npc] offer the quest [param proposal] (the offer_quest
## action: title, description, objectives, reward; see QuestLog)?
func check_offer_quest(_npc: Dictionary, _proposal: Dictionary) -> String:
	return "quests are " + NOT_SUPPORTED


## Can [param npc] take the player's word for its offered quest
## [param quest_id] ("": the one it offered)?
func check_accept_quest(_npc: Dictionary, _quest_id: String) -> String:
	return "quests are " + NOT_SUPPORTED


## Can [param npc] say the player has had the talk with it that the quest
## [param quest_id] asks for?
func check_complete_objective(_npc: Dictionary, _quest_id: String) -> String:
	return "quests are " + NOT_SUPPORTED


## Can [param npc] take its quest [param quest_id] as done and give the
## reward?
func check_complete_quest(_npc: Dictionary, _quest_id: String) -> String:
	return "quests are " + NOT_SUPPORTED


## The fact [param npc] keeps about the player when its quest
## [param quest_id] is turned in; "" for none.
func turn_in_fact(_npc: Dictionary, _quest_id: String) -> String:
	return ""


## What [param npc] knows of the player's quests, for its prompt; "" for
## nothing.
func quest_prompt_text(_npc: Dictionary) -> String:
	return ""


## Whether the quest action [param type] is worth listing in [param npc]'s
## prompt now (accept_quest only with an offer waiting, and so on). Here:
## only offer_quest, as before there were quests.
func quest_action_available(_npc: Dictionary, type: String) -> bool:
	return type == "offer_quest"


## The types of the actions that [param npc] can never do, whatever the world is like: its prompt
## leaves them out.
func impossible_actions(_npc: Dictionary) -> Array[String]:
	return []


## The ids of the other NPCs within earshot of [param npc].
func bystanders(_npc: Dictionary) -> Array[String]:
	return []


## The weather where [param npc] is, in a few words ([method Weather.words]); "" where there is none, or when it is under a roof and
## can't tell.
func weather_words(_npc: Dictionary) -> String:
	return ""


## The id of the place [param npc] is at; "" when that is not known.
func whereabouts(_npc: Dictionary) -> String:
	return ""


func apply_walk_to(_npc: Dictionary, _place_id: String) -> void:
	pass


func apply_give_item(_npc: Dictionary, _item_id: String, _count: int) -> void:
	pass


func apply_offer_quest(_npc: Dictionary, _proposal: Dictionary) -> void:
	pass


func apply_accept_quest(_npc: Dictionary, _quest_id: String) -> void:
	pass


func apply_complete_objective(_npc: Dictionary, _quest_id: String) -> void:
	pass


func apply_complete_quest(_npc: Dictionary, _quest_id: String) -> void:
	pass
