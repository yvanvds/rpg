extends GutTest
## CharacterFace and ExpressionBake (#285; docs/design/player-character.md, "Faces that
## move"): every expression shape moves the body and what follows it (lashes, brows, the
## mouth, a beard), blend-shaped live or baked, on top of the sliders; a blink closes any
## face's eyes; the eyes turn; the mouth's inside is drawn only when it can be seen.
## (test_gaze_village.gd moves the face of an NPC of the village.)

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const BEARD := "beard_goatee"
## Shape -> what follows it, beside the skin ("beard" is the worn one's most detailed mesh).
const FOLLOWERS := {
	&"blink_l": ["Eyelashes"], &"blink_r": ["Eyelashes"], &"lids_narrow": ["Eyelashes"], &"lids_wide": ["Eyelashes"],
	&"brow_up_l": ["Eyebrows"], &"brow_up_r": ["Eyebrows"], &"brow_down": ["Eyebrows"],
	&"brow_worry": ["Eyebrows"], &"brow_anger": ["Eyebrows"],
	&"smile": ["beard"], &"frown": ["beard"], &"mouth_open": ["beard", "Mouth"], &"lips_press": ["beard"],
	&"lips_part": ["beard"], &"lips_round": ["beard"], &"lips_wide": ["beard"], &"cheeks_up": [],
	&"nose_wrinkle": [],
}
## How far a shape moves the skin at least, and what follows it, in metres.
const SKIN_MOVES := 0.0025
const FOLLOWER_MOVES := 0.0015
## How close a baked vertex must be to the live one, in metres.
const TOLERANCE := 0.0005

var _model: Node3D
var _face: CharacterFace


func before_each() -> void:
	_model = _character()
	_face = CharacterFace.of(_model)


func _character() -> Node3D:
	var model: Node3D = BASE_BODY.instantiate()
	add_child_autofree(model)
	return model


## A look with every slider at one of its ends, and a beard.
func _extreme(seed_value: int, beard := BEARD) -> CharacterAppearance:
	var looks := CharacterAppearance.preset("human")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for slider in looks.definitions.sliders:
		if looks.races.applies(looks.race, slider.id):
			looks.sliders[slider.id] = looks.races.slider_range(looks.race, slider.id)[rng.randi_range(0, 1)]
	looks.beard = beard
	return looks


func _mesh(part: String, model: Node3D = _model) -> MeshInstance3D:
	return CharacterHair.style_mesh(model, "beard") if part == "beard" else model.find_child(part, true, false)


## [param mesh]'s vertices with its blend shapes as they are set.
func _vertices(mesh: MeshInstance3D) -> PackedVector3Array:
	return mesh.bake_mesh_from_current_blend_shape_mix().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


func _furthest(from: PackedVector3Array, to: PackedVector3Array) -> float:
	assert_eq(from.size(), to.size())
	var most := 0.0
	for i in mini(from.size(), to.size()):
		most = maxf(most, from[i].distance_to(to[i]))
	return most


func _assert_every_shape_moves(skin: String) -> void:
	var at_rest := {}
	for part: String in [skin, "Eyelashes", "Eyebrows", "Mouth", "beard"]:
		at_rest[part] = _vertices(_mesh(part))
	for shape in CharacterFace.SHAPES:
		_face.set_shapes({shape: 1.0})
		assert_eq(_face.get_shape(shape), 1.0)
		assert_gt(_furthest(at_rest[skin], _vertices(_mesh(skin))), SKIN_MOVES, "%s moves the skin" % shape)
		for part: String in FOLLOWERS[shape]:
			assert_gt(_furthest(at_rest[part], _vertices(_mesh(part))), FOLLOWER_MOVES, "%s moves the %s" % [shape, part])
	_face.set_shapes({})
	for part: String in at_rest:
		assert_eq(_furthest(at_rest[part], _vertices(_mesh(part))), 0.0, "%s goes back to rest" % part)


func test_every_shape_moves_the_skin_and_what_follows_it() -> void:
	assert_eq(FOLLOWERS.keys(), CharacterFace.SHAPES as Array)
	_extreme(3).apply(_model)
	_assert_every_shape_moves("Body")


func test_every_shape_moves_a_baked_character_too() -> void:
	assert_true(_extreme(3).bake(_model))
	_assert_every_shape_moves("Face")


func test_the_shapes_add_to_the_sliders() -> void:
	# The same expression moves the face as far, whatever the sliders have made of it.
	var moved: Array[PackedVector3Array] = []
	for looks: CharacterAppearance in [CharacterAppearance.preset("human"), _extreme(8)]:
		looks.apply(_model)
		_face.set_shapes({})
		var body := _mesh("Body")
		var before := _vertices(body)
		_face.set_shapes({&"smile": 1.0, &"brow_anger": 0.5})
		var after := _vertices(body)
		for i in after.size():
			after[i] -= before[i]
		moved.append(after)
		var weights := CharacterAppearance.applied_weights(Gaze.skeleton_of(_model))
		for shape: String in weights:
			assert_almost_eq(body.get_blend_shape_value(body.find_blend_shape_by_name(shape)), float(weights[shape]),
					0.0001, shape)
	assert_lt(_furthest(moved[0], moved[1]), TOLERANCE)


func test_a_baked_face_moves_as_the_live_one_and_joins_the_body() -> void:
	var looks := _extreme(5)
	looks.skin_color = Color.html("#c99a74")
	var live := _character()
	looks.apply(live)
	looks.bake(_model)
	var source := ExpressionBake._source(_mesh("Body", live).mesh, true)
	var body := _mesh("Body")
	var skin := _mesh("Face")
	assert_eq(body.mesh.get_blend_shape_count(), 0, "the rest of the body has no shapes")
	assert_eq(skin.get_instance_shader_parameter(&"instance_tint"), looks.skin_color)
	assert_eq(skin.mesh.surface_get_material(0), body.mesh.surface_get_material(0))
	assert_eq(skin.skin, body.skin)
	for mood: String in ["angry", "happy", "afraid"]:
		CharacterFace.of(live).set_shapes(CharacterFace.mood(mood))
		_face.set_shapes(CharacterFace.mood(mood))
		var whole := _vertices(_mesh("Body", live))
		var picked := PackedVector3Array()
		for vertex in source.kept:
			picked.append(whole[vertex])
		assert_lt(_furthest(picked, _vertices(skin)), TOLERANCE, mood)
		for part: String in ["Eyelashes", "Eyebrows", "Mouth", "beard"]:
			assert_lt(_furthest(_vertices(_mesh(part, live)), _vertices(_mesh(part))), TOLERANCE, "%s, %s" % [mood, part])
	# Every triangle is in one of the two, and no shape moves the cut between them.
	var all: PackedInt32Array = _mesh("Body", live).mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	assert_eq(source.face_indices.size() + source.rest_indices.size(), all.size())
	var elsewhere := {}
	for vertex in source.rest_indices:
		elsewhere[vertex] = true
	for shape in source.names.size():
		assert_false(Array(source.moved[shape]).any(func(vertex: int) -> bool:
			return elsewhere.has(source.kept[vertex])), "%s leaves the cut alone" % source.names[shape])


## How many of the eyes' triangles in their front half show from straight ahead: no
## triangle of [param skin] is in front of their middles.
func _eye_showing(skin: MeshInstance3D) -> int:
	var skin_points := _vertices(skin)
	var faces := PackedVector3Array()
	for index: int in skin.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]:
		faces.append(skin_points[index])
	var surface := GearClipping.surface(faces)
	var eyes: Array = _mesh("Eyes").bake_mesh_from_current_blend_shape_mix().surface_get_arrays(0)
	var points: PackedVector3Array = eyes[Mesh.ARRAY_VERTEX]
	var bounds := AABB(points[0], Vector3.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	var showing := 0
	var triangles: PackedInt32Array = eyes[Mesh.ARRAY_INDEX]
	for i in range(0, triangles.size(), 3):
		var middle := (points[triangles[i]] + points[triangles[i + 1]] + points[triangles[i + 2]]) / 3.0
		if middle.z > bounds.get_center().z:
			showing += int(GearClipping.cross(surface, middle, middle + Vector3.BACK * 0.1).is_empty())
	return showing


func test_a_blink_closes_the_eyes_of_any_face_in_any_mood() -> void:
	for seed_value: int in [3, 8, 21]:
		_extreme(seed_value, "").apply(_model)
		_face.set_shapes({})
		_face.turn_eyes(Vector2.ZERO)
		assert_gt(_eye_showing(_mesh("Body")), 4, "open, the eyes show")
		for mood: String in ["neutral", "annoyed", "afraid"]:
			_face.set_shapes(CharacterFace.mood(mood))
			for shape in CharacterFace.BLINKS:
				_face.set_shape(shape, 1.0)
			assert_eq(_eye_showing(_mesh("Body")), 0, "closed, nothing of them does (%d, %s)" % [seed_value, mood])


func test_the_eyes_turn_with_their_lids_and_no_further_than_they_can() -> void:
	CharacterAppearance.preset("dwarf").apply(_model)
	var skeleton := Gaze.skeleton_of(_model)
	var ahead: Array[Basis] = []
	for bone in CharacterFace.EYE_BONES:
		ahead.append(skeleton.get_bone_global_pose(skeleton.find_bone(bone)).basis)
	var lashes := _vertices(_mesh("Eyelashes"))
	for angles: Vector2 in [Vector2(0.4, 0.0), Vector2(-0.3, 0.2), Vector2(0.0, -0.3)]:
		_face.turn_eyes(angles)
		assert_eq(_face.get_eyes(), angles)
		for i in 2:
			var bone := skeleton.find_bone(CharacterFace.EYE_BONES[i])
			var way := skeleton.get_bone_global_pose(bone).basis * ahead[i].inverse() * Vector3.BACK
			assert_lt(Gaze.angles_of(way).distance_to(angles), 0.01, "%s looks there" % CharacterFace.EYE_BONES[i])
	assert_gt(_furthest(lashes, _vertices(_mesh("Eyelashes"))), 0.001, "the lids go down with them")
	_face.turn_eyes(Vector2(3.0, -3.0))
	assert_eq(_face.get_eyes(), Vector2(CharacterFace.MAX_YAW, -CharacterFace.MAX_DOWN))
	_face.turn_eyes(Vector2.ZERO)
	assert_eq(_furthest(lashes, _vertices(_mesh("Eyelashes"))), 0.0)


func test_the_eyes_stay_in_the_head_that_the_sliders_shape() -> void:
	# At rest their bones place them just as the head's places the skin around them.
	_extreme(8, "").apply(_model)
	var head := _placed(_mesh("Body").skin, &"Head")
	for bone in CharacterFace.EYE_BONES:
		var eye := _placed(_mesh("Eyes").skin, bone)
		assert_lt(eye.origin.distance_to(head.origin), 0.0001, bone)
		assert_true(eye.basis.is_equal_approx(head.basis), bone)


## Where [param bone] at rest puts a mesh with [param skin].
func _placed(skin: Skin, bone_name: StringName) -> Transform3D:
	var skeleton := Gaze.skeleton_of(_model)
	var bone := skeleton.find_bone(bone_name)
	for bind in skin.get_bind_count():
		if CharacterAppearance._bind_bone(skeleton, skin, bind) == bone:
			return skeleton.get_bone_global_rest(bone) * skin.get_bind_pose(bind)
	fail_test("no bind for %s" % bone_name)
	return Transform3D()


func test_the_mouth_is_drawn_only_when_it_can_be_seen() -> void:
	var mouth := _mesh("Mouth")
	CharacterAppearance.preset("human").apply(_model)
	assert_false(mouth.visible, "not behind closed lips")
	_face.set_shapes({&"blink_l": 1.0})
	assert_false(mouth.visible)
	_face.set_shape(&"mouth_open", 0.5)
	assert_true(mouth.visible)
	CharacterGear.wear(_model, GearPiece.find("full_helm"))
	assert_false(mouth.visible, "nor behind a visor")
	CharacterGear.take_off(_model, "head")
	assert_true(mouth.visible)
	_face.set_shapes({})
	assert_false(mouth.visible)


func test_a_beard_and_a_bake_take_the_face_there_is() -> void:
	_face.set_shapes({&"smile": 1.0})
	var looks := CharacterAppearance.preset("human")
	looks.beard = BEARD
	looks.apply(_model)
	var smiling := _vertices(_mesh("beard"))
	_face.set_shapes({})
	assert_gt(_furthest(smiling, _vertices(_mesh("beard"))), FOLLOWER_MOVES)
	_face.set_shapes({&"smile": 1.0})
	looks.bake(_model)
	assert_eq(CharacterFace.of(_model), _face, "the same face")
	assert_lt(_furthest(smiling, _vertices(_mesh("beard"))), TOLERANCE)


func test_there_is_a_face_for_every_mood() -> void:
	assert_eq(CharacterFace.MOODS.keys(), NpcBrain.MOODS as Array)
	for mood: String in CharacterFace.MOODS:
		for shape: StringName in CharacterFace.MOODS[mood]:
			assert_has(CharacterFace.SHAPES, shape)
	assert_eq(CharacterFace.mood("neutral"), {})
	assert_eq(CharacterFace.mood("no such mood"), {})
	assert_almost_eq(CharacterFace.mood("sad", 0.5)[&"brow_worry"], 0.5 * CharacterFace.MOODS.sad[&"brow_worry"], 0.0001)


func test_the_shapes_are_the_meshes() -> void:
	var made: Array[String] = []
	var body: ArrayMesh = _mesh("Body").mesh
	for index in body.get_blend_shape_count():
		if ExpressionBake.is_expression(body.get_blend_shape_name(index)):
			made.append(String(body.get_blend_shape_name(index)).trim_prefix(ExpressionBake.SHAPE_PREFIX))
	assert_eq(made, Array(CharacterFace.SHAPES.map(func(shape: StringName) -> String: return shape), TYPE_STRING, "", null))
	_face.set_shape(&"no_such_shape", 1.0)
	assert_push_error("unknown shape")


func test_a_kaykit_model_has_no_face() -> void:
	var kaykit: Node3D = load(NpcBody.kaykit_path({"model": "Rogue"})).instantiate()
	add_child_autofree(kaykit)
	assert_null(CharacterFace.of(kaykit))
