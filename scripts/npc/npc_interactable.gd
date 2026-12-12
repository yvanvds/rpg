class_name NpcInteractable
extends Interactable
## The "Talk to <name>" interactable at an Npc's feet (its parent). Using it
## opens the Conversation (scenes/ui/conversation.tscn) with the NPC; where
## there is no Conversation in the tree, it only stops the NPC and turns it
## to face the player.


## The NPC this belongs to: the parent.
func get_npc() -> Npc:
	return get_parent() as Npc


func get_prompt_text() -> String:
	var npc := get_npc()
	return "Talk to " + (npc.display_name() if npc != null else "someone")


func interact(player: Node) -> void:
	var npc := get_npc()
	if npc != null and player is Node3D:
		var conversation := get_tree().get_first_node_in_group(Conversation.GROUP) as Conversation
		if conversation == null or not player is Player or not conversation.open(npc, player):
			npc.start_talk(player)
	super(player)
