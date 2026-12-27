extends GutTest
## The player's model is the base body (scenes/characters/base_body.tscn;
## docs/design/player-character.md): the MPFB human from
## tools/blender/build_base_body.py with the Quaternius Universal Animation
## Library retargeted onto it. It has every animation the game names, loops
## the looping ones, plays the relaxed idle (#109) for "idle", stands about
## 1.8 m tall, and its walk and run keep the feet on the ground at the
## speeds CharacterAnimations gives. The base body's file is approved
## and not measured again (#269); after a change to it, tools/check_asset.gd
## does that by hand, and checks everything worn on it (--worn).

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
## The relaxed idle tools/build_base_body_idle.gd built (#109).
const IDLE_LIBRARY := "res://assets/characters/animations/base_body_idle.res"
const IDLE := &"base_body/Idle"
## How finely _foot_track samples a clip's cycle.
const FOOT_TRACK_STEPS := 120
## How close a shaped body's planted feet, next to the base body's, keep to
## ground_speed_on's scaling, per clip: the fit of STRIDE_THIGH_SHARES
## (#165) is within 6.3% for the walk and 2% for the jog.
const STRIDE_FIT_TOLERANCES := {&"Walk": 0.07, &"Jog_Fwd": 0.03}

var _player: Player


func before_each() -> void:
	_player = PLAYER_SCENE.instantiate()
	_player.capture_mouse = false
	add_child_autofree(_player)
	await wait_process_frames(1)


func _model() -> Node3D:
	return _player.get_node("%Visual").get_child(0)


func _animation_player() -> AnimationPlayer:
	return CharacterAnimations.find_player(_model())


func test_the_player_model_is_the_base_body() -> void:
	assert_eq(_model().scene_file_path, CharacterAnimations.BASE_BODY_SCENE)
	assert_false(_model().scene_file_path in CharacterAnimations.CHARACTER_SCENES, "not a KayKit model")


func test_the_player_model_has_every_required_and_mapped_clip() -> void:
	var animation_player := _animation_player()
	assert_not_null(animation_player, "the model has an AnimationPlayer")
	if animation_player == null:
		return
	assert_eq(CharacterAnimations.clips_for(animation_player), CharacterAnimations.BASE_BODY_CLIPS,
			"it animates with the base body's map")
	for game_name in CharacterAnimations.REQUIRED:
		assert_ne(CharacterAnimations.clip_for(animation_player, game_name), &"", "has '%s'" % game_name)
	for game_name: StringName in CharacterAnimations.BASE_BODY_CLIPS:
		var clip := CharacterAnimations.clip(game_name, CharacterAnimations.BASE_BODY_CLIPS)
		assert_true(animation_player.has_animation(clip), "has clip %s for '%s'" % [clip, game_name])


func test_looping_clips_loop() -> void:
	var animation_player := _animation_player()
	for game_name in CharacterAnimations.LOOPING:
		var animation := animation_player.get_animation(CharacterAnimations.clip_for(animation_player, game_name))
		assert_eq(animation.loop_mode, Animation.LOOP_LINEAR, "'%s' loops" % game_name)


func test_the_base_body_plays_the_relaxed_idle() -> void:
	var player := _animation_player()
	assert_eq(CharacterAnimations.clip_for(player, &"idle"), IDLE)
	assert_eq(player.get_animation_library(&"base_body").resource_path, IDLE_LIBRARY)
	assert_eq(player.get_animation(IDLE).loop_mode, Animation.LOOP_LINEAR, "it loops")
	assert_true(CharacterAnimations.play(player, &"idle"))
	assert_eq(player.current_animation, String(IDLE))


func test_play_starts_the_base_body_clip() -> void:
	var animation_player := _animation_player()
	assert_true(CharacterAnimations.play(animation_player, &"run"))
	assert_eq(animation_player.current_animation, "Jog_Fwd")
	assert_false(CharacterAnimations.play(animation_player, &"backflip"))


func test_kaykit_models_keep_the_kaykit_map() -> void:
	var model: Node3D = load(CharacterAnimations.CHARACTER_SCENES[0]).instantiate()
	add_child_autofree(model)
	var animation_player := CharacterAnimations.find_player(model)
	assert_eq(CharacterAnimations.clips_for(animation_player), CharacterAnimations.CLIPS)
	assert_eq(CharacterAnimations.clip_for(animation_player, &"walk"), &"Walking_A")


func test_the_player_model_stands_1_7_to_1_9_m_tall() -> void:
	var top := -INF
	var bottom := INF
	# The vertices, not the meshes' AABBs, which also hold every blend shape.
	for mesh: MeshInstance3D in _model().find_children("*", "MeshInstance3D", true, false):
		for point in mesh.mesh.get_faces():
			var y := (mesh.global_transform * point).y
			top = maxf(top, y)
			bottom = minf(bottom, y)
	assert_between(top - bottom, 1.7, 1.9, "height in metres")
	assert_almost_eq(bottom, _player.global_position.y, 0.02, "the soles are at the player's origin")


func test_the_collider_and_camera_fit_the_height() -> void:
	var shape: CylinderShape3D = _player.get_node("CollisionShape3D").shape
	assert_between(shape.height, 1.7, 1.9)
	var pivot: Node3D = _player.get_node("%CameraPivot")
	assert_between(pivot.position.y, 1.3, 1.7, "the camera looks over the shoulder")
	assert_lt(_player.hide_model_within, 1.0)


## #384: a gnome fits through a gnome's door, and the camera is just over its head.
func test_the_collider_and_camera_come_down_to_a_gnome() -> void:
	var was: float = _player.get_node("%CameraPivot").position.y
	var shape := func() -> CylinderShape3D: return _player.get_node("CollisionShape3D").shape
	for race: String in ["gnome", "goblin", "human"]:
		assert_true(_player.set_appearance(CharacterAppearance.preset(race)))
		var crown := CharacterAppearance.crown_of(_player.get_model())
		assert_almost_eq(shape.call().height, minf(1.8, crown + 0.05), 0.001, race)
		assert_almost_eq(_player.get_node("CollisionShape3D").position.y, shape.call().height / 2.0, 0.001, "it stands on the ground")
		var pivot: float = _player.get_node("%CameraPivot").position.y
		if race == "human":
			assert_eq(pivot, was)
		else:
			assert_lt(shape.call().height, 1.2 if race == "gnome" else 1.35)
			assert_between(pivot - crown, 0.1, 0.35, "%s: over the head" % race)


## The feet keep pace with the ground: while a foot is planted (at its lowest),
## it moves backwards, relative to the body, at the clip's ground speed.
func test_walk_and_run_feet_move_at_the_clips_ground_speed() -> void:
	var animation_player := _animation_player()
	var skeleton: Skeleton3D = _model().find_children("*", "Skeleton3D", true, false)[0]
	for clip: StringName in CharacterAnimations.GROUND_SPEEDS:
		var expected := CharacterAnimations.ground_speed(clip)
		var animation := animation_player.get_animation(clip)
		animation_player.play(clip)
		var speeds: Array[float] = []
		for bone: StringName in [&"LeftFoot", &"RightFoot"]:
			var track := _foot_track(animation_player, skeleton, animation, skeleton.find_bone(bone))
			speeds.append(_planted_speed(track, animation, _planted_steps(track)))
		var measured: float = (speeds[0] + speeds[1]) / 2.0
		assert_almost_eq(measured, expected, expected * 0.12,
				"%s: planted feet move at %.2f m/s, the clip says %.2f" % [clip, measured, expected])
	animation_player.speed_scale = 1.0


## A body with other legs has another stride (#47): its planted feet move at
## the clip's ground speed scaled to its thighs and shins, which is what
## ground_speed_on gives and the player plays walk and run by. Without the
## scaling, the short bodies' feet would slide by 20-50%.
##
## A foot is planted in the same frames on every body: the clips keep their
## joint rotations, so the foot turns the same way, and lies flat at the
## same time, on any legs. The frames are the ones where the base body's
## foot is at its lowest. Picked again on each body, by the foot's height,
## they moved (#165): the jog's planted ankle speeds up through the stance
## (on the base body from 4.9 to 6.4 m/s, on a tall one from 5.3 to 9.7),
## and the lowest 2 cm took in late stance on tall bodies and only early
## stance on short ones, so their jog measured 7-13% off the fit.
func test_shaped_legs_scale_the_ground_speed_to_their_stride() -> void:
	var animation_player := _animation_player()
	var skeleton: Skeleton3D = _model().find_children("*", "Skeleton3D", true, false)[0]
	var planted := {}
	var base_speeds := {}
	for clip: StringName in CharacterAnimations.GROUND_SPEEDS:
		var animation := animation_player.get_animation(clip)
		animation_player.play(clip)
		base_speeds[clip] = 0.0
		for bone: StringName in [&"LeftFoot", &"RightFoot"]:
			var track := _foot_track(animation_player, skeleton, animation, skeleton.find_bone(bone))
			planted[[clip, bone]] = _planted_steps(track)
			base_speeds[clip] += _planted_speed(track, animation, planted[[clip, bone]]) / 2.0
	var bodies := {
		"short legs": _appearance({"leg_length": -1.0, "height": -1.0}),
		"long legs": _appearance({"leg_length": 1.0, "height": 1.0}),
		"short thighs, long shins": _appearance({"leg_length": 0.5, "height": -0.5}),
		"tall, short-legged": _appearance({"leg_length": -1.0, "height": 1.0}),
		"the dwarf preset": CharacterAppearance.preset("dwarf"),
		"the gnome preset": CharacterAppearance.preset("gnome"),
		"the goblin preset": CharacterAppearance.preset("goblin"),
	}
	for body: String in bodies:
		var looks: CharacterAppearance = bodies[body]
		assert_true(looks.apply(_model()), body)
		var legs := CharacterAppearance.leg_scales(_model())
		var length := CharacterAppearance.leg_length_scale(_model())
		assert_true(length > minf(legs.x, legs.y) - 0.0001 and length < maxf(legs.x, legs.y) + 0.0001,
				"%s: the leg's length scale (%.3f) lies between its thigh's and shin's (%s)" % [body, length, legs])
		assert_almost_eq(_player.body_speed_scale(), sqrt(length), 0.0001,
				"%s: moves at the square root of its leg length (#51)" % body)
		if body == "long legs" or body == "tall, short-legged":
			assert_gt(_player.body_walk_speed(), _player.walk_speed, "%s: walks faster" % body)
		elif body != "short thighs, long shins":
			assert_lt(_player.body_walk_speed(), _player.walk_speed, "%s: walks slower" % body)
			assert_lt(_player.body_sprint_speed(), _player.sprint_speed, "%s: sprints slower" % body)
		match body:
			"long legs":
				assert_gt(minf(legs.x, legs.y), 1.3, "%s: longer thighs and shins (%s)" % [body, legs])
			"short thighs, long shins":
				assert_true(legs.x < 0.9 and legs.y > 1.0, "%s: %s" % [body, legs])
			"tall, short-legged":
				assert_true(legs.x > 1.2 and legs.y < legs.x - 0.15, "%s: long thighs, shorter shins (%s)" % [body, legs])
			_:
				assert_lt(maxf(legs.x, legs.y), 0.8, "%s: shorter thighs and shins (%s)" % [body, legs])
		for clip: StringName in CharacterAnimations.GROUND_SPEEDS:
			var expected := CharacterAnimations.ground_speed_on(animation_player, clip)
			var animation := animation_player.get_animation(clip)
			animation_player.play(clip)
			var speeds: Array[float] = []
			for bone: StringName in [&"LeftFoot", &"RightFoot"]:
				speeds.append(_planted_speed(_foot_track(animation_player, skeleton, animation,
						skeleton.find_bone(bone)), animation, planted[[clip, bone]]))
			# Next to the base body's, whose own speed the test above checks.
			var measured: float = (speeds[0] + speeds[1]) / 2.0 / base_speeds[clip]
			var scaled := expected / CharacterAnimations.ground_speed(clip)
			var tolerance: float = STRIDE_FIT_TOLERANCES[clip]
			assert_almost_eq(measured, scaled, scaled * tolerance,
					"%s, %s: planted feet move at %.3fx the base body's, ground_speed_on scales by %.3fx (%.2f m/s)"
					% [body, clip, measured, scaled, expected])
		CharacterAnimations.play(animation_player, &"walk")
		assert_almost_eq(_player.animation_speed_scale(&"walk", _player.body_walk_speed()),
				_player.body_walk_speed() / CharacterAnimations.ground_speed_on(animation_player, &"Walk"), 0.001,
				"%s: the player walks at the scaled ground speed" % body)
		assert_almost_eq(_player.animation_speed_scale(&"run", _player.body_sprint_speed()),
				_player.body_sprint_speed() / CharacterAnimations.ground_speed_on(animation_player, &"Jog_Fwd"), 0.001,
				"%s: the player runs at the scaled ground speed" % body)
	animation_player.speed_scale = 1.0


## A baked body keeps its joints, so it keeps its stride.
func test_a_baked_body_keeps_its_scaled_ground_speed() -> void:
	var looks := CharacterAppearance.preset("dwarf")
	looks.apply(_model())
	var live := CharacterAnimations.ground_speed_on(_animation_player(), &"Walk")
	assert_true(looks.bake(_model()))
	assert_almost_eq(CharacterAnimations.ground_speed_on(_animation_player(), &"Walk"), live, 0.0001)
	assert_lt(CharacterAppearance.leg_length_scale(_model()), 0.8, "a baked dwarf keeps its leg length")
	assert_lt(live, CharacterAnimations.ground_speed(&"Walk") * 0.8, "a dwarf's stride is shorter")


func test_an_unshaped_body_keeps_the_clips_ground_speed() -> void:
	assert_eq(CharacterAppearance.leg_scales(_model()), Vector2.ONE, "no appearance applied")
	assert_eq(CharacterAppearance.leg_length_scale(_model()), 1.0, "no appearance applied")
	assert_eq(_player.body_speed_scale(), 1.0, "the base body moves at the base speeds")
	assert_eq(_player.body_walk_speed(), _player.walk_speed)
	assert_eq(_player.body_sprint_speed(), _player.sprint_speed)
	for clip: StringName in CharacterAnimations.GROUND_SPEEDS:
		assert_eq(CharacterAnimations.ground_speed_on(_animation_player(), clip), CharacterAnimations.ground_speed(clip))
	assert_true(CharacterAppearance.new().apply(_model()))
	assert_almost_eq(CharacterAppearance.leg_scales(_model()), Vector2.ONE, Vector2.ONE * 0.0001,
			"the default appearance")
	assert_almost_eq(CharacterAppearance.leg_length_scale(_model()), 1.0, 0.0001, "the default appearance")
	for clip: StringName in CharacterAnimations.GROUND_SPEEDS:
		assert_almost_eq(CharacterAnimations.ground_speed_on(_animation_player(), clip),
				CharacterAnimations.ground_speed(clip), 0.0001, "%s on the default appearance" % clip)


## Every body stands on the ground in the clips (#156): the soles touch it,
## within about a centimetre, as the unshaped body's do. The clips' hips
## track is in the Root bone's space, and the dwarf's shapes (and short
## legs) move Root up by 2-3 cm, which the motion scale must leave out.
## They go no deeper than that at any point of the walk or the jog either:
## at the walk's toe-off, the short legs' toes went 1.7-2.5 cm into the
## ground until the skeleton's ToeGround turned them up (#159), and as
## the heel rose, big feet's ball went 2.4 cm in in the walk and 3.6 cm in
## the jog until it turned the foot up at the ankle too (#164); small
## feet's hovered 1.4 cm above the ground in the jog until it turned a
## planted foot down at the ankle (#168). So the
## body is measured as it is drawn, with the skeleton's modifiers in the
## pose. The lowest point over the cycle is checked: in the jog, the foot
## is down only briefly.
func test_every_body_stands_and_walks_on_the_ground() -> void:
	var bodies := {
		"human": CharacterAppearance.preset("human"),
		"elf": CharacterAppearance.preset("elf"),
		"dwarf": CharacterAppearance.preset("dwarf"),
		"gnome": CharacterAppearance.preset("gnome"),
		"goblin": CharacterAppearance.preset("goblin"),
		"short legs": _appearance({"leg_length": -1.0}),
		"big feet": _appearance({"foot_size": 1.0}),
		"small feet": _appearance({"foot_size": -1.0}),
		"short legs, small feet": _appearance({"leg_length": -1.0, "height": -1.0, "foot_size": -1.0}),
	}
	# Clip -> how many points of its cycle are checked.
	var clips := {&"Idle": 1, &"base_body/Idle": 1, &"Walk": 24, &"Jog_Fwd": 24}
	for body: String in bodies:
		var model: Node3D = load(CharacterAnimations.BASE_BODY_SCENE).instantiate()
		add_child_autofree(model)
		assert_true((bodies[body] as CharacterAppearance).bake(model), body)
		var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
		var animation_player := CharacterAnimations.find_player(model)
		for clip: StringName in clips:
			var length := animation_player.get_animation(clip).length
			var lows: Array[float] = []
			animation_player.play(clip)
			animation_player.pause()
			for i in clips[clip]:
				animation_player.seek(length * i / clips[clip], true)
				lows.append(await _lowest_drawn(model, skeleton))
			var low: float = lows.min()
			assert_between(low, -0.015, 0.01, "%s, %s: the soles on the ground (%+.3f m)" % [body, clip, low])


## The height of [param model]'s lowest Body vertex, in the model's space,
## as the skeleton is next drawn: inside its update, with its modifiers
## (ToeGround) in the pose. A skeleton without an active modifier may skip
## the update, and its pose is the clip's. Seek the paused clip before
## calling it: it returns a frame later, outside the update, where the
## next seek holds (a seek inside the update is undone by it).
func _lowest_drawn(model: Node3D, skeleton: Skeleton3D) -> float:
	var toes := skeleton.get_node_or_null(ToeGround.NODE) as ToeGround
	if toes == null or not toes.active:
		return _lowest_vertex(model, skeleton)
	await skeleton.skeleton_updated
	var low := _lowest_vertex(model, skeleton)
	await get_tree().process_frame
	return low


## The height of [param model]'s lowest Body vertex, in the model's space, in
## the skeleton's current pose.
func _lowest_vertex(model: Node3D, skeleton: Skeleton3D) -> float:
	var posed := GearClipping.posed(model.find_child("Body", true, false), skeleton)
	var to_model := model.global_transform.affine_inverse() * skeleton.global_transform
	var lowest := INF
	for point: Vector3 in posed.positions:
		lowest = minf(lowest, (to_model * point).y)
	return lowest


func _appearance(values: Dictionary) -> CharacterAppearance:
	var looks := CharacterAppearance.new()
	for id: String in values:
		assert_eq(looks.set_value(id, values[id]), "", id)
	return looks


func test_the_player_plays_walk_and_run_at_the_ground_speed() -> void:
	CharacterAnimations.play(_animation_player(), &"walk")
	assert_almost_eq(_player.animation_speed_scale(&"walk", _player.walk_speed),
			_player.walk_speed / CharacterAnimations.ground_speed(&"Walk"), 0.001)
	assert_almost_eq(_player.animation_speed_scale(&"run", _player.sprint_speed),
			_player.sprint_speed / CharacterAnimations.ground_speed(&"Jog_Fwd"), 0.001)
	assert_eq(_player.animation_speed_scale(&"idle", 0.0), 1.0)


## Where a foot bone is, in the model's space, at 121 evenly spaced points of
## [param animation]'s cycle (the first and the last are the same pose).
func _foot_track(animation_player: AnimationPlayer, skeleton: Skeleton3D, animation: Animation,
		bone: int) -> Array[Vector3]:
	var points: Array[Vector3] = []
	var to_model := _model().global_transform.affine_inverse() * skeleton.global_transform
	for i in FOOT_TRACK_STEPS + 1:
		animation_player.seek(animation.length * i / FOOT_TRACK_STEPS, true)
		points.append(to_model * skeleton.get_bone_global_pose(bone).origin)
	return points


## The steps of a [method _foot_track] where the foot stays within
## [param margin] (2 cm) of its lowest point.
func _planted_steps(points: Array[Vector3], margin := 0.02) -> Array[int]:
	var lowest := INF
	for point in points:
		lowest = minf(lowest, point.y)
	var steps: Array[int] = []
	for i in points.size() - 1:
		if points[i].y < lowest + margin and points[i + 1].y < lowest + margin:
			steps.append(i)
	return steps


## The median forward speed of a foot bone over the [param steps] of its
## [method _foot_track].
func _planted_speed(points: Array[Vector3], animation: Animation, steps: Array[int]) -> float:
	var speeds: Array[float] = []
	var step_time := animation.length / (points.size() - 1)
	for i in steps:
		speeds.append((points[i].z - points[i + 1].z) / step_time)
	speeds.sort()
	return speeds[speeds.size() / 2] if not speeds.is_empty() else 0.0
