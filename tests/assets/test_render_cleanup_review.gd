extends GutTest
## The command line of tools/render_cleanup_review.gd, its
## --normal-strength option (#101): one row per strength of the normal map,
## 0 without it; and its --ortho option (#102): straight front, side and top
## views instead of the front and three-quarter ones. And what it loads of a
## detailed prop (#334), on a stand-in. The rendering itself needs a display and real models, so
## it is checked by eye (docs/ASSET_PIPELINE.md, "Checking the cleanup").

const TOOL := preload("res://tools/render_cleanup_review.gd")
const SHADER := preload("res://scenes/world/painterly_prop.gdshader")
const SAMPLE := preload("res://tests/assets/detailed_prop_sample.gd")
const SCRATCH := "user://test_render_cleanup_review/"

var _dir := ""


func before_each() -> void:
	_dir = ProjectSettings.globalize_path("res://tests")


func after_all() -> void:
	OS.execute("rm", PackedStringArray(["-rf", ProjectSettings.globalize_path(SCRATCH)]))


## The path of a scratch prop [param stem], in a folder of its own.
func _prop(stem: String) -> String:
	return ProjectSettings.globalize_path(SCRATCH).path_join(stem).path_join(stem + ".glb")


func _parse(args: Array[String]) -> Dictionary:
	return TOOL.parse_args(PackedStringArray(args))


func test_defaults() -> void:
	var options := _parse([_dir])
	assert_eq(options.error, "")
	assert_eq(options.dir, _dir)
	assert_eq(options.out, _dir.path_join("review"))
	assert_eq(options.lods, [0] as Array[int])
	assert_eq(options.wears, [0.0] as Array[float])
	assert_eq(options.strengths, [TOOL.DEFAULT_NORMAL_STRENGTH] as Array[float],
			"without --normal-strength, one row at the shader's own strength")
	assert_false(options.ortho, "the front and three-quarter views by default")


func test_normal_strengths_repeat_in_order_and_are_clamped() -> void:
	var options := _parse([_dir, "--normal-strength", "0", "--normal-strength", "0.5",
			"--normal-strength", "1", "--normal-strength", "9"])
	assert_eq(options.error, "")
	assert_eq(options.strengths, [0.0, 0.5, 1.0, TOOL.MAX_NORMAL_STRENGTH] as Array[float])


func test_the_other_options_still_parse() -> void:
	var options := _parse(["--out", "/tmp/x", _dir, "--only", "a", "--lod", "1", "--lod", "2", "--wear", "0.5"])
	assert_eq(options.error, "")
	assert_eq(options.out, "/tmp/x")
	assert_eq(options.only, ["a"] as Array[String])
	assert_eq(options.lods, [1, 2] as Array[int])
	assert_eq(options.wears, [0.5] as Array[float])


func test_bad_arguments_are_errors() -> void:
	assert_ne(_parse([_dir, "--normal-strength", "strong"]).error, "", "a strength must be a number")
	assert_ne(_parse([_dir, "--normal-strength"]).error, "", "--normal-strength needs a value")
	assert_ne(_parse([_dir, "--bogus"]).error, "")
	assert_ne(_parse([]).error, "", "the directory is required")
	assert_ne(_parse([_dir.path_join("no_such_dir")]).error, "", "the directory must exist")


func test_a_strength_sets_the_normal_map() -> void:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	var normal_map := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))

	TOOL._set_normal_strength(material, normal_map, 1.0)
	assert_eq(material.get_shader_parameter(&"normal_texture"), normal_map)
	assert_almost_eq(float(material.get_shader_parameter(&"normal_strength")), 1.0, 0.0001)

	TOOL._set_normal_strength(material, normal_map, 0.0)
	assert_null(material.get_shader_parameter(&"normal_texture"), "0 renders without the normal map")

	TOOL._set_normal_strength(material, normal_map, TOOL.DEFAULT_NORMAL_STRENGTH)
	assert_eq(material.get_shader_parameter(&"normal_texture"), normal_map)
	assert_null(material.get_shader_parameter(&"normal_strength"),
			"the default leaves the shader's own strength (0.5) in place")


func test_ortho_renders_the_front_side_and_top_straight_on() -> void:
	var options := _parse([_dir, "--ortho", "--only", "a"])
	assert_eq(options.error, "")
	assert_true(options.ortho)
	assert_eq(options.only, ["a"] as Array[String])
	assert_eq(TOOL.ORTHO_VIEWS.size(), 3, "the front, the side and the top")
	for view: Vector3 in TOOL.ORTHO_VIEWS:
		var axes := 0
		for i in 3:
			axes += 1 if absf(view[i]) > 0.0 else 0
		assert_eq(axes, 1, "%s looks along an axis, so upright edges stay upright" % view)
	assert_eq(TOOL.ORTHO_VIEWS[0], Vector3.BACK, "the front (+Z) first")


func test_the_camera_up_is_never_its_own_direction() -> void:
	assert_eq(TOOL.camera_up(Vector3(0.0, 0.18, 1.0)), Vector3.UP)
	assert_eq(TOOL.camera_up(Vector3.RIGHT), Vector3.UP)
	assert_eq(TOOL.camera_up(Vector3.UP), Vector3.FORWARD,
			"from above, -Z is up in the image, so the model's front (+Z) is at the bottom")
	# The camera's basis looking down (towards -Y) with that up.
	var basis := Basis.looking_at(Vector3.DOWN, TOOL.camera_up(Vector3.UP))
	assert_almost_eq(basis.y.dot(Vector3.FORWARD), 1.0, 0.001, "the image's up is -Z")


func test_a_detailed_prop_is_shown_with_its_own_materials() -> void:
	var path := _prop("lamp_1")
	SAMPLE.write(path)
	var loaded: Dictionary = TOOL.load_model(path)
	assert_false(loaded.has("error"), str(loaded.get("error", "")))
	if loaded.has("error"):
		return
	autofree(loaded.model)
	assert_true(loaded.detailed)
	assert_eq(loaded.meshes.keys(), [0], "its one mesh is LOD0")
	var mesh: MeshInstance3D = loaded.meshes[0]
	assert_false(mesh.visible, "hidden, until its LOD is shown")
	assert_almost_eq(loaded.box.size, Vector3(0.8, 0.6, 0.5), Vector3.ONE * 0.001)
	assert_not_null(mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_TANGENT], "with the tangents a normal map needs")
	var body := mesh.get_active_material(0) as ShaderMaterial
	var glass := mesh.get_active_material(1) as ShaderMaterial
	assert_eq(body.shader, SHADER)
	assert_eq(glass.shader, SAMPLE.GLASS_SHADER, "the glass keeps its own shader")
	var albedo := body.get_shader_parameter(&"albedo_texture") as Texture2D
	assert_true(albedo.get_image().get_pixel(1, 1).is_equal_approx(SAMPLE.ALBEDO_COLOUR), "the .tres's texture")

	assert_eq(loaded.looks.size(), 1, "only the body has a normal map")
	var look: Dictionary = loaded.looks[0]
	TOOL._set_normal_strength(look.material, look.normal_map, 2.0, look.strength)
	assert_almost_eq(float(body.get_shader_parameter(&"normal_strength")), 2.0, 0.0001)
	TOOL._set_normal_strength(look.material, look.normal_map, TOOL.DEFAULT_NORMAL_STRENGTH, look.strength)
	assert_almost_eq(float(body.get_shader_parameter(&"normal_strength")), SAMPLE.NORMAL_STRENGTH, 0.0001,
			"by default as strong as its material says")
	PropCondition.set_wear(mesh, 0.5)
	assert_almost_eq(PropCondition.get_wear(mesh), 0.5, 0.0001, "--wear reaches it")


func test_a_detailed_prop_that_cannot_be_shown_is_an_error() -> void:
	var path := _prop("no_glass_1")
	SAMPLE.write(path)
	DirAccess.remove_absolute(path.get_basename() + "_glass.tres")
	assert_string_contains(TOOL.load_model(path).get("error", ""), "no_glass_1_glass.tres")
	path = _prop("two_meshes_1")
	SAMPLE.write(path, 2)
	assert_string_contains(TOOL.load_model(path).get("error", ""), "one mesh, not 2")
