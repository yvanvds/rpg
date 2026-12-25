extends GutTest
## End-to-end: the NPCs of the village (scenes/world/village.tscn) look at the player
## who walks past, and at their face in a talk (#281; docs/design/npcs.md, "Looking at
## people").
##
## The player walks past with the move_forward action, 2 m in front of an NPC: its
## head turns to them and back while its idle or its walk goes on. Behind its back, or
## behind a wall, it doesn't. The GameClock is paused, and the NPC held at its place.

const SCENE := preload("res://scenes/world/village.tscn")
const TIME_SCALE := 2.0
const ALONG := Vector3.RIGHT
## Someone out of the way stands here, from the square's centre.
const AWAY := Vector3(0.0, 0.0, -30.0)

var _village: Village
var _player: Player
var _clock: Node
var _saved := {}


func before_all() -> void:
	_clock = get_tree().root.get_node("GameClock")
	_saved = {"paused": _clock.paused, "hour": _clock.hour}
	_clock.paused = true
	_clock.set_time(11.0)
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	await UnwatchedWaits.navigation(self, _village, 30.0)
	Engine.time_scale = TIME_SCALE


func after_all() -> void:
	Engine.time_scale = 1.0
	_village.free()
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused


func before_each() -> void:
	var i := 0
	for npc: Npc in _village.npc_spawner.get_npcs():
		_stand(npc, AWAY + ALONG * 8.0 * i, Vector3.FORWARD)
		if npc.attention != null:
			npc.attention = NpcAttention.new(5)  # Who has not seen the player yet.
		i += 1
	# Whoever comes to stand where someone stood would otherwise be carried off on them.
	await wait_physics_frames(3)


func after_each() -> void:
	Input.action_release(&"move_forward")
	_village.conversation.close()


func _on_ground(at: Vector3) -> Vector3:
	var place := _village.get_place_position("square") + at
	place.y = (_village.get_node("Mossbrook/Terrain") as Terrain).get_height(place.x, place.z)
	return place


func _npc(id: String) -> Npc:
	return _village.npc_spawner.get_npc(id)


## Stands [param npc] at [param at] from the square's centre, to stay there.
func _stand(npc: Npc, at: Vector3, facing: Vector3) -> void:
	npc.global_position = _on_ground(at)
	npc.velocity = Vector3.ZERO
	npc.face(facing)
	npc.current_place = npc.wanted_place()
	npc.state = Npc.State.AT_PLACE
	npc._pause_left = INF


## Walks the player along the square's middle past x = 0, and returns the furthest
## [param npc]'s head turned to its right (where the player comes from) and to its
## left, in degrees, and the animations it played.
func _walk_past(npc: Npc) -> Dictionary:
	_player.global_position = _on_ground(ALONG * -4.0)
	_player.velocity = Vector3.ZERO
	_player.look_toward(ALONG)
	_player.camera_yaw = atan2(-ALONG.x, -ALONG.z)
	Input.action_press(&"move_forward")
	var seen := {"right": 0.0, "left": 0.0, "animations": {}, "nearest": INF}
	while _player.global_position.x < _on_ground(ALONG * 3.5).x:
		await wait_physics_frames(1)
		var turn := rad_to_deg(npc.gaze.get_turn().x)
		seen.right = maxf(seen.right, -turn)
		seen.left = maxf(seen.left, turn)
		seen.animations[npc.current_animation] = true
		seen.nearest = minf(seen.nearest, npc.distance_to_player())
	Input.action_release(&"move_forward")
	return seen


func test_an_npc_looks_at_the_player_who_walks_past_in_front() -> void:
	var marta := _npc("marta")
	_stand(marta, Vector3(0.0, 0.0, -2.0), Vector3.BACK)
	var seen := await _walk_past(marta)
	assert_almost_eq(seen.nearest, 2.0, 0.3, "the player passes at 2 m")
	assert_gt(maxf(seen.right, seen.left), 20.0, "her head turns to them")
	assert_eq(seen.animations.keys(), [&"idle"], "while her idle goes on")
	assert_gt(marta.get_facing().dot(Vector3.BACK), 0.99, "and her body stays")
	_player.global_position = _on_ground(Vector3(20.0, 0.0, 20.0))
	assert_true(await wait_until(func() -> bool: return marta.gaze.get_turn().length() < 0.02, 8.0), "and back again")


func test_an_npc_looks_at_the_player_while_it_walks() -> void:
	var marta := _npc("marta")
	_stand(marta, Vector3(4.0, 0.0, -1.5), -ALONG)
	marta._set_target(_on_ground(Vector3(-9.0, 0.0, -1.5)), marta.body_wander_speed())
	marta.state = Npc.State.WANDERING
	await wait_physics_frames(30)
	var seen := await _walk_past(marta)
	assert_gt(maxf(seen.right, seen.left), 15.0, "her head turns to them")
	assert_true(seen.animations.has(&"walk"), "while she walks on")
	assert_eq(marta.state, Npc.State.WANDERING)


func test_an_npc_does_not_see_the_player_behind_its_back() -> void:
	var marta := _npc("marta")
	_stand(marta, Vector3(0.0, 0.0, -2.0), Vector3.FORWARD)
	var seen := await _walk_past(marta)
	assert_lt(maxf(seen.right, seen.left), 0.5)


func test_an_npc_does_not_see_the_player_behind_a_wall() -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(16.0, 4.0, 0.2)
	wall.add_child(shape)
	_village.add_child(wall)
	wall.global_position = _on_ground(Vector3(0.0, 0.0, -1.0)) + Vector3.UP * 2.0
	var marta := _npc("marta")
	_stand(marta, Vector3(0.0, 0.0, -2.0), Vector3.BACK)
	var seen := await _walk_past(marta)
	wall.free()
	assert_lt(maxf(seen.right, seen.left), 0.5)


func test_in_a_talk_they_look_each_other_in_the_face() -> void:
	var fake := FakeAiProvider.new()
	add_child_autofree(fake)
	_village.conversation.provider = fake
	var brannoc := _npc("brannoc")  # A dwarf: the player looks down at him, he looks up.
	_stand(brannoc, Vector3(0.0, 0.0, -2.0), Vector3.BACK)
	_player.global_position = _on_ground(Vector3(1.0, 0.0, -0.8))
	_player.velocity = Vector3.ZERO
	assert_true(_village.conversation.open(brannoc, _player))
	await wait_seconds(3.0)
	assert_eq(brannoc.attention.subject, _player)
	assert_true(brannoc.gaze.is_looking())
	assert_lt(absf(rad_to_deg(brannoc.gaze.left_for_eyes.x)), 15.0, "he faces the player")
	assert_gt(rad_to_deg(brannoc.gaze.get_turn().y), 5.0, "and looks up")
	var player_gaze := Gaze.of(_player.get_model())
	assert_true(player_gaze.is_looking(), "the player looks at him")
	assert_lt(player_gaze.get_turn().y, brannoc.gaze.get_turn().y, "and not up")
	_village.conversation.close()
	assert_true(await wait_until(func() -> bool:
		return brannoc.gaze.get_turn().length() < 0.02 and player_gaze.get_turn().length() < 0.02, 8.0),
			"after the talk both let go")


func test_an_npc_s_face_can_be_moved_while_it_looks_at_the_player() -> void:
	# Brannoc as the game made him: baked, bearded, his idle playing (#285).
	var brannoc := _npc("brannoc")
	_stand(brannoc, Vector3(0.0, 0.0, -2.0), Vector3.BACK)
	_player.global_position = _on_ground(Vector3(1.0, 0.0, -0.8))
	_player.velocity = Vector3.ZERO
	assert_true(await wait_until(func() -> bool: return brannoc.gaze.is_looking(), 8.0))
	await wait_seconds(2.0)
	assert_gt(CharacterFace.of(brannoc).get_eyes().length(), 0.02, "his eyes look at them too (#286)")
	brannoc.set_process(false)  # What moves it by itself.
	var face := CharacterFace.of(brannoc)
	var skeleton := Gaze.skeleton_of(brannoc)
	var skin: MeshInstance3D = skeleton.get_node(ExpressionBake.FACE_MESH)
	var beard := CharacterHair.style_mesh(skeleton, "beard")
	var frown := ExpressionBake.SHAPE_PREFIX + "frown"
	face.set_shapes(CharacterFace.mood("angry"))
	face.turn_eyes(Vector2(-0.3, 0.0))
	await wait_physics_frames(10)
	for mesh: MeshInstance3D in [skin, beard]:
		assert_almost_eq(mesh.get_blend_shape_value(mesh.find_blend_shape_by_name(frown)),
				float(CharacterFace.MOODS.angry[&"frown"]), 0.001, "%s frowns" % mesh.name)
	var eye := skeleton.get_bone_global_pose(skeleton.find_bone(CharacterFace.EYE_BONES[0])).basis
	var head := skeleton.get_bone_global_pose(skeleton.find_bone("Head")).basis
	var rest := skeleton.get_bone_rest(skeleton.find_bone(CharacterFace.EYE_BONES[0])).basis
	assert_almost_eq(Gaze.angles_of(head.inverse() * eye * rest.inverse() * Vector3.BACK).x, -0.3, 0.01,
			"the clip and the gaze leave the eyes where they were turned")
	brannoc.set_process(true)


func test_npcs_together_look_at_each_other() -> void:
	_player.global_position = _on_ground(Vector3(0.0, 0.0, 14.0))
	var marta := _npc("marta")
	var elowen := _npc("elowen")
	_stand(marta, Vector3(-1.0, 0.0, -2.0), Vector3(0.6, 0.0, 1.0))
	_stand(elowen, Vector3(1.0, 0.0, -2.0), Vector3(-0.6, 0.0, 1.0))
	assert_true(await wait_until(func() -> bool:
		return (marta.attention.subject == elowen and rad_to_deg(marta.gaze.get_turn().x) > 25.0) \
				or (elowen.attention.subject == marta and rad_to_deg(elowen.gaze.get_turn().x) < -25.0), 15.0))


func test_the_kaykit_stand_in_is_left_as_it_is() -> void:
	assert_null(_npc("fizzwick").gaze)
	assert_null(_npc("fizzwick").attention)
