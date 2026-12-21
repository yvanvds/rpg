extends GutTest
## The painterly foliage shader (scenes/world/painterly_foliage.gdshader;
## docs/DESIGN.md, "Trees and foliage", #92): the leaf cards' banded light
## and wind. The wind test scatters the oak with Scatter, as the world
## draws trees (MultiMeshInstance3D), and renders it twice a moment apart:
## with wind the leaves move, without it the two frames are the same. It
## renders only with a display (xvfb-run, not --headless). The trees
## tools/generate_trees.gd builds are tested with the tool, in
## tests/assets/test_trees.gd (#237).

const GenerateTrees := preload("res://tools/generate_trees.gd")
const FOLIAGE_SHADER := preload("res://scenes/world/painterly_foliage.gdshader")
const ENVIRONMENT := preload("res://scenes/env/world_environment.tscn")

## The uniforms of the shared banded light (scenes/shaders/painterly_light.gdshaderinc).
const LIGHT_UNIFORMS: Array[String] = ["bands", "band_softness", "wrap", "shadow_floor", "rim_strength"]
const WIND_UNIFORMS: Array[String] = ["wind_direction", "wind_strength", "wind_speed", "wind_phase_scale"]


func _uniform_names(shader: Shader) -> Array[String]:
	var names: Array[String] = []
	for uniform in shader.get_shader_uniform_list(true):
		names.append(uniform.name)
	return names


func test_the_foliage_shader_has_the_banded_light_and_the_wind() -> void:
	var names := _uniform_names(FOLIAGE_SHADER)
	for uniform in LIGHT_UNIFORMS + WIND_UNIFORMS + ["albedo_texture", "alpha_cutoff", "inner_shade"]:
		assert_has(names, uniform)
	var code := FOLIAGE_SHADER.code
	assert_string_contains(code, "cull_disabled", "the cards are seen from both sides")
	assert_string_contains(code, "painterly_lit(", "the leaves use the shared banded light")
	assert_string_contains(code, "ALPHA_SCISSOR_THRESHOLD", "the cards are cut out, not blended")


func test_the_leaves_sway_in_the_wind_when_scattered() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(320, 320)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child_autofree(viewport)
	viewport.add_child(ENVIRONMENT.instantiate())
	var terrain := Terrain.new()
	terrain.size = Vector2(40, 40)
	terrain.playable_area = Rect2(-20, -20, 40, 40)
	terrain.features_root = ^""
	viewport.add_child(terrain)
	var scatter := Scatter.new()
	scatter.models = [load(GenerateTrees.species()["oak"][0])]
	scatter.terrain = terrain
	scatter.area = Rect2(-8, -8, 16, 16)
	scatter.count = 3
	scatter.min_distance = 6.0
	viewport.add_child(scatter)
	await wait_physics_frames(2)
	assert_eq(scatter.transforms.size(), 3, "three oaks scattered")
	var leaf_materials: Array[ShaderMaterial] = []
	var instances := scatter.find_children("*", "MultiMeshInstance3D", false, false)
	assert_gt(instances.size(), 0, "the oaks are drawn as MultiMeshes")
	for node: MultiMeshInstance3D in instances:
		var mesh := node.multimesh.mesh.duplicate() as ArrayMesh
		var surface := mesh.surface_find_by_name("foliage")
		var material := mesh.surface_get_material(surface).duplicate() as ShaderMaterial
		material.set_shader_parameter(&"wind_strength", 0.6)
		material.set_shader_parameter(&"wind_speed", 4.0)
		mesh.surface_set_material(surface, material)
		node.multimesh.mesh = mesh
		leaf_materials.append(material)
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.position = Vector3(0, 6, 22)
	camera.look_at(Vector3(0, 4, 0))
	camera.current = true

	if DisplayServer.get_name() == "headless":
		pass_test("headless: the wind is rendered only with a display")
		return
	var windy := _difference(await _frame(viewport), await _frame(viewport, 0.3))
	for material in leaf_materials:
		material.set_shader_parameter(&"wind_strength", 0.0)
	var still := _difference(await _frame(viewport), await _frame(viewport, 0.3))
	gut.p("mean pixel change in 0.3 s: %.4f with wind, %.4f without" % [windy, still])
	assert_gt(windy, 0.002, "with wind, the scattered leaves move")
	assert_lt(still, 0.0005, "without wind, nothing moves")


func _frame(viewport: SubViewport, after := 0.0) -> Image:
	if after > 0.0:
		await get_tree().create_timer(after).timeout
	await wait_process_frames(2)
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()


## The mean per-channel difference of two images of one size, 0 to 1.
func _difference(a: Image, b: Image) -> float:
	var total := 0.0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			total += absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)
	return total / (3.0 * ceili(a.get_height() / 2.0) * ceili(a.get_width() / 2.0))
