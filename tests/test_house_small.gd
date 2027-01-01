extends "res://tests/house_test.gd"
## End-to-end: the house of a gnome household in a human town (#500), whose rooms are of its own size: who is tall looks in and stays outside, and the camera of a gnome is in the room with it.

const HOUSE := "tumblewick"


## Into the shed they come: what is built there is taller than who builds it.
func test_who_is_tall_does_not_fit_through_a_door_of_a_gnome() -> void:
	await _open("--house %s --body human --hour 15" % HOUSE)
	for door: HouseDoor in _house.doors().filter(func(one: HouseDoor) -> bool: return "kitchen" in one.leads and one.threshold().y < UPSTAIRS):
		door.swing(true)
		var at := door.threshold()
		var way := Vector3(door.way.x, 0, door.way.z).normalized() * (1.0 if door.leads[1] == "kitchen" else -1.0)
		_put(Vector3(at.x, 0.3, at.z) - way * 1.6)
		await wait_physics_frames(20)
		_player.camera_yaw = atan2(-way.x, -way.z)
		Input.action_press(&"move_forward")
		await wait_physics_frames(80)
		Input.action_release(&"move_forward")
		assert_lt((_player.global_position - at).dot(way), 0.1, "the door to %s keeps who is tall outside" % [door.leads])


## In every frame, and not only some steps of the physics later: how far it is back by then from what held it depends on the machine (#559).
func test_the_camera_of_a_gnome_is_in_the_room_with_it_and_not_in_its_head() -> void:
	await _open("--house %s --body gnome --hour 15" % HOUSE)
	var camera: Camera3D = _player.get_viewport().get_camera_3d()
	for id: String in ["kitchen", "middle_floor", "erasmuss_room"]:
		var room: Dictionary = _house.rooms.filter(func(one: Dictionary) -> bool: return one.id == id)[0]
		_put(room.stands + Vector3.UP * 0.05)
		for turn in 4:
			_player.camera_yaw = turn * PI / 2.0
			var nearest := INF
			var outside := PackedVector3Array()
			var until := Engine.get_physics_frames() + 25
			while Engine.get_physics_frames() < until:
				await get_tree().process_frame
				var eye := camera.global_position
				nearest = minf(nearest, Vector2(eye.x - _player.global_position.x, eye.z - _player.global_position.z).length())
				if not (room.box as AABB).grow(0.05).has_point(eye):
					outside.append(eye)
			assert_eq(outside, PackedVector3Array(), "%s: the eye is in the room, at turn %d" % [id, turn])
			assert_gt(nearest, 0.35, "%s: it is not in the head, at turn %d" % [id, turn])
