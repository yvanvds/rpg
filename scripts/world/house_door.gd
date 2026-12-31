class_name HouseDoor
extends Node3D
## A door in a [House] (#492; docs/design/houses.md, "Doors"): the usual key opens and closes it, and none is locked yet. It stands in its hinge, and its "Leaf" turns round that; a wide one has an
## "Other" leaf too, with a hinge on the other side.
##
## While it turns it stops nobody, and it is only solid again when nobody stands where it is: so it never pushes the player, and shuts nobody in a wall.

const SECONDS := 0.65

## How far it opens, in radians, and to which side.
@export var turns := 1.8
## The size of its leaf, and where the middle of that is when it is shut, from the hinge.
@export var size := Vector3(1.15, 2.45, 0.06)
@export var called := "Door"
## The ids of the rooms that it is between, "" outside; it opens into the second, along [member way].
@export var leads := PackedStringArray(["", ""])
@export var way := Vector3.FORWARD

var is_open := false
## 0 is shut and 1 open.
var _swung := 0.0

@onready var _leaf: AnimatableBody3D = $Leaf
@onready var _other: AnimatableBody3D = get_node_or_null(^"Other")
@onready var _shapes: Array[CollisionShape3D] = [$Leaf/Shape]
@onready var _use: Interactable = $Use


func _ready() -> void:
	if _other != null:
		_shapes.append(_other.get_node(^"Shape"))
	for leaf in _leaves():
		leaf.sync_to_physics = false
		leaf.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_use.prompt_name = called
	_use.interacted.connect(func(_player: Node) -> void: swing(not is_open))
	_show()
	set_physics_process(false)


## Opens it, or closes it; with [param at_once] without a swing.
func swing(open: bool, at_once := false) -> void:
	is_open = open
	if at_once:
		_swung = float(open)
	_make_solid(at_once)
	_show()
	set_physics_process(true)


## The middle of its opening, on the floor.
func threshold() -> Vector3:
	return _use.global_position


func _physics_process(delta: float) -> void:
	_swung = move_toward(_swung, float(is_open), delta / SECONDS)
	_show()
	if _swung == float(is_open) and not _is_somebody_there():
		_make_solid(true)
		set_physics_process(false)


func _show() -> void:
	_leaf.rotation.y = turns * smoothstep(0.0, 1.0, _swung)
	if _other != null:
		_other.rotation.y = -_leaf.rotation.y
	_use.prompt_verb = "Close" if is_open else "Open"
	for leaf in _leaves():
		for part: GeometryInstance3D in leaf.find_children("*", "GeometryInstance3D", false, false):
			part.set_instance_shader_parameter(&"swung", _swung)


func _leaves() -> Array[AnimatableBody3D]:
	return [_leaf] if _other == null else [_leaf, _other]


func _make_solid(is_solid: bool) -> void:
	for shape in _shapes:
		shape.disabled = not is_solid


func _is_somebody_there() -> bool:
	for shape in _shapes:
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape.shape
		query.transform = shape.global_transform
		query.margin = 0.02
		for hit in get_world_3d().direct_space_state.intersect_shape(query):
			if hit.collider is CharacterBody3D:
				return true
	return false
