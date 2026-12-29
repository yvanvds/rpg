extends GutTest
## The grass of the open world (GrassMap and GrassField, #283) on a small ground that this
## test makes: a meadow of 256 x 256 m with a pond in a hollow, a hill with steep sides, and rock.
## The grass stands on the surface, keeps off rock, water and steep slopes, is short with tall
## patches, and is the same for the same seed; and the field follows the graphics settings. On the rock
## it stands in tufts (#330).
##
## Where each tuft stands is worked out on the GPU by scenes/world/grass_tufts.glsl, from this map
## alone; tests/assets/test_world_walk.gd looks at those where there is one.

const SPACING := 2.0
const SIDE := 128
const POND := Vector2(60, 60)
const POND_LEVEL := 8.0
const HILL := Vector2(180, 70)
## East of the hill, rock; the last vertex of the meadow is on this line.
const ROCK_Z := 200.0

var _terrain: Terrain3D
var _water: WaterLevel
var _map: GrassMap


func before_all() -> void:
	_terrain = Terrain3D.new()
	_terrain.vertex_spacing = SPACING
	_terrain.free_editor_textures = false
	GroundMix.lay_on(_terrain, -100.0)
	add_child(_terrain)
	_terrain.set_clipmap_target(_terrain)
	_terrain.change_region_size(SIDE)
	var heights := PackedFloat32Array()
	var control := PackedInt32Array()
	var grass := GroundMix.grounds().find("grassland")
	var rock := GroundMix.grounds().find("rock")
	for z in SIDE:
		for x in SIDE:
			var at := Vector2(x, z) * SPACING
			heights.append(_ground(at.x, at.y))
			control.append(Terrain3DUtil.enc_base(grass if at.y <= ROCK_Z else rock))
	var region := Terrain3DRegion.new()
	region.location = Vector2i.ZERO
	region.region_size = SIDE
	region.vertex_spacing = SPACING
	region.height_map = Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF, heights.to_byte_array())
	region.control_map = Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF, control.to_byte_array())
	region.calc_height_range()
	_terrain.data.add_region(region)
	_water = WaterLevel.new()
	_water.terrain = _terrain
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(80, 0, 0), Vector3(80, 0, 80), Vector3(0, 0, 80)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	_water.add_mesh(Vector3(POND.x - 40, POND_LEVEL, POND.y - 40), AABB(Vector3.ZERO, Vector3(80, 0, 80)), arrays)
	_map = _grown()


func after_all() -> void:
	_water.free()
	_terrain.free()
	get_node("/root/GameSettings").reset()


func _ground(x: float, z: float) -> float:
	var at := Vector2(x, z)
	return 10.0 + 0.6 * sin(x / 13.0) * cos(z / 17.0) - 4.0 * exp(-at.distance_squared_to(POND) / 400.0) \
			+ 30.0 * smoothstep(34.0, 8.0, at.distance_to(HILL))


func _grown(random_seed := 1, from := Vector3(128, 0, 128)) -> GrassMap:
	var map := GrassMap.new(_terrain, _water, random_seed)
	map.move_to(from)
	map.work()
	return map


## What the shader reads at a place: the four values round it, mixed.
func _at(map: GrassMap, values: Variant, place: Vector2, which: int) -> float:
	var on := place / SPACING
	var corner := Vector2i(on.floor())
	var part := on - Vector2(corner)
	var upper := lerpf(values[GrassMap.texel(corner) + which], values[GrassMap.texel(corner + Vector2i(1, 0)) + which], part.x)
	var lower := lerpf(values[GrassMap.texel(corner + Vector2i(0, 1)) + which], values[GrassMap.texel(corner + Vector2i.ONE) + which], part.x)
	return lerpf(upper, lower, part.y)


func _allowed(place: Vector2) -> float:
	return _at(_map, _map.land, place, 3)


## Places all over the meadow, between the vertices too.
func _places() -> Array[Vector2]:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var places: Array[Vector2] = []
	for i in 3000:
		places.append(Vector2(rng.randf_range(4, 250), rng.randf_range(4, 250)))
	return places


## On the common of a settlement (#442), which has the west of the meadow here.
func test_the_grass_is_short_on_a_common() -> void:
	var numbers := PackedByteArray()
	for z in 65:
		for x in 65:
			numbers.append(2 if x < 32 else 1)
	var map := GrassMap.new(_terrain, _water)
	map.parts = ForestParts.of({"parts": [{"forest": "elderwood", "id": "beech_halls"}, {"forest": "elderwood", "id": "common"}],
			"part_maps": [{"x": 0, "z": 0, "cell": 4, "count": 65}]}, numbers)
	map.move_to(Vector3(128, 0, 128))
	map.work()
	var tall := {"common": 0, "wood": 0, "before": 0}
	for x in range(8, 248, 2):
		for z in range(8, 248, 2):
			var at := GrassMap.texel(Vector2i(Vector2(x, z) / SPACING)) + 1
			tall["common" if x < 120 else "wood"] += map.growth[at] if x < 120 or x > 136 else 0
			tall.before += _map.growth[at] if x < 120 else 0
	assert_gt(tall.before, 0)
	assert_eq(tall.common, 0)
	assert_gt(tall.wood, 0)


## Round a bed in a garden of the desert (#450), and in it. A fig stands in the grass.
func test_none_grows_where_people_walk_round_their_beds() -> void:
	var world := "user://test_grass_garden"
	var bed := Vector3(130, 0, 150)
	var fig := Vector3(180, 0, 150)
	SmallRocks.write(world, {"garden_greens": [Transform3D(Basis.IDENTITY, bed)], "garden_fig": [Transform3D(Basis.IDENTITY, fig)]}, "small", [], "wonders")
	var map := GrassMap.new(_terrain, _water)
	map.wonders = autofree(WonderField.open(world))
	map.move_to(Vector3(128, 0, 128))
	map.work()
	var allowed := func(which: GrassMap, place: Vector3) -> float: return _at(which, which.land, Vector2(place.x, place.z), 3)
	assert_gt(allowed.call(_map, bed), 0.5, "there is grass without it")
	assert_eq(allowed.call(map, bed), 0.0)
	assert_lt(allowed.call(map, bed + Vector3(1.5, 0, 0.5)), 0.4, "at its rim")
	assert_gt(allowed.call(map, bed + Vector3(0, 0, 5)), 0.5, "and beyond it")
	assert_gt(allowed.call(map, fig + Vector3(2, 0, 0)), 0.5)


func test_it_stands_on_the_surface() -> void:
	var worst := 0.0
	for place in _places():
		var there := GroundHeight.at(_terrain, Vector3(place.x, 0, place.y))
		worst = maxf(worst, absf(_at(_map, _map.land, place, 0) - there))
	assert_lt(worst, 0.12, "metres above or below it, on the steepest side of the hill too")
	# And the slope it is lit by.
	for vertex: Vector2i in [Vector2i(20, 80), Vector2i(82, 35)]:
		var at := Vector2(vertex) * SPACING
		var east := (_ground(at.x + 2, at.y) - _ground(at.x - 2, at.y)) / 4.0
		assert_almost_eq(_map.land[GrassMap.texel(vertex) + 1], east, 0.001)


func test_it_keeps_off_water_and_steep_slopes() -> void:
	var wet := 0
	var grown := 0
	for place in _places():
		var at := Vector3(place.x, 0, place.y)
		if _water.at(at) != null:
			wet += 1
			assert_eq(_allowed(place), 0.0, "under water at %s" % place)
		elif _allowed(place) > 0.9:
			grown += 1
	assert_gt(wet, 20, "there is a pond")
	assert_gt(grown, 2000, "and most of the meadow is not in it")
	var slopes := {}
	for x in range(150, 210):
		var steep := rad_to_deg(atan(absf(_ground(x + 1, HILL.y) - _ground(x - 1, HILL.y)) / 2.0))
		if steep > 46.0:
			slopes.steep = true
			assert_lt(_allowed(Vector2(x, HILL.y)), 0.02, "%d degrees at %d" % [steep, x])
		elif steep < 20.0:
			slopes.gentle = true
			assert_gt(_allowed(Vector2(x, HILL.y)), 0.5, "%d degrees at %d" % [steep, x])
	assert_eq(slopes.size(), 2, "the hill has both")


func test_it_stands_only_on_grounds_that_have_grass() -> void:
	for x in range(10, 240, 10):
		assert_eq(_at(_map, _map.growth, Vector2(x, ROCK_Z), 0), 255.0, "grassland")
		assert_eq(_at(_map, _map.growth, Vector2(x, ROCK_Z + 2.0), 0), 0.0, "rock")
	assert_eq(_at(_map, _map.land, Vector2(-9, 100), 3), 0.0, "and there is none past the end of the world")
	var grounds := {"meadow": {"family": "soil", "grass": 0.5, "afar": [1, 0, 0]}, "rock": {"family": "rock"}}
	var look := GroundMix.look_of_grass({"painted": grounds, "families": {"rock": {}, "soil": {"warm": [2, 1, 1], "layers": [{"texture": "soil_firm"}, {"texture": "soil_turf", "cover": 0.5}]}}})
	assert_eq(look.green, Color.RED, "it has the colour of its ground from afar")
	assert_eq(look.dry, Color.RED, "where it is dry too, unless it says otherwise")
	grounds.meadow.afar_dry = [0, 0, 1]
	assert_eq(GroundMix.look_of_grass({"painted": grounds, "families": {"rock": {}, "soil": {}}}).dry, Color.BLUE)
	assert_eq(look.warm, Vector3(2, 1, 1))
	assert_eq(look.turf_field, Vector4(0, 1, 0, 0), "and stands where the turf lies, the second layer here")


func test_the_map_says_which_grounds_have_tufts() -> void:
	var ids := GroundMix.grounds()
	for x in range(5, 120, 5):
		var meadow := GrassMap.texel(Vector2i(x, int(ROCK_Z / SPACING)))
		assert_eq(Array(_map.grounds.slice(meadow, meadow + 4)), [ids.find("grassland"), 0, 0, 0], "grass covers it")
		var rock := GrassMap.texel(Vector2i(x, int(ROCK_Z / SPACING) + 1))
		assert_eq(Array(_map.grounds.slice(rock, rock + 4)), [ids.find("rock"), 0, 0, 1], "tufts")
		assert_gt(_map.land[rock + 3], 0.9)
	# A ground without a value for it has none.
	var mix := GroundMix.read()
	mix.painted.rock.erase("grass")
	var bare := GrassMap.new(_terrain, _water, 1, mix)
	bare.move_to(Vector3(128, 0, 128))
	bare.work()
	assert_eq(bare.grounds[GrassMap.texel(Vector2i(50, 110)) + 3], 0)
	for vertex: Vector2i in [Vector2i(12, 20), Vector2i(60, 64), Vector2i(100, 90)]:
		var at := GrassMap.texel(vertex)
		assert_eq(bare.growth.slice(at, at + 4), _map.growth.slice(at, at + 4), "the meadow is the same")


func test_the_tufts_of_a_ground_are_its_settings() -> void:
	var mix := {
		"painted": {"meadow": {"family": "soil", "grass": 1.0}, "moor": {"family": "soil", "bare": 0.5, "grass": 0.25, "tufts": "wiry", "afar": [0, 1, 0], "afar_strength": 0.5},
			"sand": {"family": "sand"}},
		"tufts": {"wiry": {"on": "moss", "strays": 0.1, "high": [0.1, 0.3], "wide": [0.05, 0.2], "fresh": [1, 0, 0], "blade": 0.5, "sways": 0.4}},
		"families": {"sand": {"layers": [{"texture": "sand_firm"}]}, "soil": {"layers": [{"texture": "soil_firm"}, {"texture": "soil_turf"},
			{"texture": "moss", "cover": 0.5, "sizes": [3, 0, 4, 0, 0], "bare": -1.0}]}},
	}
	var assets: Terrain3DAssets = load(GroundMix.TEXTURES)
	assert_eq(GroundMix.problems(mix, assets), PackedStringArray())
	var got := GroundMix.tufts(mix)
	assert_eq(got.size(), GroundMix.MAX_PAINTED * GroundMix.TUFTS_SIZE)
	for at in got.size():
		if at / GroundMix.TUFTS_SIZE != 1 and got[at] != Vector4.ZERO:
			fail_test("only the moor has tufts, not %d" % (at / GroundMix.TUFTS_SIZE))
	var moor := got.slice(GroundMix.TUFTS_SIZE, 2 * GroundMix.TUFTS_SIZE)
	assert_almost_eq(moor[0], Vector4(0.25, 0.1, 0.5, 0.6), Vector4.ONE * 0.001, "half of the moss is on more than the mean, and there is less on bare ground")
	assert_almost_eq(moor[1], Vector4(0, 0.8, 0, 0), Vector4.ONE * 0.001)
	assert_eq(moor[2], Vector4(0, 0, 1, 0), "the moss is the third layer")
	assert_eq(moor[4], Vector4(1, 0, 0, 0.5))
	var painted_as: PackedVector4Array = GroundMix.parameters(mix, assets).painted_as
	assert_eq([painted_as[0].w, painted_as[1].w], [1.0, 0.0], "only under the sward the ground takes on its colour at once")
	# A sward has some only by the water, which a share below 0 says.
	mix.painted.meadow.by_water = "wiry"
	assert_eq(GroundMix.problems(mix, assets), PackedStringArray())
	var banks := GroundMix.tufts(mix)
	assert_eq(banks[0].x, -1.0)
	assert_eq(banks[4], Vector4(1, 0, 0, 0.5))
	assert_eq(banks.slice(GroundMix.TUFTS_SIZE), got.slice(GroundMix.TUFTS_SIZE), "and the moor is the same")
	mix.painted.meadow.by_water = "reeds"
	assert_eq(GroundMix.problems(mix, assets), PackedStringArray(["painted meadow has no known tufts: \"reeds\""]))
	mix.painted.meadow.by_water = ""
	mix.painted.moor.tufts = "soft"
	mix.tufts.wiry.length = 2
	var problems := Array(GroundMix.problems(mix, assets))
	assert_eq(problems.size(), 2)
	assert_string_contains(problems[0] + problems[1], "no known tufts: \"soft\"")
	assert_string_contains(problems[0] + problems[1], "unknown setting: length")


func test_the_shader_takes_the_tufts_as_they_are_given() -> void:
	var tufts := FileAccess.get_file_as_string("res://scenes/world/grass_tufts.glsl")
	var ground := tufts.get_slice("struct Ground {", 1).get_slice("};", 0)
	assert_eq(ground.count("\tvec4 "), GroundMix.TUFTS_SIZE)
	assert_string_contains(tufts, "Ground kinds[%d];" % GroundMix.MAX_PAINTED)
	assert_string_contains(tufts, "const float SQUARE = %.2f;" % (GrassField.PITCH * (1 << (GrassField.LEVELS - 1))))
	# As the ground's shader lays the layer on which they stand.
	var code := FileAccess.get_file_as_string("res://scenes/world/ground.gdshader")
	for line: String in ["clamp(1.0 + 0.4 * %snoise2.x + 0.3 * %snoise3.z, 0.25, 1.75)", "clamp(1.0 + 0.45 * %snoise3.w, 0.3, 1.7)", "mat4(%snoise0, %snoise1.yzwx, %snoise2.wxyz, %snoise3.zwxy)"]:
		assert_string_contains(code, line.replace("%s", ""))
		assert_string_contains(tufts, line.replace("%s", "n."))


## The share of the meadow with tall grass, between two lines of vertices.
func _tall(map: GrassMap, from: int, to: int) -> float:
	var tall := 0
	var count := 0
	for z in range(0, 100):
		for x in range(from, to):
			var at := GrassMap.texel(Vector2i(x, z))
			if map.land[at + 3] >= 0.5:
				count += 1
				tall += int(map.growth[at + 1] > 127)
	return float(tall) / count


func test_it_is_mostly_short_with_tall_patches() -> void:
	assert_between(_tall(_map, 0, SIDE), 0.02, 0.3, "of the meadow has tall grass")


## What tools/worldgen/paint.py says of the land, and the ground's shader goes by (#365): in the alpha of the colour map
## and in the control map. Here dry with stones to the west, damp with loose soil to the east, and nothing between.
func test_it_goes_by_the_causes_that_the_ground_is_painted_with() -> void:
	const DRY := 42
	const DAMP := 84
	var region := _terrain.data.get_region(Vector2i.ZERO)
	var control := region.control_map
	var colour := region.color_map
	var grass := Terrain3DUtil.enc_base(GroundMix.grounds().find("grassland"))
	region.control_map = control.duplicate()
	region.color_map = Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RGBA8)
	for z in SIDE:
		for x in SIDE:
			region.color_map.set_pixel(x, z, Color(1, 1, 1, 0.1 if x < DRY else 0.9 if x >= DAMP else 0.5))
			# Loose soil and stones, five bits with a sign each: -9 and 12 of 15, or 6 and -3.
			var gathered := (-9 & 31) << 9 | 12 << 4 if x < DRY else 6 << 9 | (-3 & 31) << 4 if x >= DAMP else 0
			region.control_map.set_pixel(x, z, Color(Terrain3DUtil.as_float(grass | gathered), 0, 0))
	_terrain.data.update_maps()
	var map := _grown()
	region.control_map = control
	region.color_map = colour
	_terrain.data.update_maps()
	var turf: Vector3 = GroundMix.turf_by_causes()[GroundMix.grounds().find("grassland")]
	assert_gt(turf.x, 0.0, "the turf of grassland likes the damp")
	for about: Array in [[20, 0.1, Vector3(-0.8, -0.6, 0.8)], [60, 0.5, Vector3.ZERO], [100, 0.9, Vector3(0.8, 0.4, -0.2)]]:
		var at := GrassMap.texel(Vector2i(about[0], 85))
		assert_almost_eq(map.growth[at + 2] / 255.0, about[1], 0.005, "as damp as it is painted")
		assert_almost_eq(map.lies[at + 1], turf.dot(about[2]), 0.02, "and as much turf as the shader lays there")
	var middle := _tall(map, DRY, DAMP)
	assert_lt(_tall(map, 0, DRY), 0.01, "none is tall where it is dry")
	assert_gt(_tall(map, DAMP, SIDE), 0.2, "and much where it is damp")
	assert_almost_eq(middle, _tall(_map, DRY, DAMP), 0.0001, "where nothing is said it is as it was")


func test_the_same_seed_gives_the_same_grass() -> void:
	var again := _grown()
	assert_eq(again.land, _map.land)
	assert_eq(again.growth, _map.growth)
	var other := _grown(2)
	assert_eq(other.land, _map.land, "the ground is the same")
	assert_ne(other.growth, _map.growth, "but the patches lie elsewhere")
	# From wherever one comes, and in whatever steps it is worked out.
	var walked := GrassMap.new(_terrain, _water, 1)
	for x in range(-600, 129, 104):
		walked.move_to(Vector3(x, 0, 128))
		walked.work(0.0)
	assert_gt(walked.waiting, 0)
	while walked.waiting > 0:
		walked.work(0.5)
	assert_false(walked.work(), "it is done")
	for vertex: Vector2i in [Vector2i(3, 3), Vector2i(30, 44), Vector2i(90, 35), Vector2i(125, 99)]:
		var at := GrassMap.texel(vertex)
		assert_eq(walked.land.slice(at, at + 4), _map.land.slice(at, at + 4), str(vertex))
		assert_eq(walked.growth.slice(at, at + 4), _map.growth.slice(at, at + 4), str(vertex))


## A brook of a metre wide between two lines of vertices (#307). Its place comes from the blue of the colour
## map, as tools/worldgen/paint.py puts it there.
func test_grass_stands_up_to_the_edge_of_a_narrow_brook() -> void:
	const BROOK_X := 101.0
	var region := _terrain.data.get_region(Vector2i.ZERO)
	var control := region.control_map
	var colour := region.color_map
	var ids := GroundMix.grounds()
	region.control_map = control.duplicate()
	region.color_map = Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RGBA8)
	for z in SIDE:
		for x in SIDE:
			var across := clampf((x * SPACING - BROOK_X) / 0.5, -GrassMap.NO_WATER, GrassMap.NO_WATER)
			region.color_map.set_pixel(x, z, Color(0.5, 0.5, 0.5 + 0.5 * across / GrassMap.NO_WATER, 0.5))
			if absf(across) < GrassMap.NO_WATER:
				var both := Terrain3DUtil.enc_base(ids.find("grassland")) | Terrain3DUtil.enc_overlay(ids.find("river_sand")) | Terrain3DUtil.enc_blend(128)
				region.control_map.set_pixel(x, z, Color(Terrain3DUtil.as_float(both), 0, 0))
	_terrain.data.update_maps()
	var map := _grown()
	for z in range(100, 180, 7):
		for off: float in [0.0, 0.5, 1.0]:
			var at := GrassMap.texel(Vector2i(50, z / 2))
			var there := absf(lerpf(map.lies[at], map.lies[at + 4], 0.5 + off / SPACING))
			assert_almost_eq(there, off / 0.5, 0.06, "%.1f m from its middle" % off)
		for side: float in [-1.0, 1.0]:
			var beside := Vector2(BROOK_X + side, z)
			assert_eq(_at(map, map.growth, beside, 0), 255.0, "and all the grass of the land right beside it")
			assert_eq(_at(map, map.land, beside, 3), _allowed(beside))
	assert_eq(map.grounds[GrassMap.texel(Vector2i(50, 60)) + 3], 1, "rushes may stand there")
	assert_eq(map.grounds[GrassMap.texel(Vector2i(60, 60)) + 3], 0, "but not farther away")
	assert_eq(_map.lies[0], GrassMap.NO_WATER, "a ground without that says there is none")
	region.control_map = control
	region.color_map = colour
	_terrain.data.update_maps()


## A road through the meadow (#382), whose place comes from the red of the colour map, as tools/worldgen/paint.py
## puts it there.
func test_no_grass_grows_on_a_road_and_it_is_short_beside_it() -> void:
	const ROAD_X := 101.0
	var region := _terrain.data.get_region(Vector2i.ZERO)
	var control := region.control_map
	var colour := region.color_map
	var ids := GroundMix.grounds()
	var half: float = GroundMix.read().painted.road.road / 2.0
	region.control_map = control.duplicate()
	region.color_map = Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RGBA8)
	for z in SIDE:
		for x in SIDE:
			var across := clampf((x * SPACING - ROAD_X) / half, -GrassMap.NO_ROAD, GrassMap.NO_ROAD)
			region.color_map.set_pixel(x, z, Color(0.5 + 0.5 * across / GrassMap.NO_ROAD, 0.5, 1.0, 0.5))
			if absf(x * SPACING - ROAD_X) < half + 3.3:
				var both := Terrain3DUtil.enc_base(ids.find("grassland")) | Terrain3DUtil.enc_overlay(ids.find("road")) | Terrain3DUtil.enc_blend(128)
				region.control_map.set_pixel(x, z, Color(Terrain3DUtil.as_float(both), 0, 0))
	_terrain.data.update_maps()
	var map := _grown()
	for z in range(100, 180, 7):
		for side: float in [-1.0, 1.0]:
			assert_lt(_at(map, map.land, Vector2(ROAD_X + side * 0.4 * half, z), 3), 0.05, "none on it")
			var beside := Vector2(ROAD_X + side * (half + 4.0), z)
			assert_eq(_at(map, map.land, beside, 3), _allowed(beside), "all of it right beside it")
			assert_eq(_at(map, map.growth, beside, 0), 255.0, "of the grass of the land")
			assert_lte(_at(map, map.growth, beside, 1), _at(_map, _map.growth, beside, 1), "but it is trodden shorter")
	region.control_map = control
	region.color_map = colour
	_terrain.data.update_maps()


## A little of it in each frame, by the pond too, as when the player walks.
func test_it_is_the_same_when_it_is_worked_out_bit_by_bit() -> void:
	var map := GrassMap.new(_terrain, _water)
	map.move_to(Vector3(128, 0, 128))
	var steps := 0
	while map.waiting > 0:
		var before := map.waiting
		var changed := map.work(0.0)
		assert_eq(changed, map.waiting < before, "it says when there is something new")
		steps += 1
		if steps > 20000:
			fail_test("it never ends")
			return
	assert_gt(steps, 4 * GrassMap.BLOCKS * GrassMap.BLOCKS, "in small steps")
	assert_eq(map.land, _map.land)
	assert_eq(map.growth, _map.growth)


func test_the_window_follows_and_forgets_what_it_leaves() -> void:
	var map := _grown()
	assert_false(map.move_to(Vector3(129, 0, 127)), "a metre is nothing")
	assert_true(map.move_to(Vector3(128 + 16 * GrassMap.BLOCKS, 0, 128)), "a whole window to the east")
	for value in GrassMap.SIZE * GrassMap.SIZE:
		if map.land[value * 4 + 3] != 0.0:
			fail_test("grass is left of where it was")
			return
	assert_eq(map.waiting, GrassMap.BLOCKS * GrassMap.BLOCKS)


func _field(at: Vector3) -> GrassField:
	var camera: Camera3D = autofree(Camera3D.new())
	add_child(camera)
	camera.global_position = at
	var field := GrassField.new()
	add_child_autofree(field)
	field.begin(_terrain, _water, camera)
	field.snap()
	return field


func test_the_map_reaches_farther_than_the_grass() -> void:
	for quality: String in GrassField.QUALITY:
		var ends: Vector4 = GrassField.QUALITY[quality].ends
		assert_lte(ends.w, _map.reach(), quality)
		assert_true(ends.x < ends.y and ends.y < ends.z and ends.z < ends.w, "it thins out as one walks away")
	assert_eq(GrassField.QUALITY.keys(), SettingsCatalog.choice_values(SettingsCatalog.find("lod")))


func test_the_graphics_settings_say_how_much_grass_there_is() -> void:
	var settings: Node = get_node("/root/GameSettings")
	settings.reset()
	var field := _field(Vector3(130, 12, 130))
	assert_eq(field.quality, "medium", "the defaults")
	var before := 0.0
	for preset: String in ["low", "medium", "high", "ultra"]:
		settings.set_values(SettingsCatalog.PRESETS[preset])
		assert_eq(field.quality, preset)
		var cells := 0.0
		for grid: PackedFloat32Array in field._grids():
			cells += grid[2] * grid[2]
		assert_gt(cells, before, "%s has more than the one before" % preset)
		before = cells
	settings.reset()


## The compute shader has the ground's noises of its own, because it cannot include them.
func test_the_grass_varies_as_the_ground_does() -> void:
	var ground := FileAccess.get_file_as_string("res://scenes/world/ground_variation.gdshaderinc")
	var tufts := FileAccess.get_file_as_string("res://scenes/world/grass_tufts.glsl")
	for line: String in ["return vec2(cos(angle) * at.x - sin(angle) * at.y, sin(angle) * at.x + cos(angle) * at.y);",
			"return smoothstep(0.05, 0.8, -moist);", "return noise_at(turned_by(place, 2.1) / 2300.0);", "return noise_at(turned_by(place, 0.7) / 410.0);",
			"float turn = clamp(0.6 * hue, -1.0, 1.0);", "return turn < 0.0 ? mix(vec3(1.0), cool, -turn) : mix(vec3(1.0), warm, turn);"]:
		assert_string_contains(ground, line)
		assert_string_contains(tufts, line)
	assert_string_contains(ground, "vary_near : hint_range(0.0, 1.0) = %.2f;" % GroundMix.VARY.x)
	assert_string_contains(ground, "vary_far : hint_range(0.0, 1.0) = %.2f;" % GroundMix.VARY.y)
	# And the shader of the ground itself, which mixes them with its smaller ones.
	var code := FileAccess.get_file_as_string("res://scenes/world/ground.gdshader")
	assert_string_contains(code, "float turn = hue - 0.7 * moist;")
	assert_string_contains(tufts, "+ 0.15 * n.noise0.y - 0.7 * moist;")
	for line: String in ["return turned_by(at, 2.4 * index) + fract(vec2(0.7549, 0.5698) * index);", "float t = smoothstep(0.25, 0.75, fract(step));",
			"return vec2(1.0 - t, t) / sqrt(1.0 - 2.0 * t + 2.0 * t * t);"]:
		assert_string_contains(ground, line)
		assert_string_contains(tufts, line)
	for line: String in ["noise3 = noise_at(place / 97.0);", "noise2 = unrepeated_noise(turned_by(place, 1.3) / 29.0, ",
			"noise1 = unrepeated_noise(turned_by(place, 2.6) / 7.3, ",
			"noise0 = 0.7071 * (noise_at(turned_by(place, 0.4) / 2.3) + noise_at(turned_by(place, 1.9) / 3.1).yzwx);"]:
		assert_string_contains(code, line)
		assert_string_contains(tufts, line)


func test_without_grass_the_ground_keeps_its_colours() -> void:
	var field := _field(Vector3(130, 12, 130))
	var afar := func() -> Vector3: return _terrain.material.get(&"_shader_parameters").afar_with_grass
	var without := Vector3(GroundMix.AFAR.x, GroundMix.AFAR.y, 0.0)
	assert_lt(afar.call().y, without.y, "it is green nearer by")
	assert_gt(afar.call().z, 0.0, "and between the blades")
	field.hide()
	assert_eq(afar.call(), without)
	field.show()
	assert_lt(afar.call().y, GroundMix.AFAR.y)
	field.free()
	assert_eq(afar.call(), without)
	var code := FileAccess.get_file_as_string("res://scenes/world/ground.gdshader")
	assert_string_contains(code, "uniform vec2 afar = vec2(%.1f, %.1f);" % [GroundMix.AFAR.x, GroundMix.AFAR.y])
