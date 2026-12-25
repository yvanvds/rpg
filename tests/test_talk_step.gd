extends GutTest
## The step up to the NPC as a talk opens (TalkStep, Player.step_up_to; #329), with physics
## stepping, on a floor made here: how near it comes, and what it doesn't go through, onto,
## off or into. In the village, with the camera, it is tested in test_talk_step_village.gd.

const PLAYER := preload("res://scenes/player/player.tscn")
const WALK_STEPS := 200


## Water over everything beyond [member shore], to the north.
class Pond:
	extends WaterLevel
	var shore := 0.0
	var deep := 0.5

	func at(place: Vector3) -> Water:
		if place.z > shore:
			return null
		var found := Water.new()
		found.level = deep
		found.surface = deep
		found.ground = 0.0
		return found

	func ground_at(_place: Vector3) -> float:
		return 0.0


var _player: Player
var _npc: CharacterBody3D
## The furthest the player went in one physics step, and up or down, in metres.
var _most := Vector2.ZERO
var _clips: Array[StringName] = []


func before_each() -> void:
	_box(Vector3(20.0, 1.0, 20.0), Vector3(0.0, -0.5, 0.0))
	_npc = _body(Vector3(0.0, 0.0, -2.0))
	_player = PLAYER.instantiate()
	_player.capture_mouse = false
	add_child_autofree(_player)
	_player.face(Vector3.FORWARD)
	_player.set_controls_enabled(false)
	await wait_physics_frames(3)


func _box(size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	body.position = at
	add_child_autofree(body)
	return body


## Somebody, as wide as an NPC.
func _body(at: Vector3) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	(shape.shape as CapsuleShape3D).radius = 0.4
	shape.position.y = 1.0
	body.add_child(shape)
	body.position = at
	add_child_autofree(body)
	return body


func _apart() -> float:
	var way := _npc.global_position - _player.global_position
	return Vector2(way.x, way.z).length()


## Lets the player step up, until they stand still again.
func _step() -> void:
	_player.step_up_to(_npc)
	_most = Vector2.ZERO
	_clips.clear()
	var before := _player.global_position
	for step in WALK_STEPS:
		await get_tree().physics_frame
		var way := _player.global_position - before
		_most = _most.max(Vector2(Vector2(way.x, way.z).length(), absf(way.y)))
		before = _player.global_position
		if not _player.current_animation in _clips:
			_clips.append(_player.current_animation)
		if _player._talk_step == null and _player.velocity.length() < 0.01:
			return
	fail_test("it ends")


func test_from_far_the_player_walks_up_to_the_npc() -> void:
	for from: Vector3 in [Vector3.ZERO, Vector3(1.4, 0.0, -0.6), Vector3(-1.1, 0.0, -3.0), Vector3(0.0, 0.0, 0.6)]:
		_player.global_position = from
		_player.face(Vector3.FORWARD.rotated(Vector3.UP, 1.0))
		await wait_physics_frames(2)
		await _step()
		assert_almost_eq(_apart(), TalkStep.DISTANCE, 0.03, "from %s" % from)
		assert_has(_clips, &"walk")
		assert_lt(_most.x * Engine.physics_ticks_per_second, _player.body_walk_speed() * 1.05, "no faster than they walk")
		assert_eq(_player.current_animation, &"idle")
		await wait_physics_frames(30)
		assert_gt(_player.get_facing().dot(_player.global_position.direction_to(_npc.global_position)), 0.98, "facing the NPC")
	assert_eq(_npc.global_position, Vector3(0.0, 0.0, -2.0))


func test_two_of_different_heights_stand_further_apart() -> void:
	assert_almost_eq(TalkStep.distance_for(0.0), TalkStep.DISTANCE, 0.001)
	assert_almost_eq(TalkStep.distance_for(-0.35), TalkStep.DISTANCE, 0.001)
	assert_almost_eq(TalkStep.distance_for(-1.0), 1.8, 0.001)
	assert_almost_eq(TalkStep.distance_for(0.65), 1.45, 0.001)


func test_from_near_the_player_stays() -> void:
	for far: float in [0.75, 1.0, 1.2, 1.28]:
		_player.global_position = Vector3(0.0, 0.0, far - 2.0)
		await wait_physics_frames(2)
		await _step()
		assert_almost_eq(_apart(), far, 0.005)
		assert_eq(_clips, [&"idle"] as Array[StringName])


func test_a_crate_or_a_counter_in_between_stops_the_player() -> void:
	# Its near side is at z -0.8: the player's body, 0.3 m round, stops before it.
	var crate := _box(Vector3(1.0, 1.0, 0.4), Vector3(0.0, 0.5, -1.0))
	await wait_physics_frames(2)
	await _step()
	assert_between(_player.global_position.z, -0.5, -0.4, "as near as is possible")
	# One that only a shoulder would hit, and one as low as a sack, which they don't climb on.
	for place: Array in [[Vector3(0.6, 1.0, 0.4), Vector3(0.5, 0.5, -1.0)], [Vector3(1.0, 0.3, 0.4), Vector3(0.0, 0.15, -1.0)]]:
		crate.free()
		crate = _box(place[0], place[1])
		_player.global_position = Vector3.ZERO
		await wait_physics_frames(2)
		await _step()
		assert_between(_player.global_position.z, -0.5, -0.4)
		assert_almost_eq(_player.global_position.x, 0.0, 0.01, "nor do they slide along it")
	# Right before it they stay.
	_player.global_position = Vector3(0.0, 0.0, -0.46)
	await wait_physics_frames(2)
	await _step()
	assert_almost_eq(_player.global_position.z, -0.46, 0.005)
	assert_eq(_clips, [&"idle"] as Array[StringName])


func test_somebody_in_between_is_not_pushed() -> void:
	var other := _body(Vector3(0.5, 0.0, -1.0))
	await wait_physics_frames(2)
	await _step()
	assert_gt(_player.global_position.distance_to(other.global_position), 0.7)
	assert_eq(other.global_position, Vector3(0.5, 0.0, -1.0))
	# Nor who comes in between as they walk.
	other.global_position = Vector3(3.0, 0.0, -1.0)
	_player.global_position = Vector3(0.0, 0.0, 0.5)
	await wait_physics_frames(2)
	_player.step_up_to(_npc)
	await wait_physics_frames(20)
	assert_gt(_player.velocity.length(), 0.5, "they walk")
	other.global_position = Vector3(0.0, 0.0, -1.1)
	await wait_physics_frames(60)
	assert_null(_player._talk_step)
	assert_gt(_player.global_position.distance_to(other.global_position), 0.7)


func test_up_a_low_step_but_not_off_a_ledge() -> void:
	var porch := _box(Vector3(4.0, 0.15, 2.5), Vector3(0.0, 0.075, -1.85))  # From z -0.6 on.
	_npc.global_position.y = 0.15
	await wait_physics_frames(2)
	for from: float in [0.0, 0.013, 0.03, 0.047]:
		_player.global_position = Vector3(0.0, 0.0, from)
		await wait_physics_frames(2)
		await _step()
		assert_almost_eq(_apart(), TalkStep.DISTANCE, 0.03, "onto the porch, from %s" % from)
		assert_almost_eq(_player.global_position.y, 0.15, 0.01)
	porch.free()
	# The player on a platform that ends at z -0.4, 1 m up, and the NPC on another.
	_box(Vector3(4.0, 1.0, 3.0), Vector3(0.0, 0.5, 1.1))
	_box(Vector3(4.0, 1.0, 1.0), Vector3(0.0, 0.5, -2.0))
	_player.global_position = Vector3(0.0, 1.0, 0.0)
	_npc.global_position.y = 1.0
	await wait_physics_frames(2)
	await _step()
	assert_almost_eq(_player.global_position.y, 1.0, 0.01, "they don't fall")
	assert_between(_player.global_position.z, -0.4, -0.25, "and stop with their feet on it")


func test_not_into_water_and_not_as_a_swimmer() -> void:
	var pond := Pond.new()
	pond.shore = -0.4
	add_child_autofree(pond)
	_player.water = pond
	await _step()
	assert_between(_player.global_position.z, -0.41, -0.3, "to the shore")
	pond.deep = 0.1
	_player.global_position = Vector3.ZERO
	await wait_physics_frames(2)
	await _step()
	assert_almost_eq(_apart(), TalkStep.DISTANCE, 0.03, "through a puddle")
	pond.shore = 5.0
	pond.deep = 1.7
	_player.global_position = Vector3.ZERO
	await wait_physics_frames(10)
	assert_true(_player.swimming)
	_player.step_up_to(_npc)
	assert_null(_player._talk_step)


func test_the_controls_end_it_at_once() -> void:
	_player.step_up_to(_npc)
	await wait_physics_frames(15)
	assert_gt(_player.velocity.length(), 0.5)
	assert_gt(_player.get_talk_place().distance_to(_player.global_position), 0.2)
	_player.set_controls_enabled(true)
	assert_eq(_player.get_talk_place(), _player.global_position)
	var at := _player.global_position
	await wait_physics_frames(30)
	assert_lt(_player.global_position.distance_to(at), 0.12, "they stop")
	assert_almost_eq(_player.velocity.length(), 0.0, 0.01)


func test_an_npc_that_walks_on_or_goes_away() -> void:
	_player.step_up_to(_npc)
	for step in 60:
		_npc.global_position.x += 0.005
		await get_tree().physics_frame
	await wait_physics_frames(60)
	assert_almost_eq(_apart(), TalkStep.DISTANCE, 0.05, "to where the NPC is by then")
	_player.global_position = Vector3(0.0, 0.0, 0.5)
	_player.step_up_to(_npc)
	await wait_physics_frames(5)
	_npc.free()
	await wait_physics_frames(5)
	assert_null(_player._talk_step)


func test_who_jumps_lands_first() -> void:
	_player.velocity.y = 3.0
	await wait_physics_frames(3)
	assert_false(_player.is_on_floor())
	await _step()
	assert_almost_eq(_apart(), TalkStep.DISTANCE, 0.03)
