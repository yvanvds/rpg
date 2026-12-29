extends GutTest
## The mushrooms, the crystals and the ice in the game (WonderField, #419; docs/design/world-building.md, "Mushrooms, crystals and ice"): one walks through a small mushroom and not
## through a large one, no grass hides them, what glows lights the ground round it at night and never more of them than the graphics settings allow, and the crystals in a cave
## stand on its floor. Which are drawn is worked out on the GPU: that test needs a display (xvfb-run, and not --headless).

const PLAYER := preload("res://scenes/player/player.tscn")
const CaveOnHill := preload("res://tests/test_cave_shape.gd")
const WORLD := "user://test_wonder_field"
const TROOP := Vector3(0, 0, -8)
const GIANT := Vector3(30, 0, -8)
const RING := Vector3(200, 0, 0)
const THREADS := Vector3(-30, 0, -8)
const CACTUS := Vector3(-45, 0, -8)
const BED := Vector3(60, 0, -8)
const FIG := Vector3(75, 0, -8)

var _field: WonderField
var _player: Player


static func _at(place: Vector3, size := 1.0) -> Transform3D:
	return Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), place)


func before_all() -> void:
	SmallRocks.write(WORLD, {
		"redcap_a": [_at(TROOP, 1.2)],
		"giant_russet": [_at(GIANT)],
		# Many that glow, 9 m from each other; and two that are so near that they share a light.
		"glowcap_a": range(12).map(func(i: int) -> Transform3D: return _at(RING + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 12.0) * 18.0)),
		"ember_c": [_at(Vector3(-200, 0, 0)), _at(Vector3(-202, 0, 0))],
		"sunthread_a": [_at(THREADS)],
		"column_c": [_at(CACTUS)],
		"garden_greens": [_at(BED)],
		"garden_fig": [_at(FIG)],
	}, "small", [{"id": "court", "name": "The Court", "kind": "giant_russet", "at": [GIANT.x, GIANT.z], "from": [30, 20], "look": 0.0}], "wonders")


func before_each() -> void:
	get_node(^"/root/GameSettings").reset()
	SunCycle.shown_twilight = 0.0
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	body.add_child(shape)
	add_child_autofree(body)
	_player = PLAYER.instantiate()
	_player.capture_mouse = false
	add_child_autofree(_player)
	_field = WonderField.open(WORLD)
	add_child_autofree(_field)
	_field.begin_for(_player.get_node(^"%Camera3D"), null, _player)


func after_each() -> void:
	SunCycle.shown_twilight = 0.0
	for action: StringName in [&"move_forward", &"sprint"]:
		Input.action_release(action)
	get_node(^"/root/GameSettings").reset()


func _run_north(from: Vector3, ticks: int) -> Vector3:
	_player.global_position = from
	_player.velocity = Vector3.ZERO
	_player.camera_yaw = 0.0
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await wait_physics_frames(ticks)
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	return _player.global_position


## How many lights shine with the player at [param place], once they have been looked for.
func _lit_at(place: Vector3) -> int:
	_player.set_physics_process(false)
	_player.global_position = place
	await wait_seconds(WonderField.LOOKS_ANEW + 2.0 * WonderField.LIT_CHANGES + 0.15)
	return _field.lit()


func test_there_are_none_where_none_are_built() -> void:
	assert_null(WonderField.open("user://test_wonder_field_none"))
	assert_eq(WonderField.trees_of("user://test_wonder_field_none"), "")
	assert_eq(_field.count(), 20)
	assert_eq(_field.landmarks[0].name, "The Court")
	assert_true(_field.is_in_group(RockField.GROUP), "the graphics settings reach them")


func test_one_walks_through_a_small_mushroom_and_not_through_a_large_one() -> void:
	var came := await _run_north(TROOP + Vector3(0, 0.1, 4), 90)
	assert_lt(came.z, TROOP.z - 1.5, "through a troop")
	came = await _run_north(GIANT + Vector3(0, 0.1, 5), 90)
	assert_gt(came.z, GIANT.z, "not through the stem of a giant: %s" % came)


func test_one_walks_through_a_desert_flower_and_not_through_a_cactus() -> void:
	var came := await _run_north(THREADS + Vector3(0, 0.1, 4), 90)
	assert_lt(came.z, THREADS.z - 1.5, "through a tuft")
	came = await _run_north(CACTUS + Vector3(0, 0.1, 5), 90)
	assert_gt(came.z, CACTUS.z, "not through a cactus: %s" % came)


func test_a_cactus_is_seen_from_farther_than_a_stone_of_its_size() -> void:
	var kind := Array(_field._kinds).find("column_c")
	assert_almost_eq(_field._gone(kind), WonderField.SEEN_FARTHER.column * RockField.ROCK_GONE * _field._reaches[kind], 0.5)


func test_no_grass_hides_them() -> void:
	var round_it := func(place: Vector3) -> int: return _field.lying_in(Rect2(place.x - 1.0, place.z - 1.0, 2.0, 2.0)).size()
	assert_eq(round_it.call(TROOP), 1)
	assert_eq(round_it.call(GIANT), 1)
	assert_eq(round_it.call(Vector3(100, 0, 100)), 0)


func test_people_walk_round_a_bed_and_not_round_a_tree() -> void:
	var trodden := func(place: Vector3) -> Array[PackedVector2Array]: return _field.trodden_in(Rect2(place.x - 1.0, place.z - 1.0, 2.0, 2.0))
	var round_bed: Array[PackedVector2Array] = trodden.call(BED)
	assert_eq(round_bed.size(), 1)
	var bed: AABB = _field._boxes[_field._kinds.find("garden_greens")]
	assert_almost_eq(round_bed[0][2].x, bed.size.z / 2.0 + WonderField.TRODDEN, 0.01)
	assert_eq(trodden.call(FIG).size(), 0, "grass grows below a fig")
	assert_eq(trodden.call(GIANT).size(), 0)


func test_what_glows_lights_the_ground_at_night_a_few_at_a_time() -> void:
	assert_eq(await _lit_at(GIANT), 0, "a mushroom that does not glow")
	assert_eq(await _lit_at(Vector3(-201, 0, 6)), 1, "two crystals near each other share one")
	for quality: String in WonderField.LIGHTS:
		_field.quality = quality
		assert_lte(await _lit_at(RING), WonderField.LIGHTS[quality], quality)
	assert_gt(_field.lit(), 2)
	SunCycle.shown_twilight = 1.0
	assert_eq(await _lit_at(RING), 0, "none by day")


func test_a_light_goes_out_before_it_shines_somewhere_else() -> void:
	await _lit_at(RING)
	var light := _field._lights[0]
	var was := light.position
	var bright := light.light_energy
	assert_gt(bright, 0.0)
	_player.global_position = Vector3(-201, 0, 6)
	var jumped := 0.0
	var until := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < until:
		var before := light.light_energy if light.visible else 0.0
		await get_tree().process_frame
		if light.position != was:
			jumped = maxf(jumped, before)
			was = light.position
	assert_lt(light.position.x, 0.0, "it went to the crystals")
	assert_lt(jumped, 0.1 * bright, "it is dark when it moves")


func test_all_of_a_ring_are_there_on_any_setting() -> void:
	for quality: String in TreeField.QUALITY:
		_field.quality = quality
		assert_eq(_field._share(0), 1.0)


func test_crystals_grow_on_the_floor_of_a_cave() -> void:
	var data := CaveOnHill.data()
	data.lamps = []
	data["crystals"] = [[24, 9, "ember_a", 1.2, 40]]
	var shape := CaveShape.new(data)
	shape.look_at_ground(CaveOnHill.height_at)
	shape.build()
	assert_eq(shape.problem, "")
	var cave := Cave.new(shape, data)
	add_child_autofree(cave)
	var crystal: Node3D = cave.get_node(^"Crystal")
	assert_almost_eq(crystal.position.y, shape.section_at(9, -24).floor, 0.001)
	assert_eq(crystal.find_children("*", "OmniLight3D", true, false).size(), 1, "and lights the room")
	assert_eq(crystal.find_children("*", "CollisionShape3D", true, false).size(), 1, "and is solid")


func test_the_crystals_of_each_cave_are_in_it() -> void:
	for data in Caves.read():
		var shape := CaveShape.new(data)
		for at: Array in data.get("crystals", []):
			assert_true(ResourceLoader.exists(WonderField.WONDERS % at[2]), at[2])
			var here := shape.section_at(at[1], -at[0])
			assert_lt(here.beyond(), 0.0, "%s has a floor at %s" % [data.id, at])


## Worked out on the GPU, so only with a display.
func test_what_glows_is_seen_from_farther_away() -> void:
	if RenderingServer.get_rendering_device() == null:
		pass_test("headless: they are listed only with a display")
		return
	var camera := Camera3D.new()
	camera.fov = 8.0
	camera.far = 5000.0
	add_child_autofree(camera)
	_field.set_camera(camera)
	var seen := func(place: Vector3, away: float) -> int:
		camera.look_at_from_position(place + Vector3(0, 2, away), place)
		await wait_process_frames(4)
		var drawn := _field.drawn()
		return drawn[0] + drawn[1] + drawn[2]
	assert_eq(await seen.call(TROOP, 25.0), 1)
	assert_eq(await seen.call(TROOP, 90.0), 0, "a small one is gone")
	assert_gt(await seen.call(RING, 90.0), 0, "but not when it glows")
