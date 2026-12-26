extends GutTest
## End-to-end: the gear fitting debug scene (scenes/debug/gear_fitting.tscn,
## #39). It has one toggle per gear piece; a toggle puts the piece on or
## takes it off, and a slot holds one piece at a time. The race picker,
## Random and Reset change the look, and the gear follows.
## The clipping of a piece is not measured here: tools/check_asset.gd does that,
## by hand (#269).

const SCENE := preload("res://scenes/debug/gear_fitting.tscn")

var _scene: Node3D


func before_each() -> void:
	_scene = SCENE.instantiate()
	add_child_autofree(_scene)
	await wait_process_frames(2)


func test_there_is_one_toggle_per_piece() -> void:
	assert_eq(_scene.toggles.size(), GearPiece.ids().size())
	for id in GearPiece.ids():
		assert_true(_scene.toggles.has(id), "a toggle for %s" % id)
		assert_eq(_scene.toggles[id].button_pressed, id in CharacterGear.UNDERWEAR.values(),
				"only the plain underwear is worn at first")
	assert_true(_scene.get_gear_window().is_open())
	assert_eq(CharacterGear.worn(_scene.model).keys(), CharacterGear.UNDERWEAR.keys())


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
	assert_eq(CharacterGear.worn(_scene.model).keys(), CharacterGear.UNDERWEAR.keys(), "down to the plain underwear")
	for id: String in toggles:
		assert_eq(toggles[id].button_pressed, id in CharacterGear.UNDERWEAR.values())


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
	assert_eq(CharacterGear.worn(_scene.model).size(), 2 + CharacterGear.UNDERWEAR.size(), "and the gear")
