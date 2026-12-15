extends GutTest
## The command line of tools/render_cleanup_review.gd, and its
## --normal-strength option (#101): one row per strength of the normal map,
## 0 without it. The rendering itself needs a display and real models, so
## it is checked by eye (docs/ASSET_PIPELINE.md, "Checking the cleanup").

const TOOL := preload("res://tools/render_cleanup_review.gd")
const SHADER := preload("res://scenes/world/painterly_prop.gdshader")

var _dir := ""


func before_each() -> void:
	_dir = ProjectSettings.globalize_path("res://tests")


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
