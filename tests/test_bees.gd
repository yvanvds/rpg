extends GutTest
## Many hives together (#531; docs/design/plots.md, "Bees"): a hive that is far off has neither bees nor sound and does nothing; one hears only a few of those that are near, together not much louder than one; and those that
## stand together don't all do the same. What one hive does by day, at night and in the rain is in tests/test_museum.gd.

const HERE := Vector3(0, 1.6, 0)

var _was := 1.0


func before_each() -> void:
	_was = SunCycle.shown_twilight
	SunCycle.shown_twilight = 1.0


func after_each() -> void:
	SunCycle.shown_twilight = _was


func _hive(at: Vector3, set_ := {}) -> Bees:
	var bees := Bees.new()
	for key: StringName in set_:
		bees.set(key, set_[key])
	bees.position = at
	add_child_autofree(bees)
	return bees


## So many of them, a step apart.
func _yard(count: int) -> Array[Bees]:
	var all: Array[Bees] = []
	for i in count:
		all.append(_hive(Vector3(-3.0 + 1.1 * (i % 6), 0.4, 1.5 + 1.2 * (i / 6)), {"busy": 0.6 + 0.4 * fposmod(i * 0.37, 1.0), "own": 0.05 + 0.9 * fposmod(i * 0.618, 1.0)}))
	return all


func _hums(all: Array[Bees]) -> Array:
	return all.filter(func(one: Bees) -> bool: return one.has_node(^"Hum") and one.get_node(^"Hum").playing)


## The power of all that one hears, against that of a hum at UNIT metres that is as loud as LOUD.
func _heard(all: Array[Bees]) -> float:
	return _hums(all).reduce(func(sum: float, one: Bees) -> float:
		return sum + pow(db_to_linear(one.get_node(^"Hum").volume_db - Bees.LOUD) * Bees.heard_at(one.position.distance_to(HERE)), 2.0), 0.0)


func test_a_hive_that_is_far_off_costs_nothing() -> void:
	var bees := _hive(Vector3(Bees.SEEN + 10.0, 0, 0))
	Bees.go_round(HERE, 0.1)
	assert_false(bees.is_awake)
	assert_eq(bees.get_child_count(), 0, "neither bees nor a sound were made")
	assert_false(bees.is_processing())
	Bees.go_round(Vector3(20, 0, 0), 0.1)
	assert_true(bees.is_awake)
	assert_true(bees.get_node(^"All").visible, "they are out at once: they were all along")
	assert_false(bees.has_node(^"Hum"), "one doesn't hear them yet")
	Bees.go_round(bees.position, 1.0)
	assert_true(bees.get_node(^"Hum").playing)
	Bees.go_round(Vector3(-20, 0, 0), 0.1)
	assert_false(bees.is_awake)
	assert_false(bees.get_node(^"All").visible)
	assert_false(bees.get_node(^"Hum").playing)


func test_it_goes_by_the_camera_by_itself() -> void:
	var camera := Camera3D.new()
	add_child_autofree(camera)
	camera.make_current()
	var near := _hive(Vector3(3, 0, 0))
	var far := _hive(Vector3(300, 0, 0))
	await wait_seconds(0.5)
	assert_true(near.is_awake)
	assert_true(near.get_node(^"Hum").playing)
	assert_false(far.is_awake)
	camera.position = Vector3(297, 0, 0)
	await wait_seconds(0.5)
	assert_false(near.is_awake)
	assert_true(far.is_awake)


func test_many_hives_are_not_much_louder_than_one() -> void:
	var all := _yard(30)
	for i in 10:
		Bees.go_round(HERE, 0.2)
	var hums := _hums(all)
	assert_between(hums.size(), 2, Bees.MOST_HUMS)
	var loudest: float = all.map(func(one: Bees) -> float: return pow(one._share * Bees.heard_at(one.position.distance_to(HERE)), 2.0)).max()
	assert_between(_heard(all) / loudest, 1.2, Bees.TOGETHER + 0.01, "more than one, but no roar")
	# One alone is as loud as it always was.
	for one in all.slice(1):
		one.free()
	for i in 10:
		Bees.go_round(HERE, 0.2)
	assert_almost_eq(all[0].get_node(^"Hum").volume_db, Bees.LOUD + linear_to_db(all[0]._share), 0.01)


func test_no_hive_stops_humming_at_once_when_one_walks_on() -> void:
	var all := _yard(30)
	for i in 10:
		Bees.go_round(HERE, 0.2)
	var before := {}
	for one in _hums(all):
		before[one] = one._leaves
	Bees.go_round(HERE + Vector3(3, 0, 6), 0.1)
	for one: Bees in before:
		assert_almost_eq(one._leaves, before[one], 0.1 / Bees.FADES + 0.001)


func test_those_that_stand_together_dont_all_do_the_same() -> void:
	var all := _yard(12)
	Bees.go_round(HERE, 0.1)
	var shares := all.map(func(one: Bees) -> float: return snappedf(one._share, 0.001))
	assert_gt(shares.max() - shares.min(), 0.15, "one is busier than another")
	# And at another time another one is.
	var busiest := {}
	for time in range(0, 300, 10):
		var tides := all.map(func(one: Bees) -> float: return one._tide(time))
		assert_between(tides.min(), Bees.QUIET - 0.001, 1.0)
		busiest[tides.find(tides.max())] = true
	assert_gt(busiest.size(), 3)
	# At dusk they don't go home together.
	SunCycle.shown_twilight = lerpf(Bees.LIGHT.x, Bees.LIGHT.y, 0.5)
	var wishes := all.map(func(one: Bees) -> float: return one.wish())
	assert_gt(wishes.max() - wishes.min(), 0.2)
	SunCycle.shown_twilight = 0.0
	Bees.go_round(HERE, 60.0)
	assert_true(all.all(func(one: Bees) -> bool: return one.out == 0.0 and not one.get_node(^"All").visible), "but at night all are home")
	assert_eq(_hums(all), [])


func test_one_hive_alone_always_does_the_same() -> void:
	var bees := _hive(Vector3.ZERO)
	for time in [0.0, 13.0, 40.0]:
		assert_eq(bees._tide(time), 1.0)
	var all: MeshInstance3D = autofree(bees.swarm())
	assert_eq(all.get_instance_shader_parameter(&"ways"), Vector3(0, 0, 1))
	assert_same((autofree(_hive(HERE).swarm()) as MeshInstance3D).mesh, all.mesh, "what is alike is there once")
