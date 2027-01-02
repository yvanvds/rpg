extends GutTest
## For the tests of a house that one walks through (tests/test_house*.gd): the small scene of a house with the real player in it (scenes/debug/house_look.tscn), and the walk through all of its
## rooms, by its doors and its stairs, round the outside of it to a stair there (#494), and out on its galleries.

const WayRound := preload("res://tools/houses/way_round.gd")
const OnLadder := preload("res://tools/houses/on_ladder.gd")
const LOOK := "res://scenes/debug/house_look.tscn"
const TIMEOUT := 30.0
## Metres on the way at which one turns to the next point.
const REACH := 0.3
## And at the ends of a stair: a ladder is narrow.
const AT_STAIR := 0.12
## Metres before and behind a door from which one goes through.
const BEFORE := 0.75
## The most that one may go down in a step of the physics: a step of the stair, and a little.
const DROP := 0.36
## A door so high up has a stair or a gallery before it; and so far round the house one goes outside.
const UPSTAIRS := 1.5
const ROUND := 2.6
## Steps of the physics that one may be off the floor: who runs up a steep stair hardly touches it.
const IN_AIR := 60
## So many times as fast as in the game one walks here, in as many more steps of the physics: each step is as long as in the game.
const FAST := 4

var _ticks := Engine.physics_ticks_per_second
var _steps := Engine.max_physics_steps_per_frame
var _clock: Node
var _saved := {}
var _look: Node3D
var _house: House
var _player: Player
## So far to the side one looks for a way round what stands between, in squares of so many metres.
var _looks_round := 4.0
var _by := 0.125
## What is lower than this one steps over.
var _steps_over := 0.4
## So tall is who walks, for what they fit under.
var _tall := WayRound.TALLEST
## So near to a wall or a ceiling the camera's eye may be.
var _eye := 0.06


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


## Without its plot, unless [param arguments] name one: what is round a house is walked through in tests/test_plot_walk.gd.
func _open(arguments: String) -> void:
	_look = load(LOOK).instantiate()
	_look.arguments = (arguments if "--plot" in arguments else arguments + " --plot none").split(" ")
	_player = _look.get_node(^"Player")
	_player.capture_mouse = false
	add_child(_look)
	assert_eq(_look.problem, "")
	_house = _look.house
	await wait_physics_frames(3)


## Puts the player at [param at] at once, as the game does it: without the reset, a frame in between draws them on their way there, such as in the floor between two rooms, and that holds the camera for a while (#559).
func _put(at: Vector3) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()


# -- The way --------------------------------------------------------------------

func _front_door() -> HouseDoor:
	return _house.doors().filter(func(door: HouseDoor) -> bool: return door.called == "Front door")[0]


func _door_between(a: String, b: String) -> HouseDoor:
	for door in _house.doors():
		if door.leads == PackedStringArray([a, b]) or door.leads == PackedStringArray([b, a]):
			return door
	return null


## [the stair on the outside that ends before [param door]], or [].
func _stair_to(door: HouseDoor) -> Array[Dictionary]:
	return _house.outside_stairs.filter(func(stair: Dictionary) -> bool: return stair.to in door.leads and (stair.top as Vector3).distance_to(door.position) < 3.0)


## Whether [param stair] is so narrow that one has to stand right before it.
static func _is_ladder(stair: Dictionary) -> bool:
	return Vector2(stair.foot.x - stair.top.x, stair.foot.z - stair.top.z).length() < 3.6


## The rooms on the way from [param from] to [param to], by the doors and the stairs; "" is outside.
func _rooms_between(from: String, to: String) -> PackedStringArray:
	var came := {from: ""}
	var next: Array[String] = [from]
	while not next.is_empty() and not came.has(to):
		var here: String = next.pop_front()
		var doors := _house.doors().filter(func(door: HouseDoor) -> bool: return not "" in door.leads or door.position.y < UPSTAIRS or not _stair_to(door).is_empty())
		var ways: Array = doors.map(func(door: HouseDoor) -> Array: return Array(door.leads)) + _house.stairs.map(func(stair: Dictionary) -> Array: return [stair.from, stair.to])
		for way: Array in ways:
			if here in way:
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
	var front := _front_door()
	var here := front.leads[1]
	var problem := await _go_through(front, true)
	var seen := {here: true}
	for room in _house.rooms:
		if seen.has(room.id) or not problem.is_empty():
			continue
		problem = await _go_to(here, room.id, seen)
		here = room.id
		for door in _house.doors():
			if problem.is_empty() and here in door.leads and "" in door.leads and door.position.y > UPSTAIRS and _stair_to(door).is_empty():
				# Out on the gallery, and in again.
				problem = await _go_through(door, door.leads[1] == "")
				if problem.is_empty():
					problem = await _go_through(door, door.leads[1] != "")
	if problem.is_empty():
		problem = await _go_to(here, front.leads[1], seen)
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
		if door != null and "" in door.leads:
			problem = await _go_round_by(door, rooms[i] != "")
		elif door != null:
			problem = await _go_through(door, door.leads[1] == rooms[i])
		else:
			var stair: Dictionary = _house.stairs.filter(func(one: Dictionary) -> bool: return rooms[i] in [one.from, one.to] and rooms[i - 1] in [one.from, one.to])[0]
			var ends := [stair.foot, stair.top] if stair.to == rooms[i] else [stair.top, stair.foot]
			for j in 2:
				if problem.is_empty():
					# On the stair itself, straight.
					problem = await _walk_to(_house.to_global(ends[j]), AT_STAIR if _is_ladder(stair) else REACH, j == 0)
				if problem.is_empty() and j == 0 and stair.get("climbs", false):
					problem = await OnLadder.go(_player, _house, stair, stair.to == rooms[i], _is_eye_free)
		if not problem.is_empty():
			return problem
		if rooms[i] == "":
			continue
		problem = await _walk_to(_house.middle_of(rooms[i]))
		if not problem.is_empty():
			return problem
		if _house.room_at(_player.global_position) != _house.rooms.find_custom(func(room: Dictionary) -> bool: return room.id == rooms[i]):
			return "not in %s but at %s" % [rooms[i], _player.global_position]
		seen[rooms[i]] = true
	return ""


## In or out by a door that leads outside: round the house to it, and up the stair before it if it has one.
func _go_round_by(door: HouseDoor, is_in: bool) -> String:
	var stair := _stair_to(door)
	var all := _house.rooms.map(func(room: Dictionary) -> AABB: return room.box).reduce(func(sum: AABB, box: AABB) -> AABB: return sum.merge(box)) as AABB
	for one in _house.outside_stairs:
		all = all.expand(one.foot).expand(one.top)
	var ring := Rect2(all.position.x, all.position.z, all.size.x, all.size.z).grow(ROUND)
	var with_it := (door.leads[1] == "") != is_in
	var before: Vector3 = stair[0].foot if not stair.is_empty() else _house.to_local(door.threshold()) + door.way * (1.0 if door.leads[1] == "" else -1.0) * BEFORE
	var ways: Array[Vector3] = []
	if is_in:
		ways = _along_ring(ring, _house.to_local(_player.global_position), before)
		ways.append(before)
		if not stair.is_empty():
			ways.append(stair[0].top)
	else:
		var problem := await _go_through(door, with_it)
		if not problem.is_empty():
			return problem
		if not stair.is_empty():
			ways.append_array([stair[0].top, stair[0].foot])
	for at in ways:
		var problem := await _walk_to(_house.to_global(at))
		if not problem.is_empty():
			return problem
	return await _go_through(door, with_it) if is_in else ""


## The corners of [param ring], and the places on it nearest to where one is and goes, that one passes on the shorter way round.
static func _along_ring(ring: Rect2, from: Vector3, to: Vector3) -> Array[Vector3]:
	var on_ring := func(at: Vector3) -> Vector2:
		var flat := Vector2(at.x, at.z).clamp(ring.position, ring.end)
		var gaps := [flat.y - ring.position.y, ring.end.x - flat.x, ring.end.y - flat.y, flat.x - ring.position.x]
		match gaps.find(gaps.min()):
			0: return Vector2(flat.x, ring.position.y)
			1: return Vector2(ring.end.x, flat.y)
			2: return Vector2(flat.x, ring.end.y)
		return Vector2(ring.position.x, flat.y)
	var corners: Array[Vector2] = [ring.position, Vector2(ring.end.x, ring.position.y), ring.end, Vector2(ring.position.x, ring.end.y)]
	# How far along the ring, from its first corner.
	var how_far := func(at: Vector2) -> float:
		if is_equal_approx(at.y, ring.position.y):
			return at.x - ring.position.x
		if is_equal_approx(at.x, ring.end.x):
			return ring.size.x + at.y - ring.position.y
		if is_equal_approx(at.y, ring.end.y):
			return ring.size.x + ring.size.y + ring.end.x - at.x
		return 2.0 * ring.size.x + ring.size.y + ring.end.y - at.y
	var all := 2.0 * (ring.size.x + ring.size.y)
	var a: Vector2 = on_ring.call(from)
	var b: Vector2 = on_ring.call(to)
	var starts: float = how_far.call(a)
	var long := fposmod(how_far.call(b) - starts, all)
	var is_on := long <= all / 2.0
	var passed := corners.filter(func(corner: Vector2) -> bool:
		var off := fposmod(how_far.call(corner) - starts, all)
		return off < long if is_on else off > long)
	passed.sort_custom(func(one: Vector2, other: Vector2) -> bool:
		var first := fposmod(how_far.call(one) - starts, all)
		var second := fposmod(how_far.call(other) - starts, all)
		return first < second if is_on else first > second)
	var ways: Array[Vector3] = []
	for at: Vector2 in [a] + passed + [b]:
		ways.append(Vector3(at.x, 0.0, at.y))
	return ways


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


## What the player stands against, and where.
func _touches() -> String:
	var found := PackedStringArray()
	for i in _player.get_slide_collision_count():
		var hit := _player.get_slide_collision(i)
		found.append("%s at %s" % [_look.get_path_to(hit.get_collider()), hit.get_position()])
	return ", ".join(found)


## [param at], as high as the floor is there: those of a house are level.
func _on_floor(at: Vector3) -> Vector3:
	return at


## What the camera is in, of who climbs.
func _is_eye_free() -> String:
	var near := PhysicsShapeQueryParameters3D.new()
	near.shape = SphereShape3D.new()
	(near.shape as SphereShape3D).radius = _eye
	near.exclude = [_player.get_rid()]
	near.collision_mask = 1
	near.transform.origin = _player.get_viewport().get_camera_3d().get_camera_transform().origin
	return "" if _player.get_world_3d().direct_space_state.intersect_shape(near, 1).is_empty() else "the camera of who climbs at %s is in a wall, at %s" % [_player.global_position, near.transform.origin]


## Walks to [param point] with the key, straight there or, when it [param goes_round], round what stands between.
func _walk_to(point: Vector3, reach := REACH, goes_round := true) -> String:
	var space := _player.get_world_3d().direct_space_state
	var before := _player.global_position.y
	var in_air := 0
	var hidden := 0
	var near := PhysicsShapeQueryParameters3D.new()
	near.shape = SphereShape3D.new()
	(near.shape as SphereShape3D).radius = _eye
	near.exclude = [_player.get_rid()]
	var problem := ""
	var stands := 0
	var was := Vector3.INF
	var ways: Array[Vector3] = []
	if goes_round:
		ways = WayRound.turns(_player, point, _looks_round, _by, _steps_over, _on_floor, _tall)
	ways.append(point)
	# Time for the whole way there, and not only for how far it is.
	var far := _player.global_position.distance_to(ways[0])
	for i in range(1, ways.size()):
		far += ways[i - 1].distance_to(ways[i])
	var left := 700 + int(40.0 * far)
	Input.action_press(&"move_forward")
	while problem.is_empty():
		var to := ways[0] - _player.global_position
		to.y = 0.0
		if to.length() < (reach if ways.size() == 1 else REACH):
			ways.pop_front()
			if ways.is_empty():
				break
			continue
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
		elif in_air > IN_AIR:
			problem = "not on the floor at %s" % at
		elif not space.intersect_shape(near, 1).is_empty():
			problem = "the camera of who is at %s is in a wall, at %s" % [at, eye]
		elif hidden > 30:
			problem = "one does not see who is at %s from %s" % [at, eye]
		elif left <= 0:
			problem = "stuck at %s on the way to %s, by %s, against %s" % [at, point, ways, _touches()]
		before = at.y
		# Against a wall right beside it: that is there too.
		stands = stands + 1 if at.distance_to(was) < 0.002 else 0
		was = at
		if stands > 30 and ways.size() == 1 and Vector2(at.x - point.x, at.z - point.z).length() < REACH:
			break
	Input.action_release(&"move_forward")
	return problem
