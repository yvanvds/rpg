extends GutTest
## End-to-end tests of how the player goes up a step, in scenes/debug/player_test.tscn with physics stepping and the walk
## key: at the end of a slope, beside a wall and from aside. Up the stair of a house: tests/test_house.gd.

const SCENE := preload("res://scenes/debug/player_test.tscn")
const RADIUS := 0.3
## Where the step is: high over what else is in the scene.
const TOP := Vector3(20, 50, 0)

## So many times as fast as in the game one walks here, in as many more steps of the physics: each step is as long as in the game.
const FAST := 4

var _ticks := Engine.physics_ticks_per_second
var _steps := Engine.max_physics_steps_per_frame
var _player: Player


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
	add_child_autofree(scene)
	await wait_physics_frames(5)


func after_each() -> void:
	_let_go()


func _let_go() -> void:
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")


## Puts the player at [param at], where they walk or run off to [param degrees] left of straight at the step, at full speed.
func _send(at: Vector3, degrees: float, runs: bool) -> void:
	_let_go()
	var way := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(degrees))
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player.look_toward(way)
	await wait_physics_frames(3)
	_player.velocity = way * (_player.body_sprint_speed() if runs else _player.body_walk_speed())
	Input.action_press(&"move_forward")
	if runs:
		Input.action_press(&"sprint")


## A slope of [param degrees] that goes up to [param at], and there a step up of [param high], all one shape as the ground and the houses are; with a wall along it at [param wall], if that is given.
func _put_slope(at: Vector3, degrees: float, high: float, wall := NAN) -> void:
	var low := -3.0 * tan(deg_to_rad(degrees))
	var sides := [[Vector3(-3, low, 3), Vector3(3, low, 3), Vector3(3, 0, 0), Vector3(-3, 0, 0)],
			[Vector3(-3, 0, 0), Vector3(3, 0, 0), Vector3(3, high, 0), Vector3(-3, high, 0)],
			[Vector3(-3, high, 0), Vector3(3, high, 0), Vector3(3, high, -3), Vector3(-3, high, -3)]]
	if is_finite(wall):
		sides.append([Vector3(wall, low, 3), Vector3(wall, low, -3), Vector3(wall, 3, -3), Vector3(wall, 3, 3)])
	var faces := PackedVector3Array()
	for side: Array in sides:
		faces.append_array([side[0], side[2], side[1], side[0], side[3], side[2]])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var solid := CollisionShape3D.new()
	solid.shape = shape
	var body := StaticBody3D.new()
	body.add_child(solid)
	body.position = at
	add_child_autofree(body)


## On a slope the player touches both the ground and the step before them, and which of the two the engine names first
## differs from one millimetre to the next. They went by the first alone, and stood still where that was the ground (#553).
func test_walks_up_a_low_step_at_the_end_of_a_slope_from_wherever_they_stand() -> void:
	for degrees: float in [9.0, 35.0]:
		var top := Vector3(20.0 + degrees, 50, 0)
		_put_slope(top, degrees, 0.04)
		var stands_still := PackedStringArray()
		for millimetres in range(1, 15):
			var before := millimetres / 1000.0
			_player.global_position = top + Vector3(0, 0.002 - before * tan(deg_to_rad(degrees)), RADIUS + before)
			_player.velocity = Vector3.ZERO
			await wait_physics_frames(3)
			Input.action_press(&"move_forward")
			for frame in 20:
				await get_tree().physics_frame
				if _player.global_position.z < top.z + RADIUS - 0.1:
					break
			Input.action_release(&"move_forward")
			if _player.global_position.z > top.z + RADIUS - 0.1:
				stands_still.append("%d mm" % millimetres)
		assert_eq(", ".join(stands_still), "", "from how far before the step up a slope of %.0f degrees they stand still" % degrees)


## The wall is steep too, but no step: who took it for one would go up the slope twice as fast, whether they go along it
## (#553) or into it (#554).
func test_a_wall_beside_a_slope_is_no_step() -> void:
	_put_slope(TOP, 20.0, 0.0, -0.301)
	for degrees: float in [0.6, 5.0, 30.0]:
		await _send(TOP + Vector3(0, 0.12 - 2.0 * tan(deg_to_rad(20.0)), 2.0), degrees, false)
		var before := _player.global_position
		var farthest := 0.0
		for frame in 50:
			await get_tree().physics_frame
			farthest = maxf(farthest, before.z - _player.global_position.z)
			before = _player.global_position
		assert_lt(before.z, TOP.z + 1.0, "up along it, %.1f degrees into it" % degrees)
		assert_lt(farthest, _player.body_walk_speed() / _ticks * 1.1, "metres in one step of the physics, %.1f degrees into it" % degrees)


## Who goes up a stair and touches its wall goes on up it, along the wall. The step was tried only straight on, into the
## wall, and they stood still (#554). But a wall that they walk at takes nobody up sideways.
func test_goes_up_a_step_along_the_wall_beside_it() -> void:
	for high: float in [0.05, 0.3]:
		var top := TOP + Vector3.RIGHT * high * 100.0
		_put_slope(top, 0.0, high, -0.32)
		for runs: bool in [false, true]:
			for degrees: float in [3.0, 15.0, 45.0, 75.0]:
				await _send(top + Vector3(0, 0.002, 0.8), degrees, runs)
				for frame in 90:
					await get_tree().physics_frame
					if _player.global_position.z < top.z:
						break
				assert_eq(_player.global_position.z < top.z, degrees < 60.0, "%s %.0f degrees into the wall, up a step of %.2f m" % ["running" if runs else "walking", degrees, high])
				_let_go()


## Who runs at it from aside, and in a step of the physics comes only just over its edge, went along it as along a wall (#554).
func test_runs_up_a_step_from_aside_from_wherever_they_come() -> void:
	_put_slope(TOP, 0.0, 0.15)
	for degrees: float in [0.0, 30.0, -45.0]:
		var slowed := PackedStringArray()
		for centimetres in range(0, 12):
			await _send(TOP + Vector3(0, 0.002, RADIUS + 0.25 + centimetres / 100.0), degrees, true)
			var full := _player.velocity
			for frame in 40:
				await get_tree().physics_frame
				if _player.velocity.dot(full) < 0.9 * full.length_squared():
					slowed.append("%d cm" % centimetres)
					break
				if _player.global_position.z < TOP.z:
					break
			assert_lt(_player.global_position.z, TOP.z + RADIUS, "up it, at %.0f degrees" % degrees)
		assert_eq(", ".join(slowed), "", "from how far before it they lose their speed at %.0f degrees" % degrees)
