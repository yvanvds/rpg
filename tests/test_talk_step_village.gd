extends TalkCameraVillage
## End-to-end: as a talk opens the player steps up to the NPC (#329), and the camera, which
## knows where they will stand, comes in for both in one movement; with the setting off and at
## a hearing the player stays.

const HERE := Vector3(0.0, 0.0, -2.0)
const FAR := Vector3.ZERO
const CRATE := preload("res://scenes/world/props/crate_big.tscn")


func _apart(npc: Npc) -> float:
	var way := npc.global_position - _player.global_position
	return Vector2(way.x, way.z).length()


## The fastest the player goes until [param done], in m/s, and the camera with it (_watch, in
## which they make one physics step in a frame at most).
func _watch_both(done: Callable) -> Vector3:
	var most := [0.0]
	var last := [_player.global_position]
	var camera := await _watch(func() -> bool:
		most[0] = maxf(most[0], _player.global_position.distance_to(last[0]) * Engine.physics_ticks_per_second)
		last[0] = _player.global_position
		return done.call())
	return Vector3(camera.x, camera.y, most[0])


func test_from_far_they_end_up_near_and_the_face_is_large() -> void:
	var tallest := CharacterAppearance.preset("elf")
	tallest.set_value("height", 1.0)
	# Further apart where one is much taller, and the smaller then beside the panel.
	for one: Array in [["marta", CharacterAppearance.preset("human"), 0.23, 1.2], ["brannoc", CharacterAppearance.preset("human"), 0.21, 1.24],
			["elowen", CharacterAppearance.preset("dwarf"), 0.21, 1.42], ["brannoc", tallest, 0.13, 1.85]]:
		_player.set_appearance(one[1])
		var npc := _npc(one[0])
		await _place(one[0], HERE, FAR)
		_player.face(Vector3.FORWARD.rotated(Vector3.UP, 1.0))
		assert_true(_conversation.open(npc, _player))
		var input: LineEdit = _conversation.get_node("%MessageInput")
		assert_true(input.is_visible_in_tree() and input.editable, "the panel doesn't wait")
		var most := await _watch_both(_view.has_arrived)
		assert_lt(most.x, 12.0, "one movement of the camera")
		assert_lt(most.y, 300.0)
		assert_between(most.z, 0.3, 3.5, "a walk, and no jump of the player")
		assert_almost_eq(_apart(npc), one[3], 0.06, one[0])
		assert_lt(npc.global_position.distance_to(_on_ground(HERE)), 0.02, "who stays there")
		await wait_seconds(0.5)
		_assert_both_faces(one[0])
		assert_gt(_head_size(npc), one[2], "%s's face is large" % one[0])
		assert_gt(_player.get_facing().dot(_player.global_position.direction_to(npc.global_position)), 0.98)
		_conversation.close()
	_player.set_appearance(CharacterAppearance.preset("human"))


## #395: frames that take long, as on a busy machine, are no jump, and a jump among them is seen.
func test_what_is_measured_does_not_go_by_how_busy_the_machine_is() -> void:
	for jump: bool in [false, true]:
		await _place("marta", HERE, FAR)
		_player.face(Vector3.FORWARD.rotated(Vector3.UP, 1.0))
		_conversation.open(_npc("marta"), _player)
		var frames := [0]
		var most := await _watch_both(func() -> bool:
			frames[0] += 1
			if frames[0] % 5 == 0:
				OS.delay_msec(80)
			if jump and frames[0] == 30:
				_view._done += 0.1
				_player.global_position += Vector3.BACK * 0.1
			return _view.has_arrived())
		var name := "with a jump" if jump else "without one"
		assert_eq(most.x > 12.0, jump, "the camera, %s: %.1f m/s" % [name, most.x])
		assert_eq(most.z > 3.5, jump, "the player, %s: %.1f m/s" % [name, most.z])
		_conversation.close()
		assert_true(await wait_until(func() -> bool: return not _view.is_active(), TIMEOUT))


## #433: with 8 physics steps in a long frame, one frame would show the player out of the way, and none that they are back
## before the next talk opens: its camera came from there.
func test_a_talk_right_after_another_while_the_machine_is_busy() -> void:
	await _place("marta", HERE, FAR)
	await _talk("marta")
	var busy := func() -> void: OS.delay_msec(150)
	get_tree().process_frame.connect(busy)
	await wait_process_frames(2)
	await wait_physics_frames(4)  # So the next frame would begin while they are away.
	_conversation.close()
	await _place("marta", HERE, FAR)
	_conversation.open(_npc("marta"), _player)
	get_tree().process_frame.disconnect(busy)
	var most := await _watch(_view.has_arrived)
	assert_lt(most.x, 12.0, "one movement of the camera")
	assert_lt(most.y, 300.0)


func test_with_something_in_between_the_player_stops_and_the_camera_finds_a_view() -> void:
	var crate: Node3D = CRATE.instantiate()
	_village.add_child(crate)
	crate.global_position = _on_ground(Vector3(0.75, 0.0, -1.07))
	await _place("marta", HERE, FAR)
	await _talk("marta")
	await wait_seconds(0.5)
	assert_gt(_apart(_npc("marta")), 1.4, "they don't come so near")
	assert_almost_eq(_player.global_position.x, _on_ground(FAR).x, 0.02)
	assert_eq(_player.current_animation, &"idle")
	_assert_both_faces("with a crate in between")
	_conversation.close()
	crate.free()


func test_closed_in_the_middle_of_the_step() -> void:
	await _place("marta", HERE, FAR)
	_conversation.open(_npc("marta"), _player)
	await wait_physics_frames(18)
	assert_gt(_player.velocity.length(), 0.5, "they walk")
	assert_gt(_apart(_npc("marta")), 1.3, "and aren't there")
	_conversation.close()
	assert_true(_player.controls_enabled, "the controls come back at once")
	Input.action_press(&"move_back")
	var most := await _watch_both(func() -> bool: return not _view.is_active())
	Input.action_release(&"move_back")
	assert_lt(most.x, 14.0, "no jump of the camera")
	assert_lt(most.y, 400.0)
	assert_lt(most.z, 3.5, "nor of the player")
	assert_true(_rig.current)
	assert_gt(_apart(_npc("marta")), 1.6, "the player goes where they are told")


func test_with_the_setting_off_the_player_stays() -> void:
	get_node(^"/root/GameSettings").set_value("talk_camera", false)
	await _place("marta", HERE, FAR)
	_conversation.open(_npc("marta"), _player)
	await wait_physics_frames(60)
	assert_almost_eq(_apart(_npc("marta")), 2.0, 0.02)


func test_at_a_hearing_the_player_stays() -> void:
	await _place("marta", Vector3(-1.0, 0.0, -2.0), FAR)
	_stand(_npc("elowen"), Vector3(1.0, 0.0, -2.0), Vector3.BACK)
	var at := _player.global_position
	var judges: Array[Npc] = [_npc("marta"), _npc("elowen")]
	_conversation._start(judges, _player)
	await wait_physics_frames(60)
	assert_lt(_player.global_position.distance_to(at), 0.02)
