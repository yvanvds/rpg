extends GutTest
## End-to-end: a cave under the hills of the continent (#383; docs/design/world-building.md, "A cave"), in the game
## itself (scenes/world/continent.tscn) on a small world that this test makes: a slope with the cave of
## test_cave_shape.gd in it, and a brook on the hill over its chamber.
##
## - One walks from the hillside into the chamber, with a short body, and out again, with a tall one: no step, no
##   fall, always on the floor, and the camera never in the rock.
## - A game saved in the chamber goes on in the chamber.
## - The grass, the water and the light of the hill stay out.

const SCENE := preload("res://scenes/world/continent.tscn")
const WALK := preload("res://scenes/debug/world_walk.tscn")
const Shape := preload("res://tests/test_cave_shape.gd")
const TEST_ROOT := "user://test_saves/caves"
const SCRATCH := "user://test_caves"
const TIMEOUT := 30.0
const SPACING := 2.0
const SIZE := 64
## On the level before the slope, looking at the mouth.
const START := Vector2(-9, -6)
## Metres on the way at which one turns to the next point.
const REACH := 0.7
## The most that one may go down in a step of the physics: at a sprint, on a slope of 40 degrees.
const DROP := 0.12

var _saves: Node
var _clock: Node
var _saved := {}
var _continent: Continent
var _has_started := false


func before_all() -> void:
	_saves = get_tree().root.get_node("SaveSystem")
	_clock = get_tree().root.get_node("GameClock")
	_saved = {"root": _saves.root_dir, "paused": _clock.paused, "hour": _clock.hour, "day": _clock.day}
	_saves.root_dir = TEST_ROOT
	_build_world()


func after_all() -> void:
	_saves.delete_slot()
	_saves.end_session()
	_saves.new_game()
	_saves.root_dir = _saved.root
	_clock.day = _saved.day
	_clock.set_time(_saved.hour)
	_clock.paused = _saved.paused


func before_each() -> void:
	_saves.delete_slot()


func after_each() -> void:
	Engine.time_scale = 1.0
	for action: StringName in [&"move_forward", &"sprint"]:
		Input.action_release(action)
	if is_instance_valid(_continent):
		_continent.free()
	_saves.end_session()
	_saves.new_game()
	_clock.paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## 256 x 256 m of the ground of [method Shape.height_at], a layout with one place, and the cave.
func _build_world() -> void:
	var world := SCRATCH.path_join("world")
	DirAccess.make_dir_recursive_absolute(world.path_join("terrain"))
	for z in [-1, 0]:
		for x in [-1, 0]:
			var heights := PackedFloat32Array()
			var control := PackedInt32Array()
			for i in SIZE * SIZE:
				heights.append(Shape.height_at(Vector3((x * SIZE + i % SIZE) * SPACING, 0, 0)))
				control.append(Terrain3DUtil.enc_base(GroundMix.grounds().find("grassland")))
			var region := Terrain3DRegion.new()
			region.location = Vector2i(x, z)
			region.region_size = SIZE
			region.vertex_spacing = SPACING
			region.height_map = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, heights.to_byte_array())
			region.control_map = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, control.to_byte_array())
			region.calc_height_range()
			region.modified = true
			region.save(world.path_join("terrain").path_join(Terrain3DUtil.location_to_filename(region.location)))
	_write(world.path_join("terrain/terrain.json"), {"spacing": SPACING, "region_size": SIZE, "regions": 4, "sea_level": 0.0,
			"ground": "small", "grounds": GroundMix.grounds()})
	_write(SCRATCH.path_join("layout.json"), {"fixed_points": [{"id": "home", "name": "Home", "at": [START.x, START.y], "look": 90}]})
	var elsewhere := Shape.data()
	elsewhere.id = "elsewhere"
	elsewhere.mouth = [5000, 5000]
	_write(SCRATCH.path_join("caves.json"), {"caves": [Shape.data(), elsewhere]})


func _write(path: String, data: Dictionary) -> void:
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(data))


## Starts the game with a save of who looks like [param looks], at [param at] if that is given.
func _start(looks: CharacterAppearance, at := Vector3.INF, with_grass := false) -> void:
	var player := {"position": [0, 0, 0], "facing": 0.0, "camera_yaw": -PI / 2.0, "camera_pitch": -0.2, "name": "Wren"}
	if at != Vector3.INF:
		player.position = [at.x, at.y, at.z]
		player.map = Continent.MAP
	assert_eq(_saves.write_slot({
		"meta": {"save_version": 1, "created": "2026-12-26T10:00:00Z", "saved": "2026-12-26T11:00:00Z", "play_time_sec": 60.0},
		"world": {"clock": {"day": 1, "hour": 13.0}, "player": player, "appearance": looks.to_dict(), "inventory": {}, "equipment": {},
			"recipes": {"recipes": []}},
	}), OK)
	await _go_on(with_grass)


## Continue: opens what is saved.
func _go_on(with_grass := false) -> void:
	if is_instance_valid(_continent):
		_continent.free()
	_saves.end_session()
	assert_eq(_saves.load_game(), OK)
	_saves.begin_session()
	_has_started = false
	_continent = SCENE.instantiate()
	_continent.get_node("%Player").capture_mouse = false
	_continent.world = SCRATCH.path_join("world")
	_continent.layout = SCRATCH.path_join("layout.json")
	_continent.caves_file = SCRATCH.path_join("caves.json")
	_continent.with_grass = with_grass
	_continent.started.connect(func() -> void: _has_started = true)
	add_child(_continent)
	await wait_until(func() -> bool: return _has_started, TIMEOUT)
	assert_true(_has_started, "the game started")


func _cave() -> Cave:
	return _continent.caves.get_caves()[0]


## The points of the way in the world, from before the mouth into the middle of the chamber.
func _way() -> PackedVector3Array:
	var way := PackedVector3Array([Vector3(START.x, 20, START.y)])
	for point in _cave().shape._way:
		way.append(_cave().to_global(point))
	way.append(_cave().to_global(_cave().shape._chambers[0].at))
	return way


## Sprints along [param way] as a player does, with the camera behind. Returns what went wrong on it, or "".
func _walk(way: PackedVector3Array) -> String:
	var player := _continent.player
	var space := player.get_world_3d().direct_space_state
	var before := player.global_position.y
	var in_air := 0
	Engine.time_scale = 2.0
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	var problem := ""
	for point in way:
		var left := 600
		while left > 0 and problem.is_empty():
			var to := point - player.global_position
			to.y = 0.0
			if to.length() < REACH:
				break
			player.camera_yaw = atan2(-to.x, -to.z)
			await get_tree().physics_frame
			left -= 1
			var at := player.global_position
			in_air = 0 if player.is_on_floor() else in_air + 1
			var pivot := at + Vector3.UP * 1.5
			var eye := player.get_viewport().get_camera_3d().get_camera_transform().origin
			var sight := space.intersect_ray(PhysicsRayQueryParameters3D.create(pivot, eye, 1, [player.get_rid()]))
			if before - at.y > DROP * Engine.time_scale:
				problem = "fell %.2f m at %s" % [before - at.y, at]
			elif in_air > 12:
				problem = "not on the floor at %s" % at
			elif not sight.is_empty():
				problem = "the camera of who is at %s is in the rock, at %s" % [at, eye]
			before = at.y
		if left == 0:
			problem = "stuck at %s on the way to %s" % [player.global_position, point]
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	Engine.time_scale = 1.0
	return problem


func _tall() -> CharacterAppearance:
	var looks := CharacterAppearance.preset("elf")
	for slider in looks.definitions.sliders:
		if slider.id == "height":
			looks.set_value("height", slider.max)
	return looks


func _assert_in_chamber() -> void:
	var player := _continent.player
	var middle := _cave().to_global(_cave().shape._chambers[0].at)
	var from := Vector2(player.global_position.x - middle.x, player.global_position.z - middle.z)
	assert_lt(from.length(), 2.0, "in the middle of the chamber")
	assert_almost_eq(player.global_position.y, middle.y, 0.3, "on its floor")
	assert_gt(GroundHeight.at(_continent.terrain, player.global_position), middle.y + 7.0, "and not on the hill over it")
	assert_true(player.is_on_floor())
	assert_eq(_continent.falls, 0)


func test_one_walks_in_and_out_and_goes_on_where_one_saved() -> void:
	await _start(CharacterAppearance.preset("dwarf"))
	assert_eq(_continent.caves.get_caves().size(), 1)
	assert_string_contains(_continent.caves.problems[0], "elsewhere", "the other one has no ground")
	assert_does_not_have(_continent.place_ids(), "elsewhere")
	assert_true("small" in _continent.place_ids(), "it is in the list of places")
	var way := _way()
	assert_eq(await _walk(way), "")
	_assert_in_chamber()
	assert_eq(_continent.caves.daylight_at(_continent.player.global_position), 0.0)

	assert_true(_continent.save_game())
	var place := _continent.player.global_position
	await _go_on()
	assert_almost_eq(_continent.player.global_position, place, Vector3.ONE * 0.05, "at the same place")
	_assert_in_chamber()

	var player := _continent.player
	player.set_appearance(_tall())
	way.reverse()
	assert_eq(await _walk(way), "")
	assert_almost_eq(player.global_position, Vector3(START.x, 20, START.y), Vector3(1, 0.1, 1), "outside again")
	assert_eq(_continent.falls, 0)
	assert_eq(_continent.caves.daylight_at(player.global_position), 1.0)


func test_what_is_on_the_hill_stays_there() -> void:
	await _start(CharacterAppearance.preset("human"))
	var way := _way()
	var middle := way[-1]
	var terrain := _continent.terrain
	# A brook over the chamber.
	var level := GroundHeight.at(terrain, middle) + 0.4
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 0, 0), Vector3(8, 0, 0), Vector3(8, 0, 8), Vector3(0, 0, 8)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(1, 0), Vector2(1, 0), Vector2(1, 0), Vector2(1, 0)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var player := _continent.player
	player.water.add_mesh(Vector3(middle.x - 4, level, middle.z - 4), AABB(Vector3.ZERO, Vector3(8, 0, 8)), arrays)
	assert_not_null(player.water.at(Vector3(middle.x, level - 0.4, middle.z)), "there is water on the hill")
	assert_null(player.water.at(middle), "and none in the chamber under it")

	player.global_position = middle + Vector3.UP * 0.2
	await wait_physics_frames(20)
	assert_false(player.swimming)
	_assert_in_chamber()

	# Who fell through the floor is put back on it, and who flies lands on it.
	player.global_position = middle + Vector3.DOWN * 4.0
	await wait_physics_frames(20)
	assert_eq(_continent.falls, 1)
	_continent.falls = 0
	_assert_in_chamber()
	_continent.fly()
	await wait_physics_frames(2)
	_continent.land()
	await wait_physics_frames(10)
	_assert_in_chamber()

	# The ground's hole is only in what is in memory, and no grass grows there.
	var hole := _cave().shape.holes[0]
	assert_false(GroundHeight.exists(terrain, hole))
	assert_false(terrain.data.get_regionp(hole).modified)
	var grass := GrassMap.new(terrain, player.water)
	grass.move_to(hole)
	while grass.work():
		pass
	var vertex := Vector2i(roundi(hole.x / SPACING), roundi(hole.z / SPACING))
	for beside: Vector2i in [Vector2i.ZERO, Vector2i.UP, Vector2i.LEFT]:
		assert_eq(grass.land[GrassMap.texel(vertex + beside) + 3], 0.0, "nothing grows in the hole or at its edge")
	assert_gt(grass.land[GrassMap.texel(vertex + 3 * Vector2i.UP) + 3], 0.0, "but it does farther on")


func test_the_light_from_outside_ends_in_the_cave() -> void:
	await _start(CharacterAppearance.preset("human"))
	var caves := _continent.caves
	var colors: PackedColorArray = _cave().shape.arrays[Mesh.ARRAY_COLOR]
	var vertices: PackedVector3Array = _cave().shape.arrays[Mesh.ARRAY_VERTEX]
	var lit := 0
	for i in vertices.size():
		if vertices[i].z < -20.0 and vertices[i].x > 6.0:
			lit += int(colors[i].r > 0.0)
	assert_eq(lit, 0, "no daylight on the rock of the chamber")
	var probes := _cave().find_children("*", "ReflectionProbe", true, false)
	assert_gt(probes.size(), 3)
	await wait_process_frames(2)
	var on_rock: ReflectionProbe = probes.pop_back()
	assert_eq(on_rock.reflection_mask, Cave.RENDER_LAYER, "the last one is for the rock, which takes its share of all")
	assert_almost_eq(on_rock.ambient_color.get_luminance(), _continent.sun_cycle.light_from_above().get_luminance(), 0.01)
	var chamber: ReflectionProbe = probes.back()
	assert_almost_eq(chamber.ambient_color.get_luminance(), Cave.LEAST_LIGHT.get_luminance(), 0.01, "nor on what stands in it")
	assert_gt((probes.front() as ReflectionProbe).ambient_color.get_luminance(), 1.5 * chamber.ambient_color.get_luminance(), "and some near the mouth")
	assert_eq(caves.daylight_at(Vector3(START.x, 20, START.y)), 1.0)


## A light with shadows costs from however far (#522), and by itself it has all the trees of the world drawn six times more (#524).
func test_the_lamps_cost_nothing_from_afar() -> void:
	await _start(CharacterAppearance.preset("human"))
	var with_shadows := _cave().find_children("*", "OmniLight3D", true, false).filter(func(light: OmniLight3D) -> bool: return light.shadow_enabled)
	assert_eq(with_shadows.size(), Shape.data().lamps.size(), "the lamps")
	assert_gt(with_shadows.size(), 0)
	for lamp: OmniLight3D in with_shadows:
		assert_true(lamp.distance_fade_enabled)
		var gone := lamp.distance_fade_begin + lamp.distance_fade_length
		assert_lt(gone, Cave.FAR, "it is out before the mouth is painted dark")
		assert_gt(lamp.distance_fade_begin, 80.0, "but not where one sees its light")
		assert_gte(lamp.distance_fade_shadow, gone, "and till then it does not shine through the rock")
		assert_eq(lamp.shadow_caster_mask & (ListShadows.LAYER | ListShadows.NEAR_LAYER), 0, "and from near by it has none of the trees drawn (#524)")
		assert_ne(lamp.shadow_caster_mask & Cave.RENDER_LAYER, 0, "but the rock")


## The walk on the continent (scenes/debug/world_walk.tscn) at an hour that one asks for (#525).
func test_the_rock_is_as_dark_at_night_in_the_walk_as_in_the_game() -> void:
	await _start(CharacterAppearance.preset("human"))
	_clock.paused = true
	await wait_process_frames(2)
	var by_day := _light_on_rock(_continent.caves)
	_clock.set_time(23.0)
	await wait_process_frames(2)
	var in_game := _light_on_rock(_continent.caves)
	assert_lt(in_game, by_day * 0.7, "it is dark in the game")
	_continent.free()
	var walk := WALK.instantiate()
	walk.read_arguments = false
	walk.world = SCRATCH.path_join("world")
	walk.layout = SCRATCH.path_join("layout.json")
	walk.caves_file = SCRATCH.path_join("caves.json")
	for with: StringName in [&"with_grass", &"with_trees", &"with_rocks", &"with_wonders", &"with_meadows", &"with_fields", &"with_towns"]:
		walk.set(with, false)
	walk.hour = 23.0
	add_child_autofree(walk)
	await wait_process_frames(2)
	assert_eq(walk.problem, "")
	assert_almost_eq(_light_on_rock(walk.caves), in_game, 0.02)


## How light the rock of the cave is before its share of the daylight is taken: that of its last probe.
func _light_on_rock(caves: Caves) -> float:
	var probes := caves.get_caves()[0].find_children("*", "ReflectionProbe", true, false)
	return (probes.back() as ReflectionProbe).ambient_color.get_luminance()
