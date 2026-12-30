class_name CharacterNose
extends RefCounted
## Keeps the end of a nose out of the upper lip (docs/design/player-character.md, "Faces that move"; #345).
##
## Every slider moves the skin by itself, so on a face with a long nose that points down but hardly stands out, over a
## mouth set high, the end of the nose went into the upper lip and came out under it: a lump of skin before the teeth
## when the mouth opened. [method hold_up] gives the shapes that bring it down there only as much of their weight as
## there is room for. A nose that stands out far enough to hang before the lip keeps all of it, as does every
## other nose with room under it.

## Three places on the unshaped body, in the mesh's space: the skin under the end of the nose, the edge
## of the upper lip, and the front of that lip. The nearest vertex to each is followed.
const END := Vector3(0.0, 1.632, 0.1664)
const EDGE := Vector3(0.0, 1.6054, 0.1609)
const FRONT := Vector3(0.0, 1.611, 0.1651)
## How high (metres) the end of a nose that doesn't stand out before the lip stays over the lip's edge. As the
## mouth opens the two come 5 mm closer, and the lips parted as well take up to 2 mm more.
const ROOM := 0.008
## For each metre that the end of the nose is before the lip it may be this much lower. The tip comes forward as it goes
## down, so with a value near 2 it would leap, not glide, as the nose's depth changes.
const PER_FORWARD := 1.0
## The shapes that give way, in this order: the tip that points down, then the length of the nose.
const SHAPES: Array[String] = ["nose_tip_neg", "nose_length_pos"]

## The end of the nose on the unshaped body, and what each blend shape at weight 1 adds, in metres: x how far before
## the front of the lip, y how high over its edge.
static var _unshaped := Vector2.ZERO
static var _shapes := {}


## Where the end of the nose is with blend-shape weights [param weights] (CharacterAppearance.shape_weights), in
## metres: x how far before the front of the upper lip, y how high over its edge.
static func place(weights: Dictionary) -> Vector2:
	_measure()
	var at := _unshaped
	for shape: String in weights:
		at += weights[shape] * _shapes.get(shape, Vector2.ZERO)
	return at


## Lowers the weights of [constant SHAPES] in [param weights] as far as the end of the nose needs it.
static func hold_up(weights: Dictionary) -> void:
	for shape in SHAPES:
		var weight: float = weights.get(shape, 0.0)
		if weight <= 0.0:
			continue
		var at := place(weights)
		if _room(at) >= 0.0:
			return
		# Without the shape, and then as much of it as there is room for. The room gets smaller all the way,
		# in two straight parts: while the nose is behind the front of the lip, and before it.
		var move: Vector2 = _shapes[shape]
		var without := at - weight * move
		if _room(without) <= 0.0:
			weights[shape] = 0.0
			continue
		var share := (ROOM - without.y) / move.y
		if without.x + share * move.x > 0.0:
			share = (ROOM - without.y - PER_FORWARD * without.x) / (move.y + PER_FORWARD * move.x)
		weights[shape] = clampf(share, 0.0, weight)
		return


## How much further down (metres) a nose that ends at [param at] could go; negative when it is too low.
static func _room(at: Vector2) -> float:
	return at.y + PER_FORWARD * maxf(at.x, 0.0) - ROOM


## Reads the three places off the base body's mesh, once.
static func _measure() -> void:
	if not _shapes.is_empty():
		return
	var model: Node = load(CharacterAnimations.BASE_BODY_SCENE).instantiate()
	var mesh: ArrayMesh = (model.find_child(CharacterAppearance.SKIN_MESH, true, false) as MeshInstance3D).mesh
	model.free()
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var at: Array[int] = []
	for spot: Vector3 in [END, EDGE, FRONT]:
		var nearest := 0
		for i in points.size():
			if points[i].distance_squared_to(spot) < points[nearest].distance_squared_to(spot):
				nearest = i
		at.append(nearest)
	_unshaped = _end(points, at)
	# The shapes hold positions, not offsets.
	var shapes := mesh.surface_get_blend_shape_arrays(0)
	for i in shapes.size():
		_shapes[String(mesh.get_blend_shape_name(i))] = _end(shapes[i][Mesh.ARRAY_VERTEX], at) - _unshaped


static func _end(points: PackedVector3Array, at: Array[int]) -> Vector2:
	return Vector2(points[at[0]].z - points[at[2]].z, points[at[0]].y - points[at[1]].y)
