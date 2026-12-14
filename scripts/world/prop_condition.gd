class_name PropCondition
extends RefCounted
## How worn a prop looks, from new to battered (docs/DESIGN.md, "Art
## direction"; #89). Wear is a property of each instance, not of the mesh:
## it is the painterly prop shader's instance uniform `wear`
## (scenes/world/painterly_prop.gdshader), so every instance of a prop
## shares one material, as CharacterGear's tints do. The shader reads the
## prop's condition mask; a prop without one shows no wear.
##
## [codeblock]
## PropCondition.set_wear(crate, 0.7)
## PropCondition.get_wear(crate)  # 0.7
## [/codeblock]
##
## Gameplay (durability, use) can drive it; nothing does yet.

const WEAR_PARAMETER := &"wear"


## Sets the wear (0 new, 1 battered; clamped) of every mesh in
## [param prop]: the node itself if it is one, and every mesh under it.
static func set_wear(prop: Node, value: float) -> void:
	var amount := clampf(value, 0.0, 1.0)
	for mesh in meshes(prop):
		mesh.set_instance_shader_parameter(WEAR_PARAMETER, amount)


## The wear of [param prop]: its first mesh's; 0 (new) if it has no mesh or
## its wear was never set.
static func get_wear(prop: Node) -> float:
	var found := meshes(prop)
	if found.is_empty():
		return 0.0
	var value: Variant = found[0].get_instance_shader_parameter(WEAR_PARAMETER)
	return float(value) if value != null else 0.0


## The meshes wear is set on: [param prop] if it is a GeometryInstance3D,
## and every GeometryInstance3D under it.
static func meshes(prop: Node) -> Array[GeometryInstance3D]:
	var found: Array[GeometryInstance3D] = []
	if prop is GeometryInstance3D:
		found.append(prop)
	for node in prop.find_children("*", "GeometryInstance3D", true, false):
		found.append(node)
	return found
