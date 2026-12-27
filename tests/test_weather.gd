extends GutTest
## The ordinary weather of the open world (Weather, #387; docs/design/sky-and-weather.md, "The weather"): it follows from the save, the
## clock and the place, each climate has the shares of data/world/weather.json, and nothing of it jumps. That a saved game goes on in the
## same weather, and that nothing falls under a roof or below water, is tested in test_falling_weather.gd and test_continent.gd.

const HOURS_IN_YEAR := 365 * 24

var _clock: Clock


class Clock extends Node:
	var day := 1
	var hour := 8.0


func before_each() -> void:
	_clock = autofree(Clock.new())


func after_all() -> void:
	RenderingServer.global_shader_parameter_set(&"rain_state", Vector4.ZERO)


func _weather(random_seed := 7, at := Vector3.ZERO) -> Weather:
	var weather := Weather.new()
	weather.clock = _clock
	weather.who = Node3D.new()
	add_child_autofree(weather.who)
	weather.who.global_position = at
	add_child_autofree(weather)
	weather.set_process(false)
	weather.random_seed = random_seed
	weather.begin()
	return weather


## Goes on by [param hours] of the clock, a minute of play each.
func _go_on(weather: Weather, hours: float) -> void:
	_clock.hour += hours
	if _clock.hour >= 24.0:
		_clock.hour -= 24.0
		_clock.day += 1
	weather.update(hours * 60.0)


## Sets the clock to so many hours of the game.
func _set_clock(hours: float) -> void:
	_clock.day = int(hours / 24.0)
	_clock.hour = fposmod(hours, 24.0)


## The first hour, from the second day on, at which [param comes] says so of the weather in the meadows.
func _hour_with(random_seed: int, comes: Callable) -> float:
	var meadows := Weather.climate_named("meadows")
	for i in range(48 * 4, HOURS_IN_YEAR * 4):
		if comes.call(Weather.in_climate(random_seed, i / 4.0, meadows)):
			return i / 4.0
	fail_test("not in a year")
	return 0.0


func test_the_data_are_whole_and_agree_with_the_rain_of_the_brooks() -> void:
	var data := Weather.read()
	var rain: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/streams.json")).rain
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Weather.LAYOUT))
	for climate: Dictionary in data.climates:
		var shares: Dictionary = climate.shares
		var sum := 0.0
		for kind: String in shares:
			assert_true(Weather.KINDS.has(kind), kind)
			assert_gt(float(shares[kind]), 0.0)
			sum += shares[kind]
		assert_almost_eq(sum, 1.0, 0.0001, climate.id)
		assert_false(shares.has("rain") and shares.has("snow"), "one of the two falls in %s" % climate.id)
		var falls: float = shares.get("rain", 0.0) + shares.get("snow", 0.0) + shares.get("storm", 0.0)
		assert_almost_eq(falls, 0.3 * rain[climate.biome], 0.02, "%s has as much rain as its brooks" % climate.id)
		# At the hour with the most mist there is still room for it.
		assert_lt(shares.get("mist", 0.0) * Weather.mist_by_hour(5.0), shares.get("mist", 0.0) + shares.clear)
		for where: String in climate.get("where", []):
			assert_true(layout.features.any(func(feature: Dictionary) -> bool: return where in [feature.type, feature.id]), where)
	var mean := 0.0
	for i in 24 * 10:
		mean += Weather.mist_by_hour(i / 10.0) / 240.0
	assert_almost_eq(mean, 1.0, 0.01, "over a day there is as much mist as the data say")


func test_over_a_year_each_climate_has_the_weather_of_its_data() -> void:
	for climate: Dictionary in Weather.read().climates:
		var count := {}
		var steps := 0
		# Two games, a look every half hour.
		for random_seed in 2:
			for i in HOURS_IN_YEAR * 2:
				var kind := Weather.kind_of(Weather.in_climate(random_seed, i / 2.0, climate))
				count[kind] = count.get(kind, 0) + 1
				steps += 1
		var told := ""
		for kind: String in Weather.KINDS:
			var share: float = float(count.get(kind, 0)) / steps
			var wanted: float = climate.shares.get(kind, 0.0)
			told += "  %s %.3f (%.3f)" % [kind, share, wanted]
			if wanted == 0.0:
				assert_eq(count.get(kind, 0), 0, "no %s in %s" % [kind, climate.id])
			else:
				assert_between(share, wanted * 0.6 - 0.005, wanted * 1.4 + 0.005, "%s in %s" % [kind, climate.id])
		gut.p(climate.id + told)


func test_the_climate_goes_by_the_land_and_its_height() -> void:
	# The Moss Fens, the Ochre Waste, the Elderwood, the Long Acres, and Mossbrook's meadows.
	for place: Array in [["fens", Vector3(-400, 3, 6500)], ["waste", Vector3(4000, 70, 3700)], ["woods", Vector3(-1500, 90, -2300)],
			["fields", Vector3(2000, 70, 1200)], ["meadows", Vector3(6200, 30, -500)]]:
		assert_almost_eq(Weather.climates_at(place[1]).get(place[0], 0.0), 1.0, 0.01, place[0])
	assert_almost_eq(Weather.climates_at(Vector3(-900, 800, -4700)).peaks, 1.0, 0.01, "high in the Frostspine")
	assert_almost_eq(Weather.climates_at(Vector3(-900, 480, -4700)).slopes, 1.0, 0.01, "and lower there")
	# From the meadows into the desert, a step of a metre at a time.
	var before := 0.0
	var most := 0.0
	for x in range(1500, 4000):
		var climates := Weather.climates_at(Vector3(x, 60, 3700))
		assert_almost_eq(climates.values().reduce(func(sum: float, share: float) -> float: return sum + share, 0.0), 1.0, 0.0001)
		most = maxf(most, absf(climates.get("waste", 0.0) - before))
		before = climates.get("waste", 0.0)
	assert_eq(before, 1.0)
	assert_lt(most, 0.01, "one climate goes over into the next")


func test_the_same_save_and_clock_give_the_same_weather() -> void:
	# On a wet day, so that there is something to compare.
	var from := _hour_with(7, func(state: Dictionary) -> bool: return state.rain > 0.5) - 3.0
	_set_clock(from)
	var at := Vector3(6200, 30, -500)
	var played := _weather(7, at)
	var most_wet := 0.0
	for i in 5 * 60:
		_go_on(played, 1.0 / 60.0)
		most_wet = maxf(most_wet, played.wet)
		if i % 60 == 59:
			var loaded := _weather(7, at)
			for part: String in played.now:
				assert_almost_eq(loaded.now[part], played.now[part], 0.12, part)
			assert_almost_eq(loaded.wet, played.wet, 0.15, "the ground is as wet")
	assert_gt(most_wet, 0.4, "it did rain")
	assert_ne(Weather.in_climates(8, from + 3.0, played.climates), Weather.in_climates(7, from + 3.0, played.climates), "another game has other weather")


func test_the_weather_comes_and_goes_slowly_and_from_clouds() -> void:
	_set_clock(48.0)
	var weather := _weather()
	var sky := SkyWeather.new()
	sky.clock = _clock
	sky.weather = weather
	add_child_autofree(sky)
	sky.set_process(false)
	sky.random_seed = 7
	weather.sky = sky
	var before := weather.now.duplicate()
	var most := 0.0
	var fell := 0
	for i in 20 * 24 * 60:
		_go_on(weather, 1.0 / 60.0)
		sky.update(1.0)
		for part: String in before:
			most = maxf(most, absf(weather.now[part] - before[part]))
		if weather.now.rain > 0.0:
			fell += 1
			assert_gt(sky.cover, 0.5, "it rains from clouds")
		before = weather.now.duplicate()
	assert_gt(fell, 0)
	assert_lt(most, 0.05, "in a second")


## By hand too: first the clouds and the wind, then the drops.
func test_rain_can_be_set_and_is_announced() -> void:
	var weather := _weather()
	var wind := Wind.new()
	wind.clock = _clock
	wind.weather = weather
	add_child_autofree(wind)
	wind.set_process(false)
	wind.random_seed = 7
	var sky := SkyWeather.new()
	sky.clock = _clock
	sky.wind = wind
	sky.weather = weather
	add_child_autofree(sky)
	sky.set_process(false)
	weather.sky = sky
	weather.fixed = "clear"
	weather.begin()
	sky.fixed_cover = 0.0
	sky._hours = NAN
	sky.update()
	wind._process(1.0)
	var calm := wind.strength
	sky.fixed_cover = NAN
	assert_eq(weather.apply_command_line(["--weather=storm"]), "")
	assert_string_contains(weather.apply_command_line(["--weather=frogs"]), "one of")
	assert_eq(weather.fixed, "storm")
	var windy_at := -1
	var falls_at := -1
	for i in 60:
		weather.update(1.0)
		sky.update(1.0)
		wind._process(1.0)
		if windy_at < 0 and wind.strength > calm + 0.05:
			windy_at = i
		if falls_at < 0 and weather.now.rain > Weather.LEAST:
			falls_at = i
			assert_gt(sky.cover, 0.5)
	assert_gt(falls_at, windy_at + 2, "one feels the wind before the first drop falls")
	assert_eq(weather.kind(), "storm")
	assert_eq(weather.now.rain, 1.0)
	assert_gt(wind.strength, 0.75)
	assert_gt(weather.wet, 0.5, "the ground gets wet")
	weather.fixed = "clear"
	for i in 200:
		weather.update(1.0)
	assert_eq(weather.now, Weather.FAIR)
	assert_lt(weather.wet, 0.5, "and dries again")


func test_there_is_one_wind_that_the_weather_changes() -> void:
	for strength: float in [0.05, 0.3, 0.9]:
		assert_lt(Weather.wind_of(Weather.FAIR.merged(Weather.KINDS.mist, true), strength), 0.13, "hardly any in mist")
		assert_gt(Weather.wind_of(Weather.FAIR.merged(Weather.KINDS.storm, true), strength), 0.75)
		assert_between(Weather.wind_of(Weather.FAIR.merged(Weather.KINDS.wind, true), strength), 0.5, 1.0)
		assert_lt(Weather.wind_of(Weather.FAIR, strength), 0.6, "without the weather for it none is strong")
	assert_almost_eq(Weather.wind_of(Weather.FAIR, 0.3), 0.3, 0.0001)


## Each day of a year, by when it begins and what falls: the rest have only ordinary weather everywhere (#388).
func test_about_one_day_in_five_has_magical_weather() -> void:
	var data := Weather.read()
	for random_seed in 6:
		var count := {"": 0}
		for day in range(1, 366):
			var magic := Weather.magic_on(random_seed, day)
			var kind: String = magic.get("id", "")
			count[kind] = count.get(kind, 0) + 1
			# What the clock gives, looked at every quarter of an hour, agrees with it.
			var fell := {}
			for i in 96:
				var now := Weather.magic_at(random_seed, day * 24.0 + i / 4.0)
				if now[1] > 0.0:
					fell[now[0]] = maxf(fell.get(now[0], 0.0), now[1])
			assert_eq(fell.keys(), [kind] if kind != "" else [], "day %d" % day)
			if kind != "":
				assert_gt(fell[kind], 0.95, "it is whole for a while")
				assert_eq(Weather.magic_at(random_seed, day * 24.0)[1], 0.0, "and begins and ends on that day")
		assert_between(count[""] / 365.0, 0.75, 0.85, "days without any: %s" % count)
		for kind: Dictionary in data.magic.kinds:
			assert_gt(count.get(kind.id, 0), 0, kind.id)
			assert_true(Weather.MAGIC.has(kind.id) and Weather.KINDS.has(kind.id))
	assert_ne(range(1, 60).map(func(day: int) -> String: return Weather.magic_on(1, day).get("id", "")),
			range(1, 60).map(func(day: int) -> String: return Weather.magic_on(2, day).get("id", "")), "another game has it on other days")


func test_each_magical_kind_falls_only_where_its_data_allow() -> void:
	var places := {
		"woods": [Vector3(-1500, 200, -2300), ["dust", "embers"]],  # The Elderwood, on the Elder Hills.
		"far_wood": [Vector3(500, 20, 5400), ["dust"]],  # The Southwood.
		"pass": [Vector3(-3512, 810, -4744), ["quiet"]],  # Between two summits of the Frostspine.
		"foot": [Vector3(-3512, 300, -4744), []],  # As high as its valleys.
		"other_mountains": [Vector3(4600, 800, -1000), []],  # The Ironback.
		"fields": [Vector3(2000, 70, 1200), []],
		"waste": [Vector3(4000, 70, 3700), []],
	}
	for place: String in places:
		var weather := _weather(3, places[place][0])
		assert_eq(weather.magic_here.keys(), places[place][1], place)
		var seen := {}
		for hour in HOURS_IN_YEAR:
			var kind := Weather.kind_of(weather._by_clock(hour))
			if Weather.MAGIC.has(kind):
				seen[kind] = true
		for kind: String in Weather.MAGIC:
			assert_eq(seen.has(kind), kind in places[place][1], "%s in %s over a year" % [kind, place])


## The first day after the first, in the game of [method _weather], with [param kind].
func _day_with_magic(kind: String) -> int:
	var day := 2
	while Weather.magic_on(7, day).get("id", "") != kind:
		day += 1
	return day


func test_dust_falls_lies_a_while_and_is_gone() -> void:
	var day := _day_with_magic("dust")
	var magic := Weather.magic_on(7, day)
	_set_clock(day * 24.0 + magic.from - 0.5)
	var weather := _weather(7, Vector3(500, 20, 5400))
	assert_eq([weather.now.dust, weather.settled, weather.dust_day()], [0.0, 0.0, -1])
	var most := 0.0
	var jump := 0.0
	var lay_after := false
	var ends: float = magic.from + 2.0 * magic.comes + magic.lasts
	for i in int(60.0 * (ends + magic.lies + 1.5 - magic.from)):
		var before := [weather.now.dust, weather.settled]
		_go_on(weather, 1.0 / 60.0)
		most = maxf(most, weather.settled)
		jump = maxf(jump, maxf(absf(weather.now.dust - before[0]), absf(weather.settled - before[1])))
		if weather.now.dust == 0.0 and weather.settled > 0.3:
			lay_after = true
		if i == 90:
			var loaded := _weather(7, Vector3(500, 20, 5400))
			assert_almost_eq(loaded.settled, weather.settled, 0.15, "a loaded game has as much of it")
			assert_eq(loaded.dust_day(), day)
	assert_gt(most, 0.95)
	assert_true(lay_after, "it lies on after it fell")
	assert_lt(jump, 0.06, "nothing jumps")
	assert_eq([weather.now.dust, weather.settled, weather.dust_day()], [0.0, 0.0, -1], "and then it is gone")
	assert_true(weather.dust_fell(day), "which the sun of the next morning asks")
	_set_clock(day * 24.0 + magic.from + magic.comes + 0.5 * magic.lasts)
	assert_eq(_weather(7, Vector3(4000, 70, 3700)).settled, 0.0, "in the desert there is none")


func test_magical_weather_can_be_set_anywhere() -> void:
	var weather := _weather(7, Vector3(4000, 70, 3700))
	for kind: String in Weather.MAGIC:
		assert_eq(weather.apply_command_line(["--weather=" + kind]), "")
		for i in 60:
			weather.update(1.0)
		assert_eq(weather.kind(), kind)
		assert_eq(weather.now[kind], 1.0)
		assert_eq(weather.settled, float(kind == "dust"), "only dust stays lying")
	assert_eq(weather.wind_in(0.5), 0.0, "in quiet snow nothing moves")
	var quiet := [weather.haze(0.0), weather.light_left().z]
	weather.fixed = "snow"
	weather.begin()
	assert_gt(quiet[0], 2.0 * weather.haze(0.0), "the distance is closed off")
	assert_gt(quiet[1], weather.light_left().z, "in a paler light than in ordinary snow")
	weather.fixed = "dust"
	weather.begin()
	assert_eq(weather.settled, 1.0, "there at once")
	assert_between(weather.wind_in(0.5), 0.01, 0.15, "calm")
	assert_eq(weather.now.rain, 0.0)
	weather.fixed = "embers"
	weather.begin()
	assert_between(weather.now.rain, 0.1, 0.3, "with a drizzle")
	assert_gt(weather.cover_in(0.0), 0.8, "out of clouds")


func test_the_words_for_it() -> void:
	var words := func(kind: String, cover: float) -> String: return Weather.words_for(Weather.FAIR.merged(Weather.KINDS[kind], true), cover)
	assert_eq(words.call("rain", 1.0), "rain")
	assert_eq(words.call("snow", 1.0), "snow")
	assert_eq(words.call("storm", 1.0), "a storm, with hard rain")
	assert_eq(words.call("mist", 0.2), "thick mist")
	assert_eq(words.call("wind", 0.2), "a hard wind")
	assert_eq(words.call("clear", 0.1), "dry, with a clear sky")
	assert_string_contains(words.call("dust", 0.1), "dust fall")
	assert_string_contains(words.call("embers", 1.0), "ember rain")
	assert_string_contains(words.call("quiet", 1.0), "swallows every sound")
	assert_eq(Weather.words_for(Weather.FAIR.merged({"snow": 1.0, "storm": 1.0}, true), 1.0), "a snowstorm")
	assert_eq(Weather.words_for(Weather.FAIR.merged({"snow": 0.4, "rain": 0.3}, true), 1.0), "sleet")
	assert_eq(Weather.words_for(Weather.FAIR.merged({"rain": 0.2}, true), 1.0), "a drizzle")
