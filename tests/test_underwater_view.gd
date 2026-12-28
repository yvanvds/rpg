extends GutTest
## UnderwaterView (#296): it goes on and off, in one frame, as the camera crosses the surface
## of a lake, a river and the sea with its waves, and stays off on land, in a dry hollow lower
## than the sea and below the bed; each water has its own look. How it looks is judged by a
## person, with tools/render_underwater.gd. The player dives in tests/test_player_swimming.gd,
## and on Terrain3D's ground in tests/assets/test_world_walk.gd.

const SEA := "res://scenes/world/sea_material.tres"
const LAKE_AT := Vector3(100, 0, 0)
const TARN_AT := Vector3(200, 0, 0)
const RIVER_AT := Vector3(300, 0, 0)
const SEA_AT := Vector3(-100, 0, 0)
const HOLLOW_AT := Vector3(400, 0, 0)
const BLACK_AT := Vector3(500, 0, 0)
const CLEAR_AT := Vector3(600, 0, 0)


## Land at 2 m, with a bed 10 m below the sea west of x = 0, beds 4 m below each water, and a
## hollow without ground, as Terrain3D has holes in its own.
class Land:
	extends WaterLevel

	func ground_at(place: Vector3) -> float:
		if place.x < 0.0:
			return -10.0
		if place.distance_to(HOLLOW_AT) < 20.0 or absf(place.x - HOLLOW_AT.x) < 10.0:
			return INF
		for found: Array in [[LAKE_AT, 3.0], [TARN_AT, 80.0], [RIVER_AT, 6.0], [BLACK_AT, 3.0], [CLEAR_AT, 3.0]]:
			if absf(place.x - found[0].x) < 20.0:
				return found[1] - 4.0
		return 2.0


var _water: Land
var _view: UnderwaterView
var _camera: Camera3D
var _sun: DirectionalLight3D


func before_each() -> void:
	_water = Land.new()
	_water.sea_level = 0.0
	_water.sea_material = load(SEA).duplicate()
	add_child_autofree(_water)
	_add(LAKE_AT, 3.0, Vector2.ZERO, 1000.0)
	_add(TARN_AT, 80.0, Vector2.ZERO, 1000.0)
	_add(RIVER_AT, 6.0, Vector2(2.0, 0.0), 1000.0)
	# Two small ones, which say how their water looks where a river says how wide it is.
	_add(BLACK_AT, 3.0, Vector2.ZERO, 1000.0, -1.0)
	_add(CLEAR_AT, 3.0, Vector2.ZERO, 1000.0, -3.0)
	_sun = DirectionalLight3D.new()
	_sun.rotation.x = -1.0
	add_child_autofree(_sun)
	_camera = Camera3D.new()
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # As the player's: put in place in a frame.
	add_child_autofree(_camera)
	_camera.make_current()
	_view = UnderwaterView.create(_water, _sun)
	add_child_autofree(_view)
	# The test takes the frames itself.
	_view.set_process(false)
	_water.set_process(false)
	_water.set_physics_process(false)


func after_each() -> void:
	get_node("/root/GameSettings").reset()


func _add(middle: Vector3, level: float, flow: Vector2, to_sea: float, wide := 40.0) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, level, 0), Vector3(40, level, 0), Vector3(40, level, 40), Vector3(0, level, 40)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([flow, flow, flow, flow])
	var after := 0.0 if to_sea < 100.0 else to_sea
	# To the sea, wide and deep.
	arrays[Mesh.ARRAY_CUSTOM0] = PackedFloat32Array([to_sea, wide, 2.0, to_sea, wide, 2.0, after, wide, 2.0, after, wide, 2.0])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	_water.add_mesh(middle - Vector3(20, 0, 20), AABB(Vector3(0, level, 0), Vector3(40, 0, 40)), arrays)


## Puts the camera there, for a frame. Returns whether the view is that of a camera under
## water; its parts are never at odds.
func _look_from(at: Vector3, delta := 0.016) -> bool:
	_camera.global_position = at
	_view._process(delta)
	var draws_water := _camera.cull_mask & WaterLevel.RENDER_LAYER != 0
	assert_eq(_view.visible, not draws_water, "its own surface in place of the water's meshes, at %s" % at)
	assert_eq(_view.visible, _view.here != null)
	return _view.visible


func _shows(id: String) -> Variant:
	return (((_view.get_node(^"%Water") as MeshInstance3D).mesh as QuadMesh).material as ShaderMaterial).get_shader_parameter(id)


func test_it_goes_on_and_off_at_the_surface_of_each_water() -> void:
	for water: Array in [[LAKE_AT, 3.0, WaterLevel.LAKE], [TARN_AT, 80.0, WaterLevel.LAKE], [RIVER_AT, 6.0, WaterLevel.RIVER], [SEA_AT, 0.0, WaterLevel.SEA]]:
		var at: Vector3 = water[0]
		for turn in 3:
			# The sea is somewhere else each time.
			_water._physics_process(1.7)
			at.y = _water.at(at).surface
			assert_almost_eq(at.y, water[1], 0.25)
			assert_false(_look_from(at + Vector3.UP * 0.02), "%s, just above" % water[2])
			assert_true(_look_from(at + Vector3.DOWN * 0.02), "%s, just below" % water[2])
			assert_eq(_view.here.kind, water[2])
			assert_almost_eq(float(_shows("to_surface")), 0.02, 0.001)
			assert_true(_look_from(at + Vector3.DOWN * 3.0))
			assert_false(_look_from(at + Vector3.UP * 3.0))


func test_the_waves_go_over_a_camera_that_stays_where_it_is() -> void:
	var seen := {}
	for i in 400:
		_water._physics_process(0.05)
		var under := _look_from(SEA_AT)
		assert_eq(under, _water.at(SEA_AT).surface > 0.0)
		if under:
			assert_eq(float(_shows("swell_time")), _water.time, "the surface from below is at the same moment")
		seen[under] = true
	assert_eq(seen.size(), 2)


func test_it_stays_off_where_it_is_dry() -> void:
	assert_false(_look_from(Vector3(50, 3, 0)), "on land")
	assert_false(_look_from(Vector3(50, -5, 0)), "in the ground, lower than the sea")
	for y: float in [1.0, -0.5, -5.0, -30.0]:
		assert_false(_look_from(HOLLOW_AT + Vector3.UP * y), "in a dry hollow, at %s" % y)
	assert_true(_look_from(SEA_AT + Vector3.DOWN * 9.9), "just above the bed of the sea")
	assert_false(_look_from(SEA_AT + Vector3.DOWN * 12.0), "in a tunnel under it")


func test_each_water_has_its_own_look() -> void:
	var takes := {}
	for water: Array in [["lake", LAKE_AT, 3.0], ["tarn", TARN_AT, 80.0], ["river", RIVER_AT, 6.0], ["black", BLACK_AT, 3.0], ["clear", CLEAR_AT, 3.0]]:
		_look_from(water[1] + Vector3.UP * 50.0)
		assert_true(_look_from(water[1] + Vector3.UP * (water[2] - 1.0)))
		takes[water[0]] = _shows("takes")
	assert_lt(takes.tarn.y, takes.lake.y * 0.6, "a mountain lake is clear")
	assert_gt(takes.river.y, takes.lake.y * 1.2, "a river is muddy")
	assert_gt(takes.black.y, takes.lake.y * 2.0, "in a black pool one sees next to nothing")
	assert_almost_eq(takes.clear, takes.tarn, Vector3.ONE * 0.001, "a small lake can be as clear as a tarn, however low it lies")
	var south := SEA_AT + Vector3(0, -1, 6000)
	_look_from(south + Vector3.UP * 5.0)
	assert_true(_look_from(south))
	var warm: Vector3 = _shows("takes")
	assert_lt(warm.y, takes.lake.y * 0.5, "the southern sea is clear")
	assert_gt(_shows("colour").z, _shows("colour").x * 4.0, "and blue")
	var north := SEA_AT + Vector3(0, -1, -9000)
	_look_from(north + Vector3.UP * 5.0)
	assert_true(_look_from(north))
	assert_gt(_shows("takes").y, warm.y * 2.0, "the northern one is not")


## The sea has the colours that its own shader gives it (#294): sea_colour.gdshaderinc is the
## only place for them, and the sums are its own.
func test_the_sea_has_its_own_colours() -> void:
	_view._look_of_sea(5.0, 0.0)
	assert_eq(_view._sea.keys().size(), 11, "every number of the shader")
	assert_almost_eq(_view._sea.sea_warm_deep, Vector3(0.0048, 0.0331, 0.0732), Vector3.ONE * 0.0005, "in linear light")
	assert_eq(_view._sea.sea_warm_until, 4500.0)
	var code := (load(UnderwaterView.SEA_COLOUR) as ShaderInclude).code
	for line: String in ["return smoothstep(0.0, 1.0, (at.y - sea_warm_until) / (sea_cold_from - sea_warm_until));",
			"return mix(shallow, deep, 1.0 - exp(-below / sea_deep_at));"]:
		assert_string_contains(code, line, "change UnderwaterView._look_of_sea() with it")


## Hair, brows, lashes and glass are see-through to the renderer, so
## their shaders put the water before them themselves.
func test_what_is_see_through_gets_the_water_too() -> void:
	assert_true(_look_from(LAKE_AT + Vector3.UP))
	assert_eq(_view.see_through[0], _shows("takes"))
	assert_gt(_view.see_through[1].length(), 0.0)
	_look_from(LAKE_AT + Vector3.UP * 9.0)
	assert_eq(_view.see_through, [Vector3.ZERO, Vector3.ZERO] as Array[Vector3], "above water nothing changes")
	for id: String in ["water_takes", "water_light"]:
		assert_eq(ProjectSettings.get_setting("shader_globals/" + id).value, Vector3.ZERO)
	for id: String in ["characters/painterly_hair_strands", "characters/painterly_cutout", "world/painterly_glass"]:
		assert_string_contains((load("res://scenes/%s.gdshader" % id) as Shader).code, "in_water(VERTEX)", id)


func test_a_river_becomes_the_sea_gradually() -> void:
	_water._meshes.clear()
	_add(RIVER_AT, 6.0, Vector2(0, 1), 50.0)
	var last := INF
	for z in range(-19, 20, 2):
		_look_from(RIVER_AT + Vector3(0, 20, z))
		assert_true(_look_from(RIVER_AT + Vector3(0, 5, z)))
		assert_lt(_shows("takes").y, last)
		last = _shows("takes").y
	var sea: float = _view._look_of_sea(4.0, 0.0).takes.y
	assert_almost_eq(last, sea, 0.01)
	# And the look goes over in time where it changes at once.
	_look_from(RIVER_AT + Vector3.UP * 20.0)
	_look_from(RIVER_AT + Vector3(0, 5, -19))
	var before: float = _shows("takes").y
	_look_from(SEA_AT + Vector3.DOWN)
	assert_between(_shows("takes").y, (before + sea) / 2.0, before)
	for i in 120:
		_look_from(SEA_AT + Vector3.DOWN)
	assert_almost_eq(_shows("takes").y, sea, 0.01)


func test_it_follows_the_current_camera_and_gives_it_back_as_it_was() -> void:
	assert_true(_look_from(LAKE_AT + Vector3.UP))
	var other := Camera3D.new()
	other.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child_autofree(other)
	other.global_position = LAKE_AT + Vector3.UP * 10.0
	other.make_current()
	_view._process(0.016)
	assert_false(_view.visible)
	assert_eq(_camera.cull_mask, 0xFFFFF, "as every camera has it")
	other.global_position = LAKE_AT + Vector3.UP
	_view._process(0.016)
	assert_true(_view.visible)
	remove_child(_view)
	assert_eq(other.cull_mask, 0xFFFFF)
	add_child(_view)


func test_its_light_is_that_of_the_hour() -> void:
	_sun.light_energy = 1.0
	_look_from(LAKE_AT + Vector3.UP)
	var day: Vector3 = _shows("sun_light")
	_sun.light_energy = 0.1
	_look_from(LAKE_AT + Vector3.UP)
	assert_almost_eq(_shows("sun_light"), day * 0.1, Vector3.ONE * 0.001)


func test_the_graphics_settings_scale_it() -> void:
	var settings := get_node("/root/GameSettings")
	assert_eq(_view.beam_steps, GraphicsApplier.BEAM_STEPS["off"], "as it entered the tree")
	settings.set_value("volumetric_fog", "ultra")
	assert_eq(_view.beam_steps, GraphicsApplier.BEAM_STEPS["ultra"])
	assert_gt(_view.beam_steps, GraphicsApplier.BEAM_STEPS["low"])
	_look_from(LAKE_AT + Vector3.UP)
	assert_eq(int(_shows("beam_steps")), _view.beam_steps)


## The script sets the uniforms by name, and shares numbers with the shaders.
func test_the_script_and_the_shaders_agree() -> void:
	_look_from(LAKE_AT + Vector3.UP)
	for shader: Array in [["underwater", ["sea_swell"], ["ripples", "cells", "swell", "swell_time", "colour", "takes", "darker_down", "to_surface", "surface_normal",
			"waves", "drift", "sky_light", "sun_light", "to_sun", "beam_steps"]], ["motes", [], ["surface", "drift", "colour"]]]:
		var code := FileAccess.get_file_as_string("res://scenes/world/%s.gdshader" % shader[0])
		for part: String in shader[1]:
			assert_string_contains(code, "#include \"res://scenes/world/%s.gdshaderinc\"" % part)
			code += FileAccess.get_file_as_string("res://scenes/world/%s.gdshaderinc" % part)
		for id: String in shader[2]:
			assert_not_null(RegEx.create_from_string("(?m)^uniform \\w+ %s\\b" % id).search(code), "%s has %s" % [shader[0], id])
	var river := FileAccess.get_file_as_string("res://scenes/world/water.gdshader")
	assert_string_contains(river, "mouth_from : hint_range(1.0, 200.0) = %.1f;" % UnderwaterView.MOUTH)
	assert_string_contains(river, "mouth_wide : hint_range(0.0, 5.0) = %.1f;" % UnderwaterView.MOUTH_WIDE)
