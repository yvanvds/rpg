extends GutTest
## The player's model is the base body (scenes/characters/base_body.tscn;
## docs/DESIGN.md, "Player character"): the MPFB human from
## tools/blender/build_base_body.py with the Quaternius Universal Animation
## Library retargeted onto it. It has every animation the game names, loops
## the looping ones, stands about 1.8 m tall, and its walk and run keep the
## feet on the ground at the speeds CharacterAnimations gives.

const PLAYER_SCENE := preload("res://scenes/player/player.tscn")
const BASE_BODY_GLB := "res://assets/characters/base_body/base_body.glb"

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


## Blender leaves the optional byteOffset out of sparse accessors; VTK's glTF
## loader (the f3d thumbnailer in file managers) then drops them and crashes.
## build_base_body.py writes it in (fill_sparse_byte_offsets(); #48).
func test_the_glb_gives_every_sparse_accessor_a_byte_offset() -> void:
	var data := FileAccess.get_file_as_bytes(BASE_BODY_GLB)
	assert_eq(data.slice(0, 4).get_string_from_ascii(), "glTF", "a binary glTF")
	assert_eq(data.slice(16, 20).get_string_from_ascii(), "JSON", "its first chunk is the JSON")
	var gltf: Dictionary = JSON.parse_string(data.slice(20, 20 + data.decode_u32(12)).get_string_from_utf8())
	var sparse := 0
	var missing: Array[String] = []
	for i in gltf.accessors.size():
		var accessor: Dictionary = gltf.accessors[i]
		if accessor.has("sparse"):
			sparse += 1
			for part in ["indices", "values"]:
				if not accessor.sparse[part].has("byteOffset"):
					missing.append("accessor %d %s" % [i, part])
	assert_gt(sparse, 0, "the blend shapes are sparse accessors")
	assert_eq(missing.size(), 0, "sparse parts without a byteOffset, e.g. %s" % [missing.slice(0, 3)])


func test_the_collider_and_camera_fit_the_height() -> void:
	var shape: CylinderShape3D = _player.get_node("CollisionShape3D").shape
	assert_between(shape.height, 1.7, 1.9)
	var pivot: Node3D = _player.get_node("%CameraPivot")
	assert_between(pivot.position.y, 1.3, 1.7, "the camera looks over the shoulder")
	assert_lt(_player.hide_model_within, 1.0)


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
		for bone in [&"LeftFoot", &"RightFoot"]:
			speeds.append(_planted_speed(animation_player, skeleton, animation, skeleton.find_bone(bone)))
		var measured: float = (speeds[0] + speeds[1]) / 2.0
		assert_almost_eq(measured, expected, expected * 0.12,
				"%s: planted feet move at %.2f m/s, the clip says %.2f" % [clip, measured, expected])
	animation_player.speed_scale = 1.0


func test_the_player_plays_walk_and_run_at_the_ground_speed() -> void:
	CharacterAnimations.play(_animation_player(), &"walk")
	assert_almost_eq(_player.animation_speed_scale(&"walk", _player.walk_speed),
			_player.walk_speed / CharacterAnimations.ground_speed(&"Walk"), 0.001)
	assert_almost_eq(_player.animation_speed_scale(&"run", _player.sprint_speed),
			_player.sprint_speed / CharacterAnimations.ground_speed(&"Jog_Fwd"), 0.001)
	assert_eq(_player.animation_speed_scale(&"idle", 0.0), 1.0)


## The median forward speed of a foot bone, in the model's space, over the
## frames where it is within 2 cm of its lowest point.
func _planted_speed(animation_player: AnimationPlayer, skeleton: Skeleton3D, animation: Animation,
		bone: int) -> float:
	var steps := 120
	var points: Array[Vector3] = []
	var to_model := _model().global_transform.affine_inverse() * skeleton.global_transform
	for i in steps + 1:
		animation_player.seek(animation.length * i / steps, true)
		points.append(to_model * skeleton.get_bone_global_pose(bone).origin)
	var lowest := INF
	for point in points:
		lowest = minf(lowest, point.y)
	var speeds: Array[float] = []
	var step_time := animation.length / steps
	for i in steps:
		if points[i].y < lowest + 0.02 and points[i + 1].y < lowest + 0.02:
			speeds.append((points[i].z - points[i + 1].z) / step_time)
	speeds.sort()
	return speeds[speeds.size() / 2] if not speeds.is_empty() else 0.0
