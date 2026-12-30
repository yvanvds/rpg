extends GutTest
## For the tests of a house that one walks through (tests/test_house*.gd): the small scene of the Hobdays' with the real player in it (scenes/debug/house_look.tscn), and the walk through
## all of its rooms.

const LOOK := "res://scenes/debug/house_look.tscn"
const TIMEOUT := 30.0
## Metres on the way at which one turns to the next point.
const REACH := 0.3
## Metres before and behind a door from which one goes through.
const BEFORE := 0.75
## The most that one may go down in a step of the physics: a step of the stair, and a little.
const DROP := 0.25
## So many times as fast as in the game one walks here, in as many more steps of the physics: each step is as long as in the game.
const FAST := 4

var _ticks := Engine.physics_ticks_per_second
var _steps := Engine.max_physics_steps_per_frame
var _clock: Node
var _saved := {}
var _look: Node3D
var _house: House
var _player: Player


func before_all() -> void:
	_clock = get_node(^"/root/GameClock")
	_saved = {"hour": _clock.hour, "paused": _clock.paused}


func after_each() -> void:
	_go_fast(1)
	Input.action_release(&"move_forward")
	if is_instance_valid(_look):
		_look.free()
	_clock.hour = _saved.hour
	_clock.paused = _saved.paused


func _go_fast(times: int) -> void:
	Engine.time_scale = times
	Engine.physics_ticks_per_second = _ticks * times
	Engine.max_physics_steps_per_frame = _steps * times


func _open(arguments: String) -> void:
	_look = load(LOOK).instantiate()
	_look.arguments = arguments.split(" ")
	_player = _look.get_node(^"Player")
	_player.capture_mouse = false
	add_child(_look)
	assert_eq(_look.problem, "")
	_house = _look.house
	await wait_physics_frames(3)


# -- The way --------------------------------------------------------------------

func _door_between(a: String, b: String) -> HouseDoor:
	for door in _house.doors():
		if door.leads == PackedStringArray([a, b]) or door.leads == PackedStringArray([b, a]):
			return door
	return null


## The rooms on the way from [param from] to [param to], by the doors and the stairs.
func _rooms_between(from: String, to: String) -> PackedStringArray:
	var came := {from: ""}
	var next: Array[String] = [from]
	while not next.is_empty() and not came.has(to):
		var here: String = next.pop_front()
		var ways: Array = _house.doors().map(func(door: HouseDoor) -> Array: return Array(door.leads)) + _house.stairs.map(func(stair: Dictionary) -> Array: return [stair.from, stair.to])
		for way: Array in ways:
			if here in way and here != "":
				var other: String = way[1 - way.find(here)]
				if not came.has(other):
					came[other] = here
					next.append(other)
	var rooms := PackedStringArray([to])
	while rooms[0] != from:
		rooms.insert(0, came[rooms[0]])
	return rooms


func _walk_through() -> String:
	_go_fast(FAST)
	var here := _house.rooms[0].id as String
	var front := _door_between("", here)
	var problem := await _go_through(front, true)
	var seen := {here: true}
	for room in _house.rooms:
		if seen.has(room.id) or not problem.is_empty():
			continue
		problem = await _go_to(here, room.id, seen)
		here = room.id
	if problem.is_empty():
		problem = await _go_to(here, _house.rooms[0].id, seen)
	if problem.is_empty():
		problem = await _go_through(front, false)
	if problem.is_empty() and _house.room_at(_player.global_position) >= 0:
		problem = "still inside at %s" % _player.global_position
	if problem.is_empty() and seen.size() < _house.rooms.size():
		problem = "was only in %s" % ", ".join(seen.keys())
	return problem


func _go_to(from: String, to: String, seen: Dictionary) -> String:
	var rooms := _rooms_between(from, to)
	for i in range(1, rooms.size()):
		var door := _door_between(rooms[i - 1], rooms[i])
		var problem := ""
		if door != null:
			problem = await _go_through(door, door.leads[1] == rooms[i])
		else:
			var stair: Dictionary = _house.stairs.filter(func(one: Dictionary) -> bool: return rooms[i] in [one.from, one.to] and rooms[i - 1] in [one.from, one.to])[0]
			# Round the end of the well, not over it.
			var round_it: Vector3 = Vector3(stair.top.x, stair.top.y, _house.to_local(_house.middle_of(stair.to)).z)
			var ends := [stair.foot, stair.top, round_it] if stair.to == rooms[i] else [round_it, stair.top, stair.foot]
			for end: Vector3 in ends:
				if problem.is_empty():
					problem = await _walk_to(_house.to_global(end))
		if not problem.is_empty():
			return problem
		if _house.room_at(_player.global_position) != _house.rooms.find_custom(func(room: Dictionary) -> bool: return room.id == rooms[i]):
			return "not in %s but at %s" % [rooms[i], _player.global_position]
		seen[rooms[i]] = true
		problem = await _walk_to(_house.middle_of(rooms[i]))
		if not problem.is_empty():
			return problem
	return ""


## Goes up to [param door], opens it with the key if it is shut, and goes through.
func _go_through(door: HouseDoor, with_it: bool) -> String:
	var way := _house.global_basis * door.way * (1.0 if with_it else -1.0)
	var problem := await _walk_to(door.threshold() - way * BEFORE)
	if not problem.is_empty():
		return problem
	if not door.is_open:
		_player.look_toward(way)
		await wait_physics_frames(6)
		if _player.current_interactable == null or _player.current_interactable.get_parent() != door:
			return "the door to %s is not offered at %s" % [door.leads, _player.global_position]
		var key := InputEventAction.new()
		key.action = &"interact"
		key.pressed = true
		Input.parse_input_event(key)
		await wait_seconds(HouseDoor.SECONDS + 0.1)
		if not door.is_open:
			return "the door to %s did not open" % door.leads
	return await _walk_to(door.threshold() + way * BEFORE)


func _walk_to(point: Vector3) -> String:
	var space := _player.get_world_3d().direct_space_state
	var before := _player.global_position.y
	var in_air := 0
	var hidden := 0
	var near := PhysicsShapeQueryParameters3D.new()
	near.shape = SphereShape3D.new()
	(near.shape as SphereShape3D).radius = 0.06
	near.exclude = [_player.get_rid()]
	var problem := ""
	var left := 700
	Input.action_press(&"move_forward")
	while problem.is_empty():
		var to := point - _player.global_position
		to.y = 0.0
		if to.length() < REACH:
			break
		_player.camera_yaw = atan2(-to.x, -to.z)
		await get_tree().physics_frame
		left -= 1
		var at := _player.global_position
		in_air = 0 if _player.is_on_floor() else in_air + 1
		var eye := _player.get_viewport().get_camera_3d().get_camera_transform().origin
		hidden = hidden + 1 if not space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * minf(1.2, _player.get_node(^"CameraPivot").position.y), eye, 1, [_player.get_rid()])).is_empty() else 0
		near.transform.origin = eye
		if before - at.y > DROP:
			problem = "fell %.2f m at %s" % [before - at.y, at]
		elif in_air > 25:
			problem = "not on the floor at %s" % at
		elif not space.intersect_shape(near, 1).is_empty():
			problem = "the camera of who is at %s is in a wall, at %s" % [at, eye]
		elif hidden > 30:
			problem = "one does not see who is at %s from %s" % [at, eye]
		elif left <= 0:
			problem = "stuck at %s on the way to %s" % [at, point]
		before = at.y
	Input.action_release(&"move_forward")
	return problem
