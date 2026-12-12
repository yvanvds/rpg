extends Interactable
## A test interactable for debug scenes: using it only logs, and counts.

## How many times it has been used.
var interact_count := 0
## The player who used it last, or null.
var last_player: Node = null


func interact(player: Node) -> void:
	interact_count += 1
	last_player = player
	print("%s: used by %s (%d)" % [get_parent().name, player.name, interact_count])
	super(player)
