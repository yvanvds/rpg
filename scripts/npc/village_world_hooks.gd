class_name VillageWorldHooks
extends NpcWorldHooks
## NpcWorldHooks for the NPCs living in a village: walk_to is checked
## against the village's place markers and applied as a goal on the NPC's
## body (Npc.set_goal). give_item is checked against what the NPC carries
## (Npc.inventory) and the room in the player's pack (Player.inventory), and
## applied by moving the items from one to the other. offer_quest is still
## not supported.

## Emitted when [param npc] gave the player [param count] of [param item].
signal item_given(npc: Npc, item: Item, count: int)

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


func check_give_item(npc: Dictionary, item_id: String, count: int) -> String:
	var body := _body(npc)
	if body == null:
		return "%s is not in the village" % NpcPromptBuilder.npc_display_name(npc)
	var have := body.inventory.count_of(item_id)
	if have == 0:
		return "%s has no \"%s\"" % [body.display_name(), item_id]
	if have < count:
		return "%s has only %d \"%s\", not %d" % [body.display_name(), have, item_id, count]
	var player := _player()
	if player == null:
		return "there is no player to give it to"
	if not player.inventory.can_add(body.inventory.get_item(item_id), count):
		return "the player's pack is full"
	return ""


func apply_give_item(npc: Dictionary, item_id: String, count: int) -> void:
	var body := _body(npc)
	var item := body.inventory.get_item(item_id)
	body.inventory.remove(item_id, count)
	_player().inventory.add(item, count)
	item_given.emit(body, item, count)


func _player() -> Player:
	var village := _spawner.get_village()
	return village.player if village != null else null


func _body(npc: Dictionary) -> Npc:
	return _spawner.get_npc(str(npc.get("id", "")))
