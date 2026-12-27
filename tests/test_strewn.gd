extends GutTest
## What lies on the ground of the open world (StrewnField and StrewnMeshes, #337; docs/design/world-building.md, "What lies
## on the ground"), on a small ground that this test makes, of 256 x 256 m: strips of beach, shingle and snow, on which
## nothing lies, one behind the other, that all come up out of the sea in the west, with a road across them and a steep wall in the east.
##
## Where each thing lies is worked out on the GPU by scenes/world/grass_tufts.glsl: those tests need a display (xvfb-run, and
## not --headless). Without one they only see that the shader is there, the map that it goes by, and the data.

const SPACING := 2.0
const SIDE := 128
const STRIPS: Array[String] = ["beach", "shingle", "snow"]
const WIDE := 85.4
const SHORE_X := 60.0
const ROAD_X := 151.0
const WALL := Vector2(200.0, 212.0)

var _terrain: Terrain3D
var _water: WaterLevel
var _half := 0.0


func before_all() -> void:
	_terrain = Terrain3D.new()
	_terrain.vertex_spacing = SPACING
	_terrain.free_editor_textures = false
	GroundMix.lay_on(_terrain, 0.0)
	add_child(_terrain)
	_terrain.set_clipmap_target(_terrain)
	_terrain.change_region_size(SIDE)
	var ids := GroundMix.grounds()
	_half = GroundMix.read().painted.road.road / 2.0
	var region := Terrain3DRegion.new()
	region.location = Vector2i.ZERO
	region.region_size = SIDE
	region.vertex_spacing = SPACING
	region.color_map = Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	var control := PackedInt32Array()
	for z in SIDE:
		for x in SIDE:
			var at := Vector2(x, z) * SPACING
			heights.append(clampf((at.x - SHORE_X) * 0.05, -3.0, 3.0) + 0.25 * sin(at.x / 3.1) * cos(at.y / 4.3) * smoothstep(120.0, 130.0, at.x)
					+ 16.0 * smoothstep(WALL.x, WALL.y, at.x))
			var ground := ids.find(STRIPS[mini(int(at.y / WIDE), STRIPS.size() - 1)])
			var road := absf(at.x - ROAD_X) < _half + 3.3
			control.append(Terrain3DUtil.enc_base(ground) | (Terrain3DUtil.enc_overlay(ids.find("road")) | Terrain3DUtil.enc_blend(128) if road else Terrain3DUtil.enc_overlay(ground)))
			var across := clampf((at.x - ROAD_X) / _half, -GrassMap.NO_ROAD, GrassMap.NO_ROAD)
			region.color_map.set_pixel(x, z, Color(0.5 + 0.5 * across / GrassMap.NO_ROAD, 0.5, 1.0, 0.5))
	region.height_map = Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF, heights.to_byte_array())
	region.control_map = Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF, control.to_byte_array())
	region.calc_height_range()
	_terrain.data.add_region(region)
	_water = WaterLevel.new()
	_water.terrain = _terrain
	_water.sea_level = 0.0


func after_all() -> void:
	_water.free()
	_terrain.free()
	get_node("/root/GameSettings").reset()


func before_each() -> void:
	get_node("/root/GameSettings").reset()


func _middle(strip: String, x: float) -> Vector3:
	return Vector3(x, 0.0, (STRIPS.find(strip) + 0.5) * WIDE)


## A field whose camera looks down on [param place].
func _field(place: Vector3, random_seed := 1) -> GrassField:
	var camera := Camera3D.new()
	camera.fov = 90.0
	add_child_autofree(camera)
	var ground := GroundHeight.at(_terrain, place, 0.0)
	camera.look_at_from_position(Vector3(place.x, ground + 8.0, place.z), Vector3(place.x, ground, place.z), Vector3.FORWARD)
	camera.make_current()
	var field := GrassField.new()
	add_child_autofree(field)
	field.begin(_terrain, _water, camera, random_seed)
	field.snap()
	return field


## How high the ground's mesh is there: between its vertices it is two triangles, whose common side goes from the first corner
## to the last. GroundHeight has the mean of the corners, which is up to some centimetres off: too much for a shell.
func _drawn_height(place: Vector3) -> float:
	var at := Vector2(place.x, place.z) / SPACING
	var corner := at.floor()
	var part := at - corner
	var height := func(offset: Vector2) -> float: return GroundHeight.at(_terrain, Vector3(corner.x + offset.x, 0, corner.y + offset.y) * SPACING, 0.0)
	var low: float = height.call(Vector2.ZERO)
	var high: float = height.call(Vector2.ONE)
	var other: float = height.call(Vector2.RIGHT if part.x > part.y else Vector2.DOWN)
	return low + ((other - low) * part.x + (high - other) * part.y if part.x > part.y else (high - other) * part.x + (other - low) * part.y)


func _has_no_gpu() -> bool:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: things are listed only with a display")
		return true
	return false


func test_the_data_is_all_right() -> void:
	var strewn := StrewnField.read()
	assert_eq(StrewnField.problems(strewn), PackedStringArray())
	var mix := GroundMix.read()
	for ground: String in ["beach", "shingle"]:
		assert_gte(strewn.grounds[ground].size(), 3, "%s has three kinds of things at least" % ground)
	assert_eq(mix.painted.beach.tufts, "dune", "and dune grass behind the beach")


func test_what_is_wrong_with_the_data_is_said() -> void:
	var problems := StrewnField.problems({
		"grounds": {"moor": [], "beach": ["shells", "gold"], "snow": ["shells", "shells"]},
		"things": {"shells": {"shape": "clam", "each": 30, "size": [1], "colour": 1}},
	})
	for part: String in ["no such ground: moor", "something unknown: \"gold\"", "no known shape: \"clam\"", "unknown setting: colour",
			"needs 2 numbers for size", "on snow lies more than there are cells for"]:
		assert_true(Array(problems).any(func(problem: String) -> bool: return problem.contains(part)), part)


func test_a_kind_goes_in_the_widest_grid_that_has_room_for_it() -> void:
	assert_eq(StrewnField.grid_of(0.1), 0)
	assert_eq(StrewnField.grid_of(2.0), 1)
	assert_eq(StrewnField.grid_of(20.0), 2)
	for grid in StrewnField.GRIDS.size() - 1:
		assert_gt(StrewnField.GRIDS[grid][1], StrewnField.GRIDS[grid + 1][1], "and is seen farther away there")


func test_every_shape_is_a_metre_long_and_stands_on_the_ground() -> void:
	var meshes := StrewnMeshes.all()
	assert_eq(meshes.size(), StrewnMeshes.COUNT)
	var named := 0
	for shape: String in StrewnMeshes.SHAPES:
		assert_eq(StrewnMeshes.SHAPES[shape][0], named, shape)
		named += StrewnMeshes.SHAPES[shape][1]
	assert_eq(named, StrewnMeshes.COUNT, "each has a name")
	for i in meshes.size():
		var box := meshes[i].get_aabb()
		assert_almost_eq(box.size.x, 1.0, 0.001, "mesh %d" % i)
		assert_almost_eq(box.position.y, 0.0, 0.001, "mesh %d" % i)
		assert_almost_eq(box.get_center().x, 0.0, 0.001, "mesh %d" % i)
		assert_lte(meshes[i].surface_get_array_index_len(0) / 3, 400, "few triangles: there are thousands")


func test_the_shader_takes_the_things_as_they_are_given() -> void:
	var file: RDShaderFile = load("res://scenes/world/grass_tufts.glsl")
	assert_eq(file.get_version_list().size(), 3)
	for version in file.get_version_list():
		assert_eq(file.get_spirv(version).compile_error_compute, "", version)
	var code := FileAccess.get_file_as_string("res://scenes/world/grass_tufts.glsl")
	assert_eq(code.get_slice("struct Thing {", 1).get_slice("};", 0).count("\tvec4 "), StrewnField.THING_SIZE)
	assert_string_contains(code, "Thing things[%d];" % StrewnField.MAX_THINGS)
	assert_string_contains(code, "const int SHAPES = %d;" % StrewnMeshes.COUNT)
	assert_string_contains(code, "vec4 on_ground[%d];" % GroundMix.MAX_PAINTED)
	assert_eq(StrewnField.ROOM.size(), StrewnMeshes.COUNT)
	var heights := PackedFloat32Array()
	heights.resize(StrewnMeshes.COUNT)
	heights.fill(0.5)
	var room := PackedInt32Array()
	room.resize(StrewnMeshes.COUNT)
	var numbers := StrewnField.numbers("medium", 0.0, heights, room)
	assert_eq(numbers.size(), 16 * (2 + StrewnMeshes.COUNT + GroundMix.MAX_PAINTED + StrewnField.THING_SIZE * StrewnField.MAX_THINGS))


## As the map has it, which the GPU goes by: nothing may lie in the sea nor beside it.
func test_the_map_says_where_something_may_lie() -> void:
	var map := GrassMap.new(_terrain, _water)
	map.move_to(Vector3(128, 0, 128))
	map.work()
	var z := int(_middle("beach", 0).z / SPACING)
	var dune := 0.0
	for x in SIDE:
		var at := GrassMap.texel(Vector2i(x, z))
		var height := GroundHeight.at(_terrain, Vector3(x * SPACING, 0, z * SPACING), 0.0)
		if height < 0.0:
			assert_eq(map.gathers[at], 0, "in the sea")
		elif height > 0.6:
			assert_eq(map.gathers[at], 255, "on land")
		if height < 1.7:
			assert_eq(map.land[at + 3], 0.0, "dune grass stands above the tides")
		elif height > 2.3 and x * SPACING < ROAD_X - 10.0:
			dune = maxf(dune, map.land[at + 3])
	assert_gt(dune, 0.0, "and there it does")
	var road := GrassMap.texel(Vector2i(int(ROAD_X / SPACING), z))
	assert_almost_eq(map.lies[road + 3], _half, 0.001, "and how wide the road is")
	assert_eq(map.lies[GrassMap.texel(Vector2i(50, z)) + 3], 0.0)


func test_the_graphics_settings_say_how_much_there_is() -> void:
	assert_eq(StrewnField.QUALITY.keys(), SettingsCatalog.choice_values(SettingsCatalog.find("lod")))
	var settings: Node = get_node("/root/GameSettings")
	var field := _field(_middle("shingle", 175))
	var before := 0
	for preset: String in ["low", "medium", "ultra"]:
		settings.set_values(SettingsCatalog.PRESETS[preset])
		if RenderingServer.get_rendering_device() == null:
			continue
		await wait_process_frames(4)
		var all := 0
		for count in field.strewn.count():
			all += count
		assert_gt(all, before, "%s has more than the one before" % preset)
		before = all
	if RenderingServer.get_rendering_device() != null:
		field.hide()
		assert_eq(field.strewn.count().size(), 0, "and without the grass there is nothing")
		field.show()
		await wait_process_frames(4)
		assert_gt(field.strewn.count().size(), 0)


func test_things_lie_on_the_ground_and_nowhere_else() -> void:
	if _has_no_gpu():
		return
	var meshes := StrewnMeshes.all()
	var corners: Array[PackedVector3Array] = []
	for mesh in meshes:
		corners.append(mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
	for strip: String in ["beach", "shingle"]:
		for x: float in [75.0, ROAD_X, 206.0]:
			var field := _field(_middle(strip, x))
			await wait_process_frames(4)
			var shapes := {}
			var floats := 0
			var buried := 0
			var looked := 0
			var strays := PackedStringArray()
			var drawn := field.strewn.drawn()
			for mesh in drawn.size():
				for i in drawn[mesh].size():
					var lies: Transform3D = drawn[mesh][i]
					var at := lies.origin
					shapes[mesh] = true
					if at.x < 1 or at.z < 1 or at.x > 253 or at.z > 253:
						continue
					var ground := GroundHeight.at(_terrain, at)
					if _water.at(at) != null or ground < 0.02:
						strays.append("in the sea at %s" % at)
					if at.z > 2.0 * WIDE + 4.0:
						strays.append("on the snow at %s" % at)
					if absf(at.x - ROAD_X) < _half:
						strays.append("on the road at %s" % at)
					if at.x > 204 and at.x < 208:
						strays.append("on the wall at %s" % at)
					if i % 9 != 0:
						continue
					looked += 1
					var lowest := INF
					var highest := -INF
					for corner in corners[mesh]:
						var place := lies * corner
						var above := place.y - _drawn_height(place)
						lowest = minf(lowest, above)
						highest = maxf(highest, above)
					floats += int(lowest > 0.004)
					buried += int(highest < 0.0)
			assert_eq(strays, PackedStringArray(), "%s, %d" % [strip, x])
			assert_eq(floats, 0, "none floats: %s, %d" % [strip, x])
			assert_lte(buried, looked / 20, "and one sees them: %s, %d" % [strip, x])
			if x == 206.0:
				gut.p("%s: shapes %s, %d looked at" % [strip, shapes.keys(), looked])
			if x == ROAD_X:
				assert_gt(looked, 0, "there are some beside the road on the %s" % strip)
			field.free()


func test_weed_and_shells_lie_along_the_high_water_line() -> void:
	if _has_no_gpu():
		return
	var field := _field(_middle("beach", 82))
	await wait_process_frames(4)
	var drawn := field.strewn.drawn()
	for shape: String in ["seaweed", "fan_shell", "driftwood"]:
		var heights := []
		for mesh in range(StrewnMeshes.SHAPES[shape][0], StrewnMeshes.SHAPES[shape][0] + StrewnMeshes.SHAPES[shape][1]):
			for lies: Transform3D in drawn[mesh]:
				# On the shingle, too, lies wood.
				if lies.origin.z < WIDE - 6.0:
					heights.append(lies.origin.y)
		if heights.size() < 5:
			fail_test("hardly any %s: %d" % [shape, heights.size()])
			continue
		heights.sort()
		assert_between(heights[heights.size() / 2], 0.5, 1.7, "%s: half of the %d lie above that" % [shape, heights.size()])


func test_the_same_things_lie_there_whenever_one_comes_back() -> void:
	if _has_no_gpu():
		return
	var found := []
	for random_seed: int in [1, 1, 2]:
		var field := _field(_middle("shingle", 175), random_seed)
		await wait_process_frames(4)
		var places := []
		for of_mesh in field.strewn.drawn():
			for lies: Transform3D in of_mesh:
				places.append(lies.origin)
		places.sort()
		found.append(places)
		field.free()
	assert_gt(found[0].size(), 100)
	assert_eq(found[0], found[1], "the same seed gives the same places")
	assert_ne(found[0], found[2], "and another seed others")
	# In groups: how much the number on a square metre differs. If they lay evenly that would be less than its mean, for no cell has two.
	var on_metre := {}
	for place: Vector3 in found[0]:
		if absf(place.x - 175.0) < 7.0 and absf(place.z - _middle("shingle", 175).z) < 7.0:
			var metre := Vector2i(floori(place.x), floori(place.z))
			on_metre[metre] = on_metre.get(metre, 0) + 1
	var mean := 0.0
	for metre: Vector2i in on_metre:
		mean += on_metre[metre] / 196.0
	var differs := 0.0
	for metre: Vector2i in on_metre:
		differs += pow(on_metre[metre] - mean, 2.0) / 196.0
	differs += (196 - on_metre.size()) / 196.0 * mean * mean
	assert_gt(differs, 1.2 * mean, "in groups")
