extends GutTest
## The feet are on the ground on slopes and steps too (FootGround, #392; docs/design/player-character.md, "Feet on the
## ground"): the real player with the real controls, and NPCs on both rigs, on a floor that this test makes. The feet are
## looked at as they are drawn, after all that is laid over the clip.

## An NPC without a body, on a KayKit model.
const STAND_IN := "stand_in"
const PLAYER := preload("res://scenes/player/player.tscn")
const NPC := preload("res://scenes/npc/npc.tscn")
## Metres that a foot that stands may be off the ground.
const ON := 0.025
## The game runs so many times as fast, in steps as long as they always are.
const FASTER := 3

var _ticks := Engine.physics_ticks_per_second
## By the bone of the ball of a foot: where it was drawn last, and how far it was then over the ground.
var _drawn := {}
var _floor: StaticBody3D


func before_all() -> void:
	Engine.physics_ticks_per_second = _ticks * FASTER
	Engine.time_scale = FASTER


func after_all() -> void:
	Engine.physics_ticks_per_second = _ticks
	Engine.time_scale = 1.0


func after_each() -> void:
	for action: StringName in [&"move_forward", &"sprint", &"jump"]:
		Input.action_release(action)


## A plane through the middle of the world that goes up by [param degrees] to the east, in the place of the one before.
func _slope(degrees: float) -> Plane:
	if is_instance_valid(_floor):
		_floor.free()
	var body := StaticBody3D.new()
	_floor = body
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	shape.shape = box
	shape.position.y = -0.5
	body.add_child(shape)
	body.rotation.z = deg_to_rad(degrees)
	add_child_autofree(body)
	return Plane(body.basis.y, 0.0)


func _a_player(facing: Vector3) -> Player:
	var player: Player = PLAYER.instantiate()
	player.capture_mouse = false
	player.position.y = 0.3
	add_child_autofree(player)
	player.look_toward(facing)
	return player


func _an_npc(id: String) -> Npc:
	var npc: Npc = NPC.instantiate()
	var sheet: Dictionary = get_node(^"/root/WorldData").npcs["marta" if id == STAND_IN else id].duplicate(true)
	if id == STAND_IN:
		sheet.erase("body")
	npc.setup(id, sheet, null, null, null)
	npc.position.y = 0.3
	add_child_autofree(npc)
	return npc


func _fit_of(who: Node) -> FootGround:
	return who.find_children(FootGround.NODE, "FootGround", true, false)[0]


## How far the balls of the feet of [param who] are off [param ground], as they are drawn, from how high they are at rest.
func _watch(who: Node, ground: Plane) -> void:
	_drawn.clear()
	var fit := _fit_of(who)
	fit.modification_processed.connect(func() -> void:
		var skeleton := fit.get_skeleton()
		for bone: StringName in [&"LeftToes", &"RightToes", &"toes.l", &"toes.r"]:
			var ball := skeleton.find_bone(bone)
			if ball >= 0:
				var at := skeleton.get_global_transform_interpolated() * skeleton.get_bone_global_pose(ball).origin
				_drawn[bone] = ground.distance_to(at) - skeleton.get_bone_global_rest(ball).origin.y)


func test_who_stands_on_a_slope_has_both_feet_on_it() -> void:
	for degrees: float in [0.0, 15.0, 23.0, 35.0]:
		for facing: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD]:
			var ground := _slope(degrees)
			var player := _a_player(facing)
			player.face(facing)
			_watch(player, ground)
			await wait_physics_frames(60)
			assert_true(player.is_on_floor())
			assert_eq(_drawn.size(), 2)
			for bone: StringName in _drawn:
				assert_almost_eq(_drawn[bone], 0.0, ON, "%s, %.0f degrees, facing %s" % [bone, degrees, facing])
			player.free()


func test_npcs_on_both_rigs_too() -> void:
	for id: String in ["marta", "brannoc", "fizzwick", STAND_IN]:
		var ground := _slope(20.0)
		var npc := _an_npc(id)
		_watch(npc, ground)
		await wait_physics_frames(60)
		assert_true(npc.is_on_floor())
		assert_eq(_drawn.size(), 2)
		for bone: StringName in _drawn:
			assert_almost_eq(_drawn[bone], 0.0, ON, "%s: %s" % [id, bone])
		npc.free()


func test_the_feet_come_down_on_the_slope_as_one_walks() -> void:
	for facing: Vector3 in [Vector3.RIGHT, Vector3.LEFT]:
		for runs: bool in [false, true]:
			var ground := _slope(20.0)
			var player := _a_player(facing)
			await wait_physics_frames(20)
			Input.action_press(&"move_forward")
			if runs:
				Input.action_press(&"sprint")
			await wait_physics_frames(40)
			_watch(player, ground)
			var lowest := {}
			for frame in 90:
				await wait_physics_frames(1)
				for bone: StringName in _drawn:
					lowest[bone] = minf(lowest.get(bone, INF), _drawn[bone])
			assert_true(player.is_on_floor())
			for bone: StringName in lowest:
				assert_almost_eq(lowest[bone], 0.0, 0.035, "%s facing %s, %s" % [bone, facing, "a run" if runs else "a walk"])
			Input.action_release(&"move_forward")
			Input.action_release(&"sprint")
			player.free()


func test_on_a_flat_floor_the_pose_is_the_clips() -> void:
	_slope(0.0)
	var player := _a_player(Vector3.RIGHT)
	await wait_physics_frames(20)
	Input.action_press(&"move_forward")
	await wait_physics_frames(40)
	var fit := _fit_of(player)
	var skeleton := fit.get_skeleton()
	var bones: Array = [&"Hips", &"LeftLowerLeg", &"RightLowerLeg", &"LeftFoot", &"RightFoot"].map(skeleton.find_bone)
	var heights := func() -> Array: return bones.map(func(bone: int) -> float: return skeleton.get_bone_global_pose(bone).origin.y)
	# The gaze, which comes just before it, leaves the legs alone.
	var seen := {"before": [], "furthest": 0.0, "times": 0}
	(skeleton.get_node(NodePath(Gaze.NODE)) as Gaze).modification_processed.connect(func() -> void: seen.before = heights.call())
	fit.modification_processed.connect(func() -> void:
		var after: Array = heights.call()
		for i in seen.before.size():
			seen.furthest = maxf(seen.furthest, absf(after[i] - seen.before[i]))
			seen.times += 1)
	await wait_physics_frames(90)
	assert_gt(seen.times, 0)
	assert_lt(seen.furthest, 0.015, "only what keeps a knee from being straight")
	assert_almost_eq(fit.get_lowered(), 0.0, 0.02)


func test_a_foot_stands_on_a_step() -> void:
	_slope(0.0)
	var step := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4, 0.2, 4)
	shape.shape = box
	step.add_child(shape)
	# Its edge is between the feet of who looks along it.
	step.position = Vector3(0, 0.1, 2.0)
	add_child_autofree(step)
	var player := _a_player(Vector3.RIGHT)
	player.face(Vector3.RIGHT)
	_watch(player, Plane(Vector3.UP, 0.0))
	await wait_physics_frames(60)
	var heights: Array = _drawn.values()
	heights.sort()
	assert_almost_eq(heights[0], 0.0, ON, "one on the floor")
	assert_almost_eq(heights[1], 0.2, ON, "and one on the step")


func test_it_ends_in_the_air_and_begins_again() -> void:
	_slope(20.0)
	var player := _a_player(Vector3.RIGHT)
	await wait_physics_frames(60)
	var fit := _fit_of(player)
	assert_gt(fit.get_lowered(), 0.08, "it hovers over the slope by that much")
	player.position.y += 3.0
	await wait_physics_frames(20)
	assert_false(player.is_on_floor())
	assert_eq(fit.get_lowered(), 0.0)
	await wait_until(player.is_on_floor, 3.0)
	await wait_physics_frames(30)
	assert_gt(fit.get_lowered(), 0.08)


func test_a_new_look_stands_on_the_ground_too() -> void:
	var ground := _slope(20.0)
	var player := _a_player(Vector3.RIGHT)
	assert_true(player.set_appearance(CharacterAppearance.from_dict(NpcBody.appearance(get_node(^"/root/WorldData").npcs.brannoc).to_dict())))
	_watch(player, ground)
	await wait_physics_frames(60)
	assert_eq(_drawn.size(), 2)
	for bone: StringName in _drawn:
		assert_almost_eq(_drawn[bone], 0.0, ON, bone)


func test_a_model_without_legs_is_left_alone() -> void:
	var model: Node3D = autofree(Node3D.new())
	assert_null(FootGround.put_on(model, null))
	model.add_child(Skeleton3D.new())
	assert_null(FootGround.put_on(model, null))
	assert_eq(model.get_child(0).get_child_count(), 0)
