extends GutTest
## End-to-end: the sliders debug scene (scenes/debug/character_sliders.tscn,
## #36, #37) builds one slider per entry in data/characters/sliders.json,
## moving one reshapes the live model, Random and Reset replace the whole
## appearance, and the race picker changes the race: the sliders move into
## its ranges, and only the sliders it has are shown. The eye colour shows
## on the irises and nowhere else (#46).
##
## Run with a display (xvfb-run at 1920×1080, not --headless) to also save
## screenshots to user://screenshots/: character_sliders_bodies.png and
## character_sliders_faces.png (a grid of 8 random and extreme appearances,
## whole body and face), character_sliders_walk.png (walk frames of one),
## races.png (the human, elf and dwarf presets side by side, whole body and
## face), races_dwarf_moving.png (walk and run frames of the dwarf) and
## eye_colors.png (one face with brown and with blue eyes).

const SCENE := preload("res://scenes/debug/character_sliders.tscn")
const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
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
	var races := CharacterRaces.get_default()
	assert_eq(_scene.controls.size(), definitions.sliders.size())
	for slider in definitions.sliders:
		assert_true(_scene.controls.has(slider.id), "a control for %s" % slider.id)
		var control: HSlider = _scene.controls.get(slider.id)
		if control != null:
			var human := races.applies("human", slider.id)
			assert_eq(control.get_parent().visible, human, "%s shown only if a human has it" % slider.id)
			if human:
				assert_eq(control.min_value, float(slider.min))
				assert_eq(control.max_value, float(slider.max))
	assert_true(_scene.get_slider_window().is_open())
	assert_eq(_scene.race_picker.get_item_metadata(_scene.race_picker.selected), "human")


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


func test_the_race_picker_moves_the_sliders_into_the_races_ranges() -> void:
	var races := CharacterRaces.get_default()
	_scene.controls.height.value = 0.6
	_select_race("elf")
	assert_eq(_scene.appearance.race, "elf")
	assert_true(_scene.controls.elf_ear_point.get_parent().visible, "an elf has elf ears")
	assert_false(_scene.controls.dwarf_build.get_parent().visible)
	assert_eq(_scene.controls.height.value, 0.6, "in the elf's range: kept")
	_scene.controls.elf_ear_point.value = 0.9
	assert_almost_eq(_weight("elf_ear_point"), 0.9, 0.0001)

	_select_race("dwarf")
	assert_eq(_scene.appearance.race, "dwarf")
	var height: HSlider = _scene.controls.height
	assert_eq(height.max_value, races.slider_range("dwarf", "height")[1], "the dwarf's height range")
	assert_eq(height.value, height.max_value, "too tall for a dwarf: moved to the top of the range")
	assert_false(_scene.controls.elf_ear_point.get_parent().visible, "a dwarf has no elf ears")
	assert_eq(_weight("elf_ear_point"), 0.0, "and the model lost them")
	assert_true(_scene.controls.dwarf_build.get_parent().visible)
	height.value = 0.5
	assert_eq(_scene.appearance.get_value("height"), height.max_value, "the control cannot go past the range")

	var buttons: Array[Button] = _scene.get_slider_window().get_actions()
	buttons[1].pressed.emit()
	assert_eq(_scene.appearance.to_dict(), CharacterAppearance.preset("dwarf").to_dict(), "Reset: the dwarf preset")
	buttons[0].pressed.emit()
	assert_eq(_scene.appearance.race, "dwarf", "Random keeps the race")
	assert_eq(CharacterAppearance.dict_problem(_scene.appearance.to_dict()), "")


## The human, elf and dwarf presets side by side, then the dwarf walking and
## running.
func test_screenshot_of_the_races() -> void:
	var presets: Array[Node3D] = []
	var offsets := {"human": -0.8, "elf": 0.0, "dwarf": 0.8}
	_scene.model.visible = false
	for race_id: String in offsets:
		var model: Node3D = BASE_BODY.instantiate()
		_scene.add_child(model)
		model.position.x = offsets[race_id]
		assert_true(CharacterAppearance.preset(race_id).bake(model))
		CharacterAnimations.play(CharacterAnimations.find_player(model), &"idle")
		presets.append(model)
	var shots: Array[Image] = []
	shots.append(await _shot(Vector3(0.0, 1.15, 5.2), Vector3(0.0, 1.0, 0.0), 0.5))
	for model in presets:
		for other in presets:
			other.visible = other == model
		var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
		var head := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("Head")).origin
		shots.append(await _shot(head + Vector3(0.6, 0.1, 0.45), head + Vector3(0.0, 0.06, 0.0), 0.25))
	if shots[0] != null:
		_save_row(shots.slice(0, 1), "races_bodies")
		_save_row(shots.slice(1), "races_faces")

	for model in presets:
		model.queue_free()
	_scene.model.visible = true
	_scene.use_appearance(CharacterAppearance.preset("dwarf"))
	var animation_player := CharacterAnimations.find_player(_scene.model)
	var frames: Array[Image] = []
	for game_name: StringName in [&"walk", &"run"]:
		CharacterAnimations.play(animation_player, game_name)
		for i in GRID_COLUMNS:
			animation_player.seek(animation_player.current_animation_length * i / GRID_COLUMNS, true)
			frames.append(await _shot(Vector3(2.4, 0.8, 2.0), Vector3(0.0, 0.65, 0.0), 0.3))
		assert_eq(animation_player.current_animation, String(CharacterAnimations.clip_for(animation_player, game_name)))
	_save_grid(frames, "races_dwarf_moving")


## The same face with brown and with blue eyes: only the irises change, and
## they turn blue.
func test_the_eye_colour_shows_on_the_irises() -> void:
	var animation_player := CharacterAnimations.find_player(_scene.model)
	animation_player.seek(0.0, true)
	animation_player.pause()
	var eyes: MeshInstance3D = _scene.model.find_child("Eyes", true, false)
	var shots: Array[Image] = []
	for color in ["#6b4a2b", "#4f7a9a"]:
		var looks := CharacterAppearance.new()
		looks.eye_color = Color.html(color)
		_scene.use_appearance(looks)
		assert_eq(eyes.get_instance_shader_parameter(&"eye_color"), looks.eye_color, "%s reaches the eyes" % color)
		var skeleton: Skeleton3D = _scene.model.find_children("*", "Skeleton3D", true, false)[0]
		var head := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("Head")).origin
		shots.append(await _shot(head + Vector3(0.0, 0.0, 0.5), head + Vector3(0.0, -0.03, 0.0), 0.2))
	if shots[0] == null:
		return
	_save_row(shots, "eye_colors")

	var brown := shots[0]
	var blue := shots[1]
	var changed := 0
	var blueness := [0.0, 0.0]
	for y in brown.get_height():
		for x in brown.get_width():
			var a := brown.get_pixel(x, y)
			var b := blue.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.06:
				changed += 1
				blueness[0] += a.b - a.r
				blueness[1] += b.b - b.r
	var share := changed / float(brown.get_width() * brown.get_height())
	assert_gt(changed, 50, "the eye colour shows (%d pixels changed)" % changed)
	assert_lt(share, 0.03, "only the irises change, not the whites or the face (%.2f%% changed)" % (share * 100.0))
	assert_gt(blueness[1], blueness[0], "the changed pixels turn blue")
	assert_gt(blueness[1], 0.0, "blue eyes are blue")
	assert_lt(blueness[0], 0.0, "brown eyes are brown")


func _select_race(race_id: String) -> void:
	var picker: OptionButton = _scene.race_picker
	for index in picker.item_count:
		if picker.get_item_metadata(index) == race_id:
			picker.select(index)
			picker.item_selected.emit(index)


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


## [param images] in one row, at full size.
func _save_row(images: Array, file: String) -> void:
	var cell: Vector2i = images[0].get_size()
	var row := Image.create(cell.x * images.size(), cell.y, false, images[0].get_format())
	for i in images.size():
		row.blit_rect(images[i], Rect2i(Vector2i.ZERO, cell), Vector2i(i * cell.x, 0))
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/%s.png" % file
	row.save_png(path)
	gut.p("screenshot: %s" % ProjectSettings.globalize_path(path))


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
