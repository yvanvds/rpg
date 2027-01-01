extends "res://tests/house_test.gd"
## End-to-end: a house that one walks through (#492; docs/design/houses.md), the Hobdays', with the real player in its small scene (scenes/debug/house_look.tscn).
##
## - The tallest elf goes in at the front door, through every room, up the stair and down, and out again: they open each door with the usual key, never fall and are never stuck, and
##   the camera is never in a wall. So does a gnome, in tests/test_house_gnome.gd.
## - One goes up the stair looking aside as well, along its walls.
## - The rooms are darker than outside, by the light of their windows, and the fires burn in the evening and at night.
## - A door is not offered through a floor, and never shuts on who stands in it.


func test_the_tallest_elf_walks_through_every_room_and_out_again() -> void:
	await _open("--body tallest_elf --hour 15")
	assert_eq(await _walk_through(), "")


## They stood still where they touched the wall beside the stair, a few degrees aslant (#554).
func test_one_goes_up_the_stair_along_its_walls() -> void:
	await _open("--hour 15 --at kitchen")
	_go_fast(FAST)
	var stair := _house.stairs[0]
	var foot := _house.to_global(stair.foot)
	var top := _house.to_global(stair.top)
	for degrees: float in [15.0, -15.0, 45.0, -45.0]:
		# From where it has a wall on both sides.
		_player.global_position = foot.lerp(top, 0.15) + Vector3.UP * 0.3
		_player.velocity = Vector3.ZERO
		_player.look_toward((Vector3(top.x, foot.y, top.z) - foot).normalized().rotated(Vector3.UP, deg_to_rad(degrees)))
		await wait_physics_frames(30)
		Input.action_press(&"move_forward")
		for frame in 300:
			await get_tree().physics_frame
			if _player.global_position.y > top.y - 0.1:
				break
		Input.action_release(&"move_forward")
		assert_gt(_player.global_position.y, top.y - 0.1, "up, %.0f degrees aslant" % degrees)


func test_the_rooms_have_the_light_of_their_windows_and_their_fires() -> void:
	await _open("--hour 15 --hour 22 --at kitchen")
	for room in _house.rooms:
		assert_between(room.daylight, 0.08, 0.8, "%s is darker than outside, and not black" % room.id)
	var by_id := {}
	for room in _house.rooms:
		by_id[room.id] = room
	assert_gt(by_id.kitchen.firelight, 0.02, "the fire lights the kitchen")
	assert_lt(by_id.boys_loft.firelight, 0.002, "and not the loft")
	assert_eq(_house.burns, 0.0, "no fire by day")
	var fire: HearthFire = _house.get_node(^"Fires").get_child(0)
	assert_false(fire.visible)
	await wait_process_frames(40)
	var cycle: SunCycle = _house.sun_cycle
	assert_lt(cycle.fill_share, 0.8, "the lights that no roof stops are dim for who is inside")
	_clock.hour = 22.0
	await wait_process_frames(2)
	assert_eq(_house.burns, 1.0, "but in the evening")
	assert_true(fire.visible)
	assert_gt((fire.get_node(^"Light") as OmniLight3D).light_energy, 0.5)


func test_hearths_burn_by_the_setting_of_the_house() -> void:
	assert_eq(House.burns_at("evening", 12.0), 0.0)
	assert_eq(House.burns_at("evening", 21.0), 1.0)
	assert_eq(House.burns_at("evening", 3.0), 1.0, "through the night")
	assert_between(House.burns_at("evening", 17.2), 0.1, 0.9, "it takes a while to come up")
	assert_eq(House.burns_at("always", 12.0), 1.0)
	assert_eq(House.burns_at("never", 21.0), 0.0)


func test_a_door_shuts_on_nobody() -> void:
	await _open("--hour 15 --at kitchen")
	var door := _door_between("", "kitchen")
	door.swing(true, true)
	_player.global_position = door.threshold() + door.way * 0.1 + Vector3.UP * 0.05
	await wait_physics_frames(3)
	door.swing(false)
	await wait_physics_frames(60)
	var shape: CollisionShape3D = door.get_node(^"Leaf/Shape")
	assert_true(shape.disabled, "not solid while the player stands in it")
	_player.global_position = _house.middle_of("kitchen")
	await wait_physics_frames(5)
	assert_false(shape.disabled, "and solid when they are gone")
