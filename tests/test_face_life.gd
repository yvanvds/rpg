extends GutTest
## FaceLife (#286; docs/design/player-character.md, "Faces that live"): blinks by the
## seed, moods that go over into each other, a mouth that moves only in speech, eyes that
## don't stare. Stepped by hand, so that nothing depends on the machine's frame rate.
## (test_face_life_village.gd has a talk in the village.)

const STEP := 1.0 / 60.0
const SEED := 11
## The most a shape may change in one step, unless it is a blink or speech.
const JUMP := 0.06

var _face: CharacterFace


func before_each() -> void:
	var model: Node3D = load(CharacterAnimations.BASE_BODY_SCENE).instantiate()
	add_child_autofree(model)
	_face = CharacterFace.of(model)


func _life(random_seed := SEED) -> FaceLife:
	return FaceLife.new(_face, random_seed)


func _run(life: FaceLife, seconds: float, speaking := false, looking := true) -> void:
	for i in roundi(seconds / STEP):
		life.step(STEP, Vector2.ZERO, looking, speaking)


## When [param life] blinks in the next [param seconds], in steps.
func _blinks(life: FaceLife, seconds: float, mood := "", speaking := false) -> Array[int]:
	var begins: Array[int] = []
	var closed := false
	life.feel(mood)
	for i in roundi(seconds / STEP):
		life.step(STEP, Vector2.ZERO, true, speaking)
		var closing := _face.get_shape(&"blink_l") > 0.5
		assert_eq(_face.get_shape(&"blink_l"), _face.get_shape(&"blink_r"))
		if closing and not closed:
			begins.append(i)
		closed = closing
	return begins


func _mouth() -> float:
	var most := 0.0
	for shape in CharacterFace.MOUTH_SHAPES:
		most = maxf(most, _face.get_shape(shape))
	return most


func test_the_blinks_are_the_seed_s_and_irregular() -> void:
	var one := _blinks(_life(1), 60.0)
	assert_eq(_blinks(_life(1), 60.0), one, "the same seed blinks at the same times")
	assert_ne(_blinks(_life(2), 60.0), one, "another at others")
	assert_between(one.size(), 9, 30, "in a minute")
	var gaps := range(1, one.size()).map(func(i: int) -> int: return one[i] - one[i - 1])
	assert_gt(gaps.max(), 2 * gaps.min(), "%s" % [gaps])


func test_every_mood_of_the_protocol_shows_strongly_and_then_lightly() -> void:
	for mood in NpcBrain.MOODS:
		var life := _life()
		var mix := CharacterFace.mood(mood)
		life.feel(mood)
		_run(life, 1.5)
		for shape: StringName in mix:
			assert_almost_eq(_face.get_shape(shape), float(mix[shape]) * FaceLife.PEAK, 0.03, "%s: %s" % [mood, shape])
		_run(life, 12.0)
		for shape: StringName in mix:
			assert_almost_eq(_face.get_shape(shape), float(mix[shape]) * FaceLife.HELD, 0.03, "%s held: %s" % [mood, shape])
		life.relax()
		_run(life, 6.0)
		for shape: StringName in mix:
			assert_almost_eq(_face.get_shape(shape), 0.0, 0.01, "%s fades: %s" % [mood, shape])


func test_a_neutral_or_unknown_mood_is_the_face_at_rest() -> void:
	for mood: String in ["neutral", "hangry", ""]:
		var life := _life()
		life.set_rest("happy", 0.25)
		life.feel("angry")
		_run(life, 1.0)
		life.feel(mood)
		_run(life, 3.0)
		assert_almost_eq(_face.get_shape(&"smile"), 0.25 * float(CharacterFace.MOODS.happy[&"smile"]), 0.01, mood)
		assert_almost_eq(_face.get_shape(&"brow_anger"), 0.0, 0.01, mood)


func test_one_mood_goes_over_into_another_without_a_jump() -> void:
	var life := _life()
	var before := {}
	var worst := 0.0
	for mood: String in ["angry", "happy", "afraid", "angry", "nonsense"]:
		life.feel(mood)
		for i in 25:  # Not even done with the last one.
			life.step(STEP, Vector2.ZERO, true, false)
			for shape in CharacterFace.SHAPES:
				if not shape in CharacterFace.BLINKS:
					worst = maxf(worst, absf(_face.get_shape(shape) - before.get(shape, 0.0)))
					before[shape] = _face.get_shape(shape)
	assert_between(worst, 0.005, JUMP)


func test_the_mouth_moves_only_while_it_speaks() -> void:
	var life := _life()
	_run(life, 3.0)
	assert_eq(_mouth(), 0.0)
	var opened: Array[float] = []
	for i in 180:
		life.step(STEP, Vector2.ZERO, true, true)
		opened.append(_face.get_shape(&"mouth_open"))
	var turns := 0
	for i in range(2, opened.size()):
		turns += int((opened[i] - opened[i - 1]) * (opened[i - 1] - opened[i - 2]) < 0.0)
	assert_gt(opened.max(), 0.2)
	assert_between(turns, 6, 40, "it opens and closes")
	_run(life, 0.4)
	assert_lt(_mouth(), 0.02, "it closes with the last word")
	_run(life, 2.0)
	assert_eq(_mouth(), 0.0)


func test_pressed_lips_part_to_speak() -> void:
	var life := _life()
	life.feel("annoyed")
	_run(life, 1.0)
	assert_gt(_face.get_shape(&"lips_press"), 0.9)
	_run(life, 0.5, true)
	assert_lt(_face.get_shape(&"lips_press"), 0.4)
	_run(life, 1.0)
	assert_gt(_face.get_shape(&"lips_press"), 0.7)


func test_the_eyes_go_there_at_once_and_no_further_than_they_may() -> void:
	var life := _life()
	_run(life, 0.5, false, false)
	for i in 8:
		life.step(STEP, Vector2(1.2, 0.1), true, false)
	assert_almost_eq(_face.get_eyes().x, FaceLife.EYES_SIDE, 0.02)


func test_the_eyes_do_not_stare_nor_twitch() -> void:
	for looking: bool in [true, false]:
		var life := _life()
		var away := 0
		var jumps := 0
		var before := Vector2.ZERO
		var moving := false
		for i in roundi(60.0 / STEP):
			life.step(STEP, Vector2.ZERO, looking, false)
			var eyes := _face.get_eyes()
			away += int(eyes.length() > deg_to_rad(7.0))
			var moves := eyes.distance_to(before) > deg_to_rad(0.1)
			jumps += int(moves and not moving)
			moving = moves
			before = eyes
		assert_between(jumps, 15, 90, "in a minute, looking: %s" % looking)
		if looking:
			assert_between(away * STEP, 3.0, 20.0, "it looks away for some seconds of the minute")


func test_a_face_nobody_sees_is_at_rest_and_lives_again() -> void:
	var life := _life()
	life.feel("happy")
	_run(life, 1.0, true)
	life.sleep()
	assert_false(life.is_awake())
	for shape in CharacterFace.SHAPES:
		assert_eq(_face.get_shape(shape), 0.0, shape)
	assert_eq(_face.get_eyes(), Vector2.ZERO)
	_run(life, 1.0)
	assert_true(life.is_awake())
	assert_gt(_face.get_shape(&"smile"), 0.3)


func test_a_face_is_seen_from_near_the_camera() -> void:
	var camera := Camera3D.new()
	add_child_autofree(camera)
	camera.make_current()
	var who := Node3D.new()
	add_child_autofree(who)
	for case: Array in [[2.0, false, true], [11.9, false, true], [12.5, false, false], [12.5, true, true],
			[14.0, true, false]]:
		who.position.z = -case[0]
		assert_eq(FaceLife.is_seen(who, case[1]), case[2], "%s" % [case])
