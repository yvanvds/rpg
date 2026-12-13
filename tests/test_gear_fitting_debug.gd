extends GutTest
## End-to-end: the gear fitting debug scene (scenes/debug/gear_fitting.tscn,
## #39). It has one toggle per gear piece; a toggle puts the piece on or
## takes it off, and a slot holds one piece at a time. The race picker,
## Random and Reset change the look, and the gear follows.
##
## Run with a display (xvfb-run at 1920×1080, not --headless) to also save
## screenshots to user://screenshots/, one grid per outfit (gear_<outfit>.png).
## Each row is a body: the human, elf and dwarf presets, then an extreme
## random human, elf and dwarf. The columns are the front and the back
## standing, the side mid-walk, and the head. Together the outfits wear
## every piece. The clipping each body shows (GearClipping) is printed for
## the owner to judge.

const SCENE := preload("res://scenes/debug/gear_fitting.tscn")
const OUTFITS := {
	"jerkin_cap_sword": ["leather_jerkin", "cap", "sword"],
	"breastplate_helmet_hammer": ["iron_breastplate", "open_helmet", "hammer"],
	"jerkin_full_helm": ["leather_jerkin", "full_helm"],
	"jerkin_staff": ["leather_jerkin", "staff"],
}
const RACES := ["human", "elf", "dwarf"]
const COLUMNS := 4

var _scene: Node3D


func before_each() -> void:
	_scene = SCENE.instantiate()
	add_child_autofree(_scene)
	await wait_process_frames(2)


func test_there_is_one_toggle_per_piece() -> void:
	assert_eq(_scene.toggles.size(), GearPiece.ids().size())
	for id in GearPiece.ids():
		assert_true(_scene.toggles.has(id), "a toggle for %s" % id)
		assert_false(_scene.toggles[id].button_pressed, "nothing worn at first")
	assert_true(_scene.get_gear_window().is_open())
	assert_eq(CharacterGear.worn(_scene.model), {})


func test_toggles_put_pieces_on_and_take_them_off() -> void:
	var toggles: Dictionary = _scene.toggles
	toggles.leather_jerkin.button_pressed = true
	assert_eq(CharacterGear.worn(_scene.model).get("chest"), GearPiece.find("leather_jerkin"))
	toggles.full_helm.button_pressed = true
	assert_eq(CharacterGear.worn(_scene.model).get("head"), GearPiece.find("full_helm"))
	assert_true(CharacterGear.hides(_scene.model, "face"))

	toggles.iron_breastplate.button_pressed = true
	assert_eq(CharacterGear.worn(_scene.model).get("chest"), GearPiece.find("iron_breastplate"), "one piece per slot")
	assert_false(toggles.leather_jerkin.button_pressed, "the jerkin's toggle goes off")
	toggles.sword.button_pressed = true
	toggles.hammer.button_pressed = true
	assert_eq(CharacterGear.worn(_scene.model).get("weapon"), GearPiece.find("hammer"))
	assert_false(toggles.sword.button_pressed)

	toggles.full_helm.button_pressed = false
	assert_false(CharacterGear.worn(_scene.model).has("head"))
	assert_false(CharacterGear.hides(_scene.model, "face"), "the face shows again")
	_scene.take_all_off()
	assert_eq(CharacterGear.worn(_scene.model), {})
	for id: String in toggles:
		assert_false(toggles[id].button_pressed)


func test_the_gear_follows_a_new_look() -> void:
	_scene.toggles.leather_jerkin.button_pressed = true
	_scene.toggles.open_helmet.button_pressed = true
	var picker: OptionButton = _scene.race_picker
	for index in picker.item_count:
		if picker.get_item_metadata(index) == "dwarf":
			picker.select(index)
			picker.item_selected.emit(index)
	assert_eq(_scene.appearance.race, "dwarf")
	var body: MeshInstance3D = _scene.model.find_child("Body", true, false)
	var piece := CharacterGear.piece_mesh(_scene.model, "chest")
	var shape := "dwarf_build"
	assert_gt(body.get_blend_shape_value(body.find_blend_shape_by_name(shape)), 0.0)
	assert_eq(piece.get_blend_shape_value(piece.find_blend_shape_by_name(shape)),
			body.get_blend_shape_value(body.find_blend_shape_by_name(shape)), "the jerkin takes the dwarf's build")
	var helmet := CharacterGear.piece_mesh(_scene.model, "head")
	assert_eq(helmet.transform, CharacterGear.head_transform(_scene.model, CharacterAppearance.applied_weights(_scene.model)),
			"the helmet takes the dwarf's head")
	var buttons: Array[Button] = _scene.get_gear_window().get_actions()
	buttons[0].pressed.emit()
	assert_eq(_scene.appearance.race, "dwarf", "Random keeps the race")
	assert_eq(piece.get_blend_shape_value(piece.find_blend_shape_by_name(shape)),
			body.get_blend_shape_value(body.find_blend_shape_by_name(shape)))
	assert_eq(CharacterGear.worn(_scene.model).size(), 2, "and the gear")


## Every piece on the three presets and three extreme bodies, standing and
## mid-walk, with the clipping each shows.
func test_screenshots_of_every_piece() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 39
	var bodies: Array[CharacterAppearance] = []
	for race in RACES:
		bodies.append(CharacterAppearance.preset(race))
	for race in RACES:
		bodies.append(_extreme(rng, race))
	var player := CharacterAnimations.find_player(_scene.model)
	for outfit: String in OUTFITS:
		_scene.take_all_off()
		for id: String in OUTFITS[outfit]:
			_scene.set_worn(id, true)
		for id: String in OUTFITS[outfit]:
			assert_true(_scene.toggles[id].button_pressed, "%s worn" % id)
		var shots: Array[Image] = []
		for i in bodies.size():
			_scene.use_appearance(bodies[i])
			var label := "%s %s" % ["preset" if i < RACES.size() else "extreme", bodies[i].race]
			for clip: StringName in [&"idle", &"walk"]:
				_scene.set_walking(clip == &"walk")
				player.seek(player.current_animation_length * (0.25 if clip == &"walk" else 0.0), true)
				player.pause()
				await _report_clipping(outfit, label, clip)
				var head := _head()
				var middle := Vector3(0.0, head.y * 0.55, 0.0)
				var away := head.y * 1.75
				if clip == &"idle":
					shots.append(await _shot(middle + Vector3(0.0, 0.1, away), middle, 0.3))
					shots.append(await _shot(middle + Vector3(0.0, 0.1, -away), middle, 0.3))
				else:
					shots.append(await _shot(middle + Vector3(away, 0.1, 0.25), middle, 0.3))
					var size := _head_size()
					shots.append(await _shot(head + Vector3(0.35, 0.08, 0.5) * size, head + Vector3(0.0, 0.04, 0.0) * size, 0.3))
			player.play()
		_save_grid(shots, "gear_%s" % outfit)


## How big the head is drawn: the head bone's scale in the skeleton's
## space, and the head fit's.
func _head_size() -> float:
	var skeleton: Skeleton3D = _scene.model.find_children("*", "Skeleton3D", true, false)[0]
	var bone := skeleton.get_bone_global_pose(skeleton.find_bone("Head")).basis.get_scale().x
	return bone * CharacterAppearance.head_fit(CharacterAppearance.applied_weights(_scene.model)).scale


## Prints the body vertices the chest piece lets show through, by zone.
func _report_clipping(outfit: String, label: String, clip: StringName) -> void:
	if not CharacterGear.worn(_scene.model).has("chest"):
		return
	var hits: PackedVector3Array = await GearClipping.find(_scene.model, "chest", get_tree())
	if hits.is_empty():
		return
	var zones := {}
	for zone in GearClipping.last_zones:
		zones[zone] = zones.get(zone, 0) + 1
	gut.p("clipping, %s on %s, %s: %d vertices %s, up to %.1f mm" % [outfit, label, clip, hits.size(), zones,
			Array(GearClipping.last_depths).max() * 1000.0])


## A random look of [param race] with every slider at one end of the
## race's range.
func _extreme(rng: RandomNumberGenerator, race: String) -> CharacterAppearance:
	var looks := CharacterAppearance.random(rng, race)
	for slider in looks.definitions.sliders:
		if looks.races.applies(race, slider.id):
			var span := looks.races.slider_range(race, slider.id)
			looks.set_value(slider.id, span[0] if rng.randf() < 0.5 else span[1])
	return looks


func _head() -> Vector3:
	var skeleton: Skeleton3D = _scene.model.find_children("*", "Skeleton3D", true, false)[0]
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("Head")).origin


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
	var rows := ceili(images.size() / float(COLUMNS))
	var grid := Image.create(cell.x * COLUMNS, cell.y * rows, false, images[0].get_format())
	for i in images.size():
		grid.blit_rect(images[i], Rect2i(Vector2i.ZERO, cell), Vector2i(i % COLUMNS * cell.x, i / COLUMNS * cell.y))
	grid.resize(grid.get_width() / 2, grid.get_height() / 2, Image.INTERPOLATE_LANCZOS)
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/%s.png" % file
	grid.save_png(path)
	gut.p("screenshot: %s" % ProjectSettings.globalize_path(path))
