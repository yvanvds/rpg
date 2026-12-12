extends GutTest
## Every character model has the animations the game needs, under the clip
## names CharacterAnimations maps them to.


func _load_character(path: String) -> Node3D:
	var scene: PackedScene = load(path)
	assert_not_null(scene, "%s loads" % path)
	var model: Node3D = scene.instantiate()
	add_child_autofree(model)
	return model


func test_there_is_at_least_one_character() -> void:
	assert_gt(CharacterAnimations.CHARACTER_SCENES.size(), 0)


func test_every_character_has_the_required_animations() -> void:
	for path in CharacterAnimations.CHARACTER_SCENES:
		var player := CharacterAnimations.find_player(_load_character(path))
		assert_not_null(player, "%s has an AnimationPlayer" % path)
		if player == null:
			continue
		for game_name in CharacterAnimations.REQUIRED:
			var clip := CharacterAnimations.clip(game_name)
			assert_true(player.has_animation(clip), "%s has '%s' (clip %s)" % [path, game_name, clip])


func test_every_mapped_clip_exists_on_every_character() -> void:
	for path in CharacterAnimations.CHARACTER_SCENES:
		var player := CharacterAnimations.find_player(_load_character(path))
		for game_name: StringName in CharacterAnimations.CLIPS:
			var clip := CharacterAnimations.clip(game_name)
			assert_true(player.has_animation(clip), "%s has clip %s for '%s'" % [path, clip, game_name])


func test_looping_animations_are_imported_as_loops() -> void:
	for path in CharacterAnimations.CHARACTER_SCENES:
		var player := CharacterAnimations.find_player(_load_character(path))
		for game_name in CharacterAnimations.LOOPING:
			var animation := player.get_animation(CharacterAnimations.clip(game_name))
			assert_eq(animation.loop_mode, Animation.LOOP_LINEAR, "%s: '%s' loops" % [path, game_name])


func test_all_characters_share_one_skeleton() -> void:
	var reference := PackedStringArray()
	for path in CharacterAnimations.CHARACTER_SCENES:
		var skeletons := _load_character(path).find_children("*", "Skeleton3D", true, false)
		assert_eq(skeletons.size(), 1, "%s has one skeleton" % path)
		var skeleton: Skeleton3D = skeletons[0]
		var bones := PackedStringArray()
		for i in skeleton.get_bone_count():
			bones.append(skeleton.get_bone_name(i))
		if reference.is_empty():
			reference = bones
		else:
			assert_eq(bones, reference, "%s has the same bones as the first character" % path)


func test_play_starts_the_mapped_clip() -> void:
	var player := CharacterAnimations.find_player(_load_character(CharacterAnimations.CHARACTER_SCENES[0]))
	assert_true(CharacterAnimations.play(player, &"walk"))
	assert_eq(player.current_animation, String(CharacterAnimations.clip(&"walk")))


func test_unmapped_names_are_rejected() -> void:
	var player := CharacterAnimations.find_player(_load_character(CharacterAnimations.CHARACTER_SCENES[0]))
	assert_eq(CharacterAnimations.clip(&"backflip"), &"")
	assert_false(CharacterAnimations.play(player, &"backflip"))
