class_name CraftingBench
extends Interactable
## The shared crafting bench: using it opens the village's CraftingPanel
## (scenes/ui/crafting_panel.tscn) for AI-judged crafting
## (docs/DESIGN.md, "Crafting").

## Shown when there is no crafting panel to open (the bench outside the
## village scene).
const NO_PANEL_MESSAGE := "There is nobody to tend the bench here."


func _init() -> void:
	prompt_text = "Use crafting bench"


func interact(player: Node) -> void:
	var panel := get_tree().get_first_node_in_group(CraftingPanel.GROUP) as CraftingPanel
	if panel != null:
		panel.open()
	elif player.has_method(&"show_message"):
		player.show_message(NO_PANEL_MESSAGE)
	super(player)
