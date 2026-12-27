extends GutTest
## End-to-end: from the main menu's New game through the character creator
## (scenes/ui/character_creator.tscn) into the village
## (scenes/world/village.tscn), and back from a save
## (docs/design/player-character.md and docs/design/saves.md). Saves go to a
## test-only folder.
##
## - New game opens the creator; a named, randomised elf with chosen colours,
##   a hairstyle and a beard picked in the Hair tab (#43), and freckles, a
##   scar and body hair from the Skin tab (#360), is confirmed; the
##   village's player has the name and the look, baked, wearing the
##   hairstyle and the beard in the hair colour; the save holds the race,
##   every slider value, the colours, the hairstyle, the beard and the name;
##   loading it gives back exactly the same CharacterAppearance, baked.
## - The underwear's top (#373): under Automatic a flat-chested bearded dwarf starts in the drawers alone and one
##   with a bust in both pieces; On and Off are kept, after saving and loading too.
## - Back from the creator returns to the menu, and the save is as it was.
##
## Run with a display (xvfb-run at 1920×1080, not --headless) to also save
## screenshots to user://screenshots/character_creator_*.png: the creator
## for each race, after Randomise, the Hair tab's pickers, a face close-up,
## and the same character in the village after Confirm.

const MENU_SCENE := preload("res://scenes/ui/main_menu.tscn")
const CREATOR_SCENE := preload("res://scenes/ui/character_creator.tscn")
const VILLAGE_SCENE := preload("res://scenes/world/village.tscn")
const TEST_ROOT := "user://test_saves/character_creator_village"
const TIMEOUT := 30.0
const NAME := "Wren Ashdown"

var _saves: Node
var _clock: Node
var _saved := {}
var _menu: MainMenu
var _creator: CharacterCreator
var _village: Village
var _camera: Camera3D


func before_all() -> void:
	_saves = get_tree().root.get_node("SaveSystem")
	_clock = get_tree().root.get_node("GameClock")
	_saved = {"root": _saves.root_dir, "paused": _clock.paused, "hour": _clock.hour, "day": _clock.day}
	_saves.root_dir = TEST_ROOT


func after_all() -> void:
	_saves.delete_slot()
	_saves.end_session()
	_saves.new_game()
	_saves.root_dir = _saved.root
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused


func before_each() -> void:
	_saves.delete_slot()
	_saves.end_session()
	_saves.new_game()
	_clock.paused = true
	_clock.day = 1
	_clock.set_time(11.0)


func after_each() -> void:
	if is_instance_valid(_village):
		await _wait_navigation()  # Freeing a village mid-bake would break the next one's.
		_village.free()
	for screen: Control in _screens():
		screen.free()
	_saves.end_session()


func _screens() -> Array[Control]:
	var result: Array[Control] = []
	if is_instance_valid(_menu):
		result.append(_menu)
	if is_instance_valid(_creator):
		result.append(_creator)
	return result


## The main menu, wired as the game wires it but in the test's tree: New
## game opens the creator, Confirm builds the village, Back the menu again.
func _open_menu() -> void:
	_make_menu()
	await wait_process_frames(1)


func _make_menu() -> void:
	_menu = MENU_SCENE.instantiate()
	_menu.game_starter = _start_village
	_menu.creator_opener = _open_creator
	add_child(_menu)


func _open_creator() -> void:
	_menu.queue_free()
	_open_creator_alone()


func _open_creator_alone() -> void:
	_creator = CREATOR_SCENE.instantiate()
	_creator.game_starter = _start_village
	_creator.back_handler = func() -> void:
		_creator.queue_free()
		_make_menu()
	add_child(_creator)
	_creator.rng.seed = 38


func _start_village() -> void:
	for screen in _screens():
		screen.queue_free()
	_village = VILLAGE_SCENE.instantiate()
	_village.get_node("%Player").capture_mouse = false
	add_child(_village)


func _wait_navigation() -> void:
	await UnwatchedWaits.navigation(self, _village, TIMEOUT)


func _skeleton(model: Node) -> Skeleton3D:
	return model.find_children("*", "Skeleton3D", true, false)[0]


## [param actual] is the appearance dictionary [param expected], with the
## slider values equal up to the last bit a JSON round trip may change.
func _assert_same_looks(actual: Dictionary, expected: Dictionary, what: String) -> void:
	assert_eq(actual.race, expected.race, "%s: the race" % what)
	for field in ["skin_color", "eye_color", "hair_color", "hair", "beard", "body_hair_color"]:
		assert_eq(actual[field], expected[field], "%s: %s" % [what, field])
	assert_eq(actual.sliders.keys(), expected.sliders.keys(), "%s: every slider" % what)
	for id: String in expected.sliders:
		assert_almost_eq(float(actual.sliders.get(id, INF)), float(expected.sliders[id]), 1e-12, "%s: %s" % [what, id])


## The player's model is a fresh base body baked to [param looks].
func _assert_baked(player: Player, looks: CharacterAppearance) -> void:
	var model := player.get_model()
	assert_eq(model.scene_file_path, CharacterAnimations.BASE_BODY_SCENE)
	var skeleton := _skeleton(model)
	assert_true(skeleton.get_meta(CharacterAppearance.META_BAKED, false), "the look is baked")
	var body: MeshInstance3D = model.find_child("Body", true, false)
	assert_eq(body.mesh.get_blend_shape_count(), 0, "no blend shapes left")
	assert_almost_eq(skeleton.get_bone_pose_scale(skeleton.find_bone("Head")).x, looks.get_value("head_size"), 0.0001)
	assert_eq(body.get_instance_shader_parameter(&"instance_tint"), looks.skin_color)
	var eyes: MeshInstance3D = model.find_child("Eyes", true, false)
	assert_eq(eyes.get_instance_shader_parameter(&"eye_color"), looks.eye_color)
	for skin: String in ["Body", "Face"]:
		var mesh: MeshInstance3D = model.find_child(skin, true, false)
		assert_almost_eq(mesh.get_instance_shader_parameter(CharacterSkin.MARKS_PARAMETER).x, looks.get_value("freckles_face"),
				0.0001, "%s: the freckles" % skin)
		assert_almost_eq(mesh.get_instance_shader_parameter(CharacterSkin.HAIR_PARAMETER).y, looks.get_value("body_hair_arms"),
				0.0001, "%s: the body hair" % skin)
		assert_eq(mesh.get_instance_shader_parameter(CharacterSkin.HAIR_COLOR_PARAMETER), looks.get_color("body_hair"))
		assert_ne(mesh.get_instance_shader_parameter(CharacterSkin.SCARS_PARAMETER), Vector2i.ZERO, "%s: the scar" % skin)
	assert_eq(player.get_model().get_index(), 0, "the model stays the visual's first child")
	assert_not_null(CharacterAnimations.find_player(model), "and animates")
	var worn := CharacterHair.worn(model)
	for kind in ["hair", "beard"]:
		var chosen: String = looks.hair if kind == "hair" else looks.beard
		assert_eq(worn[kind].id if worn.has(kind) else "", chosen, "wears the %s" % kind)
		if worn.has(kind):
			var mesh := CharacterHair.style_mesh(model, kind)
			assert_eq(mesh.get_instance_shader_parameter(&"hair_color"), looks.hair_color, "%s in the hair colour" % kind)
			assert_true(mesh.is_visible_in_tree(), "the %s shows" % kind)


func test_new_game_confirm_starts_the_village_with_the_character_and_the_save_gives_it_back() -> void:
	await _open_menu()
	_menu.new_game_button.pressed.emit()
	await wait_process_frames(2)
	assert_true(is_instance_valid(_creator) and _creator.is_inside_tree(), "New game opens the creator")
	assert_false(_saves.session_active)

	for race: String in ["human", "elf", "dwarf", "gnome", "goblin"]:
		assert_eq(_creator.set_race(race), "")
		assert_eq(_creator.appearance.to_dict().sliders, CharacterAppearance.preset(race).to_dict().sliders,
				"an untouched look becomes the %s preset" % race)
		await _shot("creator_%s" % race)

	_creator.set_race("elf")
	_creator.tabs.select(CharacterCreator.FACE)
	_creator.randomize_group()
	await _shot("creator_random")
	_creator.tabs.select(CharacterCreator.SKIN)
	_creator.slider_controls.freckles_face.value = 0.9
	_creator.slider_controls.scar_cheek.value = 0.8
	_creator.slider_controls.body_hair_arms.value = 0.7
	await _shot("creator_skin")
	_creator.tabs.select(CharacterCreator.HAIR)
	var hair_list: BvList = _creator.hair_lists.hair
	hair_list.get_rows()[hair_list.get_rows().size() - 2].grab_focus()
	var beard_list: BvList = _creator.hair_lists.beard
	beard_list.get_rows()[1].grab_focus()
	await wait_process_frames(2)
	assert_eq(_creator.appearance.hair, _creator.hair_choices.hair[-2], "focusing a row picks its hairstyle")
	assert_eq(_creator.appearance.beard, _creator.hair_choices.beard[1], "and its beard")
	assert_eq(CharacterHair.worn(_creator.model).beard.id, _creator.appearance.beard, "the preview wears it")
	await _shot("creator_hair")
	_creator.tabs.select(CharacterCreator.COLOURS)
	_creator.color_pickers.eye.get_parent().get_node("Swatches").get_child(2).pressed.emit()
	_creator.color_pickers.hair.get_parent().get_node("Swatches").get_child(5).pressed.emit()
	_creator.color_pickers.body_hair.get_parent().get_node("Swatches").get_child(3).pressed.emit()
	_creator.set_zoom(1.0)
	await wait_seconds(0.8)
	await _shot("creator_face")
	_creator.tabs.select(CharacterCreator.ORIGIN)
	_creator.name_edit.text = NAME
	_creator.name_edit.text_changed.emit(NAME)
	var looks := CharacterAppearance.from_dict(_creator.appearance.to_dict())
	var chosen := _creator.appearance.to_dict()
	assert_eq(chosen.race, "elf")
	assert_almost_eq(chosen.sliders.freckles_face, 0.9, 0.0001)
	assert_almost_eq(chosen.sliders.scar_cheek, 0.8, 0.0001)
	assert_ne(chosen.body_hair_color, "")
	assert_eq(chosen.sliders.size(), _creator.slider_controls.keys().filter(
			func(id: String) -> bool: return looks.races.applies("elf", id)).size(), "every elf slider is set")

	_creator.confirm_button.pressed.emit()
	assert_true(_saves.session_active, "Confirm starts a game session")
	assert_not_null(_village, "and the village")
	await _wait_navigation()
	var player := _village.player
	assert_eq(player.character_name, NAME)
	_assert_same_looks(player.appearance.to_dict(), chosen, "the village's player")
	_assert_baked(player, player.appearance)
	await _stand_in_square()
	await _frame(3.4, 1.0)
	await _shot("creator_village")

	# The save holds the name and the look.
	assert_eq(_saves.save_game(), OK)
	var world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_saves.slot_path().path_join("world.json")))
	assert_eq(world.player.name, NAME)
	_assert_same_looks(world.appearance, chosen, "world.json")
	assert_eq(CharacterAppearance.dict_problem(world.appearance), "")

	# A fresh start, then Continue's load: the same look, baked.
	await _wait_navigation()
	_village.free()
	_saves.end_session()
	_saves.new_game()
	assert_eq(_saves.load_game(), OK)
	_start_village()
	player = _village.player
	assert_eq(player.character_name, NAME, "the name comes back")
	assert_not_null(player.appearance)
	_assert_same_looks(player.appearance.to_dict(), chosen, "after loading")
	_assert_baked(player, player.appearance)
	assert_eq(player.appearance.to_dict(), CharacterAppearance.from_dict(world.appearance).to_dict(),
			"exactly the appearance the save holds")


## What the village's player has on: slot -> item id, once the model shows the same.
func _worn() -> Dictionary:
	var items := {}
	for slot: String in _village.player.equipment.worn():
		items[slot] = _village.player.equipment.get_item(slot).id
	assert_eq(CharacterGear.worn(_village.player.get_model()).keys().size(), items.size(), "the model shows it")
	return items


func test_the_top_follows_the_body_or_the_choice_into_the_game_and_a_save() -> void:
	var drawers := {"under_bottom": "linen_drawers"}
	for case: Dictionary in [
		{"name": "flat", "masculinity": 0.8, "top": CharacterCreator.TOP_AUTOMATIC, "worn": drawers},
		{"name": "bust", "masculinity": -0.6, "top": CharacterCreator.TOP_AUTOMATIC, "worn": Equipment.UNDERWEAR},
		{"name": "flat_on", "masculinity": 0.8, "top": CharacterCreator.TOP_ON, "worn": Equipment.UNDERWEAR},
		{"name": "bust_off", "masculinity": -0.6, "top": CharacterCreator.TOP_OFF, "worn": drawers},
	]:
		_saves.new_game()
		_open_creator_alone()
		_creator.set_race("dwarf")
		_creator.set_hair("beard", "beard_full")
		_creator.set_underwear("linen")
		_creator.top_buttons[case.top].pressed.emit()
		_creator.slider_controls.masculinity.value = case.masculinity
		_creator.tabs.select(CharacterCreator.BODY)
		await _shot("creator_top_%s" % case.name)
		_creator.name_edit.text = NAME
		_creator.name_edit.text_changed.emit(NAME)
		_creator.confirm_button.pressed.emit()
		assert_eq(_worn(), case.worn, "%s: starts so" % case.name)
		assert_eq(_village.player.inventory.count_of("linen_chest_band"), 0 if case.worn.has("under_top") else 1,
				"%s: a top that is not on is in the pack" % case.name)
		await _wait_navigation()
		if case.top != CharacterCreator.TOP_AUTOMATIC:
			assert_eq(_saves.save_game(), OK)
			_village.free()
			_saves.new_game()
			assert_eq(_saves.load_game(), OK)
			_start_village()
			assert_eq(_worn(), case.worn, "%s: and after loading" % case.name)
			await _wait_navigation()
		if case.name == "bust_off":
			assert_true(_village.player.equip("linen_chest_band"), "the player can put it on")
			assert_eq(_worn(), Equipment.UNDERWEAR)
		_village.free()
		_saves.end_session()


func test_chosen_underwear_and_its_colour_are_worn_in_the_game_and_after_loading() -> void:
	var dye := Color.html(UnderwearSets.colours()[5].colour)
	_saves.new_game()
	_open_creator_alone()
	_creator.set_race("human")
	_creator.set_top(CharacterCreator.TOP_ON)
	_creator.set_underwear("wool")
	_creator.set_underwear_dye(dye)
	_creator.tabs.select(CharacterCreator.BODY)
	await _shot("creator_underwear")
	_creator.name_edit.text = NAME
	_creator.name_edit.text_changed.emit(NAME)
	_creator.confirm_button.pressed.emit()
	for loaded in [false, true]:
		if loaded:
			await _wait_navigation()
			assert_eq(_saves.save_game(), OK)
			_village.free()
			_saves.new_game()
			assert_eq(_saves.load_game(), OK)
			_start_village()
		var when := "after loading" if loaded else "in the game"
		assert_eq(_worn(), {"under_top": "wool_shirt", "under_bottom": "long_johns"}, when)
		for slot: String in GearPiece.UNDER_SLOTS:
			assert_eq(CharacterGear.worn(_village.player.get_model())[slot].id, _worn()[slot], when)
			assert_eq((CharacterGear.get_tints(_village.player.get_model(), slot).primary as Color).to_html(false),
					dye.to_html(false), "%s: %s in its colour" % [when, slot])
	await _shot("underwear_in_the_game")
	await _wait_navigation()


func test_back_from_the_creator_returns_to_the_menu_and_leaves_the_save() -> void:
	_saves.begin_session()
	_start_village()
	await _wait_navigation()
	_village.player.character_name = "Old Hand"
	assert_eq(_saves.save_game(), OK)
	_saves.end_session()
	_village.free()
	_village = null
	var files := {}
	for file in ["meta.json", "world.json"]:
		files[file] = FileAccess.get_file_as_string(_saves.slot_path().path_join(file))

	await _open_menu()
	assert_false(_menu.continue_button.disabled, "there is a save to continue")
	_menu.new_game_button.pressed.emit()
	await wait_process_frames(2)
	_creator.name_edit.text = "Nobody"
	_creator.randomize_group()
	_creator.back_button.pressed.emit()
	await wait_process_frames(2)
	assert_true(is_instance_valid(_menu) and _menu.is_inside_tree(), "back at the menu")
	assert_false(is_instance_valid(_creator) and _creator.is_inside_tree(), "the creator is gone")
	assert_false(_saves.session_active, "no game started")
	assert_null(_village, "no village")
	for file: String in files:
		assert_eq(FileAccess.get_file_as_string(_saves.slot_path().path_join(file)), files[file], "%s untouched" % file)
	assert_false(_menu.continue_button.disabled, "Continue is still offered")
	_menu.continue_button.pressed.emit()
	assert_not_null(_village)
	assert_eq(_village.player.character_name, "Old Hand", "and gives back the old game")


## Puts the player in the open by the square's well, facing the sun so a
## camera in front sees the lit side.
func _stand_in_square() -> void:
	var sun: DirectionalLight3D = _village.find_child("Sun", true, false)
	var facing := sun.global_basis.z
	facing.y = 0.0
	facing = facing.normalized() if facing.length() > 0.1 else Vector3.BACK
	var spot := _village.get_place_position("square") + facing * 4.0
	var player := _village.player
	player.global_position = spot + Vector3.UP * 0.3
	player.velocity = Vector3.ZERO
	player.look_toward(facing)
	await wait_physics_frames(20)


## A camera of the test's own, [param distance] metres in front of the
## player and 25° round, looking at a point [param look_height] metres up.
func _frame(distance: float, look_height: float) -> void:
	if _camera == null or not is_instance_valid(_camera):
		_camera = Camera3D.new()
		_camera.fov = 40.0
		_village.add_child(_camera)
	var player := _village.player
	var facing := player.get_facing().rotated(Vector3.UP, deg_to_rad(-25.0))
	var target := player.global_position + Vector3.UP * look_height
	_camera.global_position = player.global_position + facing * distance + Vector3.UP * look_height
	_camera.look_at(target)
	_camera.current = true


func _shot(file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var gut_layers := get_tree().root.find_children("GutLayer", "CanvasLayer", true, false)
	for layer: CanvasLayer in gut_layers:
		layer.visible = false
	var hud: CanvasLayer = _village.player.hud if is_instance_valid(_village) else null
	if hud != null:
		hud.visible = false
	await wait_process_frames(10)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/character_creator_%s.png" % file.trim_prefix("creator_")
	get_viewport().get_texture().get_image().save_png(path)
	if hud != null:
		hud.visible = true
	for layer: CanvasLayer in gut_layers:
		layer.visible = true
	gut.p("screenshot: %s" % ProjectSettings.globalize_path(path))
