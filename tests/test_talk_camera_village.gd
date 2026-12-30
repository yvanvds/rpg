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


## Their heads sway by a few centimetres as they stand, and a talk may open at any moment of that: how far they are
## then went by how long the village took to start, and so by how busy the machine was (#511). So here it opens at each
## second of the clip, whose time is the test's own.
func test_it_shows_both_faces_however_they_sway() -> void:
	var smallest := CharacterAppearance.preset("dwarf")
	smallest.set_value("height", -1.0)
	smallest.set_value("leg_length", -1.0)
	var tallest := CharacterAppearance.preset("elf")
	tallest.set_value("height", 1.0)
	for looks: Array in [["the smallest dwarf", smallest, "elowen"], ["a dwarf", CharacterAppearance.preset("dwarf"), "elowen"],
			["the tallest elf", tallest, "marta"], ["a human", CharacterAppearance.preset("human"), "fizzwick"]]:
		_player.set_appearance(looks[1])
		await _place(looks[2], Vector3(0.0, 0.0, -2.0), Vector3(0.0, 0.0, -0.6))
		var npc := _npc(looks[2])
		assert_eq([npc.current_animation, _player.current_animation], [&"idle", &"idle"])
		var length := npc._animation_player.current_animation_length
		for second in int(length):
			var name := "%s with %s, from second %d" % [looks[0], looks[2], second]
			_sway_to(npc, second)
			assert_true(_conversation.open(npc, _player))
			_view.set_process(false)
			await get_tree().process_frame  # The panel is laid out.
			var stand := _view.stand
			var gone := 0.0
			var covered := 0
			while gone < TalkCamera.IN_SEC + length:
				gone += 0.1
				_sway_to(npc, second + gone)
				_view._advance(0.1)
				if _view.has_arrived() and (_is_covered(npc) or _is_covered(_player)):
					covered += 1
			assert_true(_view.has_arrived(), name)
			assert_eq(covered, 0, "%s: always clear of the panel" % name)
			assert_same(_view.stand, stand, "%s: it stays where it is" % name)
			_conversation.close()
			while _view.is_active():
				_view._advance(0.1)
	_player.set_appearance(CharacterAppearance.preset("human"))


## The faces have other places beside a quest card than beside the panel without it: it goes there, also from the same side
## and angle, and back (#511).
func test_a_quest_card_moves_it_without_a_jump() -> void:
	_player.set_appearance(CharacterAppearance.preset("dwarf"))
	await _place("elowen", Vector3(0.0, 0.0, -2.0), Vector3(0.0, 0.0, -0.6))
	await _talk("elowen")
	assert_true(_view.stand.beside)
	_view.set_process(false)
	var offer: Control = _conversation.get_node("%QuestOffer")
	var card: BvParchment = _conversation.get_node("%QuestCard")
	card.text = "Somebody took the big ladle.\n\nFind it.\n\nPlease."
	card.set_objectives([{"text": "Talk with Brannoc"}, {"text": "Look at the well"}, {"text": "Bring the ladle"}])
	for shown: bool in [true, false]:
		offer.visible = shown
		await wait_process_frames(4)  # The panel is laid out.
		var most := Vector2.ZERO
		for frame in 120:
			var before := _view.global_transform
			_view._advance(1.0 / 60.0)
			most = most.max(Vector2(before.origin.distance_to(_view.global_position), rad_to_deg(
					before.basis.get_rotation_quaternion().angle_to(_view.global_basis.get_rotation_quaternion()))) * 60.0)
		assert_eq(_view._was_tall, shown, "the card makes the panel tall")
		assert_lt(most.x, 3.0, "it moves, with the card %s" % ("there" if shown else "gone"))
		assert_lt(most.y, 20.0, "and turns")
	_view.set_process(true)
	_player.set_appearance(CharacterAppearance.preset("human"))


## Puts [param npc] and the player at this second of how they stand, each at a moment of their own.
func _sway_to(npc: Npc, second: float) -> void:
	npc._animation_player.seek(fmod(second, npc._animation_player.current_animation_length), true)
	_player._animation_player.seek(fmod(second + 4.0, _player._animation_player.current_animation_length), true)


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
