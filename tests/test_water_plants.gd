extends GutTest
## The plants in and by slow water in the game (WaterPlantField, #418; docs/design/world-building.md, "The water plants"), on a small ground that
## this test makes, of 256 x 256 m: a lake whose bed goes down from its shore in the south to the north, a road and a hamlet that reach into it, and
## a marsh in the south-east.
##
## Where each plant stands is worked out on the GPU by scenes/world/grass_tufts.glsl: those tests need a display (xvfb-run, and
## not --headless). Without one they only see that the shader is there, the maps that it goes by, and the data. They have settings of
## their own: what grows where in the world is not tested.

const SPACING := 2.0
const SIDE := 128
const LEVEL := 10.0
## The bed falls a metre in so many from there on; and up to there the land rises likewise.
const SHORE_Z := 120.0
const FALLS := 20.0
const ROAD_X := 171.0
const HAMLET := Vector3(60.0, 110.0, 18.0)
const MARSH: Array[Vector2] = [Vector2(190, 122), Vector2(250, 122), Vector2(250, 250), Vector2(190, 250)]
const TALL: Array[String] = ["reed", "bulrush"]
const LILIES: Array[String] = ["water_lily", "yellow_water_lily"]

var _terrain: Terrain3D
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
	var marsh := ids.find("marsh")
	for z in SIDE:
		for x in SIDE:
			var at := Vector2(x, z) * SPACING
			heights.append(LEVEL + clampf((at.y - SHORE_Z) / FALLS, -4.0, 1.0))
			var road := absf(at.x - ROAD_X) < _half + 3.3
			control.append(Terrain3DUtil.enc_base(marsh) | (Terrain3DUtil.enc_overlay(ids.find("road")) | Terrain3DUtil.enc_blend(128) if road else Terrain3DUtil.enc_overlay(marsh)))
			var across := clampf((at.x - ROAD_X) / _half, -GrassMap.NO_ROAD, GrassMap.NO_ROAD)
			region.color_map.set_pixel(x, z, Color(0.5 + 0.5 * across / GrassMap.NO_ROAD, 0.5, 1.0, 0.5))
	region.height_map = Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF, heights.to_byte_array())
	region.control_map = Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF, control.to_byte_array())
	region.calc_height_range()
	_terrain.data.add_region(region)


func after_all() -> void:
	_terrain.free()
	get_node("/root/GameSettings").reset()


func before_each() -> void:
	get_node("/root/GameSettings").reset()


## The lake of this ground, or, where it runs, a river as wide; [param to_sea] metres from the sea, whose level may be [param sea_level].
func _water(runs := 0.0, to_sea := 5000.0, sea_level := NAN) -> WaterLevel:
	var water := WaterLevel.new()
	autofree(water)
	water.terrain = _terrain
	water.sea_level = sea_level
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(256, 0, 0), Vector3(256, 0, 130), Vector3(0, 0, 130)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var flow := PackedVector2Array()
	var course := PackedFloat32Array()
	for i in 4:
		flow.append(Vector2(runs, 0))
		course.append_array([to_sea, 40.0, 2.0])
	arrays[Mesh.ARRAY_TEX_UV] = flow
	arrays[Mesh.ARRAY_CUSTOM0] = course
	water.add_mesh(Vector3(0, LEVEL, 0), AABB(Vector3.ZERO, Vector3(256, 0.1, 130)), arrays)
	return water


## Every plant along one kind of shore, everywhere where it may stand.
func _data() -> Dictionary:
	var given := Shores.read()
	var here := {}
	for id: String in given.plants:
		var depth := [0.0, 1.2] if id in TALL else [0.4, 2.0] if id in LILIES else [-0.6, 0.1]
		here[id] = {"each": 0.14, "cover": 0.6, "strays": 0.3, "depth": depth, "land": 0.0 if id in LILIES else 0.6, "land_cover": 0.5}
	given.shores = {"bare": {}, "all": here}
	given.waters = [{"in": ["fen"], "on_land": true, "shores": {"all": 1}}, {"shores": {"all": 1}}]
	return given


func _features() -> Dictionary:
	return {"fen": {"id": "fen", "type": "marsh", "outline": MARSH.map(func(corner: Vector2) -> Array: return [corner.x, corner.y])},
			"tarn": {"id": "tarn", "type": "lake", "center": [128, 60], "radius": 60}}


## A field whose camera looks down on [param place]. The hamlet has [param more] than its place.
func _field(place: Vector2, random_seed := 1, water: WaterLevel = null, high := 14.0, more := {}) -> GrassField:
	var camera := Camera3D.new()
	camera.fov = 90.0
	add_child_autofree(camera)
	camera.look_at_from_position(Vector3(place.x, LEVEL + high, place.y), Vector3(place.x, LEVEL, place.y), Vector3.FORWARD)
	camera.make_current()
	var field := GrassField.new()
	add_child_autofree(field)
	field.water_plants.data = _data()
	field.begin(_terrain, water if water != null else _water(), camera, random_seed)
	field.grow_by_water(Shores.new(_data(), _features()), {"settlements": [{"id": "hamlet", "at": [HAMLET.x, HAMLET.y], "radius": HAMLET.z}.merged(more)]})
	field.snap()
	return field


func _has_no_gpu() -> bool:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: plants are listed only with a display")
		return true
	return false


## The places of those that are drawn, by plant; the whole stands of those far away are "stands".
func _places(field: GrassField) -> Dictionary:
	var found := {"stands": []}
	var drawn := field.water_plants.drawn()
	var ids := field.water_plants.ids()
	for mesh in drawn.size():
		found.get_or_add(ids[mesh / 2] if mesh < 2 * ids.size() else "stands", []).append_array(drawn[mesh].map(func(stands: Transform3D) -> Vector3: return stands.origin))
	return found


func _has(problems: PackedStringArray, parts: Array) -> void:
	for part: String in parts:
		assert_true(Array(problems).any(func(problem: String) -> bool: return problem.contains(part)), "%s: %s" % [part, problems])


func test_the_data_is_all_right() -> void:
	assert_eq(WaterPlantField.problems(Shores.read()), PackedStringArray())


func test_what_is_wrong_with_the_data_is_said() -> void:
	_has(WaterPlantField.problems({"plants": {"triffid": {"size": [1], "colour": 1}}, "grounds": {"moor": 1.0},
			"shores": {"jungle": {"triffid": {"each": 40, "deep": 1}, "kelp": {}}}, "waters": [{"in": ["atlantis"], "shores": {"beach": 1}, "wide": 1}]}),
			["no such ground: moor", "plant triffid has no mesh", "unknown setting: colour", "needs 2 numbers for size", "unknown setting: deep", "no plant kelp on jungle",
			"more plants than there are cells for", "the shader has lists for %d" % WaterPlantField.MAX_PLANTS, "atlantis, which is no area", "no known kind of shore: beach",
			"unknown setting: wide"])


func test_the_shader_takes_the_plants_as_they_are_given() -> void:
	var file: RDShaderFile = load("res://scenes/world/grass_tufts.glsl")
	assert_eq(file.get_spirv(&"water").compile_error_compute, "")
	var code := FileAccess.get_file_as_string("res://scenes/world/grass_tufts.glsl").get_slice("#ifdef OF_WATER", 1)
	assert_string_contains(code, "const int PLANTS = %d;" % WaterPlantField.MAX_PLANTS)
	assert_string_contains(code, "const int SHAPES = %d;" % WaterPlantField.SHAPES)
	assert_string_contains(code, "vec4 on_ground[%d];" % WaterPlantField.MAX_GROUNDS)
	assert_string_contains(code, "Here on_shore[%d * PLANTS];" % WaterPlantField.MAX_SHORES)
	var each := code.get_slice("struct Plant {", 1).get_slice("};", 0).count("\tvec4 ")
	var each_here := code.get_slice("struct Here {", 1).get_slice("};", 0).count("\tvec4 ")
	var sizes := PackedVector2Array()
	sizes.resize(WaterPlantField.SHAPES)
	var stands := PackedInt32Array()
	stands.resize(WaterPlantField.MAX_PLANTS)
	assert_eq(WaterPlantField.numbers("medium", sizes, stands).size(), 16 * (2 + WaterPlantField.SHAPES + WaterPlantField.MAX_GROUNDS
			+ (each + each_here * WaterPlantField.MAX_SHORES) * WaterPlantField.MAX_PLANTS))
	assert_eq(WaterPlantField.QUALITY.keys(), SettingsCatalog.choice_values(SettingsCatalog.find("lod")))
	assert_lte(WaterPlantField.GRIDS[3][1], ShoreMap.reach() + ShoreMap.SPACING * ShoreMap.BLOCK, "the stands go no farther than their map")


## The first of "waters" that a place is in decides, and what its shores are goes in stretches.
func test_each_water_has_its_own_shores() -> void:
	var given := {"length": 40, "shores": {"reeds": {}, "lilies": {}, "bare": {}}, "waters": [
			{"in": ["tarn"], "shores": {"lilies": 1, "reeds": 1}}, {"in": ["fen"], "on_land": true, "shores": {"reeds": 1}},
			{"width": [10, 1000], "shores": {"bare": 1}}]}
	assert_eq(Shores.problems(given, _features()), PackedStringArray())
	var shores := Shores.new(given, _features())
	var water := WaterLevel.Water.new()
	water.kind = WaterLevel.LAKE
	var found := {}
	var changes := 0
	var last := 0
	for x in range(20, 240, 2):
		var number := shores.number_at(x, 60, water)
		found[number] = true
		changes += int(last != 0 and number != last)
		last = number
	var numbers := found.keys()
	numbers.sort()
	assert_eq(numbers, [1, 2], "reeds and lilies, and nothing else")
	assert_between(changes, 1, 14, "in stretches")
	water.kind = WaterLevel.RIVER
	water.width = 40.0
	assert_eq(shores.number_at(128, 60, water), 3, "a river through that lake is not the lake")
	assert_eq(shores.number_at(220, 200, water), 1, "but in the fen it is of the fen, whatever its width")
	water.width = 4.0
	assert_eq(shores.number_at(20, 200, water), 0, "a brook has none")
	water.width = 40.0
	water.to_sea = 20.0
	assert_eq(shores.number_at(128, 60, water), 0, "nor has the mouth of a river")
	water.kind = WaterLevel.SEA
	assert_eq(shores.number_at(220, 200, water), 0, "nor the sea")
	assert_eq(shores.number_on_land(220, 200, 1.0, 0.0), 1)
	assert_eq(shores.number_on_land(128, 60, 1.0, 0.0), 0)
	assert_eq(shores.number_on_land(220, 200, 0.1, 0.0), 0, "where the waves of the sea come")
	assert_eq(shores.number_on_land(220, 200, 0.1, NAN), 1, "without a sea")
	assert_true(shores.may_be_on_land(Rect2(200, 200, 10, 10)))
	assert_false(shores.may_be_on_land(Rect2(20, 20, 10, 10)))


## By their kinds, before all else; and the entries for those are for no other water.
func test_a_small_lake_has_the_shores_of_its_kind() -> void:
	var given := {"length": 40, "shores": {"reeds": {}, "lilies": {}}, "waters": [
			{"small_lakes": ["pool"], "shores": {"lilies": 1}}, {"small_lakes": ["cup"], "shores": {}}, {"in": ["tarn"], "shores": {"reeds": 1}}, {"shores": {"reeds": 1}}]}
	assert_eq(Shores.problems(given, _features()), PackedStringArray())
	var small := [{"kind": "pool", "level": 12.0, "box": [100, 40, 30, 30]}, {"kind": "cup", "level": 30.0, "box": [200, 40, 30, 30]}, {"kind": "puddle", "level": 5.0, "box": [20, 200, 30, 30]}]
	var shores := Shores.new(given, _features(), 1, small)
	var water := WaterLevel.Water.new()
	water.kind = WaterLevel.LAKE
	water.level = 12.0
	assert_eq(shores.number_at(110, 50, water), 2, "lilies in the pool, though that is in the tarn's place")
	assert_eq(shores.number_at(140, 60, water), 1, "beside it is the tarn")
	water.level = 10.0
	assert_eq(shores.number_at(110, 50, water), 1, "and so is water of another level")
	water.level = 30.0
	assert_eq(shores.number_at(210, 50, water), 0, "in the cup nothing grows")
	water.level = 5.0
	assert_eq(shores.number_at(30, 210, water), 1, "a kind without an entry has what is everywhere")


## Round the water of a settlement (#443) plants grow, though none do elsewhere in it.
func test_the_water_of_a_settlement_has_its_plants() -> void:
	var grows := func(more: Dictionary, x: float) -> int:
		return _field(Vector2(128, 128), 1, null, 14.0, more).map.gathers[GrassMap.texel(Vector2i(Vector2(x, HAMLET.y) / SPACING)) + 2]
	var water := {"water": [HAMLET.x + 8.0, HAMLET.y, 7.0]}
	assert_eq(grows.call({}, HAMLET.x + 6.0), 0, "without any none grow")
	assert_gt(grows.call(water, HAMLET.x + 6.0), 0, "by its water they do")
	assert_eq(grows.call(water, HAMLET.x - 8.0), 0, "but not on the other side of it")


## What the GPU goes by.
func test_the_map_says_how_deep_the_water_is_and_how_fast_it_runs() -> void:
	var map := _field(Vector2(128, 128), 1, _water(0.3)).map
	var at := func(x: float, z: float) -> int: return GrassMap.texel(Vector2i(Vector2(x, z) / SPACING))
	var deep := func(x: float, z: float) -> float: return (map.waters.decode_u16(at.call(x, z)) - 1) / 4000.0
	assert_almost_eq(deep.call(128, 100), 1.0, 0.01)
	assert_almost_eq(deep.call(128, 110), 0.5, 0.01)
	assert_eq(map.waters[at.call(128, 100) + 2], 30, "cm/s")
	assert_eq(map.waters[at.call(128, 100) + 3], 2, "the number of the shore")
	assert_eq(map.waters.decode_u32(at.call(128, 140)), 0, "on land nothing")
	assert_eq(map.waters.decode_u16(at.call(220, 200)), 0)
	assert_eq(map.waters[at.call(220, 200) + 3], 2, "but in the marsh the number of its shore")
	assert_eq(map.gathers[at.call(HAMLET.x, HAMLET.y) + 2], 0, "none in the hamlet, which is kept free without trees too")
	# With the sea nearly as high its waves come in.
	map = _field(Vector2(128, 128), 1, _water(0.1, 500.0, LEVEL - 0.1)).map
	assert_eq(map.waters[at.call(128, 100) + 2], roundi(100 * Shores.SURF))


func test_the_map_of_what_is_far_away_moves_along() -> void:
	var map := ShoreMap.new(_terrain, _water(0.3), Shores.new(_data(), _features()), [], [HAMLET])
	assert_true(map.move_to(Vector3(128, 0, 128)))
	assert_false(map.move_to(Vector3(130, 0, 128)), "a small step changes nothing")
	assert_true(map.work())
	assert_eq(map.waiting, 0)
	var at := func(x: float, z: float) -> Array:
		var cell := Vector2i((Vector2(x, z) / ShoreMap.SPACING).floor())
		var first := 4 * (posmod(cell.y, ShoreMap.SIZE) * ShoreMap.SIZE + posmod(cell.x, ShoreMap.SIZE))
		return Array(map.places.slice(first, first + 4))
	var here: Array = at.call(130, 102)
	assert_almost_eq(here[0], LEVEL - 0.9, 0.02)
	assert_almost_eq(here[1], 0.9, 0.02)
	assert_almost_eq(here[2], 0.3, 0.001)
	assert_eq(here[3], 2.0)
	assert_eq(at.call(ROAD_X, 102)[3], 0.0, "no stand on the road")
	assert_eq(at.call(HAMLET.x, 102)[3], 0.0, "nor in the hamlet")
	assert_eq(at.call(130, 180)[3], 0.0, "nor on dry land")
	assert_eq(at.call(220, 200)[3], 2.0, "but in the marsh")
	assert_lt(at.call(220, 200)[1], 0.0)
	# Another place of the world comes to lie there.
	map.move_to(Vector3(128 + ShoreMap.SIZE * ShoreMap.SPACING, 0, 128))
	assert_eq(at.call(130, 102)[3], 0.0, "what is out of the window is gone before the new is worked out")


## The sea reaches into the outline of a marsh, as that of the Moss Fens does.
func test_no_marsh_grows_under_the_sea() -> void:
	var sea := WaterLevel.new()
	autofree(sea)
	sea.terrain = _terrain
	sea.sea_level = LEVEL + 0.5
	var field := _field(Vector2(220, 140), 1, sea)
	var number := func(x: float, z: float) -> int: return field.map.waters[GrassMap.texel(Vector2i(Vector2(x, z) / SPACING)) + 3]
	assert_eq(number.call(220, 126), 0, "under the sea")
	assert_eq(number.call(220, 132), 0, "nor where its waves come")
	assert_eq(number.call(220, 200), 2, "but on the dry land")
	var map := ShoreMap.new(_terrain, sea, Shores.new(_data(), _features()))
	map.move_to(Vector3(128, 0, 128))
	map.work()
	var far := func(x: float, z: float) -> float:
		var cell := Vector2i((Vector2(x, z) / ShoreMap.SPACING).floor())
		return map.places[4 * (posmod(cell.y, ShoreMap.SIZE) * ShoreMap.SIZE + posmod(cell.x, ShoreMap.SIZE)) + 3]
	assert_eq(far.call(220, 126), 0.0, "nor a whole stand")
	assert_eq(far.call(220, 200), 2.0)
	if _has_no_gpu():
		return
	await wait_process_frames(4)
	var places := _places(field)
	var all := 0
	for id: String in places:
		all += places[id].size()
		assert_eq(places[id].filter(func(at: Vector3) -> bool: return GroundHeight.at(_terrain, at) < sea.sea_level).size(), 0, id)
	assert_gt(all, 50)


func test_they_stand_in_the_water_that_they_need_and_nowhere_that_they_should_not() -> void:
	if _has_no_gpu():
		return
	var counts := {}
	for place: Vector2 in [Vector2(120, 100), Vector2(ROAD_X, 110), Vector2(HAMLET.x, HAMLET.y), Vector2(220, 180)]:
		var field := _field(place)
		await wait_process_frames(4)
		var strays := PackedStringArray()
		var places := _places(field)
		for id: String in places:
			for at: Vector3 in places[id]:
				if at.x < 1 or at.z < 1 or at.x > 253 or at.z > 253:
					continue
				counts[id] = counts.get(id, 0) + 1
				var ground := GroundHeight.at(_terrain, at)
				var depth := LEVEL - ground
				var in_marsh := at.x > MARSH[0].x - 9.0 and at.z > MARSH[0].y - 9.0
				var ends := Vector2(0.0, 1.2) if id in TALL else Vector2(0.4, 2.0) if id in LILIES else Vector2(-0.6, 0.1)
				if (depth < ends.x - 0.15 and (id in LILIES or not in_marsh)) or depth > ends.y + 0.15:
					strays.append("%s in %.2f m of water at %s" % [id, depth, at])
				if absf(at.y - (LEVEL if id in LILIES else ground)) > 0.12:
					strays.append("%s not on its ground or water at %s" % [id, at])
				if absf(at.x - ROAD_X) < _half:
					strays.append("%s on the road at %s" % [id, at])
				if Vector2(at.x, at.z).distance_to(Vector2(HAMLET.x, HAMLET.y)) < HAMLET.z - 1.5:
					strays.append("%s in the hamlet at %s" % [id, at])
		assert_eq(strays.slice(0, 4), PackedStringArray(), "%s, %d" % [place, strays.size()])
		field.free()
	for id: String in _data().plants:
		assert_gt(counts.get(id, 0), 20, id)


func test_none_stands_in_fast_water_or_in_the_waves_of_the_sea() -> void:
	if _has_no_gpu():
		return
	for water: WaterLevel in [_water(0.8), _water(0.1, 500.0, LEVEL - 0.1), _water(0.1, 20.0)]:
		var field := _field(Vector2(120, 85), 1, water)
		await wait_process_frames(4)
		var wet := 0
		var places := _places(field)
		for id: String in places:
			wet += places[id].filter(func(at: Vector3) -> bool: return LEVEL - GroundHeight.at(_terrain, at) > 0.05).size()
		assert_eq(wet, 0)
		field.free()


## So nothing pops up on the other shore.
func test_far_away_whole_stands_take_over() -> void:
	if _has_no_gpu():
		return
	var field := _field(Vector2(128, 100), 1, null, 14.0)
	await wait_process_frames(4)
	assert_eq(_places(field).stands.size(), 0, "none near by")
	field.free()
	field = _field(Vector2(128, 100), 1, null, 250.0)
	await wait_process_frames(4)
	var places := _places(field)
	assert_gt(places.stands.size(), 50)
	assert_eq(places.reed.size(), 0, "and there no single ones")
	field.free()


func test_the_same_plants_stand_there_whenever_one_comes_back() -> void:
	if _has_no_gpu():
		return
	var found := []
	for random_seed: int in [1, 1, 2]:
		var field := _field(Vector2(128, 100), random_seed)
		await wait_process_frames(4)
		var places := []
		for of_plant: Array in _places(field).values():
			places.append_array(of_plant)
		places.sort()
		found.append(places)
		field.free()
	assert_gt(found[0].size(), 200)
	assert_eq(found[0], found[1], "the same seed gives the same places")
	assert_ne(found[0], found[2], "and another seed others")


func test_they_go_with_the_grass() -> void:
	if _has_no_gpu():
		return
	var field := _field(Vector2(128, 100))
	await wait_process_frames(4)
	assert_gt(Array(field.water_plants.count()).max(), 0)
	field.hide()
	assert_eq(field.water_plants.count().size(), 0)
