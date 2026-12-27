extends GutTest
## What the sky of the open world does (SkyWeather, CloudCover and LowClouds, #386; docs/design/sky-and-weather.md): it follows
## from the save and the clock, with the shares of data/world/sky.json, and nothing of it jumps. That a saved game goes on under
## the same sky is tested in test_continent.gd, and the light under the clouds in test_sun_cycle.gd.

## Hours between two looks: three seconds of play.
const STEP := 0.05

var _clock: Clock


class Clock extends Node:
	var day := 1
	var hour := 8.0


func before_each() -> void:
	_clock = autofree(Clock.new())


func _sky(random_seed := 7) -> SkyWeather:
	var sky := SkyWeather.new()
	sky.clock = _clock
	add_child_autofree(sky)
	sky.set_process(false)
	sky.random_seed = random_seed
	_begin(sky)
	return sky


## As for the first time, at the clock's hour.
func _begin(sky: SkyWeather) -> void:
	sky._hours = NAN
	sky.sun_strength = 0.0
	sky.update()


## Goes on by [param hours] of the clock, a minute of play each.
func _go_on(sky: SkyWeather, hours: float) -> void:
	_clock.hour += hours
	if _clock.hour >= 24.0:
		_clock.hour -= 24.0
		_clock.day += 1
	sky.update(hours * 60.0)


func _state(sky: SkyWeather) -> Array:
	return [sky.cover, sky.sun, sky.sun_strength, sky.remembers, sky.valleys, sky.smog, sky.drifted]


## The first day on which [param comes] says so.
func _day_with(comes: Callable) -> int:
	for day in range(1, 1000):
		if comes.call(day):
			return day
	fail_test("not in a thousand days")
	return 1


func test_the_data_are_whole() -> void:
	var data := SkyWeather.read()
	assert_eq(data.cover.levels.map(func(level: Dictionary) -> String: return level.name), SkyWeather.LEVELS.keys())
	var shares := 0.0
	var last := 0.0
	for level: Dictionary in data.cover.levels:
		assert_gt(level.to, last, level.name)
		assert_eq(SkyWeather.level_of(SkyWeather.LEVELS[level.name]), level.name)
		shares += level.share
		last = level.to
	assert_almost_eq(shares, 1.0, 0.0001)
	assert_eq(last, 1.0)
	assert_eq(data.suns.keys(), SkyWeather.SUN_COLORS.keys())
	for event: Dictionary in data.suns.values() + [data.remembers, data.valleys]:
		assert_between(float(event.share), 0.0, 1.0)
		var hours: Array = event.hours.duplicate()
		hours.sort()
		assert_eq(event.hours, hours)
		assert_between(float(hours[0]), 0.0, 24.0)
		assert_between(float(hours[3]), 0.0, 24.0, "gone before midnight, when another day begins")
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/layout.json"))
	assert_true(layout.settlements.any(func(place: Dictionary) -> bool: return place.id == data.smog.at), "the smog hangs over a place that is there")


func test_weeks_of_sky_have_the_shares_of_the_data() -> void:
	var count := {}
	var steps := 0
	for random_seed in 8:
		for i in 70 * 24 * 4:
			var level := SkyWeather.level_of(SkyWeather.cover_at(random_seed, 1, i / 4.0))
			count[level] = count.get(level, 0) + 1
			steps += 1
	for level: Dictionary in SkyWeather.read().cover.levels:
		var share: float = float(count[level.name]) / steps
		gut.p("%s: %.3f of the time, %.2f in the data" % [level.name, share, level.share])
		assert_between(share, level.share * 0.65, level.share * 1.35, level.name)


func test_the_same_save_and_day_give_the_same_sky() -> void:
	_clock.day = 5
	_clock.hour = 3.0
	var played := _sky()
	for i in int(40.0 / STEP):
		_go_on(played, STEP)
	var loaded := _sky()
	var state := _state(loaded)
	for i in state.size():
		if state[i] is String:
			assert_eq(state[i], _state(played)[i])
		else:
			assert_almost_eq(state[i], _state(played)[i], Vector2.ONE * 2.0 if state[i] is Vector2 else 0.02)
	var other := _sky(8)
	assert_ne(_state(other), state, "another game has another sky")
	assert_almost_eq(SkyWeather.cover_at(5, 1, 23.9999), SkyWeather.cover_at(5, 2, 0.0), 0.001, "midnight is no moment of its own")


## Without dust, and with the dust falls of the magical weather (#388).
func test_a_coloured_sun_comes_on_at_most_one_day_in_ten() -> void:
	for with_dust: bool in [false, true]:
		var coloured := {}
		var days := 0
		for random_seed in 10:
			var fell := func(day: int) -> bool: return with_dust and Weather.magic_on(random_seed, day).get("id", "") == "dust"
			for day in range(1, 401):
				days += 1
				var sun: String = SkyWeather.sun_at(random_seed, day, 12.0, fell)[0]
				if not sun.is_empty():
					coloured[sun] = coloured.get(sun, 0) + 1
		var share: float = (coloured.get("copper", 0) + coloured.get("green", 0)) / float(days)
		gut.p("%s of %d days: %.3f" % [coloured, days, share])
		assert_between(share, 0.02, 0.115, "about one day in ten at most")
		assert_gt(coloured.get("copper", 0), 0)
		assert_eq(coloured.get("green", 0) > 0, with_dust, "green only after dust fell")


func test_a_coloured_sun_comes_and_goes_slowly() -> void:
	var sky := _sky()
	var copper := _day_with(func(day: int) -> bool: return SkyWeather.sun_at(7, day, 12.0)[0] == "copper")
	var dust := func(day: int) -> bool: return day == 200
	var random_seed := 0
	while SkyWeather.sun_at(random_seed, 201, 8.0, dust)[0] != "green":
		random_seed += 1
	for way: Array in [[7, copper, Callable(), "copper"], [random_seed, 201, dust, "green"]]:
		sky.random_seed = way[0]
		sky.dust_fell = way[2]
		_clock.day = way[1]
		_clock.hour = 0.0
		_begin(sky)
		assert_eq(sky.sun_strength, 0.0, "not at midnight")
		var most := 0.0
		var jump := 0.0
		for i in int(24.0 / STEP) - 1:
			var before := sky.sun_strength
			_go_on(sky, STEP)
			jump = maxf(jump, absf(sky.sun_strength - before))
			if sky.sun_strength > most:
				most = sky.sun_strength
				if sky.sun != way[3]:
					fail_test("%s instead of %s" % [sky.sun, way[3]])
		assert_almost_eq(most, 1.0, 0.01, "%s: whole for a while" % way[3])
		assert_lt(jump, 0.05, "in 3 seconds")
		assert_almost_eq(sky.sun_strength, 0.0, 0.001, "and gone at midnight")


func test_nothing_of_it_jumps() -> void:
	var sky := _sky(3)
	sky.dust_fell = func(day: int) -> bool: return day % 3 == 0
	_begin(sky)
	for i in int(24.0 * 30 / STEP):
		var before := _state(sky)
		_go_on(sky, STEP)
		var now := _state(sky)
		for j: int in [0, 2, 3, 4, 5]:
			# So in seven seconds it goes from nothing to whole at the fastest, and most of it far slower.
			if absf(now[j] - before[j]) > 0.14:
				fail_test("a jump on day %d at %.2f: %s to %s" % [_clock.day, _clock.hour, before, now])
				return
		if now[1] != before[1] and before[2] > 0.0:
			fail_test("from one colour to another on day %d" % _clock.day)
			return
		var went: Vector2 = now[6] - before[6]
		went -= (went / SkyWeather.TILE).round() * SkyWeather.TILE
		if went.length() <= 0.0 or went.length() > SkyWeather.DRIFT * Wind.PACE[-1].y * STEP or went.dot(Wind.WAY) <= 0.0:
			fail_test("the clouds went %s on day %d" % [went, _clock.day])
			return
	pass_test("thirty days without a jump")


func test_a_jump_of_the_clock_is_no_jump_of_the_sky() -> void:
	var sky := _sky()
	var other := _day_with(func(day: int) -> bool: return absf(SkyWeather.cover_at(7, day, 8.0) - sky.cover) > 0.4)
	var before := sky.cover
	_clock.day = other
	sky.update(1.0 / 60.0)
	assert_almost_eq(sky.cover, before, 0.01, "it takes some seconds")


func test_what_is_fixed_stays_so_until_it_is_let_go() -> void:
	var sky := _sky()
	assert_eq(sky.apply_command_line(["--clouds=overcast", "--sun=copper", "--sky=valleys", "--hour=9"]), "")
	for i in 40:
		sky.update(0.25)
	assert_eq([sky.cover, sky.sun, sky.sun_strength, sky.valleys, sky.remembers], [1.0, "copper", 1.0, 1.0, 0.0])
	assert_eq(sky.smog, 1.0, "under a copper sun the boilers run hot")
	assert_eq(sky.apply_command_line(["--clouds=0.4", "--sun=green", "--sky=forest"]), "")
	sky.update(1.0)
	assert_eq(sky.sun, "copper", "first the one colour goes")
	for i in 40:
		sky.update(0.25)
	assert_almost_eq(sky.cover, 0.4, 0.001)
	assert_eq([sky.sun, sky.sun_strength, sky.valleys, sky.remembers], ["green", 1.0, 0.0, 1.0])
	sky.apply_command_line(["--sun=plain", "--sky=nothing"])
	for i in 40:
		sky.update(0.25)
	assert_eq([sky.sun_strength, sky.remembers], [0.0, 0.0])
	sky.fixed_cover = NAN
	for i in 4000:
		sky.update(0.25)
	assert_almost_eq(sky.cover, SkyWeather.cover_at(7, _clock.day, _clock.hour), 0.001, "by the clock again")
	for wrong: String in ["--clouds=red", "--sun=blue", "--sky=rain"]:
		assert_ne(sky.apply_command_line([wrong]), "", wrong)


func test_the_wind_can_be_set_and_takes_the_clouds_along() -> void:
	var wind := Wind.new()
	wind.clock = _clock
	add_child_autofree(wind)
	var sky := SkyWeather.new()
	sky.clock = _clock
	sky.wind = wind
	assert_eq(sky.apply_command_line(["--wind=storm"]), "")
	assert_eq(wind.fixed, Wind.LEVELS.storm)
	assert_ne(sky.apply_command_line(["--wind=wet"]), "")
	add_child_autofree(sky)
	var ways := {}
	for level: String in ["calm", "storm"]:
		wind.fixed = Wind.LEVELS[level]
		wind.strength = wind.fixed
		var from := sky.drifted
		_go_on(sky, 0.1)
		var went := sky.drifted - from
		went -= (went / SkyWeather.TILE).round() * SkyWeather.TILE
		ways[level] = went.length()
	assert_gt(ways.storm, ways.calm * 1.5, "faster in a storm")


func test_there_is_no_forest_in_a_closed_sky_and_no_low_cloud_in_a_wind() -> void:
	var sky := _sky()
	_clock.day = _day_with(func(day: int) -> bool: return SkyWeather.remembers_at(7, day, 19.5) > 0.9)
	_clock.hour = 19.5
	for cover: Array in [[0.3, 1.0], [1.0, 0.0]]:
		sky.fixed_cover = cover[0]
		_begin(sky)
		assert_almost_eq(sky.remembers, cover[1], 0.01)
	_clock.day = _day_with(func(day: int) -> bool: return SkyWeather.valleys_at(7, day, 6.0) > 0.9)
	_clock.hour = 6.0
	var wind := Wind.new()
	wind.clock = _clock
	add_child_autofree(wind)
	sky.wind = wind
	for blows: Array in [[0.05, 1.0], [0.6, 0.0]]:
		wind.strength = blows[0]
		_begin(sky)
		assert_almost_eq(sky.valleys, blows[1], 0.01)


func test_the_clouds_remember_the_land_that_was_cleared() -> void:
	var land := SkyWeather.cleared_land()
	var image: Image = land[0]
	var box: Rect2 = land[1]
	var at := func(place: Vector2) -> float:
		return image.get_pixelv(Vector2i((place - box.position) / box.size * image.get_width())).r
	assert_almost_eq(at.call(Vector2(2100, 1000)), 1.0, 0.01, "over the Long Acres")
	assert_almost_eq(at.call(box.position + Vector2(10, 10)), 0.0, 0.05, "and nothing at the edge of the picture")


## The covers of the sky and of the land's shade are worked out twice, in a shader and here.
func test_the_shader_and_the_script_have_the_same_clouds() -> void:
	var code := FileAccess.get_file_as_string(CloudCover.INCLUDE)
	var found := {}
	for hit in RegEx.create_from_string("const float (\\w+) = ([\\d.]+);").search_all(code):
		found[hit.get_string(1)] = hit.get_string(2).to_float()
	assert_eq(found, {"CLOUD_TILE": CloudCover.TILE, "CLOUD_SOFT": CloudCover.SOFT, "CLOUD_BASE": CloudCover.BASE,
			"CLOUD_LIGHT_LEFT": CloudCover.LIGHT_LEFT, "CLOUD_DARK_AT": CloudCover.DARK_AT})
	assert_string_contains(code, "max(cloud_way.y, %s)" % CloudCover.LOWEST_SUN)


func test_the_cover_is_the_share_of_the_land_under_cloud() -> void:
	for cover: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		var clouded := 0
		var light := 0.0
		for i in 2500:
			var place := Vector3(fmod(i * 7919.0, 12000.0), 100.0, fmod(i * 104729.0, 12000.0))
			clouded += int(CloudCover.over(Vector2(place.x, place.z), cover, Vector2(300, 40)) > 0.0)
			light += CloudCover.light_at(place, Vector3(0.3, 0.8, 0.2).normalized(), cover, Vector2.ZERO)
		assert_almost_eq(clouded / 2500.0, minf(cover * (1.0 + CloudCover.SOFT), 1.0), 0.06, "cover %s" % cover)
		if cover == 0.0:
			assert_almost_eq(light / 2500.0, 1.0, 0.0001, "no shade without a cloud")
		elif cover == 1.0:
			assert_lt(light / 2500.0, 0.5)
	# They go with the wind, and are whole over the edge of the map.
	assert_almost_eq(CloudCover.over(Vector2(500, 900), 0.6, Vector2.ZERO), CloudCover.over(Vector2(800, 700), 0.6, Vector2(300, -200)), 0.001)
	assert_almost_eq(CloudCover.over(Vector2(-3, 900), 0.6, Vector2.ZERO), CloudCover.over(Vector2(11997, 900), 0.6, Vector2.ZERO), 0.001)


## A valley between two ridges, a plain, and a low shore, side by side.
func test_low_cloud_lies_in_valleys_and_nowhere_else() -> void:
	var count := Vector2i(60, 30)
	var ground := PackedFloat32Array()
	for z in count.y:
		for x in count.x:
			var high := 60.0
			if x < 24:
				high += 300.0 * smoothstep(3.0, 10.0, absf(x - 12.0))
			elif x > 45:
				high = 2.0
			ground.append(high)
	var levels := LowClouds.valleys_of(ground, count, 0.0)
	assert_eq(levels.get_size(), count)
	assert_gt(levels.get_pixel(12, 15).g, 0.7, "a cloud in the valley")
	assert_almost_eq(levels.get_pixel(12, 15).r, 60.0 + LowClouds.DEEP, 5.0, "that fills it to some height above its bottom")
	assert_lt(levels.get_pixel(2, 15).r, ground[15 * count.x + 2], "the ridge stands out of it")
	assert_almost_eq(levels.get_pixel(38, 15).g, 0.0, 0.01, "none on the plain")
	assert_almost_eq(levels.get_pixel(56, 15).g, 0.0, 0.01, "nor at the shore")
