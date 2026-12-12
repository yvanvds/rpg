class_name VillageWorldHooks
extends NpcWorldHooks
## NpcWorldHooks for the NPCs living in a village: walk_to is checked
## against the village's place markers and applied as a goal on the NPC's
## body (Npc.set_goal). The other actions are still not supported.

var _spawner: NpcSpawner


func _init(spawner: NpcSpawner) -> void:
	_spawner = spawner


func check_walk_to(npc: Dictionary, place_id: String) -> String:
	var body := _body(npc)
	if body == null:
		return "%s is not in the village" % NpcPromptBuilder.npc_display_name(npc)
	return body.check_goal({"type": Npc.GOAL_WALK_TO, "place": place_id})


func apply_walk_to(npc: Dictionary, place_id: String) -> void:
	_body(npc).set_goal({"type": Npc.GOAL_WALK_TO, "place": place_id})


func _body(npc: Dictionary) -> Npc:
	return _spawner.get_npc(str(npc.get("id", "")))
