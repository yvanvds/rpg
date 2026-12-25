extends TalkCameraVillage
## End-to-end: the camera of a talk finds a place beside a wall, in a corner, with something in
## the way and with a tall panel, follows who moves, and shows all who judge at a hearing.


func test_beside_a_wall_and_in_a_corner_it_finds_a_place_for_both_faces() -> void:
	var square := _village.get_place_position("square")
	# Along the tavern's wall.
	var wall := Vector3(-16.5, 0.0, -4.0) - Vector3(square.x, 0.0, square.z)
	await _place("marta", wall, wall + Vector3(0.0, 0.0, 1.5))
	await _talk("marta")
	_assert_both_faces("along a wall")
	_conversation.close()
	# Houses to the left and behind her.
	_put_house(Vector3(-2.0, 0.0, 9.0))
	_put_house(Vector3(2.0, 0.0, 4.0))
	for places: Array in [[Vector3(0.7, 0.0, 7.1), Vector3(1.6, 0.0, 8.3)], [Vector3(1.6, 0.0, 8.3), Vector3(0.7, 0.0, 7.1)]]:
		await _place("marta", places[0], places[1])
		await _talk("marta")
		_assert_both_faces("in a corner")
		_conversation.close()


func test_where_there_is_no_room_beside_them_it_shows_the_npc_s_face() -> void:
	_put_house(Vector3(-2.0, 0.0, 9.0))
	_put_house(Vector3(3.4, 0.0, 9.0))
	await _place("marta", Vector3(0.7, 0.0, 8.0), Vector3(0.7, 0.0, 9.5))
	await _talk("marta")
	assert_ne(_view.stand.kind, TalkCamera.Kind.FACES)
	_assert_face(_npc("marta"), "between two walls")
	assert_almost_eq(_head_size(_npc("marta")), 0.25, 0.03)
	assert_lt(absf(_seen_from(_npc("marta"))), 40.0, "from the front")
	# The wall goes: both faces again.
	_houses.pop_back().free()
	assert_true(await wait_until(func() -> bool: return _view.stand.kind == TalkCamera.Kind.FACES, TIMEOUT))
	assert_true(await wait_until(_view.has_arrived, TIMEOUT))
	_assert_both_faces("the wall is gone")


func test_something_before_the_faces_sends_it_to_another_place() -> void:
	await _place("marta", Vector3(0.0, 0.0, -2.0), Vector3(0.0, 0.0, -0.4))
	await _talk("marta")
	var side := _view.stand.side
	# A bush without a collider, which only shows.
	var bush := MeshInstance3D.new()
	bush.mesh = SphereMesh.new()
	(bush.mesh as SphereMesh).radius = 0.25
	(bush.mesh as SphereMesh).height = 0.5
	_village.add_child(bush)
	bush.global_position = _view.global_position.lerp(_npc("marta").eye_position(), 0.5)
	_view._blockers.collect(get_tree().root, _view._region())
	_view._check_in = 0.0
	assert_true(await wait_until(func() -> bool: return not _view.has_arrived(), TIMEOUT), "it goes")
	var most := await _watch(_view.has_arrived)
	assert_lt(most.x, 14.0, "without a jump")
	_assert_both_faces("on the other side")
	assert_ne([_view.stand.side, _view.stand.angle], [side, TalkCamera.ANGLES[0]])
	bush.free()


func test_it_follows_who_moves() -> void:
	await _place("marta", Vector3(0.0, 0.0, -2.0), Vector3(0.0, 0.0, -0.4))
	await _talk("marta")
	_npc("marta").global_position += Vector3(-0.7, 0.0, 0.2)
	var waited := [0]
	var most := await _watch(func() -> bool:
		waited[0] += 1
		return waited[0] > 180)
	assert_between(most.x, 0.05, 6.0, "it follows, gently")
	_assert_both_faces("after she moved")


func test_a_tall_panel_covers_no_face() -> void:
	await _place("marta", Vector3(0.0, 0.0, -2.0), Vector3(0.0, 0.0, -0.4))
	await _talk("marta")
	var offer: Control = _conversation.get_node("%QuestOffer")
	var card: BvParchment = _conversation.get_node("%QuestCard")
	card.text = "Somebody took the big ladle.\n\nFind it.\n\nPlease."
	card.set_objectives([{"text": "Talk with Brannoc"}, {"text": "Look at the well"}, {"text": "Bring the ladle"}])
	offer.show()
	assert_true(await wait_until(func() -> bool: return _view.stand.beside, TIMEOUT))
	assert_true(await wait_until(_view.has_arrived, TIMEOUT))
	_assert_both_faces("beside the quest card")
	offer.hide()
	assert_true(await wait_until(func() -> bool: return not _view.stand.beside, TIMEOUT))


func test_a_hearing_shows_all_who_judge() -> void:
	await _place("marta", Vector3(-1.2, 0.0, -2.0), Vector3(0.0, 0.0, 1.0))
	_stand(_npc("elowen"), Vector3(1.2, 0.0, -2.0), Vector3.BACK)
	await wait_physics_frames(5)
	var judges: Array[Npc] = [_npc("marta"), _npc("elowen")]
	_conversation._start(judges, _player)
	assert_true(await wait_until(_view.has_arrived, TIMEOUT))
	assert_eq(_view.stand.kind, TalkCamera.Kind.SHOULDER, "past the player's shoulder")
	var far := _rig.get_camera_transform().origin.distance_to(_npc("marta").eye_position())
	for judge in judges:
		_assert_face(judge, judge.npc_id)
		assert_lt(absf(_seen_from(judge)), 45.0)
		assert_gt(_head_size(judge), 1.5 * judge.head_radius() / (far * tan(deg_to_rad(_rig.fov) * 0.5)), "nearer than before")
