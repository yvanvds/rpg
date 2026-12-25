extends GutTest
## Gesture (#312): the talk clip's hands over another clip's legs, on the base body. The
## modifier is stepped by hand over a clip posed by hand, so that nothing depends on the
## machine's frame rate. (test_conversation.gd runs it in the village.)

const STEP := 1.0 / 60.0
const LEGS: Array[String] = ["Hips", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes",
		"RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes"]
const HOLDING_ARM: Array[String] = ["RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand", "RightIndexProximal"]

var _model: Node3D
var _skeleton: Skeleton3D
var _animations: AnimationPlayer
var _gesture: Gesture
var _time := 0.0


func before_each() -> void:
	_model = load(CharacterAnimations.BASE_BODY_SCENE).instantiate()
	add_child_autofree(_model)
	_skeleton = Gaze.skeleton_of(_model)
	_animations = CharacterAnimations.find_player(_model)
	_gesture = Gesture.of(_model)
	_gesture.active = false  # The skeleton doesn't step it: _step() does.
	_time = 0.0
	_play(&"idle")


func _play(animation: StringName) -> void:
	_animations.play(CharacterAnimations.clip_for(_animations, animation))
	_animations.pause()


## Poses the clip a step on, and the gesture over it.
func _step() -> void:
	_time += STEP
	_pose_clip()
	_gesture._process_modification_with_delta(STEP)


func _pose_clip() -> void:
	_animations.seek(fposmod(_time, _animations.current_animation_length), true)


func _run(seconds: float) -> void:
	for i in roundi(seconds / STEP):
		_step()


func _pose(bone: String) -> Transform3D:
	return _skeleton.get_bone_global_pose(_skeleton.find_bone(bone))


func test_the_hands_go_up_and_the_legs_keep_the_clip_s_pose() -> void:
	for animation: StringName in [&"idle", &"walk"]:
		_play(animation)
		_gesture.start()
		for i in 200:
			_time += STEP
			_pose_clip()
			var clip := {}
			for bone in LEGS:
				clip[bone] = _pose(bone)
			_gesture._process_modification_with_delta(STEP)
			for bone in LEGS:
				if not clip[bone].is_equal_approx(_pose(bone)):
					fail_test("%s: %s moves" % [animation, bone])
					return
		_pose_clip()
		var hands := [_pose("LeftHand").origin.y, _pose("RightHand").origin.y]
		_gesture._process_modification_with_delta(STEP)
		assert_gt(_pose("LeftHand").origin.y - hands[0], 0.08, "%s: the left hand is up" % animation)
		assert_gt(_pose("RightHand").origin.y - hands[1], 0.08, "%s: the right hand is up" % animation)


func test_the_body_keeps_its_posture() -> void:
	_gesture.start()
	_run(1.0)
	for i in roundi(_gesture.length() / STEP):
		_time += STEP
		_pose_clip()
		var chest := _pose("UpperChest").basis.get_rotation_quaternion()
		_gesture._process_modification_with_delta(STEP)
		var turn := rad_to_deg(chest.angle_to(_pose("UpperChest").basis.get_rotation_quaternion()))
		if turn > 6.0:
			fail_test("the chest turns %.1f degrees from the idle's" % turn)
			return
	pass_test("the chest stays within 6 degrees of the idle's")


func test_it_starts_goes_on_and_ends_without_a_jump() -> void:
	_run(0.2)
	var last := _pose("RightHand").origin
	var furthest := 0.0
	# On, off, on again while the hands still sink, and off; past the clip's end.
	for i in roundi(12.0 / STEP):
		match i:
			10, 240: _gesture.start()
			220, 600: _gesture.stop()
		_step()
		var now := _pose("RightHand").origin
		furthest = maxf(furthest, now.distance_to(last))
		last = now
	assert_lt(furthest / STEP, 1.5, "the hand's fastest, in m/s")
	assert_eq(_gesture.weight(), 0.0)
	_pose_clip()
	assert_almost_eq(_pose("RightHand").origin, last, Vector3.ONE * 0.0001, "it ends in the clip's pose")


func test_the_arm_that_holds_something_keeps_the_clip_s_pose() -> void:
	# The free hand's place in each moment of the clip, with nothing in the other.
	_gesture.start()
	_run(1.0)
	var empty: Array[Vector3] = []
	for i in roundi(_gesture.length() / STEP):
		_step()
		empty.append(_pose("LeftHand").origin)
	for weapon: String in ["staff", "hammer"]:
		assert_true(CharacterGear.wear(_model, GearPiece.find(weapon)))
		_gesture.stop()
		_run(1.0)
		_time = 0.0
		_gesture.start()
		_run(1.0)
		var lowest := INF
		var nearest := INF
		for i in empty.size():
			_time += STEP
			_pose_clip()
			var arm: Array[Quaternion] = []
			for bone in HOLDING_ARM:
				arm.append(_skeleton.get_bone_pose_rotation(_skeleton.find_bone(bone)))
			var low := _pose("LeftHand").origin.y
			_gesture._process_modification_with_delta(STEP)
			for bone in HOLDING_ARM.size():
				if not arm[bone].is_equal_approx(_skeleton.get_bone_pose_rotation(_skeleton.find_bone(HOLDING_ARM[bone]))):
					fail_test("%s: %s moves" % [weapon, HOLDING_ARM[bone]])
					return
			lowest = minf(lowest, _pose("LeftHand").origin.y - low)
			nearest = minf(nearest, _pose("LeftHand").origin.x - empty[i].x)
		assert_gt(lowest, 0.08, "%s: the free hand is up" % weapon)
		assert_gt(nearest, 0.05, "%s: and further out than with nothing in the other" % weapon)


func test_a_weapon_taken_up_or_put_away_as_it_gestures_makes_no_jump() -> void:
	CharacterGear.wear(_model, GearPiece.find("hammer"))
	_gesture.start()
	_run(1.0)
	var last := {"LeftHand": _pose("LeftHand").origin, "RightHand": _pose("RightHand").origin}
	var held: Vector3 = last.RightHand
	var furthest := 0.0
	for i in roundi(3.0 / STEP):
		if i == 10 or i == 100:
			CharacterGear.put_weapon_away(_model, i == 10)
		_step()
		for hand: String in last:
			furthest = maxf(furthest, last[hand].distance_to(_pose(hand).origin))
			last[hand] = _pose(hand).origin
		if i == 90:
			assert_gt(last.RightHand.y - held.y, 0.08, "the empty hand joins in")
	assert_lt(furthest / STEP, 1.5, "the hands' fastest, in m/s")


func test_every_model_has_one_at_most_before_the_other_modifiers() -> void:
	var gaze := Gaze.of(_model)
	assert_same(Gesture.of(_model), _gesture)
	assert_lt(_gesture.get_index(), gaze.get_index(), "the gaze turns the head the gesture leaves")
	var knight: Node3D = autofree(load(CharacterAnimations.CHARACTER_SCENES[0]).instantiate())
	assert_null(Gesture.of(knight), "a KayKit model has none")
