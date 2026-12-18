extends GutTest
## ToeGround (#159): on a body with legs shorter than the base body's, or
## bigger feet (#155), the clips' toe-off puts the toes into the ground;
## the skeleton's ToeGround turns them up at the ball, and touches nothing
## else.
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


## On the base body's own walk and jog the toes stay out of the ground: its
## ToeGround turns nothing.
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
