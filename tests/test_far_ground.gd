extends GutTest
## What stands on a ridge far away stands on it as it is drawn (#472; docs/design/world-building.md, "In the game"): Terrain3D draws the far land with fewer vertices, and so a ridge
## between two of them metres lower than it is. TreeLists takes the trees, the dead wood and the rocks down with it.
##
## Where each is drawn is worked out on the GPU by scenes/world/trees.glsl: those tests need a display (xvfb-run, and not --headless).

const WORLD := "user://test_far_ground"
const SPACING := 2.0
const SIDE := 256
const LAND := 10.0
## A ridge from west to east, as high as this at [constant RIDGE_Z] and gone 12 m from there. The camera is at the origin: there a vertex is drawn every 32 m, at -1600 and -1632.
const RIDGE := 40.0
const RIDGE_Z := -1616.0
## The same ridge near by, where the ground is drawn as it is.
const NEAR_Z := -60.0

var _terrain: Terrain3D


func before_all() -> void:
	_terrain = Terrain3D.new()
	_terrain.vertex_spacing = SPACING
	_terrain.free_editor_textures = false
	add_child(_terrain)
	_terrain.set_clipmap_target(_terrain)
	_terrain.change_region_size(SIDE)
	for row in range(-4, 1):
		var heights := PackedFloat32Array()
		for z in SIDE:
			for x in SIDE:
				heights.append(_ground((row * SIDE + z) * SPACING))
		for column: int in [-1, 0]:
			var region := Terrain3DRegion.new()
			region.location = Vector2i(column, row)
			region.region_size = SIDE
			region.vertex_spacing = SPACING
			region.height_map = Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF, heights.to_byte_array())
			region.calc_height_range()
			_terrain.data.add_region(region, false)
	_terrain.data.update_maps()


func after_all() -> void:
	_terrain.free()
	get_node("/root/GameSettings").reset()


func _ground(z: float) -> float:
	return LAND + RIDGE * maxf(1.0 - minf(absf(z - RIDGE_Z), absf(z - NEAR_Z)) / 12.0, 0.0)


func _on_ground(z: float, x := 0.0) -> Vector3:
	return Vector3(x, _ground(z), z)


## A field with those [param trees] and that dead wood, seen from the origin.
func _seen(trees: Dictionary, lying := {}, on: Terrain3D = _terrain) -> TreeField:
	SmallForest.write(WORLD, trees, "small", lying)
	var field := TreeField.open(WORLD)
	add_child_autofree(field)
	field.quality = "ultra"  # So that none of a few trees is left out for being one of many.
	field.terrain = on
	var camera := Camera3D.new()
	add_child_autofree(camera)
	camera.far = 5000.0
	camera.look_at_from_position(Vector3(0, 30, 0), Vector3(0, 30, -100))
	field.begin(camera, null, null)
	await wait_process_frames(4)
	return field


## Of each that is drawn in the list [param which] of [param lists]: where it stands, and how much wider it is than its kind.
func _drawn(lists: TreeLists, which: int) -> Dictionary[Vector3, float]:
	var list := lists._lists[which]
	var numbers := RenderingServer.get_rendering_device().buffer_get_data(RenderingServer.multimesh_get_buffer_rd_rid(list)).to_float32_array()
	var found: Dictionary[Vector3, float] = {}
	for i in lists.count()[which]:
		var rows := numbers.slice(20 * i, 20 * i + 12)
		found[Vector3(rows[3], rows[7], rows[11])] = Vector3(rows[0], rows[4], rows[8]).length()
	return found


func test_the_shader_and_the_game_agree_on_the_ground() -> void:
	var code := FileAccess.get_file_as_string("res://scenes/world/trees.glsl")
	var numbers := 0
	for found in RegEx.create_from_string("vec4 \\w+(?:\\[(\\d+)\\])?;").search_all(code.get_slice("uniform Field {", 1).get_slice("} field;", 0)):
		numbers += maxi(found.get_string(1).to_int(), 1)
	assert_eq(numbers * 16, TreeField.FIELD_BYTES, "as many as the shader reads")
	assert_string_contains(code, "const int REGIONS = 32;")
	assert_eq(TreeLists.REGIONS, 32 * 32)
	assert_eq(_terrain.data.get_region_map().size(), TreeLists.REGIONS, "and as many as Terrain3D has")

	var camera := Camera3D.new()
	add_child_autofree(camera)
	var told := TreeField.seen_by(camera, null, "medium", _terrain).to_vector4_array()
	assert_eq(told.size() * 16, TreeField.FIELD_BYTES)
	assert_eq(told[-1], Vector4(0, 0, _terrain.mesh_size, SPACING))
	assert_eq(TreeField.seen_by(camera, null, "medium", null).to_vector4_array()[-1], Vector4.ZERO, "without a ground they stay where they are")


## The part of the ground's own shader that trees.glsl works out again: when that changes, for instance with another Terrain3D, look there too.
func test_the_ground_is_drawn_as_the_trees_expect() -> void:
	var code := FileAccess.get_file_as_string("res://scenes/world/ground.gdshader")
	for part: String in ["_target_pos", "_mesh_size", "_vertex_spacing"]:
		assert_string_contains(code, part)
	assert_eq(_terrain.mesh_size, 48, "a mesh with other levels")


func test_on_a_far_ridge_they_stand_on_the_ground_that_is_drawn() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: trees are listed only with a display")
		return
	var places: Array[Vector3] = [_on_ground(RIDGE_Z), _on_ground(RIDGE_Z + 96.0, 40.0), _on_ground(NEAR_Z - 90.0, 20.0)]
	var field := await _seen({"oak_tall": places})
	var pictures := _drawn(field._lists, -2 + field._lists._lists.size())
	assert_eq(pictures.size(), 2, "%s" % pictures)
	for place: Vector3 in pictures:
		assert_almost_eq(place.y, LAND, 0.05, "the ridge is not drawn there, and level ground is as high as it is: %s" % place)

	field = await _seen({"oak_tall": places}, {}, null)
	assert_has(_drawn(field._lists, -2 + field._lists._lists.size()).keys().map(func(place: Vector3) -> float: return snappedf(place.y, 0.1)), LAND + RIDGE, "without a ground at its own height")


func test_near_by_they_stand_where_they_are() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: trees are listed only with a display")
		return
	var field := await _seen({"oak_tall": [_on_ground(NEAR_Z)]})
	var heights: Array[float] = []
	for which in TreeLists.OF_KIND:
		for place: Vector3 in _drawn(field._lists, which):
			heights.append(place.y)
	assert_gt(heights.size(), 0)
	for height in heights:
		assert_almost_eq(height, LAND + RIDGE, 0.01)


## One knows each giant, and there are few of them: farther away the other trees are fewer and wider, and a giant stays as it is.
func test_a_giant_stays_as_wide_as_it_is() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: trees are listed only with a display")
		return
	var field := await _seen({"giant": [_on_ground(-1700.0)], "oak_tall": [_on_ground(-1700.0, 60.0)]})
	field.quality = "low"
	await wait_process_frames(4)
	var pictures := _drawn(field._lists, -2 + field._lists._lists.size())
	assert_eq(pictures.size(), 1, "the oak is left out, as four of five are: %s" % pictures)
	for place: Vector3 in pictures:
		assert_eq(place.x, 0.0)
		assert_almost_eq(pictures[place], 1.0, 0.001)


## A trunk is much thinner than a pixel that far away; without it a crown hangs in the air.
func test_a_far_tree_has_its_trunk() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: nothing is drawn")
		return
	const AWAY := 1700.0
	const PER_METRE := 771.0 / AWAY  # Pixels, as the player sees it at 1080p.
	var view := SubViewport.new()
	view.own_world_3d = true
	view.size = Vector2i(200, 200)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child_autofree(view)
	var camera := Camera3D.new()
	camera.fov = rad_to_deg(2.0 * atan(100.0 / 771.0))
	camera.far = 5000.0
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color.WHITE
	view.add_child(camera)
	SmallForest.write(WORLD, {"giant_young": [Vector3(0, 0, -AWAY)]})
	var field := TreeField.open(WORLD)
	view.add_child(field)
	field.quality = "ultra"
	field.begin(camera, null, null)
	for aside: float in [0.0, 0.7, 1.4]:
		camera.position = Vector3(aside, 10.0, 0.0)
		await wait_process_frames(4)
		await RenderingServer.frame_post_draw
		assert_eq(field.drawn()[4], 1, "it is drawn")
		var image := view.get_texture().get_image()
		# From below its crown, 8 m up, to a pixel above its foot, 10 m below the middle.
		for y in range(100 + ceili(2.0 * PER_METRE), 100 + floori(10.0 * PER_METRE) - 1):
			var dark := 0
			for x in image.get_width():
				dark += int(image.get_pixel(x, y).get_luminance() < 0.7)
			assert_between(dark, 1, 4, "row %d of the picture, from %.1f m aside" % [y, aside])
