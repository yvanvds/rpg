extends GutTest
## The undergrowth of the woods in the game (PlantField, #409; docs/design/world-building.md, "The undergrowth"), on a small ground that
## this test makes, of 256 x 256 m: a wood with a glade, and no wood in the west, with a road, a hamlet and a steep wall; and the sea
## in the north.
##
## Where each plant stands is worked out on the GPU by scenes/world/grass_tufts.glsl: those tests need a display (xvfb-run, and
## not --headless). Without one they only see that the shader is there, the map that it goes by, and the data. They have settings of
## their own: what grows where in the world is not tested.

const SPACING := 2.0
const SIDE := 128
## How much the leaves differ in tone here.
const TONES := 0.8
const WOOD_X := 90.0
const ROAD_X := 171.0
const SEA_Z := 40.0
const WALL := Vector2(228.0, 240.0)
const HAMLET := Vector3(200.0, 200.0, 18.0)
const TOWN: Array[Vector2] = [Vector2(110, 215), Vector2(140, 215), Vector2(140, 245), Vector2(110, 245)]
const GLADE := Vector3(130.0, 130.0, 24.0)
const PART_Z := 120.0
## Metres past the border of a part up to which a plant of the other part can stand, as grass_tufts.glsl has it, and a bit for how coarse the map is.
const PAST := 33.0

var _terrain: Terrain3D
var _water: WaterLevel
var _roof: ImageTexture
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
	var wood := ids.find("leaf_wood")
	for z in SIDE:
		for x in SIDE:
			var at := Vector2(x, z) * SPACING
			heights.append(clampf((at.y - SEA_Z) * 0.2, -3.0, 5.0) + 0.3 * sin(at.x / 3.1) * cos(at.y / 4.3) * smoothstep(60.0, 70.0, at.y)
					+ 20.0 * smoothstep(WALL.x, WALL.y, at.x))
			var road := absf(at.x - ROAD_X) < _half + 3.3
			control.append(Terrain3DUtil.enc_base(wood) | (Terrain3DUtil.enc_overlay(ids.find("road")) | Terrain3DUtil.enc_blend(128) if road else Terrain3DUtil.enc_overlay(wood)))
			var across := clampf((at.x - ROAD_X) / _half, -GrassMap.NO_ROAD, GrassMap.NO_ROAD)
			region.color_map.set_pixel(x, z, Color(0.5 + 0.5 * across / GrassMap.NO_ROAD, 0.5, 1.0, 0.5))
	region.height_map = Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF, heights.to_byte_array())
	region.control_map = Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF, control.to_byte_array())
	region.calc_height_range()
	_terrain.data.add_region(region)
	_water = WaterLevel.new()
	_water.terrain = _terrain
	_water.sea_level = 0.0
	# A place of the roof is 4 m here, as in the world.
	var roof := Image.create_empty(64, 64, false, Image.FORMAT_RGH)
	for y in 64:
		for x in 64:
			var at := (Vector2(x, y) + Vector2.ONE * 0.5) * 4.0
			var covers := at.x > WOOD_X and at.distance_to(Vector2(GLADE.x, GLADE.y)) > GLADE.z
			roof.set_pixel(x, y, Color(0.85 if covers else 0.0, 25.0, 0.0))
	_roof = ImageTexture.create_from_image(roof)


func after_all() -> void:
	_water.free()
	_terrain.free()
	get_node("/root/GameSettings").reset()


func before_each() -> void:
	get_node("/root/GameSettings").reset()


## Every plant everywhere, but the fern only under the trees and the primrose only where it is light.
func _data() -> Dictionary:
	var plants := {}
	for id: String in PlantField.read().plants:
		plants[id] = {"each": 0.96 / PlantField.read().plants.size(), "cover": 0.5, "strays": 0.4, "slope": 35}
	plants.fern["over"] = [0.7, 1.0]
	plants.primrose["over"] = [0.0, 0.3]
	return {"tones": TONES, "plants": plants, "grounds": {"leaf_wood": 1.0}}


## A forest of two parts on this ground: ferns north of [constant PART_Z], and south of it primroses, large ones.
func _parts() -> ForestParts:
	var numbers := PackedByteArray()
	for z in 65:
		for x in 65:
			numbers.append(1 if z * 4.0 < PART_Z else 2)
	return ForestParts.of({"parts": [{"forest": "wood", "id": "ferny"}, {"forest": "wood", "id": "flowery"}],
			"part_maps": [{"x": 0, "z": 0, "cell": 4, "count": 65}]}, numbers)


## A field whose camera looks down on [param place].
func _field(place: Vector2, random_seed := 1, parts: ForestParts = null) -> GrassField:
	var camera := Camera3D.new()
	camera.fov = 90.0
	add_child_autofree(camera)
	var ground := GroundHeight.at(_terrain, Vector3(place.x, 0, place.y), 0.0)
	camera.look_at_from_position(Vector3(place.x, ground + 14.0, place.y), Vector3(place.x, ground, place.y), Vector3.FORWARD)
	camera.make_current()
	var field := GrassField.new()
	add_child_autofree(field)
	field.plants.data = _data()
	field.plants.forests = {"forests": {"wood": {"parts": {"ferny": {"plants": {"fern": {"over": [0.0, 1.0]}}},
			"flowery": {"plants": {"primrose": {"each": 0.4, "over": [0.0, 1.0], "larger": 2.0}}}}}}}
	field.begin(_terrain, _water, camera, random_seed)
	var trees := TreeField.new()
	trees.canopy = _roof
	trees.canopy_lies = Vector4(0, 0, 1.0 / 256.0, 1.0 / 256.0)
	trees.parts = parts
	field.grow_under(trees, {"settlements": [{"id": "hamlet", "at": [HAMLET.x, HAMLET.y], "radius": HAMLET.z},
			{"id": "town", "outline": TOWN.map(func(corner: Vector2) -> Array: return [corner.x, corner.y])},
			{"id": "halls", "at": [130, 90], "radius": 60, "underground": true}]})
	trees.free()
	field.snap()
	return field


func _has_no_gpu() -> bool:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: plants are listed only with a display")
		return true
	return false


## The places of those that are drawn, by plant.
func _places(field: GrassField) -> Dictionary:
	var found := {}
	var drawn := field.plants.drawn()
	for mesh in drawn.size():
		found.get_or_add(field.plants.ids()[mesh / 2], []).append_array(drawn[mesh].map(func(stands: Transform3D) -> Vector3: return stands.origin))
	return found


func test_the_data_is_all_right() -> void:
	assert_eq(PlantField.problems(PlantField.read()), PackedStringArray())
	assert_eq(PlantField.problems(_data()), PackedStringArray())


## Those of the parts of the forests, which tools/worldgen/build_trees.py does not look at.
func test_the_plants_of_the_parts_are_all_right() -> void:
	assert_eq(PlantField.problems(PlantField.read(), GroundMix.read(), ForestParts.read()), PackedStringArray())
	var wrong := {"forests": {"wood": {"parts": {"halls": {"plants": {"triffid": {}, "fern": {"each": 1.2}, "bluebell": {"colour": 1}}}}}}}
	var problems := PlantField.problems(PlantField.read(), GroundMix.read(), wrong)
	for part: String in ["there is no plant triffid in halls of wood", "one every 1.00 m in halls of wood", "unknown setting: colour"]:
		assert_true(Array(problems).any(func(problem: String) -> bool: return problem.contains(part)), "%s: %s" % [part, problems])


func test_what_is_wrong_with_the_data_is_said() -> void:
	var problems := PlantField.problems({"grounds": {"moor": 1.0}, "plants": {"triffid": {"each": 40, "size": [1], "colour": 1}}})
	var many := {}
	for i in PlantField.MAX_PLANTS + 1:
		many["plant_%d" % i] = {}
	problems.append_array(PlantField.problems({"plants": many}))
	for part: String in ["no such ground: moor", "plant triffid has no mesh", "unknown setting: colour", "needs 2 numbers for size",
			"more plants than there are cells for", "the shader has lists for %d" % PlantField.MAX_PLANTS]:
		assert_true(Array(problems).any(func(problem: String) -> bool: return problem.contains(part)), part)


func test_the_shader_takes_the_plants_as_they_are_given() -> void:
	var file: RDShaderFile = load("res://scenes/world/grass_tufts.glsl")
	assert_eq(file.get_spirv(&"plants").compile_error_compute, "")
	var code := FileAccess.get_file_as_string("res://scenes/world/grass_tufts.glsl")
	var each := code.get_slice("struct Plant {", 1).get_slice("};", 0).count("\tvec4 ")
	assert_string_contains(code, "const int PLANTS = %d;" % PlantField.MAX_PLANTS)
	assert_string_contains(code, "Here in_part[%d * PLANTS];" % PlantField.MAX_PARTS)
	var each_part := code.get_slice("struct Here {", 1).get_slice("};", 0).count("\tvec4 ")
	assert_string_contains(code, "const int SHAPES = %d;" % (2 * PlantField.MAX_PLANTS))
	assert_string_contains(code, "vec4 on_ground[%d];" % PlantField.MAX_GROUNDS)
	assert_gte(PlantField.MAX_GROUNDS, GroundMix.read().painted.size())
	var sizes := PackedFloat32Array()
	sizes.resize(2 * PlantField.MAX_PLANTS)
	assert_eq(PlantField.numbers("medium", sizes, Vector4.ZERO).size(), 16 * (4 + 2 * PlantField.MAX_PLANTS + PlantField.MAX_GROUNDS
			+ (each + each_part * PlantField.MAX_PARTS) * PlantField.MAX_PLANTS))


## As the map has it, which the GPU goes by.
func test_the_map_says_that_none_grows_in_a_settlement() -> void:
	var map := _field(Vector2(128, 128)).map
	var free := func(at: Vector2) -> int: return map.gathers[GrassMap.texel(Vector2i(at / SPACING)) + 2]
	assert_eq(free.call(Vector2(HAMLET.x, HAMLET.y)), 0, "in the hamlet")
	assert_eq(free.call(Vector2(126, 230)), 0, "in the town")
	assert_eq(free.call(Vector2(130, 90)), 255, "but over halls that are underground")
	assert_eq(free.call(Vector2(HAMLET.x - HAMLET.z - 6, HAMLET.y)), 255, "and beside the hamlet")


## Thimble Dell (#410) is a place of the layout and a glade of the Brookwood.
func test_a_settlement_that_is_a_glade_has_what_grows_in_it() -> void:
	var numbers := PackedByteArray()
	var glades := PackedByteArray()
	for z in 65:
		for x in 65:
			numbers.append(1)
			glades.append(2 if Vector2(x, z).distance_to(Vector2(HAMLET.x, HAMLET.y) / 4.0) < 5.0 else 0)
	var parts := ForestParts.of({"parts": [{"forest": "wood", "id": "ferny"}], "part_maps": [{"x": 0, "z": 0, "cell": 4, "count": 65}],
			"glade_kinds": [{"forest": "wood", "id": "dell"}], "glades": []}, numbers, glades)
	var map := _field(Vector2(128, 128), 1, parts).map
	assert_eq(map.gathers[GrassMap.texel(Vector2i(Vector2(HAMLET.x, HAMLET.y) / SPACING)) + 2], 255)
	assert_eq(map.gathers[GrassMap.texel(Vector2i(Vector2(126, 230) / SPACING)) + 2], 0, "but not one beside it")


## A settlement in a forest has a common (#442), and nothing shows how far its houses may stand.
func test_a_settlement_with_a_common_has_no_edge() -> void:
	var numbers := PackedByteArray()
	numbers.resize(65 * 65)
	numbers.fill(2)
	var of := func(id: String) -> ForestParts:
		return ForestParts.of({"parts": [{"forest": "elderwood", "id": "beech_halls"}, {"forest": "elderwood", "id": id}], "part_maps": [{"x": 0, "z": 0, "cell": 4, "count": 65}]}, numbers)
	var place := Vector2(HAMLET.x, HAMLET.y)
	for id: String in ["common", "wet_hollows"]:
		var map := _field(place, 1, of.call(id)).map
		assert_eq(map.gathers[GrassMap.texel(Vector2i(place / SPACING)) + 2], 255 if id == "common" else 0, id)


func test_the_graphics_settings_say_how_far_away_they_stand() -> void:
	assert_eq(PlantField.QUALITY.keys(), SettingsCatalog.choice_values(SettingsCatalog.find("lod")))
	if _has_no_gpu():
		return
	var field := _field(Vector2(140, 90))
	await wait_process_frames(4)
	assert_gt(Array(field.plants.count()).max(), 0)
	field.hide()
	assert_eq(field.plants.count().size(), 0, "without the grass there are none")
	field.show()
	field.plants.cover(null, Vector4.ZERO)
	field._set_quality()
	assert_eq(field.plants.count().size(), 0, "nor without a wood")


func test_plants_stand_on_the_ground_and_nowhere_that_they_should_not() -> void:
	if _has_no_gpu():
		return
	var town := PackedVector2Array(TOWN)
	var all := 0
	for place: Vector2 in [Vector2(120, 60), Vector2(ROAD_X, 120), Vector2(200, 200), Vector2(126, 225), Vector2(230, 120), Vector2(60, 120)]:
		var field := _field(place)
		await wait_process_frames(4)
		var strays := PackedStringArray()
		var places := _places(field)
		for id: String in places:
			for at: Vector3 in places[id]:
				var flat := Vector2(at.x, at.z)
				if at.x < 1 or at.z < 1 or at.x > 253 or at.z > 253:
					continue
				all += 1
				if _water.at(at) != null or at.y < 0.0:
					strays.append("%s in the sea at %s" % [id, at])
				if absf(at.x - ROAD_X) < _half:
					strays.append("%s on the road at %s" % [id, at])
				# The map of the settlements has a place every 2 m.
				if flat.distance_to(Vector2(HAMLET.x, HAMLET.y)) < HAMLET.z - 1.5 or Geometry2D.is_point_in_polygon(flat, town) \
						and town.has(flat) == false and minf(minf(flat.x - 110, 140 - flat.x), minf(flat.y - 215, 245 - flat.y)) > 1.5:
					strays.append("%s in a settlement at %s" % [id, at])
				if at.x > 232 and at.x < 236:
					strays.append("%s on the wall at %s" % [id, at])
				if at.x < WOOD_X - 24:
					strays.append("%s outside the wood at %s" % [id, at])
				if absf(at.y - GroundHeight.at(_terrain, at)) > 0.12:
					strays.append("%s not on the ground at %s" % [id, at])
		assert_eq(strays.slice(0, 4), PackedStringArray(), "%s, %d" % [place, strays.size()])
		field.free()
	assert_gt(all, 1000)


## So where trees are taken out, what likes the light comes by itself.
func test_an_opening_in_the_roof_has_what_likes_the_light() -> void:
	if _has_no_gpu():
		return
	var glade := Vector2(GLADE.x, GLADE.y)
	var counts := {}
	var field := _field(glade)
	await wait_process_frames(4)
	var places := _places(field)
	for id: String in ["fern", "primrose"]:
		counts[id] = places[id].filter(func(at: Vector3) -> bool: return Vector2(at.x, at.z).distance_to(glade) < GLADE.z - 9.0).size()
	field.free()
	field = _field(Vector2(130, 90))
	await wait_process_frames(4)
	places = _places(field)
	for id: String in ["fern", "primrose"]:
		counts[id + " in the wood"] = places[id].filter(func(at: Vector3) -> bool: return at.x > WOOD_X + 9.0 and at.z < 100.0).size()
	assert_eq(counts.fern, 0, "%s" % counts)
	assert_gt(counts.primrose, 20)
	assert_gt(counts["fern in the wood"], 20)
	assert_eq(counts["primrose in the wood"], 0)


## As data/world/forests.json has it (#424): only what the part names, and it can say how many, how large and how much light.
func test_in_a_part_only_that_grows_which_it_names() -> void:
	var map := _field(Vector2(128, 90), 1, _parts()).map
	assert_eq(map.gathers[GrassMap.texel(Vector2i(60, 30)) + 3], 1)
	assert_eq(map.gathers[GrassMap.texel(Vector2i(60, 75)) + 3], 2)
	if _has_no_gpu():
		return
	var sizes := {}
	var found := {}
	# From the middle of each view one sees some 14 m to the north and the south, so the first two are out of reach of the other part.
	for view: String in ["north", "south", "border", "without parts"]:
		var has_parts := view != "without parts"
		var field := _field(Vector2(140, PART_Z + {"north": -PAST - 15.0, "south": PAST + 15.0}.get(view, 0.0)), 1, _parts() if has_parts else null)
		await wait_process_frames(4)
		var drawn := field.plants.drawn()
		found[view] = {}
		for mesh in drawn.size():
			var id: String = field.plants.ids()[mesh / 2]
			for stands: Transform3D in drawn[mesh]:
				var past := stands.origin.z - PART_Z
				if view in ["north", "south"] and absf(past) < PAST:
					continue
				var where := id if view != "border" else "%s %s" % [id, "north" if past < 0.0 else "south"]
				found[view][where] = found[view].get(where, 0) + 1
				if id == "primrose":
					sizes.get_or_add(has_parts, []).append(stands.basis.get_scale().y)
		field.free()
	assert_eq(found.north.keys(), ["fern"], "%s" % found)
	assert_gt(found.north.get("fern", 0), 50)
	assert_eq(found.south.keys(), ["primrose"], "%s" % found)
	assert_gt(found.south.get("primrose", 0), 50, "under the trees too, as the part says")
	# There they go over into each other (#440): each stands on both sides, and most on its own.
	var between: Dictionary = found.border
	assert_eq(between.size(), 4, "%s" % between)
	assert_gt(between.get("fern north", 0), between.get("fern south", 0))
	assert_gt(between.get("primrose south", 0), between.get("primrose north", 0))
	assert_eq(found["without parts"].size(), PlantField.read().plants.size(), "%s" % found)
	assert_gt(sizes[true].max(), 1.6 * sizes[false].max(), "and larger")


## In a glade (#423) those of its kind grow, also out of reach of any tree.
func test_in_the_middle_of_a_glade_its_own_flowers_grow() -> void:
	var numbers := PackedByteArray()
	var glades := PackedByteArray()
	# West of the wood, where there is no roof.
	var middle := Vector2(44, 130)
	for z in 65:
		for x in 65:
			numbers.append(1)
			glades.append(2 if Vector2(x, z).distance_to(middle / 4.0) < 7.0 else 0)
	var parts := ForestParts.of({"parts": [{"forest": "wood", "id": "ferny"}], "part_maps": [{"x": 0, "z": 0, "cell": 4, "count": 65}],
			"glade_kinds": [{"forest": "wood", "id": "meadow"}], "glades": []}, numbers, glades)
	var field := _field(middle, 1, parts)
	field.plants.forests = {"forests": {"wood": {"parts": {"ferny": {"plants": {"fern": {"over": [0.0, 1.0]}}}},
			"glades": {"kinds": {"meadow": {"plants": {"primrose": {"each": 0.4}}}}}}}}
	field.plants.data.plants.primrose["wood"] = [0.3, 1.0]
	field._set_quality()
	field.snap()
	assert_eq(field.map.gathers[GrassMap.texel(Vector2i(middle / SPACING)) + 3], 2)
	if _has_no_gpu():
		return
	await wait_process_frames(4)
	var places := _places(field)
	var inside := func(at: Vector3) -> bool: return Vector2(at.x, at.z).distance_to(middle) < 16.0
	assert_gt(places.primrose.filter(inside).size(), 30)
	assert_eq(places.fern.size(), 0, "and round it, without a roof, nothing")


func test_the_same_plants_stand_there_whenever_one_comes_back() -> void:
	if _has_no_gpu():
		return
	var found := []
	for random_seed: int in [1, 1, 2]:
		var field := _field(Vector2(140, 90), random_seed)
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

## Each has a tone of its leaves by its place, so it is the same from afar and near by, where it has another mesh.
func test_the_leaves_differ_in_tone_and_a_plant_keeps_its_own() -> void:
	if _has_no_gpu():
		return
	var found: Array[Dictionary] = []
	var near_by := 0
	for high: float in [0.0, -11.0]:
		var field := _field(Vector2(140, 90))
		get_viewport().get_camera_3d().position.y += high
		field.snap()
		await wait_process_frames(4)
		var tones := {}
		var lists: Array[PackedFloat32Array] = field.plants._lists.drawn()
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
