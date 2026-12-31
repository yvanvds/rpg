extends GutTest
## End-to-end: the walk on the built continent (scenes/debug/world_walk.tscn, #268),
## with the game's player on a small world that this test builds itself: 1 x 1 km of
## hills, with a lake, a river, a mountain, a hole and the sea. The player walks over
## it without falling through; GroundHeight is what a ray hits, and copes with holes and
## the end of the world; the player swims across the lake, and is carried down the river
## (#295); every kind of place can be reached; flying and landing; the
## list of places; the grounds (#305) and the places to look at them; the grass (#283, #330), which
## one can leave out; and what it says without a built world, or with one that was
## painted with other grounds. How the real continent's
## water fits its ground is checked by tools/worldgen/build_water.py, whose tests are in
## test_worldgen_regions.gd.

const SCENE := preload("res://scenes/debug/world_walk.tscn")
const Keys := preload("res://tests/ui_keys.gd")
const GroundPlaces := preload("res://scripts/debug/ground_places.gd")
const GroundFlicker := preload("res://tools/ground_flicker.gd")
const BuiltWater := preload("res://tools/worldgen/built_water.gd")
const SWELL := "res://scenes/world/sea_swell.gdshaderinc"
const SCRATCH := "user://test_world_walk/"
const SPACING := 2.0
const SIZE := 256
## Vertices round here have a hole in the ground.
const HOLE := Vector2(-120, -200)
const LAKE := Vector2(-250, 150)
const LAKE_LEVEL := 14.0
const PEAK := Vector2(150, -300)
const RIVER_Z := -100.0
## South of this line the ground is painted as rock, and else as grassland.
const ROCK_Z := 340.0
## And east of this one, down to the sea, as beach.
const BEACH_X := 320.0
const RIVER_LEVEL := 12.0
## Metres east of the lake where the steep part of a river is: farther than a brook is drawn.
const STEEP_AT := 3000.0
## The stones of the brook, from the corners of their squares.
const STONES := [Vector3(3, 20, 4), Vector3(20, 20, 9), Vector3(5, 20, 6)]
## The corner of the square with those that one can bump against (#371), and those: from that corner, how high their middle
## is above the ground, and half as wide and as high as they are. A large one, a small one, and two next to each other.
const LARGE_AT := Vector2(0, 7 * 32)
const LARGE := [[Vector2(16, 16), 0.2, 0.7, 0.6], [Vector2(7, 16), 0.0, 0.4, 0.2], [Vector2(24, 8), 0.2, 0.7, 0.6], [Vector2(25.6, 8), 0.2, 0.7, 0.6]]
## The boulder of the rapids (#374), and half as wide and as high as it is.
const BOULDER := Vector2(48, 296)
const BOULDER_SIZE := 1.6
## The river's water runs east, in m/s.
const RIVER_SPEED := 1.2
## For each corner of its water: metres to the sea, wide and deep.
static var COURSE := PackedFloat32Array([1000.0, 20.0, 1.5, 1000.0, 20.0, 1.5, 1000.0, 20.0, 1.5, 1000.0, 20.0, 1.5])


## Has its turn after every other node of a frame: what one finds then is what is drawn.
class LastOfFrame:
	extends Node
	signal processed

	func _init() -> void:
		process_priority = 1000

	func _process(_delta: float) -> void:
		processed.emit()


var _walk: Node3D
var _ticks := Engine.physics_ticks_per_second


func before_all() -> void:
	_remove_scratch()
	_build("world")
	# The same ground, without any water built.
	OS.execute("cp", PackedStringArray(["-r", _scratch("world"), _scratch("dry")]))
	OS.execute("rm", PackedStringArray(["-r", _scratch("dry/water")]))


func after_all() -> void:
	_remove_scratch()


func after_each() -> void:
	for action: StringName in [&"move_forward", &"sprint", &"jump", &"dive"]:
		Input.action_release(action)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = _ticks


func _remove_scratch() -> void:
	OS.execute("rm", PackedStringArray(["-rf", _scratch("")]))


func _scratch(path: String) -> String:
	return ProjectSettings.globalize_path(SCRATCH).path_join(path)


## The ground: hills of up to 14 degrees, that go down to the sea in the south and the east.
func _ground(x: float, z: float) -> float:
	var height := 20.0 + 5.0 * sin(x / 30.0) * cos(z / 24.0)
	height += 90.0 * exp(-Vector2(x, z).distance_squared_to(PEAK) / 5000.0)
	height -= 60.0 * smoothstep(250.0, 500.0, maxf(x, z))
	height = lerpf(LAKE_LEVEL - 4.0, height, smoothstep(30.0, 90.0, Vector2(x, z).distance_to(LAKE)))
	return lerpf(RIVER_LEVEL - 1.5, height, smoothstep(7.0, 40.0, absf(z - RIVER_Z)))


func _build(world: String) -> void:
	for folder: String in ["terrain", "ground", "water"]:
		DirAccess.make_dir_recursive_absolute(_scratch(world.path_join(folder)))
	for rz in range(-1, 1):
		for rx in range(-1, 1):
			_region(Vector2i(rx, rz)).save(_scratch(world.path_join("terrain")).path_join(Terrain3DUtil.location_to_filename(Vector2i(rx, rz))))
	_write(world.path_join("terrain/terrain.json"), {"spacing": SPACING, "region_size": SIZE, "regions": 4, "sea_level": 0.0, "ground": "small", "grounds": GroundMix.grounds()})
	_write(world.path_join("ground/water.json"), {"river_columns": ["x", "z", "level", "width", "depth", "bank"], "lakes": [{"id": "mere", "level": LAKE_LEVEL}],
			"streams": [{"id": "rill_brook", "name": "Rill Brook", "width": [0.4, 1.4], "half": [40, 200, 20], "end": [140, 200, 15]}, {"id": "brook_1_2", "name": ""}],
			"rivers": [{"id": "beck", "points": range(-500, 200, 10).map(func(x: int) -> Array: return [x, RIVER_Z, RIVER_LEVEL, 20, 1.5, 12.6])}]})
	_write("layout.json", {"fixed_points": [{"id": "village", "name": "Village", "at": [-60, 40]}], "features": [
		{"id": "land", "type": "coast", "name": "Land", "center": [200, 0], "radius": 500},
		{"id": "tops", "type": "mountains", "name": "Tops", "width": 200, "line": [[100, -330], [200, -330]]},
		{"id": "wood", "type": "forest", "name": "Wood", "outline": [[-100, 200], [100, 200], [100, 400], [-100, 400]]},
		{"id": "gap", "type": "pass", "name": "Gap", "line": [[0, 0], [20, 50], [40, 100]]},
		{"id": "mere", "type": "lake", "name": "Mere", "center": [LAKE.x, LAKE.y], "radius": 60},
		{"id": "beck", "type": "river", "name": "Beck", "source": [-500, RIVER_Z]},
	], "settlements": [
		{"id": "village", "name": "Village", "kind": "town", "at": [-60, 40], "radius": 50},
		{"id": "old_ring", "name": "The Old Ring", "kind": "grove", "at": [60, 60], "radius": 40},
		{"id": "ford", "name": "Greenford", "kind": "camp", "at": [0, RIVER_Z - 50], "radius": 50},
		{"id": "wide", "name": "Wide", "kind": "city", "at": [100, 100], "outline": [[50, 50], [160, 50], [160, 180], [50, 180]]},
		{"id": "holm", "name": "Holm", "kind": "grove", "at": [LAKE.x, LAKE.y], "radius": 20},
	]})
	# The lake and the river, each as one square of water.
	var file := FileAccess.open(_scratch(world.path_join("water/water.bin")), FileAccess.WRITE)
	var meshes := []
	for water: Array in [[Rect2(LAKE.x - 100, LAKE.y - 100, 200, 200), LAKE_LEVEL, Vector2.ZERO], [Rect2(-500, RIVER_Z - 20, 700, 40), RIVER_LEVEL, Vector2(RIVER_SPEED, 0)],
			# And a brook, that goes on under the lake, and the steep part of a river, on a slope far away, and rapids beside that.
			[Rect2(LAKE.x - 1, LAKE.y - 1, 2, 2), LAKE_LEVEL - 0.1, Vector2.RIGHT], [Rect2(LAKE.x + STEEP_AT, LAKE.y, 2, 2), LAKE_LEVEL, Vector2.RIGHT],
			[Rect2(LAKE.x + STEEP_AT, LAKE.y + 10, 2, 2), LAKE_LEVEL, Vector2.RIGHT]]:
		var over: Rect2 = water[0]
		meshes.append({"at": [over.position.x, over.position.y], "vertices": 4, "triangles": 2})
		var corners := PackedVector3Array([Vector3(0, water[1], 0), Vector3(over.size.x, water[1], 0), Vector3(over.size.x, water[1], over.size.y), Vector3(0, water[1], over.size.y)])
		var up := PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
		file.store_buffer(corners.to_byte_array() + up.to_byte_array() + PackedVector2Array([water[2], water[2], water[2], water[2]]).to_byte_array()
				+ COURSE.to_byte_array() + _zeros(4 * (16 if meshes.size() >= 3 else 8)) + PackedInt32Array([0, 1, 2, 0, 2, 3]).to_byte_array())
	file.close()
	for i in [2, 3, 4]:
		meshes[i].box = [-0.1, LAKE_LEVEL - 0.2, -0.1, 2.1, LAKE_LEVEL + 0.1, 2.1]
		meshes[i].of = ["brook", "river", "rapids"][i - 2]
	# Its stones: two of the first shape in the square round the origin, and one of the second far away.
	var stones := FileAccess.open(_scratch(world.path_join("water/stones.bin")), FileAccess.WRITE)
	stones.store_buffer(PackedInt32Array([0, 0, 0, 2, 0, 14, 0, 2, 0, 1, 0, 7, 3, LARGE.size(), 0]).to_byte_array())
	for at: Vector3 in STONES:
		stones.store_buffer(PackedFloat32Array([0.3, 0, 0, at.x, 0, 0.2, 0, at.y, 0, 0, 0.3, at.z, 15.0, 0.5, 0.0, 0.0]).to_byte_array())
	for stone: Array in LARGE:
		var place: Vector2 = LARGE_AT + stone[0]
		stones.store_buffer(PackedFloat32Array([stone[2], 0, 0, stone[0].x, 0, stone[3], 0, _ground(place.x, place.y) + stone[1], 0, 0, stone[2], stone[0].y,
				0.0, 0.5, 0.0, 0.0]).to_byte_array())
	stones.close()
	var boulders := FileAccess.open(_scratch(world.path_join("water/boulders.bin")), FileAccess.WRITE)
	boulders.store_buffer(PackedInt32Array([0, 4, 0, 1, 0]).to_byte_array() + PackedFloat32Array([BOULDER_SIZE, 0, 0, BOULDER.x, 0, BOULDER_SIZE, 0, _ground(BOULDER.x, BOULDER.y),
			0, 0, BOULDER_SIZE, BOULDER.y - 256.0, 0.0, 0.5, 0.0, 0.3]).to_byte_array())
	boulders.close()
	_write(world.path_join("water/water.json"), {"ground": "small", "vertex": ["place", "normal", "flow", "to_sea", "width", "depth", "gone", "river", "torrent", "foam"], "of_brooks": ["along", "aside"], "meshes": meshes.slice(0, 2), "brooks": meshes.slice(2),
			"stones": {"cell": 32.0, "squares": 3, "shapes": 2, "count": 3 + LARGE.size()}, "boulders": {"cell": 64.0, "squares": 1, "shapes": 2, "count": 1}})


func _zeros(count: int) -> PackedByteArray:
	var bytes := PackedByteArray()
	bytes.resize(count)
	return bytes


func _region(place: Vector2i) -> Terrain3DRegion:
	var heights := PackedFloat32Array()
	var control := PackedInt32Array()
	for z in SIZE:
		for x in SIZE:
			var at := Vector2(place * SIZE + Vector2i(x, z)) * SPACING
			heights.append(_ground(at.x, at.y))
			control.append(Terrain3DUtil.enc_hole(at.distance_to(HOLE) < 7.0) \
					| Terrain3DUtil.enc_base(GroundMix.grounds().find("rock" if at.y > ROCK_Z else "beach" if at.x > BEACH_X else "grassland")))
	var region := Terrain3DRegion.new()
	region.location = place
	region.region_size = SIZE
	region.vertex_spacing = SPACING
	region.height_map = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, heights.to_byte_array())
	region.control_map = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, control.to_byte_array())
	region.calc_height_range()
	region.modified = true
	return region


func _write(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(_scratch(path), FileAccess.WRITE)
	file.store_string(JSON.stringify(data))


func _open(at := "", world := "world", with_grass := false, with_trees := false, with_rocks := false, with_wonders := false, with_meadows := false, with_fields := false) -> void:
	_walk = SCENE.instantiate()
	_walk.read_arguments = false
	_walk.world = _scratch(world)
	_walk.layout = _scratch("layout.json")
	_walk.start = at
	_walk.with_grass = with_grass
	_walk.with_trees = with_trees
	_walk.with_rocks = with_rocks
	_walk.with_wonders = with_wonders
	_walk.with_meadows = with_meadows
	_walk.with_fields = with_fields
	add_child_autofree(_walk)


## Lets the game run four times as fast, in steps as long as they always are, to the end of
## the test.
func _hurry() -> void:
	Engine.physics_ticks_per_second = _ticks * 4
	Engine.time_scale = 4.0


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func test_the_player_walks_over_the_ground() -> void:
	_open()
	assert_eq(_walk.problem, "")
	assert_almost_eq(_walk.player.global_position, Vector3(-60, _ground(-60, 40), 40), Vector3(0.01, 0.1, 0.01), "at the first fixed point")
	# Farther than the ground's collision reaches from there, and from one region to the
	# next. Faster than the player is, or it would take half a minute.
	_walk.go_to("-60,40", 60.0)
	_walk.player.sprint_speed = 25.0
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	var lowest := INF
	var highest := -INF
	var on_floor := 0
	for tick in 480:
		await get_tree().physics_frame
		var at: Vector3 = _walk.player.global_position
		var above := at.y - GroundHeight.at(_walk.terrain, at)
		lowest = minf(lowest, above)
		highest = maxf(highest, above)
		on_floor += int(_walk.player.is_on_floor())
	var walked: Vector3 = _walk.player.global_position - Vector3(-60, 0, 40)
	assert_gt(Vector2(walked.x, walked.z).length(), 150.0, "it got somewhere")
	assert_gt(walked.x, 60.0, "into the next region")
	assert_gt(lowest, -0.15, "never under the ground")
	assert_lt(highest, 2.0, "nor far above it")
	assert_gt(on_floor, 300, "on it, most of the time")
	assert_eq(_walk.falls, 0, "it was never put back")
	assert_false(_walk.flying)


func test_the_height_of_the_ground_is_what_a_ray_hits() -> void:
	_open()
	await wait_physics_frames(3)
	var space := _walk.get_world_3d().direct_space_state
	var worst := 0.0
	for i in 400:
		# All round, within the collision, and between the vertices too.
		var way := Vector2.from_angle(i * 1.7) * 100.0 * sqrt(i / 400.0)
		var at := Vector3(-60 + way.x, 0, 40 + way.y)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 200, at + Vector3.DOWN * 50, 1, [_walk.player.get_rid()]))
		assert_false(hit.is_empty(), "there is ground at %s" % at)
		if not hit.is_empty():
			worst = maxf(worst, absf(hit.position.y - GroundHeight.at(_walk.terrain, at)))
	assert_lt(worst, 0.1, "metres between the two")
	assert_gt(worst, 0.0)


func test_there_is_no_height_in_a_hole_nor_outside_the_regions() -> void:
	_open()
	var hole := Vector3(HOLE.x, 3, HOLE.y)
	for place: Vector3 in [hole, Vector3(-700, 3, 0), Vector3(0, 3, 9000)]:
		assert_true(is_nan(GroundHeight.at(_walk.terrain, place)), "at %s" % place)
		assert_eq(GroundHeight.at(_walk.terrain, place, 5.0), 5.0, "the caller's own height instead")
		assert_false(GroundHeight.exists(_walk.terrain, place))
		assert_eq(GroundHeight.on_ground(_walk.terrain, place), place, "nothing is moved there")
	var beside := Vector3(HOLE.x + 20, 3, HOLE.y)
	assert_true(GroundHeight.exists(_walk.terrain, beside))
	assert_almost_eq(GroundHeight.on_ground(_walk.terrain, beside).y, _ground(beside.x, beside.z), 0.1)


func test_every_kind_of_place_can_be_reached() -> void:
	_open("mere")
	var player: Player = _walk.player
	assert_eq(_walk.place_ids().slice(0, 12), ["village", "land", "tops", "wood", "gap", "mere", "beck", "old_ring", "ford", "wide", "holm", "rill_brook"])
	assert_between(player.global_position.y, LAKE_LEVEL + 0.9, LAKE_LEVEL + 3.0, "on the shore of the lake")
	assert_lt(Vector2(player.global_position.x, player.global_position.z).distance_to(LAKE), 100.0)
	assert_eq(_walk.water.get_child_count(), 5, "the lake, the river, the brooks, their stones and the boulders of the rapids")
	assert_eq(_walk.water.get_child(0).visibility_range_end, 0.0, "a lake is drawn however far it is")
	var box: AABB = _walk.water.get_child(0).global_transform * _walk.water.get_child(0).get_aabb()
	assert_eq(_walk.water.get_child(0).mesh.surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0], COURSE, "far from the sea, and how wide and deep")
	assert_almost_eq(box.position, Vector3(LAKE.x - 100, LAKE_LEVEL, LAKE.y - 100), Vector3.ONE * 0.01, "its water is at its level")

	assert_true(_walk.go_to("tops"))
	assert_lt(Vector2(player.global_position.x, player.global_position.z).distance_to(PEAK), 12.0, "on the peak")
	assert_true(_walk.go_to("beck"))
	assert_between(absf(player.global_position.z - RIVER_Z), 13.0, 16.0, "on the bank of the river")
	assert_true(_walk.go_to("rill_brook"))
	assert_almost_eq(absf(player.global_position.z - 200.0), 3.2, 0.01, "on the bank of the brook, halfway")
	assert_true(_walk.go_to("land"))
	assert_between(player.global_position.y, 1.0, 5.0, "by the sea")
	assert_true(_walk.go_to("wood"))
	assert_almost_eq(player.global_position, Vector3(0, _ground(0, 300), 300), Vector3(0.01, 0.1, 0.01))
	assert_true(_walk.go_to("30.5, -20", 90.0))
	assert_almost_eq(player.global_position, Vector3(30.5, _ground(30.5, -20), -20), Vector3(0.01, 0.1, 0.01))
	assert_almost_eq(player.get_facing(), Vector3.RIGHT, Vector3.ONE * 0.01, "90 degrees is east")
	assert_false(_walk.go_to("nowhere"))
	assert_false(_walk.flying)
	# The sea bed is no place to start on foot.
	assert_true(_walk.go_to("500,0"))
	assert_true(_walk.flying)
	assert_almost_eq(player.global_position.y, 5.0, 0.01)
	await wait_physics_frames(5)
	assert_eq(_walk.falls, 0)


func test_the_player_swims_across_the_lake() -> void:
	_open("mere")
	var player: Player = _walk.player
	var from := Vector2(player.global_position.x, player.global_position.z)
	Input.action_press(&"move_forward")
	_hurry()
	# The lake is some 150 m wide. Faster than the player is, or it would take a minute.
	player.walk_speed = 6.0
	player.swim_speed = 12.0
	var states: Array[bool] = [false]
	var worst := 0.0
	for tick in 1800:
		await get_tree().physics_frame
		if player.swimming != states[-1]:
			states.append(player.swimming)
		if player.swimming and player.global_position.y < LAKE_LEVEL:
			worst = maxf(worst, absf(player.global_position.y + player.get_float_depth() - LAKE_LEVEL))
		if states.size() > 2 and player.global_position.y > LAKE_LEVEL + 0.3:
			break
	assert_eq(states, [false, true, false] as Array[bool], "in, across, and out")
	assert_gt(player.global_position.y, LAKE_LEVEL + 0.2, "on the other side")
	assert_gt(Vector2(player.global_position.x, player.global_position.z).distance_to(from), 100.0)
	assert_lt(worst, 0.35, "at its surface all the way")
	assert_eq(_walk.falls, 0)


func test_the_river_carries_the_player_down() -> void:
	_open("-300,-113")
	var player: Player = _walk.player
	_walk.go_to("-300,-113", 180.0)
	_hurry()
	Input.action_press(&"move_forward")
	for tick in 900:
		await get_tree().physics_frame
		if player.global_position.z > RIVER_Z:
			break
	Input.action_release(&"move_forward")
	assert_true(player.swimming)
	var x := player.global_position.x
	await wait_physics_frames(300)
	assert_almost_eq(player.global_position.x - x, 5.0 * RIVER_SPEED, 0.5, "in five seconds, without a stroke")
	assert_almost_eq(player.global_position.y, RIVER_LEVEL - player.get_float_depth(), 0.05)


func test_where_the_water_is() -> void:
	_open()
	var level: WaterLevel = _walk.player.water
	var here := level.at(Vector3(LAKE.x, 0, LAKE.y))
	assert_eq(here.kind, WaterLevel.LAKE)
	assert_almost_eq(here.surface, LAKE_LEVEL, 0.001, "and not that of the brook that ends in it")
	assert_almost_eq(here.depth(), 4.0, 0.05)
	here = level.at(Vector3(-300, 0, RIVER_Z))
	assert_eq(here.kind, WaterLevel.RIVER)
	assert_almost_eq(here.depth(), 1.5, 0.05)
	assert_almost_eq(here.current, Vector3(RIVER_SPEED, 0, 0), Vector3.ONE * 0.001)
	here = level.at(Vector3(480, 0, 0))
	assert_eq(here.kind, WaterLevel.SEA)
	assert_almost_eq(here.surface, 0.0, 0.2)
	assert_almost_eq(here.ground, _ground(480, 0), 0.1)
	assert_eq(level.at(Vector3(9000, 0, 0)).depth(), INF, "past the regions the sea has no bottom")
	assert_null(level.at(Vector3(-60, 0, 40)), "the village")
	assert_null(level.at(Vector3(HOLE.x, -50, HOLE.y)), "a hole in the ground, also far below the sea")


## Who swims goes up and down with the waves that are drawn.
func test_the_waves_are_those_of_the_shader() -> void:
	_open()
	var level: WaterLevel = _walk.player.water
	var sea: ShaderMaterial = _walk.terrain.ocean_material
	var code := sea.shader.code + FileAccess.get_file_as_string(SWELL)
	var waves := RegEx.create_from_string("(?s)WAVE\\[WAVES\\] = \\{(.*?)\\};").search(code).get_string(1)
	var drawn: Array[Vector4] = []
	for wave in RegEx.create_from_string("vec4\\(([^)]*)\\)").search_all(waves):
		var numbers := wave.get_string(1).split_floats(",")
		drawn.append(Vector4(numbers[0], numbers[1], numbers[2], numbers[3]))
	assert_eq(drawn, WaterLevel.WAVES)
	# The rest of the sum, line for line: change scripts/world/water_level.gd with these.
	for line: String in ["at += 3.0 * sin(at.yx * 0.031 + vec2(0.0, 1.7)) + 1.3 * sin(at.yx * 0.083 + vec2(2.1, 0.4));",
			"float phase = dot(at, WAVE[i].xy) * k - swell_time * sqrt(9.8 * k);", "return sum * swell;",
			"return mix(swell_at_shore, 1.0, smoothstep(0.0, swell_whole_at, depth));",
			"calm = swell_over(sea_level - ground_at(place.xz));"]:
		assert_string_contains(code, line)
	for id: String in ["swell", "swell_at_shore", "swell_whole_at"]:
		assert_not_null(sea.get_shader_parameter(id), "%s is in the material, where the helper reads it" % id)
	await wait_process_frames(3)
	assert_gt(level.time, 0.0)
	level._process(0.0)  # A physics step may have come since the last frame.
	assert_almost_eq(float(sea.get_shader_parameter("swell_time")), level.time, 0.0001)


## The view under water (#296), with the player's own camera: on when they dive, and off when
## they come up; and as a free camera goes through the sea, and down a hole lower than it.
## Every frame is right as it is drawn. At its start, when process_frame comes, it is not yet:
## the physics step has moved the camera by then, and the view follows in _process() (#320).
func test_the_view_changes_as_the_camera_dives_and_comes_up() -> void:
	_open("mere")
	var player: Player = _walk.player
	var view: UnderwaterView = _walk.terrain.get_node(^"UnderwaterView")
	var camera: Camera3D = player.get_node(^"%Camera3D")
	_walk.fly()
	player.global_position = Vector3(LAKE.x, 40, LAKE.y)
	_walk.land()
	await wait_physics_frames(60)
	assert_false(view.visible, "at the surface")
	# Steps as long as ever, with several frames to each, as on a fast display.
	Engine.time_scale = 0.5
	Engine.physics_ticks_per_second = _ticks / 2
	var last := LastOfFrame.new()
	add_child_autofree(last)
	for part: Array in [[&"dive", true], [&"jump", false]]:
		Input.action_press(part[0])
		var changes := 0
		var was := view.visible
		var nearest := INF
		for frame in 800:
			# The mouse turns the camera also in frames without a physics step (#322).
			player.rotate_camera(Vector2(0, 12.0 * sin(frame * 0.2)))
			await last.processed
			nearest = minf(nearest, absf(camera.global_position.y - LAKE_LEVEL))
			assert_eq(view.visible, camera.global_position.y < LAKE_LEVEL)
			assert_eq(camera.get_cull_mask_value(20), not view.visible, "with one or the other surface")
			changes += int(view.visible != was)
			was = view.visible
			if changes > 0 and absf(camera.global_position.y - LAKE_LEVEL) > 0.4:
				break
		Input.action_release(part[0])
		assert_eq(view.visible, part[1])
		assert_eq(changes, 1, "once")
		assert_gt(nearest, Player.CAMERA_CUT - 0.0002, "metres: the surface never cuts through the near plane")
	player.set_physics_process(false)
	_walk.set_physics_process(false)
	var free := Camera3D.new()
	_walk.add_child(free)
	free.make_current()
	for place: Array in [[Vector3(480, -1, 0), true], [Vector3(480, 1, 0), false], [Vector3(-300, RIVER_LEVEL - 0.5, RIVER_Z), true],
			[Vector3(-300, RIVER_LEVEL + 0.5, RIVER_Z), false], [Vector3(HOLE.x, -20, HOLE.y), false], [Vector3(-60, -20, 40), false]]:
		free.global_position = place[0]
		await wait_process_frames(2)
		assert_eq(view.visible, place[1], "at %s" % place[0])


func test_landing_on_water_one_floats() -> void:
	_open("mere")
	var player: Player = _walk.player
	_walk.fly()
	player.global_position = Vector3(LAKE.x, 40, LAKE.y)
	_walk.land()
	await wait_physics_frames(30)
	assert_true(player.swimming)
	assert_almost_eq(player.global_position.y, LAKE_LEVEL - player.get_float_depth(), 0.05)
	var arm: SpringArm3D = player.get_node(^"%SpringArm3D")
	player.camera_pitch = deg_to_rad(30)
	await wait_physics_frames(60)
	assert_gt(arm.position.length(), 0.5, "the camera is lifted out of the water")
	_walk.fly()
	await wait_physics_frames(3)
	assert_eq(arm.position, Vector3.ZERO, "and in flight it is not (#323)")
	assert_false(player.swimming)
	assert_eq(player.motion_mode, CharacterBody3D.MOTION_MODE_GROUNDED)


func test_flying_and_landing() -> void:
	_open()
	await wait_physics_frames(2)
	_press(KEY_F)
	assert_true(_walk.flying)
	var player: Player = _walk.player
	Input.action_press(&"jump")
	await wait_physics_frames(20)
	Input.action_release(&"jump")
	assert_gt(player.global_position.y, _ground(-60, 40) + 15.0, "jump rises")
	_walk.player.look_toward(Vector3.RIGHT)
	player.rotate_camera(Vector2(0, 300))
	Input.action_press(&"move_forward")
	await wait_physics_frames(60)
	Input.action_release(&"move_forward")
	var at := player.global_position
	assert_gt(at.x, -45.0, "it goes where the camera looks")
	assert_gte(at.y, GroundHeight.at(_walk.terrain, at) + 0.4, "but not into the ground")
	_press(KEY_F)
	assert_false(_walk.flying)
	await wait_physics_frames(10)
	assert_true(player.is_on_floor(), "it stands on the ground")
	assert_almost_eq(player.global_position.y, GroundHeight.at(_walk.terrain, player.global_position), 0.15)
	assert_eq(_walk.falls, 0)

	# Past the end of the regions there is only sea.
	_walk.fly()
	player.global_position = Vector3(900, 10, 0)
	_press(KEY_F)
	assert_true(_walk.flying, "there is nothing to land on")
	# On foot one does not get there: from the edge on it flies.
	_walk.go_to("village")
	player.global_position = Vector3(900, 10, 0)
	await wait_physics_frames(3)
	assert_true(_walk.flying)


func test_esc_opens_the_settings() -> void:
	_open()
	await wait_physics_frames(2)
	Keys.press(get_viewport(), KEY_ESCAPE)
	assert_true(_walk.settings_screen.is_open())
	assert_false(_walk.player.controls_enabled)
	Keys.press(get_viewport(), KEY_ESCAPE)
	assert_false(_walk.settings_screen.is_open())
	assert_true(_walk.player.controls_enabled)


func test_the_grounds_lie_there_and_have_their_places() -> void:
	_open("-60,40")
	assert_eq(_walk.problem, "")
	var ids: Array = _walk.place_ids()
	assert_eq(ids.slice(12), GroundPlaces.PLACES.keys().map(func(place: String) -> String: return "ground_" + place), "behind those of the layout")
	assert_eq(ids[0], "village")
	var material: Terrain3DMaterial = _walk.terrain.material
	assert_eq(material.resource_path, GroundMix.MATERIAL)
	assert_true(material.shader_override_enabled)
	assert_eq(material.shader_override.resource_path, "res://scenes/world/ground.gdshader")
	var parameters: Dictionary = material.get(&"_shader_parameters")
	assert_not_null(parameters.get("variation"), "the noise that varies the ground")
	assert_eq(parameters.get("sea_level"), 0.0)

	var assets: Terrain3DAssets = _walk.terrain.assets
	assert_eq(assets.resource_path, GroundMix.TEXTURES)
	assert_between(assets.get_texture_count(), 1, 32, "Terrain3D has room for them")
	for id in assets.get_texture_count():
		var asset := assets.get_texture_asset(id)
		assert_not_null(asset.albedo_texture, asset.name)
		assert_not_null(asset.normal_texture, asset.name)
	# And the shader has got the settings that mix them.
	var mix := GroundMix.read()
	assert_eq(GroundMix.problems(mix, assets), PackedStringArray())
	var expected := GroundMix.parameters(mix, assets)
	for parameter: String in expected:
		assert_eq(parameters.get(parameter), expected[parameter], parameter)
	await wait_physics_frames(3)
	assert_true(_walk.player.is_on_floor())

	# This small world ends before the places of the real one: there it flies over the sea.
	for place: String in GroundPlaces.PLACES:
		assert_true(_walk.go_to("ground_" + place), place)
		var at: Vector3 = _walk.player.global_position
		var there: Array = GroundPlaces.PLACES[place].at
		assert_almost_eq(Vector2(at.x, at.z), Vector2(there[0], there[1]), Vector2.ONE * 0.01, place)
	_walk.go_to("ground_grassland")
	assert_almost_eq(_walk.player.get_facing(), Vector3.FORWARD, Vector3.ONE * 0.01, "as the place has it")


func test_a_continent_painted_with_other_grounds_has_to_be_painted_again() -> void:
	var path := "world/terrain/terrain.json"
	var facts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_scratch(path)))
	# As before #305, and with the same grounds in another order.
	var before := facts.duplicate()
	before.erase("grounds")
	before.textures = ["meadow", "dry_grass"]
	var turned := facts.duplicate(true)
	turned.grounds.reverse()
	for other: Dictionary in [before, turned]:
		_write(path, other)
		_open()
		assert_null(_walk.terrain)
		assert_string_contains(_walk.problem, "tools/worldgen/build_regions.py")
		assert_false(_walk.problem.contains("build_ground.py"), "the ground itself is still right")
		assert_true(_walk.get_node(^"Ui/Root/Problem").is_open())
		_walk.free()
	_write(path, facts)
	_open()
	assert_eq(_walk.problem, "")


func test_the_settings_of_the_grounds_fit_the_shader() -> void:
	var code := FileAccess.get_file_as_string("res://scenes/world/ground.gdshader")
	var sizes := {}
	for found: RegExMatch in RegEx.create_from_string("const int (MAX_[A-Z_]+) = (\\d+);").search_all(code):
		sizes[found.get_string(1)] = found.get_string(2).to_int()
	assert_eq(sizes.MAX_LAYERS_EACH, GroundMix.MAX_LAYERS_EACH)
	var arrays := {}
	for found: RegExMatch in RegEx.create_from_string("uniform vec4 (\\w+)\\[(MAX_[A-Z_]+)\\];").search_all(code):
		arrays[found.get_string(1)] = sizes[found.get_string(2)]
	var given := {}
	var parameters := GroundMix.parameters(GroundMix.read(), load(GroundMix.TEXTURES))
	for parameter: String in parameters:
		given[parameter] = parameters[parameter].size()
	assert_eq(given, arrays, "each array of the shader, as long as it is there")


## Rendered only with a display (xvfb-run, not --headless): beach and grassland in stripes of 12 m, as
## the camera walks over them (#311). Of #282, 4.9 % of the pixels flickered.
func test_the_ground_is_calm_when_the_camera_moves() -> void:
	if DisplayServer.get_name() == "headless":
		pass_test("headless: the ground is rendered only with a display")
		return
	var settings: Node = get_node("/root/GameSettings")
	settings.reset()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1920, 1080)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child_autofree(viewport)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, 30, 0)
	viewport.add_child(light)
	var camera := Camera3D.new()
	camera.fov = 65.0
	viewport.add_child(camera)
	camera.look_at_from_position(Vector3(64, 1.75, 90), Vector3(64, 0, 80))
	camera.make_current()
	var terrain := Terrain3D.new()
	terrain.vertex_spacing = SPACING
	GroundMix.lay_on(terrain, -100.0)
	viewport.add_child(terrain)
	terrain.set_camera(camera)
	terrain.region_size = SIZE
	var painted := [GroundMix.grounds().find("beach"), GroundMix.grounds().find("grassland")]
	var region := _region(Vector2i.ZERO)
	region.height_map.fill(Color.BLACK)
	var control := PackedInt32Array()
	for z in SIZE:
		for x in SIZE:
			var grass := 0.5 + 0.5 * sin((x + 0.4 * z) * SPACING * TAU / 24.0)
			control.append(Terrain3DUtil.enc_base(painted[0]) | Terrain3DUtil.enc_overlay(painted[1]) | Terrain3DUtil.enc_blend(roundi(255 * grass)))
	region.control_map = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, control.to_byte_array())
	region.calc_height_range()
	terrain.data.add_region(region)
	await wait_process_frames(30)
	var clear := await GroundFlicker.measure(viewport, terrain, camera, Vector3.FORWARD, 0.4, ProjectSettings.globalize_path("user://screenshots/ground_flicker"))
	gut.p("%.2f %% change clearly, %.2f %% flicker" % [clear.x, clear.y])
	assert_lt(clear.y, 0.5, "it is calm")
	assert_lt(clear.x, 3.0, "and gets its detail gradually as one comes nearer")


func test_a_new_ground_needs_only_settings() -> void:
	var assets: Terrain3DAssets = load(GroundMix.TEXTURES)
	var mix := {
		"painted": {"bog": {"family": "marsh", "bare": 0.5, "afar": [1.0, 1.0, 0.0], "afar_strength": 0.7}, "floe": {"family": "ice"}},
		"families": {
			"ice": {"layers": [{"texture": "snow_soft"}]},
			"marsh": {"cool": [0.5, 0.6, 0.7], "shore": 0.0, "bands": 0.4, "tone": [0.2, 0.1, 0.0, 0.0, 0.0], "layers": [
				{"texture": "soil_firm"},
				{"texture": "sand_ripples", "times": 2.0, "cover": 0.5, "sizes": [0.0, 3.0, 4.0, 0.0, 0.0], "sides": true, "shades": true},
				{"texture": "soil_turf", "cover": 0.1, "sizes": [4.0, 3.0, 0.0, 0.0, 0.0], "soft": 0.0, "slope": [0, 60], "from": 25.0},
			]},
		},
	}
	assert_eq(GroundMix.problems(mix, assets), PackedStringArray())
	assert_eq(GroundMix.grounds(mix), ["bog", "floe"], "by the numbers that the regions are painted with")
	var got := GroundMix.parameters(mix, assets)
	assert_eq(got.painted_as[0], Vector4(1, 0.5, 0.7, 0), "the bog is the second family")
	assert_eq(got.painted_afar[0], Vector4(1, 1, 0, 0))
	assert_eq(got.painted_as[1], Vector4(0, 0, 0, 0))
	assert_almost_eq(got.family_layers[1], Vector4(1, 3, 0.4, 3), Vector4.ONE * 0.001, "its layers come after those of the first")
	assert_almost_eq(got.family_cool[1], Vector4(0.5, 0.6, 0.7, 0), Vector4.ONE * 0.001)
	assert_eq(got.layer_texture[2], Vector4(1, 0.5, 0.8, 1), "twice as large, so it repeats half as often")
	assert_almost_eq(got.layer_sizes[2], Vector4(0.6, 0.8, 0, 0), Vector4.ONE * 0.001)
	assert_eq(got.layer_finest[2].x, 0.0)
	assert_almost_eq(got.layer_finest[3].x, 0.8, 0.001, "the finest of the five sizes")
	assert_almost_eq(got.layer_sizes[3], Vector4(0.6, 0, 0, 0), Vector4.ONE * 0.001)
	assert_almost_eq(got.family_finest[1].x, 0.2, 0.001)
	assert_almost_eq(got.family_tone[1], Vector4(0.1, 0, 0, 0), Vector4.ONE * 0.001)
	assert_eq(got.layer_cover[2].w, 3.0, "from all sides, and it only shades")
	assert_almost_eq(got.layer_cover[2].x, 0.0, 0.001, "half of the noise is above its mean")
	# One in ten of a normal spread lies above 1.28 times the usual distance from the mean.
	assert_almost_eq(got.layer_cover[3].x, 1.2816 * sqrt(1.0 + 0.35 * 0.35), 0.002)
	assert_almost_eq(got.layer_place[3].x, 0.5, 0.001, "it ends where the slope is 60 degrees")
	assert_almost_eq(got.layer_place[3].y, 1.0, 0.001)
	assert_lt(got.layer_place[2].x, 0.0, "the others lie on every slope")
	assert_eq(got.layer_tint[3].w, 25.0)


func test_a_ground_says_what_a_foot_does_to_it() -> void:
	var assets: Terrain3DAssets = load(GroundMix.TEXTURES)
	var mix := {
		"painted": {"ash": {"family": "ash", "tracks": "soft", "tracks_wet": "firm"}, "drift": {"family": "ash", "tracks": "soft"}, "slab": {"family": "slab"}},
		"tracks": {"soft": {"deep": 0.05, "puff": 1.0}, "firm": {"deep": 0.01}},
		"families": {"ash": {"layers": [{"texture": "snow_soft"}, {"texture": "rock_rubble", "holds": 0.2}]}, "slab": {"layers": [{"texture": "snow_soft"}]}},
	}
	assert_eq(GroundMix.problems(mix, assets), PackedStringArray())
	var tracks := GroundMix.tracks(mix)
	assert_eq([tracks[0][0].deep, tracks[0][1].deep], [0.05, 0.01], "dry, and wet by the sea")
	assert_eq(tracks[0][0].wall, GroundMix.TRACKS.wall, "what it doesn't say is as usual")
	assert_eq(tracks[1][1].deep, 0.05, "the same when wet, if it says nothing")
	assert_eq(tracks[2], [null, null], "a slab takes none")
	var land: PackedVector4Array = GroundMix.parameters(mix, assets).layer_land
	assert_almost_eq(Vector3(land[0].w, land[1].w, land[2].w), Vector3(1.0, 0.2, 0.0), Vector3.ONE * 0.001, "and the shader draws them so")
	mix.tracks.soft.lasts = 0
	mix.painted.slab.tracks = "tar"
	mix.tracks.firm.depth = 1
	var problems := GroundMix.problems(mix, assets)
	for part: String in ["tracks soft do not last", "no known tracks: \"tar\"", "unknown setting: depth"]:
		assert_true(Array(problems).any(func(problem: String) -> bool: return problem.contains(part)), part)
	assert_eq(problems.size(), 3)


func test_wrong_settings_of_a_ground_are_named() -> void:
	var assets: Terrain3DAssets = load(GroundMix.TEXTURES)
	assert_eq(GroundMix.problems({}, assets).size(), 2, "there is no family, and nothing is painted")
	var problems := GroundMix.problems({
		"painted": {"bog": {"family": "swamp"}},
		"families": {"soil": {"damp": 0.1, "colour": 1, "layers": [{"texture": "tar", "sizes": [1, 1]}, {"texture": "snow_soft", "times": 0}]}, "rock": {}},
	}, assets)
	for part: String in ["unknown setting: colour", "no known texture: \"tar\"", "needs 5 numbers for sizes", "layer 1 of family soil has no size",
			"family rock has 0 layers", "no known family: \"swamp\""]:
		assert_true(Array(problems).any(func(problem: String) -> bool: return problem.contains(part)), part)
	assert_eq(problems.size(), 6)
	var many := {}
	for i in 33:
		many["ground_%d" % i] = {"family": "soil"}
	var soil := {"soil": {"layers": [{"texture": "soil_firm"}]}}
	assert_eq(GroundMix.problems({"painted": many, "families": soil}, assets).size(), 1, "a control map has room for 32")
	assert_eq(GroundMix.problems({"painted": {}, "families": soil}, assets).size(), 1, "nothing to paint with")


func test_there_is_grass_unless_one_wants_none() -> void:
	_open("-60,40")
	assert_null(_walk.grass)
	assert_eq(get_tree().get_nodes_in_group(GrassField.GROUP), [])
	assert_eq(_walk.terrain.material.get(&"_shader_parameters").afar_with_grass, Vector3(GroundMix.AFAR.x, GroundMix.AFAR.y, 0.0), "the ground is as it was")
	_press(KEY_G)
	assert_null(_walk.grass)
	_walk._read_arguments(PackedStringArray(["--at", "village", "--no-grass"]))
	assert_false(_walk.with_grass)
	assert_eq(_walk.start, "village")
	assert_eq(_walk.problem, "")
	_walk.free()

	_open("-60,40", "world", true)
	assert_eq(_walk.problem, "")
	var map: GrassMap = _walk.grass.map
	assert_eq(map.waiting, 0, "it is all there at once")
	assert_gt(map.land[GrassMap.texel(Vector2i(-30, 20)) + 3], 0.9, "round the player's feet")
	assert_eq(_walk.grass.walker, _walk.player)
	_walk.go_to("300,-60")
	assert_gt(map.land[GrassMap.texel(Vector2i(150, -30)) + 3], 0.9, "and where they go")
	_press(KEY_G)
	assert_false(_walk.grass.visible)
	assert_eq(_walk.terrain.material.get(&"_shader_parameters").afar_with_grass, Vector3(GroundMix.AFAR.x, GroundMix.AFAR.y, 0.0))
	_press(KEY_G)
	assert_true(_walk.grass.visible)
	_walk._read_arguments(PackedStringArray(["--at", "village"]))
	assert_true(_walk.with_grass)
	assert_true((autofree(SCENE.instantiate()) as Node3D).with_grass, "by itself")


func test_there_are_trees_unless_one_wants_none() -> void:
	var stands := Vector3(-60, _ground(-60, 34), 34)
	SmallForest.write(_scratch("world"), {"oak_tall": [stands]}, "small")
	_open("-60,40", "world", false, true)
	assert_eq(_walk.problem, "")
	assert_eq(_walk.player.hud.toasts.get_child_count(), 0)
	assert_eq(_walk.trees.near(_walk.player.global_position, 8.0).size(), 1)
	assert_eq(_walk.trees.find_children("*", "StaticBody3D", true, false).size(), 1, "its trunk is solid from the start")
	assert_eq(_walk.trees.walker, _walk.player)
	assert_eq(_walk.trees.terrain, _walk.terrain, "far away they stand on the ground as it is drawn")
	_walk.free()

	SmallForest.write(_scratch("world"), {"oak_tall": [stands]}, "an earlier one")
	_open("-60,40", "world", false, true)
	assert_eq(_walk.player.hud.toasts.get_child_count(), 1, "a message that they are of another ground")
	_walk.free()
	OS.execute("rm", PackedStringArray(["-r", _scratch("world/trees")]))
	_open("-60,40", "world", false, true)
	assert_eq(_walk.problem, "")
	assert_null(_walk.trees)
	assert_eq(_walk.player.hud.toasts.get_child_count(), 1, "a message that there are none")

	_walk._read_arguments(PackedStringArray(["--at", "village", "--no-trees"]))
	assert_false(_walk.with_trees)
	assert_eq(_walk.problem, "")
	_walk._read_arguments(PackedStringArray(["--at", "village"]))
	assert_true(_walk.with_trees)


func test_there_are_rocks_and_landmarks_unless_one_wants_none() -> void:
	var lies := Transform3D(Basis.IDENTITY, Vector3(-60, _ground(-60, 30), 30))
	SmallRocks.write(_scratch("world"), {"granite_house": [lies]}, "small",
			[{"id": "big_one", "name": "The Big One", "kind": "granite_house", "from": [-60, 44], "look": 0.0}])
	_open("big_one", "world", false, false, true)
	assert_eq(_walk.problem, "")
	assert_eq(_walk.player.hud.toasts.get_child_count(), 0)
	assert_almost_eq(_walk.player.global_position.x, -60.0, 1.0, "one arrives where it is seen from")
	assert_almost_eq(_walk.player.global_position.z, 44.0, 1.0)
	assert_eq(_walk.rocks.walker, _walk.player)
	assert_eq(_walk.rocks.terrain, _walk.terrain, "far away they stand on the ground as it is drawn")
	assert_eq(_walk.rocks.find_children("*", "StaticBody3D", true, false).size(), 1, "it is solid from the start")
	_hurry()
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await wait_physics_frames(400)
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	assert_gt(_walk.player.global_position.z, 30.0, "one can't walk through it")
	_walk.free()
	OS.execute("rm", PackedStringArray(["-r", _scratch("world/rocks")]))
	_open("-60,40", "world", false, false, true)
	assert_eq(_walk.problem, "")
	assert_null(_walk.rocks)
	assert_eq(_walk.player.hud.toasts.get_child_count(), 1, "a message that there are none")
	_walk._read_arguments(PackedStringArray(["--at", "village", "--no-rocks"]))
	assert_false(_walk.with_rocks)


## The mushrooms, the crystals and the ice (#419).
func test_there_are_large_mushrooms_to_go_to_unless_one_wants_none() -> void:
	var stands := Transform3D(Basis.IDENTITY, Vector3(-60, _ground(-60, 30), 30))
	SmallRocks.write(_scratch("world"), {"giant_russet": [stands]}, "small",
			[{"id": "court", "name": "The Court", "kind": "giant_russet", "from": [-60, 44], "look": 0.0}], "wonders")
	_open("court", "world", true, false, false, true)
	assert_eq(_walk.problem, "")
	assert_eq(_walk.player.hud.toasts.get_child_count(), 0)
	assert_almost_eq(_walk.player.global_position.x, -60.0, 1.0, "one arrives where it is seen from")
	assert_almost_eq(_walk.player.global_position.z, 44.0, 1.0)
	assert_eq(_walk.wonders.find_children("*", "StaticBody3D", true, false).size(), 1, "it is solid from the start")
	assert_eq(_walk.grass.map.wonders, _walk.wonders, "the grass keeps clear of it")
	assert_eq(_walk.wonders.terrain, _walk.terrain, "far away they stand on the ground as it is drawn")
	_walk.free()
	SmallForest.write(_scratch("world"), {"oak_tall": [Vector3(-60, _ground(-60, 34), 34)]}, "small")
	_open("-60,40", "world", false, true, false, true)
	assert_eq(_walk.player.hud.toasts.get_child_count(), 1, "a message that they were placed between other trees")
	_walk.free()
	for folder: String in ["trees", "wonders"]:
		OS.execute("rm", PackedStringArray(["-r", _scratch("world/" + folder)]))
	_open("-60,40", "world", false, false, false, true)
	assert_eq(_walk.problem, "")
	assert_null(_walk.wonders)
	assert_eq(_walk.player.hud.toasts.get_child_count(), 1, "a message that there are none")
	_walk._read_arguments(PackedStringArray(["--at", "village", "--no-wonders"]))
	assert_false(_walk.with_wonders)


## The flowers and the bushes of the open land (#416); what they do with the parts is in tests/test_meadows.gd.
func test_there_are_meadows_and_bushes_unless_one_wants_none() -> void:
	_write_meadows("small")
	_open("-60,40", "world", true, false, false, false, true)
	assert_eq(_walk.problem, "")
	assert_eq(_walk.player.hud.toasts.get_child_count(), 0)
	assert_eq(_walk.grass.map.gathers[GrassMap.texel(Vector2i(-30, 20)) + 3], GrassMap.OPEN_LAND + 1, "the part is on the map of the grass")
	assert_eq(_walk.bushes.near(_walk.player.global_position, 8.0).size(), 1)
	assert_eq(_walk.bushes.terrain, _walk.terrain, "far away they stand on the ground as it is drawn")
	assert_eq(_walk.bushes.walker, _walk.player)
	assert_null(_walk.trees)
	assert_false(_walk.grass.plants.is_covered(), "a bush is no forest, with an undergrowth of its own")
	_walk.free()
	_write_meadows("an earlier one")
	_open("-60,40", "world", true, false, false, false, true)
	assert_eq(_walk.player.hud.toasts.get_child_count(), 1, "a message that they are of another ground")
	_walk.free()
	OS.execute("rm", PackedStringArray(["-r", _scratch("world/meadows")]))
	_open("-60,40", "world", true, false, false, false, true)
	assert_eq(_walk.problem, "")
	assert_null(_walk.bushes)
	assert_eq(_walk.player.hud.toasts.get_child_count(), 1, "a message that there are none")
	_walk._read_arguments(PackedStringArray(["--at", "village", "--no-meadows"]))
	assert_false(_walk.with_meadows)
	assert_eq(_walk.problem, "")


## One part everywhere, and a bush before the player.
func _write_meadows(ground: String) -> void:
	SmallForest.write(_scratch("world/meadows"), {"gorse": [Vector3(-60, _ground(-60, 34), 34)]}, ground)
	OS.execute("rm", PackedStringArray([_scratch("world/meadows/trees/canopy.bin")]))
	var numbers := PackedByteArray()
	numbers.resize(256 * 256)
	numbers.fill(1)
	FileAccess.open(_scratch("world/meadows/parts.bin"), FileAccess.WRITE).store_buffer(numbers)
	_write("world/meadows/meadows.json", {"ground": ground, "parts": [{"region": "goldmead", "id": "poppy_field"}], "map": {"x": -512, "z": -512, "cell": 4, "count": 256}})


## The fields round a town (#496); what grows and stands on them is in tests/test_farmland.gd.
func test_there_are_fields_unless_one_wants_none() -> void:
	_write_fields("small")
	_open("-60,40", "world", true, false, false, false, false, true)
	assert_eq(_walk.problem, "")
	assert_eq(_walk.player.hud.toasts.get_child_count(), 0)
	assert_eq(_walk.farmland.crop_at(-60, 30), "wheat")
	assert_eq(_walk.farm_things.near(_walk.player.global_position, 8.0).size(), 1)
	assert_eq(_walk.grass.map.farm, _walk.farm_things, "no grass grows in it")
	assert_eq(_walk.grass.crops.get_parent(), _walk.grass)
	_walk.free()
	_write_fields("an earlier one")
	_open("-60,40", "world", true, false, false, false, false, true)
	assert_eq(_walk.player.hud.toasts.get_child_count(), 1, "a message that they are of another ground")
	_walk.free()
	OS.execute("rm", PackedStringArray(["-r", _scratch("world/fields")]))
	_open("-60,40", "world", true, false, false, false, false, true)
	assert_eq(_walk.problem, "")
	assert_null(_walk.farm_things)
	assert_eq(_walk.player.hud.toasts.get_child_count(), 1, "a message that there are none")
	_walk._read_arguments(PackedStringArray(["--at", "village", "--no-fields"]))
	assert_false(_walk.with_fields)
	assert_eq(_walk.problem, "")


## Wheat everywhere, and a haystack before the player.
func _write_fields(ground: String) -> void:
	DirAccess.make_dir_recursive_absolute(_scratch("world/fields"))
	var sown := PackedByteArray()
	sown.resize(2 * 128 * 128)
	for i in sown.size():
		sown[i] = 1 if i % 2 == 0 else 100  # The first field, and ten metres of room.
	FileAccess.open(_scratch("world/fields/hamlet_crops.bin"), FileAccess.WRITE).store_buffer(sown)
	var heights := PackedFloat32Array()
	for z in 65:
		for x in 65:
			heights.append(_ground(-124 + 2 * x, -24 + 2 * z))
	FileAccess.open(_scratch("world/fields/hamlet_ground.bin"), FileAccess.WRITE).store_buffer(heights.to_byte_array())
	_write("world/fields/hamlet.json", {"id": "hamlet", "at": [-60, 40], "map": {"x": -124, "z": -24, "cell": 1, "count": 128}, "ground": {"x": -124, "z": -24, "cell": 2, "count": 65},
			"parts": [], "fields": [{"grows": "wheat", "at": [-60, 40], "size": 16384, "way": 0.0}], "edges": [], "paths": {}, "bushes": [], "things": [{"kind": "haystack", "at": [-60, _ground(-60, 34), 34], "turn": 0.0}]})
	_write("world/fields/fields.json", {"ground": ground, "towns": ["hamlet"]})


## The undergrowth (#409) goes by the roof of the trees that stand there; what it does with it is in tests/test_undergrowth.gd.
func test_plants_grow_where_there_are_trees() -> void:
	_open("-60,40", "world", true, false)
	assert_false(_walk.grass.plants.is_covered(), "none without trees")
	_walk.free()
	SmallForest.write(_scratch("world"), {"oak_tall": [Vector3(-60, _ground(-60, 34), 34)]}, "small")
	_open("-60,40", "world", true, true)
	assert_true(_walk.grass.plants.is_covered())
	assert_eq(_walk.grass.map.kept_free_round.size(), Caves.read(_walk.caves_file).size() + 4, "but not before the caves, nor in the four round settlements")
	OS.execute("rm", PackedStringArray(["-r", _scratch("world/trees")]))


## The trees that have a name (#410) are in the list, and one is put before them.
func test_a_tree_with_a_name_is_a_place() -> void:
	SmallForest.write(_scratch("world"), {"oak_tall": [Vector3(-60, _ground(-60, 34), 34)]}, "small")
	var file := _scratch("world/trees/trees.json")
	var facts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	facts["named"] = [{"id": "old_tom", "name": "Old Tom", "why": "", "kind": "oak_tall", "forest": "wood", "x": -60, "z": 34, "from": [-60, 50]}]
	FileAccess.open(file, FileAccess.WRITE).store_string(JSON.stringify(facts))
	_open("old_tom", "world", true, true)
	assert_eq(_walk.problem, "")
	assert_has(_walk.place_ids(), "old_tom")
	var feet: Vector3 = _walk.player.global_position
	assert_lt(Vector2(feet.x, feet.z).distance_to(Vector2(-60, 50)), 1.0)
	OS.execute("rm", PackedStringArray(["-r", _scratch("world/trees")]))


## The passes, the summits and the fields in the snow (#441) of the file beside the layout.
func test_the_ways_up_beside_the_layout_are_places() -> void:
	_write("climbs.json", {"flats": [], "paths": [], "places": [{"id": "over", "name": "The Way Over", "kind": "pass", "at": [-60, 50], "look": 90}]})
	_open("over")
	DirAccess.remove_absolute(_scratch("climbs.json"))
	assert_eq(_walk.problem, "")
	assert_eq(_walk.find_places("pass"), ["gap", "over"], "beside the one of the layout")
	var feet: Vector3 = _walk.player.global_position
	assert_lt(Vector2(feet.x, feet.z).distance_to(Vector2(-60, 50)), 1.0)
	assert_almost_eq(angle_difference(_walk.player.camera_yaw, deg_to_rad(-90.0)), 0.0, 0.01, "looking east")


## The small lakes with a name (#443), of the file beside the layout too, where one stands to see them.
func test_the_small_lakes_beside_the_layout_are_places() -> void:
	_write("small_lakes.json", {"kinds": {}, "by_hand": [{"id": "wink", "name": "The Wink", "kind": "pond", "line": [[-40, 50, 5]], "from": [-60, 50], "look": 90},
			{"id": "blink", "name": "The Blink", "kind": "pond", "line": [[40, 50, 5]]}]})
	_open("wink")
	DirAccess.remove_absolute(_scratch("small_lakes.json"))
	assert_eq(_walk.problem, "")
	assert_eq(_walk.find_places("small lake"), ["wink"], "without a place to stand it is none")
	var feet: Vector3 = _walk.player.global_position
	assert_lt(Vector2(feet.x, feet.z).distance_to(Vector2(-60, 50)), 1.0)
	assert_almost_eq(angle_difference(_walk.player.camera_yaw, deg_to_rad(-90.0)), 0.0, 0.01, "looking east")


## Those by the water (#418) go by the shores of the world, with trees and without; what they do with them is in tests/test_water_plants.gd.
func test_plants_grow_by_the_water_without_trees_too() -> void:
	_open("-60,40", "world", true, false)
	assert_not_null(_walk.grass.map.shores)
	var waters: PackedByteArray = _walk.grass.map.waters
	assert_true(range(0, waters.size(), 4).any(func(at: int) -> bool: return waters.decode_u16(at) > 0 and waters[at + 3] > 0), "water with a kind of shore")
	if RenderingServer.get_rendering_device() != null:
		assert_not_null(_walk.grass.water_plants.map, "and those far away have their map")
	assert_eq(_walk.grass.map.kept_free_round.size(), Caves.read(_walk.caves_file).size() + 4, "not before the caves, nor in the four round settlements")


## Worked out on the GPU, so only with a display (xvfb-run, not --headless): the tufts that are drawn.
func test_the_grass_stands_on_the_ground() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: the tufts are listed only with a display")
		return
	get_node("/root/GameSettings").reset()
	var kinds := {}
	for place: String in ["-60,40", "-205,150", "0,330", "100,-300", "-300,-113"]:
		_open(place, "world", true)
		var camera := Camera3D.new()
		_walk.add_child(camera)
		var feet: Vector3 = _walk.player.global_position
		camera.look_at_from_position(feet + Vector3(0, 6, 9), feet)
		camera.make_current()
		_walk.grass.set_camera(camera)
		_walk.grass.snap()
		await wait_process_frames(4)
		var tufts: PackedVector4Array = _walk.grass.drawn()
		assert_gt(tufts.size(), 500, "at %s" % place)
		var worst := 0.0
		for i in range(0, tufts.size(), 7):
			var tuft := tufts[i]
			var at := Vector3(tuft.x, tuft.y, tuft.z)
			worst = maxf(worst, absf(tuft.y - GroundHeight.at(_walk.terrain, at)))
			kinds["short" if tuft.w < 0.3 else "tall"] = true
			assert_between(tuft.w, 0.0, 0.75, "as high as grass is")
			if _walk.player.water.at(at) != null:
				fail_test("grass in the water at %s" % at)
		assert_lt(worst, 0.12, "metres from the ground, at %s" % place)
		# The same again, however often one comes.
		_walk.go_to("400,-400")
		_walk.go_to(place)
		await wait_process_frames(4)
		var again: PackedVector4Array = _walk.grass.drawn()
		assert_eq(_sorted(again), _sorted(tufts), "the same field")
		_walk.free()
	assert_eq(kinds.size(), 2, "short grass, and tall")


## As the grass: only with a display. What lies on the ground (#337), in the walk itself.
func test_shells_and_wood_lie_on_the_beach_and_go_with_the_grass() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: things are listed only with a display")
		return
	get_node("/root/GameSettings").reset()
	_open("345,0", "world", true)
	var camera := Camera3D.new()
	_walk.add_child(camera)
	var feet: Vector3 = _walk.player.global_position
	camera.look_at_from_position(feet + Vector3(0, 6, 9), feet)
	camera.make_current()
	_walk.grass.set_camera(camera)
	_walk.grass.snap()
	await wait_process_frames(4)
	var found := 0
	for of_mesh in _walk.grass.strewn.drawn():
		for lies: Transform3D in of_mesh:
			found += 1
			# The grounds go over into each other within some metres.
			if lies.origin.x < BEACH_X - 6.0:
				fail_test("in the grass at %s" % lies.origin)
	assert_gt(found, 20, "things on the beach")
	_press(KEY_G)
	await wait_process_frames(4)
	assert_eq(_walk.grass.strewn.count(), PackedInt32Array(), "without the grass there is nothing")
	_press(KEY_G)
	await wait_process_frames(4)
	assert_eq(_walk.grass.strewn.drawn().map(func(of_mesh: Array) -> int: return of_mesh.size()).reduce(func(sum: int, more: int) -> int: return sum + more),
			found, "and with it they are there again")


## Metres: how wide each of the three strips of [method _strips] is.
const STRIP := 40.0


## Level ground in three strips from west to east, painted with [param ids] and as damp (0 to 1) as [param damp] says.
func _strips(ids: Array[int], damp: Array[float]) -> Terrain3D:
	const SIDE := 64
	var terrain: Terrain3D = autofree(Terrain3D.new())
	terrain.vertex_spacing = SPACING
	terrain.free_editor_textures = false
	GroundMix.lay_on(terrain, -100.0)
	add_child(terrain)
	terrain.set_clipmap_target(terrain)
	terrain.change_region_size(SIDE)
	var region := Terrain3DRegion.new()
	# Where both coordinates are below 0, of which not every GPU takes the remainder in the same way.
	region.location = Vector2i(-1, -1)
	region.region_size = SIDE
	region.vertex_spacing = SPACING
	region.height_map = Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RF)
	var control := PackedInt32Array()
	region.color_map = Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RGBA8)
	for z in SIDE:
		for x in SIDE:
			var strip := mini(int(x * SPACING / STRIP), 2)
			control.append(Terrain3DUtil.enc_base(ids[strip]))
			region.color_map.set_pixel(x, z, Color(1, 1, 1, damp[strip]))
	region.control_map = Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF, control.to_byte_array())
	region.calc_height_range()
	terrain.data.add_region(region)
	return terrain


## Has [param camera] look straight down on the middle of a strip, from so near that the finest grid is there too.
func _look_down_on(camera: Camera3D, strip: int) -> Vector3:
	var middle := Vector3((strip - 1.0) * STRIP - 68.0, 0.0, -64.0)
	camera.look_at_from_position(middle + Vector3.UP * 9.0, middle, Vector3.FORWARD)
	return middle


## Where the land is dry the sward is short and thin, and where it is damp high (#365).
func test_the_sward_is_short_and_thin_where_it_is_dry() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: the tufts are listed only with a display")
		return
	get_node("/root/GameSettings").reset()
	var camera: Camera3D = autofree(Camera3D.new())
	add_child(camera)
	camera.fov = 100.0
	camera.make_current()
	var terrain := _strips([0, 0, 0], [0.1, 0.5, 0.9])
	var field: GrassField = autofree(GrassField.new())
	add_child(field)
	field.begin(terrain, null, camera)
	var count := []
	var high := []
	for strip in 3:
		var middle := _look_down_on(camera, strip)
		field.snap()
		await wait_process_frames(4)
		var sum := 0.0
		var tufts := 0
		for tuft in field.drawn():
			if absf(tuft.x - middle.x) < 7.0 and absf(tuft.z - middle.z) < 7.0:
				sum += tuft.w
				tufts += 1
		count.append(tufts)
		high.append(sum / maxi(tufts, 1))
	gut.p("tufts %s, metres high %s" % [count, high])
	assert_gt(count[0], 100, "some grass stands there")
	assert_lt(count[0], 0.8 * count[1], "thinner where it is dry")
	assert_lt(high[0], 0.75 * high[1], "and shorter")
	assert_gt(high[2], 1.2 * high[1], "and higher where it is damp")


## Three strips of ground, seen from above: one with many tufts, one with few and one without.
func test_tufts_stand_in_clumps_as_many_as_the_ground_says() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: the tufts are listed only with a display")
		return
	get_node("/root/GameSettings").reset()
	var mix := GroundMix.read()
	mix.painted = {"many": mix.painted.plains.merged({"grass": 0.6}, true), "few": mix.painted.plains.merged({"grass": 0.12}, true), "none": mix.painted.desert}
	var camera: Camera3D = autofree(Camera3D.new())
	add_child(camera)
	camera.fov = 100.0
	camera.make_current()
	var terrain := _strips([0, 1, 2], [0.5, 0.5, 0.5])
	var fields: Array[Array] = []
	for random_seed: int in [1, 1, 2]:
		var field := GrassField.new()
		add_child(field)
		field.quality = "high"
		field.begin(terrain, null, camera, random_seed, mix)
		var drawn: Array = []
		for strip in 3:
			# So near that the finest grid is there too.
			var middle := _look_down_on(camera, strip)
			field.snap()
			await wait_process_frames(4)
			var tufts: Array[Vector2] = []
			for tuft in field.drawn():
				if absf(tuft.x - camera.position.x) < 7.0 and absf(tuft.z - middle.z) < 7.0:
					tufts.append(Vector2(tuft.x, tuft.z))
			tufts.sort()
			drawn.append(tufts)
		fields.append(drawn)
		field.free()
	assert_eq(fields[0], fields[1], "the same seed gives the same field")
	assert_ne(fields[0], fields[2], "and another seed another")
	var many: Array[Vector2] = fields[0][0]
	var few: Array[Vector2] = fields[0][1]
	assert_gt(few.size(), 20)
	assert_gt(many.size(), 3 * few.size(), "with five times the value")
	assert_eq(fields[0][2], [], "no value, no grass")
	# How many others stand within 15 cm of one, against how many would if they stood evenly.
	for tufts: Array[Vector2] in [many, few]:
		var near := 0
		for i in range(0, tufts.size(), 5):
			for other in tufts:
				near += int(tufts[i].distance_squared_to(other) < 0.15 * 0.15)
		var beside := float(near) / ceili(tufts.size() / 5.0) - 1.0
		assert_gt(beside, 3.0 * tufts.size() / (14.0 * 14.0) * PI * 0.15 * 0.15, "in clumps")


func _sorted(tufts: PackedVector4Array) -> Array:
	var sorted := Array(tufts)
	sorted.sort()
	return sorted


func test_volumetric_fog_leaves_the_far_land_its_colours() -> void:
	var settings: Node = get_node("/root/GameSettings")
	settings.set_values({"volumetric_fog": "medium"})
	_open()
	var look: Environment = _walk.find_children("*", "WorldEnvironment", true, false)[0].environment
	assert_true(look.volumetric_fog_enabled, "the player's setting is on")
	# Beyond its length the fog gets no thicker: this is the most it hides.
	var hidden := 1.0 - exp(-look.volumetric_fog_density * look.volumetric_fog_length)
	assert_between(hidden, 0.02, 0.2, "a light haze")
	settings.reset()
	# The village keeps its own.
	var village: WorldEnvironment = autofree(load("res://scenes/env/world_environment.tscn").instantiate())
	assert_ne(village.environment, look)
	assert_almost_eq(village.environment.volumetric_fog_density, 0.008, 0.00001)


## The sea is drawn with our own shader (#287), at the level of the world, and gets what
## Terrain3D tells the shader of its ocean mesh.
func test_the_sea_has_its_own_look() -> void:
	_open()
	var sea: ShaderMaterial = _walk.terrain.ocean_material
	assert_true(_walk.terrain.ocean_enabled)
	assert_eq(sea.shader.resource_path, "res://scenes/world/sea.gdshader")
	assert_almost_eq(float(sea.get_shader_parameter("sea_level")), 0.0, 0.0001)
	var known := sea.shader.get_shader_uniform_list().map(func(uniform: Dictionary) -> String: return uniform.name)
	for set_by_terrain: String in ["_mesh_size", "_subdiv", "_vertex_spacing", "_target_pos"]:
		assert_has(known, set_by_terrain)


## The sea gets colder and less clear towards the north (#294), over kilometres, and the
## mouths of the rivers with it: both shaders use the numbers of sea_colour.gdshaderinc, which
## neither material replaces with its own.
func test_the_sea_is_colder_in_the_north() -> void:
	for path: String in [BuiltWater.SEA_MATERIAL, BuiltWater.MATERIAL]:
		var material: ShaderMaterial = load(path)
		assert_string_contains(material.shader.code, "#include \"res://scenes/world/sea_colour.gdshaderinc\"")
		assert_eq(RegEx.create_from_string("= sea_cold\\((at|world_place\\.xz)\\);").search_all(material.shader.code).size(), 1, "by the place in the world: " + path)
		var known := material.shader.get_shader_uniform_list().map(func(uniform: Dictionary) -> String: return uniform.name)
		assert_has(known, "sea_cold_from", path)
		for id: String in known:
			if id.begins_with("sea_") and id != "sea_level":
				assert_null(material.get_shader_parameter(id), "%s sets its own %s" % [path, id])
	var numbers := {}
	var code := FileAccess.get_file_as_string("res://scenes/world/sea_colour.gdshaderinc")
	for found in RegEx.create_from_string("(?m)^uniform \\w+ (\\w+).*= (?:vec3)?\\(?([-0-9., ]+)\\)?;").search_all(code):
		numbers[found.get_string(1)] = found.get_string(2).split_floats(",")
	assert_gt(numbers.sea_warm_until[0] - numbers.sea_cold_from[0], 5000.0, "nobody sees where it changes")
	assert_gt(numbers.sea_cold_murk[0], numbers.sea_warm_murk[0], "less clear")
	var warm: PackedFloat64Array = numbers.sea_warm_shallow
	var cold: PackedFloat64Array = numbers.sea_cold_shallow
	assert_lt(Color(cold[0], cold[1], cold[2]).get_luminance(), Color(warm[0], warm[1], warm[2]).get_luminance(), "darker shallows")


## While SDFGI is on, the water mirrors the sky and nothing else (#297): a reflection probe
## with only the sky in it, for the water alone, goes over what SDFGI puts there.
func test_the_water_has_the_sky_to_itself_under_sdfgi() -> void:
	var settings: Node = get_node("/root/GameSettings")
	settings.reset()
	_open()
	var sky: ReflectionProbe = _walk.terrain.get_node("SkyOnWater")
	assert_false(sky.visible, "without SDFGI the look is as it was")
	settings.set_value("gi", "sdfgi")
	assert_true(sky.visible)
	settings.set_value("gi", "off")
	assert_false(sky.visible)
	settings.set_value("gi", "sdfgi")
	_walk.free()
	_open()
	sky = _walk.terrain.get_node("SkyOnWater")
	assert_true(sky.visible, "a world opened later")
	settings.reset()
	assert_eq(sky.cull_mask, 0, "nothing else in it")
	assert_gt(sky.size.x, 30000.0, "over the whole sea: it has no edge")
	# All of the water, and only that, has the layer it is for.
	assert_eq(sky.reflection_mask, BuiltWater.LAYER)
	assert_eq(_walk.terrain.ocean_render_layers, BuiltWater.LAYER)
	assert_eq(_walk.water.get_child(0).layers, BuiltWater.LAYER)
	assert_eq(_walk.terrain.render_layers & BuiltWater.LAYER, 0)
	assert_eq(_walk.player.get_node(^"%Camera3D").cull_mask & BuiltWater.LAYER, BuiltWater.LAYER, "one sees it")
	# The lights that make up for SDFGI's darker shade leave it out: it has the sky's light.
	var fills := _walk.find_children("*", "DirectionalLight3D", true, false).filter(func(node: Node) -> bool: return node.is_in_group(GraphicsApplier.FILL_LIGHT_GROUP))
	assert_eq(fills.size(), 3)
	for fill: DirectionalLight3D in fills:
		assert_eq(fill.light_cull_mask, 0xFFFFFFFF & ~BuiltWater.LAYER)


## How that looks, rendered only with a display (xvfb-run, not --headless): the water of the
## sea and of the lake, from close by, has the same colours with SDFGI as without.
func test_sdfgi_does_not_change_the_colour_of_the_water() -> void:
	if DisplayServer.get_name() == "headless":
		pass_test("headless: the water is rendered only with a display")
		return
	var settings: Node = get_node("/root/GameSettings")
	settings.reset()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(480, 270)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child_autofree(viewport)
	_walk = SCENE.instantiate()
	_walk.read_arguments = false
	_walk.world = _scratch("world")
	_walk.layout = _scratch("layout.json")
	viewport.add_child(_walk)
	_walk.set_physics_process(false)
	_walk.player.set_physics_process(false)
	_walk.player.hide()
	_walk.get_node(^"Ui").hide()
	_walk.player.hud.hide()
	var camera := Camera3D.new()
	camera.far = 20000.0
	_walk.add_child(camera)
	camera.make_current()
	_walk.terrain.set_camera(camera)
	await wait_process_frames(30)
	# The waves stand still, so that two pictures can be compared.
	Engine.time_scale = 0.0
	# To the north-east, away from the glitter of the sun.
	for view: Array in [["sea", Vector3(440, 4, -200), Vector3(80, -8, -60)], ["lake", Vector3(LAKE.x, LAKE_LEVEL + 3, LAKE.y + 20), Vector3(0, -8, -60)]]:
		camera.look_at_from_position(view[1], view[1] + view[2])
		settings.set_value("gi", "off")
		var without := await _picture(viewport, view[0] + "_off")
		settings.set_value("gi", "sdfgi")
		var with := await _picture(viewport, view[0] + "_sdfgi")
		_walk.terrain.get_node("SkyOnWater").hide()
		var unhelped := await _picture(viewport, view[0] + "_sdfgi_alone")
		var change := _change(without, with)
		var alone := _change(without, unhelped)
		gut.p("%s: %s, and %s with SDFGI alone" % [view[0], change, alone])
		assert_lt(change[0], 0.04, "the %s looks the same" % view[0])
		assert_lt(change[1], 0.04, "everywhere: no edge in the %s" % view[0])
		assert_gt(alone[1], 0.07, "what SDFGI does to the %s shows here" % view[0])
	Engine.time_scale = 1.0
	settings.reset()


func _picture(viewport: SubViewport, file: String) -> Image:
	await wait_process_frames(60)
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	image.save_png("user://screenshots/water_%s.png" % file)
	return image


## How much patches of the water differ between two pictures: the most that one does, and
## how far apart the change of one patch is from that of another.
func _change(one: Image, other: Image) -> Array[float]:
	var least := Vector3.INF
	var most := -Vector3.INF
	for y in range(145, 245, 20):
		for x in range(20, 460, 20):
			var change := Vector3.ZERO
			for i in 400:
				var was := one.get_pixel(x + i % 20, y + i / 20)
				var now := other.get_pixel(x + i % 20, y + i / 20)
				change += Vector3(now.r - was.r, now.g - was.g, now.b - was.b) / 400.0
			least = least.min(change)
			most = most.max(change)
	var largest := most.abs().max(least.abs())
	var apart := most - least
	return [largest[largest.max_axis_index()], apart[apart.max_axis_index()]]


## The depth of the sea, and of a river's mouth, is that of the ground right below (#292):
## read from what the two shaders get, as ground_depth.gdshaderinc does.
func test_the_water_knows_how_deep_the_ground_is() -> void:
	_open()
	var terrain: Terrain3D = _walk.terrain
	for path: String in [BuiltWater.SEA_MATERIAL, BuiltWater.MATERIAL]:
		var material: ShaderMaterial = load(path)
		var known := material.shader.get_shader_uniform_list().map(func(uniform: Dictionary) -> String: return uniform.name)
		for uniform: String in ["ground_heights", "ground_regions", "ground_region_size", "ground_spacing"]:
			assert_has(known, uniform, path)
		assert_eq(material.get_shader_parameter("ground_heights"), terrain.data.get_height_maps_rid())
		var regions: PackedInt32Array = material.get_shader_parameter("ground_regions")
		assert_eq(regions.size(), 32 * 32)
		var size: int = material.get_shader_parameter("ground_region_size")
		var spacing: float = material.get_shader_parameter("ground_spacing")
		for place: Vector2 in [Vector2(440, 60), Vector2(-300, 470), Vector2(-430, -430), Vector2(100, -200)]:
			var vertex := Vector2i((place / spacing).floor())
			var region := Vector2i((Vector2(vertex) / size).floor())
			var layer := regions[(region.y + 16) * 32 + region.x + 16] - 1
			assert_between(layer, 0, 3, "the region at %s" % place)
			var inside := vertex - region * size
			assert_almost_eq(terrain.data.get_height_maps()[layer].get_pixelv(inside).r, _ground(place.x, place.y), 0.01)
		assert_eq(regions[0], 0, "no region far out: deep")
		assert_eq(Array(regions).count(0), 32 * 32 - 4)


## The waves reach no higher than build_water.py counts on: a river that ends lower than
## that ends in the sea.
func test_the_waves_are_as_high_as_the_rivers_count_on() -> void:
	_open()
	var counted := RegEx.create_from_string("(?m)^WAVES = ([0-9.]+)").search(FileAccess.get_file_as_string("res://tools/worldgen/build_water.py"))
	var code := FileAccess.get_file_as_string(SWELL)
	var waves := RegEx.create_from_string("(?s)WAVE\\[WAVES\\] = \\{(.*?)\\};").search(code).get_string(1)
	var highest := 0.0
	for wave in RegEx.create_from_string("vec4\\(([^)]*)\\)").search_all(waves):
		highest += wave.get_string(1).get_slice(",", 3).to_float()
	assert_gt(highest, 0.0)
	assert_between(highest * float(_walk.terrain.ocean_material.get_shader_parameter("swell")), 0.05, counted.get_string(1).to_float())


## The foam that the sea's shader puts where the water gets shallow, worked out from its
## settings. Just before the edge a line of foam covers nearly everything; with the specks
## of #278 there was none left there.
func test_the_sea_ends_in_a_line_of_foam() -> void:
	_open()
	var sea: ShaderMaterial = _walk.terrain.ocean_material
	var noise: NoiseTexture2D = sea.get_shader_parameter("foam_noise_texture")
	if noise.get_image() == null:
		await noise.changed
	var picture := noise.get_image()
	# Where the water is a third as deep as where the line begins.
	var shore_mask := 1.0 - smoothstep(0.0, 1.0, 1.0 / 3.0)
	var intensity: float = sea.get_shader_parameter("foam_shore_intensity")
	var foam_height: float = sea.get_shader_parameter("foam_height")
	var foamy := 0
	var looked := 0
	for y in range(0, picture.get_height(), 4):
		for x in range(0, picture.get_width(), 4):
			var foam: float = shore_mask * intensity * picture.get_pixel(x, y).r * 1.5 - foam_height
			foamy += int(foam > 0.25)
			looked += 1
	assert_gt(foamy / float(looked), 0.8, "the part of the sea's edge with foam on it")
	# And none far from the shore, where the mask is 0.
	assert_gt(foam_height, 0.0)


func test_a_place_is_picked_from_the_list() -> void:
	_open()
	await wait_process_frames(2)
	_press(KEY_P)
	var window: BvWindow = _walk.get_places_window()
	assert_true(window.is_open())
	assert_false(_walk.player.controls_enabled)
	var rows: Array[BvListRow] = _walk.get_places_list().get_rows()
	assert_eq(rows.slice(0, 12).map(func(row: BvListRow) -> String: return row.title),
			["Village", "Land", "Tops", "Wood", "Gap", "Mere", "Beck", "The Old Ring", "Greenford", "Wide", "Holm", "Rill Brook"])
	assert_eq([rows[0].meta, rows[2].meta, rows[7].meta], ["Town", "Mountains", "Grove"])
	var beach: BvListRow = rows[_walk.place_ids().find("ground_beach")]
	assert_eq([beach.title, beach.meta], ["Beach", "Ground"])
	assert_true(rows[0].row_selected, "where the player is")
	_walk.get_places_list().activated.emit(2)
	assert_false(window.is_open())
	assert_true(_walk.player.controls_enabled)
	var at: Vector3 = _walk.player.global_position
	assert_lt(Vector2(at.x, at.z).distance_to(PEAK), 12.0)
	await wait_process_frames(2)
	_press(KEY_P)
	assert_true(rows[2].row_selected, "where the player is now")
	await wait_process_frames(2)


## The titles in the list of places.
func _titles() -> Array:
	return _walk.get_places_list().get_rows().map(func(row: BvListRow) -> String: return row.title)


## Types [param text] on the keyboard, as [method _press] does.
func _type(text: String) -> void:
	for letter in text:
		var event := InputEventKey.new()
		event.keycode = OS.find_keycode_from_string(letter.to_upper()) if letter != " " else KEY_SPACE
		event.physical_keycode = event.keycode
		event.unicode = letter.unicode_at(0)
		event.pressed = true
		Input.parse_input_event(event)
		var release: InputEventKey = event.duplicate()
		release.pressed = false
		Input.parse_input_event(release)
	Input.flush_buffered_events()
	await wait_process_frames(1)  # A LineEdit tells it at the end of the frame.


func _tap(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
	Input.flush_buffered_events()


func test_the_search_bar_narrows_the_list() -> void:
	_open()
	await wait_process_frames(2)
	_tap(KEY_P)
	var window: BvWindow = _walk.get_places_window()
	var search: BvField = _walk.get_places_search()
	var list: BvList = _walk.get_places_list()
	var all := _titles()
	assert_eq(all.size(), _walk.place_ids().size())
	assert_true(search.control.has_focus())
	assert_eq(search.value, "", "the P that opened it is not in it")
	await _type("GROVE")
	assert_eq(search.value, "GROVE")
	assert_eq(_titles(), ["The Old Ring", "Holm", "Deer Path to the Old Grove"], "by kind and by name, whatever the case")
	assert_eq(list.selected, 0)
	_tap(KEY_DOWN)
	assert_eq(list.selected, 1)
	_tap(KEY_UP)
	_tap(KEY_UP)
	assert_eq(list.selected, 0, "no farther than the first")
	assert_true(search.control.has_focus(), "one can go on typing")
	_tap(KEY_ENTER)
	assert_false(window.is_open())
	assert_true(_walk.player.controls_enabled)
	var at: Vector3 = _walk.player.global_position
	assert_almost_eq(Vector2(at.x, at.z), Vector2(60, 100), Vector2.ONE * 0.1, "at the southern edge of the ring")
	await wait_process_frames(2)

	_tap(KEY_P)
	assert_eq(search.value, "")
	assert_eq(_titles(), all, "all again")
	assert_eq(_walk.place_ids()[list.selected], "old_ring", "where the player is now")
	await _type("old_r")
	assert_eq(_titles(), ["The Old Ring"], "by id")
	await _type("xyz")
	assert_eq(_titles(), [])
	var nothing: Label = window.find_child("Nothing", true, false)
	assert_true(nothing.is_visible_in_tree())
	assert_string_contains(nothing.text, "old_rxyz")
	_tap(KEY_ENTER)
	_tap(KEY_DOWN)
	assert_true(window.is_open(), "there is nowhere to go")
	for i in 8:
		_tap(KEY_BACKSPACE)
	await wait_process_frames(1)
	assert_eq(_titles(), all)
	assert_false(nothing.visible)
	_tap(KEY_ESCAPE)
	assert_false(window.is_open())
	assert_true(_walk.player.controls_enabled)
	assert_eq(_walk.player.global_position, at, "Escape goes nowhere")
	await wait_process_frames(2)


func test_who_types_in_the_search_bar_stays_where_they_are() -> void:
	_open("", "world", true)
	await wait_physics_frames(10)
	_tap(KEY_P)
	var at: Vector3 = _walk.player.global_position
	await _type("wasd pfgv")
	# And one that is held down.
	var held := InputEventKey.new()
	held.keycode = KEY_W
	held.physical_keycode = KEY_W
	held.unicode = "w".unicode_at(0)
	held.pressed = true
	Input.parse_input_event(held)
	Input.flush_buffered_events()
	await wait_physics_frames(20)
	var release: InputEventKey = held.duplicate()
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()
	assert_eq(_walk.get_places_search().value, "wasd pfgvw")
	assert_true(_walk.get_places_window().is_open())
	assert_almost_eq(_walk.player.global_position, at, Vector3.ONE * 0.01)
	assert_false(_walk.flying)
	assert_true(_walk.grass.visible)
	assert_true(is_nan(_walk.wind.fixed))


func test_one_arrives_at_the_edge_of_a_settlement() -> void:
	_open("old_ring")
	var player: Player = _walk.player
	assert_eq(_walk.problem, "")
	assert_almost_eq(Vector2(player.global_position.x, player.global_position.z), Vector2(60, 100), Vector2.ONE * 0.1)
	assert_almost_eq(player.get_facing(), Vector3.FORWARD, Vector3.ONE * 0.01, "looking at its middle")
	_walk.go_to("wide")
	assert_almost_eq(Vector2(player.global_position.x, player.global_position.z), Vector2(100, 180), Vector2.ONE * 0.1, "on its outline")
	_walk.go_to("ford")
	var at := Vector2(player.global_position.x, player.global_position.z)
	assert_null(player.water.at(player.global_position), "not in the river, which is in the south")
	assert_almost_eq(at.distance_to(Vector2(0, RIVER_Z - 50)), 50.0, 0.1)
	_walk.go_to("holm")
	assert_true(player.global_position.is_finite(), "all of it is under water")
	_walk.go_to("village")
	assert_almost_eq(Vector2(player.global_position.x, player.global_position.z), Vector2(-60, 40), Vector2.ONE * 0.1, "a fixed point stays what it is")


## The layout of the game, on the small world.
func test_every_settlement_of_the_layout_is_a_place() -> void:
	_open()
	_walk.layout = "res://data/world/layout.json"
	_walk._read_places()
	for place: Dictionary in _walk.BuiltRegions.read_json(_walk.layout).settlements:
		assert_true(_walk.go_to(place.id), place.id)
		assert_eq(_walk._kind_of(place.id), place.kind.capitalize(), place.id)
		assert_has(_walk.find_places(place.name), place.id)
		assert_has(_walk.find_places(place.kind), place.id)
	_walk.go_to("village")


func test_without_a_world_it_says_how_to_build_one() -> void:
	_open("", "no_world")
	assert_null(_walk.player)
	assert_null(_walk.terrain)
	for tool: String in ["build_ground.py", "build_regions.py", "build_water.py"]:
		assert_string_contains(_walk.problem, "tools/worldgen/" + tool)
		assert_true(FileAccess.file_exists("res://tools/worldgen/" + tool))
	var window: BvWindow = _walk.get_node(^"Ui/Root/Problem")
	assert_true(window.is_open())
	assert_eq(window.body.get_node(^"Text").text, _walk.problem)
	await wait_physics_frames(2)

	_open("atlantis")
	assert_string_contains(_walk.problem, "\"atlantis\"")
	assert_string_contains(_walk.problem, "village, land, tops")


## The water of the brooks (#291) and the stones in them (#367) are only read where the camera is near, but one can ask for the
## water anywhere.
func test_brooks_and_their_stones_are_there_when_one_comes_near() -> void:
	_open("0,0")
	var brooks: BrookWater = _walk.water.get_node("Brooks")
	await wait_process_frames(3)
	assert_eq(brooks.get_child_count(), 3, "the brook, and the steep part of a river and rapids, which one sees from much farther (#370, #374)")
	var brook: MeshInstance3D = brooks.get_child(0)
	var steep: MeshInstance3D = brooks.get_child(1)
	assert_eq([steep.position, steep.visibility_range_end], [Vector3(LAKE.x + STEEP_AT, 0, LAKE.y), BrookWater.END_OF_RIVER])
	assert_lt(steep.sorting_offset, brook.sorting_offset, "a brook that ends in it is drawn over it")
	assert_eq([brook.mesh.surface_get_material(0).resource_path, brook.visibility_range_end, brook.layers], [BuiltWater.BROOK_MATERIAL, BrookWater.END, BuiltWater.LAYER])
	assert_eq(brook.position, Vector3(LAKE.x - 1, 0, LAKE.y - 1))
	brooks.show_near(Vector3(LAKE.x + BrookWater.END + 150, 0, LAKE.y))
	assert_false(brook.is_queued_for_deletion(), "it stays a bit longer than it is drawn")
	brooks.show_near(Vector3(LAKE.x + BrookWater.END + 250, 0, LAKE.y))
	assert_true(brook.is_queued_for_deletion())
	assert_false(steep.is_queued_for_deletion())
	var alone := WaterLevel.new()
	autofree(alone)
	autofree(BuiltWater.open(_scratch("world"), alone))
	assert_almost_eq(alone.at(Vector3(LAKE.x, 0, LAKE.y)).surface, LAKE_LEVEL, 0.001)

	var stones: BrookStones = _walk.water.get_node("Stones")
	assert_eq(stones.count(), 2, "those near the player")
	var there: MultiMesh = stones.find_children("*", "MultiMeshInstance3D", true, false)[0].multimesh
	assert_eq(there.instance_count, 2)
	# Without a display a MultiMesh keeps no places, so they are those that it gets.
	var numbers := stones.numbers_of(Vector2i.ZERO)
	assert_eq(numbers.map(func(of_shape: PackedFloat32Array) -> int: return of_shape.size()), [2 * BrookStones.NUMBERS, 0])
	var second := numbers[0].slice(BrookStones.NUMBERS)
	assert_almost_eq(Vector3(second[3], second[7], second[11]), STONES[1], Vector3.ONE * 0.001)
	assert_almost_eq(second[12], 15.0, 0.001, "the level of the water beside it")
	stones.show_near(Vector3(14.5 * 32, 0, 0))
	assert_eq(stones.count(), 1, "and the other one there")
	stones.show_near(Vector3(3000, 0, 0))
	assert_eq(stones.count(), 0)


## The rapids of a wide river (#374) are a piece of it: they have its material, and are drawn over it. Their boulders are there from
## much farther than the stones of a brook, and as solid as those.
func test_rapids_look_like_their_river_and_have_solid_boulders() -> void:
	_open("%f,%f" % [BOULDER.x, BOULDER.y + 300.0])
	await wait_process_frames(4)
	# The nearest comes first, whichever that is.
	var there: Array = _walk.water.get_node("Brooks").get_children().filter(func(part: MeshInstance3D) -> bool: return part.position.is_equal_approx(Vector3(LAKE.x + STEEP_AT, 0, LAKE.y + 10)))
	assert_eq(there.size(), 1)
	var rapids: MeshInstance3D = there[0]
	assert_eq([rapids.mesh.surface_get_material(0).resource_path, rapids.visibility_range_end], [BuiltWater.MATERIAL, BrookWater.END_OF_RIVER])
	assert_gt(rapids.sorting_offset, 0.0)
	var boulders: BrookStones = _walk.boulders
	assert_eq(boulders.count(), 1, "one sees it from 300 m")
	assert_eq(_walk.stones.count(), 0, "but not the stones of a brook")
	assert_eq(boulders.find_children("*", "MultiMeshInstance3D", true, false).map(func(part: MultiMeshInstance3D) -> float: return part.visibility_range_end).max(),
			BrookStones.END_OF_BOULDERS)
	_walk.go_to("%f,%f" % [BOULDER.x, BOULDER.y])
	await wait_physics_frames(30)
	var player: Player = _walk.player
	assert_true(player.is_on_floor())
	assert_between(player.global_position.y - _ground(BOULDER.x, BOULDER.y), 0.9, 1.8, "one stands on it")


## Puts the player [param from] metres south of a place among the large stones, and lets them run north so many [param ticks].
## Returns how far north of that place they come, and the highest they get above the ground on the way.
func _run_north_to(place: Vector2, from: float, ticks: int) -> Vector2:
	var at := LARGE_AT + place
	_walk.go_to("%f,%f" % [at.x, at.y + from], 0.0)
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	var highest := 0.0
	for tick in ticks:
		await get_tree().physics_frame
		var here: Vector3 = _walk.player.global_position
		highest = maxf(highest, here.y - GroundHeight.at(_walk.terrain, here))
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	return Vector2(at.y - _walk.player.global_position.z, highest)


## #371.
func test_one_walks_into_a_large_stone_and_over_a_small_one() -> void:
	_open()
	# From where none of it is solid yet, and faster than the player is.
	_walk.player.sprint_speed = 20.0
	var came := await _run_north_to(LARGE[0][0], 20.0, 120)
	assert_between(came.x, -1.2, -0.7, "up to the stone, and not into it")
	assert_lt(came.y, 0.25, "nor onto it")
	came = await _run_north_to(LARGE[1][0], 4.0, 60)
	assert_gt(came.x, 3.0, "over the small one")
	assert_lt(came.y, 0.25, "as if it were not there")
	var middle: Vector2 = (LARGE[2][0] + LARGE[3][0]) / 2
	came = await _run_north_to(middle, 4.0, 60)
	assert_between(came.x, -1.0, 0.0, "not through the narrow gap between two")
	_walk.player.camera_yaw = PI
	Input.action_press(&"move_forward")
	await wait_physics_frames(60)
	assert_lt(LARGE_AT.y + middle.y - _walk.player.global_position.z, came.x - 1.0, "and back out of it")


func test_who_is_put_down_on_a_large_stone_stands_on_it() -> void:
	_open()
	var at: Vector2 = LARGE_AT + LARGE[0][0]
	_walk.go_to("%f,%f" % [at.x, at.y])
	await wait_physics_frames(30)
	var player: Player = _walk.player
	assert_true(player.is_on_floor())
	assert_almost_eq(Vector2(player.global_position.x, player.global_position.z), at, Vector2.ONE * 0.2)
	assert_between(player.global_position.y - _ground(at.x, at.y), 0.45, 0.9, "on top of it")
	player._jump_requested = true
	await wait_physics_frames(10)
	assert_false(player.is_on_floor(), "and gets off")


func test_the_stones_are_solid_only_round_the_player() -> void:
	_open()
	var stones: BrookStones = _walk.stones
	_walk.player.set_physics_process(false)
	_walk.set_physics_process(false)
	var solid := func() -> int: return stones.find_children("*", "StaticBody3D", true, false).filter(func(body: Node) -> bool: return not body.is_queued_for_deletion()).size()
	await wait_physics_frames(3)
	assert_eq(solid.call(), 0, "none near the village")
	var at: Vector2 = LARGE_AT + LARGE[0][0]
	# A bit farther off than what has to be there at once: a block of 8 m in each step.
	_walk.player.global_position = Vector3(at.x + 0.1, 20, at.y - 12)
	await wait_physics_frames(1)
	var first: int = solid.call()
	await wait_physics_frames(20)
	assert_lt(first, solid.call(), "one after the other")
	assert_eq(solid.call(), 2, "the blocks with a large stone")
	_walk.player.global_position = Vector3(LAKE.x, 20, LAKE.y)
	await wait_physics_frames(2)
	assert_eq(solid.call(), 0, "gone again")
	stones.solidify_near(Vector3(at.x, 0, at.y), 0)
	assert_eq(solid.call(), 1, "the one that one stands in is there at once")


func test_the_stones_are_round_about_and_closed() -> void:
	for shape in 3:
		for times: int in BrookStones.DIVIDED:
			var arrays := BrookStones.rock(shape, times).surface_get_arrays(0)
			var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var triangles: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			assert_eq(triangles.size(), 60 * int(pow(4, times)))
			assert_eq(places.size(), 10 * int(pow(4, times)) + 2, "each corner once, so there is no crack")
			var inward := 0
			for i in places.size():
				inward += int(normals[i].dot(places[i]) <= 0.0 or places[i].length() < 0.4 or places[i].length() > 1.2)
			assert_eq(inward, 0)
			# Clockwise from outside, or one would look into it.
			var a := places[triangles[0]]
			assert_lt((places[triangles[1]] - a).cross(places[triangles[2]] - a).dot(a), 0.0)


func test_without_built_water_it_says_so_and_goes_on() -> void:
	_open("mere", "dry")
	assert_eq(_walk.problem, "")
	assert_eq(_walk.water.get_child_count(), 0)
	await wait_physics_frames(3)
	assert_eq(_walk.player.hud.toasts.get_child_count(), 1, "a message about the water")


## Water from before #288 does not say how far it is from the sea, and that from before #362 not how far a brook has
## gone over into other water, nor that from before #367 which stones lie in it, and that from before #370 has the steep
## rivers as one sheet, so it cannot be read.
func test_water_of_before_the_mouths_has_to_be_built_again() -> void:
	DirAccess.make_dir_recursive_absolute(_scratch("old/water"))
	_write("old/water/water.json", {"ground": "small", "meshes": [{"at": [0, 0], "vertices": 4, "triangles": 2}]})
	assert_eq(BuiltWater.facts(_scratch("old")), {})
	_write("old/water/water.json", {"ground": "small", "meshes": [], "brooks": [{"at": [0, 0], "vertices": 4, "triangles": 2}], "of_brooks": ["gone", "river"]})
	assert_eq(BuiltWater.facts(_scratch("old")), {})
	_write("old/water/water.json", {"ground": "small", "vertex": ["place", "normal", "flow", "to_sea", "width", "depth"], "meshes": [], "brooks": [], "stones": {"squares": 0}})
	assert_eq(BuiltWater.facts(_scratch("old")), {})
	var water: Node3D = autofree(BuiltWater.open(_scratch("old")))
	assert_eq(water.get_child_count(), 0)


func test_the_wind_is_one_and_can_be_set() -> void:
	_open("-60,40", "world", true)
	assert_eq([_walk.grass.wind, _walk.loose.wind, get_tree().get_first_node_in_group(Wind.GROUP)], [_walk.wind, _walk.wind, _walk.wind])
	assert_true(is_nan(_walk.wind.fixed), "by the clock")
	for level: String in Wind.LEVELS:
		_press(KEY_V)
		assert_eq(_walk.wind.fixed, Wind.LEVELS[level], level)
	_press(KEY_V)
	assert_true(is_nan(_walk.wind.fixed), "by the clock again")
	_walk.wind.set_process(false)
	_walk.wind.blown = 50.0
	_walk.wind.strength = 0.0
	await wait_process_frames(2)
	assert_almost_eq(_walk.grass._bends, 0.06, 0.001, "in a calm the grass hardly moves")
	assert_eq([_walk.grass._blown, _walk.loose.wind_time], [50.0, 50.0], "the gusts of the one are those of the other")
	_walk.wind.strength = 1.0
	await wait_process_frames(2)
	assert_gt(_walk.grass._bends, 1.5, "and in a storm it bends far")
	_walk._read_arguments(PackedStringArray(["--wind", "storm"]))
	assert_eq([_walk.wind_strength, _walk.problem], [Wind.LEVELS.storm, ""])
	_walk._read_arguments(PackedStringArray(["--wind", "0.3"]))
	assert_eq([_walk.wind_strength, _walk.problem], [0.3, ""])
	_walk.free()

	_walk = SCENE.instantiate()
	_walk.read_arguments = false
	_walk.world = _scratch("world")
	_walk.layout = _scratch("layout.json")
	_walk.with_grass = false
	_walk.wind_strength = 0.3
	add_child_autofree(_walk)
	assert_eq(_walk.wind.strength, 0.3, "from the start")


## What glows shines at night (WonderField, #419), and in the walk it is day, or the hour that one asks for.
func test_it_is_day_or_the_hour_that_one_asks_for() -> void:
	_open()
	assert_eq(SunCycle.shown_twilight, 1.0)
	assert_null(_walk.get_node_or_null(^"SunCycle"), "the light of the day, without a clock")
	_walk.free()
	assert_eq(SunCycle.shown_twilight, 0.0)
	var clock := get_node(^"/root/GameClock")
	var was := [clock.hour, clock.paused]
	_walk = SCENE.instantiate()
	_walk.read_arguments = false
	_walk.world = _scratch("world")
	_walk.layout = _scratch("layout.json")
	_walk.with_grass = false
	_walk.with_trees = false
	_walk.with_rocks = false
	_walk.with_wonders = false
	_walk.with_meadows = false
	_walk._read_arguments(PackedStringArray(["--hour", "0.5", "--world", _walk.world, "--no-grass", "--no-trees", "--no-rocks", "--no-wonders"]))
	add_child_autofree(_walk)
	await wait_process_frames(2)
	assert_eq(_walk.problem, "")
	assert_eq(clock.hour, 0.5)
	assert_lt(SunCycle.shown_twilight, 0.1, "the middle of the night")
	_walk.free()
	clock.hour = was[0]
	clock.paused = was[1]


## #534: exactly there, in the air too, and with the same look.
func test_a_note_leads_back_to_where_it_was_written() -> void:
	_open("-120,60")
	var player: Player = _walk.player
	player.rotate_camera(Vector2(-200, 60))
	player.zoom(-1.5)
	for flies: bool in [false, true]:
		if flies:
			_walk.fly()
			player.global_position.y += 25.0
		await wait_physics_frames(20)
		var at := player.global_position
		var view := [player.camera_yaw, player.camera_pitch, player.get_zoom()]
		var words: Array[String] = _walk.note_command()
		var again: Node3D = SCENE.instantiate()
		again.read_arguments = false
		again.layout = _scratch("layout.json")
		again._read_arguments(PackedStringArray(words))
		assert_eq(again.problem, "")
		assert_eq(again.world, _scratch("world"))
		assert_false(again.with_grass)
		_walk.free()
		_walk = again
		add_child_autofree(_walk)
		player = _walk.player
		await wait_physics_frames(20)
		assert_eq(_walk.flying, flies)
		assert_almost_eq(player.global_position, at, Vector3.ONE * 0.03)
		assert_almost_eq(player.camera_yaw, view[0], 0.002)
		assert_almost_eq(player.camera_pitch, view[1], 0.002)
		assert_almost_eq(player.get_zoom(), view[2], 0.01)


func test_a_note_knows_what_is_near() -> void:
	_open("-120,60")
	var facts: Dictionary = _walk.note_facts()
	assert_eq(facts.near.size(), 3)
	assert_lte(facts.near[0].metres, facts.near[1].metres)
	assert_eq(facts.goes, "On foot")
	assert_true(_walk.note_is_ground(_walk.player.global_position + Vector3.DOWN))
	assert_false(_walk.note_is_ground(_walk.player.global_position + Vector3.UP))


func test_the_command_line() -> void:
	var walk: Node3D = autofree(SCENE.instantiate())
	walk._read_arguments(PackedStringArray(["--at", "-900,-300", "--look", "-45", "--world", "/somewhere"]))
	assert_eq([walk.start, walk.look, walk.world, walk.problem], ["-900,-300", -45.0, "/somewhere", ""])
	for wrong: Array in [["--at"], ["--look", "north"], ["mirrormere"], ["--trial", "light"], ["--wind", "gale"], ["--wind", "1.5"], ["--hour", "25"], ["--pitch", "low"], ["--body", "troll"], ["--body", "elf,9"]]:
		walk.problem = ""
		walk._read_arguments(PackedStringArray(wrong))
		assert_string_contains(walk.problem, "--at PLACE|X,Z", str(wrong))
