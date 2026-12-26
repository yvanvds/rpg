extends GutTest
## Moons (#379; docs/design/day-and-night.md): where the two moons stand and how full they are
## follows from the day and the hour alone.

const GameClockScript := preload("res://scripts/world/game_clock.gd")


func test_each_moon_goes_through_its_own_phases() -> void:
	for moon: int in Moons.ALL:
		var full: int = Moons.FIRST_FULL[moon]
		var cycle: float = Moons.CYCLES[moon]
		assert_almost_eq(Moons.phase(moon, full, Moons.FULL_HOUR), 0.5, 0.0001)
		assert_almost_eq(Moons.lit(moon, full, Moons.FULL_HOUR), 1.0, 0.0001)
		assert_almost_eq(Moons.phase(moon, full + int(cycle), Moons.FULL_HOUR), 0.5, 0.0001, "and again after a cycle")
		var half := full * 24.0 + Moons.FULL_HOUR + cycle * 12.0
		assert_almost_eq(Moons.lit(moon, int(half / 24.0), fmod(half, 24.0)), 0.0, 0.0001, "new halfway")
		var more: float = Moons.lit(moon, full, 1.0) - Moons.lit(moon, full - 1, 1.0)
		assert_gt(more, 0.0, "it waxes before it is full")
	assert_lt(Moons.CYCLES[Moons.SMALL], Moons.CYCLES[Moons.LARGE], "the small one is the faster")


func test_a_full_moon_is_up_all_night_and_a_new_one_by_day() -> void:
	for moon: int in Moons.ALL:
		var full: int = Moons.FIRST_FULL[moon] + int(Moons.CYCLES[moon])
		for hour: float in [21.0, 23.0]:
			assert_gt(Moons.direction(moon, full - 1, hour).y, 0.1, "full moon %d at %s" % [moon, hour])
		for hour: float in [1.0, 5.0]:
			assert_gt(Moons.direction(moon, full, hour).y, 0.1, "full moon %d at %s" % [moon, hour])
		assert_lt(Moons.direction(moon, full, 13.0).y, 0.0, "it is down at noon")
		var highest := Moons.direction(moon, full, Moons.FULL_HOUR)
		assert_almost_eq(highest.y, sin(deg_to_rad(Moons.HEIGHTS[moon])), 0.001)
		assert_gt(highest.z, 0.5, "it stands highest in the south")
		assert_gt(Moons.direction(moon, full - 1, 20.0).x, 0.5, "it comes up in the east")
	assert_lt(Moons.direction(Moons.LARGE, 9, 1.0).y, -0.5, "a new moon is under the ground at night")
	assert_gt(Moons.direction(Moons.LARGE, 9, 13.0).y, 0.5, "and up by day")


func test_the_moons_go_on_without_a_jump() -> void:
	for moon: int in Moons.ALL:
		var before := Moons.direction(moon, 1, 0.0)
		for step in range(1, 24 * 10 * 14):
			var hours := step / 10.0
			var now := Moons.direction(moon, 1 + int(hours / 24.0), fmod(hours, 24.0))
			assert_almost_eq(now.length(), 1.0, 0.0001)
			if now.distance_to(before) > 0.03:
				fail_test("moon %d jumps at hour %s" % [moon, hours])
				return
			before = now


func test_full_lasts_one_night_in_a_cycle_and_both_seldom() -> void:
	var nights := {Moons.LARGE: 0, Moons.SMALL: 0}
	var both: Array[int] = []
	for day in range(1, 61):
		for moon: int in Moons.ALL:
			var full := Moons.is_full(moon, day, 23.0)
			assert_eq(Moons.is_full(moon, day + 1, 4.0), full, "the same all night, over midnight")
			nights[moon] += int(full)
		if Moons.both_full(day, 23.0):
			both.append(day)
	assert_eq(nights, {Moons.LARGE: 5, Moons.SMALL: 12})
	assert_eq(both.size(), 1, "both together one night in 60: %s" % [both])
	assert_true(Moons.both_full(both[0] + 60, 23.0), "and again 60 days later")
	assert_gt(Moons.lit(Moons.LARGE, both[0], 23.0) + Moons.lit(Moons.SMALL, both[0], 23.0), 1.95)


func test_the_nights_differ() -> void:
	var seen := {}
	for day in range(1, 60):
		seen["%.2f %.2f" % [Moons.phase(Moons.LARGE, day, 23.0), Moons.phase(Moons.SMALL, day, 23.0)]] = true
	assert_gt(seen.size(), 55)


func test_the_moons_are_the_same_after_loading() -> void:
	var clock: Node = autofree(GameClockScript.new())
	clock.day = 17
	clock.set_time(22.4)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(clock.save_state()))
	var loaded: Node = autofree(GameClockScript.new())
	loaded.load_state(saved)
	for moon: int in Moons.ALL:
		assert_almost_eq(Moons.phase(moon, loaded.day, loaded.hour), Moons.phase(moon, 17, 22.4), 0.0001)
		assert_almost_eq(Moons.direction(moon, loaded.day, loaded.hour), Moons.direction(moon, 17, 22.4), Vector3.ONE * 0.0001)


func test_the_small_moon_has_one_of_its_colours() -> void:
	assert_true(Moons.SMALL_COLORS.has(Moons.small_color))
	assert_eq(Moons.color(Moons.SMALL), Moons.SMALL_COLORS[Moons.small_color])
	assert_ne(Moons.color(Moons.SMALL), Moons.color(Moons.LARGE))
