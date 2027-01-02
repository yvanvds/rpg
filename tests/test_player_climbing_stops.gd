extends ClimbingTest
## What interrupts who is on a ladder (#584): half way, letting go, what is in the hand, saved and loaded, moved, the ladder gone, and the controls away.


func test_half_way_they_hang_still_and_go_on_either_way() -> void:
	await _get_on(_loft, Vector3(0.0, 0.0, 0.8))
	_hold([&"move_forward"])
	assert_true(await _until(func() -> bool: return _height(_loft) > 1.4, 8.0))
	_hold([])
	await wait_physics_frames(60)
	var at := _player.global_position
	await wait_physics_frames(120)
	assert_true(_player.climbing)
	assert_almost_eq(_player.global_position, at, Vector3.ONE * 0.001, "they stay where they are")
	assert_between(_height(_loft), 1.3, 2.0)
	# Whichever way the camera looks, forward is up.
	_player.look_toward(Vector3.BACK)
	_hold([&"move_forward"])
	await wait_physics_frames(30)
	assert_gt(_height(_loft), at.y + 0.1)
	_hold([&"move_back"])
	await wait_physics_frames(60)
	assert_lt(_height(_loft), at.y)
	assert_gt(_player.get_facing().dot(Vector3.FORWARD), 0.95, "and they keep looking at the ladder")


func test_letting_go_half_way_and_landing() -> void:
	for body: String in [GNOME, ELF]:
		_player.set_appearance(ExactView.body_of(body))
		for key: StringName in [&"interact", &"jump"]:
			# Low, and with the body in the hole.
			for high: float in [1.0, 2.6]:
				await _get_on(_loft, Vector3(0.0, 0.0, 0.8))
				_hold([&"move_forward"])
				assert_true(await _until(func() -> bool: return _height(_loft) > high, 15.0))
				_hold([])
				await _press(key)
				assert_true(await _until(func() -> bool: return not _player.climbing, 0.2), "%s with %s at %.1f: off" % [body, key, high])
				assert_true(await _until(func() -> bool: return _player.is_on_floor() and _height(_loft) < 0.05, 3.0), "%s with %s at %.1f: they land" % [body, key, high])
				assert_true(await _can_walk(&"move_back"))


func test_what_is_in_the_hand_is_away_meanwhile_and_nothing_is_used() -> void:
	CharacterGear.wear(_player.get_model(), GearPiece.find("staff"))
	var weapon := CharacterGear.piece_node(_player.get_model(), "weapon")
	assert_true(weapon.visible)
	await _get_on(_loft, Vector3(0.0, 0.0, 0.8))
	assert_false(weapon.visible, "away on the ladder")
	assert_eq(_player.get_prompt(), {}, "and nothing else is offered there")
	await _go_off(&"move_forward")
	assert_true(weapon.visible, "and back after it")


func test_a_game_saved_on_it_is_loaded_standing() -> void:
	for high: float in [0.8, 2.6]:
		await _get_on(_loft, Vector3(0.0, 0.0, 0.8))
		_hold([&"move_forward"])
		assert_true(await _until(func() -> bool: return _height(_loft) > high, 15.0))
		_hold([])
		var saved: Dictionary = JSON.parse_string(JSON.stringify(_player.save_state()))
		# Into the same player, who is still on it.
		assert_true(_player.load_state(saved))
		assert_false(_player.climbing)
		await wait_physics_frames(10)
		assert_false(_player.climbing)
		assert_true(_player.is_on_floor())
		assert_almost_eq(_height(_loft), 0.0 if high < 1.65 else _loft.height, 0.03, "saved at %.1f" % high)
		assert_true(await _can_walk(&"move_back" if high < 1.65 else &"move_forward"))


func test_being_moved_ends_it() -> void:
	await _get_on(_loft, Vector3(0.0, 0.0, 0.8))
	_hold([&"move_forward"])
	assert_true(await _until(func() -> bool: return _height(_loft) > 1.0, 8.0))
	_hold([])
	# As a tool does it, which knows nothing of ladders.
	_player.global_position = Vector3(3.0, 0.0, 3.0)
	await wait_physics_frames(10)
	assert_false(_player.climbing)
	assert_almost_eq(_player.global_position, Vector3(3.0, 0.0, 3.0), Vector3.ONE * 0.05)
	assert_true(await _can_walk(&"move_forward"))


func test_a_ladder_that_goes_away_lets_them_fall() -> void:
	await _get_on(_loft, Vector3(0.0, 0.0, 0.8))
	_hold([&"move_forward"])
	assert_true(await _until(func() -> bool: return _height(_loft) > 1.0, 8.0))
	_hold([])
	_loft.free()
	assert_true(await _until(func() -> bool: return _player.is_on_floor() and _player.global_position.y < 0.05, 3.0))
	assert_false(_player.climbing)


func test_without_the_controls_they_hang_still_and_go_on_after() -> void:
	await _get_on(_loft, Vector3(0.0, 0.0, 0.8))
	_hold([&"move_forward"])
	assert_true(await _until(func() -> bool: return _height(_loft) > 1.2, 8.0))
	# A window opens with the key still down.
	_player.controls_enabled = false
	await wait_physics_frames(60)
	var at := _player.global_position
	await wait_physics_frames(60)
	assert_true(_player.climbing)
	assert_almost_eq(_player.global_position, at, Vector3.ONE * 0.001)
	_player.controls_enabled = true
	await _go_off(&"move_forward")
	assert_almost_eq(_height(_loft), _loft.height, 0.03)


func test_controls_taken_on_the_way_to_it_leave_them_standing() -> void:
	await _put(_loft, Vector3(0.5, 0.0, 1.1))
	await _press(&"interact")
	_player.controls_enabled = false
	await wait_physics_frames(60)
	assert_null(_player._climb)
	_player.controls_enabled = true
	assert_true(await _can_walk(&"move_back"))
