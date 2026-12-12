@tool
class_name NpcSpawn
extends Marker3D
## Where the NPC [member npc_id] (data/npcs/) appears when the map loads: near
## the place its schedule starts the day at. Faces the way the NPC should.

## Every NpcSpawn in the tree is in this group.
const GROUP := &"npc_spawn"

## The NPC id from data/npcs/.
@export var npc_id := ""


func _enter_tree() -> void:
	add_to_group(GROUP)


## Every NpcSpawn under [param root] (in the tree), in tree order.
static func all(root: Node) -> Array[NpcSpawn]:
	var result: Array[NpcSpawn] = []
	for node in root.get_tree().get_nodes_in_group(GROUP):
		if node is NpcSpawn and (node == root or root.is_ancestor_of(node)):
			result.append(node)
	return result
