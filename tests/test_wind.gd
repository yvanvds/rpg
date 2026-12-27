extends GutTest
## The wind of the open world (Wind, #396; docs/design/wind.md): how strong it is follows from the save and the clock, with
## the shares of data/world/wind.json, and it changes gradually, over hours and within minutes. What it moves in the
## grass, the snow and the sand is tested in test_loose_ground.gd and tests/assets/test_world_walk.gd.

## Hours between two looks: three seconds of play.
const STEP := 0.05

var _clock: Clock


class Clock extends Node:
	var day := 1
	var hour := 8.0


func before_each() -> void:
	_clock = autofree(Clock.new())


func _wind(random_seed := 7) -> Wind:
	var wind := Wind.new()
	wind.clock = _clock
	add_child_autofree(wind)
	wind.random_seed = random_seed
	wind.set_process(false)
	return wind


## The strength from the first day on, in steps of [constant STEP].
func _strengths(random_seed: int, days: int) -> PackedFloat32Array:
	var found := PackedFloat32Array()
	for i in int(days * 24 / STEP):
		var hour := i * STEP
		found.append(Wind.strength_at(random_seed, 1 + int(hour / 24.0), fmod(hour, 24.0)))
	return found


func test_the_data_are_whole() -> void:
	var data := Wind.read()
	assert_eq(data.levels.map(func(level: Dictionary) -> String: return level.name), Wind.LEVELS.keys())
	var shares := 0.0
	var last := 0.0
	for level: Dictionary in data.levels:
		assert_gt(level.to, last, level.name)
		assert_eq(Wind.level_of(Wind.LEVELS[level.name]), level.name)
		shares += level.share
		last = level.to
	assert_almost_eq(shares, 1.0, 0.0001)
	assert_eq(last, 1.0)
	assert_between(float(data.quick), 0.0, 1.0)


func test_weeks_of_wind_have_the_shares_of_the_data() -> void:
	var count := {}
	var steps := 0
	for random_seed in 8:
		for strength in _strengths(random_seed, 70):
			var level := Wind.level_of(strength)
			count[level] = count.get(level, 0) + 1
			steps += 1
	for level: Dictionary in Wind.read().levels:
		var share: float = float(count[level.name]) / steps
		gut.p("%s: %.3f of the time, %.2f in the data" % [level.name, share, level.share])
		assert_between(share, level.share * 0.65, level.share * 1.35, level.name)


func test_it_changes_gradually_over_hours_and_within_minutes() -> void:
	var strengths := _strengths(3, 70)
	var most := 0.0
	for i in range(1, strengths.size()):
		most = maxf(most, absf(strengths[i] - strengths[i - 1]))
	# So the wind never lags behind the clock.
	assert_lt(most, Wind.CHANGES * STEP * 60.0, "never faster than it may change in as many seconds")
	# In windows of six hours, how windy it is on average, and how much it rises and drops within.
	var window := int(6.0 / STEP)
	var calm := 0
	var windy := 0
	var changing := 0
	var windows := strengths.size() / window
	for i in windows:
		var part := strengths.slice(i * window, (i + 1) * window)
		var sum := 0.0
		for strength in part:
			sum += strength
		calm += int(sum / window < 0.12)
		windy += int(sum / window > 0.45)
		var sorted := part.duplicate()
		sorted.sort()
		changing += int(sorted[-1] - sorted[0] > 0.15)
	gut.p("of %d times of six hours %d calm, %d windy, %d with rises and drops" % [windows, calm, windy, changing])
	assert_gt(calm, windows / 20, "there are still hours")
	assert_gt(windy, windows / 20, "and windy ones")
	assert_gt(changing, windows / 3, "and within most it rises or drops")


func test_the_same_save_and_time_give_the_same_wind() -> void:
	assert_eq(_strengths(5, 3), _strengths(5, 3))
	assert_ne(_strengths(5, 3), _strengths(6, 3), "another game has another wind")
	assert_almost_eq(Wind.strength_at(5, 1, 23.9999), Wind.strength_at(5, 2, 0.0), 0.001, "midnight is no moment of its own")


func test_what_has_blown_past_is_added_up() -> void:
	var wind := _wind()
	wind.fixed = 0.0
	wind._process(0.1)
	assert_eq(wind.strength, 0.0, "at first at once")
	wind.blown = 5000.0
	wind.fixed = 1.0
	var last := wind.blown
	for i in 100:
		var before := wind.strength
		wind._process(0.1)
		assert_between(wind.strength - before, 0.0, 0.1 * Wind.CHANGES_TO_FIXED + 0.0001)
		if wind.blown - last > 0.1 * Wind.PACE[-1].y + 0.0001 or wind.blown <= last:
			fail_test("the gusts jump: %s in 0.1 s" % (wind.blown - last))
		last = wind.blown
	assert_eq(wind.strength, 1.0)
	wind.blows = false
	wind._process(0.1)
	assert_eq(wind.blown, last, "it stands still for a picture")


func test_a_jump_of_the_clock_is_no_jump_of_the_wind() -> void:
	var still := 0.0
	var windy := 0.0
	for i in 2000:
		var strength := Wind.strength_at(7, 1 + i / 24, i % 24)
		if strength < 0.05:
			still = i
		elif strength > 0.6:
			windy = i
	var wind := _wind()
	_set_hours(still)
	wind._process(0.1)
	assert_lt(wind.strength, 0.05)
	_set_hours(windy)
	wind._process(1.0)
	assert_lt(wind.strength, 0.05 + Wind.CHANGES + 0.0001)
	for i in 40:
		wind._process(1.0)
	assert_gt(wind.strength, 0.6)


func _set_hours(hours: float) -> void:
	_clock.day = 1 + int(hours / 24.0)
	_clock.hour = fmod(hours, 24.0)


func test_a_curve_goes_from_point_to_point() -> void:
	var curve: Array[Vector2] = [Vector2(0.2, 1.0), Vector2(0.4, 2.0), Vector2(1.0, 5.0)]
	for pair: Array in [[0.0, 1.0], [0.2, 1.0], [0.3, 1.5], [0.4, 2.0], [0.7, 3.5], [1.0, 5.0]]:
		assert_almost_eq(Wind.on(curve, pair[0]), float(pair[1]), 0.0001, str(pair[0]))
	assert_almost_eq(Vector2(Wind.on(Wind.PACE, Wind.FAIR), Wind.on(Wind.BENDS, Wind.FAIR)), Vector2.ONE, Vector2.ONE * 0.0001,
			"in a fair wind the grass is as it was approved")
	assert_almost_eq(Vector3(Wind.on(Wind.PACE, Wind.STRONG), Wind.on(Wind.DRIVES, Wind.STRONG), Wind.on(Wind.DRIVES_FROM, Wind.STRONG)),
			Vector3(1.0, 1.0, 0.5), Vector3.ONE * 0.0001, "and in a strong one so is what blows")
