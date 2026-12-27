extends TalkCameraVillage
## End-to-end: in a talk the camera comes near and shows both faces above the panel, whoever
## they are, never jumps, and goes back to the player's own camera.


func test_it_shows_both_faces_whoever_they_are() -> void:
	var smallest := CharacterAppearance.preset("dwarf")
	smallest.set_value("height", -1.0)
	smallest.set_value("leg_length", -1.0)
	var tallest := CharacterAppearance.preset("elf")
	tallest.set_value("height", 1.0)
	for looks: Array in [["a human", CharacterAppearance.preset("human"), ["marta", "brannoc", "elowen"]],
			["the smallest dwarf", smallest, ["marta", "brannoc", "elowen"]], ["the tallest elf", tallest, ["marta", "brannoc", "elowen"]],
			["a gnome", CharacterAppearance.preset("gnome"), ["elowen", "fizzwick"]], ["a human", CharacterAppearance.preset("human"), ["fizzwick"]]]:
		_player.set_appearance(looks[1])
		for id: String in looks[2]:
			await _place(id, Vector3(0.0, 0.0, -2.0), Vector3(0.0, 0.0, -0.6))
			await _talk(id)
			var name := "%s with %s" % [looks[0], id]
			_assert_both_faces(name)
			assert_true(_view.current)
			assert_false(_npc(id).nameplate.visible, "the panel has the name")
			if looks[0] == "a human" and id == "fizzwick":
				assert_gt(_head_size(_npc(id)), 0.12, "%s: a small head, and far below the player's" % name)
			elif looks[0] == "a human":
				assert_between(_head_size(_npc(id)), 0.19, 0.27, "%s: about a quarter of the height" % name)
			_conversation.close()
	_player.set_appearance(CharacterAppearance.preset("human"))


func test_nothing_jumps_as_it_comes_and_goes() -> void:
	await _place("marta", Vector3(0.0, 0.0, -2.0), Vector3(0.0, 0.0, -0.4))
	_player.camera_yaw += 0.6  # The player looks aside.
	_player.rotate_camera(Vector2.ZERO)
	await wait_physics_frames(2)
	var yaw := _player.camera_yaw
	_conversation.open(_npc("marta"), _player)
	var most := await _watch(_view.has_arrived)
	assert_lt(most.x, 12.0, "it moves in, and doesn't jump")
	assert_lt(most.y, 300.0)
	var facing := _player.get_facing()
	assert_gt(facing.dot(Vector3.FORWARD), 0.98, "the player has turned to her")
	_conversation.close()
	assert_true(_player.controls_enabled, "at once")
	await wait_physics_frames(3)
	assert_false(_npc("marta").nameplate.visible, "her nameplate waits until the camera is back")
	most = await _watch(func() -> bool: return not _view.is_active())
	assert_lt(most.x, 14.0, "nor on its way back")
	assert_lt(most.y, 400.0)
	assert_true(_rig.current)
	assert_eq(_player.camera_yaw, yaw, "the player looks where they looked")


func test_a_talk_that_closes_as_the_camera_is_on_its_way() -> void:
	await _place("marta", Vector3(0.0, 0.0, -2.0), Vector3(0.0, 0.0, -0.4))
	_conversation.open(_npc("marta"), _player)
	await wait_seconds(0.3)
	_conversation.close()
	var most := await _watch(func() -> bool: return not _view.is_active())
	assert_lt(most.x, 14.0)
	assert_true(_rig.current)


func test_the_setting_turns_it_off() -> void:
	get_node(^"/root/GameSettings").set_value("talk_camera", false)
	await _place("marta", Vector3(0.0, 0.0, -2.0), Vector3(0.0, 0.0, -0.4))
	_conversation.open(_npc("marta"), _player)
	await wait_physics_frames(3)
	assert_false(_view.is_active())
	assert_true(_rig.current)
	assert_true(_npc("marta").nameplate.visible)
	assert_almost_eq(rad_to_deg(wrapf(_player.camera_yaw, -PI, PI)), _conversation.camera_turn_deg, 0.5, "it swings aside")
