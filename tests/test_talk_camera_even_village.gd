extends TalkCameraVillage
## End-to-end: the camera of a talk goes and comes back at an even pace, also where walls make it
## come nearer on its way, at any frame rate (#351). The frames are the test's own, all equally
## long, so that a busy machine doesn't count.

const RATES: Array[float] = [30.0, 60.0, 75.0, 144.0]
const PHYSICS_RATE := 60.0
## The most its speed may differ from the mean of the speeds in the frames before and after, in m/s
## (as a second difference). Between two houses it was 14 to 24 before #351, and is under 1.
const UNEVEN := 1.5


## Lets the camera go on by [param rate] frames a second until [param done], as the player walks
## by [param walk] metres a second, and returns where it was in each frame.
func _film(rate: float, done: Callable, walk := Vector3.ZERO) -> PackedVector3Array:
	var places: PackedVector3Array = [get_viewport().get_camera_3d().get_camera_transform().origin]
	var since_step := 0.0
	while not done.call() and places.size() < 10.0 * rate:
		since_step += PHYSICS_RATE / rate
		while since_step >= 1.0:
			since_step -= 1.0
			_player.global_position += walk / PHYSICS_RATE
			_view._physics_process(1.0 / PHYSICS_RATE)
		_view._advance(1.0 / rate, since_step)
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
	_view.set_physics_process(false)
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


func test_it_goes_evenly_with_a_player_who_moves_by_the_physics() -> void:
	var walk := Vector3(0.0, 0.0, 1.5)
	_player.set_physics_process(false)
	for rate in RATES:
		await _place("marta", Vector3(0.0, 0.0, -2.0), Vector3(0.0, 0.0, -0.8))
		await _open()
		# Not the first frames: the player starts at once here.
		_assert_even(_film(rate, _view.has_arrived, walk).slice(int(rate * 0.1)), rate, "going")
		_conversation.close()
		_view._advance(0.0, 1.0)
		# At the very end it is the player's own camera, which goes on by the physics.
		_assert_even(_film(rate, func() -> bool: return _view._done > 0.8, walk).slice(int(rate * 0.1)), rate, "coming back")
		_film(rate, _is_back, walk)
	_player.set_physics_process(true)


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
