extends GutTest
## The body and face sliders (data/characters/sliders.json, CharacterSliders;
## docs/design/player-character.md): the file is valid, every slider
## names blend shapes (or a bone) that exist on the base body, or shows on the skin (#360), and the
## sliders and the build script's blend-shape manifest
## (assets/characters/base_body/blend_shapes.json) list the same shapes.

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const MANIFEST := "res://assets/characters/base_body/blend_shapes.json"

var _sliders: CharacterSliders
var _model: Node3D


func before_each() -> void:
	_sliders = CharacterSliders.load_file(CharacterSliders.DEFAULT_PATH)
	_model = BASE_BODY.instantiate()
	add_child_autofree(_model)


## The manifest's shapes, but for the expressions, which no slider drives.
func _manifest_shapes() -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string(MANIFEST)).shapes.keys().filter(
			func(shape: String) -> bool: return not ExpressionBake.is_expression(shape))


func _meshes() -> Array[Node]:
	return _model.find_children("*", "MeshInstance3D", true, false)


func test_the_sliders_file_is_valid() -> void:
	assert_eq(_sliders.errors, PackedStringArray(), "no validation errors")
	assert_gt(_sliders.in_group("body").size(), 10, "about a dozen body sliders")
	var face := 0
	for group in _sliders.groups:
		if group.id.begins_with("face/"):
			face += _sliders.in_group(group.id).size()
	assert_gt(face, 20, "fine-grained face sliders")


func test_every_slider_shape_exists_on_every_mesh() -> void:
	for mesh: MeshInstance3D in _meshes():
		for shape in _sliders.shape_names():
			assert_ne(mesh.find_blend_shape_by_name(shape), -1, "%s has blend shape %s" % [mesh.name, shape])


func test_every_bone_slider_names_a_bone() -> void:
	var skeleton: Skeleton3D = _model.find_children("*", "Skeleton3D", true, false)[0]
	var bone_sliders := _sliders.sliders.filter(func(slider: Dictionary) -> bool: return slider.has("bone"))
	assert_eq(bone_sliders.size(), 1, "one bone slider: the head size")
	for slider: Dictionary in bone_sliders:
		assert_ne(skeleton.find_bone(slider.bone), -1, "%s: bone %s exists" % [slider.id, slider.bone])
	assert_eq(_sliders.get_slider("head_size").get("bone"), "Head")


func test_what_shows_on_the_skin_is_what_character_skin_knows() -> void:
	var on_skin := _sliders.sliders.filter(func(slider: Dictionary) -> bool: return slider.has("skin")).map(
			func(slider: Dictionary) -> String: return slider.id)
	var known: Array[String] = [CharacterSkin.AGE]
	known += CharacterSkin.MARKS + CharacterSkin.SCARS + CharacterSkin.BODY_HAIR
	on_skin.sort()
	known.sort()
	assert_eq(on_skin, known)
	for id: String in known:
		assert_eq(_sliders.get_slider(id).default, 0.0, "%s: an old save opens without" % id)


func test_the_sliders_and_the_build_scripts_shapes_agree() -> void:
	var from_sliders := Array(_sliders.shape_names())
	var from_manifest := _manifest_shapes()
	from_sliders.sort()
	from_manifest.sort()
	assert_eq(from_sliders, from_manifest, "the same shapes, each used once")
	var body: MeshInstance3D = _model.find_child("Body", true, false)
	var on_model := []
	for i in body.mesh.get_blend_shape_count():
		if not ExpressionBake.is_expression(body.mesh.get_blend_shape_name(i)):
			on_model.append(String(body.mesh.get_blend_shape_name(i)))
	on_model.sort()
	assert_eq(on_model, from_manifest, "the model carries exactly the manifest's shapes")


func test_face_shapes_move_no_bones() -> void:
	var manifest := CharacterAppearance.manifest_shapes()
	for shape: String in manifest:
		if manifest[shape].group in ["face", "expression"]:
			var moved: Array = manifest[shape].bones.keys().filter(func(bone: StringName) -> bool:
				return not bone in CharacterFace.EYE_BONES)
			assert_eq(moved, [], "%s moves no joint but the eyes'" % shape)


func test_body_shapes_move_the_joints_with_them() -> void:
	var manifest := CharacterAppearance.manifest_shapes()
	assert_lt(manifest.leg_length_neg.bones[&"LeftLowerLeg"].y, 0.0, "shorter legs lower the knees")
	assert_gt(manifest.height_pos.bones[&"Head"].y, 0.05, "a taller body raises the head")
	assert_false(manifest.leg_length_neg.bones.has(&"LeftFoot")
			and absf(manifest.leg_length_neg.bones[&"LeftFoot"].y) > 0.01, "the feet stay on the ground")


func test_shape_weights_split_a_two_sided_slider() -> void:
	var slider := _sliders.get_slider("nose_width")
	assert_eq(CharacterSliders.shape_weights(slider, -0.4), {"nose_width_neg": 0.4, "nose_width_pos": 0.0})
	assert_eq(CharacterSliders.shape_weights(slider, 0.7), {"nose_width_neg": 0.0, "nose_width_pos": 0.7})
	assert_eq(CharacterSliders.shape_weights({"shapes": ["x"]}, 0.5), {"x": 0.5})
	assert_eq(CharacterSliders.shape_weights(_sliders.get_slider("head_size"), 1.1), {})


func test_bad_sliders_are_rejected_with_a_reason() -> void:
	var groups := [{"id": "body", "label": "Body"}]
	var good := {"id": "a", "group": "body", "label": "A", "shapes": ["a_neg", "a_pos"], "min": -1, "max": 1, "default": 0}
	var cases := {
		"missing \"label\"": _without(good, "label"),
		"unknown group": _with(good, "group", "tail"),
		"\"min\" must be below \"max\"": _with(good, "min", 2),
		"\"default\" must be within": _with(good, "default", 3),
		"either \"shapes\", \"bone\", \"skin\" or \"growth\"": _with(good, "bone", "Head"),
		"a skin slider cannot": _with(_without(good, "shapes"), "skin", true),
		"\"skin\" must be true": _with(_with(_without(good, "shapes"), "skin", "yes"), "min", 0),
		"\"odds\" must be": _with(good, "odds", 2),
		"one or two blend shape names": _with(good, "shapes", ["a", "b", "c"]),
		"must include 0": _with(_with(good, "min", 0.2), "default", 0.5),
		"cannot go below 0": _with(good, "shapes", ["a"]),
		"must be a number": _with(good, "max", "1"),
	}
	for reason: String in cases:
		var sliders := CharacterSliders.new()
		sliders.read({"groups": groups, "sliders": [cases[reason]]}, "test.json")
		assert_eq(sliders.sliders.size(), 0, "refused: %s" % reason)
		assert_eq(sliders.errors.size(), 1)
		if sliders.errors.size() == 1:
			assert_string_contains(sliders.errors[0], reason)
	var duplicate := CharacterSliders.new()
	duplicate.read({"groups": groups, "sliders": [good, good]}, "test.json")
	assert_eq(duplicate.sliders.size(), 1)
	assert_string_contains(duplicate.errors[0], "duplicate id")
	var ok := CharacterSliders.new()
	ok.read({"groups": groups, "sliders": [good, {"id": "s", "group": "body", "label": "S", "bone": "Head",
			"min": 0.8, "max": 1.2, "default": 1}]}, "test.json")
	assert_eq(ok.errors, PackedStringArray())


func test_a_missing_file_is_an_error() -> void:
	var sliders := CharacterSliders.load_file("res://tests/fixtures/no_such_sliders.json")
	assert_eq(sliders.sliders.size(), 0)
	assert_string_contains(sliders.errors[0], "file not found")


func _with(data: Dictionary, key: String, value: Variant) -> Dictionary:
	var copy := data.duplicate(true)
	copy[key] = value
	return copy


func _without(data: Dictionary, key: String) -> Dictionary:
	var copy := data.duplicate(true)
	copy.erase(key)
	return copy
