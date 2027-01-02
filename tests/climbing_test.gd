class_name ClimbingTest
extends GutTest
## What the tests of the player on a ladder share (#584): scenes/debug/player_test.tscn with physics stepping, and the real keys.

const SCENE := preload("res://scenes/debug/player_test.tscn")
const ExactView := preload("res://scripts/debug/exact_view.gd")
const ACTIONS: Array[StringName] = [&"move_forward", &"move_back", &"move_left", &"move_right", &"sprint", &"jump"]
## So many times as fast as in the game, in steps that are as long as in the game.
const FAST := 8
const GNOME := "gnome,0.0"
const ELF := "elf,1.0"

var _ticks := Engine.physics_ticks_per_second
var _steps := Engine.max_physics_steps_per_frame
var _player: Player
var _loft: Ladder
var _low: Ladder


func before_all() -> void:
	_go_fast(FAST)


func after_all() -> void:
	_go_fast(1)


func _go_fast(times: int) -> void:
	Engine.time_scale = times
	Engine.physics_ticks_per_second = _ticks * times
	Engine.max_physics_steps_per_frame = _steps * times


func before_each() -> void:
	var scene := SCENE.instantiate()
	_player = scene.get_node("%Player")
	_player.capture_mouse = false
	_loft = scene.get_node("Level/Loft/Ladder")
	_low = scene.get_node("Level/LowLoft/Ladder")
	add_child_autofree(scene)
	await wait_physics_frames(3)


func after_each() -> void:
	_hold([])


func _hold(actions: Array) -> void:
	for action in ACTIONS:
		if action in actions:
			Input.action_press(action)
		else:
			Input.action_release(action)


## Presses a key that is not held.
func _press(action: StringName) -> void:
	var key := InputEventAction.new()
	key.action = action
	key.pressed = true
	Input.parse_input_event(key)
	await wait_physics_frames(3)
	var up := InputEventAction.new()
	up.action = action
	Input.parse_input_event(up)


## Puts the player at [param at], in the space of [param ladder], looking at it.
func _put(ladder: Ladder, at: Vector3) -> void:
	_hold([])
	_player.global_position = ladder.to_global(at)
	_player.leave_water()
	_player.velocity = Vector3.ZERO
	var to := ladder.global_position - _player.global_position
	_player.look_toward(Vector3(to.x, 0.0, to.z if at.y < 1.0 else to.z - ladder.lean).normalized())
	await wait_physics_frames(8)


func _until(done: Callable, seconds: float) -> bool:
	for tick in int(seconds * _ticks):
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()


func _get_on(ladder: Ladder, at: Vector3) -> void:
	await _put(ladder, at)
	assert_eq(_player.get_prompt().get("verb", ""), "Climb", "offered at %s" % at)
	assert_eq(_player.get_prompt().get("name", ""), "Ladder")
	await _press(&"interact")
	assert_true(await _until(func() -> bool: return _player.climbing, 4.0), "they take hold")


## Goes on with [param action] until they are off. Returns how far they moved in a step at most, in metres.
func _go_off(action: StringName, most := 30.0) -> float:
	_hold([action])
	var last := _player.global_position
	var far := 0.0
	for tick in int(most * _ticks):
		await get_tree().physics_frame
		if not _player.climbing:
			break
		far = maxf(far, last.distance_to(_player.global_position))
		last = _player.global_position
	assert_false(_player.climbing, "they get off")
	_hold([])
	await wait_physics_frames(6)
	return far


## Whether they can walk [param action]: nothing holds them.
func _can_walk(action: StringName) -> bool:
	var from := _player.global_position
	_hold([action])
	await wait_physics_frames(25)
	_hold([])
	await wait_physics_frames(20)
	return Vector2(from.x - _player.global_position.x, from.z - _player.global_position.z).length() > 0.15


func _height(ladder: Ladder) -> float:
	return _player.global_position.y - ladder.global_position.y
