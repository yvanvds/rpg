extends GutTest
## ToeGround (#159): on a body with legs shorter than the base body's, or
## bigger feet (#155), the clips' toe-off puts the toes into the ground;
## the skeleton's ToeGround turns them up at the ball. On bigger feet, the
## clips' raised heel puts the ball of the foot into the ground (#164); it
## turns the foot up at the ankle first. Smaller feet don't reach the
## ground there (#168); it turns a planted one down at the ankle. It
## touches nothing else.
## (test_base_body.gd checks the soles over whole cycles, on every body.)


## Toes pointing ahead and down, the joint 2 cm up: the tip 5 cm out.
func _pointing_down(height := 0.02) -> Transform3D:
	var down := deg_to_rad(45.0)
	var ahead := Vector3(0.0, -sin(down), cos(down))
	return Transform3D(Basis(Vector3.RIGHT, ahead, Vector3.RIGHT.cross(ahead)), Vector3(0.0, height, 0.0))


func test_toes_in_the_ground_turn_up_just_to_the_floor() -> void:
	var pose := _pointing_down()
	var tip := Vector3(0.0, 0.05, 0.0)
	assert_lt((pose * tip).y, ToeGround.FLOOR, "the tip starts in the ground")
	var angle := ToeGround.lift(pose, PackedVector3Array([tip, Vector3(0.0, 0.02, 0.0)]))
	assert_ne(angle, 0.0)
	var turned := Transform3D(pose.basis * Basis(Quaternion(Vector3.RIGHT, angle)), pose.origin)
	assert_almost_eq((turned * tip).y, ToeGround.FLOOR, 0.0001, "the tip just reaches the floor")
	assert_gt((turned * tip).z, (pose * tip).z, "the toes turn up, still pointing ahead")


func test_toes_above_the_floor_stay() -> void:
	var points := PackedVector3Array([Vector3(0.0, 0.05, 0.0)])
	assert_eq(ToeGround.lift(_pointing_down(0.06), points), 0.0)
	assert_eq(ToeGround.lift(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.0)), points), 0.0,
			"toes pointing straight up")


func test_the_lift_has_a_limit() -> void:
	var angle := ToeGround.lift(_pointing_down(-0.2), PackedVector3Array([Vector3(0.0, 0.05, 0.0)]))
	assert_almost_eq(absf(angle), ToeGround.MAX_LIFT, 0.0001, "a joint far below the ground")


## A foot pitched 30° down from the ankle, as a heel lifts, the ankle
## [param height] up: its bone's axis (y) runs ahead and down to the ball,
## and its z axis down and back.
func _foot(height: float) -> Transform3D:
	var down := deg_to_rad(30.0)
	var ahead := Vector3(0.0, -sin(down), cos(down))
	return Transform3D(Basis(Vector3.RIGHT, ahead, Vector3.RIGHT.cross(ahead)), Vector3(0.0, height, 0.0))


## The ball's underside 15 cm along the foot, 7.5 cm below the ankle; the
## heel's 3.7 cm below it, behind it.
const BALL := Vector3(0.0, 0.15, 0.0)
const HEEL := Vector3(0.0, -0.03, 0.06)


func _height(pose: Transform3D, angle: float, point: Vector3) -> float:
	return (ToeGround.turned(pose, angle) * point).y


func test_a_foot_with_its_ball_in_the_ground_turns_up_at_the_ankle() -> void:
	var pose := _foot(0.06)
	assert_lt((pose * BALL).y, ToeGround.FLOOR, "the ball starts in the ground")
	var angle := ToeGround.foot_lift(pose, PackedVector3Array([BALL]), PackedVector3Array([HEEL]))
	assert_ne(angle, 0.0)
	assert_almost_eq(_height(pose, angle, BALL), ToeGround.FLOOR, 0.0001, "the ball just reaches the floor")
	assert_gt(_height(pose, angle, HEEL), ToeGround.FLOOR, "the heel stays out of the ground")
	assert_lt(_height(pose, angle, HEEL), (pose * HEEL).y, "the heel comes down")
	assert_eq(ToeGround.turned(pose, angle).origin, pose.origin, "the ankle stays")


func test_a_foot_with_its_ball_out_of_the_ground_stays() -> void:
	assert_eq(ToeGround.foot_lift(_foot(0.09), PackedVector3Array([BALL]), PackedVector3Array([HEEL])), 0.0)


## Turning the forefoot up brings the heel down: the turn stops where the
## heel would go below the floor, and a heel already below it goes no lower.
func test_the_heel_stops_the_foot_s_turn() -> void:
	# The ankle low enough that the whole turn would put the heel in.
	var pose := _foot(0.035)
	var full := ToeGround.lift(pose, PackedVector3Array([BALL]))
	assert_lt(_height(pose, full, HEEL), ToeGround.FLOOR, "the ball's turn alone puts the heel in")
	assert_gt((pose * HEEL).y, ToeGround.FLOOR, "the heel starts out of the ground")
	var angle := ToeGround.foot_lift(pose, PackedVector3Array([BALL]), PackedVector3Array([HEEL]))
	assert_ne(angle, 0.0)
	assert_lt(absf(angle), absf(full), "a smaller turn")
	assert_almost_eq(_height(pose, angle, HEEL), ToeGround.FLOOR, 0.0001, "the heel just reaches the floor")
	var deep := _foot(0.0)
	assert_lt((deep * HEEL).y, ToeGround.FLOOR, "a heel in the ground")
	assert_almost_eq(ToeGround.foot_lift(deep, PackedVector3Array([BALL]), PackedVector3Array([HEEL])), 0.0, 0.0001,
			"no turn puts it deeper")


## The base body's ball, 2 cm further along the foot than [constant BALL]:
## pitched 30° down, it reaches 1 cm lower from the ankle.
const BASE_BALL := Vector3(0.0, 0.17, 0.0)


func _drop(pose: Transform3D, reference := BASE_BALL, offset := 0.0) -> float:
	return ToeGround.foot_drop(pose, PackedVector3Array([BALL]), PackedVector3Array([BALL]),
			PackedVector3Array([reference]), offset)


## A small foot (#168), planted: where the base body's ball would touch the
## ground, the foot turns down at the ankle until its own ball is as low.
func test_a_short_planted_foot_turns_down_to_the_base_body_s_reach() -> void:
	# The base body's ball would be at 0, this one's is 1 cm up.
	var pose := _foot(0.085)
	assert_almost_eq((pose * BASE_BALL).y, 0.0, 0.0001)
	assert_almost_eq((pose * BALL).y, 0.01, 0.0001)
	var angle := _drop(pose)
	assert_ne(angle, 0.0)
	assert_almost_eq(_height(pose, angle, BALL), 0.0, 0.0001, "the ball comes down to the base body's")
	assert_gt(_height(pose, angle, HEEL), (pose * HEEL).y, "the heel goes up")
	assert_eq(ToeGround.turned(pose, angle).origin, pose.origin, "the ankle stays")
	assert_lt(absf(angle), ToeGround.MAX_DROP)


## Off the ground it keeps the clip's pitch, and between planted and
## swinging it makes up a share of the difference.
func test_a_swinging_foot_keeps_its_pitch() -> void:
	# The base body's ball would be 5 cm up.
	assert_eq(_drop(_foot(0.135)), 0.0, "in the air")
	# Halfway between PLANTED and SWINGING: half of the 1 cm.
	var halfway := (ToeGround.PLANTED + ToeGround.SWINGING) / 2.0
	var pose := _foot(0.085 + halfway)
	assert_almost_eq(_height(pose, _drop(pose), BALL), halfway + 0.005, 0.0001, "half the difference")


func test_a_short_foot_goes_no_lower_than_the_floor() -> void:
	# The base body's ball would be 1.5 cm in the ground, this one's 0.5 cm.
	var pose := _foot(0.07)
	var angle := _drop(pose)
	assert_ne(angle, 0.0)
	assert_almost_eq(_height(pose, angle, BALL), ToeGround.FLOOR, 0.0001, "the ball just reaches the floor")
	assert_eq(_drop(_foot(0.06)), 0.0, "a ball already below the floor")


## Only a foot short of the base body's reach turns: not one as long or
## longer (foot_lift keeps a longer one out of the ground), nor one whose
## ankle stands as much lower above its sole as its reach is short.
func test_a_foot_that_reaches_as_far_stays() -> void:
	var pose := _foot(0.085)
	assert_eq(_drop(pose, BALL), 0.0, "the base body's own foot")
	assert_eq(_drop(pose, Vector3(0.0, 0.13, 0.0)), 0.0, "a longer foot")
	assert_eq(_drop(pose, BASE_BALL, -0.01), 0.0, "an ankle 1 cm lower at rest")
	assert_almost_eq(_height(pose, _drop(pose, BASE_BALL, -0.005), BALL), 0.005, 0.0001,
			"an ankle 0.5 cm lower at rest: half the difference")


func _model() -> Node3D:
	var model: Node3D = load(CharacterAnimations.BASE_BODY_SCENE).instantiate()
	add_child_autofree(model)
	return model


func _toe_ground(model: Node3D) -> ToeGround:
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var found := skeleton.find_children("*", "ToeGround", false, false)
	assert_eq(found.size(), 1, "one ToeGround on the skeleton")
	return found[0] if not found.is_empty() else null


func _appearance(values: Dictionary) -> CharacterAppearance:
	var looks := CharacterAppearance.new()
	for id: String in values:
		assert_eq(looks.set_value(id, values[id]), "", id)
	return looks


## It runs on every body (#155): short legs and big feet put their toes
## in the ground, and on the others it turns nothing.
func test_apply_puts_one_on_the_skeleton_active_on_every_body() -> void:
	var bodies := {
		"human": CharacterAppearance.preset("human"),
		"elf": CharacterAppearance.preset("elf"),
		"long legs": _appearance({"leg_length": 1.0}),
		"big feet": _appearance({"foot_size": 1.0}),
		"dwarf": CharacterAppearance.preset("dwarf"),
		"gnome": CharacterAppearance.preset("gnome"),
		"goblin": CharacterAppearance.preset("goblin"),
		"short legs": _appearance({"leg_length": -1.0}),
	}
	for body: String in bodies:
		var model := _model()
		var looks: CharacterAppearance = bodies[body]
		assert_true(looks.apply(model), body)
		assert_true(looks.apply(model), "%s, again" % body)
		var toes := _toe_ground(model)
		if toes == null:
			continue
		assert_true(toes.active, "%s: active" % body)
		for side in ToeGround.TOES.size():
			assert_gt(toes.points[side].size(), 3, "%s: the %s' underside" % [body, ToeGround.TOES[side]])
			assert_gt(toes.forefoot[side].size(), 3, "%s: the %s's front" % [body, ToeGround.FEET[side]])
			assert_eq(toes.forefoot_toes[side].size(), toes.forefoot[side].size(), body)
			assert_eq(toes.forefoot_share[side].size(), toes.forefoot[side].size(), body)
			assert_gt(toes.heel[side].size(), 3, "%s: the %s's heel" % [body, ToeGround.FEET[side]])
			assert_gt(toes.reach[side].size(), toes.forefoot[side].size(), "%s: the %s's reach" % [body, ToeGround.FEET[side]])
			assert_gt(toes.reference[side].size(), 3, "%s: the base body's %s" % [body, ToeGround.FEET[side]])


## On the base body's own walk and jog the feet and the toes stay out of
## the ground, and its feet reach as far as its own: its ToeGround turns
## nothing.
func test_the_base_body_needs_no_turn() -> void:
	var model := _model()
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	assert_true(CharacterAppearance.preset("human").apply(model))
	var toes := _toe_ground(model)
	var player := CharacterAnimations.find_player(model)
	for clip: StringName in [&"Walk", &"Jog_Fwd"]:
		var length := player.get_animation(clip).length
		player.play(clip)
		player.pause()
		for i in 24:
			player.seek(length * i / 24.0, true)
			for side in ToeGround.TOES.size():
				var foot := skeleton.get_bone_global_pose(skeleton.find_bone(ToeGround.FEET[side]))
				assert_eq(ToeGround.foot_lift(foot, toes.forefoot_points(skeleton, side), toes.heel[side]), 0.0,
						"%s at %d/24: the %s stays out of the ground" % [clip, i, ToeGround.FEET[side]])
				assert_eq(ToeGround.foot_drop(foot, toes.underside_points(skeleton, side), toes.reach[side],
						toes.reference[side], toes.reference_offset[side]), 0.0,
						"%s at %d/24: the %s reaches the base body's ground" % [clip, i, ToeGround.FEET[side]])
				var pose := skeleton.get_bone_global_pose(skeleton.find_bone(ToeGround.TOES[side]))
				assert_eq(ToeGround.lift(pose, toes.points[side]), 0.0,
						"%s at %d/24: the %s stay out of the ground" % [clip, i, ToeGround.TOES[side]])


## At the dwarf's toe-off (the walk at 2/24), as the skeleton is drawn:
## the toes turn up, and every other bone keeps the clip's pose, so the
## stride, the ground speed and the gear on the legs stay as they were.
func test_on_the_dwarf_only_the_toes_turn() -> void:
	var model := _model()
	assert_true(CharacterAppearance.preset("dwarf").bake(model))
	await _check_only_the_toes_turn(model)


## The same on a body shaped before it enters the tree, as a spawned NPC
## may be: the skeleton is not the modifier's yet when it is fitted.
func test_a_body_shaped_outside_the_tree_turns_its_toes() -> void:
	var model: Node3D = load(CharacterAnimations.BASE_BODY_SCENE).instantiate()
	assert_true(CharacterAppearance.preset("dwarf").bake(model))
	add_child_autofree(model)
	await _check_only_the_toes_turn(model)


## Big feet (#164), as the jog's heel rises at 8/48, as the skeleton is
## drawn: the clip puts the ball of the left foot over 2 cm into the
## ground; the foot turns up at the ankle until it is out, the ankle
## stays where the clip has it, and no bone but the feet and the toes
## turns, so the stride, the ground speed and the gear on the legs stay
## as they were.
func test_big_feet_turn_up_at_the_ankle() -> void:
	var model := _model()
	assert_true(_appearance({"foot_size": 1.0}).bake(model))
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var toe_ground := _toe_ground(model)
	var player := CharacterAnimations.find_player(model)
	player.play(&"Jog_Fwd")
	player.pause()
	player.seek(player.get_animation(&"Jog_Fwd").length * 8.0 / 48.0, true)
	var clip: Array[Transform3D] = []
	for bone in skeleton.get_bone_count():
		clip.append(skeleton.get_bone_pose(bone))
	var foot := skeleton.find_bone(ToeGround.FEET[0])
	var ball := skeleton.find_bone(ToeGround.TOES[0])
	var clip_ball := skeleton.get_bone_global_pose(ball).origin
	var lowest := INF
	for point in toe_ground.forefoot_points(skeleton, 0):
		lowest = minf(lowest, (skeleton.get_bone_global_pose(foot) * point).y)
	assert_lt(lowest, ToeGround.FLOOR - 0.02, "in the clip, the ball of the foot is in the ground")
	await skeleton.skeleton_updated
	var changed: Array[String] = []
	for bone in skeleton.get_bone_count():
		if not skeleton.get_bone_pose(bone).is_equal_approx(clip[bone]):
			changed.append(skeleton.get_bone_name(bone))
	assert_has(changed, "LeftFoot", "the left foot turns")
	for name in changed:
		assert_true(name in ["LeftFoot", "LeftToes", "RightFoot", "RightToes"], "%s keeps the clip's pose" % name)
	assert_true(skeleton.get_bone_pose(foot).origin.is_equal_approx(clip[foot].origin), "the ankle stays")
	assert_gt(skeleton.get_bone_global_pose(ball).origin.y, clip_ball.y + 0.02, "the ball comes up")
	var pose := skeleton.get_bone_global_pose(foot)
	for point in toe_ground.forefoot_points(skeleton, 0):
		assert_gt((pose * point).y, ToeGround.FLOOR - 0.0005, "the ball of the foot out of the ground")
	for point in toe_ground.heel[0]:
		assert_gt((pose * point).y, ToeGround.FLOOR, "the heel out of the ground")
	await get_tree().process_frame


## Small feet (#168), as the jog rolls over the ball at 8/48, as the
## skeleton is drawn: in the clip the left foot's underside is 1.4 cm
## above the ground, where the base body's ball is in it; the foot turns
## down at the ankle until it is on the ground, the ankle stays where the
## clip has it, and no bone but the feet and the toes turns.
func test_small_feet_turn_down_at_the_ankle() -> void:
	var model := _model()
	assert_true(_appearance({"foot_size": -1.0}).bake(model))
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var toe_ground := _toe_ground(model)
	var player := CharacterAnimations.find_player(model)
	player.play(&"Jog_Fwd")
	player.pause()
	player.seek(player.get_animation(&"Jog_Fwd").length * 8.0 / 48.0, true)
	var clip: Array[Transform3D] = []
	for bone in skeleton.get_bone_count():
		clip.append(skeleton.get_bone_pose(bone))
	var foot := skeleton.find_bone(ToeGround.FEET[0])
	var lowest := _lowest_underside(skeleton, toe_ground, 0)
	assert_gt(lowest, 0.01, "in the clip, the foot is off the ground")
	await skeleton.skeleton_updated
	var changed: Array[String] = []
	for bone in skeleton.get_bone_count():
		if not skeleton.get_bone_pose(bone).is_equal_approx(clip[bone]):
			changed.append(skeleton.get_bone_name(bone))
	assert_has(changed, "LeftFoot", "the left foot turns")
	for name in changed:
		assert_true(name in ["LeftFoot", "LeftToes", "RightFoot", "RightToes"], "%s keeps the clip's pose" % name)
	assert_true(skeleton.get_bone_pose(foot).origin.is_equal_approx(clip[foot].origin), "the ankle stays")
	var drawn := _lowest_underside(skeleton, toe_ground, 0)
	assert_between(drawn, ToeGround.FLOOR - 0.0005, 0.005, "the foot on the ground (%+.4f m)" % drawn)
	await get_tree().process_frame


## The lowest point of foot [param side]'s underside ahead of the ankle,
## the toes' included, as [param skeleton] is posed now.
func _lowest_underside(skeleton: Skeleton3D, toe_ground: ToeGround, side: int) -> float:
	var pose := skeleton.get_bone_global_pose(skeleton.find_bone(ToeGround.FEET[side]))
	var lowest := INF
	for point in toe_ground.underside_points(skeleton, side):
		lowest = minf(lowest, (pose * point).y)
	return lowest


func _check_only_the_toes_turn(model: Node3D) -> void:
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	var player := CharacterAnimations.find_player(model)
	player.play(&"Walk")
	player.pause()
	player.seek(player.get_animation(&"Walk").length * 2.0 / 24.0, true)
	var clip: Array[Transform3D] = []
	for bone in skeleton.get_bone_count():
		clip.append(skeleton.get_bone_pose(bone))
	await skeleton.skeleton_updated
	var toes := PackedInt32Array()
	for name in ToeGround.TOES:
		toes.append(skeleton.find_bone(name))
	var changed: Array[String] = []
	for bone in skeleton.get_bone_count():
		var drawn := skeleton.get_bone_pose(bone)
		if not drawn.is_equal_approx(clip[bone]):
			changed.append(skeleton.get_bone_name(bone))
		if bone in toes:
			assert_true(drawn.origin.is_equal_approx(clip[bone].origin), "the toes stay on the ball")
	assert_eq(changed, ["RightToes"] as Array[String], "the trailing foot's toes turn, and nothing else")
	var toe_ground := _toe_ground(model)
	for side in ToeGround.TOES.size():
		var pose := skeleton.get_bone_global_pose(toes[side])
		for point in toe_ground.points[side]:
			assert_gt((pose * point).y, ToeGround.FLOOR - 0.0005, "%s: out of the ground" % ToeGround.TOES[side])
	await get_tree().process_frame
