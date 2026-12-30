class_name HouseDoor
extends Node3D
## A door in a [House] (#492; docs/design/houses.md, "Doors"): the usual key opens and closes it, and none is locked yet. It stands in its hinge, and its "Leaf" turns round that.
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
@onready var _shape: CollisionShape3D = $Leaf/Shape
@onready var _use: Interactable = $Use


func _ready() -> void:
	_leaf.sync_to_physics = false
	_leaf.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_use.prompt_name = called
	_use.interacted.connect(func(_player: Node) -> void: swing(not is_open))
	_show()
	set_physics_process(false)


## Opens it, or closes it; with [param at_once] without a swing.
func swing(open: bool, at_once := false) -> void:
	is_open = open
	if at_once:
		_swung = float(open)
	_shape.disabled = not at_once
	_show()
	set_physics_process(true)


## The middle of its opening, on the floor.
func threshold() -> Vector3:
	return _use.global_position


func _physics_process(delta: float) -> void:
	_swung = move_toward(_swung, float(is_open), delta / SECONDS)
	_show()
	if _swung == float(is_open) and not _is_somebody_there():
		_shape.disabled = false
		set_physics_process(false)


func _show() -> void:
	_leaf.rotation.y = turns * smoothstep(0.0, 1.0, _swung)
	_use.prompt_verb = "Close" if is_open else "Open"
	for part: GeometryInstance3D in _leaf.find_children("*", "GeometryInstance3D", false, false):
		part.set_instance_shader_parameter(&"swung", _swung)


func _is_somebody_there() -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _shape.shape
	query.transform = _shape.global_transform
	query.margin = 0.02
	for hit in get_world_3d().direct_space_state.intersect_shape(query):
		if hit.collider is CharacterBody3D:
			return true
	return false
