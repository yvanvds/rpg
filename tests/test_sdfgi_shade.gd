extends GutTest
## Skin and bark keep their own colour in shade with global illumination on
## (#251; docs/DESIGN.md, "Settings"): SDFGI replaces the ambient light with
## darker light in the ground's colour, and the painterly shaders fill the
## shade (painterly_gi_fill(), scenes/shaders/painterly_light.gdshaderinc).
## How it looks is rendered only with a display (xvfb-run, not --headless):
## a character and an oak's bark, on dirt and on grass, by day and at dusk,
## compared with the same view without SDFGI. The views are saved as
## user://screenshots/sdfgi_shade_*.png.

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const ENVIRONMENT := preload("res://scenes/env/world_environment.tscn")
const BARK := preload("res://scenes/world/painterly_prop.gdshader")
const SHADERS: Array[String] = [
	"res://scenes/characters/painterly.gdshaderinc",
	"res://scenes/characters/painterly_hair_strands.gdshader",
	"res://scenes/world/painterly_prop.gdshader",
	"res://scenes/world/painterly_foliage.gdshader",
]
const SIZE := Vector2i(240, 320)
const GROUNDS := {"dirt": Color(0.55, 0.4, 0.27), "grass": Color(0.36, 0.55, 0.3)}
## Hour -> the sun's colour then (SunCycle).
const SUNS := {"day": Color(1.0, 0.94, 0.84), "dusk": Color(1.0, 0.71, 0.53)}
const BARK_COLOR := Color(0.42, 0.32, 0.23)
## Frames SDFGI needs to settle.
const SETTLE_FRAMES := 60
## How far the shade's colour may move (its red and blue shares of the whole,
## the largest change), and how much darker it may get.
const MAX_SHIFT := 0.025
const MIN_BRIGHTNESS := 0.75

var _settings: Node


func before_all() -> void:
	_settings = get_tree().root.get_node("GameSettings")


func after_each() -> void:
	_settings.reset()


func test_every_painterly_shader_fills_the_shade() -> void:
	for path in SHADERS:
		assert_true(FileAccess.get_file_as_string(path).contains(
				"DIFFUSE_LIGHT += painterly_gi_fill(light, LIGHT_IS_DIRECTIONAL)"), path)


func test_shaded_skin_and_bark_keep_their_colour() -> void:
	if DisplayServer.get_name() == "headless":
		pass_test("headless: the shade is rendered only with a display")
		return
	var viewport := SubViewport.new()
	viewport.size = SIZE
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.add_to_group(GraphicsApplier.VIEWPORT_GROUP)
	add_child_autofree(viewport)
	var environment := ENVIRONMENT.instantiate()
	viewport.add_child(environment)
	# From behind the character, so what the camera sees is in shade.
	var sun: DirectionalLight3D = environment.get_node("Sun")
	sun.look_at_from_position(Vector3(4.0, 8.0, -10.0), Vector3.ZERO)
	var ground := StandardMaterial3D.new()
	ground.roughness = 1.0
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.mesh.size = Vector2(60.0, 60.0)
	floor_mesh.material_override = ground
	viewport.add_child(floor_mesh)
	var model: Node3D = BASE_BODY.instantiate()
	viewport.add_child(model)
	assert_true(CharacterAppearance.preset("human").apply(model))
	var trunk := MeshInstance3D.new()
	trunk.mesh = CylinderMesh.new()
	trunk.mesh.top_radius = 0.2
	trunk.mesh.bottom_radius = 0.2
	trunk.position = Vector3(0.75, 1.0, 0.0)
	var bark := ShaderMaterial.new()
	bark.shader = BARK
	bark.set_shader_parameter("tint", BARK_COLOR)
	trunk.material_override = bark
	viewport.add_child(trunk)
	var camera := Camera3D.new()
	camera.fov = 45.0
	viewport.add_child(camera)
	camera.look_at_from_position(Vector3(0.3, 1.2, 3.0), Vector3(0.3, 0.95, 0.0))
	camera.current = true

	var body: MeshInstance3D = model.find_child("Body", true, false)
	var areas := {"skin": await _area_of(viewport, body), "bark": await _area_of(viewport, trunk)}
	for on: String in GROUNDS:
		ground.albedo_color = GROUNDS[on]
		for at: String in SUNS:
			sun.light_color = SUNS[at]
			_settings.set_value("gi", "off")
			var without := await _frame(viewport, 3)
			_settings.set_value("gi", "sdfgi")
			var with := await _frame(viewport, SETTLE_FRAMES)
			_save(without, "%s_%s_off" % [on, at])
			_save(with, "%s_%s_sdfgi" % [on, at])
			for what: String in areas:
				var was := _mean(without, areas[what])
				var now := _mean(with, areas[what])
				var shift := maxf(absf(_share(now, now.r) - _share(was, was.r)), absf(_share(now, now.b) - _share(was, was.b)))
				gut.p("%s on %s, %s: %s without, %s with SDFGI, shift %.3f" % [what, on, at, was, now, shift])
				assert_lt(shift, MAX_SHIFT, "%s on %s, %s: its colour" % [what, on, at])
				assert_gt(now.get_luminance() / was.get_luminance(), MIN_BRIGHTNESS,
						"%s on %s, %s: its brightness" % [what, on, at])


## The pixels [param mesh] covers.
func _area_of(viewport: SubViewport, mesh: MeshInstance3D) -> Array[Vector2i]:
	var own := mesh.material_override
	var marker := StandardMaterial3D.new()
	marker.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.albedo_color = Color.MAGENTA
	mesh.material_override = marker
	var image := await _frame(viewport, 3)
	mesh.material_override = own
	var area: Array[Vector2i] = []
	for y in image.get_height():
		for x in image.get_width():
			var pixel := image.get_pixel(x, y)
			if pixel.r > 0.6 and pixel.b > 0.6 and pixel.g < 0.35:
				area.append(Vector2i(x, y))
	assert_gt(area.size(), 500, "%s is in view" % mesh.name)
	return area


func _mean(image: Image, area: Array[Vector2i]) -> Color:
	var sum := Color(0, 0, 0, 0)
	for at in area:
		sum += image.get_pixelv(at)
	return sum / area.size()


func _share(color: Color, channel: float) -> float:
	return channel / (color.r + color.g + color.b)


func _frame(viewport: SubViewport, frames: int) -> Image:
	await wait_process_frames(frames)
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()


func _save(image: Image, file: String) -> void:
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	image.save_png("user://screenshots/sdfgi_shade_%s.png" % file)
