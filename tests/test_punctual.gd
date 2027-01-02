extends "res://tests/house_test.gd"
## The Punctual (#501; docs/design/plots.md, "The Punctual"), with the real player: they climb her scaffold, go over the rail to her deck and into her cabin, and come down again. The leg that stretches doesn't move while
## somebody is near it, stops where it is when they come, and puts nobody into the ground; and it seldom does so.

const OPEN := "--house reedby_punctual --plot reedby_punctual --hour 15 --at stairs --body %s"
## The way up, seen from her: to the foot of the stairs, up to where they turn, over the rail, down the two steps to her deck, and in by the door of her cabin.
const TO_DECK: Array[Vector2] = [Vector2(4.05, 1.9), Vector2(4.05, 6.95), Vector2(2.87, 6.95), Vector2(2.87, 2.15), Vector2(0.3, 2.1)]
const TO_CABIN: Array[Vector2] = [Vector2(0.85, 0.6), Vector2(0.19, -1.7), Vector2(0.19, -3.3)]
## How high her deck is over the ground in her middle, where she hangs through (#583).
const DECK := 4.99
## Seconds after which it is at its highest, and after which it is done.
const HIGHEST := 4.9
const DONE := 16.0

var _boat: Transform3D
var _leg: WalkingLeg


func _open_boat(body := "human") -> void:
	await _open(OPEN % body)
	var plot: Plot = _look.plots[_house]
	_leg = plot.find_children("*", "WalkingLeg", true, false)[0]
	# As her line in data/plots/reedby_punctual.json says.
	_boat = _house.global_transform * Transform3D(Basis(Vector3.UP, deg_to_rad(97.0)), Vector3(-0.5, 0.0, 0.5))


func _walk_over(places: Array[Vector2]) -> String:
	for at in places:
		var problem := await _walk_to(_boat * Vector3(at.x, 0.0, at.y), REACH, false)
		if not problem.is_empty():
			return "to %s: %s" % [at, problem]
	return ""


func _high() -> float:
	return (_boat.affine_inverse() * _player.global_position).y


func test_one_climbs_to_her_deck_and_into_her_cabin_and_gets_down_again() -> void:
	for body: String in ["human", "tallest_elf"]:
		await _open_boat(body)
		_go_fast(FAST)
		assert_eq(await _walk_over(TO_DECK), "", body)
		assert_almost_eq(_high(), DECK, 0.1, "%s is on her deck" % body)
		if body == "human":
			assert_eq(await _walk_over(TO_CABIN), "")
			assert_almost_eq(_high(), DECK, 0.1)
			var out := TO_CABIN.slice(0, 2)
			out.reverse()
			assert_eq(await _walk_over(out), "", "out of the cabin")
		var down := TO_DECK.duplicate()
		down.reverse()
		assert_eq(await _walk_over(down), "", "%s, down" % body)
		assert_lt(absf(_high()), 0.3, "%s is on the ground" % body)
		_go_fast(1)
		_look.free()


func _wait(seconds: float) -> void:
	await wait_physics_frames(roundi(seconds * _ticks))


func test_the_leg_goes_up_and_comes_down_where_it_was() -> void:
	await _open_boat()
	_go_fast(FAST)
	_put(_boat * Vector3(6.0, 0.6, 7.0))
	await _wait(0.5)
	var stood := _leg.sole()
	assert_almost_eq(stood.y, _house.global_position.y, 0.1, "it stands on the ground")
	_leg.stretch()
	assert_true(_leg.get_node(^"Valve") is MeshInstance3D)
	await _wait(0.5)
	assert_true(_leg.get_node(^"Valve").visible, "it lets off steam first")
	assert_lt(_leg.sole().distance_to(stood), 0.01, "and stands")
	await _wait(HIGHEST)
	assert_gt(_leg.sole().y - stood.y, 0.7)
	await _wait(DONE - HIGHEST)
	assert_false(_leg.is_moving())
	assert_lt(_leg.sole().distance_to(stood), 0.01)


func test_it_waits_for_who_is_near_and_puts_nobody_into_the_ground() -> void:
	await _open_boat()
	_go_fast(FAST)
	var stood := _leg.sole()
	var out := _leg.global_basis.x.normalized()
	# Against its foot.
	_put(stood + out * 1.15 + Vector3.UP * 0.1)
	await _wait(0.3)
	assert_false(_leg.is_free())
	_leg.stretch()
	await _wait(6.0)
	assert_true(_leg.is_moving())
	assert_lt(_leg.sole().distance_to(stood), 0.001, "it waits")
	# They go away, and it begins; they come back, under it.
	_put(stood + out * 7.0 + Vector3.UP * 0.3)
	await _wait(HIGHEST)
	var high := _leg.sole()
	assert_gt(high.y - stood.y, 0.7)
	_put(stood + out * 0.1 + Vector3.UP * 0.05)
	await _wait(0.5)
	high = _leg.sole()
	await _wait(8.0)
	assert_lt(_leg.sole().distance_to(high), 0.001, "it stays in the air")
	assert_true(_player.is_on_floor())
	assert_almost_eq(_player.global_position.y, stood.y, 0.12, "on the ground")
	# They walk out from under it, and it stamps.
	assert_eq(await _walk_to(stood + out * 5.0, REACH, false), "")
	await _wait(DONE)
	assert_false(_leg.is_moving())
	assert_lt(_leg.sole().distance_to(stood), 0.01)
	assert_gt(_player.global_position.y, stood.y - 0.3)


func test_who_stands_on_its_foot_keeps_it_down() -> void:
	await _open_boat()
	var stood := _leg.sole()
	_put(stood + _leg.global_basis.x.normalized() * 0.5 + Vector3.UP * 0.5)
	await _wait(0.3)
	_leg.stretch()
	await _wait(3.5)
	assert_lt(_leg.sole().distance_to(stood), 0.001)


func test_the_boat_moves_seldom_and_mostly_only_lets_off_steam() -> void:
	await _open_boat()
	_put(_boat * Vector3(6.0, 0.6, 7.0))
	await _wait(0.3)
	_leg.set_physics_process(false)
	var steams := PackedFloat32Array()
	var stretches := PackedFloat32Array()
	var valve := _leg.get_node(^"Valve") as MeshInstance3D
	var was := INF
	var moved := _leg.is_moving()
	# Three hours.
	for i in 3 * 3600 * 4:
		_leg._physics_process(0.25)
		var since: float = valve.get_instance_shader_parameter(&"since") if valve.visible else INF
		if since < was:
			steams.append(i * 0.25)
		was = since
		if _leg.is_moving() and not moved:
			stretches.append(i * 0.25)
		moved = _leg.is_moving()
	assert_between(steams.size(), 60, 190)
	assert_between(stretches.size(), 15, 65)
	assert_gt(steams.size(), 2 * stretches.size() - 2, "mostly that is all")
	var gaps := []
	for i in range(1, stretches.size()):
		gaps.append(stretches[i] - stretches[i - 1])
	assert_gt(gaps.min(), 100.0, "one never sees it twice in a minute")
	assert_gt(gaps.max(), 1.5 * gaps.min(), "nor can one tell when")


func test_the_knee_bends_so_that_the_ankle_is_where_it_has_to_be() -> void:
	for ankle: Vector2 in [Vector2(0.6, -3.9), Vector2(0.4, -3.0), Vector2(1.8, -2.5), Vector2(0.0, -2.2)]:
		var turns := WalkingLeg.bent(ankle, 2.05, 2.5)
		var knee := Vector2(sin(turns.x), -cos(turns.x)) * 2.05
		assert_almost_eq(knee + Vector2(sin(turns.y), -cos(turns.y)) * 2.5, ankle, Vector2.ONE * 0.001)
		assert_gt(knee.x, ankle.x * 2.05 / 4.55, "the knee goes out")
	# One that is asked too far is straight, and no more.
	var straight := WalkingLeg.bent(Vector2(0, -9), 2.0, 2.4)
	assert_almost_eq(straight.x, straight.y, 0.25)
	assert_true(is_finite(straight.x) and is_finite(straight.y))
