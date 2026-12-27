extends GutTest
## The character creator (scenes/ui/character_creator.tscn;
## docs/design/player-character.md): its window and tabs in the Brass & Vellum
## look, one slider per definition, Randomise within the race's ranges,
## switching race into the new ranges, Reset to the preset, the hairstyle and
## beard pickers (#43) with the long procedural hair (#203), the colours, the
## turntable and zoom, and Confirm and Back. Saves go to a test-only folder; the
## village side is in test_character_creator_village.gd.

const SCENE := preload("res://scenes/ui/character_creator.tscn")
const TEST_ROOT := "user://test_saves/character_creator"

var _saves: Node
var _saved_root := ""
var _creator: CharacterCreator
var _started := 0
var _backed := 0


func before_all() -> void:
	_saves = get_tree().root.get_node("SaveSystem")
	_saved_root = _saves.root_dir
	_saves.root_dir = TEST_ROOT


func after_all() -> void:
	_saves.delete_slot()
	_saves.end_session()
	_saves.new_game()
	_saves.root_dir = _saved_root


func before_each() -> void:
	_saves.delete_slot()
	_saves.end_session()
	_saves.new_game()
	_started = 0
	_backed = 0


func after_each() -> void:
	if is_instance_valid(_creator):
		_creator.free()
	_saves.end_session()


func _open(seed_value := 1) -> CharacterCreator:
	_creator = SCENE.instantiate()
	_creator.game_starter = func() -> void: _started += 1
	_creator.back_handler = func() -> void: _backed += 1
	add_child(_creator)
	_creator.rng.seed = seed_value
	await wait_process_frames(1)
	return _creator


## Types [param text] into the focused control, as the keyboard would.
func _type(text: String) -> void:
	for i in text.length():
		for pressed in [true, false]:
			var event := InputEventKey.new()
			event.unicode = text.unicode_at(i)
			event.pressed = pressed
			get_viewport().push_input(event)
	await wait_process_frames(1)  # LineEdit tells text_changed deferred.


func _model_shape(name: String) -> float:
	var body: MeshInstance3D = _creator.model.find_child("Body", true, false)
	return body.get_blend_shape_value(body.find_blend_shape_by_name(name))


## Every slider of the current race is set and within the race's range;
## Returns how many there are.
func _assert_in_race_ranges(looks: CharacterAppearance, what: String) -> int:
	var count := 0
	for slider in looks.definitions.sliders:
		var span := looks.races.slider_range(looks.race, slider.id)
		var value := looks.get_value(slider.id)
		assert_between(value, span[0], span[1], "%s: %s within %s's range" % [what, slider.id, looks.race])
		if looks.races.applies(looks.race, slider.id):
			count += 1
	return count


func test_the_window_tabs_and_controls_use_the_components_and_theme() -> void:
	await _open()
	assert_eq(_creator.window.title, CharacterCreator.TITLE)
	assert_eq(_creator.window.theme_type_variation, UiTokens.TYPE_WINDOW_FRAME)
	assert_eq(_creator.tabs.get_tabs().map(func(tab: Button) -> String: return tab.text),
			["ORIGIN", "BODY", "FACE", "SKIN", "HAIR", "COLOURS"])
	assert_eq(_creator.window.get_actions().map(func(b: Button) -> String: return b.text), ["BACK", "CONFIRM"])
	assert_eq(_creator.window.get_actions()[1], _creator.confirm_button, "Confirm is the primary action, last")
	assert_eq(_creator.race_buttons.keys(), ["human", "elf", "dwarf", "gnome", "goblin"])
	for id: String in _creator.race_buttons:
		assert_eq(_creator.race_buttons[id].theme_type_variation, UiTokens.TYPE_IRON_BUTTON)
	assert_true(_creator.race_buttons.human.button_pressed, "human is picked to start")
	assert_eq(_creator.appearance.to_dict(), CharacterAppearance.preset("human").to_dict(), "it starts at the preset")
	var grows := CharacterSliders.get_default().in_group("growth").size()
	assert_eq(_creator.slider_controls.size(), CharacterSliders.get_default().sliders.size() - grows,
			"one slider for every entry in sliders.json, but not for how a dryad grows (#385)")
	assert_eq(_creator.color_pickers.keys(), ["skin", "eye", "hair", "body_hair"])
	assert_eq(_creator.hair_lists.keys(), ["hair", "beard"])
	for kind: String in _creator.hair_lists:
		assert_true(_creator.hair_lists[kind] is BvList, "the %s picker is a BvList" % kind)
	assert_eq(_creator.light_buttons.keys(), ["Day", "Evening"])
	var slider: HSlider = _creator.slider_controls.height
	assert_not_null(slider.get_theme_icon(&"grabber"), "the brass knob")
	assert_true(slider.get_theme_stylebox(&"slider") is BvStyleBox, "the track is a well")
	assert_eq(_creator.get_viewport().gui_get_focus_owner(), _creator.name_edit, "the name takes the focus")


func test_the_face_tab_has_a_section_per_face_group() -> void:
	await _open()
	var face: Control = _creator.tabs.get_panel(CharacterCreator.FACE)
	var groups := face.get_node("Groups")
	var names := groups.get_children().map(func(node: Node) -> String: return node.name)
	assert_eq(names, ["face_brows", "face_eyes", "face_nose", "face_cheeks", "face_jaw", "face_chin",
			"face_mouth", "face_ears"])
	var body: Control = _creator.tabs.get_panel(CharacterCreator.BODY)
	assert_eq(body.get_node("Groups").get_children().map(func(node: Node) -> String: return node.name), ["Underwear", "body"])


func test_the_skin_tab_marks_the_preview_and_resets_a_group() -> void:
	await _open(4)
	var skin: Control = _creator.tabs.get_panel(CharacterCreator.SKIN)
	assert_eq(skin.get_node("Groups").get_children().map(func(node: Node) -> String: return node.name),
			["skin_age", "skin_marks", "skin_scars", "skin_hair"])
	var body: MeshInstance3D = _creator.model.find_child("Body", true, false)
	_creator.slider_controls.freckles_face.value = 0.8
	_creator.slider_controls.scar_nose.value = 0.6
	assert_almost_eq(body.get_instance_shader_parameter(CharacterSkin.MARKS_PARAMETER).x, 0.8, 0.0001)
	assert_ne(body.get_instance_shader_parameter(CharacterSkin.SCARS_PARAMETER), Vector2i.ZERO)
	_creator.reset_group("skin/scars")
	assert_eq(body.get_instance_shader_parameter(CharacterSkin.SCARS_PARAMETER), Vector2i.ZERO)
	assert_almost_eq(_creator.appearance.get_value("freckles_face"), 0.8, 0.0001, "the other groups stay")
	var marked := false
	for i in 12:
		_creator.randomize_group("skin/marks")
		marked = marked or _creator.appearance.get_value("moles") > 0.0
	assert_true(marked, "Random gives some people moles")
	assert_eq(_creator.appearance.get_value("age"), 0.0, "and leaves the age")


func test_the_body_hair_follows_the_hair_until_it_has_a_colour() -> void:
	await _open()
	var body: MeshInstance3D = _creator.model.find_child("Body", true, false)
	_creator.color_pickers.hair.color_changed.emit(Color(UiTokens.BRASS_300))
	assert_eq(body.get_instance_shader_parameter(CharacterSkin.HAIR_COLOR_PARAMETER), _creator.appearance.hair_color)
	assert_eq(_creator.color_pickers.body_hair.color, _creator.appearance.hair_color)
	assert_true(_creator.as_hair_button.button_pressed)
	_creator.color_pickers.body_hair.color_changed.emit(Color(UiTokens.IRON_500))
	assert_false(_creator.as_hair_button.button_pressed)
	_creator.color_pickers.hair.color_changed.emit(Color(UiTokens.BRASS_300))
	assert_eq(body.get_instance_shader_parameter(CharacterSkin.HAIR_COLOR_PARAMETER), _creator.appearance.body_hair_color)
	_creator.set_race("elf")
	assert_true(_creator.appearance.own_body_hair_color, "another race keeps it")
	_creator.as_hair_button.pressed.emit()
	assert_eq(_creator.appearance.to_dict().body_hair_color, "")
	assert_true(_creator.as_hair_button.button_pressed)
	_creator.set_race("dwarf")
	assert_false(_creator.appearance.own_body_hair_color)


func test_randomise_stays_within_the_races_ranges() -> void:
	await _open(7)
	for race: String in ["human", "elf", "dwarf", "gnome", "goblin"]:
		assert_eq(_creator.set_race(race), "")
		for i in 5:
			_creator.randomize_group()
			var count := _assert_in_race_ranges(_creator.appearance, "%s random %d" % [race, i])
			assert_eq(_creator.appearance.to_dict().sliders.size(), count, "every slider %s has is set" % race)
			for id: String in _creator.slider_controls:
				var control: HSlider = _creator.slider_controls[id]
				var span := _creator.appearance.races.slider_range(race, id)
				assert_eq([control.min_value, control.max_value], [span[0], span[1]], "%s's control spans %s's range" % [id, race])


func test_randomising_one_group_changes_only_its_sliders() -> void:
	await _open(3)
	_creator.set_race("elf")
	var before := _creator.appearance.to_dict()
	_creator.randomize_group("face/nose")
	var after := _creator.appearance.to_dict()
	for slider in _creator.appearance.definitions.sliders:
		if not _creator.appearance.races.applies("elf", slider.id):
			continue
		var was: float = before.sliders.get(slider.id, _creator.appearance.races.default_value("elf", slider.id))
		if slider.group == "face/nose":
			assert_ne(_creator.appearance.get_value(slider.id), was, "%s moved" % slider.id)
		else:
			assert_eq(_creator.appearance.get_value(slider.id), was, "%s stayed" % slider.id)
	assert_eq(after.skin_color, before.skin_color, "a group's Random leaves the colours")
	_assert_in_race_ranges(_creator.appearance, "elf nose")


func test_switching_race_moves_the_sliders_into_the_new_ranges() -> void:
	await _open(11)
	_creator.randomize_group()
	_creator.set_slider("height", 1.0)
	_creator.set_slider("leg_length", 0.8)
	_creator.set_slider("ear_size", 0.5)
	assert_eq(_creator.set_race("dwarf"), "")
	assert_eq(_creator.appearance.race, "dwarf")
	assert_true(_creator.race_buttons.dwarf.button_pressed)
	assert_false(_creator.race_buttons.human.button_pressed)
	_assert_in_race_ranges(_creator.appearance, "human to dwarf")
	assert_eq(_creator.appearance.get_value("height"), -0.5, "the tallest a dwarf can be")
	assert_eq(_creator.appearance.get_value("leg_length"), 0.0, "the longest legs a dwarf can have")
	assert_eq(_creator.appearance.get_value("ear_size"), 0.5, "what the dwarf allows is kept")
	assert_eq(_creator.slider_controls.height.max_value, -0.5)
	assert_eq(_creator.slider_controls.height.value, -0.5)
	assert_true(_creator.slider_controls.dwarf_build.get_parent().visible, "the dwarf's extras show")
	assert_false(_creator.slider_controls.elf_ear_length.get_parent().visible, "the elf's are hidden")

	assert_eq(_creator.set_race("elf"), "")
	_assert_in_race_ranges(_creator.appearance, "dwarf to elf")
	assert_false(_creator.slider_controls.dwarf_build.get_parent().visible)
	assert_true(_creator.slider_controls.elf_ear_length.get_parent().visible)
	assert_false(_creator.appearance.to_dict().sliders.has("dwarf_build"), "the dwarf's extras go")
	assert_almost_eq(_model_shape("height_neg"), 0.4, 0.0001, "the preview follows: the shortest elf")


func test_picking_a_race_from_an_untouched_preset_gives_its_preset() -> void:
	await _open()
	_creator.set_color("eye", Color(UiTokens.AETHER_400))
	_creator.set_race("dwarf")
	var expected := CharacterAppearance.preset("dwarf").to_dict()
	assert_eq(_creator.appearance.to_dict().sliders, expected.sliders)
	assert_eq(_creator.appearance.to_dict().eye_color, "#" + Color(UiTokens.AETHER_400).to_html(false),
			"the colours are kept")
	assert_almost_eq(_model_shape("height_neg"), 0.6, 0.0001, "the preview is the dwarf")


## #384: a race with skins of its own begins with its first, offers them, and takes them along when it goes.
func test_a_goblin_is_offered_a_goblins_skins() -> void:
	await _open()
	var row: Container = _creator.find_child("ColoursPanel", true, false).get_node("Skin/Swatches")
	assert_eq(row.get_child_count(), CharacterAppearance.swatches("skin").size())
	var races := _creator.appearance.races
	for untouched: bool in [true, false]:
		if not untouched:
			_creator.set_slider("height", 0.1)
			_creator.set_color("skin", Color.html("#a8603e"))
		_creator.set_race("goblin")
		assert_eq(_creator.appearance.skin_color, Color.html(races.skins_of("goblin")[0]), "green")
		assert_eq(row.get_child_count(), races.skins_of("goblin").size())
		(row.get_child(3) as Button).pressed.emit()
		assert_eq(_creator.appearance.skin_color, Color.html(races.skins_of("goblin")[3]))
		var picker: ColorPickerButton = _creator.color_pickers.skin
		assert_eq(picker.tooltip_text, "Any skin colour of a goblin")
		picker.color_changed.emit(Color.html("#a8603e"))
		var kept := _creator.appearance.skin_color
		assert_true(kept.g > kept.r and kept.g > kept.b, "the free picker gives a goblin greens only: %s" % kept.to_html(false))
		assert_eq(picker.color, kept, "and shows the one it gave")
		_creator.set_race("human")
		assert_eq(_creator.appearance.skin_color, Color.html(CharacterAppearance.DEFAULT_SKIN_COLOR), "and not green any more")
		assert_eq(row.get_child_count(), CharacterAppearance.swatches("skin").size())
	_creator.set_color("skin", Color.html("#a8603e"))
	_creator.set_race("gnome")
	assert_eq(_creator.appearance.skin_color, Color.html("#a8603e"), "a gnome's skins are the human's: the pick is kept")


func test_reset_goes_back_to_the_race_preset() -> void:
	await _open(5)
	_creator.set_race("elf")
	_creator.randomize_group()
	var colours := _creator.appearance.to_dict()
	_creator.reset_group("face/ears")
	for slider in _creator.appearance.definitions.in_group("face/ears"):
		assert_eq(_creator.appearance.get_value(slider.id), _creator.appearance.races.preset_value("elf", slider.id),
				"%s back at the elf preset" % slider.id)
	assert_ne(_creator.appearance.get_value("height"), CharacterAppearance.preset("elf").get_value("height"),
			"other groups are left")
	_creator.reset_group()
	var preset := CharacterAppearance.preset("elf").to_dict()
	assert_eq(_creator.appearance.to_dict(), preset, "Reset all: the elf preset, default colours")
	assert_ne(colours.skin_color, preset.skin_color)
	assert_true(_creator.appearance.is_preset())


func test_the_hair_tab_picks_long_procedural_hair_in_place_of_its_bust_cut() -> void:
	await _open(3)
	_creator.tabs.select(CharacterCreator.HAIR)
	var hair_list: BvList = _creator.hair_lists.hair
	for old: String in ["hair_receding_long_3", "hair_side_braid_1", "hair_wild_mane_3"]:
		assert_false(old in _creator.hair_choices.hair, "the bust cut %s is not offered" % old)
	for id: String in ["hair_receding_long", "hair_side_braid", "hair_wild_mane"]:
		var row: int = _creator.hair_choices.hair.find(id)
		assert_gt(row, 0, "%s is offered" % id)
		hair_list.select(row)
		assert_eq(_creator.appearance.hair, id, "picking its row sets %s" % id)
		var worn := CharacterHair.worn(_creator.model)
		assert_eq(worn.hair.id, id, "and the preview wears it")
		assert_not_null(CharacterHair.style_mesh(_creator.model, "hair").skin, "skinned to the body")
		var levels := CharacterHair.style_meshes(_creator.model, "hair")
		assert_eq(levels.size(), 3, "in its levels of detail")
		assert_true(levels[0].is_visible_in_tree(), "it shows")
		assert_eq(levels[0].get_instance_shader_parameter(&"hair_color"), _creator.appearance.hair_color)
	assert_eq(_creator.set_hair("hair", "hair_wild_mane_3"), "", "an old id still names the mane")
	assert_eq(_creator.appearance.hair, "hair_wild_mane", "and picks it under its new id")
	assert_eq(hair_list.selected, _creator.hair_choices.hair.find("hair_wild_mane"), "the list shows it")


func test_the_hair_tab_picks_a_hairstyle_and_a_beard_or_none() -> void:
	await _open(3)
	_creator.tabs.select(CharacterCreator.HAIR)
	for kind: String in _creator.hair_lists:
		var list: BvList = _creator.hair_lists[kind]
		var rows := list.get_rows()
		assert_eq(rows.size(), HairStyle.ids(kind).size() + 1, "every %s, and None" % kind)
		assert_eq(rows[0].title, CharacterCreator.NO_HAIR, "None first")
		assert_eq(list.selected, 0, "a new character has no %s" % kind)
		for i in range(1, rows.size()):
			assert_eq(rows[i].title, HairStyle.find(_creator.hair_choices[kind][i]).name)
	var hair_list: BvList = _creator.hair_lists.hair
	hair_list.select(hair_list.get_rows().size() - 1)
	var picked: String = _creator.hair_choices.hair[-1]
	assert_eq(_creator.appearance.hair, picked, "picking a row sets the hairstyle")
	assert_eq(CharacterHair.worn(_creator.model).hair.id, picked, "and the preview wears it at once")
	var beard_list: BvList = _creator.hair_lists.beard
	beard_list.select(2)
	assert_eq(_creator.appearance.beard, _creator.hair_choices.beard[2])
	assert_eq(CharacterHair.worn(_creator.model).beard.id, _creator.appearance.beard)
	_creator.color_pickers.hair.color_changed.emit(Color(UiTokens.BRASS_300))
	var beard := CharacterHair.style_mesh(_creator.model, "beard")
	assert_eq(beard.get_instance_shader_parameter(&"hair_color"), _creator.appearance.hair_color, "in the hair colour")
	beard_list.select(0)
	assert_eq(_creator.appearance.beard, "", "None takes the beard off")
	assert_false(CharacterHair.worn(_creator.model).has("beard"))
	assert_eq(_creator.set_hair("beard", "hair_top_bun"), "no beard \"hair_top_bun\"", "a hairstyle is no beard")

	_creator.set_race("dwarf")
	assert_eq(_creator.appearance.hair, picked, "a new race keeps the hairstyle")
	_creator.randomize_hair()
	assert_true(HairStyle.exists(_creator.appearance.hair, "hair"))
	assert_eq(hair_list.selected, _creator.hair_choices.hair.find(_creator.appearance.hair), "the list shows it")
	_creator.reset_hair()
	assert_eq([_creator.appearance.hair, _creator.appearance.beard], ["", ""])
	assert_eq([hair_list.selected, beard_list.selected], [0, 0])
	assert_true(CharacterHair.worn(_creator.model).is_empty(), "bald and beardless")


func test_the_preview_wears_the_plain_underwear() -> void:
	await _open()
	_creator.slider_controls.masculinity.value = -1.0  # a bust, so the top too
	var on := CharacterGear.worn(_creator.model)
	assert_eq(on.size(), CharacterGear.UNDERWEAR.size(), "and nothing else")
	for slot: String in CharacterGear.UNDERWEAR:
		assert_eq(on.get(slot), GearPiece.find(CharacterGear.UNDERWEAR[slot]), slot)
	_creator.slider_controls.weight.value = 0.6
	var body: MeshInstance3D = _creator.model.find_child("Body", true, false)
	var drawers := CharacterGear.piece_mesh(_creator.model, "under_bottom")
	var followed := 0
	for i in drawers.mesh.get_blend_shape_count():
		var shape := String(drawers.mesh.get_blend_shape_name(i))
		assert_eq(drawers.get_blend_shape_value(i), body.get_blend_shape_value(body.find_blend_shape_by_name(shape)), shape)
		followed += int(drawers.get_blend_shape_value(i) > 0.0)
	assert_gt(followed, 0, "it follows the sliders")


## Slot -> gear piece id of the underwear on the preview.
func _underwear_on() -> Dictionary:
	var on := {}
	for slot: String in CharacterGear.worn(_creator.model):
		on[slot] = CharacterGear.worn(_creator.model)[slot].id
	return on


func test_everybody_can_choose_any_underwear_and_its_colour() -> void:
	await _open()
	_creator.set_top(CharacterCreator.TOP_ON)
	for race: String in _creator.race_buttons:
		_creator.set_race(race)
		assert_eq(_creator.get_underwear(), UnderwearSets.usual(race), "%s: begins with what is usual" % race)
		assert_eq(_underwear_on().under_bottom, UnderwearSets.find(UnderwearSets.usual(race)).bottom, "and wears it")
	for race: String in _creator.race_buttons:
		_creator.set_race(race)
		for i in UnderwearSets.all().size():
			var entry: Dictionary = UnderwearSets.all()[i]
			_creator.underwear_picker.select(i)
			_creator.underwear_picker.item_selected.emit(i)
			assert_eq(_underwear_on(), {"under_top": entry.top, "under_bottom": entry.bottom}, "%s: %s" % [race, entry.id])
	_creator.set_underwear("cotton")
	_creator.randomize_group()
	_creator.reset_group()
	_creator.set_race("elf")
	assert_eq(_creator.get_underwear(), "cotton", "what was picked stays, whatever the race, Randomise and Reset do")
	assert_eq(_creator.underwear_picker.selected, 2, "and the list shows it")
	assert_ne(_creator.set_underwear("tin"), "", "there is no such set")
	assert_eq(_creator.get_underwear(), "cotton")

	assert_true(_creator.as_made_button.button_pressed, "it was not dyed")
	var own: Color = CharacterGear.get_tints(_creator.model, "under_top").primary
	var swatches: Node = _creator.underwear_color_picker.get_parent().get_node("Swatches")
	(swatches.get_child(7) as Button).pressed.emit()
	var dye := Color.html(UnderwearSets.colours()[6].colour)
	for slot: String in GearPiece.UNDER_SLOTS:
		assert_eq(CharacterGear.get_tints(_creator.model, slot).primary, dye, "%s: dyed at once" % slot)
	assert_eq(_creator.underwear_color_picker.color, dye)
	assert_false(_creator.as_made_button.button_pressed)
	_creator.set_underwear("wool")
	assert_eq(CharacterGear.get_tints(_creator.model, "under_bottom").primary, dye, "another set gets the dye too")
	_creator.set_underwear("cotton")
	_creator.set_top(CharacterCreator.TOP_OFF)
	var start := _creator.start_state()
	assert_eq(start.equipment.slots.under_top, null, "the top is off")
	assert_eq(start.equipment.slots.under_bottom.id, "shorts")
	assert_eq(Color.html(start.equipment.slots.under_bottom.tint), dye)
	assert_eq(start.inventory.stacks[0].item.id, "undershirt", "the set's own top is in the pack")
	assert_eq(Color.html(start.inventory.stacks[0].item.tint), dye, "dyed as well")
	_creator.as_made_button.pressed.emit()
	_creator.set_top(CharacterCreator.TOP_ON)
	assert_eq(CharacterGear.get_tints(_creator.model, "under_top").primary, own, "and back")


func _top_is_on() -> bool:
	return CharacterGear.worn(_creator.model).has(CharacterGear.TOP_SLOT)


func test_the_top_follows_the_body_under_automatic_and_stays_as_chosen() -> void:
	await _open()
	assert_eq(_creator.top_choice, CharacterCreator.TOP_AUTOMATIC, "the default")
	assert_true(_creator.top_buttons[CharacterCreator.TOP_AUTOMATIC].button_pressed)
	var masculinity: HSlider = _creator.slider_controls.masculinity
	masculinity.value = 0.9
	assert_false(_top_is_on(), "a flat chest: off")
	assert_true(CharacterGear.worn(_creator.model).has("under_bottom"), "the drawers stay on")
	masculinity.value = -0.6
	assert_true(_top_is_on(), "a bust: on")
	var band := CharacterGear.piece_mesh(_creator.model, "under_top")
	assert_almost_eq(band.get_blend_shape_value(band.find_blend_shape_by_name("masculinity_neg")), 0.6, 0.0001, "in the body's shape")
	assert_eq(_creator.set_hair("beard", "beard_full"), "")
	assert_true(_top_is_on(), "a beard plays no part")

	_creator.top_buttons[CharacterCreator.TOP_OFF].pressed.emit()
	assert_false(_top_is_on())
	masculinity.value = -0.9
	assert_false(_top_is_on(), "Off stays off")
	_creator.top_buttons[CharacterCreator.TOP_ON].pressed.emit()
	assert_true(_top_is_on())
	masculinity.value = 1.0
	assert_true(_top_is_on(), "On stays on")
	_creator.randomize_group()
	_creator.reset_group()
	_creator.set_race("dwarf")
	assert_eq(_creator.top_choice, CharacterCreator.TOP_ON, "Randomise, Reset and a race leave the choice")
	assert_true(_top_is_on())

	_creator.set_top(CharacterCreator.TOP_AUTOMATIC)
	var seen := {}
	for i in 30:
		_creator.randomize_group()
		assert_eq(_top_is_on(), CharacterBust.has_bust(_creator.appearance), "Randomise follows the body")
		seen[_top_is_on()] = true
	assert_eq(seen.size(), 2, "with and without")
	_creator.reset_group()
	assert_eq(_top_is_on(), CharacterBust.has_bust(_creator.appearance), "so does Reset")


func test_the_top_does_not_flicker_while_a_slider_is_dragged() -> void:
	await _open()
	var masculinity: HSlider = _creator.slider_controls.masculinity
	masculinity.value = -1.0
	while _top_is_on():
		masculinity.value += masculinity.step
	var off := masculinity.value
	masculinity.value = off - masculinity.step
	assert_true(_top_is_on(), "a step apart")
	masculinity.drag_started.emit()
	var changes := 0
	for i in 20:
		var before := _top_is_on()
		masculinity.value = off if i % 2 == 0 else off - masculinity.step
		changes += int(_top_is_on() != before)
	assert_eq(changes, 0, "a hand that trembles")
	masculinity.value = off
	masculinity.drag_ended.emit(true)
	assert_false(_top_is_on(), "let go, only the shape counts")
	assert_eq(_creator.start_state().equipment.slots.under_top, null, "and the game gets what shows")


func test_sliders_colours_and_swatches_change_the_preview_live() -> void:
	await _open()
	var control: HSlider = _creator.slider_controls.nose_width
	control.value = -0.75
	assert_almost_eq(_creator.appearance.get_value("nose_width"), -0.75, 0.000001, "moving the slider sets the value")
	assert_almost_eq(_model_shape("nose_width_neg"), 0.75, 0.0001, "and shapes the preview")
	var row := control.get_parent()
	assert_eq(row.get_node("Value").text, "-0.75")
	_creator.slider_controls.head_size.value = 1.15
	var skeleton: Skeleton3D = _creator.model.find_children("*", "Skeleton3D", true, false)[0]
	assert_almost_eq(skeleton.get_bone_pose_scale(skeleton.find_bone("Head")).x, 1.15, 0.0001)

	var swatches: Node = _creator.color_pickers.eye.get_parent().get_node("Swatches")
	var blue: Button = swatches.get_child(2)
	blue.pressed.emit()
	assert_eq(_creator.appearance.eye_color, CharacterAppearance.swatches("eye")[2])
	assert_eq(_creator.color_pickers.eye.color, _creator.appearance.eye_color, "the picker shows it")
	var eyes: MeshInstance3D = _creator.model.find_child("Eyes", true, false)
	assert_eq(eyes.get_instance_shader_parameter(&"eye_color"), _creator.appearance.eye_color)

	_creator.color_pickers.skin.color_changed.emit(Color(UiTokens.BRASS_300))
	var body: MeshInstance3D = _creator.model.find_child("Body", true, false)
	assert_eq(_creator.appearance.skin_color.to_html(false), Color(UiTokens.BRASS_300).to_html(false))
	assert_eq(body.get_instance_shader_parameter(&"instance_tint"), _creator.appearance.skin_color)
	_creator.color_pickers.hair.color_changed.emit(Color(UiTokens.IRON_500))
	assert_eq(_creator.appearance.to_dict().hair_color, "#" + Color(UiTokens.IRON_500).to_html(false))


func test_drag_turns_the_turntable_and_the_wheel_zooms_to_the_face() -> void:
	await _open()
	var yaw := _creator.yaw
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	_creator.preview.gui_input.emit(press)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.relative = Vector2(50, 0)
	_creator.preview.gui_input.emit(drag)
	assert_almost_eq(_creator.yaw, yaw + 50 * CharacterCreator.TURN_PER_PIXEL, 0.0001, "dragging turns it")
	await wait_process_frames(2)
	assert_almost_eq(_creator.turntable.rotation.y, _creator.yaw, 0.0001)

	var full_body := _creator.camera.global_position.distance_to(_creator.turntable.global_position)
	for i in 10:
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		wheel.pressed = true
		_creator.preview.gui_input.emit(wheel)
	assert_almost_eq(_creator.zoom, 1.0, 0.0001, "ten notches: the face")
	_creator.set_zoom(1.0, true)
	var skeleton: Skeleton3D = _creator.model.find_children("*", "Skeleton3D", true, false)[0]
	var head := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("Head")).origin
	var close := _creator.camera.global_position.distance_to(head)
	assert_lt(close, 1.2, "the camera is close to the head")
	assert_gt(full_body, 3.0, "and was back for the full body")
	assert_true(_creator.camera.is_position_in_frustum(head), "the head is in view")
	_creator.set_zoom(-1.0)
	assert_eq(_creator.zoom, 0.0, "zoom stops at the full body")


## #53: in the face close-up of a dwarf (the race button pressed, as the
## player does), the eyes, brows and lashes are in view and inside the boxes
## the renderer culls them by, so they are drawn, not culled to red sockets.
func test_the_dwarf_face_close_up_keeps_its_eyes_brows_and_lashes() -> void:
	await _open()
	_creator.race_buttons.dwarf.pressed.emit()
	assert_eq(_creator.appearance.race, "dwarf")
	_creator.set_zoom(1.0, true)
	await wait_process_frames(2)
	var skeleton: Skeleton3D = _creator.model.find_children("*", "Skeleton3D", true, false)[0]
	for part in ["Eyes", "Eyebrows", "Eyelashes"]:
		var mesh: MeshInstance3D = _creator.model.find_child(part, true, false)
		var points: PackedVector3Array = GearClipping.posed(mesh, skeleton).positions
		var middle := Vector3.ZERO
		for point in points:
			middle += point
		middle = skeleton.global_transform * (middle / points.size())
		assert_true(_creator.camera.is_position_in_frustum(middle), "%s in view" % part)
		assert_lt(CullBox.overshoot(mesh, skeleton), 0.001, "%s inside its cull box" % part)


## The head bone, in world space, as the skeleton is posed now.
func _head_world() -> Vector3:
	var skeleton: Skeleton3D = _creator.model.find_children("*", "Skeleton3D", true, false)[0]
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("Head")).origin


## Where [param point] is on the preview's screen, as a share of its height.
func _on_screen(point: Vector3) -> Vector2:
	return _creator.camera.unproject_position(point) / float(_creator.camera.get_viewport().get_visible_rect().size.y)


## #109: the preview plays the base body's relaxed idle, for every race.
func test_the_preview_plays_the_relaxed_idle() -> void:
	await _open()
	var player := CharacterAnimations.find_player(_creator.model)
	for race in ["human", "elf", "dwarf", "gnome", "goblin"]:
		_creator.set_race(race)
		await wait_process_frames(2)
		assert_eq(player.current_animation, "base_body/Idle", "%s: the relaxed idle" % race)
		assert_true(player.is_playing(), "%s: playing" % race)


## #110: at the face close-up, over a full idle cycle, the head bone stays
## put on screen (within 1% of the preview's height): the face doesn't bob.
func test_the_face_close_up_holds_the_face_still_through_the_idle() -> void:
	await _open()
	_creator.set_zoom(1.0, true)
	var player := CharacterAnimations.find_player(_creator.model)
	var cycle := player.current_animation_length
	assert_gt(cycle, 0.0, "the idle plays")
	await wait_process_frames(1)
	var first := _on_screen(_head_world())
	var drift := 0.0
	var frames := 0
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < (cycle + 0.5) * 1000.0 or frames < 30:
		await wait_process_frames(1)
		drift = maxf(drift, _on_screen(_head_world()).distance_to(first))
		frames += 1
	assert_lt(drift, 0.01, "the head moved %.4f of the height over %d frames" % [drift, frames])


## Nothing blinks or looks about while the player shapes a face (#286).
func test_the_creator_s_face_stays_at_rest_whatever_the_sliders() -> void:
	await _open()
	for at_end: int in [0, -1, 1]:
		for id: String in _creator.slider_controls:
			var control: HSlider = _creator.slider_controls[id]
			control.value = control.max_value if at_end > 0 else control.min_value if at_end < 0 else control.value
		var moved := 0
		var start := Time.get_ticks_msec()
		while Time.get_ticks_msec() - start < 500:
			await wait_process_frames(1)
			for shape in CharacterFace.SHAPES:
				moved += int(_model_shape(ExpressionBake.SHAPE_PREFIX + shape) != 0.0)
			moved += int(CharacterFace.of(_creator.model).get_eyes() != Vector2.ZERO)
		assert_eq(moved, 0, "sliders at %d" % at_end)


## #110: at the face close-up, after each change that reshapes the body,
## the top of the head and the chin are in view on every frame, not only
## once the camera has caught up.
func test_the_face_close_up_keeps_the_whole_head_in_view_when_the_body_changes() -> void:
	await _open(4)
	_creator.set_zoom(1.0, true)
	await wait_process_frames(1)
	var changes: Array[Callable] = [
		func() -> void: _creator.set_slider("height", -1.0),
		func() -> void: _creator.set_slider("height", 1.0),
		func() -> void: _creator.set_slider("leg_length", -1.0),
		func() -> void: _creator.set_slider("leg_length", 1.0),
		func() -> void: _creator.set_slider("neck_length", -1.0),
		func() -> void: _creator.set_slider("neck_length", 1.0),
		func() -> void: _creator.set_slider("head_size", 0.85),
		func() -> void: _creator.set_slider("head_size", 1.2),
		func() -> void: _creator.race_buttons.dwarf.pressed.emit(),
		func() -> void: _creator.race_buttons.elf.pressed.emit(),
		func() -> void: _creator.race_buttons.gnome.pressed.emit(),
		func() -> void: _creator.race_buttons.goblin.pressed.emit(),
		func() -> void: _creator.race_buttons.human.pressed.emit(),
		func() -> void: _creator.randomize_all_button.pressed.emit(),
	]
	for i in changes.size():
		changes[i].call()
		for frame in 6:
			if frame > 0:
				await wait_process_frames(1)
			var head := _head_world()
			var head_size := CharacterAppearance.head_size_of(_creator.model)
			var top := head + Vector3.UP * CharacterCreator.HEAD_TOP_ABOVE_BONE * head_size
			var chin := head - Vector3.UP * CharacterCreator.HEAD_TOP_ABOVE_BONE * 0.5 * head_size
			for point: Vector3 in [top, chin]:
				var at := _on_screen(point)
				var width := _creator.camera.get_viewport().get_visible_rect().size.aspect()
				assert_true(at.y > 0.0 and at.y < 1.0 and at.x > 0.0 and at.x < width and _creator.camera.is_position_in_frustum(point),
					"change %d, frame %d: %s at %s in view" % [i, frame, "top" if point == top else "chin", at])


func test_the_light_presets_move_the_sun() -> void:
	await _open()
	var sun: DirectionalLight3D = _creator.find_child("Sun", true, false)
	var day := sun.global_basis.z
	_creator.light_buttons.Evening.pressed.emit()
	assert_eq(_creator.light, "Evening")
	assert_true(_creator.light_buttons.Evening.button_pressed)
	assert_false(_creator.light_buttons.Day.button_pressed)
	assert_lt(sun.global_basis.z.y, day.y, "the evening sun is lower")
	assert_gt(sun.global_basis.z.y, 0.0, "but still up")


func test_confirm_needs_a_name_then_starts_a_session_with_the_character() -> void:
	await _open(9)
	assert_true(_creator.confirm_button.disabled, "no name, no Confirm")
	assert_eq(_creator.window.get_footer_note().text, CharacterCreator.NO_NAME)
	assert_false(_creator.confirm())
	assert_eq(_started, 0)
	assert_false(_saves.session_active)

	_creator.set_race("elf")
	_creator.randomize_group()
	await _type("  Wren Ashdown ")
	assert_false(_creator.confirm_button.disabled)
	assert_false(_creator.window.get_footer_note().visible)
	watch_signals(_creator)
	_creator.confirm_button.pressed.emit()
	assert_signal_emitted(_creator, "confirmed")
	assert_eq(_started, 1, "the game starts")
	assert_true(_saves.session_active, "in a game session")
	var start := _creator.start_state()
	assert_eq(start.player, {"name": "Wren Ashdown"}, "the name, trimmed")
	assert_eq(start.appearance, _creator.appearance.to_dict())
	assert_eq(start.equipment.slots.under_bottom.id, UnderwearSets.find(UnderwearSets.usual("elf")).bottom, "the drawers")
	# A system that registers now (the village's player) gets the start.
	var got := {}
	_saves.register_section("appearance", func() -> Dictionary: return {}, func(data: Dictionary) -> void: got.merge(data))
	_saves.unregister_section("appearance")
	assert_eq(got, _creator.appearance.to_dict())


func test_back_creates_nothing_and_leaves_the_save_untouched() -> void:
	_saves.register_section("probe", func() -> Dictionary: return {"kept": true}, func(_d: Dictionary) -> void: pass)
	assert_eq(_saves.save_game(), OK)
	_saves.unregister_section("probe")
	var files := {}
	for file in ["meta.json", "world.json"]:
		files[file] = FileAccess.get_file_as_string(_saves.slot_path().path_join(file))

	await _open()
	_creator.name_edit.text = "Nobody"
	_creator.randomize_group()
	watch_signals(_creator)
	_creator.back_button.pressed.emit()
	assert_signal_emitted(_creator, "backed_out")
	assert_eq(_backed, 1, "back to the main menu")
	assert_eq(_started, 0, "no game")
	assert_false(_saves.session_active, "no session")
	for file: String in files:
		assert_eq(FileAccess.get_file_as_string(_saves.slot_path().path_join(file)), files[file], "%s untouched" % file)
	var got := []
	_saves.register_section("appearance", func() -> Dictionary: return {}, func(data: Dictionary) -> void: got.append(data))
	_saves.unregister_section("appearance")
	assert_eq(got, [], "nothing waits for the village")


func test_the_close_knob_goes_back_too() -> void:
	await _open()
	_creator.window.get_close_button().pressed.emit()
	assert_eq(_backed, 1)
	assert_eq(_started, 0)


# --- The layout (#108) ------------------------------------------------------------

## The viewport sizes the window must fit after the creator has opened: the
## default, the owner's maximised laptop window (about 1920x1110), 16:10, 4:3
## and a short wide one.
const FIT_SIZES: Array[Vector2i] = [
	Vector2i(1920, 1080), Vector2i(1920, 1110), Vector2i(1920, 1200), Vector2i(1440, 1080), Vector2i(2560, 1080),
]


func test_the_window_fits_every_viewport_on_every_tab_after_a_resize() -> void:
	await _check_fits(false)


func test_the_window_fits_with_reduced_motion_too() -> void:
	await _check_fits(true)


## Opens the creator in a viewport of its own, as the main menu does (a new
## scene whose window opens in _ready, before the layout settles), lets
## the window's opening motion end, then resizes the viewport through
## [constant FIT_SIZES]: on every tab, the window keeps its space-6 margin
## inside the viewport and the Confirm button lies inside the window.
func _check_fits(reduced: bool) -> void:
	var saved_motion: Variant = ProjectSettings.get_setting(UiMotion.REDUCE_MOTION_SETTING, false)
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, reduced)
	var holder := SubViewportContainer.new()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1920, 1080)
	holder.add_child(viewport)
	add_child_autofree(holder)
	_creator = SCENE.instantiate()
	_creator.back_handler = func() -> void: _backed += 1
	viewport.add_child(_creator)
	await wait_seconds(UiMotion.WINDOW_OPEN_SEC + 0.1)
	ProjectSettings.set_setting(UiMotion.REDUCE_MOTION_SETTING, saved_motion)
	var margin := float(UiTokens.SPACE_6)
	for size in FIT_SIZES:
		viewport.size = size
		for tab in CharacterCreator.TAB_TITLES.size():
			_creator.tabs.select(tab)
			await wait_process_frames(2)
			var what := "%s tab at %dx%d%s" % [CharacterCreator.TAB_TITLES[tab], size.x, size.y, " (reduced motion)" if reduced else ""]
			var bounds := Rect2(Vector2.ZERO, Vector2(size)).grow(-margin)
			var window_rect := _creator.window.get_global_rect()
			assert_true(bounds.encloses(window_rect), "%s: the window %s lies within %s" % [what, window_rect, bounds])
			var confirm_rect := _creator.confirm_button.get_global_rect()
			assert_true(_creator.confirm_button.is_visible_in_tree(), "%s: Confirm shows" % what)
			assert_true(window_rect.encloses(confirm_rect), "%s: Confirm %s lies inside the window" % [what, confirm_rect])
