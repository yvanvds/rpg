extends "res://tests/race_track_test.gd"
## The stand at the race track of Goldthorpe (#506), with the real player: they go up into it and into the Hall's box, from where they see all of the course.

## In the stand, seen from its front: from the foot of the Hall's stair, past its landing and down to the chairs; and from there to the benches on the left and on the right, as far down as one can sit.
const BOX := [Vector2(-0.2, -8.2), Vector2(-0.2, -2.6), Vector2(-0.2, 0.05), Vector2(0.45, 0.6), Vector2(0.45, 1.6)]
const TO_LEFT := [Vector2(0.45, 0.6), Vector2(-0.2, 0.05), Vector2(-0.2, -2.9), Vector2(-4.2, -2.95), Vector2(-9.3, -2.5), Vector2(-9.16, -0.96), Vector2(-8.85, 2.7)]
const DOWN_LEFT := [Vector2(-9.16, -0.96), Vector2(-9.3, -2.5), Vector2(-12.08, -2.26), Vector2(-12.52, -7.6)]
const TO_RIGHT := [Vector2(-0.2, -8.2), Vector2(-0.2, -2.4), Vector2(3.3, -2.07), Vector2(7.58, -1.77), Vector2(7.46, -0.16), Vector2(7.27, 2.5)]
const DOWN_RIGHT := [Vector2(7.46, -0.16), Vector2(7.58, -1.77), Vector2(10.17, -1.59), Vector2(10.51, -7.0)]


func test_one_goes_into_the_box_and_to_the_benches_and_sees_the_course() -> void:
	await _open_track()
	_go_fast(FAST)
	_put(_stand * Vector3(-0.2, 0.3, -9.0))
	assert_eq(await _run(_stand, BOX), "", "up the red carpet, to the chairs")
	assert_gt(_up(), 1.9)
	assert_eq(_hidden(), PackedStringArray(), "from the box")
	assert_eq(await _run(_stand, TO_LEFT), "", "round by the landing, and down between the benches")
	assert_gt(_up(), 0.9)
	assert_eq(await _run(_stand, DOWN_LEFT), "", "and down their own stair")
	assert_lt(_up(), 0.6)
	_put(_stand * Vector3(-0.2, 0.3, -9.0))
	assert_eq(await _run(_stand, TO_RIGHT), "", "to the benches on the other side")
	assert_gt(_up(), 0.9)
	assert_eq(await _run(_stand, DOWN_RIGHT), "")
	assert_lt(_up(), 0.9)


## How high they are over the ground in the middle of the stand.
func _up() -> float:
	return _player.global_position.y - float(_look.ground_at(Vector2(_stand.origin.x, _stand.origin.z)))


## Which parts of the course they don't see from where they are, over the back of a horse, not even from the chair beside it: the clock stands before some of it, and a post.
func _hidden() -> PackedStringArray:
	var hidden: PackedStringArray = []
	for at: Vector2 in COURSE:
		var there := _plot.to_global(Vector3(at.x, 0, at.y))
		there.y = float(_look.ground_at(Vector2(there.x, there.z))) + 1.7
		var behind := ""
		for aside: float in [0.0, -0.5, 0.5, -1.4, 1.4]:
			var ray := PhysicsRayQueryParameters3D.create(_player.global_position + Vector3.UP * 1.62 + _stand.basis.x * aside, there)
			ray.exclude = [_player.get_rid()]
			var hit := _player.get_world_3d().direct_space_state.intersect_ray(ray)
			behind = "" if hit.is_empty() else "%s, behind %s" % [at, _plot.to_local(hit.position)]
			if hit.is_empty():
				break
		if not behind.is_empty():
			hidden.append(behind)
	return hidden
