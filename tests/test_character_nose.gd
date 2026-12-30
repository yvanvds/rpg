extends GutTest
## The end of a nose stays out of the upper lip and the open mouth (CharacterNose; docs/design/player-character.md,
## "Faces that move"; #345).

## The sliders of a face on which it went through the lip: a long nose that points down but is flat, over a high mouth.
const LONG_AND_FLAT := {"nose_length": 1.0, "nose_bridge": 1.0, "nose_tip": -1.0, "nose_depth": -1.0, "mouth_height": 1.0}
## What of the unshaped skin is the end of the nose, and what is the edge of the upper lip, in the mesh's space.
const NOSE := AABB(Vector3(-0.007, 1.628, 0.160), Vector3(0.014, 0.014, 0.012))
const LIP := AABB(Vector3(-0.007, 1.6035, 0.158), Vector3(0.014, 0.004, 0.006))


func _weights(sliders: Dictionary, race := "human") -> Dictionary:
	var looks := CharacterAppearance.preset(race)
	for id: String in sliders:
		assert_eq(looks.set_value(id, sliders[id]), "")
	return looks.shape_weights()


func test_the_end_of_the_nose_does_not_come_out_under_the_lip_of_an_open_mouth() -> void:
	var model: Node3D = add_child_autofree(load(CharacterAnimations.BASE_BODY_SCENE).instantiate())
	var body: MeshInstance3D = model.find_child("Body", true, false)
	var unshaped: PackedVector3Array = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var nose: Array[int] = []
	var lip: Array[int] = []
	for i in unshaped.size():
		if NOSE.has_point(unshaped[i]):
			nose.append(i)
		elif LIP.has_point(unshaped[i]):
			lip.append(i)
	assert_gt(nose.size(), 5)
	assert_gt(lip.size(), 2)
	for race: String in ["human", "dwarf"]:
		var looks := CharacterAppearance.preset(race)
		for id: String in LONG_AND_FLAT:
			assert_eq(looks.set_value(id, LONG_AND_FLAT[id]), "")
		looks.apply(model)
		CharacterFace.of(model).set_shapes({&"mouth_open": 1.0})
		var shaped: PackedVector3Array = body.bake_mesh_from_current_blend_shape_mix().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var lowest := nose.map(func(i: int) -> float: return shaped[i].y).min() as float
		var edge := lip.map(func(i: int) -> float: return shaped[i].y).min() as float
		assert_gt(lowest, edge, "%s: the nose is over the edge of the lip" % race)


func test_a_nose_with_room_keeps_its_sliders() -> void:
	for race: String in ["human", "elf", "dwarf", "gnome", "goblin"]:
		var preset := CharacterAppearance.preset(race)
		var weights := preset.shape_weights()
		assert_almost_eq(weights.get("nose_tip_neg", 0.0) as float, maxf(-preset.get_value("nose_tip"), 0.0), 1e-6, race)
		assert_almost_eq(weights.get("nose_length_pos", 0.0) as float, maxf(preset.get_value("nose_length"), 0.0), 1e-6, race)
	assert_eq(_weights({"nose_tip": -1.0, "nose_length": 1.0}).nose_tip_neg, 1.0, "a long hooked nose")
	var far := LONG_AND_FLAT.duplicate()
	far.nose_depth = 1.0
	assert_eq(_weights(far).nose_tip_neg, 1.0, "one that hangs before the lip")


func test_the_tip_gives_way_before_the_length_and_never_jumps() -> void:
	var held := _weights(LONG_AND_FLAT)
	assert_lt(held.nose_tip_neg, 0.9)
	assert_eq(held.nose_length_pos, 1.0)
	var sliders := LONG_AND_FLAT.duplicate()
	for id: String in ["nose_tip", "nose_depth", "mouth_height"]:
		var before := -1.0
		for step in 41:
			sliders[id] = -1.0 + step * 0.05
			var weight: float = _weights(sliders).get("nose_tip_neg", 0.0)
			if before >= 0.0:
				assert_lt(absf(weight - before), 0.15, "%s at %.2f" % [id, sliders[id]])
			before = weight
		sliders[id] = LONG_AND_FLAT[id]


func test_a_nose_too_long_without_its_tip_gets_shorter() -> void:
	var weights := {"nose_tip_neg": 1.0, "nose_length_pos": 1.0, "mouth_height_pos": 2.0, "nose_bridge_pos": 1.0, "nose_depth_neg": 1.0}
	CharacterNose.hold_up(weights)
	assert_eq(weights.nose_tip_neg, 0.0)
	assert_between(weights.nose_length_pos, 0.0, 0.99)
	var bare := {"mouth_height_pos": 5.0}
	CharacterNose.hold_up(bare)
	assert_eq(bare, {"mouth_height_pos": 5.0}, "nothing else gives way")
