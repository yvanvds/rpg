extends GutTest
## Gaze (#281): the head's turn towards a point, over a clip, on the base body. The
## modifier is stepped by hand over a clip posed by hand, so that nothing depends on
## the machine's frame rate. (test_gaze_village.gd runs it in the village.)

const STEP := 1.0 / 60.0
## Long enough for the head to have come to rest, in seconds.
const SETTLE := 3.0
const CHEST := "UpperChest"

var _model: Node3D
var _skeleton: Skeleton3D
var _animations: AnimationPlayer
var _gaze: Gaze
var _time := 0.0


func before_each() -> void:
	_model = load(CharacterAnimations.BASE_BODY_SCENE).instantiate()
	add_child_autofree(_model)
	_skeleton = Gaze.skeleton_of(_model)
	_animations = CharacterAnimations.find_player(_model)
	_gaze = Gaze.of(_model)
	_gaze.active = false  # The skeleton doesn't step it: _step() does.
	_time = 0.0
	_play(&"idle")


func _play(animation: StringName) -> void:
	_animations.play(CharacterAnimations.clip_for(_animations, animation))
	_animations.pause()


## Poses the clip [param delta] seconds on, and the gaze over it.
func _step(delta := STEP) -> void:
	_time += delta
	_animations.seek(fposmod(_time, _animations.current_animation_length), true)
	_gaze._process_modification_with_delta(delta)


func _settle(delta := STEP) -> void:
	for i in roundi(SETTLE / delta):
		_step(delta)


## The way the face looks, in the character's own space.
func _face() -> Vector3:
	return _skeleton.get_bone_global_pose(_skeleton.find_bone("Head")).basis * Gaze._face_axis()


func _face_angles() -> Vector2:
	return Gaze.angles_of(_face())


func _chest_yaw() -> float:
	return Gaze.angles_of(_skeleton.get_bone_global_pose(_skeleton.find_bone(CHEST)).basis.z).x


## A point 2 m from the base body, at [param yaw] to its left and as high as
## [param height].
func _around(yaw: float, height := 1.65) -> Vector3:
	return Vector3(sin(yaw) * 2.0, height, cos(yaw) * 2.0)


func test_the_face_turns_to_the_point() -> void:
	for yaw_deg: float in [-60.0, -25.0, 0.0, 40.0]:
		var point := _around(deg_to_rad(yaw_deg), 1.5)
		_gaze.look_at_point(point)
		_settle()
		var eyes := Gaze.eyes_on(_skeleton)
		assert_true(_gaze.is_looking())
		assert_lt(rad_to_deg(_face().angle_to(point - eyes)), 4.0, "at %d degrees" % yaw_deg)


func test_the_neck_takes_its_share_and_the_arms_none() -> void:
	_step()
	var before := {}
	for bone in _skeleton.get_bone_count():
		before[bone] = _skeleton.get_bone_global_pose(bone)
	_gaze.look_at_point(_around(deg_to_rad(50.0)))
	_settle()
	_animations.seek(STEP, true)
	_gaze._process_modification_with_delta(0.0)
	var neck := _skeleton.find_bone("Neck")
	var head := _skeleton.find_bone("Head")
	var neck_turn: float = before[neck].basis.get_rotation_quaternion().angle_to(
			_skeleton.get_bone_global_pose(neck).basis.get_rotation_quaternion())
	var head_turn: float = before[head].basis.get_rotation_quaternion().angle_to(
			_skeleton.get_bone_global_pose(head).basis.get_rotation_quaternion())
	assert_almost_eq(neck_turn / head_turn, Gaze.NECK_SHARE, 0.08)
	for bone in _skeleton.get_bone_count():
		if bone != neck and bone != head and _skeleton.get_bone_parent(bone) != head:  # The eyes go with it.
			assert_true(before[bone].is_equal_approx(_skeleton.get_bone_global_pose(bone)),
					"%s stays" % _skeleton.get_bone_name(bone))


func test_no_turn_goes_past_the_neck_s_limits_at_any_angle() -> void:
	for animation: StringName in [&"idle", &"walk", &"talk"]:
		_play(animation)
		var worst_yaw := 0.0
		var highest := -INF
		var lowest := INF
		for height: float in [0.2, 1.6, 4.0]:
			for yaw_deg in range(-180, 180, 15):
				_gaze.look_at_point(_around(deg_to_rad(yaw_deg), height))
				for i in 40:
					_step()
					var face := _face_angles()
					worst_yaw = maxf(worst_yaw, absf(wrapf(face.x - _chest_yaw(), -PI, PI)))
					highest = maxf(highest, face.y)
					lowest = minf(lowest, face.y)
		assert_lt(rad_to_deg(worst_yaw), rad_to_deg(Gaze.MAX_YAW) + 0.1, "%s: to the side" % animation)
		assert_gt(rad_to_deg(worst_yaw), 55.0, "%s: it does go far" % animation)
		assert_lt(rad_to_deg(highest), rad_to_deg(Gaze.MAX_UP) + 0.1, "%s: up" % animation)
		assert_gt(rad_to_deg(lowest), -rad_to_deg(Gaze.MAX_DOWN) - 0.1, "%s: down" % animation)


func test_what_is_behind_is_let_go_of() -> void:
	_gaze.look_at_point(_around(deg_to_rad(60.0)))
	_settle()
	assert_gt(rad_to_deg(_gaze.get_turn().x), 50.0)
	_gaze.look_at_point(_around(deg_to_rad(97.0)))
	_settle()
	assert_gt(rad_to_deg(_gaze.get_turn().x), 50.0, "just out of reach, it is still followed")
	_gaze.look_at_point(_around(deg_to_rad(150.0)))
	_settle()
	assert_false(_gaze.is_looking())
	assert_almost_eq(_gaze.get_turn().length(), 0.0, 0.01, "the head is back")
	_gaze.look_at_point(_around(deg_to_rad(97.0)))
	_settle()
	assert_false(_gaze.is_looking(), "and doesn't flap at the edge")


## The point goes round the character both ways, jumps from side to side, goes
## behind it, and is taken away.
func test_the_head_never_jumps_between_two_frames() -> void:
	_play(&"walk")
	_step()
	var worst := 0.0
	var before := _face()
	for i in 1200:
		var seconds := i * STEP
		if i < 500:
			_gaze.look_at_point(_around(seconds * 2.5))
		elif i < 700:
			_gaze.look_at_point(_around(-seconds * 4.0, 1.0))
		elif i < 1000:
			_gaze.look_at_point(_around(deg_to_rad(80.0) * (1.0 if (i / 25) % 2 == 0 else -1.0), 0.5 + (i % 7) * 0.3))
		elif i == 1000:
			_gaze.let_go()
		_step()
		worst = maxf(worst, before.angle_to(_face()))
		before = _face()
	assert_lt(rad_to_deg(worst), 5.0, "degrees in one frame of 1/60 s")
	assert_gt(rad_to_deg(worst), 1.0, "it does turn")


func test_the_turn_is_the_same_at_any_frame_rate() -> void:
	_gaze.look_at_point(_around(deg_to_rad(45.0)))
	for i in 9:
		_step(1.0 / 30.0)
	var slow := _gaze.get_turn()
	before_each()
	_gaze.look_at_point(_around(deg_to_rad(45.0)))
	for i in 36:
		_step(1.0 / 120.0)
	assert_almost_eq(rad_to_deg(slow.x), rad_to_deg(_gaze.get_turn().x), 0.8)
	assert_between(rad_to_deg(slow.x), 5.0, 42.0, "it is on its way there")


func test_a_head_that_looks_at_nothing_is_the_clip_s() -> void:
	_gaze.look_at_point(_around(1.0))
	_settle()
	_gaze.let_go()
	_settle()
	_step()
	var posed := _skeleton.get_bone_pose_rotation(_skeleton.find_bone("Head"))
	_animations.seek(fposmod(_time, _animations.current_animation_length), true)
	assert_true(posed.is_equal_approx(_skeleton.get_bone_pose_rotation(_skeleton.find_bone("Head"))))
	assert_eq(_gaze.left_for_eyes, Vector2.ZERO)


func test_what_the_head_leaves_to_the_eyes() -> void:
	_gaze.look_at_point(_around(deg_to_rad(30.0)))
	_settle()
	assert_almost_eq(rad_to_deg(_gaze.left_for_eyes.x), 0.0, 4.0, "the head gets there")
	_gaze.look_at_point(_around(deg_to_rad(90.0)))
	_settle()
	assert_almost_eq(rad_to_deg(_gaze.left_for_eyes.x), 90.0 - rad_to_deg(Gaze.MAX_YAW), 6.0, "the rest, past its limit")


func test_the_eyes_look_right_at_the_point() -> void:
	var face := CharacterFace.of(_model)
	for yaw_deg: float in [-50.0, 0.0, 30.0]:
		var point := _around(deg_to_rad(yaw_deg), 1.5)
		_gaze.look_at_point(point)
		_settle()
		face.turn_eyes(_gaze.for_eyes())
		var middle := Vector3.ZERO
		var way := Vector3.ZERO
		for name in CharacterFace.EYE_BONES:
			var bone := _skeleton.find_bone(name)
			var pose := _skeleton.get_bone_global_pose(bone)
			middle += pose.origin * 0.5
			way += pose.basis * _skeleton.get_bone_rest(bone).basis.inverse() * Vector3.BACK
		assert_lt(middle.distance_to(Gaze.eyes_on(_skeleton)), 0.015, "that is where the eyes are")
		assert_lt(rad_to_deg(way.angle_to(point - middle)), 2.0, "at %d degrees" % yaw_deg)


func test_the_eyes_are_there_before_the_head() -> void:
	_step()
	_gaze.look_at_point(_around(deg_to_rad(40.0)))
	_step()
	var first := _gaze.for_eyes().x
	_settle()
	assert_gt(rad_to_deg(first), 35.0, "all of the way is the eyes'")
	assert_lt(rad_to_deg(absf(_gaze.for_eyes().x)), 3.0, "and the head has taken it over")


func test_eyes_that_look_at_nothing_look_ahead() -> void:
	# The idle has the head bent forward.
	_step()
	var head := _skeleton.get_bone_global_pose(_skeleton.find_bone("Head")).basis
	var way := head * Gaze._facing(_gaze.for_eyes()) * Vector3.BACK
	assert_almost_eq(Gaze.angles_of(way).y, Gaze.AHEAD_PITCH, 0.01)


func test_the_head_leans_to_a_side_and_back() -> void:
	for looks: bool in [false, true]:
		if looks:
			_gaze.look_at_point(_around(0.3))
		_settle()
		var ear := func() -> float:
			return rad_to_deg(asin(_skeleton.get_bone_global_pose(_skeleton.find_bone("Head")).basis.x.y))
		_step()
		var before: float = ear.call()
		var face := _face()
		_gaze.tilt = 0.14
		_settle()
		assert_almost_eq(ear.call() - before, -rad_to_deg(0.14), 1.5, "to its left")
		assert_lt(rad_to_deg(_face().angle_to(face)), 4.0, "it still looks there")
		_gaze.tilt = 0.0
		_settle()
		assert_almost_eq(ear.call(), before, 1.5)


func test_a_kaykit_model_has_no_gaze_but_eyes_to_look_at() -> void:
	var kaykit: Node3D = load(NpcBody.kaykit_path({"model": "Rogue"})).instantiate()
	add_child_autofree(kaykit)
	assert_null(Gaze.of(kaykit))
	assert_between(Gaze.eyes_of(kaykit).y, 1.0, 2.2)


func test_how_large_a_head_is() -> void:
	assert_almost_eq(Gaze.head_radius_of(_model), 0.115, 0.005, "the plain base body's")
	for race in CharacterRaces.get_default().ids():
		var model: Node3D = load(CharacterAnimations.BASE_BODY_SCENE).instantiate()
		add_child_autofree(model)
		CharacterAppearance.preset(race).bake(model)
		assert_between(Gaze.head_radius_of(model), 0.09, 0.14, race)


func test_a_model_has_one_gaze() -> void:
	assert_eq(Gaze.of(_model), _gaze)
