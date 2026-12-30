extends GutTest
## Wet and dry (CharacterWetness, #361): what was under water is wet, on skin, hair and gear alike, up to a line that
## stays where it is on the body, and each material dries in its own time.

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const STEP := 1.0 / 60.0
const SHADERS: Array[String] = ["painterly_skin", "painterly_gear", "painterly_woven_gear", "painterly_hair_strands"]

var _wetness: CharacterWetness


func before_each() -> void:
	_wetness = CharacterWetness.new()


func _stay(seconds: float, depth: float) -> void:
	for i in roundi(seconds / STEP):
		_wetness.step(STEP, depth)


func _skin_at(height: float) -> float:
	return _wetness.amount(CharacterWetness.SKIN, height)


func _dressed(race: String, gear: Array, hair := "hair_wavy_long", beard := "") -> Node3D:
	var model: Node3D = BASE_BODY.instantiate()
	add_child_autofree(model)
	CharacterGear.wear_underwear(model)
	for piece: String in gear:
		assert_true(CharacterGear.wear(model, GearPiece.find(piece)))
	var looks := CharacterAppearance.preset(race)
	looks.hair = hair
	looks.beard = beard
	assert_true(looks.bake(model))
	return model


func _mesh(model: Node3D, mesh: String) -> MeshInstance3D:
	return model.find_children(mesh, "MeshInstance3D", true, false)[0]


func _amounts(mesh: MeshInstance3D) -> Vector4:
	var amounts: Variant = mesh.get_instance_shader_parameter(CharacterWetness.AMOUNTS_PARAMETER)
	return amounts if amounts is Vector4 else Vector4.ZERO


## The vertices of [param mesh], as places on someone who stands.
func _places(mesh: MeshInstance3D) -> PackedVector3Array:
	var numbers: PackedFloat32Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0]
	return numbers.to_byte_array().to_vector3_array()


func test_a_swimmer_is_wet_all_over_and_each_material_dries_in_its_own_time() -> void:
	assert_true(_wetness.is_dry())
	_stay(1.5, CharacterWetness.ALL_OVER)
	for material: StringName in CharacterWetness.MATERIALS:
		assert_eq(_wetness.amount(material, 0.0), 1.0, material)
		assert_eq(_wetness.amount(material, 2.2), 1.0, material)
	_stay(30.0, 0.0)
	assert_almost_eq(_skin_at(1.0), 0.5, 0.01)
	var last := 0.0
	for material: StringName in [&"iron", CharacterWetness.SKIN, &"linen", CharacterWetness.HAIR]:
		assert_gt(_wetness.amount(material, 1.0), last, "%s dries slower" % material)
		last = _wetness.amount(material, 1.0)
	_stay(31.0, 0.0)
	assert_eq(_skin_at(1.0), 0.0)
	assert_gt(_wetness.amount(CharacterWetness.HAIR, 1.0), 0.0)
	_stay(200.0, 0.0)
	assert_true(_wetness.is_dry(), "all of it, wool the last")


func test_who_wades_is_wet_up_to_the_water_and_no_higher() -> void:
	_stay(1.0, 0.8)
	assert_eq(_skin_at(0.79), 1.0)
	assert_eq(_skin_at(0.82), 0.0)
	# Out of it over a beach that rises slowly: the line stays where it was.
	for i in 300:
		_wetness.step(STEP, 0.8 * (1.0 - i / 300.0))
	assert_gt(_skin_at(0.79), 0.85)
	assert_eq(_skin_at(0.82), 0.0)


func test_what_was_in_the_water_last_is_wettest() -> void:
	_stay(1.5, CharacterWetness.ALL_OVER)
	_stay(30.0, 0.0)
	_stay(1.0, 0.4)
	assert_eq(_skin_at(0.3), 1.0)
	assert_between(_skin_at(1.0), 0.4, 0.55, "the rest goes on drying")
	# Deeper again, and all of it is under water once more.
	_stay(1.0, 0.9)
	assert_eq(_skin_at(0.8), 1.0)
	_stay(1.5, CharacterWetness.ALL_OVER)
	assert_eq(_skin_at(1.7), 1.0)


func test_standing_in_waves_keeps_it_wet() -> void:
	for i in 60 * 60:
		_wetness.step(STEP, 0.6 + 0.2 * sin(i * STEP * 2.0))
	assert_gt(_skin_at(0.3), 0.9)
	assert_gt(_skin_at(0.78), 0.9)
	assert_eq(_skin_at(0.84), 0.0)


## Whatever they do, there are no more lines than the shaders know, and what is lower is as wet or wetter.
func test_any_way_through_water_leaves_few_lines_in_order() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 361
	for turn in 60:
		_stay(rng.randf_range(0.5, 14.0), [0.0, rng.randf_range(0.05, 1.3)].pick_random())
		assert_lte(_wetness._lines.size(), CharacterWetness.MOST_LINES)
		for i in range(1, _wetness._lines.size()):
			assert_gt(_wetness._lines[i].x, _wetness._lines[i - 1].x, "each line is higher")
			assert_gte(_wetness._lines[i].y, _wetness._lines[i - 1].y, "and longer out of the water")


## Rain wets all of them bit by bit, and it dries as after a swim (#387).
func test_rain_wets_who_is_out_in_it_and_that_dries() -> void:
	for i in 60 * 10:
		_wetness.step(STEP, 0.0, 1.0)
	assert_between(_wetness.amount(&"wool", 1.0), 0.05, 0.6, "a little after ten seconds")
	for i in 60 * 40:
		_wetness.step(STEP, 0.0, 1.0)
	for material: StringName in CharacterWetness.MATERIALS:
		assert_gt(_wetness.amount(material, 2.0), 0.95, "%s is wet through" % material)
		assert_gt(_wetness.amount(material, 0.1), 0.95, material)
	_stay(30.0, 0.0)
	assert_almost_eq(_skin_at(1.0), 0.5, 0.05, "the skin dries in a minute")
	_stay(1200.0, 0.0)
	assert_true(_wetness.is_dry())
	for i in 60 * 120:
		_wetness.step(STEP, 0.0, 0.1)
	assert_eq(_skin_at(1.0), 0.0, "a drizzle wets nobody through")
	# Someone who climbs out of the water while it rains.
	_stay(1.5, 0.8)
	for i in 60 * 60:
		_wetness.step(STEP, 0.0, 1.0)
	assert_lte(_wetness._lines.size(), CharacterWetness.MOST_LINES)
	assert_gt(_skin_at(0.5), 0.95)
	assert_gt(_skin_at(1.7), 0.95)


func test_skin_hair_and_clothes_get_wet_together() -> void:
	var model := _dressed("dwarf", ["leather_jerkin", "cap"], "hair_receding_long", "beard_full")
	CharacterGear.take_off(model, "head")
	_wetness.show_on(model)
	var parts := ["Body", "Face", "Gear_chest", "Gear_under_top", "Gear_under_bottom"]
	for part: String in parts:
		assert_eq(_amounts(_mesh(model, part)), Vector4.ZERO, "%s is dry" % part)
	_stay(1.5, CharacterWetness.ALL_OVER)
	_wetness.show_on(model)
	for part: String in parts:
		assert_eq(_amounts(_mesh(model, part)).x, 1.0, part)
	for kind: String in ["hair", "beard"]:
		for level in CharacterHair.style_meshes(model, kind):
			assert_eq(_amounts(level).x, 1.0, "%s, %s" % [kind, level.name])
	assert_eq(_amounts(_mesh(model, "Eyes")), Vector4.ZERO)
	_stay(30.0, 0.0)
	_wetness.show_on(model)
	assert_almost_eq(_amounts(_mesh(model, "Face")).x, 0.5, 0.02)
	assert_eq(_amounts(_mesh(model, "Body")), _amounts(_mesh(model, "Face")), "no seam")
	assert_almost_eq(_amounts(_mesh(model, "Gear_chest")).x, _wetness.amount(&"leather", 1.0), 0.01)
	assert_almost_eq(_amounts(_mesh(model, "Gear_under_bottom")).x, _wetness.amount(&"linen", 1.0), 0.01)
	_stay(200.0, 0.0)
	_wetness.show_on(model)
	for part: String in parts:
		assert_eq(_amounts(_mesh(model, part)), Vector4.ZERO, "%s is dry again" % part)


## The heights that the shaders go by are those of someone who stands with the arms down, whatever the race.
func test_each_vertex_knows_how_high_it_is_on_someone_who_stands() -> void:
	for race: String in ["human", "elf", "dwarf", "gnome"]:
		var model := _dressed(race, ["leather_jerkin"])
		var top := NpcBody.top(model)
		var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
		var hips := skeleton.get_bone_global_rest(skeleton.find_bone(&"Hips")).origin.y
		var body := _mesh(model, "Body")
		var arrays := body.mesh.surface_get_arrays(0)
		var places := _places(body)
		var lowest := INF
		var hands := Vector2(INF, -INF)
		var hand_binds := []
		for bind in body.skin.get_bind_count():
			if body.skin.get_bind_name(bind) in [&"LeftHand", &"RightHand"]:
				hand_binds.append(bind)
		var each: int = arrays[Mesh.ARRAY_BONES].size() / places.size()
		for i in places.size():
			lowest = minf(lowest, places[i].y)
			for j in each:
				if arrays[Mesh.ARRAY_BONES][i * each + j] in hand_binds and arrays[Mesh.ARRAY_WEIGHTS][i * each + j] > 0.8:
					hands = Vector2(minf(hands.x, places[i].y), maxf(hands.y, places[i].y))
		assert_almost_eq(lowest, 0.0, 0.03, "%s: the soles" % race)
		assert_lt(hands.y, hips + 0.12 * top, "%s: the hands hang by the hips" % race)
		assert_gt(hands.x, 0.3 * top, race)
		var highest := -INF
		for place in _places(CharacterHair.style_mesh(model, "hair")):
			highest = maxf(highest, place.y)
		assert_almost_eq(highest, top, 0.08, "%s: the hair is on the head" % race)
		for place in _places(_mesh(model, "Face")):
			if place.y < (0.65 if race == "gnome" else 0.7) * top:  # A gnome's head is larger for its body.
				fail_test("%s: the face is on the head" % race)
				break
		var jerkin := _places(_mesh(model, "Gear_chest"))
		assert_gt(jerkin.size(), 0, race)


## A helmet hangs on a bone, and a body that is not baked has no places: they go by where they are now.
func test_what_has_no_places_goes_by_how_it_is_held() -> void:
	var model := _dressed("human", ["open_helmet"])
	_stay(1.0, 0.5)
	_wetness.show_on(model)
	var helmet := CharacterGear.piece_mesh(model, "head")
	var height: Vector4 = helmet.get_instance_shader_parameter(CharacterWetness.HEIGHT_PARAMETER)
	var middle := helmet.mesh.get_aabb().get_center()
	assert_between(height.x * middle.x + height.y * middle.y + height.z * middle.z + height.w, 1.5, 1.9)
	assert_true(_mesh(model, "Body").get_instance_shader_parameter(CharacterWetness.HEIGHT_PARAMETER) in [null, Vector4.ZERO])
	var plain: Node3D = BASE_BODY.instantiate()
	add_child_autofree(plain)
	_wetness.show_on(plain)
	var up: Vector4 = _mesh(plain, "Body").get_instance_shader_parameter(CharacterWetness.HEIGHT_PARAMETER)
	assert_almost_eq(up.y, 1.0, 0.01)


func test_every_piece_of_gear_is_of_a_material_that_gets_wet_its_own_way() -> void:
	for id in GearPiece.ids():
		var piece := GearPiece.find(id)
		if piece.kind == "hung":
			continue  # The lantern is a prop, with the material of one (#507).
		assert_has(CharacterWetness.MATERIALS, piece.material, id)
		var look := piece.get_mesh().surface_get_material(0) as ShaderMaterial
		assert_almost_eq(look.get_shader_parameter(&"soaks").x, CharacterWetness.MATERIALS[piece.material].soaks, 0.0001, id)
	assert_eq(GearPiece.find("iron_breastplate").material, &"iron")
	assert_eq(CharacterWetness.MATERIALS[&"iron"].soaks, 0.0, "iron takes no water")
	assert_eq(GearPiece.find("leather_jerkin").material, &"leather")


## A parameter that a shader doesn't have is silently nothing.
func test_the_shaders_have_what_this_sets() -> void:
	for id in SHADERS:
		var shader: Shader = load("res://scenes/characters/%s.gdshader" % id)
		var names := RenderingServer.get_shader_parameter_list(shader.get_rid()).map(func(uniform: Dictionary) -> String: return uniform.name)
		assert_has(names, "wet_ragged", id)
	var code := FileAccess.get_file_as_string("res://scenes/characters/wet.gdshaderinc")
	for parameter: StringName in [CharacterWetness.LINES_PARAMETER, CharacterWetness.AMOUNTS_PARAMETER, CharacterWetness.HEIGHT_PARAMETER]:
		assert_string_contains(code, "instance uniform vec4 %s = vec4(0.0);" % parameter)
