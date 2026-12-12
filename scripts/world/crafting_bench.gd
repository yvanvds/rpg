class_name CraftingBench
extends Interactable
## The shared crafting bench: using it opens the village's CraftingPanel
## (scenes/ui/crafting_panel.tscn) for AI-judged crafting
## (docs/DESIGN.md, "Crafting").

## The toast when there is no crafting panel to open (the bench outside the
## village scene).
const NO_PANEL_EYEBROW := "Bench unattended"
const NO_PANEL_BODY := "Nobody tends this bench here."


func _init() -> void:
	prompt_verb = "Use"
	prompt_name = "Crafting bench"


func interact(player: Node) -> void:
	var panel := get_tree().get_first_node_in_group(CraftingPanel.GROUP) as CraftingPanel
	if panel != null:
		panel.open()
	elif player.has_method(&"show_message"):
		player.show_message(NO_PANEL_EYEBROW, prompt_name, NO_PANEL_BODY, BvToasts.KIND_WARNING)
	super(player)
