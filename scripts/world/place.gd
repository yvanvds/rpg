@tool
class_name Place
extends Marker3D
## A named place on the map: where an NPC goes when its schedule or a
## walk_to action names [member place_id], one of the place ids in
## data/places/ (WorldData). Put it on the ground, at the spot to stand at:
## in front of the smithy's door, beside the well.

## Every Place in the tree is in this group.
const GROUP := &"place"

## The place id from data/places/.
@export var place_id := ""


func _enter_tree() -> void:
	add_to_group(GROUP)


## The Place for [param id] under [param root], or null.
static func find(root: Node, id: String) -> Place:
	for place in all(root):
		if place.place_id == id:
			return place
	return null


## Every Place under [param root] (in the tree), in tree order.
static func all(root: Node) -> Array[Place]:
	var result: Array[Place] = []
	for node in root.get_tree().get_nodes_in_group(GROUP):
		if node is Place and (node == root or root.is_ancestor_of(node)):
			result.append(node)
	return result
