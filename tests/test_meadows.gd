extends GutTest
## The flowers of the open land in the game (MeadowField and Meadows, #416; docs/design/world-building.md, "The meadows"), on a small ground that this test makes, of
## 256 x 256 m of grassland: a poppy field in the west and thrift in the east of a border, a ring laid out by hand, a road, a hamlet and a forest's roof; and the sea in
## the north.
##
## Where each flower stands is worked out on the GPU by scenes/world/grass_tufts.glsl: those tests need a display (xvfb-run, and not --headless). Without one they
## only see that the shader is there, the map that it goes by, and the data. They have settings of their own: what grows where in the world is not tested.

const SPACING := 2.0
const SIDE := 128
## How much the leaves differ in tone here.
const TONES := 0.8
const BORDER_X := 120.0
## Metres past a border up to which a flower of the other part can stand, as grass_tufts.glsl has it, and a bit for how coarse the map is.
const PAST := 33.0
const ROAD_X := 180.0
const SEA_Z := 40.0
const HAMLET := Vector3(220.0, 200.0, 18.0)
const RING := Vector3(60.0, 200.0, 20.0)
const ROOF := Rect2(20, 60, 40, 60)
const NONE_Z := 236.0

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
	var grass := ids.find("grassland")
	for z in SIDE:
		for x in SIDE:
			var at := Vector2(x, z) * SPACING
			heights.append(clampf((at.y - SEA_Z) * 0.2, -3.0, 5.0) + 0.3 * sin(at.x / 3.1) * cos(at.y / 4.3) * smoothstep(60.0, 70.0, at.y))
			var road := absf(at.x - ROAD_X) < _half + 3.3
			control.append(Terrain3DUtil.enc_base(grass) | (Terrain3DUtil.enc_overlay(ids.find("road")) | Terrain3DUtil.enc_blend(128) if road else Terrain3DUtil.enc_overlay(grass)))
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


func _data() -> Dictionary:
	var data := {"tones": TONES, "flowers": {}, "grounds": {"grassland": 1.0}, "regions": {
		"west": {"everywhere": {"pennybright": {}}, "small": {"much": 2.0, "red": 1.0}, "parts": {
			"poppies": {"share": 1.0, "grass": 0.6, "flowers": {"poppy": {"cover": 1.0, "strays": 1.0}}},
			"ring": {"at": [[RING.x, RING.y, RING.z]], "small": {"much": 0.0}, "flowers": {"snowbell": {"cover": 1.0, "strays": 1.0, "larger": 2.0}}}}},
		"east": {"parts": {"turf": {"share": 1.0, "flowers": {"thrift": {"cover": 1.0, "strays": 1.0}}}}}}}
	for id: String in Meadows.read().flowers:
		data.flowers[id] = {"each": 1.0, "slope": 40}
	data.flowers.pennybright = {"each": 3.0, "cover": 1.0, "strays": 1.0, "road": [0.2, 4.0]}
	return data


## The poppies are part 1, the ring 2 and the turf 3; south of [constant NONE_Z] there is none.
func _meadows() -> Meadows:
	var numbers := PackedByteArray()
	for z in 65:
		for x in 65:
			var at := Vector2(x, z) * 4.0
			numbers.append(0 if at.y > NONE_Z else 2 if at.distance_to(Vector2(RING.x, RING.y)) < RING.z else 1 if at.x < BORDER_X else 3)
	return Meadows.of({"ground": "g", "parts": [{"region": "west", "id": "poppies"}, {"region": "west", "id": "ring"}, {"region": "east", "id": "turf"}],
			"map": {"x": 0, "z": 0, "cell": 4, "count": 65}}, numbers)


## A field whose camera looks down on [param place].
func _field(place: Vector2, random_seed := 1) -> GrassField:
	var camera := Camera3D.new()
	camera.fov = 90.0
	add_child_autofree(camera)
	var ground := GroundHeight.at(_terrain, Vector3(place.x, 0, place.y), 0.0)
	camera.look_at_from_position(Vector3(place.x, ground + 14.0, place.y), Vector3(place.x, ground, place.y), Vector3.FORWARD)
	camera.make_current()
	var field := GrassField.new()
	add_child_autofree(field)
	field.meadows.data = _data()
	field.begin(_terrain, _water, camera, random_seed)
	var roof := Image.create_empty(64, 64, false, Image.FORMAT_RGH)
	roof.fill_rect(Rect2i(ROOF.position / 4.0, ROOF.size / 4.0), Color(1.0, 25.0, 0.0))
	var trees := TreeField.new()
	trees.canopy = ImageTexture.create_from_image(roof)
	trees.canopy_lies = Vector4(0, 0, 1.0 / 256.0, 1.0 / 256.0)
	field.bloom(_meadows(), trees, {"settlements": [{"id": "hamlet", "kind": "town", "at": [HAMLET.x, HAMLET.y], "radius": HAMLET.z},
			{"id": "ring", "kind": "grove", "at": [RING.x, RING.y], "radius": 15}]})
	trees.free()
	field.snap()
	return field


func _has_no_gpu() -> bool:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: flowers are listed only with a display")
		return true
	return false


## The places of those that are drawn, by flower.
func _places(field: GrassField) -> Dictionary:
	var found := {}
	var drawn := field.meadows.drawn()
	for mesh in drawn.size():
		found.get_or_add(field.meadows.ids()[mesh / 2], []).append_array(drawn[mesh].map(func(stands: Transform3D) -> Vector3: return stands.origin))
	return found


func test_the_data_is_all_right() -> void:
	assert_eq(MeadowField.problems(Meadows.read()), PackedStringArray())
	assert_eq(MeadowField.problems(_data()), PackedStringArray())


func test_what_is_wrong_with_the_data_is_said() -> void:
	var many := {}
	for i in MeadowField.MAX_FLOWERS + 1:
		many["flower_%d" % i] = {}
	var nine := {}
	for i in MeadowField.IN_ONE_PART + 1:
		nine["flower_%d" % i] = {}
	var problems := MeadowField.problems({"grounds": {"moor": 1.0}, "flowers": many.merged({"poppy": {"each": 5.0, "colour": 1}}), "regions": {"mead": {"parts": {
			"full": {"flowers": nine}, "red": {"small": {"scarlet": 1}, "flowers": {"triffid": {}, "poppy": {"each": 13.0, "tall": 1}}}}}}})
	for part: String in ["no such ground: moor", "flower flower_1 has no mesh", "unknown setting: colour", "unknown setting: tall", "the shader has lists for %d" % MeadowField.MAX_FLOWERS,
			"more than %d flowers in full of mead" % MeadowField.IN_ONE_PART, "there is no flower triffid in red of mead", "can't be scarlet", "one every 0.30 m in red of mead"]:
		assert_true(Array(problems).any(func(problem: String) -> bool: return problem.contains(part)), part)


func test_the_shader_takes_the_flowers_as_they_are_given() -> void:
	var file: RDShaderFile = load("res://scenes/world/grass_tufts.glsl")
	assert_eq(file.get_spirv(&"meadow").compile_error_compute, "")
	assert_eq(file.get_spirv(&"grass").compile_error_compute, "")
	var code := FileAccess.get_file_as_string("res://scenes/world/grass_tufts.glsl")
	var mine := code.get_slice("#ifdef OF_MEADOW", 1).get_slice("#endif", 0)
	assert_string_contains(mine, "const int PLANTS = %d;" % MeadowField.MAX_FLOWERS)
	assert_string_contains(mine, "const int SHAPES = %d;" % (2 * MeadowField.MAX_FLOWERS))
	assert_string_contains(mine, "const int IN_ONE_PART = %d;" % MeadowField.IN_ONE_PART)
	assert_string_contains(mine, "Here in_part[%d * IN_ONE_PART];" % Meadows.MAX_PARTS)
	assert_string_contains(code, "vec4 small[2 * %d];" % Meadows.MAX_PARTS)
	assert_string_contains(code, "const int OPEN_LAND = %d;" % GrassMap.OPEN_LAND)
	assert_eq(GrassMap.OPEN_LAND + 1, PlantField.MAX_PARTS, "the numbers of the open land come after those of the forests")
	assert_lt(GrassMap.OPEN_LAND + Meadows.MAX_PARTS - 1, 256, "and go in a byte")
	var each := mine.get_slice("struct Plant {", 1).get_slice("};", 0).count("\tvec4 ")
	var each_part := mine.get_slice("struct Here {", 1).get_slice("};", 0).count("\tvec4 ")
	var sizes := PackedFloat32Array()
	sizes.resize(2 * MeadowField.MAX_FLOWERS)
	var bytes := MeadowField.numbers("medium", sizes, Vector4.ZERO, _data(), GroundMix.read(), [{}]).size()
	assert_eq(bytes, 16 * (4 + 2 * MeadowField.MAX_FLOWERS + PlantField.MAX_GROUNDS + each * MeadowField.MAX_FLOWERS + each_part * Meadows.MAX_PARTS * MeadowField.IN_ONE_PART))
	assert_lte(bytes, 65536, "what a uniform buffer holds")


func test_parts_know_their_place_and_what_grows_there() -> void:
	var meadows := _meadows()
	assert_eq([meadows.at(Vector3(80, 0, 100)), meadows.region_at(Vector3(80, 0, 100))], ["poppies", "west"])
	assert_eq(meadows.at(Vector3(200, 0, 100)), "turf")
	assert_eq(meadows.at(Vector3(80, 0, 250)), "", "in none")
	assert_eq(meadows.at(Vector3(-80, 0, 100)), "", "and off the map")
	assert_eq(meadows.settings_of(1, _data()).flowers.keys(), ["pennybright", "poppy"], "with those of its whole region")
	assert_true(meadows.is_by_hand(2, _data()))
	assert_false(meadows.is_by_hand(1, _data()))
	assert_null(Meadows.of({"parts": [], "map": {"count": 65}}, PackedByteArray([1])), "a map that is not whole")
	assert_null(Meadows.open("res://no_such_world"))


func test_the_grass_has_the_small_flowers_of_its_part() -> void:
	var small := _meadows().small(_data())
	assert_eq(small.size(), 2 * Meadows.MAX_PARTS)
	assert_eq([small[2], small[3]], [Vector4(2, 0, 0, 0), Vector4(0, 1, 0.6, 0)], "red ones only, twice as many, in low grass")
	assert_eq(small[4].x, 0.0, "and none in the ring")
	assert_eq([small[3].w, small[5].w], [0.0, 1.0], "whose edge is sharp, for it is by hand")
	var elsewhere := Meadows.small_elsewhere()
	assert_almost_eq(elsewhere[0], Vector4(1, 0.4, 0.68, 0.86), Vector4.ONE * 1e-5, "where there is no part")
	assert_almost_eq(elsewhere[1].x, 1.0, 1e-5)


## As the map has it, which the GPU goes by.
func test_the_map_has_the_parts_and_what_is_kept_free() -> void:
	var map := _field(Vector2(128, 150)).map
	var at := func(place: Vector2, which: int) -> int: return map.gathers[GrassMap.texel(Vector2i(place / SPACING)) + which]
	assert_eq(at.call(Vector2(80, 100), 3), GrassMap.OPEN_LAND + 1)
	assert_eq(at.call(Vector2(140, 100), 3), GrassMap.OPEN_LAND + 3)
	assert_eq(at.call(Vector2(80, 248), 3), 0)
	assert_eq(at.call(Vector2(HAMLET.x, HAMLET.y), 2), 0, "in the hamlet")
	assert_eq(at.call(Vector2(RING.x, RING.y), 2), 255, "but a grove that is itself a meadow has its flowers")


func test_flowers_stand_on_the_ground_in_their_part_and_nowhere_that_they_should_not() -> void:
	if _has_no_gpu():
		return
	var all := {}
	for place: Vector2 in [Vector2(BORDER_X, 120), Vector2(ROAD_X, 120), Vector2(210, 200), Vector2(RING.x, RING.y), Vector2(120, 56), Vector2(100, 232)]:
		var field := _field(place)
		await wait_process_frames(4)
		var strays := PackedStringArray()
		var places := _places(field)
		for id: String in places:
			for at: Vector3 in places[id]:
				var flat := Vector2(at.x, at.z)
				if at.x < 1 or at.z < 1 or at.x > 253 or at.z > 253:
					continue
				all[id] = all.get(id, 0) + 1
				if _water.at(at) != null or at.y < 0.0:
					strays.append("%s in the sea at %s" % [id, at])
				if absf(at.x - ROAD_X) < _half:
					strays.append("%s on the road at %s" % [id, at])
				if flat.distance_to(Vector2(HAMLET.x, HAMLET.y)) < HAMLET.z - 1.5:
					strays.append("%s in a settlement at %s" % [id, at])
				if absf(at.y - GroundHeight.at(_terrain, at)) > 0.12:
					strays.append("%s not on the ground at %s" % [id, at])
				if at.z > NONE_Z + PAST:
					strays.append("%s where there is no part at %s" % [id, at])
				var in_ring := flat.distance_to(Vector2(RING.x, RING.y))
				if id == "poppy" and (at.x > BORDER_X + PAST or in_ring < RING.z - 4.5) or id == "thrift" and at.x < BORDER_X - PAST or id == "snowbell" and in_ring > RING.z + 4.5:
					strays.append("%s in another part at %s" % [id, at])
		assert_eq(strays.slice(0, 4), PackedStringArray(), "%s, %d" % [place, strays.size()])
		field.free()
	assert_eq(all.keys().size(), 3, "what a part doesn't name is nowhere, and there is no road in the west: %s" % all)
	assert_gt(all.values().min(), 100, "%s" % all)


func test_some_grow_only_beside_a_road_and_few_under_trees() -> void:
	if _has_no_gpu():
		return
	var data := _data()
	data.regions.east["everywhere"] = {"pennybright": {}}
	var field := _field(Vector2(ROAD_X, 120))
	field.meadows.data = data
	field._set_quality()
	await wait_process_frames(4)
	var beside: Array = _places(field).pennybright.map(func(at: Vector3) -> float: return absf(at.x - ROAD_X) - _half)
	assert_gt(beside.size(), 20)
	assert_between(beside.min(), 0.1, 2.0)
	assert_lt(beside.max(), 4.6)
	field.free()
	field = _field(Vector2(60, 90))
	await wait_process_frames(4)
	var under := 0
	var open := 0
	for at: Vector3 in _places(field).poppy:
		if at.z > 66 and at.z < 114:
			under += int(at.x > 48 and at.x < 56)
			open += int(at.x > 64 and at.x < 72)
	assert_gt(open, 100)
	assert_lt(under, open / 4)


func test_without_parts_or_grass_there_are_none_and_the_same_ones_come_back() -> void:
	if _has_no_gpu():
		return
	var found := []
	for random_seed: int in [1, 1, 2]:
		var field := _field(Vector2(80, 120), random_seed)
		await wait_process_frames(4)
		var places: Array = _places(field).poppy
		places.sort()
		found.append(places)
		if random_seed == 2:
			field.hide()
			assert_eq(field.meadows.count().size(), 0, "without the grass there are none")
			field.show()
			field.meadows.lay_out(null)
			field._set_quality()
			assert_eq(field.meadows.count().size(), 0, "nor without parts")
		field.free()
	assert_gt(found[0].size(), 200)
	assert_eq(found[0], found[1], "the same seed gives the same places")
	assert_ne(found[0], found[2], "and another seed others")

## Each has a tone of its leaves by its place, so it is the same from afar and near by, where it has another mesh.
func test_the_leaves_differ_in_tone_and_a_plant_keeps_its_own() -> void:
	if _has_no_gpu():
		return
	var found: Array[Dictionary] = []
	var near_by := 0
	for high: float in [0.0, -11.0]:
		var field := _field(Vector2(80, 120))
		get_viewport().get_camera_3d().position.y += high
		field.snap()
		await wait_process_frames(4)
		var tones := {}
		var lists: Array[PackedFloat32Array] = field.meadows._lists.drawn()
		for mesh in lists.size():
			for i in range(0, lists[mesh].size(), GpuLists.NUMBERS):
				tones[Vector2(lists[mesh][i + 3], lists[mesh][i + 11]).snappedf(0.01)] = lists[mesh][i + 19]
				near_by += int(mesh % 2 == 0)
		found.append(tones)
		field.free()
	var tones: Array = found[0].values()
	assert_gt(tones.size(), 200)
	assert_gt(near_by, 5, "some have the mesh for near by")
	assert_between(tones.min(), -TONES - 0.001, -0.3 * TONES)
	assert_between(tones.max(), 1.0, 1.0 + TONES, "one is drying up")
	assert_lt(tones.filter(func(tone: float) -> bool: return tone > TONES).size(), tones.size() / 10, "but only a few")
	var both := found[1].keys().filter(func(at: Vector2) -> bool: return found[0].has(at))
	assert_gt(both.size(), 20)
	assert_eq(both.filter(func(at: Vector2) -> bool: return absf(found[0][at] - found[1][at]) > 0.001), [])
