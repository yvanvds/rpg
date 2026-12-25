extends GutTest
## Per-instance wear on props (#89; docs/design/art-direction.md):
## PropCondition (scripts/world/prop_condition.gd) sets the painterly prop
## shader's instance uniform `wear`, which weathers the prop through its
## condition mask (R cavities, G edges, B metal). A prop without a mask
## shows no wear.
##
## The render tests draw a box in the prop shader at wear 0 and 1, with and
## without a mask. Run with a display (xvfb-run, not --headless) to render
## them; headless, they check the scene only.

const SHADER := preload("res://scenes/world/painterly_prop.gdshader")
const GLASS := preload("res://scenes/world/painterly_glass.gdshader")
## A prop with glass, whose wear and flame are its instance's (#317).
const LANTERN := preload("res://assets/generated/test3d_01/lantern_brass_1.glb")
const ENVIRONMENT := preload("res://scenes/env/world_environment.tscn")
const VIEW_SIZE := Vector2i(160, 160)


func _prop_material() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"tint", Color(0.55, 0.35, 0.2))
	return material


func _box(material: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.material_override = material
	return mesh


## A condition mask of one colour: every texel a cavity, an edge and metal
## by [param mask]'s channels.
func _mask(mask: Color) -> ImageTexture:
	var image := Image.create(16, 16, true, Image.FORMAT_RGB8)
	image.fill(mask)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func test_the_shader_has_a_condition_mask_and_an_instance_wear() -> void:
	var names: Array[String] = []
	for uniform in SHADER.get_shader_uniform_list(true):
		names.append(uniform.name)
	for uniform in ["condition_mask", "grime_color", "grime_strength", "scuff_color", "scuff_strength",
			"rust_color", "rust_strength", "wear_desaturation"]:
		assert_has(names, uniform, "the prop shader has %s" % uniform)
	assert_true(RegEx.create_from_string("instance uniform float wear\\b").search(SHADER.code) != null,
			"wear is an instance uniform, so instances share one material")
	assert_true(RegEx.create_from_string("uniform sampler2D condition_mask\\s*:[^;]*hint_default_transparent").search(SHADER.code) != null,
			"an unset mask is transparent, and its alpha gates the wear: no mask, no wear")
	assert_string_contains(SHADER.code, "* mask.a", false)


func test_two_instances_of_one_material_hold_different_wear() -> void:
	var material := _prop_material()
	var new_crate := _box(material)
	var old_crate := _box(material)
	add_child_autofree(new_crate)
	add_child_autofree(old_crate)
	PropCondition.set_wear(new_crate, 0.1)
	PropCondition.set_wear(old_crate, 0.9)
	assert_almost_eq(float(new_crate.get_instance_shader_parameter(&"wear")), 0.1, 0.0001)
	assert_almost_eq(float(old_crate.get_instance_shader_parameter(&"wear")), 0.9, 0.0001)
	assert_almost_eq(PropCondition.get_wear(new_crate), 0.1, 0.0001)
	assert_almost_eq(PropCondition.get_wear(old_crate), 0.9, 0.0001)
	assert_same(new_crate.material_override, old_crate.material_override, "they still share one material")


func test_glass_gets_dirty_with_its_prop_and_shines_by_itself() -> void:
	for uniform: String in ["wear", "burning"]:
		assert_true(RegEx.create_from_string("instance uniform float %s\\b" % uniform).search(GLASS.code) != null, uniform)
	# On one mesh, so what is an instance's own has a place that means the same, or nothing, to the other.
	var places := {}
	for shader: Shader in [SHADER, GLASS]:
		for found in RegEx.create_from_string("instance uniform float (\\w+)[^=]*instance_index\\((\\d)\\)").search_all(shader.code):
			assert_eq(places.get_or_add(found.get_string(2), found.get_string(1)), found.get_string(1))
	assert_eq(places, {"0": "wear", "1": "brightness", "2": "burning"})
	var lantern: Node3D = LANTERN.instantiate()
	var other: Node3D = LANTERN.instantiate()
	add_child_autofree(lantern)
	add_child_autofree(other)
	var mesh: MeshInstance3D = lantern.find_children("*", "MeshInstance3D", true, false)[0]
	var shaders := range(mesh.mesh.get_surface_count()).map(func(surface: int) -> Shader: return (mesh.get_active_material(surface) as ShaderMaterial).shader)
	assert_eq(shaders, [SHADER, GLASS], "brass, and panes")
	PropCondition.set_wear(lantern, 0.6)
	mesh.set_instance_shader_parameter(&"burning", 2.0)
	assert_almost_eq(PropCondition.get_wear(lantern), 0.6, 0.0001)
	assert_eq(PropCondition.get_wear(other), 0.0)
	var unlit: MeshInstance3D = other.find_children("*", "MeshInstance3D", true, false)[0]
	assert_eq(unlit.get_instance_shader_parameter(&"burning"), null, "one lantern burns, not every one")


func test_wear_is_set_on_every_mesh_of_a_prop_and_clamped() -> void:
	var prop := Node3D.new()
	var body := _box(_prop_material())
	var lid := _box(_prop_material())
	prop.add_child(body)
	body.add_child(lid)
	add_child_autofree(prop)
	assert_eq(PropCondition.get_wear(prop), 0.0, "a prop is new until its wear is set")
	PropCondition.set_wear(prop, 1.7)
	for mesh in [body, lid]:
		assert_almost_eq(float(mesh.get_instance_shader_parameter(&"wear")), 1.0, 0.0001, "clamped to 1")
	PropCondition.set_wear(prop, -2.0)
	assert_almost_eq(PropCondition.get_wear(prop), 0.0, 0.0001, "clamped to 0")
	assert_eq(PropCondition.meshes(autofree(Node3D.new())).size(), 0)
	assert_eq(PropCondition.get_wear(autofree(Node3D.new())), 0.0, "no mesh, no wear")


func test_a_prop_without_a_mask_renders_and_shows_no_wear() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(VIEW_SIZE.x * 2, VIEW_SIZE.y)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child_autofree(viewport)
	var environment := ENVIRONMENT.instantiate()
	viewport.add_child(environment)
	var sun: DirectionalLight3D = environment.get_node("Sun")
	sun.shadow_enabled = false
	sun.basis = Basis.looking_at(Vector3(1.0, -0.55, -0.45))

	# A box without a mask (as every prop made before #89) and one with a
	# mask that marks everything, each drawn at wear 0 and then at wear 1,
	# in the same place, so only the wear differs between the two frames.
	var plain := _prop_material()
	var masked := _prop_material()
	masked.set_shader_parameter(&"condition_mask", _mask(Color(1.0, 1.0, 1.0)))
	assert_null(plain.get_shader_parameter(&"condition_mask"), "the plain material has no mask")
	var boxes: Array[MeshInstance3D] = []
	for i in 2:
		var box := _box(plain if i == 0 else masked)
		box.position = Vector3((i - 0.5) * 1.6, 0.0, 0.0)
		box.rotation_degrees.y = 30.0
		viewport.add_child(box)
		boxes.append(box)

	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.6
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	viewport.add_child(camera)
	camera.position = Vector3(0.0, 1.0, 4.0)
	camera.look_at(Vector3.ZERO)
	camera.current = true

	if DisplayServer.get_name() == "headless":
		for box in boxes:
			PropCondition.set_wear(box, 1.0)
		assert_eq(PropCondition.get_wear(boxes[0]), 1.0)
		pass_test("headless: the boxes are rendered only with a display")
		return
	var frames: Array[Image] = []
	for wear in [0.0, 1.0]:
		for box in boxes:
			PropCondition.set_wear(box, wear)
		await wait_process_frames(3)
		await RenderingServer.frame_post_draw
		frames.append(viewport.get_texture().get_image())
	var panels: Array[Image] = []  # plain new, masked new, plain worn, masked worn
	for frame in frames:
		for i in 2:
			panels.append(frame.get_region(Rect2i(Vector2i(VIEW_SIZE.x * i, 0), VIEW_SIZE)))
	assert_gt(_coverage(panels[0]), 0.05, "the maskless prop renders")
	assert_almost_eq(_difference(panels[2], panels[0]), 0.0, 0.002, "without a mask, wear changes nothing")
	assert_gt(_difference(panels[3], panels[1]), 0.01, "with a mask, wear weathers the prop")


## The share of [param image] that isn't the sky: pixels far from its
## top-left corner's colour.
func _coverage(image: Image) -> float:
	var sky := image.get_pixel(0, 0)
	var hit := 0
	var count := 0
	for y in range(0, image.get_height(), 4):
		for x in range(0, image.get_width(), 4):
			var c := image.get_pixel(x, y)
			if absf(c.r - sky.r) + absf(c.g - sky.g) + absf(c.b - sky.b) > 0.1:
				hit += 1
			count += 1
	return float(hit) / count


## The mean difference of two images of the same size, per channel, 0 to 1.
func _difference(a: Image, b: Image) -> float:
	var total := 0.0
	var count := 0
	for y in range(0, a.get_height(), 4):
		for x in range(0, a.get_width(), 4):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			total += absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)
			count += 3
	return total / count
