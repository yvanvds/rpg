class_name PlayerMovement
extends RefCounted
## The player controller's movement maths, kept free of nodes so it can be
## tested without a window or a physics step.

## Below this horizontal speed, in m/s, the player counts as standing still.
const IDLE_SPEED := 0.2


## The world-space movement direction for a move input, relative to a camera
## turned [param camera_yaw] radians about the Y axis (0 looks along -Z).
##
## [param input] is what [method Input.get_vector] returns for left, right,
## forward and back: x is right, y is back, so forward is y = -1. The result is
## horizontal, and never longer than 1, so diagonals are not faster.
static func camera_relative_direction(input: Vector2, camera_yaw: float) -> Vector3:
	var local := Vector3(input.x, 0.0, input.y).limit_length(1.0)
	return local.rotated(Vector3.UP, camera_yaw)


## The game animation (a CharacterAnimations name) for a horizontal speed:
## idle when standing still, run from halfway between walk and sprint speed,
## walk in between.
static func animation_for_speed(speed: float, walk_speed: float, sprint_speed: float) -> StringName:
	if speed < IDLE_SPEED:
		return &"idle"
	if speed < (walk_speed + sprint_speed) * 0.5:
		return &"walk"
	return &"run"


## The Y rotation, in radians, that turns a model facing +Z (the glTF
## convention the character packs follow) towards [param direction].
static func yaw_facing(direction: Vector3) -> float:
	return atan2(direction.x, direction.z)
