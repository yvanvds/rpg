extends GutTest
## Whether a body has a bust (CharacterBust; docs/design/gear.md, "Underwear"; #373): measured on the body as its
## sliders shape it, with the limit in data/characters/bust.json.


func _looks(race: String, sliders := {}) -> CharacterAppearance:
	var looks := CharacterAppearance.preset(race)
	for id: String in sliders:
		assert_eq(looks.set_value(id, sliders[id]), "")
	return looks


func _depth(race: String, sliders := {}) -> float:
	return CharacterBust.depth(_looks(race, sliders).shape_weights())


func test_the_limit_and_the_margin_are_settings() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CharacterBust.SETTINGS_PATH))
	assert_almost_eq(CharacterBust.limit(), data.limit_mm / 1000.0, 0.000001)
	assert_between(data.limit_mm, 5.0, 40.0)
	assert_between(data.margin_mm, 0.1, 2.0)


func test_the_depth_is_that_of_the_shaped_body() -> void:
	var model: Node3D = autofree(load(CharacterAnimations.BASE_BODY_SCENE).instantiate())
	add_child(model)
	var body: MeshInstance3D = model.find_child("Body", true, false)
	var unshaped: PackedVector3Array = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var at := []
	for place: Vector3 in [CharacterBust.FULLEST, CharacterBust.ABOVE, CharacterBust.BELOW]:
		var nearest := 0
		for i in unshaped.size():
			if unshaped[i].distance_to(place) < unshaped[nearest].distance_to(place):
				nearest = i
		assert_lt(unshaped[nearest].distance_to(place), 0.004, "there is skin at %s" % place)
		at.append(nearest)
	var rng := RandomNumberGenerator.new()
	rng.seed = 373
	for race: String in ["human", "dwarf"]:
		var looks := CharacterAppearance.random(rng, race)
		looks.apply(model)
		var shaped: PackedVector3Array = body.bake_mesh_from_current_blend_shape_mix().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		assert_almost_eq(CharacterBust.depth(looks.shape_weights()),
				shaped[at[0]].z - (shaped[at[1]].z + shaped[at[2]].z) / 2.0, 0.0002, race)


func test_it_follows_the_shape_and_no_slider_alone() -> void:
	for race: String in ["human", "elf", "dwarf"]:
		assert_true(CharacterBust.has_bust(_looks(race, {"masculinity": -1.0})), "%s, feminine" % race)
		assert_false(CharacterBust.has_bust(_looks(race, {"masculinity": 1.0})), "%s, masculine" % race)
		assert_false(CharacterBust.has_bust(_looks(race, {"masculinity": 0.0, "chest": -1.0})), "%s, with the least chest" % race)
		assert_gt(_depth(race, {"chest": 0.0}), _depth(race, {"chest": -0.5}), "%s: Chest counts" % race)
		assert_ne(_depth(race, {"weight": -0.4}), _depth(race, {"weight": 0.0}), "%s: Weight counts" % race)
	assert_false(CharacterBust.has_bust(_looks("human", {"masculinity": 1.0, "chest": 1.0, "muscle": 1.0})),
			"strong chest muscles are no bust")


func test_a_beard_plays_no_part() -> void:
	for masculinity: float in [-0.6, 0.9]:
		var looks := _looks("dwarf", {"masculinity": masculinity})
		var had := CharacterBust.has_bust(looks)
		looks.beard = "beard_full"
		looks.set_value("body_hair_chest", 1.0)
		assert_eq(CharacterBust.has_bust(looks), had)


func test_it_holds_still_round_the_limit_while_a_slider_is_dragged() -> void:
	# The value at which the body gets a bust.
	var looks := _looks("human")
	var low := -1.0
	var high := 1.0
	for halving in 20:
		looks.set_value("masculinity", (low + high) / 2.0)
		if CharacterBust.has_bust(looks):
			low = (low + high) / 2.0
		else:
			high = (low + high) / 2.0
	for had: bool in [true, false]:
		for tremble: float in [-0.01, 0.01]:
			looks.set_value("masculinity", low + tremble)
			assert_eq(CharacterBust.still_has_bust(looks, had), had)
	looks.set_value("masculinity", low + 0.1)
	assert_false(CharacterBust.still_has_bust(looks, true), "further on it goes")
	looks.set_value("masculinity", low - 0.1)
	assert_true(CharacterBust.still_has_bust(looks, false), "and comes")
