extends GutTest
## End-to-end: the sliders debug scene (scenes/debug/character_sliders.tscn,
## #36) builds one slider per entry in data/characters/sliders.json, moving
## one reshapes the live model, and Random and Reset replace the whole
## appearance.
##
## Run with a display (xvfb-run at 1920×1080, not --headless) to also save
## screenshots to user://screenshots/: character_sliders_bodies.png and
## character_sliders_faces.png (a grid of 8 random and extreme appearances,
## whole body and face) and character_sliders_walk.png (walk frames of one).

const SCENE := preload("res://scenes/debug/character_sliders.tscn")
const GRID_COLUMNS := 4
const SHOTS := 8

var _scene: Node3D


func before_each() -> void:
	_scene = SCENE.instantiate()
	add_child_autofree(_scene)
	await wait_process_frames(2)


func _body() -> MeshInstance3D:
	return _scene.model.find_child("Body", true, false)


func _weight(shape: String) -> float:
	var body := _body()
	return body.get_blend_shape_value(body.find_blend_shape_by_name(shape))


func test_there_is_one_slider_per_definition() -> void:
	var definitions := CharacterSliders.get_default()
	assert_eq(_scene.controls.size(), definitions.sliders.size())
	for slider in definitions.sliders:
		assert_true(_scene.controls.has(slider.id), "a control for %s" % slider.id)
		var control: HSlider = _scene.controls.get(slider.id)
		if control != null:
			assert_eq(control.min_value, float(slider.min))
			assert_eq(control.max_value, float(slider.max))
	assert_true(_scene.get_slider_window().is_open())


func test_moving_a_slider_reshapes_the_model() -> void:
	_scene.controls.jaw_width.value = 0.8
	assert_almost_eq(_weight("jaw_width_pos"), 0.8, 0.0001)
	_scene.controls.jaw_width.value = -0.5
	assert_almost_eq(_weight("jaw_width_neg"), 0.5, 0.0001)
	assert_eq(_weight("jaw_width_pos"), 0.0)
	_scene.controls.head_size.value = 1.2
	var skeleton: Skeleton3D = _scene.model.find_children("*", "Skeleton3D", true, false)[0]
	assert_almost_eq(skeleton.get_bone_pose_scale(skeleton.find_bone("Head")).x, 1.2, 0.0001)


func test_random_and_reset_replace_the_appearance() -> void:
	var buttons: Array[Button] = _scene.get_slider_window().get_actions()
	assert_eq(buttons.size(), 2)
	buttons[0].pressed.emit()
	var changed := 0
	for id: String in _scene.controls:
		if _scene.controls[id].value != CharacterSliders.get_default().get_slider(id).default:
			changed += 1
		assert_almost_eq(_scene.controls[id].value, _scene.appearance.get_value(id), 0.01, "%s shows its value" % id)
	assert_gt(changed, 30, "Random moves the sliders")
	buttons[1].pressed.emit()
	for id: String in _scene.controls:
		assert_eq(_scene.appearance.get_value(id), float(CharacterSliders.get_default().get_slider(id).default))
	assert_eq(_weight("height_pos"), 0.0)


## 8 appearances: random ones and the extremes, then a walk.
func test_screenshot_grid_of_appearances() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 36
	var looks: Array[CharacterAppearance] = []
	for i in SHOTS - 3:
		looks.append(CharacterAppearance.random(rng))
	looks.append(_extreme(-1.0, 0.85))
	looks.append(_extreme(1.0, 1.2))
	var dwarfish := CharacterAppearance.new()
	var stocky := {"height": -1.0, "leg_length": -1.0, "weight": 0.6, "muscle": 1.0, "shoulders": 1.0,
			"masculinity": 1.0, "nose_width": 1.0, "nose_length": 0.6, "jaw_width": 1.0, "brow_ridge": 1.0}
	for id: String in stocky:
		dwarfish.set_value(id, stocky[id])
	looks.append(dwarfish)
	assert_eq(looks.size(), SHOTS)

	var bodies: Array[Image] = []
	var faces: Array[Image] = []
	for appearance in looks:
		_scene.use_appearance(appearance)
		assert_true(_body().get_blend_shape_value(0) >= 0.0)
		bodies.append(await _shot(Vector3(0.0, 1.1, 4.6), Vector3(0.0, 1.0, 0.0), 0.34))
		var skeleton: Skeleton3D = _scene.model.find_children("*", "Skeleton3D", true, false)[0]
		var head := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("Head")).origin
		faces.append(await _shot(head + Vector3(0.22, 0.1, 0.75), head + Vector3(0.0, 0.08, 0.05), 0.3))
	_save_grid(bodies, "character_sliders_bodies")
	_save_grid(faces, "character_sliders_faces")

	_scene.use_appearance(looks[0])
	_scene.set_walking(true)
	var animation_player := CharacterAnimations.find_player(_scene.model)
	var frames: Array[Image] = []
	for i in GRID_COLUMNS:
		animation_player.seek(animation_player.current_animation_length * i / GRID_COLUMNS, true)
		frames.append(await _shot(Vector3(2.6, 1.0, 2.2), Vector3(0.0, 0.9, 0.0), 0.36))
	_save_grid(frames, "character_sliders_walk")
	assert_eq(animation_player.current_animation, String(CharacterAnimations.clip_for(animation_player, &"walk")))


func _extreme(value: float, head_size: float) -> CharacterAppearance:
	var looks := CharacterAppearance.new()
	for slider in looks.definitions.sliders:
		if slider.has("shapes"):
			looks.set_value(slider.id, value)
	looks.set_value("head_size", head_size)
	return looks


## The view from [param from] towards [param to], cropped to the middle
## [param width] of the screen; null without a display.
func _shot(from: Vector3, to: Vector3, width: float) -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	var camera: Camera3D = _scene.get_node("Camera3D")
	camera.global_position = from
	camera.look_at(to)
	var ui: CanvasLayer = _scene.get_node("Ui")
	ui.visible = false
	var gut_layers := get_tree().root.find_children("GutLayer", "CanvasLayer", true, false)
	for layer: CanvasLayer in gut_layers:
		layer.visible = false
	await wait_process_frames(3)
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	for layer: CanvasLayer in gut_layers:
		layer.visible = true
	ui.visible = true
	var crop := int(image.get_width() * width)
	return image.get_region(Rect2i((image.get_width() - crop) / 2, 0, crop, image.get_height()))


func _save_grid(images: Array[Image], file: String) -> void:
	if images.is_empty() or images[0] == null:
		return
	var cell := images[0].get_size()
	var rows := ceili(images.size() / float(GRID_COLUMNS))
	var grid := Image.create(cell.x * GRID_COLUMNS, cell.y * rows, false, images[0].get_format())
	for i in images.size():
		grid.blit_rect(images[i], Rect2i(Vector2i.ZERO, cell), Vector2i(i % GRID_COLUMNS * cell.x, i / GRID_COLUMNS * cell.y))
	grid.resize(grid.get_width() / 2, grid.get_height() / 2, Image.INTERPOLATE_LANCZOS)
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/%s.png" % file
	grid.save_png(path)
	gut.p("screenshot: %s" % ProjectSettings.globalize_path(path))
