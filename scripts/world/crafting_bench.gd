class_name CraftingBench
extends Interactable
## The shared crafting bench. Crafting itself is not built yet, so using the
## bench only tells the player so.

const PLACEHOLDER_MESSAGE := "The bench is not ready yet."


func _init() -> void:
	prompt_text = "Use crafting bench"


func interact(player: Node) -> void:
	if player.has_method(&"show_message"):
		player.show_message(PLACEHOLDER_MESSAGE)
	super(player)
