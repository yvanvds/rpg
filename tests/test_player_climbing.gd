extends ClimbingTest
## The player goes up and down a ladder (#584): in the smallest and the tallest body, with hands and feet that hold, the camera through the floor, and past it without
## getting on. What stops a climb: tests/test_player_climbing_stops.gd. What [PlayerClimbing] says of hands and feet: tests/test_ladder.gd.


func test_up_from_the_foot_and_down_from_the_top_in_every_size() -> void:
	# The elf on the gnomes' ladder, and a gnome on that of everybody.
	for body: String in [GNOME, "human", ELF]:
		for ladder: Ladder in [_loft, _low]:
			var who := "%s, %.2f m" % [body, ladder.height]
			_player.set_appearance(ExactView.body_of(body))
			await _get_on(ladder, Vector3(0.3, 0.0, 0.8))
			var far := await _go_off(&"move_forward")
			assert_lt(far, 0.04, who + ": nothing jumps on the way up")
			assert_almost_eq(_height(ladder), ladder.height, 0.03, who + ": on the upper floor")
			assert_true(_player.is_on_floor(), who)
			assert_lt(ladder.to_local(_player.global_position).z, -ladder.lean - 0.3, who + ": clear of the hole")
			assert_true(await _can_walk(&"move_forward"), who + ": and can go on")
			assert_almost_eq(_height(ladder), ladder.height, 0.03, who)

			await _get_on(ladder, Vector3(-0.3, ladder.height, -ladder.lean - 0.8))
			assert_gt(_player.get_facing().dot(Vector3.FORWARD), 0.9, who + ": with their face to it")
			far = await _go_off(&"move_back")
			assert_lt(far, 0.04, who + ": nothing jumps on the way down")
			assert_almost_eq(_height(ladder), 0.0, 0.03, who + ": on the lower floor")
			assert_true(_player.is_on_floor(), who)
			assert_true(await _can_walk(&"move_back"), who + ": and can go away")


func test_sprint_climbs_faster() -> void:
	var took: Array[int] = []
	for keys: Array in [[&"move_forward"], [&"move_forward", &"sprint"]]:
		await _get_on(_loft, Vector3(0.0, 0.0, 0.7))
		_hold(keys)
		var ticks := 0
		while _height(_loft) < 2.5 and ticks < 1000:
			await get_tree().physics_frame
			ticks += 1
		took.append(ticks)
	assert_lt(float(took[1]), float(took[0]) * 0.7, "%s steps" % [took])


func test_nobody_gets_on_by_walking_past_or_into_it() -> void:
	# Past the foot, past the top beside the hole, and straight at it.
	for from: Vector3 in [Vector3(1.8, 0.0, 0.5), Vector3(1.8, 3.3, -0.95), Vector3(0.0, 0.0, 1.6)]:
		_player.global_position = _loft.to_global(from)
		_player.leave_water()
		_player.look_toward(Vector3.LEFT if from.x > 0.0 else Vector3.FORWARD)
		await wait_physics_frames(3)
		_hold([&"move_forward"])
		var was_on := false
		for tick in 100:
			await get_tree().physics_frame
			was_on = was_on or _player._climb != null
		_hold([])
		assert_false(was_on, "from %s" % from)
		assert_almost_eq(_height(_loft), from.y, 0.05, "and they stay on that floor")
		if from.x > 0.0:
			assert_lt(_player.global_position.x, _loft.global_position.x - 0.8, "they came past it")
		else:
			assert_gt(_loft.to_local(_player.global_position).z, 0.1, "and it stops them")


func test_the_end_that_is_offered_is_the_one_on_their_own_floor() -> void:
	# In a gnome's low house too, and for somebody who stands right under the other end.
	_player.set_appearance(ExactView.body_of(GNOME))
	await _put(_low, Vector3(0.0, 0.0, 0.7))
	assert_eq(_player.current_interactable, _low.get_node("Foot"))
	await _put(_low, Vector3(0.0, _low.height, -0.9))
	assert_eq(_player.current_interactable, _low.get_node("Top"))
	# Under the top, behind the ladder, there is nothing to get on.
	await _put(_low, Vector3(0.0, 0.0, -0.8))
	assert_null(_player.current_interactable)


func test_hands_and_feet_stay_where_they_hold() -> void:
	# The bones as they are drawn, in the smallest and the tallest body: a foot on a rung doesn't slide, and neither does a hand.
	for body: String in [GNOME, ELF]:
		_player.set_appearance(ExactView.body_of(body))
		await _get_on(_loft, Vector3(0.0, 0.0, 0.8))
		_hold([&"move_forward"])
		assert_true(await _until(func() -> bool: return _height(_loft) > 1.0, 12.0))
		var skeleton := Gaze.skeleton_of(_player.get_model())
		var hold := _player._ladder_hold
		var held := {}
		var found := {"slid": 0.0, "rests": 0}
		var look := func() -> void:
			for bone: String in ["LeftToes", "RightToes", "LeftMiddleProximal", "RightMiddleProximal"]:
				var side := 0 if bone.begins_with("Left") else 1
				var spot := _player._climb.foot(side, hold._way) if bone.ends_with("Toes") else _player._climb.hand(side, hold._way)
				var at := hold._from.affine_inverse() * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin
				if spot.swings > 0.0001:
					held.erase(bone)
				elif held.has(bone) and spot.at.is_equal_approx(held[bone].spot) and not held[bone].has("at"):
					# From the frame after it lands: a gnome's hand lands at the end of its reach.
					held[bone].at = at
				elif held.has(bone) and spot.at.is_equal_approx(held[bone].spot):
					found.slid = maxf(found.slid, at.distance_to(held[bone].at))
					found.rests += 1
				else:
					held[bone] = {"spot": spot.at}
		# Slower, to see more of it.
		_go_fast(2)
		hold.modification_processed.connect(look)
		await _until(func() -> bool: return _height(_loft) > 1.9, 12.0)
		hold.modification_processed.disconnect(look)
		_go_fast(FAST)
		assert_gt(found.rests, 20, body)
		assert_lt(found.slid, 0.03, "%s: a hand or a foot slides %.3f m" % [body, found.slid])
		await _go_off(&"move_forward")


func test_the_camera_passes_the_floor_outside_it_and_soon() -> void:
	for body: String in [GNOME, ELF]:
		_player.set_appearance(ExactView.body_of(body))
		for up: bool in [true, false]:
			await _get_on(_loft, Vector3(0.0, 0.0, 0.8) if up else Vector3(0.0, _loft.height, -_loft.lean - 0.8))
			_hold([&"move_forward" if up else &"move_back"])
			var eye := _player.get_viewport().get_camera_3d()
			var query := PhysicsPointQueryParameters3D.new()
			query.collision_mask = 1
			query.exclude = [_player.get_rid()]
			var inside := 0
			var hidden := 0
			while _player.climbing:
				await get_tree().physics_frame
				query.position = eye.global_position
				inside += _player.get_world_3d().direct_space_state.intersect_point(query).size()
				hidden += int(not _player._visual.visible)
			_hold([])
			var who := "%s, %s" % [body, "up" if up else "down"]
			assert_eq(inside, 0, who + ": never in the floor")
			assert_lt(float(hidden) / _ticks, 1.2, who + ": and not long where their eyes are")
			await wait_physics_frames(60)
			assert_eq(_player._ladder_lift, 0.0, who + ": and then it is where it always is")
			assert_true(_player._visual.visible, who)
