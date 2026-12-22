extends GutTest
## End-to-end: the player is the painterly base body in the village
## (scenes/world/village.tscn; docs/design/player-character.md and
## docs/design/art-direction.md).
##
## - The player's model is the base body, about 1.8 m tall, standing on the
##   ground, with its painterly materials. The NPCs with a "body" are on the
##   base body too (#41; test_npc_bodies_village.gd); the rest keep their
##   KayKit models.
## - Walking and sprinting play walk and run at the playback speed that keeps
##   the feet on the ground, and a dwarf-shaped player plays them faster, to
##   match its shorter stride (#47).
##
## Run with a display (xvfb-run at 1920×1080, not --headless) to also save the
## look-test screenshots to user://screenshots/base_body_*.png: standing by
## day, mid-walk, running, at night, a face close-up and next to Marta.

const SCENE := preload("res://scenes/world/village.tscn")
const TEST_ROOT := "user://test_saves/base_body_village"
const TIMEOUT := 30.0
const MOVE_ACTIONS: Array[StringName] = [&"move_forward", &"sprint"]

var _village: Village
var _player: Player
var _spawner: NpcSpawner
var _clock: Node
var _saves: Node
var _saved := {}
var _camera: Camera3D


func before_all() -> void:
	_clock = get_tree().root.get_node("GameClock")
	_saves = get_tree().root.get_node("SaveSystem")
	_saved = {"paused": _clock.paused, "hour": _clock.hour, "day": _clock.day, "root": _saves.root_dir}
	_saves.root_dir = TEST_ROOT
	_clock.paused = true
	_clock.day = 1
	_clock.set_time(11.0)
	_village = SCENE.instantiate()
	_player = _village.get_node("%Player")
	_player.capture_mouse = false
	add_child(_village)
	_spawner = _village.get_node("Npcs")
	await UnwatchedWaits.navigation(self, _village, TIMEOUT)


func after_all() -> void:
	for action in MOVE_ACTIONS:
		Input.action_release(action)
	_village.free()
	_saves.delete_slot()
	_saves.new_game()
	_saves.root_dir = _saved.root
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused


func after_each() -> void:
	for action in MOVE_ACTIONS:
		Input.action_release(action)
	if _camera != null:
		_camera.queue_free()
		_camera = null
	_player.get_node("%Camera3D").current = true
	_clock.set_time(11.0)
	await wait_physics_frames(2)


func _model() -> Node3D:
	return _player.get_node("%Visual").get_child(0)


func _marta() -> Npc:
	return _spawner.get_npc("marta")


## The horizontal direction towards the sun (the moon at night).
func _sun_facing() -> Vector3:
	var sun: DirectionalLight3D = _village.find_child("Sun", true, false)
	var facing := sun.global_basis.z
	facing.y = 0.0
	return facing.normalized() if facing.length() > 0.1 else Vector3.BACK


## Puts the player in the open, a few metres from the square's well, facing
## the sun so that a camera in front sees the lit side. With
## [param with_marta], Marta stands [param distance] metres to their side.
func _stand_in_square(with_marta := false, distance := 1.2) -> void:
	var facing := _sun_facing()
	var spot := _village.get_place_position("square") + facing * 4.0
	_player.global_position = spot + Vector3.UP * 0.3
	_player.velocity = Vector3.ZERO
	_player.look_toward(facing)
	if with_marta:
		var marta := _marta()
		marta.global_position = spot - facing.cross(Vector3.UP).normalized() * distance + Vector3.UP * 0.3
		marta.velocity = Vector3.ZERO
		marta.face(facing)
	await wait_physics_frames(20)


## A camera of the test's own, [param distance] metres in front of the player
## (where the model faces) and [param angle] degrees round it,
## looking at a point [param look_height] metres up the player.
func _frame(distance: float, look_height: float, angle := -25.0, camera_height := -1.0) -> void:
	if _camera == null:
		_camera = Camera3D.new()
		_camera.fov = 40.0
		_village.add_child(_camera)
	var facing := _player.get_facing().rotated(Vector3.UP, deg_to_rad(angle))
	var target := _player.global_position + Vector3.UP * look_height
	var height := look_height if camera_height < 0.0 else camera_height
	_camera.global_position = _player.global_position + facing * distance + Vector3.UP * height
	_camera.look_at(target)
	_camera.current = true


func test_the_player_is_the_base_body_and_npcs_without_a_body_stay_kaykit() -> void:
	assert_eq(_model().scene_file_path, CharacterAnimations.BASE_BODY_SCENE)
	var meshes := _model().find_children("*", "MeshInstance3D", true, false)
	var names := meshes.map(func(m: MeshInstance3D) -> String: return m.name)
	for part in ["Body", "Underwear", "Eyes", "Eyebrows", "Eyelashes"]:
		assert_has(names, part, "the base body has its %s" % part)
	for mesh: MeshInstance3D in meshes:
		var material := mesh.mesh.surface_get_material(0)
		assert_true(material is ShaderMaterial, "%s has a painterly material" % mesh.name)
	for npc in _spawner.get_npcs():
		var npc_model: Node = npc.get_node("Visual/Model")
		if NpcBody.has_body(npc.sheet):
			assert_eq(npc_model.scene_file_path, CharacterAnimations.BASE_BODY_SCENE, "%s is on the base body" % npc.name)
		else:
			assert_true(npc_model.scene_file_path in CharacterAnimations.CHARACTER_SCENES,
					"%s is still a KayKit character" % npc.name)


func test_the_player_stands_about_1_8_m_tall_on_the_ground() -> void:
	await _stand_in_square()
	assert_true(_player.is_on_floor())
	var body: MeshInstance3D = _model().find_child("Body", true, false)
	# The vertices', not the mesh's AABB, which also holds every blend shape.
	var box := body.global_transform * AABB(body.mesh.get_faces()[0], Vector3.ZERO)
	for point in body.mesh.get_faces():
		box = box.expand(body.global_transform * point)
	assert_between(box.size.y, 1.7, 1.9, "1.7–1.9 m from the feet to the top of the head")
	assert_almost_eq(box.position.y, _player.global_position.y, 0.05, "the feet are on the ground")
	assert_eq(CharacterAnimations.find_player(_model()).current_animation, "base_body/Idle",
			"standing, it plays the relaxed idle (#109)")
	await _frame(3.2, 1.0)
	await _shot("day")


func test_walking_plays_walk_with_the_feet_keeping_pace() -> void:
	await _stand_in_square()
	var animation_player := CharacterAnimations.find_player(_model())
	Input.action_press(&"move_forward")
	await wait_physics_frames(45)
	assert_eq(_player.current_animation, &"walk")
	assert_eq(animation_player.current_animation, "Walk")
	var speed := Vector2(_player.velocity.x, _player.velocity.z).length()
	assert_almost_eq(speed, _player.walk_speed, 0.05, "at walking speed")
	assert_almost_eq(animation_player.speed_scale, speed / CharacterAnimations.ground_speed(&"Walk"), 0.01,
			"plays at the speed that keeps the feet on the ground")
	await _frame(3.5, 1.0, -35.0)
	await _shot("walk")


func test_sprinting_plays_run_with_the_feet_keeping_pace() -> void:
	await _stand_in_square()
	var animation_player := CharacterAnimations.find_player(_model())
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await wait_physics_frames(40)
	assert_eq(_player.current_animation, &"run")
	assert_eq(animation_player.current_animation, "Jog_Fwd")
	var speed := Vector2(_player.velocity.x, _player.velocity.z).length()
	assert_almost_eq(animation_player.speed_scale, speed / CharacterAnimations.ground_speed(&"Jog_Fwd"), 0.01)
	await _frame(4.5, 1.0, -40.0)
	await _shot("run")


## A shorter body takes shorter strides, so it plays walk and run faster for
## its speed (#47); and it moves slower than the base body, by the square
## root of its leg length (#51). The model goes back to the default look
## after.
func test_a_dwarf_shaped_player_plays_walk_and_run_to_its_stride() -> void:
	var looks := CharacterAppearance.preset("dwarf")
	assert_true(looks.apply(_model()))
	await _stand_in_square()
	var animation_player := CharacterAnimations.find_player(_model())
	Input.action_press(&"move_forward")
	await wait_physics_frames(45)
	assert_eq(animation_player.current_animation, "Walk")
	var speed := Vector2(_player.velocity.x, _player.velocity.z).length()
	var speed_scale := sqrt(CharacterAppearance.leg_length_scale(_model()))
	assert_almost_eq(_player.body_speed_scale(), speed_scale, 0.0001)
	assert_lt(speed_scale, 0.9, "a dwarf's legs are shorter")
	assert_almost_eq(speed, _player.walk_speed * speed_scale, 0.05, "walks slower than the base body")
	var walk_scale := speed / CharacterAnimations.ground_speed_on(animation_player, &"Walk")
	assert_almost_eq(animation_player.speed_scale, walk_scale, 0.01, "walks at the dwarf's stride")
	assert_gt(walk_scale, speed / CharacterAnimations.ground_speed(&"Walk") * 1.3,
			"faster than the base body's legs walk")
	await _frame(2.8, 0.7, -35.0)
	await _shot("dwarf_walk")
	Input.action_press(&"sprint")
	await wait_physics_frames(40)
	assert_eq(animation_player.current_animation, "Jog_Fwd")
	speed = Vector2(_player.velocity.x, _player.velocity.z).length()
	assert_almost_eq(animation_player.speed_scale,
			speed / CharacterAnimations.ground_speed_on(animation_player, &"Jog_Fwd"), 0.01,
			"runs at the dwarf's stride")
	assert_almost_eq(speed, _player.sprint_speed * speed_scale, 0.1, "sprints slower than the base body")
	assert_true(CharacterAppearance.new().apply(_model()))


func test_at_night() -> void:
	_clock.set_time(23.0)
	await _stand_in_square()
	await _frame(3.2, 1.0)
	await _shot("night")
	pass_test("rendered at night")


func test_face_close_up() -> void:
	await _stand_in_square()
	await _frame(0.75, 1.6, -15.0, 1.52)
	await _shot("face")
	pass_test("rendered the face")


func test_next_to_marta_for_scale() -> void:
	await _stand_in_square(true, 1.0)
	var marta := _marta()
	var middle := (marta.global_position + _player.global_position) / 2.0
	if _camera == null:
		_camera = Camera3D.new()
		_camera.fov = 40.0
		_village.add_child(_camera)
	var facing := _player.get_facing()
	_camera.global_position = middle + facing * 4.5 + Vector3.UP * 1.1
	_camera.look_at(middle + Vector3.UP * 1.0)
	_camera.current = true
	await _shot("marta")
	pass_test("rendered next to Marta")


func _shot(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var gut_layers := get_tree().root.find_children("GutLayer", "CanvasLayer", true, false)
	for layer: CanvasLayer in gut_layers:
		layer.visible = false
	var hud: CanvasLayer = _player.hud
	hud.visible = false
	await wait_process_frames(3)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/base_body_%s.png" % file
	get_viewport().get_texture().get_image().save_png(path)
	hud.visible = true
	for layer: CanvasLayer in gut_layers:
		layer.visible = true
	gut.p("screenshot: %s" % ProjectSettings.globalize_path(path))
