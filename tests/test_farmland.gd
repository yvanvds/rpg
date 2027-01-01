extends GutTest
## The fields round a town in the game (#496; docs/design/world-building.md, "The farmland"): Farmland reads what is where, CropField draws what was sown and FarmThings what stands there. On one field and a
## few things that this test makes, on flat ground: the real player gets over a stile, a plank and a bridge without jumping, and not through a hurdle or a gate that is shut.
## tools/worldgen/walk_fields.gd goes along the footpaths of the built world, and tests/assets/test_worldgen_fields.gd lays fields out.
##
## Where each stalk stands is worked out on the GPU (scenes/world/crops.glsl): that test needs a display (xvfb-run, and not --headless). They have settings of their own but for one, which looks at those of the game.

const PLAYER := preload("res://scenes/player/player.tscn")
const COMPUTE := preload("res://scenes/world/crops.glsl")
const SPACING := 2.0
const SIDE := 128
## How much the leaves differ in tone here.
const TONES := 0.8
## The one field, wheat, from its first corner to its last, with a footpath through it along x.
const FIELD := Rect2(80, 80, 60, 50)
const PATH_Z := 105.0
const WAY := 0.4
## How high the wheat stands there, against what is usual.
const TALL := 1.3
const HIGH := 3.0
const ROWS := Vector2(0.6, 0.5)

var _player: Player


## Settings with three crops, of which the wheat stands far enough apart to see its rows.
static func _data() -> Dictionary:
	return {"tones": TONES, "grows": {
		"wheat": {"ground": "ploughed", "part": "in_crop", "rows": [ROWS.x, ROWS.y], "edge": 1.0, "wavers": 0.0, "size": [1.0, 1.0], "missing": 0.0, "high": 1.0, "gives": 0.8},
		"clover": {"ground": "green", "part": "clover"},
		"beans": {"ground": "ploughed", "part": "in_crop"}}}


static func _farmland(things: Array = []) -> Farmland:
	var fields := Image.create_empty(200, 200, false, Image.FORMAT_RG8)
	for z in 200:
		for x in 200:
			var at := Vector2(x, z) + Vector2(20, 20)
			if FIELD.has_point(at):
				var room := minf(minf(at.x - FIELD.position.x, FIELD.end.x - at.x), minf(at.y - FIELD.position.y, FIELD.end.y - at.y))
				fields.set_pixel(x, z, Color8(2, clampi(roundi(minf(room, absf(at.y - PATH_Z) - 1.0) * 10.0), 0, 255), 0))
	var heights := Image.create_empty(101, 101, false, Image.FORMAT_RF)
	heights.fill(Color(HIGH, 0, 0))
	var farmland := Farmland.new()
	farmland.data = _data()
	farmland.ground = "g"
	farmland.farms = [{"id": "made_up", "at": [110.0, 105.0], "map": {"x": 20.0, "z": 20.0, "cell": 1.0, "count": 200}, "cell_of_ground": 2.0, "fields_map": fields, "ground_map": heights,
			"fields": [{"grows": "clover", "at": [0, 0], "size": 0, "way": 0.0}, {"grows": "wheat", "at": [110, 105], "size": 3000, "way": WAY, "tall": TALL}], "things": things, "paths": {}, "edges": [], "bushes": []}]
	return farmland


func before_each() -> void:
	get_node(^"/root/GameSettings").reset()


func after_each() -> void:
	Input.action_release(&"move_forward")
	get_node(^"/root/GameSettings").reset()


# -- What is where -------------------------------------------------------------

func test_the_settings_of_the_game_fit() -> void:
	var data := Farmland.read()
	var crops := Farmland.crops(data)
	assert_between(crops.size(), 1, CropField.MAX_CROPS)
	var parts: Dictionary = Meadows.read().regions.farmland.parts
	for id: String in data.grows:
		assert_true(parts.has(data.grows[id].part), "%s: the open land has no part %s" % [id, data.grows[id].part])
	for id: String in crops:
		var crop: Dictionary = CropField.CROP.merged(data.grows[id], true)
		var high := (load(CropField.MESH % [id, ""]) as Mesh).get_aabb().end.y
		assert_between(crop.high, 0.75 * high, 1.1 * high, "%s: the ground that takes its place is as high as it is" % id)
		assert_gt(minf(crop.rows[0], crop.rows[1]), CropField.PITCH[0] * sqrt(2.0), "%s: a cell has more than one" % id)
		for detail in CropField.DETAILS:
			assert_true(ResourceLoader.exists(CropField.MESH % [id, detail]), id + detail)
	for level in 2:
		assert_gt(CropField.PIECES[level], CropField.PITCH[level + 1] * sqrt(2.0))
	for kind: String in FarmThings.MODELS:
		for model: String in FarmThings.MODELS[kind]:
			assert_true(ResourceLoader.exists(FarmThings.THINGS % model), model)


## build_meadows.py plants them by name only, and a name that the game has no tree of shows nothing at all, or nothing from afar (#564).
func test_every_tree_of_the_fields_is_there_near_by_and_from_afar() -> void:
	var kinds: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/forests.json")).kinds
	var data := Farmland.read()
	for id: String in data.trees:
		assert_true(kinds.has(id), "forests.json has no kind %s" % id)
		for file: String in ["%s.scn", "far/%s_faces.webp", "far/%s_looks.webp"]:
			assert_true(ResourceLoader.exists("res://assets/trees/" + file % id), file % id)
	var placed: Array = data.towns.goldthorpe.placed
	assert_true(placed.any(func(one: Dictionary) -> bool: return one.kind == "pear_old"), "the old pear tree that the town talks about")


func test_the_shader_takes_them_as_they_are_given() -> void:
	assert_eq(COMPUTE.get_spirv().compile_error_compute, "")
	var code := FileAccess.get_file_as_string("res://scenes/world/crops.glsl")
	assert_string_contains(code, "const int CROPS = %d;" % CropField.MAX_CROPS)
	assert_string_contains(code, "const int DETAILS = %d;" % CropField.DETAILS.size())
	assert_string_contains(code, "const int FIELDS = %d;" % CropField.MAX_FIELDS)
	assert_string_contains(code, "LIST(%d, %d)" % [CropField.MAX_CROPS * CropField.DETAILS.size() - 1, 2 * CropField.MAX_CROPS * CropField.DETAILS.size() - 1])
	var farmland := _farmland()
	var numbers := CropField.numbers(farmland.farms[0], farmland.data)
	assert_eq(numbers.size(), 16 * (4 + 4 * CropField.MAX_CROPS + CropField.MAX_CROPS * CropField.DETAILS.size() + CropField.MAX_FIELDS))
	assert_lte(numbers.size(), 65536)
	var of_field := numbers.slice(numbers.size() - 16 * CropField.MAX_FIELDS).to_vector4_array()
	assert_eq([of_field[0].x, of_field[1].x, of_field[2].x], [-1.0, -1.0, 0.0], "none, clover, which is no crop, and wheat")
	assert_almost_eq(of_field[2].y, WAY, 1e-5)
	assert_almost_eq(of_field[2].z, TALL, 1e-5)
	assert_almost_eq(numbers.to_vector4_array()[7].w, 0.8, 1e-5, "how far the wheat bends in the wind")
	assert_almost_eq(numbers.to_vector4_array()[3].w, TONES, 1e-5)
	for given: Dictionary in [Farmland.read(), Meadows.read(), PlantField.read()]:
		assert_between(given.tones, 0.05, 1.0, "how much the leaves of each differ")


func test_one_knows_what_is_sown_where() -> void:
	var farmland := _farmland()
	assert_eq(farmland.crop_at(100, 95), "wheat")
	assert_eq(farmland.crop_at(100, PATH_Z), "", "not on the path")
	assert_eq(farmland.crop_at(FIELD.position.x + 0.3, 95), "", "nor on the rim")
	assert_eq(farmland.crop_at(60, 95), "")
	assert_eq(farmland.crop_at(-600, 95), "", "off the map")
	assert_null(Farmland.open("res://no_such_world"))


func test_every_town_is_there_whose_fields_are_near() -> void:
	var farmland := _farmland()
	farmland.farms.append(farmland.farms[0].duplicate())
	farmland.farms[1].map = {"x": 320.0, "z": 20.0, "cell": 1.0, "count": 200}
	assert_eq(farmland.near(Vector3(-20, 0, 100), 50.0), [0] as Array[int])
	assert_eq(farmland.near(Vector3(270, 0, 100), 60.0), [0, 1] as Array[int])
	assert_eq(farmland.near(Vector3(560, 0, 100), 50.0), [1] as Array[int])
	assert_eq(farmland.near(Vector3(110, 0, 400), 50.0), [] as Array[int])


# -- From afar ---------------------------------------------------------------------

## A world whose one town has those fields, with [param bytes] for how all look from afar.
func _write_world(bytes: PackedByteArray, highest := Farmland.HIGHEST) -> String:
	var world := "user://test_farmland_world"
	DirAccess.make_dir_recursive_absolute(world.path_join("fields"))
	FileAccess.open(world.path_join("fields/fields.json"), FileAccess.WRITE).store_string(
			JSON.stringify({"ground": "g", "towns": [], "afar": {"x": -40.0, "z": 8.0, "cell": 2.0, "count": 2, "highest": highest}}))
	FileAccess.open(world.path_join("fields/afar.bin"), FileAccess.WRITE).store_buffer(bytes)
	return world


func test_it_knows_how_they_look_from_afar() -> void:
	var bytes := PackedByteArray()
	bytes.resize(4 * 6)
	for i in 4:
		bytes[4 * i + 3] = 50 * i
		bytes[4 * 4 + 2 * i] = 60 * i
	var farmland := Farmland.open(_write_world(bytes), _data())
	assert_eq([farmland.afar.x, farmland.afar.z, farmland.afar.cell, farmland.afar.count], [-40.0, 8.0, 2.0, 2.0])
	assert_eq([farmland.afar.tones.get_pixel(1, 0).a8, farmland.afar.tones.get_pixel(1, 1).a8], [50, 150])
	assert_eq([farmland.afar.heights.get_pixel(1, 0).r8, farmland.afar.heights.get_pixel(1, 1).r8], [60, 180])
	assert_null(Farmland.open(_write_world(bytes.slice(1)), _data()), "not whole")
	assert_null(Farmland.open(_write_world(bytes, 3.0), _data()), "of a tool that means other metres")
	assert_push_error_count(2)


## What [param code] has of the function [param named], with what it is about.
func _function(code: String, named: String) -> String:
	var at := code.find("\nfloat %s(" % named)
	return code.substr(at, code.find("\n}", at) - at) if at >= 0 else ""


func test_the_ground_that_takes_their_place_has_their_waves_and_their_height() -> void:
	var ground := FileAccess.get_file_as_string("res://scenes/world/ground.gdshader")
	var crops := FileAccess.get_file_as_string("res://scenes/world/crops.glsl")
	assert_ne(_function(ground, "crop_wave"), "")
	assert_eq(_function(ground, "crop_wave"), _function(crops, "crop_wave"), "a wave goes on from what stands there to the ground")
	assert_string_contains(ground, "const float CROP_HIGHEST = %.1f;" % Farmland.HIGHEST)
	for named: String in ["crop_tones", "crop_heights", "crop_lies", "crop_wind"]:
		assert_true(ProjectSettings.has_setting("shader_globals/" + named), named)


# -- What stands there -----------------------------------------------------------

## Puts [param things] on a flat floor, with the player [param from], who looks along +x.
func _stand(things: Array, from: Vector3) -> FarmThings:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	body.add_child(shape)
	body.position.y = HIGH
	add_child_autofree(body)
	_player = PLAYER.instantiate()
	_player.capture_mouse = false
	add_child_autofree(_player)
	_player.global_position = from
	var field := FarmThings.on_fields(_farmland(things))
	add_child_autofree(field)
	field.begin_for(_player.get_node(^"%Camera3D"), null, _player)
	return field


## Walks along +x, or [param back], for so many steps of the physics. Returns the highest place on the way.
func _walk(ticks: int, back := false) -> float:
	_player.camera_yaw = PI / 2.0 if back else -PI / 2.0
	Input.action_press(&"move_forward")
	var highest := -INF
	for tick in ticks:
		await wait_physics_frames(1)
		highest = maxf(highest, _player.global_position.y)
	Input.action_release(&"move_forward")
	return highest - HIGH


func test_one_gets_over_a_stile_without_jumping() -> void:
	_stand([{"kind": "stile", "at": [100.0, HIGH, 100.0], "turn": 0.0}], Vector3(96.5, HIGH + 0.05, 100.05))
	var highest := await _walk(200)
	assert_gt(_player.global_position.x, 102.0, "over it")
	assert_between(highest, 0.45, 0.75, "and not round it")
	highest = await _walk(200, true)
	assert_lt(_player.global_position.x, 98.0, "and back")
	assert_gt(highest, 0.45)


func test_a_hurdle_and_a_shut_gate_are_in_the_way_and_an_open_one_is_not() -> void:
	_stand([{"kind": "hurdle", "at": [100.0, HIGH, 100.0], "turn": PI / 2.0, "long": 2.4}, {"kind": "gate", "at": [100.0, HIGH, 110.0], "turn": PI / 2.0, "open": false},
			{"kind": "gate", "at": [100.0, HIGH, 120.0], "turn": PI / 2.0, "open": true}], Vector3(97.5, HIGH + 0.05, 100.0))
	await _walk(120)
	assert_lt(_player.global_position.x, 100.0, "not through a hurdle")
	_player.global_position = Vector3(97.5, HIGH + 0.05, 110.0)
	await _walk(120)
	assert_lt(_player.global_position.x, 100.0, "nor through a gate")
	_player.global_position = Vector3(97.5, HIGH + 0.05, 120.3)
	await _walk(120)
	assert_gt(_player.global_position.x, 101.0, "but through one that is open")


func test_a_bridge_carries_one_from_bank_to_bank() -> void:
	var things := _stand([{"kind": "bridge", "at": [110.0, HIGH - 1.0, 100.0], "turn": 0.0, "long": 9.6, "banks": [HIGH + 0.15, HIGH + 0.2]}, {"kind": "plank", "at": [110.0, HIGH, 110.0], "turn": 0.0}],
			Vector3(104.0, HIGH + 0.05, 100.0))
	assert_eq(things.count(), 5, "four pieces and a plank")
	var highest := await _walk(330)
	assert_gt(_player.global_position.x, 115.0)
	assert_gt(highest, 0.35, "over it")
	_player.global_position = Vector3(107.0, HIGH + 0.05, 110.0)
	highest = await _walk(110)
	assert_between(highest, 0.08, 0.2, "on the plank")


func test_they_stand_on_the_slope_and_the_same_way_each_time() -> void:
	var farmland := _farmland([{"kind": "hurdle", "at": [100.0, HIGH, 100.0], "turn": 0.7, "long": 1.9}, {"kind": "haycock", "at": [120.0, HIGH, 100.0], "turn": 0.7, "size": 1.2}])
	var heights: Image = farmland.farms[0].ground_map
	for z in heights.get_height():
		for x in heights.get_width():
			heights.set_pixel(x, z, Color(HIGH + 0.1 * 2.0 * x, 0, 0))
	assert_almost_eq(FarmThings.height_at(farmland.farms[0], 101.0, 77.0), HIGH + 8.1, 0.001)
	var once: FarmThings = autofree(FarmThings.on_fields(farmland))
	var again: FarmThings = autofree(FarmThings.on_fields(farmland))
	var hurdle := once.near(Vector3(100, 0, 100), 1.0)
	assert_eq(hurdle.size(), 1)
	var stands := once.transform_of(hurdle[0])
	assert_eq(stands, again.transform_of(hurdle[0]))
	var ahead := stands.basis.x.normalized()
	assert_almost_eq(ahead.y / Vector2(ahead.x, ahead.z).length(), 0.1 * cos(0.7) * signf(ahead.x), 0.01, "along the slope")
	assert_almost_eq(stands.basis.x.length() * FarmThings.LONG.hurdle, 1.9 / cos(atan(0.1 * cos(0.7))), 0.01, "as long as the gap")
	assert_null(FarmThings.on_fields(_farmland()), "none where there are none")


# -- What grows there -------------------------------------------------------------

## Flat ground.
func _terrain() -> Terrain3D:
	var terrain := Terrain3D.new()
	terrain.vertex_spacing = SPACING
	terrain.free_editor_textures = false
	GroundMix.lay_on(terrain, 0.0)
	add_child_autofree(terrain)
	terrain.set_clipmap_target(terrain)
	terrain.change_region_size(SIDE)
	var region := Terrain3DRegion.new()
	region.location = Vector2i.ZERO
	region.region_size = SIDE
	region.vertex_spacing = SPACING
	region.height_map = Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RF)
	region.height_map.fill(Color(HIGH, 0, 0))
	region.calc_height_range()
	terrain.data.add_region(region)
	return terrain


func _grass(terrain: Terrain3D, over: Vector2) -> GrassField:
	var water := WaterLevel.new()
	water.terrain = terrain
	water.sea_level = -10.0
	autofree(water)
	var camera := Camera3D.new()
	camera.fov = 90.0
	add_child_autofree(camera)
	camera.look_at_from_position(Vector3(over.x, HIGH + 9.0, over.y), Vector3(over.x, HIGH, over.y), Vector3.FORWARD)
	camera.make_current()
	var field := GrassField.new()
	add_child_autofree(field)
	field.begin(terrain, water, camera)
	field.sow(_farmland())
	field.snap()
	return field


## The tone of the leaves of each tuft of wheat, by its place.
func _tones(grass: GrassField) -> Dictionary:
	var found := {}
	for of_mesh: PackedFloat32Array in grass.crops.numbers_drawn().slice(0, 2):
		for i in range(0, of_mesh.size(), GpuLists.NUMBERS):
			found[Vector2(of_mesh[i + 3], of_mesh[i + 11]).snappedf(0.01)] = of_mesh[i + 19]
	return found


## Worked out on the GPU, so only with a display.
func test_the_wheat_stands_in_its_rows_and_not_on_the_path() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: the crops are listed only with a display")
		return
	var grass := _grass(_terrain(), Vector2(100, 100))
	await wait_process_frames(4)
	var counts := grass.crops.count()
	assert_eq(counts.size(), CropField.MAX_CROPS * CropField.DETAILS.size())
	var places: Array = grass.crops.drawn()[0] + grass.crops.drawn()[1]
	assert_gt(places.size(), 300)
	var strays := []
	var rows := {}
	for stands: Transform3D in places:
		var at := Vector2(stands.origin.x, stands.origin.z)
		if not FIELD.grow(-0.4).has_point(at) or absf(at.y - PATH_Z) < 1.4 or absf(stands.origin.y - HIGH) > 0.1:
			strays.append(at)
		# Across the rows, which lie the way of the field.
		var across := at.rotated(-WAY).x / ROWS.x
		rows[roundi(across)] = true
		if absf(across - roundf(across)) > 0.05:
			strays.append(at)
	assert_eq(strays.slice(0, 4), [])
	assert_gt(rows.size(), 10)
	assert_eq(places.size(), places.map(func(stands: Transform3D) -> Vector3: return stands.origin.snappedf(0.01)).reduce(func(seen: Dictionary, at: Vector3) -> Dictionary: seen[at] = true; return seen, {}).size(), "none stands there twice")
	# The leaves of each differ by its place: a little, and a few are drying up. A tuft has the same with the mesh for near by.
	var tones := _tones(grass)
	var all: Array = tones.values()
	assert_between(all.min(), -TONES - 0.001, -0.3 * TONES)
	assert_between(all.max(), 1.0, 1.0 + TONES)
	assert_between(all.filter(func(tone: float) -> bool: return tone > TONES).size(), 1, all.size() / 10)
	get_viewport().get_camera_3d().position.y -= 7.0
	grass.snap()
	await wait_process_frames(3)
	assert_gt(grass.crops.count()[0], 20, "some have the mesh for near by")
	var near_by := _tones(grass)
	var both := near_by.keys().filter(func(at: Vector2) -> bool: return tones.has(at))
	assert_gt(both.size(), 20)
	assert_eq(both.filter(func(at: Vector2) -> bool: return absf(tones[at] - near_by[at]) > 0.001), [])
	grass.crops.shown = false
	await wait_process_frames(3)
	assert_eq(Array(grass.crops.count()).max(), 0)
	grass.sow(null)
	await wait_process_frames(2)
	assert_eq(grass.crops.count().size(), 0, "none without fields")


## How far the tops of the wheat that is drawn are from above where it stands, along the way of the wind and across it, against how high they are: the middle of all.
func _leans(grass: GrassField) -> Vector2:
	var along := []
	var across := []
	for places: Array in grass.crops.drawn().slice(0, 2):
		for stands: Transform3D in places:
			var top := Vector2(stands.basis.y.x, stands.basis.y.z) / stands.basis.y.y
			along.append(top.dot(Wind.WAY))
			across.append(top.dot(Wind.WAY.orthogonal()))
	along.sort()
	across.sort()
	return Vector2(along[along.size() / 2], across[across.size() / 2])


## Worked out on the GPU, so only with a display.
func test_the_wheat_lies_over_before_a_storm_and_stands_up_in_a_calm() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: the crops are listed only with a display")
		return
	var wind := Wind.new()
	wind.fixed = Wind.LEVELS.calm
	add_child_autofree(wind)
	var grass := _grass(_terrain(), Vector2(100, 100))
	grass.wind = wind
	await wait_process_frames(4)
	var calm := _leans(grass)
	assert_between(calm.length(), 0.0, 0.06)
	var high: Array = grass.crops.drawn()[1].map(func(stands: Transform3D) -> float: return stands.basis.y.length())
	assert_between(high.max(), 0.95 * TALL, 1.05 * TALL, "as high as the field has it")
	wind.fixed = Wind.LEVELS.storm
	wind.strength = wind.fixed
	await wait_process_frames(4)
	var storm := _leans(grass)
	assert_gt(storm.x, calm.x + 0.2, "the way that the wind goes")
	assert_almost_eq(storm.y, calm.y, 0.08, "and not across it")
