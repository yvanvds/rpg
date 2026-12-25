class_name LodLevels
extends RefCounted
## Makes a model's levels of detail hand over to one another so that one is
## always drawn, at any distance and after any camera cut (#309): a character's
## hair and beard (CharacterHair), a tree placed by itself (ProceduralTree) and
## scattered copies (Scatter).
##
## Ranges that meet are not enough. Without a fade, Godot takes a range's margin
## as hysteresis: a level that is hidden comes in only its margin inside its
## range, so after a cut to a hand-over neither level shows. And it measures
## each level from the centre of its own box, which is not quite where the next
## one's is. So the levels have no margins here, and share one box.
##
## (Godot's visibility parents would keep the hysteresis, but the engine logs an
## error whenever a level is hidden or leaves the world before its parent does,
## and the other way round.)


## Sets [param levels], which stand at the same place and whose visibility ranges
## meet, to swap at the same moment. [param box], in their own space, is where
## they are measured from (its centre), and must hold all they ever draw: outside
## it they are culled.
static func share(levels: Array[GeometryInstance3D], box: AABB) -> void:
	for level in levels:
		level.visibility_range_begin_margin = 0.0
		level.visibility_range_end_margin = 0.0
		level.custom_aabb = box


## The box round the meshes of [param levels], as they are at rest.
static func bounds(levels: Array[GeometryInstance3D]) -> AABB:
	var box := AABB()
	for level in levels:
		box = level.get_aabb() if box.size == Vector3.ZERO else box.merge(level.get_aabb())
	return box
