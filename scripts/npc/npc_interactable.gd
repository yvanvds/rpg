class_name NpcInteractable
extends Interactable
## The "Talk to <name>" interactable at an Npc's feet (its parent). Using it
## stops the NPC and turns it to face the player; the conversation itself
## comes later.


## The NPC this belongs to: the parent.
func get_npc() -> Npc:
	return get_parent() as Npc


func get_prompt_text() -> String:
	var npc := get_npc()
	return "Talk to " + (npc.display_name() if npc != null else "someone")


func interact(player: Node) -> void:
	var npc := get_npc()
	if npc != null and player is Node3D:
		npc.start_talk(player)
	super(player)
