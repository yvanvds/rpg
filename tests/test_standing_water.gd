extends GutTest
## The black pools of a swamp (#412; docs/design/world-building.md, "The parts of a forest"): the ground that is painted with fewer stones than none stands under
## dark water all year, and the ground beside it does not. On a small, flat ground of marsh that this test makes, 128 x 128 m, whose east half is a pool. It needs a display.

const SPACING := 2.0
const SIDE := 64
const HALF := SPACING * SIDE / 2.0

var _terrain: Terrain3D


func before_all() -> void:
	_terrain = Terrain3D.new()
	_terrain.vertex_spacing = SPACING
	_terrain.free_editor_textures = false
	_terrain.collision_mode = Terrain3DCollision.DISABLED
	GroundMix.lay_on(_terrain, -100.0)
	add_child(_terrain)
	_terrain.set_clipmap_target(_terrain)
	_terrain.change_region_size(SIDE)
	var control := PackedInt32Array()
	var marsh := Terrain3DUtil.enc_base(GroundMix.grounds().find("marsh"))
	for z in SIDE:
		for x in SIDE:
			# How many stones there are, from -15 to 15 in 5 bits, as tools/worldgen/paint.py writes it.
			control.append(marsh | (((-15 & 31) << 4) if x * SPACING > HALF else 0))
	var region := Terrain3DRegion.new()
	region.location = Vector2i.ZERO
	region.region_size = SIDE
	region.vertex_spacing = SPACING
	region.control_map = Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF, control.to_byte_array())
	_terrain.data.add_region(region)


func after_all() -> void:
	_terrain.free()


func test_a_pool_is_dark_and_the_marsh_beside_it_is_not() -> void:
	if RenderingServer.get_rendering_device() == null:
		pending("needs a renderer: xvfb-run")
		return
	var sun := DirectionalLight3D.new()
	add_child_autofree(sun)
	sun.look_at_from_position(Vector3.ZERO, Vector3(0.2, -1.0, 0.8))
	var view := SubViewport.new()
	view.size = Vector2i(320, 160)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child_autofree(view)
	var camera := Camera3D.new()
	view.add_child(camera)
	camera.look_at_from_position(Vector3(HALF, 24, HALF), Vector3(HALF, 0, HALF), Vector3.FORWARD)
	camera.make_current()
	_terrain.set_camera(camera)
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	var light := [0.0, 0.0]
	for y in 160:
		for x in 120:
			light[0] += image.get_pixel(x, y).srgb_to_linear().get_luminance()
			light[1] += image.get_pixel(319 - x, y).srgb_to_linear().get_luminance()
	gut.p("the marsh %.4f, the pool %.4f" % [light[0] / 19200.0, light[1] / 19200.0])
	assert_gt(light[0] / 19200.0, 0.01, "the marsh is lit")
	assert_lt(light[1], 0.4 * light[0], "the pool is dark")
