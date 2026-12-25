extends GutTest
## The hair at each level of the player's anti-aliasing (#212;
## scenes/characters/painterly_hair_strands.gdshader; docs/design/hair.md):
## alpha to coverage with MSAA, and a plain cut, its fallback, without. The game
## tells the shader through the global uniform msaa_samples (GraphicsApplier).
## What the hair looks like is rendered only with a display (xvfb-run, not
## --headless).

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const ENVIRONMENT := preload("res://scenes/env/world_environment.tscn")
const SHADER := preload("res://scenes/characters/painterly_hair_strands.gdshader")
## Its fragment(), which the trial of a smoother light shares (#284).
const FRAGMENT := preload("res://scenes/characters/painterly_hair_strands.gdshaderinc")
const SAMPLES := &"msaa_samples"

var _settings: Node


func before_all() -> void:
	_settings = get_tree().root.get_node("GameSettings")


func after_each() -> void:
	_settings.reset()


func test_the_shader_has_alpha_to_coverage_and_the_fallback() -> void:
	assert_string_contains(SHADER.code, "render_mode cull_disabled, alpha_to_coverage;")
	assert_string_contains(SHADER.code, "#include \"%s\"" % FRAGMENT.resource_path)
	assert_string_contains(FRAGMENT.code, "global uniform int msaa_samples;")
	assert_string_contains(FRAGMENT.code, "if (msaa_samples < 2) {")
	assert_true(ProjectSettings.has_setting("shader_globals/msaa_samples"))


func test_the_hair_falls_back_without_msaa_and_only_then() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(320, 320)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.add_to_group(GraphicsApplier.VIEWPORT_GROUP)
	add_child_autofree(viewport)
	viewport.add_child(ENVIRONMENT.instantiate())
	var model: Node3D = BASE_BODY.instantiate()
	viewport.add_child(model)
	var looks := CharacterAppearance.preset("human")
	looks.hair = "hair_wavy_long"
	assert_true(looks.apply(model))
	var camera := Camera3D.new()
	camera.fov = 30.0
	viewport.add_child(camera)
	camera.look_at_from_position(Vector3(0.0, 1.55, 1.2), Vector3(0.0, 1.5, 0.0))
	camera.current = true
	if DisplayServer.get_name() == "headless":
		pass_test("headless: the hair is rendered only with a display")
		return
	for level: String in ["off", "2x", "4x", "8x"]:
		_settings.set_value("msaa", level)
		var samples: int = GraphicsApplier.MSAA_SAMPLES[level]
		var image := await _frame(viewport)
		# The same frame with the shader told otherwise: the fallback with
		# MSAA, and alpha to coverage without.
		RenderingServer.global_shader_parameter_set(SAMPLES, 4 if samples == 1 else 1)
		var other := await _frame(viewport)
		# And with the shader told another number of samples that means the
		# same.
		RenderingServer.global_shader_parameter_set(SAMPLES, 0 if samples == 1 else 16)
		var same := await _frame(viewport)
		RenderingServer.global_shader_parameter_set(SAMPLES, samples)
		var changed := _changed(image, other)
		gut.p("MSAA %s: %d pixels differ between the fallback and alpha to coverage" % [level, changed])
		assert_gt(changed, 100, "MSAA %s: the hair is not drawn the other way" % level)
		assert_eq(_changed(image, same), 0, "MSAA %s: the hair is drawn its own way" % level)


func _frame(viewport: SubViewport) -> Image:
	await wait_process_frames(3)
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()


## How many pixels differ visibly between two images of one size.
func _changed(a: Image, b: Image) -> int:
	var count := 0
	for y in a.get_height():
		for x in a.get_width():
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.05:
				count += 1
	return count
