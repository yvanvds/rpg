extends GutTest
## CharacterAppearance (scripts/characters/character_appearance.gd;
## docs/design/player-character.md): it round-trips through
## to_dict/from_dict and refuses bad input with a reason; apply() sets the
## blend shapes, the joints, the head size, the skin colour and the eye
## colour (#46); bake() gives one plain skinned mesh per part that matches
## the live blend-shaped one, keeps the colours, still animates, and keeps
## the feet on the ground. The eyes' material colours only the irises.

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
## How close a baked vertex must be to the live blend-shaped one, in metres.
const BAKE_TOLERANCE := 0.0005
const EYE_SHADER := "res://scenes/characters/painterly_eye.gdshader"

var _model: Node3D


func before_each() -> void:
	_model = BASE_BODY.instantiate()
	add_child_autofree(_model)


func _skeleton(model: Node3D = _model) -> Skeleton3D:
	return model.find_children("*", "Skeleton3D", true, false)[0]


func _mesh(part: String, model: Node3D = _model) -> MeshInstance3D:
	return model.find_child(part, true, false)


func _random(seed_value: int) -> CharacterAppearance:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return CharacterAppearance.random(rng)


func _valid_dict() -> Dictionary:
	return {"race": "human", "sliders": {"height": 0.5, "nose_width": -1}, "skin_color": "#c99a74",
			"eye_color": "#4f7a9a", "hair": ""}


func test_round_trips_through_to_dict_and_from_dict() -> void:
	var looks := _random(7)
	looks.hair = "hair_low_ponytail"
	looks.beard = "beard_spade"
	var saved := looks.to_dict()
	var again := CharacterAppearance.from_dict(saved)
	assert_not_null(again)
	if again == null:
		return
	assert_eq(again.to_dict(), saved)
	# Through JSON, as a save file stores it (Godot's JSON parser can be one
	# bit off in the last place).
	var from_json := CharacterAppearance.from_dict(JSON.parse_string(JSON.stringify(saved, "", true, true)))
	assert_eq(from_json.to_dict().sliders.keys(), saved.sliders.keys())
	for id: String in saved.sliders:
		assert_almost_eq(from_json.get_value(id), saved.sliders[id], 0.000001, id)
	assert_eq(from_json.to_dict().skin_color, saved.skin_color)
	assert_eq(again.race, "human")
	assert_almost_eq(again.get_value("jaw_width"), looks.get_value("jaw_width"), 0.000001)
	assert_eq(again.hair, "hair_low_ponytail")
	assert_eq(again.beard, "beard_spade")
	assert_eq(CharacterAppearance.from_dict(_valid_dict()).beard, "", "a look saved without a beard has none")


func test_the_hair_colour_round_trips_and_defaults_when_left_out() -> void:
	var looks := CharacterAppearance.new()
	looks.set_color("hair", Color.html("#a8542c"))
	var saved := looks.to_dict()
	assert_eq(saved.hair_color, "#a8542c")
	assert_eq(CharacterAppearance.from_dict(saved).hair_color, Color.html("#a8542c"))
	assert_eq(CharacterAppearance.from_dict(_valid_dict()).hair_color, Color.html(CharacterAppearance.DEFAULT_HAIR_COLOR),
			"a look saved without one gets the default")
	assert_string_contains(CharacterAppearance.dict_problem(_with("hair_color", "auburn")), "\"hair_color\" must be a colour")


func test_body_hair_has_the_colour_of_the_hair_until_it_gets_its_own() -> void:
	var looks := CharacterAppearance.new()
	looks.set_color("hair", Color.html("#a8542c"))
	assert_eq(looks.get_color("body_hair"), looks.hair_color)
	assert_eq(looks.to_dict().body_hair_color, "")
	assert_eq(CharacterAppearance.from_dict(looks.to_dict()).get_color("body_hair"), looks.hair_color)
	looks.set_color("body_hair", Color.html("#8c8782"))
	looks.set_color("hair", Color.html("#1e1915"))
	assert_eq(looks.to_dict().body_hair_color, "#8c8782")
	var again := CharacterAppearance.from_dict(looks.to_dict())
	assert_eq(again.get_color("body_hair"), Color.html("#8c8782"), "its own, also after loading")
	assert_eq(again.to_dict(), looks.to_dict())
	again.reset_colors()
	assert_eq(again.to_dict().body_hair_color, "")
	assert_eq(CharacterAppearance.from_dict(_valid_dict()).to_dict().body_hair_color, "", "a look saved without one")
	assert_string_contains(CharacterAppearance.dict_problem(_with("body_hair_color", "grey")), "\"body_hair_color\" must be")


## Everyone with every scar would be no one's idea of random (#360).
func test_random_gives_some_people_some_marks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 360
	var scars := 0
	var hairy := 0
	var old := 0
	for i in 200:
		var looks := CharacterAppearance.random(rng)
		for scar in CharacterSkin.SCARS:
			scars += int(looks.get_value(scar) > 0.0)
		hairy += int(looks.get_value("body_hair_arms") > 0.0)
		old += int(looks.get_value("age") > 0.5)
	assert_between(scars / 200.0, 0.5, 1.4, "scars a head")
	assert_between(hairy, 60, 140)
	assert_between(old, 10, 70, "most are not old")


func test_set_color_keeps_what_a_save_keeps() -> void:
	var looks := CharacterAppearance.new()
	var odd := Color(0.123456, 0.654321, 0.333333)
	looks.set_color("skin", odd)
	assert_eq(looks.skin_color, Color.html(odd.to_html(false)), "8 bits a channel")
	assert_eq(CharacterAppearance.from_dict(looks.to_dict()).skin_color, looks.skin_color, "so a load gives it back exactly")
	looks.set_color("eye", odd)
	assert_eq(looks.get_color("eye"), looks.eye_color)
	assert_eq(CharacterAppearance.swatches("hair").size(), CharacterAppearance.HAIR_COLORS.size())
	assert_eq(CharacterAppearance.swatches("skin")[0], Color.html(CharacterAppearance.SKIN_RANGE[0]))


func test_randomize_and_reset_work_on_one_group_or_all() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var looks := CharacterAppearance.preset("dwarf")
	assert_true(looks.is_preset())
	looks.randomize_sliders(rng, "face")
	assert_false(looks.is_preset())
	for slider in looks.definitions.sliders:
		var span := looks.races.slider_range("dwarf", slider.id)
		assert_between(looks.get_value(slider.id), span[0], span[1], slider.id)
		if not String(slider.group).begins_with("face"):
			assert_eq(looks.get_value(slider.id), looks.races.preset_value("dwarf", slider.id), "%s is not a face slider" % slider.id)
	assert_false(looks.to_dict().sliders.has("elf_ear_length"), "only the dwarf's sliders")
	looks.reset_sliders("face/nose")
	for slider in looks.definitions.in_group("face/nose"):
		assert_eq(looks.get_value(slider.id), looks.races.preset_value("dwarf", slider.id))
	looks.reset_sliders()
	assert_true(looks.is_preset())
	assert_eq(looks.to_dict().sliders, CharacterAppearance.preset("dwarf").to_dict().sliders)
	looks.randomize_colors(rng)
	looks.reset_colors()
	assert_eq(looks.to_dict(), CharacterAppearance.preset("dwarf").to_dict())
	var bearded := 0
	for i in 20:
		looks.randomize_hair(rng)
		assert_true(HairStyle.exists(looks.hair, "hair"), "a random hairstyle: %s" % looks.hair)
		assert_true(looks.beard == "" or HairStyle.exists(looks.beard, "beard"), "a random beard or none: %s" % looks.beard)
		bearded += 1 if looks.beard != "" else 0
	assert_between(bearded, 1, 19, "a beard about half the time")
	looks.reset_hair()
	assert_eq([looks.hair, looks.beard], ["", ""])


func test_a_slider_left_out_is_at_its_default() -> void:
	var looks := CharacterAppearance.from_dict(_valid_dict())
	assert_eq(looks.get_value("height"), 0.5)
	assert_eq(looks.get_value("weight"), 0.0)
	assert_eq(looks.get_value("head_size"), 1.0)


func test_bad_input_is_rejected_with_a_reason() -> void:
	var cases := {
		"unknown slider \"tail_length\"": _with_slider("tail_length", 0.5),
		"slider \"height\" is 1.5, outside -1..1": _with_slider("height", 1.5),
		"slider \"head_size\" is 0.5": _with_slider("head_size", 0.5),
		"\"skin_color\" must be a colour": _with("skin_color", "peach"),
		"\"eye_color\" must be a colour": _with("eye_color", "#12345"),
		"slider \"scar_nose\" is -0.5, outside 0..1": _with_slider("scar_nose", -0.5),
		"unknown race \"troll\"": _with("race", "troll"),
		"must be a number": _with_slider("height", "tall"),
		"\"sliders\" must be an object": _with("sliders", []),
		"\"hair\" must be \"\" or one of": _with("hair", "braids_01"),
		"\"beard\" must be \"\" or one of": _with("beard", "hair_low_ponytail"),
		"\"beard\" must be": _with("beard", 7),
	}
	for reason: String in cases:
		assert_string_contains(CharacterAppearance.dict_problem(cases[reason]), reason)
	assert_eq(CharacterAppearance.dict_problem(_valid_dict()), "")
	assert_null(CharacterAppearance.from_dict(_with_slider("tail_length", 0.5)))
	assert_push_error("unknown slider")


func test_set_value_takes_anything_in_range_and_nothing_outside() -> void:
	var looks := CharacterAppearance.new()
	assert_eq(looks.set_value("nose_length", -1.0), "", "the very end of the range: no guard rails")
	assert_eq(looks.set_value("head_size", 1.2), "")
	assert_string_contains(looks.set_value("nose_length", -1.01), "outside")
	assert_string_contains(looks.set_value("wings", 1.0), "unknown slider")
	assert_eq(looks.get_value("nose_length"), -1.0, "a refused value changes nothing")


func test_apply_sets_the_blend_shapes_head_size_and_skin() -> void:
	var looks := CharacterAppearance.new()
	looks.set_value("nose_width", -0.6)
	looks.set_value("height", 0.3)
	looks.set_value("head_size", 1.15)
	looks.skin_color = Color.html("#8d5f3e")
	assert_true(looks.apply(_model))
	for part in ["Body", "Eyes"]:
		var mesh := _mesh(part)
		assert_almost_eq(mesh.get_blend_shape_value(mesh.find_blend_shape_by_name("nose_width_neg")), 0.6, 0.0001)
		assert_eq(mesh.get_blend_shape_value(mesh.find_blend_shape_by_name("nose_width_pos")), 0.0)
		assert_almost_eq(mesh.get_blend_shape_value(mesh.find_blend_shape_by_name("height_pos")), 0.3, 0.0001)
	var skeleton := _skeleton()
	assert_almost_eq(skeleton.get_bone_pose_scale(skeleton.find_bone("Head")), Vector3.ONE * 1.15, Vector3.ONE * 0.0001)
	assert_eq(_mesh("Body").get_instance_shader_parameter(&"instance_tint"), looks.skin_color)


func test_apply_sets_the_eye_colour_on_the_eyes_alone() -> void:
	var looks := CharacterAppearance.new()
	looks.eye_color = Color.html("#4f7a9a")
	looks.skin_color = Color.html("#8d5f3e")
	assert_true(looks.apply(_model))
	assert_eq(_mesh("Eyes").get_instance_shader_parameter(&"eye_color"), looks.eye_color)
	for part in ["Body", "Eyebrows", "Eyelashes"]:
		assert_null(_mesh(part).get_instance_shader_parameter(&"eye_color"), "%s has no eye colour" % part)
	assert_eq(_mesh("Eyes").get_instance_shader_parameter(&"instance_tint"), Color.WHITE,
			"the skin colour does not tint the whites")
	looks.eye_color = Color.html("#5d7f4a")
	looks.apply(_model)
	assert_eq(_mesh("Eyes").get_instance_shader_parameter(&"eye_color"), looks.eye_color, "a new apply recolours")


func test_the_eye_material_colours_the_irises_through_a_mask() -> void:
	var material := _mesh("Eyes").get_active_material(0) as ShaderMaterial
	assert_not_null(material, "the eyes have a ShaderMaterial")
	if material == null:
		return
	assert_eq(material.shader.resource_path, EYE_SHADER)
	assert_eq(material.get_shader_parameter(&"iris_mask").resource_path,
			"res://assets/characters/base_body/eyes_iris_mask.png")
	var mask: Image = material.get_shader_parameter(&"iris_mask").get_image()
	var albedo: Image = material.get_shader_parameter(&"albedo_texture").get_image()
	assert_eq(mask.get_size(), albedo.get_size())
	var iris := 0
	var coloured_iris := 0
	var samples := 0
	for y in range(0, mask.get_height(), 2):
		for x in range(0, mask.get_width(), 2):
			samples += 1
			if mask.get_pixel(x, y).r > 0.9:
				iris += 1
				if albedo.get_pixel(x, y).s > 0.15:
					coloured_iris += 1
	# Two irises on the texture: a few percent of it, not the whites.
	assert_between(iris / float(samples), 0.03, 0.15, "the mask marks the irises (%d of %d)" % [iris, samples])
	assert_eq(coloured_iris, 0, "the irises are grey, so the eye colour alone colours them")
	# The whites around them keep their colour: the mask is black there.
	assert_lt(mask.get_pixel(150, 250).r, 0.05, "a white of the eye is outside the mask")


## The stock base body (no appearance applied) shows the default eye colour.
func test_the_eye_shader_defaults_to_the_default_eye_colour() -> void:
	var code := (load(EYE_SHADER) as Shader).code
	var found := RegEx.create_from_string(
			"instance uniform vec4 eye_color[^=]*= vec4\\(([^,]+),([^,]+),([^,]+),").search(code)
	assert_not_null(found, "the eye shader has an eye_color instance uniform")
	if found == null:
		return
	var expected := Color.html(CharacterAppearance.DEFAULT_EYE_COLOR)
	for channel in 3:
		assert_almost_eq(float(found.get_string(channel + 1)), expected[channel], 0.002, "channel %d" % channel)


func test_the_default_appearance_leaves_the_skeleton_as_it_was() -> void:
	var skeleton := _skeleton()
	var rests: Array[Transform3D] = []
	for bone in skeleton.get_bone_count():
		rests.append(skeleton.get_bone_rest(bone))
	var motion_scale := skeleton.motion_scale
	assert_true(CharacterAppearance.new().apply(_model))
	for bone in skeleton.get_bone_count():
		assert_almost_eq(skeleton.get_bone_rest(bone).origin, rests[bone].origin, Vector3.ONE * 0.0001,
				skeleton.get_bone_name(bone))
	assert_almost_eq(skeleton.motion_scale, motion_scale, 0.0001)


func test_shorter_legs_move_the_knees_and_hips_down() -> void:
	var skeleton := _skeleton()
	var knee := skeleton.find_bone("LeftLowerLeg")
	var hips := skeleton.find_bone("Hips")
	var knee_before := skeleton.get_bone_global_rest(knee).origin
	var hips_before := skeleton.get_bone_global_rest(hips).origin
	var motion_scale := skeleton.motion_scale
	var looks := CharacterAppearance.new()
	looks.set_value("leg_length", -1.0)
	looks.apply(_model)
	var knee_drop := knee_before.y - skeleton.get_bone_global_rest(knee).origin.y
	var hips_drop := hips_before.y - skeleton.get_bone_global_rest(hips).origin.y
	assert_gt(knee_drop, 0.02, "the knee is lower")
	assert_gt(hips_drop, knee_drop, "the hips drop by the thigh and the shin")
	assert_lt(skeleton.motion_scale, motion_scale, "the walk's hip motion scales down with them")
	# Applying again starts from the original skeleton, not from the last apply.
	looks.apply(_model)
	assert_almost_eq(hips_before.y - skeleton.get_bone_global_rest(hips).origin.y, hips_drop, 0.0001)


func test_bake_matches_the_live_mesh_and_drops_the_sliders_blend_shapes() -> void:
	var looks := _random(11)
	looks.apply(_model)
	var expected := {}
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		expected[mesh.name] = _live_vertices(mesh)
	var lods := _lod_count(_mesh("Body").mesh)
	var material := _mesh("Body").mesh.surface_get_material(0)
	assert_true(looks.bake(_model))
	for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		for index in mesh.mesh.get_blend_shape_count():
			assert_true(ExpressionBake.is_expression(mesh.mesh.get_blend_shape_name(index)),
					"%s keeps the expressions only" % mesh.name)
		if mesh.name == ExpressionBake.FACE_MESH:
			continue  # A part of the live Body: test_character_face.gd compares it.
		var baked: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var live: PackedVector3Array = expected[mesh.name]
		assert_eq(baked.size(), live.size())
		var worst := 0.0
		for i in mini(baked.size(), live.size()):
			worst = maxf(worst, baked[i].distance_to(live[i]))
		assert_lt(worst, BAKE_TOLERANCE, "%s: baked within 0.5 mm of live (%.3f mm)" % [mesh.name, worst * 1000.0])
		assert_not_null(mesh.skin, "%s keeps its skin" % mesh.name)
		assert_not_null(mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_BONES], "%s keeps its bone weights" % mesh.name)
	assert_eq(_mesh("Body").mesh.surface_get_material(0), material, "keeps its material")
	assert_eq(_mesh("Body").get_instance_shader_parameter(&"instance_tint"), looks.skin_color, "keeps its skin colour")
	assert_eq(_mesh("Eyes").get_instance_shader_parameter(&"eye_color"), looks.eye_color, "keeps its eye colour")
	assert_eq(_lod_count(_mesh("Body").mesh), lods, "keeps its levels of detail")
	assert_gt(lods, 0)


func test_a_baked_model_still_animates_on_the_skeleton() -> void:
	var looks := _random(3)
	looks.bake(_model)
	var body := _mesh("Body")
	var animation_player := CharacterAnimations.find_player(_model)
	CharacterAnimations.play(animation_player, &"walk")
	animation_player.seek(0.0, true)
	var first := _skinned_vertices(body)
	animation_player.seek(animation_player.current_animation_length * 0.5, true)
	var half := _skinned_vertices(body)
	var moved := 0.0
	for i in first.size():
		moved = maxf(moved, first[i].distance_to(half[i]))
	assert_gt(moved, 0.1, "half a walk cycle later the skinned body has moved (%.2f m)" % moved)
	assert_false(looks.apply(_model), "a baked model cannot be re-shaped")
	assert_push_error("is baked")


func test_the_head_size_survives_the_animation() -> void:
	var looks := CharacterAppearance.new()
	looks.set_value("head_size", 0.9)
	looks.bake(_model)
	var animation_player := CharacterAnimations.find_player(_model)
	CharacterAnimations.play(animation_player, &"walk")
	await wait_process_frames(5)
	var skeleton := _skeleton()
	assert_almost_eq(skeleton.get_bone_pose_scale(skeleton.find_bone("Head")), Vector3.ONE * 0.9, Vector3.ONE * 0.0001)


## The soles stay on the ground through a walk cycle, however long or short
## the legs and the body are, and however big the feet: the lowest skinned
## vertex stays within 1.5 cm of where the base body's does. It is
## measured as the body is drawn: big feet's toes went 3.1 cm into the
## ground at the toe-off of the clip the base body plays as the mannequin
## does (#155), until the skeleton's ToeGround turned them up, and the
## ball of the foot 2.4 cm as the heel rose (#164), until it turned the
## foot up at the ankle.
func test_the_feet_stay_on_the_ground_for_any_body() -> void:
	var base_lowest: float = await _lowest_while_walking(_model)
	for values: Dictionary in [{"leg_length": -1.0, "height": -1.0}, {"leg_length": 1.0, "height": 1.0},
			{"weight": 1.0, "muscle": 1.0, "foot_size": 1.0}]:
		var model: Node3D = BASE_BODY.instantiate()
		add_child_autofree(model)
		var looks := CharacterAppearance.new()
		for id: String in values:
			looks.set_value(id, values[id])
		looks.bake(model)
		var lowest: float = await _lowest_while_walking(model)
		assert_almost_eq(lowest, base_lowest, 0.015, "%s: lowest point %.3f m (base body %.3f m)"
				% [JSON.stringify(values), lowest, base_lowest])


## The vertex positions of [param mesh] with its current blend-shape weights,
## worked out here from the shape arrays: base + sum of weight × (target -
## base), the normalised blend Godot uses.
func _live_vertices(mesh: MeshInstance3D) -> PackedVector3Array:
	var array_mesh: ArrayMesh = mesh.mesh
	var vertices: PackedVector3Array = array_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var base := vertices.duplicate()
	var shapes := array_mesh.surface_get_blend_shape_arrays(0)
	for shape in shapes.size():
		var weight := mesh.get_blend_shape_value(shape)
		if weight == 0.0:
			continue
		var target: PackedVector3Array = shapes[shape][Mesh.ARRAY_VERTEX]
		for i in vertices.size():
			vertices[i] += (target[i] - base[i]) * weight
	return vertices


func _lod_count(mesh: ArrayMesh) -> int:
	return RenderingServer.mesh_get_surface(mesh.get_rid(), 0).get("lods", []).size()


## The lowest point of [param model]'s skinned body over a walk cycle, in
## the model's space, as it is drawn: inside the skeleton's update, with its
## modifiers (ToeGround) in the pose. A skeleton without an active modifier
## may skip the update; its pose is the clip's.
func _lowest_while_walking(model: Node3D) -> float:
	var body := _mesh("Body", model)
	var skeleton := _skeleton(model)
	var toes := skeleton.get_node_or_null(ToeGround.NODE) as ToeGround
	var drawn := toes != null and toes.active
	var animation_player := CharacterAnimations.find_player(model)
	CharacterAnimations.play(animation_player, &"walk")
	animation_player.pause()
	var lowest := INF
	for step in 8:
		animation_player.seek(animation_player.current_animation_length * step / 8.0, true)
		if drawn:
			await skeleton.skeleton_updated
		for vertex in _skinned_vertices(body):
			lowest = minf(lowest, vertex.y)
		if drawn:
			# Out of the update, where the next seek holds.
			await get_tree().process_frame
	return lowest


## [param mesh]'s vertices as its skeleton's current pose puts them (linear
## blend skinning, in the skeleton's space), worked out here.
func _skinned_vertices(mesh: MeshInstance3D) -> PackedVector3Array:
	var skeleton := _skeleton(mesh.owner if mesh.owner != null else mesh.get_parent())
	var skin := mesh.skin
	var bind_transforms: Array[Transform3D] = []
	for bind in skin.get_bind_count():
		var bone := skin.get_bind_bone(bind)
		if bone < 0:
			bone = skeleton.find_bone(skin.get_bind_name(bind))
		bind_transforms.append(skeleton.get_bone_global_pose(bone) * skin.get_bind_pose(bind))
	var arrays := mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per_vertex := bones.size() / vertices.size()
	var skinned := PackedVector3Array()
	skinned.resize(vertices.size())
	for i in vertices.size():
		var point := Vector3.ZERO
		for k in per_vertex:
			var weight := weights[i * per_vertex + k]
			if weight > 0.0:
				point += bind_transforms[bones[i * per_vertex + k]] * vertices[i] * weight
		skinned[i] = point
	return skinned


func _with(key: String, value: Variant) -> Dictionary:
	var data := _valid_dict()
	data[key] = value
	return data


func _with_slider(id: String, value: Variant) -> Dictionary:
	var data := _valid_dict()
	data.sliders[id] = value
	return data
