extends "res://tests/house_test.gd"
## End-to-end: a house with ladders that one climbs (#585; docs/design/houses.md), the Tally House of the Quillworts, with the real player in its small scene (scenes/debug/house_look.tscn).
##
## - The tallest elf goes in at the front door, up both ladders with the usual keys, down again and out. The camera is never in a wall, a floor or the thatch.
## - The rail behind who comes up doesn't hold the camera, which looks from right behind them there and not past the post at its corner.
## - Who walks up to the hole from any side doesn't fall in.


func test_the_tallest_elf_climbs_to_every_room_and_out_again() -> void:
	await _open("--house quillwort --body tallest_elf --hour 15")
	assert_eq(_house.stairs.filter(func(stair: Dictionary) -> bool: return stair.get("climbs", false)).size(), 2, "two ladders")
	assert_eq(await _walk_through(), "")


func test_the_rail_round_the_hole_does_not_hold_the_camera() -> void:
	await _open("--house quillwort --body human --hour 15")
	_go_fast(FAST)
	var stair: Dictionary = _house.stairs.filter(func(one: Dictionary) -> bool: return one.to == "fairy_floor")[0]
	_put(_house.to_global(stair.foot) + Vector3.UP * 0.05)
	await wait_physics_frames(10)
	var camera := _player.get_viewport().get_camera_3d()
	var aside := [camera.h_offset, INF, 0.0]
	var visual: Node3D = _player.get_node(^"Visual")
	var steps := [0, 0]
	var problem: String = await OnLadder.go(_player, _house, stair, true, func() -> String:
		steps[0] += 1
		steps[1] += int(not visual.is_visible_in_tree())
		aside[1] = minf(aside[1], camera.h_offset)
		return "")
	assert_eq(problem, "")
	assert_lt(aside[1], 0.1, "right behind them where the rail is between")
	assert_gt(aside[0], 0.2, "and over the shoulder before that")
	assert_lt(float(steps[1]) / _ticks, 1.2, "seconds that one does not see them, on %d steps" % steps[0])


func test_nobody_walks_into_the_hole() -> void:
	await _open("--house quillwort --body gnome --hour 15 --at fairy_floor")
	_go_fast(FAST)
	var stair: Dictionary = _house.stairs.filter(func(one: Dictionary) -> bool: return one.to == "fairy_floor")[0]
	var top := _house.to_global(stair.top)
	var way: Vector3 = (_house.global_basis * (stair.top - stair.foot) * Vector3(1, 0, 1)).normalized()
	var hole: Vector3 = top - way * 1.0
	# From the room, from the corner behind it, and from where one gets off, the one side without a rail: there the ladder itself stops them.
	for from: Vector3 in [hole + way.rotated(Vector3.UP, -PI / 2.0) * 1.3, hole + way.rotated(Vector3.UP, -PI * 0.75) * 1.4, top]:
		_put(from + Vector3.UP * 0.05)
		await wait_physics_frames(10)
		_player.look_toward((hole - from) * Vector3(1, 0, 1))
		Input.action_press(&"move_forward")
		for frame in 150:
			await get_tree().physics_frame
		Input.action_release(&"move_forward")
		assert_almost_eq(_player.global_position.y, top.y, 0.15, "still on the floor, from %s, at %s" % [from, _player.global_position])
