extends TalkCameraVillage
## End-to-end: the camera of a talk goes and comes back at an even pace, also where walls make it
## come nearer on its way, at any frame rate (#351). The frames of [method _film] are the test's
## own, all equally long, so that a busy machine doesn't count. Who moves by the physics is
## filmed in real frames (#354): an NPC who walks, and the player who leaves.

const RATES: Array[float] = [30.0, 45.0, 60.0, 75.0, 144.0]
## The most its speed may differ from the mean of the speeds in the frames before and after, in m/s
## (as a second difference). Between two houses it was 14 to 24 before #351, and is under 1.
const UNEVEN := 1.5
## And that of an NPC, in real frames. Without the interpolation it is 1 to 4 (#354).
const NPC_UNEVEN := 0.1


func before_all() -> void:
	await super()
	Engine.max_physics_steps_per_frame = 2  # Real frames at 45 a second need as many.


## Lets the camera go on by [param rate] frames a second until [param done], and returns where it
## was in each frame.
func _film(rate: float, done: Callable) -> PackedVector3Array:
	var places: PackedVector3Array = [get_viewport().get_camera_3d().get_camera_transform().origin]
	while not done.call() and places.size() < 10.0 * rate:
		_view._advance(1.0 / rate)
		places.append(get_viewport().get_camera_3d().get_camera_transform().origin)
	assert_true(done.call(), "it gets there")
	return places


func _assert_even(places: PackedVector3Array, rate: float, name: String) -> void:
	var speeds: PackedFloat32Array = []
	for i in range(1, places.size()):
		speeds.append(places[i].distance_to(places[i - 1]) * rate)
	var most := 0.0
	for i in range(1, speeds.size() - 1):
		most = maxf(most, absf(speeds[i - 1] - 2.0 * speeds[i] + speeds[i + 1]))
	assert_lt(most, UNEVEN, "%s, %d frames a second: an even pace" % [name, rate])


## The camera has room round it at each of [param places], and nothing solid is before the player.
func _assert_no_wall(places: PackedVector3Array, name: String) -> void:
	var blockers := SightBlockers.new(_view.get_world_3d(), [_player, _npc("marta")])
	var inside := 0
	for place in places:
		if not blockers.has_room(place, 0.12) or blockers.way_free(_player.eye_position(), place, 0.05) < 0.98:
			inside += 1
	assert_eq(inside, 0, "%s: never in or behind a wall" % name)


## Opens a talk with Marta, whose camera then waits for [method _film].
func _open() -> void:
	assert_true(_conversation.open(_npc("marta"), _player))
	_view.set_process(false)
	await get_tree().process_frame  # The panel is laid out.


func _is_back() -> bool:
	return not _view.is_active()


func test_between_two_houses_it_goes_and_comes_back_at_an_even_pace() -> void:
	_put_house(Vector3(-2.0, 0.0, 9.0))
	_put_house(Vector3(3.4, 0.0, 9.0))
	for rate in RATES:
		await _place("marta", Vector3(0.7, 0.0, 8.0), Vector3(0.7, 0.0, 9.25))
		await _open()
		assert_ne(_view.stand.kind, TalkCamera.Kind.FACES, "there is no room beside them")
		var there := _film(rate, _view.has_arrived)
		_assert_even(there, rate, "going")
		_assert_no_wall(there, "going")
		_conversation.close()
		var back := _film(rate, _is_back)
		_assert_even(back, rate, "coming back")
		_assert_no_wall(back, "coming back")


func test_it_goes_evenly_with_a_player_who_walks_off() -> void:
	var max_fps := Engine.max_fps
	var film := DrawnFrames.of([_view, _rig, _player.get_node(^"%Visual")] as Array[Node3D])
	add_child_autofree(film)
	for rate: int in [45, 75, 144]:
		await _place("marta", Vector3(0.0, 0.0, -2.0), Vector3(0.0, 0.0, -0.8))
		await _talk("marta")
		Engine.max_fps = rate
		Input.action_press(&"move_back")
		_conversation.close()
		await wait_physics_frames(10)  # They get going at once.
		film.start()
		assert_true(await wait_until(_is_back, TIMEOUT))
		await wait_physics_frames(10)
		film.stop()
		Input.action_release(&"move_back")
		Engine.max_fps = max_fps
		assert_gt(film.places.size(), 12, "frames")
		assert_gt(film.mean_speed(2), 1.0, "the player walks")
		assert_lt(film.unevenness(1), NPC_UNEVEN, "their own camera, at most %d frames a second" % rate)
		# What the screen shows: the camera of the talk, and then the player's own.
		var handed_over := film.places.size()
		for i in film.places.size():
			if film.places[i][0].origin.distance_to(film.places[i][1].origin) < 0.001:
				handed_over = i
				break
		assert_between(handed_over, 1, film.places.size() - 2, "it comes to where that one is, and gives it the screen there")
		for i in range(handed_over, film.places.size()):
			film.places[i][0] = film.places[i][1]
		assert_lt(film.unevenness(0), UNEVEN, "the camera on the screen, at most %d frames a second" % rate)


func test_an_npc_walks_evenly_and_does_not_slide_when_put_elsewhere() -> void:
	var max_fps := Engine.max_fps
	var marta := _npc("marta")
	var film := DrawnFrames.of([marta, marta._visual] as Array[Node3D])
	add_child_autofree(film)
	for rate: int in [45, 75, 144]:
		await _place("marta", Vector3(0.0, 0.0, -2.0), AWAY)
		marta._set_target(_on_ground(Vector3(0.0, 0.0, 6.0)), marta.body_walk_speed())
		marta.state = Npc.State.WALKING
		await wait_physics_frames(40)
		Engine.max_fps = rate
		film.start()
		await wait_physics_frames(60)
		film.stop()
		Engine.max_fps = max_fps
		assert_gt(film.mean_speed(1), 1.0, "she walks")
		assert_lt(film.unevenness(1), NPC_UNEVEN, "at most %d frames a second" % rate)
	var saved := marta.save_state()
	var there := _on_ground(Vector3(8.0, 0.0, 0.0))
	saved.position = [there.x, there.y, there.z]
	Engine.max_fps = 144
	marta.load_state(saved)
	film.start()
	while film.places.size() < 8:
		await film.noted
	Engine.max_fps = max_fps
	for frame: Array in film.places:
		assert_lt(frame[1].origin.distance_to(there), 0.5, "at once")


func test_a_curve_under_what_is_free() -> void:
	var values: PackedFloat32Array = []
	for i in 49:
		values.append(1.2 if i in [9, 10, 11, 30] else 3.5 - i / 24.0)
	var curve := TalkCamera.smooth_under(values, 0.15)
	assert_eq(curve.size(), values.size())
	assert_almost_eq(curve[0], values[0], 0.0001)
	assert_almost_eq(curve[-1], values[-1], 0.0001)
	for i in values.size():
		assert_lte(curve[i], values[i] + 0.0001, "never above")
		assert_gte(curve[i], 1.2, "nor lower than the lowest")
	var level: PackedFloat32Array = [2.0, 2.0, 2.0, 2.0]
	assert_eq(TalkCamera.smooth_under(level, 0.15), level)
