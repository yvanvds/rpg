extends GutTest
## The player and their camera go on evenly at any frame rate (#354): a frame shows them between
## the last two physics steps. The camera turns at once with the mouse, and nothing slides after
## a jump in place. Real frames of the player on a floor and in water; the NPCs and the camera of
## a talk are in test_talk_camera_even_village.gd.

const PLAYER := preload("res://scenes/player/player.tscn")
## The game runs so many times as fast, in steps as long as they always are.
const FAST := 3
## Frames a second of the game: below the physics' 60 as on a machine that is busy, and above.
const RATES: Array[int] = [45, 50, 75, 144]
## m/s. Without the interpolation it is 1.2 for a walk at 45, and 15.6 for a run at 144.
const UNEVEN := 0.1
## Physics steps in a frame at most: as many as the slowest of RATES needs. On a busy machine the game gets slower
## then, instead of its frames fewer (#433).
const STEPS := 2
const ACTIONS: Array[StringName] = [&"move_forward", &"move_right", &"sprint", &"dive"]


class Pool:
	extends WaterLevel

	func ground_at(_place: Vector3) -> float:
		return -6.0

	## Waves that go over all of it at once.
	func at(place: Vector3) -> Water:
		var found := super(place)
		if found != null:
			found.surface += 0.15 * sin(time * 2.0)
		return found


var _player: Player
var _camera: Camera3D
var _model: Node3D
var _film: DrawnFrames
var _ticks := Engine.physics_ticks_per_second
var _max_fps := Engine.max_fps
var _steps := Engine.max_physics_steps_per_frame
var _wait := OS.low_processor_usage_mode_sleep_usec


func before_all() -> void:
	Engine.physics_ticks_per_second = _ticks * FAST
	Engine.time_scale = FAST
	Engine.max_physics_steps_per_frame = STEPS
	OS.low_processor_usage_mode_sleep_usec = 100


func after_all() -> void:
	Engine.physics_ticks_per_second = _ticks
	Engine.time_scale = 1.0
	Engine.max_physics_steps_per_frame = _steps
	Engine.max_fps = _max_fps
	OS.low_processor_usage_mode_sleep_usec = _wait


func before_each() -> void:
	_player = PLAYER.instantiate()
	_player.capture_mouse = false
	_camera = _player.get_node(^"%Camera3D")
	_model = _player.get_node(^"%Visual")
	_film = DrawnFrames.of([_camera, _model])


func after_each() -> void:
	_hold([])
	Engine.max_fps = _max_fps
	_film.stop()
	await get_tree().process_frame  # Its signal has to be done before it goes.


func _hold(actions: Array) -> void:
	for action in ACTIONS:
		if action in actions:
			Input.action_press(action)
		else:
			Input.action_release(action)


func _box(size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	body.position = at
	add_child_autofree(body)
	return body


func _on_a_floor() -> void:
	_box(Vector3(400, 1, 400), Vector3(0, -0.5, 0))
	add_child_autofree(_player)
	add_child_autofree(_film)
	await wait_physics_frames(10)


func _in_water() -> void:
	var water := Pool.new()
	add_child_autofree(water)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(80, 0, 0), Vector3(80, 0, 200), Vector3(0, 0, 200)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	water.add_mesh(Vector3(-40, 0, -150), AABB(Vector3.ZERO, Vector3(80, 0, 200)), arrays)
	_player.position = Vector3(0, -1.3, 30)
	add_child_autofree(_player)
	_player.water = water
	add_child_autofree(_film)
	await wait_physics_frames(90)
	assert_true(_player.swimming)


## Films [param ticks] physics steps, and says how evenly the camera and the model went on.
func _assert_even(ticks: int, speed: float, name: String) -> void:
	_film.start()
	await wait_physics_frames(ticks)
	_film.stop()
	assert_gt(_film.places.size(), 10, "%s: frames" % name)
	assert_almost_eq(_film.mean_speed(1), speed, 0.05, "%s: m/s" % name)
	assert_lt(_film.unevenness(0), UNEVEN, "%s: the camera goes on evenly" % name)
	assert_lt(_film.unevenness(1), UNEVEN, "%s: and so does the model" % name)


func test_walking_and_running() -> void:
	await _on_a_floor()
	for rate in RATES:
		Engine.max_fps = rate * FAST
		_hold([&"move_forward"])
		await wait_physics_frames(40)
		await _assert_even(60, _player.body_walk_speed(), "walking at %d fps" % rate)
		_hold([&"move_forward", &"sprint"])
		await wait_physics_frames(40)
		await _assert_even(60, _player.body_sprint_speed(), "running at %d fps" % rate)


## #433: as on a machine that is too busy for any of these rates.
func test_frames_that_take_long() -> void:
	await _on_a_floor()
	var busy := func() -> void: OS.delay_msec(50)
	get_tree().process_frame.connect(busy)
	_hold([&"move_forward"])
	await wait_physics_frames(40)
	await _assert_even(60, _player.body_walk_speed(), "walking in long frames")
	get_tree().process_frame.disconnect(busy)


func test_swimming() -> void:
	await _in_water()
	for rate in RATES:
		Engine.max_fps = rate * FAST
		_hold([&"move_forward", &"sprint"])
		await wait_physics_frames(60)
		await _assert_even(60, _player.swim_sprint_speed, "swimming at %d fps" % rate)


## The wall slants, so that the camera comes nearer as they walk: by 4 mm in a step, where the
## engine's own answer goes by 14.
func test_along_a_wall() -> void:
	await _on_a_floor()
	_box(Vector3(60, 6, 0.5), Vector3(0, 3, 1.5)).rotation.y = 0.15
	for rate in RATES:
		_player.global_position = Vector3.ZERO
		_player.reset_physics_interpolation()
		Engine.max_fps = rate * FAST
		_hold([&"move_right"])
		await wait_physics_frames(40)
		assert_lt((_player.get_node(^"%SpringArm3D") as SpringArm3D).get_hit_length(), 2.5, "the wall holds the camera")
		await _assert_even(60, _player.body_walk_speed(), "along a wall at %d fps" % rate)


func test_jumps_do_not_slide() -> void:
	await _on_a_floor()
	Engine.max_fps = 144 * FAST
	var saved := _player.save_state()
	var there := Vector3(50, 0, 50)
	var ways := {
		"loading": func() -> void: _player.load_state(saved.merged({"position": [there.x, there.y, there.z], "facing": 2.0, "camera_yaw": 1.0}, true)),
		"travelling": func() -> void:
			_player.global_position = there
			_player.look_toward(Vector3.RIGHT)
			_player.reset_physics_interpolation(),
		"leave_water()": func() -> void:
			_player.global_position = there
			_player.leave_water(),
	}
	for name: String in ways:
		# Also when it comes in the middle of a frame, after the player's own turn or before it.
		for late: bool in [false, true]:
			_player.global_position = Vector3.ZERO
			_player.reset_physics_interpolation()
			_hold([&"move_forward", &"sprint"])
			await wait_physics_frames(30)
			_hold([])
			if late:
				await get_tree().create_timer(0.0).timeout
			else:
				await get_tree().process_frame
			ways[name].call()
			var facing := _model.global_basis
			_film.start()
			if late:
				_film._note.call_deferred(0.0)  # This frame counts too, and its nodes had their turn.
			while _film.places.size() < 12:
				await _film.noted
			_film.stop()
			var furthest := 0.0
			var turned := 0.0
			var arm := 0.0
			for frame: Array in _film.places:
				furthest = maxf(furthest, frame[1].origin.distance_to(there))
				turned = maxf(turned, frame[1].basis.get_rotation_quaternion().angle_to(facing.get_rotation_quaternion()))
				arm = maxf(arm, frame[0].origin.distance_to(there))
			# It stopped running there, and slid no further than that takes.
			assert_lt(furthest, 1.0, "%s: metres from where the player was put, in every frame" % name)
			assert_almost_eq(turned, 0.0, 0.001, "%s: and it faces the same way" % name)
			assert_lt(arm, 5.0, "%s: with the camera there" % name)


func test_the_mouse_turns_the_camera_in_the_same_frame() -> void:
	await _on_a_floor()
	Engine.max_fps = 144 * FAST
	_hold([&"move_forward"])
	await wait_physics_frames(30)
	_film.start()
	await _film.noted
	for i in 30:
		await get_tree().process_frame
		_player.rotate_camera(Vector2(-20.0, 3.0 if i < 15 else -3.0))
		await _film.noted
		var view: Vector3 = _film.places[-1][0].basis.get_euler()
		assert_almost_eq(wrapf(view.y - _player.camera_yaw, -PI, PI), 0.0, 0.0001)
		assert_almost_eq(view.x, _player.camera_pitch, 0.0001)


## The camera is behind the player as this frame shows them, and not as the last step has them; and
## never behind the wall, however fast it turns.
func test_a_wall_holds_the_camera_in_every_frame() -> void:
	await _on_a_floor()
	_box(Vector3(20, 6, 0.4), Vector3(0, 3, 1.4))
	Engine.max_fps = 144 * FAST
	await wait_physics_frames(5)
	_film.start()
	await _film.noted
	var nearest := INF
	for i in 120:
		await get_tree().process_frame
		_player.rotate_camera(Vector2(60.0, 0.0))
		await _film.noted
		# The eye is over the shoulder: the arm itself is what the wall holds.
		var at: Transform3D = _film.places[-1][0].translated_local(Vector3(-_camera.h_offset, 0, 0))
		nearest = minf(nearest, 1.2 - at.origin.z)
	assert_gt(nearest, 0.25, "metres before the wall")


func test_what_goes_on_in_each_frame_is_not_interpolated() -> void:
	assert_true(get_tree().physics_interpolation)
	add_child_autofree(_player)
	assert_false(_camera.is_physics_interpolated())
	assert_false(_player.talk_camera.is_physics_interpolated())
	assert_true(_model.is_physics_interpolated())
	var pickup: MaterialPickup = load("res://scenes/items/material_pickup.tscn").instantiate()
	pickup.material_id = "glowcap"
	add_child_autofree(pickup)
	assert_false(pickup._model.is_physics_interpolated(), "a pickup turns in each frame")
