extends GutTest
## The resting places in the game (#465; docs/design/trees-and-foliage.md, "The resting places"), with the real player: they step into a bed bush, which closes round them and lets them go on every side, within a
## second and with the camera free; a weathervane thistle closes and rings before the first drops of the real weather; and each bed and gourd is found by its id.

const PLAYER := preload("res://scenes/player/player.tscn")
const WORLD := "user://test_resting_places"
const TURNED := 0.7
const BEDS := {"bed_bush_a": Vector3(0, 0, 0), "bed_bush_b": Vector3(20, 0, 0), "bed_bush_c": Vector3(40, 0, 0)}
const GOURDS := {"kettle_gourd_a": Vector3(0, 0, 20), "kettle_gourd_b": Vector3(20, 0, 20), "kettle_gourd_c": Vector3(40, 0, 20)}
const THISTLES := {"wind_thistle_a": Vector3(0, 0, 40), "wind_thistle_b": Vector3(20, 0, 40), "wind_thistle_c": Vector3(40, 0, 40)}
const LEFT_THERE := {"rest_log": Vector3(0, 0, 60), "rest_stumps": Vector3(20, 0, 60), "rest_stone": Vector3(40, 0, 60), "old_fire_a": Vector3(0, 0, 80), "old_fire_b": Vector3(20, 0, 80)}
const FASTER := 8
const RING := 4.0

var _ticks := Engine.physics_ticks_per_second
var _field: WonderField
var _player: Player
var _weather: Weather


func before_all() -> void:
	Engine.physics_ticks_per_second = _ticks * FASTER
	Engine.time_scale = FASTER
	var wonders := {}
	for some: Dictionary in [BEDS, GOURDS, THISTLES, LEFT_THERE]:
		for kind: String in some:
			wonders[kind] = [Transform3D(Basis(Vector3.UP, TURNED), some[kind])]
	SmallRocks.write(WORLD, wonders, "small", [], "wonders")
	var path := WORLD.path_join("wonders/wonders.json")
	var facts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var piece := func(kind: String, at: Vector3) -> Dictionary: return {"kind": kind, "at": [at.x, at.z]}
	facts["rests"] = [
		{"id": "naps", "at": [BEDS.bed_bush_a.x, BEDS.bed_bush_a.z], "ring": RING, "pieces": BEDS.keys().map(func(kind: String) -> Dictionary: return piece.call(kind, BEDS[kind]))},
		{"id": "tea", "at": [GOURDS.kettle_gourd_a.x, GOURDS.kettle_gourd_a.z], "ring": 0.0, "pieces": [piece.call("kettle_gourd_a", GOURDS.kettle_gourd_a)]},
		{"id": "failed", "at": [GOURDS.kettle_gourd_c.x, GOURDS.kettle_gourd_c.z], "ring": 0.0, "pieces": [{"kind": "kettle_gourd_c", "at": [GOURDS.kettle_gourd_c.x, GOURDS.kettle_gourd_c.z], "boils": "over"}]},
	]
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(facts))


func after_all() -> void:
	Engine.physics_ticks_per_second = _ticks
	Engine.time_scale = 1.0


func before_each() -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	body.add_child(shape)
	add_child_autofree(body)
	_player = PLAYER.instantiate()
	_player.capture_mouse = false
	add_child_autofree(_player)
	_weather = Weather.new()
	_weather.who = _player
	_weather.fixed = "clear"
	add_child_autofree(_weather)
	_field = WonderField.open(WORLD)
	add_child_autofree(_field)
	_field.begin_for(_player.get_node(^"%Camera3D"), null, _player)


func after_each() -> void:
	Input.action_release(&"move_forward")


func _set_down(at: Vector3, yaw := 0.0) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player.camera_yaw = yaw


func _at(place: Vector3) -> RestPlant:
	return _field.rest_plants.filter(func(plant: RestPlant) -> bool: return plant.global_position.distance_to(place) < 0.1)[0]


func _until(done: Callable, most: float) -> float:
	var waited := 0.0
	while not done.call() and waited < most:
		await get_tree().process_frame
		waited += get_process_delta_time()
	return waited if done.call() else INF


func test_each_bed_and_gourd_has_an_id() -> void:
	assert_eq(_field.rest_plants.size(), 9)
	assert_eq(_field.rest_plant(BedBush.BEGINS, "naps"), _at(BEDS.bed_bush_a))
	assert_eq(_field.rest_plant(BedBush.BEGINS, "naps_2"), _at(BEDS.bed_bush_b))
	assert_eq(_field.rest_plant(BedBush.BEGINS, "naps_3"), _at(BEDS.bed_bush_c))
	assert_null(_field.rest_plant(KettleGourd.BEGINS, "naps"))
	assert_eq(_field.rest_plants_near(KettleGourd.BEGINS, Vector3(17, 0, 20), 25.0).map(func(plant: RestPlant) -> String: return plant.kind), ["kettle_gourd_b", "kettle_gourd_a", "kettle_gourd_c"])
	var tea := _field.rest_plant(KettleGourd.BEGINS, "tea") as KettleGourd
	assert_eq(tea.boils, KettleGourd.GENTLY)
	assert_false(tea._part("Froth").visible)
	assert_between(tea.tap().y, 0.5, 1.1, "a cup goes under its tap")
	var failed := _field.rest_plant(KettleGourd.BEGINS, "failed") as KettleGourd
	assert_eq(failed.boils, KettleGourd.OVER)
	assert_true(failed._part("Froth").visible)


func test_no_grass_grows_where_people_rest() -> void:
	var trodden := _field.trodden_in(Rect2(-2, -2, 4, 4))
	assert_eq(trodden.size(), 1)
	assert_almost_eq(trodden[0][2].x, RING - WonderField.FRAYS, 0.01)
	assert_eq(_field.trodden_in(Rect2(18, 18, 4, 4)).size(), 0)


## In from the front, out on every side, nine times in one of them: also when it holds on for a moment. How far one is from where one would be without it is what it costs.
func test_a_bed_bush_closes_round_the_player_and_lets_go_on_every_side() -> void:
	for kind: String in BEDS:
		var bed := _at(BEDS[kind]) as BedBush
		bed._chance.seed = 5
		var lates := 0
		var worst := 0.0
		for side in 9 if kind == "bed_bush_a" else 4:
			var yaw := TAU * side / (9.0 if kind == "bed_bush_a" else 4.0)
			var out := Vector3.FORWARD.rotated(Vector3.UP, yaw)
			_set_down(bed.global_position - out * 3.4 + Vector3.UP * 0.05, yaw)
			Input.action_press(&"move_forward")
			for tick in 400:
				await get_tree().physics_frame
				if bed.guest != null and (_player.global_position - bed.global_position).dot(out) > -0.1:
					break
			Input.action_release(&"move_forward")
			assert_eq(bed.guest, _player, "%s lets one in from side %d" % [kind, side])
			if bed.guest == null:
				continue
			await wait_physics_frames(110)
			assert_gt(bed.closes, 0.7, "and closes round them")
			assert_between(_player.global_position.y, 0.1, 0.3, "they stand on its cushion")
			var left := [false]
			bed.left.connect(func(_who: Node3D) -> void: left[0] = true, CONNECT_ONE_SHOT)
			Input.action_press(&"move_forward")
			var ticks := 0
			while (_player.global_position - bed.global_position).dot(out) < 2.9 and ticks < 900:
				await get_tree().physics_frame
				ticks += 1
				lates += int(bed.late > 0.0)
			Input.action_release(&"move_forward")
			assert_true(left[0])
			# Each tick is that of a game that isn't sped up.
			worst = maxf(worst, ticks / float(_ticks) - 2.9 / _player.body_walk_speed())
		gut.p("%s: at most %.2f s longer than on open ground" % [kind, worst])
		assert_lt(worst, 1.3, "%s holds nobody" % kind)
		if kind == "bed_bush_a":
			assert_gt(lates, 0, "now and then it lets go late")
		assert_lte(BedBush.LATE.y, 1.0)
		await _until(func() -> bool: return bed.closes == 0.0, 4.0)
		assert_eq(bed.closes, 0.0, "and opens again")


func test_the_camera_is_free_in_a_bed_bush() -> void:
	for kind: String in BEDS:
		_set_down(BEDS[kind] + Vector3.UP * 0.3)
		await wait_physics_frames(60)
		var camera: Camera3D = _player.get_node(^"%Camera3D")
		for side in 8:
			_player.camera_yaw = TAU * side / 8.0
			await wait_physics_frames(8)
			await wait_process_frames(2)
			assert_gt(camera.global_position.distance_to(_player.global_position), 2.4, "%s keeps it nowhere, looking to side %d" % [kind, side])


func test_who_saved_in_a_bed_bush_wakes_in_it_and_walks_out() -> void:
	var bed := _at(BEDS.bed_bush_b) as BedBush
	_set_down(bed.global_position + Vector3(0.1, 0.3, 0.1))
	await wait_physics_frames(120)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(_player.save_state()))
	var was := _player.global_position
	_field.queue_free()
	_player.queue_free()
	await wait_physics_frames(2)
	_player = PLAYER.instantiate()
	_player.capture_mouse = false
	add_child_autofree(_player)
	_player.load_state(saved)
	_field = WonderField.open(WORLD)
	add_child_autofree(_field)
	_field.begin_for(_player.get_node(^"%Camera3D"), null, _player)
	await wait_physics_frames(3)
	bed = _at(BEDS.bed_bush_b) as BedBush
	assert_eq(bed.guest, _player)
	assert_eq(bed.closes, 1.0, "it is closed round them, as it was")
	await wait_physics_frames(60)
	assert_almost_eq(_player.global_position, was, Vector3.ONE * 0.05, "where they were, on its cushion")
	_player.camera_yaw = 1.0
	Input.action_press(&"move_forward")
	await wait_physics_frames(int(4.0 * _ticks))
	assert_gt(_player.global_position.distance_to(bed.global_position), 2.5)


func test_nobody_gets_stuck_at_what_else_is_there() -> void:
	for some: Dictionary in [GOURDS, THISTLES, LEFT_THERE]:
		for kind: String in some:
			var place: Vector3 = some[kind]
			for side in 2:
				var yaw := TAU * (side + 0.3) / 2.0
				var out := Vector3.BACK.rotated(Vector3.UP, yaw)
				_set_down(place + out * 2.6 + Vector3.UP * 0.1, yaw)
				Input.action_press(&"move_forward")
				await wait_physics_frames(120)
				if some != LEFT_THERE:
					assert_gt((_player.global_position - place).dot(out), -0.3, "%s stops one, or has them go round it, from side %d" % [kind, side])
				_player.camera_yaw = yaw + PI
				await wait_physics_frames(130)
				Input.action_release(&"move_forward")
				assert_gt(Vector2(_player.global_position.x - place.x, _player.global_position.z - place.z).length(), 1.6, "%s lets one go, from side %d" % [kind, side])


## With the clouds of the game, which have to close before it rains.
func test_a_thistle_closes_and_rings_before_the_first_drops() -> void:
	var clock: Clock = autofree(Clock.new())
	_weather.clock = clock
	_weather.fixed = ""
	# A moment at which it is dry, and rain comes by the clock.
	_weather.begin()
	var found := -1.0
	for step in 40000:
		var hour := 10.0 + step * 0.05
		if _weather._by_clock(hour).rain > 0.3 and _weather._by_clock(hour - 0.5).rain == 0.0 and _weather._by_clock(hour - 2.0).rain == 0.0 and _weather._by_clock(hour - 1.4).rain == 0.0:
			found = hour
			break
	assert_gt(found, 0.0, "it rains some day")
	clock.set_hours(found - 1.3)
	_weather.begin()
	var thistles: Array = THISTLES.values().map(_at)
	await wait_process_frames(3)
	assert_true(thistles.all(func(thistle: WindThistle) -> bool: return thistle.closed == 0.0), "open, for it is dry")
	var rang := [0]
	for thistle: WindThistle in thistles:
		thistle.rang.connect(func() -> void: rang[0] += 1)
	var before := 0.0
	while _weather.now.rain == 0.0 and before < 150.0:
		await get_tree().process_frame
		clock.set_hours(clock.day * 24.0 + clock.hour + get_process_delta_time() / 60.0)
		before += get_process_delta_time()
		if rang[0] == 3 and thistles.any(func(thistle: WindThistle) -> bool: return absf(thistle.swing) > 0.3):
			rang[0] = 4
	assert_gt(_weather.now.rain, 0.0, "it began to rain")
	assert_eq(rang[0], 4, "all three rang, with a bell that one sees swing, before the first drop")
	assert_true(thistles.all(func(thistle: WindThistle) -> bool: return thistle.closed == 1.0))
	for thistle: WindThistle in thistles:
		thistle._waits = WindThistle.WAITS.x
	_weather.fixed = "clear"
	assert_lt(await _until(func() -> bool: return thistles.all(func(thistle: WindThistle) -> bool: return thistle.closed == 0.0), 120.0), 110.0, "and open again when it is over")


func test_a_thistle_goes_with_the_wind() -> void:
	var wind := Wind.new()
	wind.fixed = 0.05
	add_child_autofree(wind)
	var thistle := _at(THISTLES.wind_thistle_a) as WindThistle
	_set_down(THISTLES.wind_thistle_a + Vector3(0, 0, 5))
	await wait_seconds(1.0)
	var calm := thistle._head.global_basis.y
	assert_gt(calm.y, 0.8, "in a calm it holds up its head")
	wind.fixed = Wind.LEVELS.storm
	await _until(func() -> bool: return false, 8.0)
	var blown := thistle._head.global_basis.y
	assert_lt(blown.y, 0.65, "in a storm it is blown over")
	assert_gt(Vector2(blown.x, blown.z).normalized().dot(Wind.WAY), 0.85, "the way the wind goes, however it was planted")


## The game clock, as the weather asks it.
class Clock extends Node:
	var day := 0
	var hour := 0.0

	func set_hours(hours: float) -> void:
		day = floori(hours / 24.0)
		hour = fposmod(hours, 24.0)
