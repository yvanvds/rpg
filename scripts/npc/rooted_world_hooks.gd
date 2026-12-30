class_name RootedWorldHooks
extends NpcWorldHooks
## The checks behind the actions of something that talks but stands where it stands and has nothing,
## as the burning bush (TalkingBush, #462). Its prompt lists none of [constant IMPOSSIBLE], and one that the
## model proposes all the same is dropped, with the reason. What is left is talking, refusing, ending the
## conversation, remembering and looking something up, which NpcActionRegistry checks as for any NPC.

const IMPOSSIBLE: Array[String] = ["walk_to", NpcActionRegistry.GIVE_ITEM, NpcActionRegistry.OFFER_QUEST,
		NpcActionRegistry.ACCEPT_QUEST, NpcActionRegistry.COMPLETE_OBJECTIVE, NpcActionRegistry.COMPLETE_QUEST]
## Metres above its foot from where it feels the weather.
const HEAD := 1.5

## Where it stands.
var _body: Node3D


func _init(body: Node3D) -> void:
	_body = body


func impossible_actions(_npc: Dictionary) -> Array[String]:
	return IMPOSSIBLE


func check_walk_to(npc: Dictionary, _place_id: String) -> String:
	return "%s is rooted, and can't go anywhere" % npc.get("name", "it")


func check_give_item(npc: Dictionary, _item_id: String, _count: int) -> String:
	return _has_nothing(npc)


func check_offer_quest(npc: Dictionary, _proposal: Dictionary) -> String:
	return _has_nothing(npc)


func check_accept_quest(npc: Dictionary, _quest_id: String) -> String:
	return _has_nothing(npc)


func check_complete_objective(npc: Dictionary, _quest_id: String) -> String:
	return _has_nothing(npc)


func check_complete_quest(npc: Dictionary, _quest_id: String) -> String:
	return _has_nothing(npc)


func quest_action_available(_npc: Dictionary, _type: String) -> bool:
	return false


func weather_words(_npc: Dictionary) -> String:
	if not is_instance_valid(_body) or not _body.is_inside_tree():
		return ""
	var weather: Weather = _body.get_tree().get_first_node_in_group(Weather.GROUP)
	return weather.words(_body.global_position + Vector3.UP * HEAD) if weather != null else ""


static func _has_nothing(npc: Dictionary) -> String:
	return "%s has nothing to give, and no hands" % npc.get("name", "it")
