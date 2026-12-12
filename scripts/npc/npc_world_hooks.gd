class_name NpcWorldHooks
extends RefCounted
## The game-state checks and effects behind NPC actions (see NpcActionRegistry).
##
## The action validators only check an action's shape; whether the action is
## possible in the world (does this place exist, does the NPC own this item)
## is asked here. The systems that answer those questions (places, inventory,
## quests) do not exist yet, so every check in this base class answers
## [constant NOT_SUPPORTED] and the action is dropped. Later systems subclass
## this, or replace it, and override the methods they can answer.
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


## Can [param npc] offer this quest? [param quest_id] or
## [param description] (or both) is non-empty.
func check_offer_quest(_npc: Dictionary, _quest_id: String, _description: String) -> String:
	return "quests are " + NOT_SUPPORTED


func apply_walk_to(_npc: Dictionary, _place_id: String) -> void:
	pass


func apply_give_item(_npc: Dictionary, _item_id: String, _count: int) -> void:
	pass


func apply_offer_quest(_npc: Dictionary, _quest_id: String, _description: String) -> void:
	pass
