extends GutTest
## What shows on the skin (CharacterSkin, #301, #360): the form of the muscles and the bones follows the sliders,
## while they move and on a baked character, and so do age, freckles, moles, scars and body hair, and the
## traces of the world.

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const SHADER := "res://scenes/characters/painterly_skin.gdshader"

var _model: Node3D


func before_each() -> void:
	_model = BASE_BODY.instantiate()
	add_child_autofree(_model)


func _looks(sliders := {}, race := "human") -> CharacterAppearance:
	var looks := CharacterAppearance.preset(race)
	for slider: String in sliders:
		looks.set_value(slider, sliders[slider])
	return looks


func _skin(mesh: String) -> MeshInstance3D:
	return _model.find_children(mesh, "MeshInstance3D", true, false)[0]


func test_muscles_show_on_the_strong_and_bones_on_the_lean() -> void:
	var plain := CharacterSkin.form(0.0, 0.0)
	assert_between(plain.x, 0.1, 0.6, "everyone has some")
	assert_between(plain.y, 0.1, 0.6)
	assert_gt(CharacterSkin.form(1.0, 0.0).x, plain.x)
	assert_lt(CharacterSkin.form(-1.0, 0.0).x, plain.x)
	assert_gt(CharacterSkin.form(0.0, -1.0).y, plain.y)
	assert_lt(CharacterSkin.form(1.0, -1.0).y, CharacterSkin.form(0.0, -1.0).y, "muscles cover bones")
	var heavy := CharacterSkin.form(0.0, 1.0)
	assert_lt(heavy.x, plain.x / 2.0, "soft")
	assert_lt(heavy.y, 0.01)


func test_the_form_goes_evenly_and_stays_within_bounds() -> void:
	for along: Vector2 in [Vector2(1, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, -1)]:
		var last := CharacterSkin.form(-along.x, -along.y)
		for step in range(-99, 101):
			var now := CharacterSkin.form(along.x * step / 100.0, along.y * step / 100.0)
			assert_between(now.x, 0.0, 1.0)
			assert_between(now.y, 0.0, 1.0)
			assert_lt(now.distance_to(last), 0.05, "no jump at %s of %s" % [step, along])
			last = now


func test_a_slider_changes_the_form_at_once() -> void:
	assert_true(_looks({"muscle": 0.9, "weight": -0.4}).apply(_model))
	var strong: Vector4 = _skin("Body").get_instance_shader_parameter(CharacterSkin.FORM_PARAMETER)
	assert_true(_looks({"muscle": -0.2, "weight": 0.9}).apply(_model))
	var heavy: Vector4 = _skin("Body").get_instance_shader_parameter(CharacterSkin.FORM_PARAMETER)
	assert_gt(strong.x, heavy.x + 0.3)
	assert_gt(strong.y, heavy.y)


func test_a_baked_body_and_its_face_have_the_same_form_and_traces() -> void:
	CharacterSkin.set_trace(_model, CharacterSkin.WET, 0.5)
	assert_true(_looks({"muscle": 0.7, "age": 0.4, "freckles_face": 0.6, "scar_throat": 1.0, "body_hair_chest": 0.3}, "dwarf").bake(_model))
	for parameter in CharacterSkin.PARAMETERS:
		var body: Variant = _skin("Body").get_instance_shader_parameter(parameter)
		assert_not_null(body, parameter)
		assert_eq(_skin("Face").get_instance_shader_parameter(parameter), body, "no seam in the %s" % parameter)


func test_each_mark_reaches_the_shader() -> void:
	var looks := _looks({"age": 0.5, "freckles_face": 0.1, "freckles_body": 0.2, "moles": 0.3, "moles_where": 0.4,
			"body_hair_chest": 0.6, "body_hair_arms": 0.7, "body_hair_legs": 0.8, "scar_brow": 1.0, "scar_back": 0.4})
	looks.set_color("body_hair", Color.html("#a8542c"))
	assert_true(looks.apply(_model))
	var body := _skin("Body")
	assert_almost_eq(body.get_instance_shader_parameter(CharacterSkin.FORM_PARAMETER).z, 0.5, 0.0001)
	assert_eq(body.get_instance_shader_parameter(CharacterSkin.MARKS_PARAMETER), Vector4(0.1, 0.2, 0.3, 0.4))
	assert_eq(body.get_instance_shader_parameter(CharacterSkin.HAIR_PARAMETER), Vector4(0.6, 0.7, 0.8, 0.0))
	assert_eq(body.get_instance_shader_parameter(CharacterSkin.HAIR_COLOR_PARAMETER), Color.html("#a8542c"))
	# The first scar in the first number, the eighth in the second.
	assert_eq(body.get_instance_shader_parameter(CharacterSkin.SCARS_PARAMETER), Vector2i(15, 6))
	assert_true(_looks().apply(_model))
	assert_eq(body.get_instance_shader_parameter(CharacterSkin.SCARS_PARAMETER), Vector2i.ZERO, "and goes again")
	assert_eq(body.get_instance_shader_parameter(CharacterSkin.MARKS_PARAMETER), Vector4.ZERO)


func test_each_scar_has_its_own_bits() -> void:
	var seen := {}
	for i in CharacterSkin.SCARS.size():
		var amounts := PackedFloat64Array()
		amounts.resize(CharacterSkin.SCARS.size())
		amounts[i] = 1.0
		var packed := CharacterSkin.pack_scars(amounts)
		assert_eq([packed.x, packed.y].count(0), 1, CharacterSkin.SCARS[i])
		assert_gt(packed.x + packed.y, 0)
		seen[packed] = true
		amounts[i] = 0.01
		assert_ne(CharacterSkin.pack_scars(amounts), Vector2i.ZERO, "a faint one shows")
	assert_eq(seen.size(), CharacterSkin.SCARS.size())


## A sheet's "body" is an appearance (NpcBody).
func test_an_npc_s_sheet_can_give_it_scars_age_and_body_hair() -> void:
	var sheet: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/npcs/brannoc.json"))
	sheet.body.sliders.merge({"age": 0.7, "scar_forearm": 0.8, "body_hair_arms": 0.9})
	sheet.body.body_hair_color = "#8c8782"
	var looks := NpcBody.appearance(sheet)
	assert_not_null(looks)
	assert_true(looks.bake(_model))
	for mesh: String in ["Body", "Face"]:
		assert_almost_eq(_skin(mesh).get_instance_shader_parameter(CharacterSkin.HAIR_PARAMETER).y, 0.9, 0.0001, mesh)
		assert_ne(_skin(mesh).get_instance_shader_parameter(CharacterSkin.SCARS_PARAMETER), Vector2i.ZERO, mesh)


func test_each_trace_is_its_own() -> void:
	assert_true(_looks().bake(_model))
	CharacterSkin.set_trace(_model, CharacterSkin.WET, 2.0)
	CharacterSkin.set_trace(_model, CharacterSkin.SUNBURN, 0.25)
	assert_eq(_skin("Face").get_instance_shader_parameter(CharacterSkin.TRACES_PARAMETER), Vector4(1.0, 0.0, 0.25, 0.0))
	CharacterSkin.set_trace(_model, CharacterSkin.WET, 0.0)
	assert_eq(CharacterSkin.get_trace(_model, CharacterSkin.WET), 0.0)
	assert_eq(CharacterSkin.get_trace(_model, CharacterSkin.SUNBURN), 0.25)
	assert_eq(CharacterSkin.get_trace(_model, CharacterSkin.MUD), 0.0)


## A parameter that the shader doesn't have is silently nothing.
func test_the_skin_shader_has_what_this_sets() -> void:
	var material := _skin("Body").get_active_material(0) as ShaderMaterial
	assert_eq(material.shader.resource_path, SHADER)
	for parameter: StringName in [CharacterAppearance.SKIN_TINT_PARAMETER, CharacterGear.HIDDEN_ZONES_PARAMETER] \
			+ CharacterSkin.PARAMETERS:
		assert_true(_instance_uniforms(material.shader).has(String(parameter)), parameter)
	for uniform in material.shader.get_shader_uniform_list():
		if uniform.hint == PROPERTY_HINT_RESOURCE_TYPE:
			assert_not_null(material.get_shader_parameter(uniform.name), "%s has its texture" % uniform.name)


func _instance_uniforms(shader: Shader) -> Array[String]:
	var names: Array[String] = []
	var code := shader.code
	for include in RegEx.create_from_string("#include \"([^\"]+)\"").search_all(code):
		code += FileAccess.get_file_as_string(include.get_string(1))
	for found in RegEx.create_from_string("instance uniform \\w+ (\\w+)").search_all(code):
		names.append(found.get_string(1))
	return names
