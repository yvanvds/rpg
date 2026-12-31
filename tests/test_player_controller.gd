extends GutTest
## End-to-end tests of the player in scenes/debug/player_test.tscn, with
## physics stepping: input from the Input Map moves, sprints and jumps the
## player, steps and the ramp are climbed, the wall pulls the camera in, the
## workbench is offered (the HUD's world prompt) and used through the
## interact action, and a message is a toast.

const SCENE := preload("res://scenes/debug/player_test.tscn")
const MOVE_ACTIONS: Array[StringName] = [&"move_forward", &"move_back", &"move_left",
		&"move_right", &"sprint"]

var _scene: Node3D
var _player: Player
var _bench: Interactable


func before_each() -> void:
	_scene = SCENE.instantiate()
	_player = _scene.get_node("%Player")
	_player.capture_mouse = false
	_bench = _scene.get_node("%Interactable")
	add_child_autofree(_scene)
	await wait_physics_frames(5)


func after_each() -> void:
	for action in MOVE_ACTIONS:
		Input.action_release(action)


func _send_action(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await wait_process_frames(2)
	event = InputEventAction.new()
	event.action = action
	event.pressed = false
	Input.parse_input_event(event)
	await wait_process_frames(1)


func _teleport(position: Vector3, facing := Vector3.FORWARD) -> void:
	_player.global_position = position
	_player.velocity = Vector3.ZERO
	_player.face(facing)
	await wait_physics_frames(5)


func test_player_starts_on_the_floor_idle() -> void:
	assert_true(_player.is_on_floor())
	assert_almost_eq(_player.global_position.y, 0.0, 0.05)
	assert_eq(_player.current_animation, &"idle")
	assert_true(_player.get_facing().is_equal_approx(Vector3.FORWARD), "faces away from the camera")


func test_forward_input_moves_forward_and_walks() -> void:
	var start := _player.global_position
	Input.action_press(&"move_forward")
	await wait_physics_frames(60)
	var moved := _player.global_position - start
	assert_lt(moved.z, -_player.walk_speed * 0.85, "moved forward (-Z) about walk speed for a second")
	assert_almost_eq(moved.x, 0.0, 0.05, "did not drift sideways")
	assert_eq(_player.current_animation, &"walk")
	assert_almost_eq(_player.get_facing().dot(Vector3.FORWARD), 1.0, 0.01, "faces forward")


func test_movement_follows_the_camera_yaw() -> void:
	_player.rotate_camera(Vector2(-PI / 2 / _player.mouse_sensitivity, 0))
	assert_almost_eq(_player.camera_yaw, PI / 2, 0.001)
	var start := _player.global_position
	Input.action_press(&"move_forward")
	await wait_physics_frames(40)
	var moved := _player.global_position - start
	assert_lt(moved.x, -0.8, "camera turned left: forward is -X")
	assert_almost_eq(moved.z, 0.0, 0.05)
	assert_gt(_player.get_facing().dot(Vector3.LEFT), 0.95, "the model turned to face -X")


func test_sprint_is_faster_and_runs() -> void:
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	var start := _player.global_position
	await wait_physics_frames(60)
	assert_lt(_player.global_position.z - start.z, -5.0, "sprinted about sprint speed for a second")
	assert_eq(_player.current_animation, &"run")


func test_releasing_input_stops_and_idles() -> void:
	Input.action_press(&"move_forward")
	await wait_physics_frames(30)
	Input.action_release(&"move_forward")
	await wait_physics_frames(20)
	assert_almost_eq(Vector2(_player.velocity.x, _player.velocity.z).length(), 0.0, 0.01)
	assert_eq(_player.current_animation, &"idle")


func test_jump_leaves_and_returns_to_the_floor() -> void:
	await _send_action(&"jump")
	await wait_physics_frames(10)
	assert_false(_player.is_on_floor(), "in the air after jumping")
	assert_gt(_player.global_position.y, 0.5, "rose")
	await wait_physics_frames(90)
	assert_true(_player.is_on_floor(), "landed")
	assert_almost_eq(_player.global_position.y, 0.0, 0.05, "back on the ground")


func test_walks_up_the_steps() -> void:
	await _teleport(Vector3(6, 0, 0))
	Input.action_press(&"move_forward")
	await wait_physics_frames(200)
	assert_almost_eq(_player.global_position.y, 1.0, 0.05, "on the platform at the top of the steps")
	assert_lt(_player.global_position.z, -3.0)
	assert_true(_player.is_on_floor())


## As that of a gnome's house: raised as high as for a step of a stair, they would hit the lintel (#500).
func test_walks_over_a_doorstep_under_a_lintel_just_over_the_head() -> void:
	var shape := (_player.find_children("*", "CollisionShape3D", false, false)[0] as CollisionShape3D).shape
	var tall := shape.get_debug_mesh().get_aabb().size.y
	var frame := StaticBody3D.new()
	for part: Array in [[Vector3(2, 0.06, 0.5), 0.03], [Vector3(2, 1.0, 0.5), tall + 0.06 + 0.1 + 0.5]]:
		var box := BoxShape3D.new()
		box.size = part[0]
		var one := CollisionShape3D.new()
		one.shape = box
		one.position.y = part[1]
		frame.add_child(one)
	frame.position = _player.global_position + Vector3.FORWARD * 1.2
	add_child_autofree(frame)
	Input.action_press(&"move_forward")
	await wait_physics_frames(80)
	assert_lt(_player.global_position.z, frame.position.z - 0.5, "through it")


func test_walks_up_the_ramp() -> void:
	await _teleport(Vector3(-6, 0, 1))
	Input.action_press(&"move_forward")
	await wait_physics_frames(360)
	assert_almost_eq(_player.global_position.y, 2.736, 0.05, "on the platform at the top of the ramp")
	assert_true(_player.is_on_floor())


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
	const RADIUS := 0.3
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


## The wall is steep too, but not in the way: who took it for a step would go up the slope twice as fast (#553).
func test_a_wall_beside_a_slope_is_no_step() -> void:
	var top := Vector3(20, 50, 0)
	_put_slope(top, 20.0, 0.0, -0.301)
	await _teleport(top + Vector3(0, 0.12 - 2.0 * tan(deg_to_rad(20.0)), 2.0), Vector3.FORWARD.rotated(Vector3.UP, 0.01))
	Input.action_press(&"move_forward")
	var before := _player.global_position
	var farthest := 0.0
	for frame in 50:
		await get_tree().physics_frame
		farthest = maxf(farthest, before.z - _player.global_position.z)
		before = _player.global_position
	assert_lt(before.z, top.z + 1.0, "up along it")
	assert_lt(farthest, _player.body_walk_speed() / Engine.physics_ticks_per_second * 1.1, "metres in one step of the physics")


## A winding gully with sides too steep to stand on, as those of the steep brooks, and as far from the middle of the
## world as some of them are. With Godot Physics, and not Jolt, its sides held the player, who could not even jump (#371).
func test_a_narrow_gully_does_not_hold_the_player() -> void:
	var gully := HeightMapShape3D.new()
	gully.map_width = 9
	gully.map_depth = 9
	var heights := PackedFloat32Array()
	for z in 9:
		for x in 9:
			heights.append(1.1 * absf(x - 4 + 0.5 * sin(z * 2.0)) + 0.6 * z)
	gully.map_data = heights
	var body := StaticBody3D.new()
	body.position = Vector3(3980, 270, -5560)
	body.shape_owner_add_shape(body.create_shape_owner(body), gully)
	add_child_autofree(body)
	await _teleport(body.position + Vector3(0.3, 4.5, 0))
	await wait_physics_frames(60)
	var start := _player.global_position
	Input.action_press(&"move_forward")
	await wait_physics_frames(60)
	assert_gt(start.z - _player.global_position.z, 1.0, "down along it")


func test_the_wall_stops_the_player() -> void:
	await _teleport(Vector3(0, 0, 4), Vector3.BACK)
	Input.action_press(&"move_back")
	await wait_physics_frames(60)
	var radius: float = (_player.get_node("CollisionShape3D").shape as CylinderShape3D).radius
	assert_lt(_player.global_position.z, 5.75 - (radius - 0.01), "did not walk into the wall")


func test_the_wall_pulls_the_camera_in() -> void:
	var camera: Camera3D = _scene.get_node("%Player/%Camera3D")
	assert_gt(camera.global_position.z, 3.0, "camera starts behind the player")
	await _teleport(Vector3(0, 0, 4.5))
	await wait_physics_frames(5)
	var arm: SpringArm3D = _scene.get_node("%Player/%SpringArm3D")
	assert_lt(arm.get_hit_length(), arm.spring_length, "the arm is shortened")
	assert_lt(camera.global_position.z, 5.75, "the camera stays in front of the wall")
	assert_true(_scene.get_node("%Player/%Visual").visible, "the model shows while the camera is clear of it")
	await _teleport(Vector3(0, 0, 5.3))
	assert_lt(camera.global_position.z, 5.75, "backed against the wall, the camera stays in front of it")
	assert_false(_scene.get_node("%Player/%Visual").visible, "the model hides when the camera is inside it")
	await _teleport(Vector3.ZERO)
	assert_almost_eq(arm.get_hit_length(), arm.spring_length, 0.001, "the arm extends again")
	assert_true(_scene.get_node("%Player/%Visual").visible, "the model shows again")


func _put_block(at: Vector3, size: Vector3) -> StaticBody3D:
	var block := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	block.add_child(shape)
	block.position = at
	_scene.add_child(block)
	return block


## In a narrow room it would jump to and fro at each post and each door (#492).
func test_the_camera_goes_back_slowly_when_nothing_holds_it_any_more() -> void:
	var camera: Camera3D = _scene.get_node("%Player/%Camera3D")
	var arm: SpringArm3D = _scene.get_node("%Player/%SpringArm3D")
	await _teleport(Vector3.ZERO)
	var far := camera.global_position.z
	var wall := _put_block(Vector3(0.0, 1.5, 1.6), Vector3(4.0, 3.0, 0.2))
	await wait_physics_frames(3)
	var near := camera.global_position.z
	assert_lt(near, 1.5, "in at once")
	wall.free()
	await wait_physics_frames(3)
	assert_between(camera.global_position.z, near, lerpf(near, far, 0.4), "and out again slowly")
	assert_almost_eq(arm.get_hit_length(), arm.spring_length, 0.001, "though nothing is in its way")
	await wait_seconds(2.5)
	assert_almost_eq(camera.global_position.z, far, 0.05)


## Beside a door the eye over the shoulder would look at the wall while the player goes through (#492).
func test_the_camera_leaves_the_shoulder_when_it_does_not_see_the_player() -> void:
	var camera: Camera3D = _scene.get_node("%Player/%Camera3D")
	await _teleport(Vector3.ZERO)
	var shoulder := camera.h_offset
	assert_gt(shoulder, 0.4)
	# Beside the way of the arm, but between the eye and the head.
	var post := _put_block(Vector3(0.45, 1.5, 2.7), Vector3(0.1, 5.0, 0.1))
	await wait_physics_frames(4)
	assert_almost_eq(camera.h_offset, shoulder, 0.01, "not at once: one passes many trees")
	await wait_seconds(1.0)
	assert_lt(camera.h_offset, shoulder - 0.1)
	var head: Vector3 = _scene.get_node("%Player/CameraPivot").global_position
	var query := PhysicsRayQueryParameters3D.create(head, camera.get_camera_transform().origin, 1, [_player.get_rid()])
	assert_true(_player.get_world_3d().direct_space_state.intersect_ray(query).is_empty(), "it sees the player now")
	post.free()
	await wait_seconds(1.0)
	assert_almost_eq(camera.h_offset, shoulder, 0.02)


## Close along the wall of a house and past its corner, which comes in between from the side (#514).
func test_the_corner_of_a_wall_that_one_walks_past_never_hides_the_player() -> void:
	var camera: Camera3D = _scene.get_node("%Player/%Camera3D")
	var pivot: Node3D = _scene.get_node("%Player/CameraPivot")
	var space := _player.get_world_3d().direct_space_state
	# A lane of its own, beside the scene.
	_put_block(Vector3(100.0, 0.0, 0.0), Vector3(20.0, 1.0, 40.0))
	_put_block(Vector3(102.4, 2.0, -4.0), Vector3(4.0, 5.0, 8.0))
	await _teleport(Vector3(99.95, 0.5, 4.0))
	await wait_seconds(0.5)
	assert_almost_eq(camera.h_offset, 0.6, 0.01, "over the shoulder at first")
	var hidden := 0
	var least := INF
	var widest := 0.0
	var was := camera.h_offset
	var frame := Engine.get_physics_frames()
	Input.action_press(&"move_forward")
	while _player.global_position.z > -4.0 and Engine.get_physics_frames() - frame < 600:
		var before := Engine.get_physics_frames()
		await wait_process_frames(1)
		var head := _player.get_drawn_place() + Vector3.UP * pivot.position.y
		var query := PhysicsRayQueryParameters3D.create(head, camera.get_camera_transform().origin, 1, [_player.get_rid()])
		hidden += 0 if space.intersect_ray(query).is_empty() else 1
		least = minf(least, camera.h_offset)
		widest = maxf(widest, (was - camera.h_offset) / maxi(Engine.get_physics_frames() - before, 1))
		was = camera.h_offset
	assert_lt(_player.global_position.z, -3.9, "it went past the corner")
	assert_lt(least, 0.45, "the wall is where the eye would be")
	assert_eq(hidden, 0, "frames in which the corner hid the player")
	assert_lt(widest, 0.05, "and the eye did not jump aside")


func test_camera_pitch_is_clamped() -> void:
	_player.rotate_camera(Vector2(0, 100000))
	assert_almost_eq(_player.camera_pitch, deg_to_rad(_player.min_pitch_deg), 0.0001)
	_player.rotate_camera(Vector2(0, -100000))
	assert_almost_eq(_player.camera_pitch, deg_to_rad(_player.max_pitch_deg), 0.0001)


func test_scroll_zoom_stays_within_limits() -> void:
	var start := _player.get_zoom()
	await _send_action(&"camera_zoom_in")
	assert_almost_eq(_player.get_zoom(), start - _player.zoom_step, 0.001, "zoom in action")
	await _send_action(&"camera_zoom_out")
	assert_almost_eq(_player.get_zoom(), start, 0.001, "zoom out action")
	for i in 40:
		_player.zoom(-_player.zoom_step)
	assert_almost_eq(_player.get_zoom(), _player.min_zoom, 0.001)
	for i in 40:
		_player.zoom(_player.zoom_step)
	assert_almost_eq(_player.get_zoom(), _player.max_zoom, 0.001)


func test_nothing_is_offered_far_from_the_bench() -> void:
	assert_null(_player.current_interactable)
	assert_eq(_player.get_prompt(), {})
	assert_false(_player.hud.is_prompt_visible())


func test_near_the_bench_it_is_offered_and_interact_uses_it() -> void:
	await _teleport(_bench.global_position + Vector3(0, 0, 1.0), Vector3.FORWARD)
	assert_eq(_player.current_interactable, _bench)
	assert_eq(Player.action_key_label(&"interact"), "E")
	assert_eq(_player.get_prompt(), {"key": "E", "verb": "Use", "name": "Workbench"})
	assert_true(_player.hud.is_prompt_visible(), "the prompt shows")
	var hint := _player.hud.prompt_hint
	assert_eq(hint.get_keycaps().map(func(k: BvKeycap) -> String: return k.key), ["E"], "one key, E")
	assert_eq(hint.action, "Use")
	assert_eq(_player.hud.prompt_name.text, "Workbench")

	await _send_action(&"interact")
	assert_eq(_bench.interact_count, 1, "interact used the bench once")
	assert_eq(_bench.last_player, _player)


func test_bench_behind_the_player_is_not_offered() -> void:
	await _teleport(_bench.global_position + Vector3(0, 0, 1.0), Vector3.BACK)
	assert_null(_player.current_interactable)
	await _send_action(&"interact")
	assert_eq(_bench.interact_count, 0)


func test_walking_away_clears_the_prompt() -> void:
	await _teleport(_bench.global_position + Vector3(0, 0, 1.0), Vector3.FORWARD)
	assert_eq(_player.current_interactable, _bench)
	await _teleport(Vector3.ZERO)
	assert_null(_player.current_interactable)
	assert_false(_player.hud.is_prompt_visible())


func test_a_message_is_a_toast_that_goes_after_a_while() -> void:
	var toasts := _player.hud.toasts
	toasts.lifetime_sec = 0.3
	assert_eq(_player.hud.last_toast(), {}, "no toast at first")
	_player.show_message("Pack full", "Glowcap", "Make room, then gather it.", BvToasts.KIND_WARNING)
	assert_eq(_player.hud.last_toast(), {"eyebrow": "Pack full", "title": "Glowcap", "body": "Make room, then gather it."})
	var card := toasts.get_toasts()[0]
	assert_eq(card.get_node("Row/Text/Title").theme_type_variation, UiTokens.TYPE_TITLE_WARNING)
	assert_eq(_scene.find_children("Message", "Label", true, false), [], "no message label")
	await wait_seconds(0.6)
	assert_eq(_player.hud.last_toast(), {}, "gone after its time")


func test_look_toward_turns_the_model_and_the_camera() -> void:
	_player.look_toward(Vector3.RIGHT)
	assert_gt(_player.get_facing().dot(Vector3.RIGHT), 0.99, "the model faces +X")
	var camera: Camera3D = _scene.get_node("%Player/%Camera3D")
	var view := -camera.global_basis.z
	view.y = 0.0
	assert_gt(view.normalized().dot(Vector3.RIGHT), 0.99, "the camera looks the same way")
