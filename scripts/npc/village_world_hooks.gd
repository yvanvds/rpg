class_name VillageWorldHooks
extends NpcWorldHooks
## NpcWorldHooks for the NPCs living in a village: walk_to is checked
## against the village's place markers and applied as a goal on the NPC's
## body (Npc.set_goal). give_item is checked against what the NPC carries
## (Npc.inventory) and the room in the player's pack (Player.inventory), and
## applied by moving the items from one to the other. The quest actions
## are checked and applied through the village's QuestLog (Village.quest_log).
## Who is within earshot goes by where the NPCs' bodies are now.

## Emitted when [param npc] gave the player [param count] of [param item].
signal item_given(npc: Npc, item: Item, count: int)

## Metres above its feet from where an NPC looks up at the sky.
const HEAD := 1.9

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
	if not player.inventory.can_add_all(body.inventory.peek(item_id, count)):
		return "the player's pack is full"
	return ""


func apply_give_item(npc: Dictionary, item_id: String, count: int) -> void:
	var body := _body(npc)
	var taken := body.inventory.take(item_id, count)
	for stack in taken:
		_player().inventory.add(stack.item, stack.count)
	item_given.emit(body, taken[0].item, count)


func bystanders(npc: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	var body := _body(npc)
	if body != null:
		for other in _spawner.npcs_within(body.global_position, WorldEvents.EARSHOT):
			if other != body:
				ids.append(other.npc_id)
	return ids


func weather_words(npc: Dictionary) -> String:
	var body := _body(npc)
	if body == null or not body.is_inside_tree():
		return ""
	var weather: Weather = body.get_tree().get_first_node_in_group(Weather.GROUP)
	return weather.words(body.global_position + Vector3.UP * HEAD) if weather != null else ""


func whereabouts(npc: Dictionary) -> String:
	var body := _body(npc)
	var village := _spawner.get_village()
	return village.nearest_place(body.global_position) if body != null and village != null else ""


func check_offer_quest(npc: Dictionary, proposal: Dictionary) -> String:
	var quests := _quests()
	return quests.check_offer(_id(npc), proposal) if quests != null else "there is no quest log"


func apply_offer_quest(npc: Dictionary, proposal: Dictionary) -> void:
	_quests().offer(_id(npc), proposal)


func check_accept_quest(npc: Dictionary, quest_id: String) -> String:
	var quests := _quests()
	return quests.check_accept_from(_id(npc), quest_id) if quests != null else "there is no quest log"


func apply_accept_quest(npc: Dictionary, _quest_id: String) -> void:
	var quests := _quests()
	quests.accept(quests.pending_offer(_id(npc)).id)


func check_complete_objective(npc: Dictionary, quest_id: String) -> String:
	var quests := _quests()
	return quests.check_complete_objective(_id(npc), quest_id) if quests != null else "there is no quest log"


func apply_complete_objective(npc: Dictionary, quest_id: String) -> void:
	_quests().complete_objective(_id(npc), quest_id)


func check_complete_quest(npc: Dictionary, quest_id: String) -> String:
	var quests := _quests()
	return quests.check_complete(_id(npc), quest_id) if quests != null else "there is no quest log"


func apply_complete_quest(npc: Dictionary, quest_id: String) -> void:
	_quests().complete(_id(npc), quest_id)


func turn_in_fact(_npc: Dictionary, quest_id: String) -> String:
	var quests := _quests()
	var quest: Quest = quests.get_quest(quest_id) if quests != null else null
	return QuestLog.turn_in_fact(quest) if quest != null else ""


func quest_prompt_text(npc: Dictionary) -> String:
	var quests := _quests()
	return quests.prompt_text(_id(npc)) if quests != null else ""


func quest_action_available(npc: Dictionary, type: String) -> bool:
	var quests := _quests()
	return quests != null and quests.action_available(_id(npc), type)


## The village's QuestLog, or null.
func get_quest_log() -> QuestLog:
	var village := _spawner.get_village()
	return village.quest_log if village != null else null


func _quests() -> QuestLog:
	return get_quest_log()


static func _id(npc: Dictionary) -> String:
	return str(npc.get("id", ""))


func _player() -> Player:
	var village := _spawner.get_village()
	return village.player if village != null else null


func _body(npc: Dictionary) -> Npc:
	return _spawner.get_npc(str(npc.get("id", "")))
