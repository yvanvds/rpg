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


## Two families live at it (#570). From the Hall's chairs one sees past their houses to all of the course, but for some fourteen metres behind the one in the wide bend: a horse is gone there for about a second.
func test_who_lives_at_the_track_does_not_hide_it() -> void:
	await _open_track()
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/towns/goldthorpe.json"))
	var track: Array = plan.plots.filter(func(one: Dictionary) -> bool: return one.get("plot", "") == "goldthorpe_headland")[0].at
	var near: Array = plan.houses.filter(func(one: Dictionary) -> bool: return one.get("on", "") == "headland")
	assert_eq(near.map(func(one: Dictionary) -> String: return one.house), ["paling", "threlfall"])
	for one: Dictionary in near:
		var house: House = load("res://assets/houses/%s.scn" % one.house).instantiate()
		_plot.add_child(house)
		house.position = Vector3(one.at[0] - track[0], 0, one.at[1] - track[1])
		house.rotation.y = PI - deg_to_rad(one.faces)
		house.global_position.y = float(_look.ground_at(Vector2(house.global_position.x, house.global_position.z)))
	_put(_stand * Vector3(BOX[-1].x, 2.3, BOX[-1].y))
	await wait_physics_frames(20)
	assert_gt(_up(), 1.9)
	assert_lt(_longest_hidden(), 16, "metres of the course that one doesn't see from the box")


## The longest stretch of the course that they don't see from where they are, in metres.
func _longest_hidden() -> int:
	var longest := 0
	var now := 0
	for i in COURSE.size():
		var to: Vector2 = COURSE[(i + 1) % COURSE.size()]
		for metre in ceili((COURSE[i] as Vector2).distance_to(to)):
			now = 0 if _what_hides((COURSE[i] as Vector2).move_toward(to, metre)).is_empty() else now + 1
			longest = maxi(longest, now)
	return longest


## How high they are over the ground in the middle of the stand.
func _up() -> float:
	return _player.global_position.y - float(_look.ground_at(Vector2(_stand.origin.x, _stand.origin.z)))


## Which parts of the course they don't see from where they are.
func _hidden() -> PackedStringArray:
	return PackedStringArray(COURSE.map(_what_hides).filter(func(one: String) -> bool: return not one.is_empty()))


## What stands between them and the place [param at] of the course, over the back of a horse, and not even from the chair beside it do they see past that: the clock stands before some of it, and a post. Nothing when they see it.
func _what_hides(at: Vector2) -> String:
	var there := _plot.to_global(Vector3(at.x, 0, at.y))
	there.y = float(_look.ground_at(Vector2(there.x, there.z))) + 1.7
	var behind := ""
	for aside: float in [0.0, -0.5, 0.5, -1.4, 1.4, -2.4]:
		var ray := PhysicsRayQueryParameters3D.create(_player.global_position + Vector3.UP * 1.62 + _stand.basis.x * aside, there)
		ray.exclude = [_player.get_rid()]
		var hit := _player.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			return ""
		behind = "%s, behind %s" % [at, _plot.to_local(hit.position)]
	return behind
