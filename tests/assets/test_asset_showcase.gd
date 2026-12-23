extends GutTest
## End-to-end test of the asset showcase scene: every model of the packs it
## shows is laid out under the shared environment, in view of the camera, and the
## characters cycle through idle, walk and run. It shows two outside packs here;
## opened by hand, it shows everything under res://assets/ (#269).

const SCENE := preload("res://scenes/debug/asset_showcase.tscn")
const MODEL_EXTENSIONS: Array[String] = ["glb", "gltf"]
const PACKS: Array[String] = ["kaykit_medieval_hexagon", "kenney_survival_kit"]

var _scene: Node3D


func before_each() -> void:
	_scene = SCENE.instantiate()
	_scene.cycle_sec = 0.2
	_scene.only_packs = PACKS
	add_child_autofree(_scene)
	await wait_physics_frames(2)


## The characters and the model files of [constant PACKS], found independently of
## the scene's own discovery code.
func _model_files_on_disk() -> PackedStringArray:
	var paths := PackedStringArray(CharacterAnimations.CHARACTER_SCENES)
	for pack in PACKS:
		for file in DirAccess.get_files_at("res://assets/" + pack):
			var path := "res://assets/%s/%s" % [pack, file]
			# A model file imported as an animation library is not a model.
			if file.get_extension() in MODEL_EXTENSIONS and load(path) is PackedScene:
				paths.append(path)
	return paths


func test_every_model_is_shown_once() -> void:
	var shown := PackedStringArray()
	for model in _scene.models:
		shown.append(model.get_meta(&"source_path"))
	var on_disk := _model_files_on_disk()
	assert_gt(on_disk.size(), 0)
	for path in on_disk:
		assert_eq(shown.count(path), 1, "%s is shown once" % path)
	assert_eq(shown.size(), on_disk.size(), "nothing else is shown")


func test_models_sit_on_the_ground_without_overlapping() -> void:
	var boxes: Array[AABB] = []
	for model in _scene.models:
		var box: AABB = model.transform * _scene._local_aabb(model)
		assert_almost_eq(box.position.y, 0.0, 0.01, "%s stands on the ground" % model.name)
		for other in boxes:
			assert_false(box.grow(-0.01).intersects(other), "%s overlaps another model" % model.name)
		boxes.append(box)


func test_scene_uses_the_shared_environment() -> void:
	var env: WorldEnvironment = _scene.get_node("WorldEnvironment")
	assert_eq(env.scene_file_path, "res://scenes/env/world_environment.tscn")
	assert_not_null(env.environment.sky, "the environment has a sky")
	assert_true(env.environment.fog_enabled, "the environment has fog")
	assert_not_null(env.get_node_or_null("Sun") as DirectionalLight3D, "the environment has a sun")


func test_every_model_is_in_view() -> void:
	var camera: Camera3D = _scene.get_node("%Camera3D")
	assert_true(camera.current)
	for model in _scene.models:
		var box: AABB = model.global_transform * _scene._local_aabb(model)
		assert_true(camera.is_position_in_frustum(box.get_center()), "%s is in view" % model.name)


## Drives the cycle one step at a time with the scene's own _process, so the
## result does not depend on frame timing.
func test_characters_cycle_through_idle_walk_and_run() -> void:
	var players: Array[AnimationPlayer] = _scene.character_players
	assert_eq(players.size(), CharacterAnimations.CHARACTER_SCENES.size(), "every character animates")
	var expected := {}
	for game_name in [&"idle", &"walk", &"run"]:
		expected[String(CharacterAnimations.clip(game_name))] = true
	var seen: Array[Dictionary] = []
	for player in players:
		seen.append({})
	_scene.set_process(false)
	for step in _scene.CYCLE.size():
		for i in players.size():
			assert_true(players[i].is_playing(), "%s is playing" % players[i].get_parent().name)
			seen[i][players[i].current_animation] = true
		_scene._process(_scene.cycle_sec)
	for i in players.size():
		assert_eq_deep(seen[i], expected)


## The engine runs the cycle by itself: the step advances within a few cycles
## and every character then plays the animation for the new step.
func test_cycle_advances_while_the_scene_runs() -> void:
	var start: int = _scene.cycle_step
	var advanced: bool = await wait_until(func() -> bool: return _scene.cycle_step > start,
			_scene.cycle_sec * 10.0)
	assert_true(advanced, "the cycle step advanced")
	var players: Array[AnimationPlayer] = _scene.character_players
	for i in players.size():
		var clip := String(CharacterAnimations.clip(_scene.current_animation_for(i)))
		assert_eq(players[i].current_animation, clip, "%s plays the current step's clip" % players[i].get_parent().name)
