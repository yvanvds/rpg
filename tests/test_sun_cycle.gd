extends GutTest
## SunCycle: the sun follows the game clock across the sky, and the light
## dims at night, when the light comes from the moons, without touching the shared environment resource.

const ENV_SCENE := preload("res://scenes/env/world_environment.tscn")
const GameClockScript := preload("res://scripts/world/game_clock.gd")

## A day in whose evening both moons are full, and one with no moon up.
const BOTH_FULL := 38
const NO_MOON := 20


class HourOnly:
	extends Node
	var hour := 0.0


var _env: WorldEnvironment
var _sun: DirectionalLight3D
var _cycle: SunCycle
var _clock: Node


func before_each() -> void:
	_clock = GameClockScript.new()
	_clock.paused = true
	add_child_autofree(_clock)
	_env = ENV_SCENE.instantiate()
	add_child_autofree(_env)
	_sun = _env.get_node("Sun")
	_cycle = SunCycle.new()
	_cycle.clock = _clock
	_cycle.world_environment = _env
	add_child_autofree(_cycle)


func _at(day: int, hour: float) -> void:
	_clock.day = day
	_clock.set_time(hour)
	_cycle.update()


func _sky(parameter: StringName) -> Variant:
	return (_env.environment.sky.sky_material as ShaderMaterial).get_shader_parameter(parameter)


## How light the environment's own ambient colour is, in linear light.
func _ambient() -> float:
	return _env.environment.ambient_light_color.srgb_to_linear().get_luminance() * _env.environment.ambient_light_energy


## The direction the light comes from, at [param hour].
func _to_light(hour: float) -> Vector3:
	_clock.set_time(hour)
	_cycle.update()
	return _sun.global_basis.z


func test_the_sun_crosses_the_sky_from_east_to_west() -> void:
	var morning := _to_light(9.0)
	var midday := (_cycle.sunrise_hour + _cycle.sunset_hour) / 2.0
	var noon := _to_light(midday)
	var afternoon := _to_light(17.0)
	assert_gt(morning.x, 0.3, "in the morning the sun is in the east")
	assert_lt(afternoon.x, -0.3, "in the afternoon it is in the west")
	assert_gt(noon.z, 0.5, "at midday it is in the south")
	assert_gt(noon.y, morning.y, "highest at midday")
	assert_almost_eq(noon.y, sin(deg_to_rad(_cycle.max_elevation_deg)), 0.01)


func test_the_light_always_comes_from_above() -> void:
	for hour in range(0, 24):
		assert_gt(_to_light(hour + 0.5).y, 0.1, "lit from above at %d:30" % hour)


func test_the_light_changes_smoothly() -> void:
	var step := 0.05
	var hour := 0.0
	while hour < 24.0:
		assert_lt(absf(_cycle.daylight(hour + step) - _cycle.daylight(hour)), 0.1, "no jump at %.2f" % hour)
		hour += step


func test_night_is_darker_than_day() -> void:
	_at(38, 12.0)
	var day_energy := _sun.light_energy
	var day_ambient := _ambient()
	assert_almost_eq(day_energy, _cycle.day_energy, 0.001)
	for night in [BOTH_FULL, NO_MOON]:
		_at(night, 23.0)
		assert_lt(_sun.light_energy, day_energy * 0.5)
		assert_lt(_ambient(), day_ambient * 0.5, "the ambient light dims")
		assert_almost_eq(_env.environment.ambient_light_energy, 0.9, 0.001, "in its colour: its energy dims what mirrors the sky too")
	assert_eq(_cycle.daylight(12.0), 1.0)
	assert_eq(_cycle.daylight(1.0), 0.0)
	assert_between(_cycle.daylight(_cycle.sunrise_hour + 0.25), 0.01, 0.99, "dawn is in between")
	assert_between(_cycle.daylight(_cycle.sunset_hour - 0.25), 0.01, 0.99, "dusk is in between")
	assert_eq(_cycle.darkness(12.0), 0.0)
	assert_eq(_cycle.darkness(23.0), 1.0)
	assert_between(_cycle.darkness(20.7), 0.3, 0.95, "it still gets darker after sunset")


func test_the_sky_at_night_is_darker_than_at_dusk_and_has_the_moons() -> void:
	_at(BOTH_FULL, 20.0)
	var dusk := _cycle.light_from_above().get_luminance()
	assert_gt(_sky(&"dusk"), 0.5)
	_at(BOTH_FULL, 23.0)
	assert_lt(_cycle.light_from_above().get_luminance(), dusk * 0.7)
	assert_eq(_sky(&"night"), 1.0)
	assert_lt(_sky(&"dusk"), 0.01)
	for moon: int in Moons.ALL:
		assert_almost_eq(_sky(&"to_moon")[moon], Moons.direction(moon, BOTH_FULL, 23.0), Vector3.ONE * 0.001)
		assert_eq(_sky(&"moon_color")[moon], Moons.color(moon))
		assert_almost_eq(_sky(&"moon_lit")[moon], Moons.lit(moon, BOTH_FULL, 23.0), 0.001)
		assert_lt(_sky(&"moon_to_sun")[moon].dot(_sky(&"to_moon")[moon]), -0.9, "a full moon is lit from this side")
	var moonlit: float = _sky(&"night_horizon_color").get_luminance()
	_at(NO_MOON, 23.0)
	assert_lt(_sky(&"night_horizon_color").get_luminance(), moonlit, "and it is darker without a moon")


func test_the_light_comes_from_the_moon_that_gives_the_most() -> void:
	_at(BOTH_FULL + 1, 1.0)
	var both := _sun.light_energy
	assert_almost_eq(_sun.global_basis.z, Moons.direction(Moons.LARGE, BOTH_FULL + 1, 1.0), Vector3.ONE * 0.01)
	var small_full := 13
	assert_gt(_cycle.moon_energy(Moons.SMALL, small_full + 1, 2.0), 0.1)
	_at(small_full, 23.5)
	assert_lt(_cycle.moon_energy(Moons.SMALL, small_full, 23.5), _cycle.moon_energy(Moons.LARGE, small_full, 23.5))
	assert_gt(_sun.global_basis.z.dot(Moons.direction(Moons.LARGE, small_full, 23.5)), 0.99, "the large one, nearly full")
	# The large one is new, and the small one is full.
	small_full = 33
	_at(small_full, 23.5)
	assert_gt(_sun.global_basis.z.dot(Moons.direction(Moons.SMALL, small_full, 23.5)), 0.99, "now the small one")
	assert_lt(_sun.light_energy, both)
	var chosen := Moons.small_color
	for name: String in Moons.SMALL_COLORS:
		Moons.small_color = name
		_cycle.update()
		assert_gt(_likeness(_sun.light_color, Moons.SMALL_COLORS[name]),
				_likeness(_cycle.night_color, Moons.SMALL_COLORS[name]) + 0.03, "its light has some of its colour: %s" % name)
	Moons.small_color = chosen


## How alike two colours are but for their brightness: 1 when they are the same.
func _likeness(one: Color, other: Color) -> float:
	return Vector3(one.r, one.g, one.b).normalized().dot(Vector3(other.r, other.g, other.b).normalized())


## Nobody sees the one light turn from the sun to a moon, or from one moon to the other: it is out then.
func test_the_light_goes_over_without_a_jump() -> void:
	var step := 1.0 / 240.0
	for day: int in [1, 2, 6, 9, 13, 20, 33, 38]:
		_at(day, 12.0)
		var energy := _sun.light_energy
		var from := _sun.global_basis.z
		var ambient := _ambient()
		for i in int(24.0 / step):
			var hour := 12.0 + i * step
			_at(day + int(hour / 24.0), fmod(hour, 24.0))
			var turned := _sun.global_basis.z.angle_to(from) * minf(_sun.light_energy, energy)
			if turned > 0.02 or absf(_sun.light_energy - energy) > 0.05 or absf(_ambient() - ambient) > 0.02:
				fail_test("a jump on day %d at %.3f: turned %.3f, %.3f to %.3f" % [day, fmod(hour, 24.0), turned, energy, _sun.light_energy])
				return
			energy = _sun.light_energy
			from = _sun.global_basis.z
			ambient = _ambient()
	pass_test("eight nights without a jump")


## A clock that has no days is always on the first.
func test_a_clock_without_days_is_enough() -> void:
	var hours: Node = autofree(HourOnly.new())
	_cycle.clock = hours
	hours.hour = 23.0
	_cycle.update()
	assert_almost_eq(_sky(&"to_moon")[0], Moons.direction(Moons.LARGE, 1, 23.0), Vector3.ONE * 0.001)


## The lights that fill the shade under global illumination (#252) stand in
## for the ambient light, so they dim as it does.
func test_the_fill_lights_dim_with_the_ambient_light() -> void:
	var fill: DirectionalLight3D = _env.get_node("GiFill1")
	_at(NO_MOON, 12.0)
	var day_fill := fill.light_energy
	assert_gt(day_fill, 0.0)
	_at(NO_MOON, 23.0)
	assert_almost_eq(fill.light_energy, day_fill * _cycle.night_ambient * _cycle.night_fill, 0.001)
	assert_eq(fill.light_color, _cycle.night_ambient_color)
	_at(NO_MOON, 12.0)
	assert_almost_eq(fill.light_energy, day_fill, 0.001, "and come back by day")


func test_the_shared_environment_is_not_changed() -> void:
	var probe: WorldEnvironment = ENV_SCENE.instantiate()
	var shared := probe.environment
	probe.free()
	var ambient := shared.ambient_light_color
	assert_ne(_env.environment, shared, "the cycle works on a copy")
	_to_light(1.0)
	assert_eq(shared.ambient_light_color, ambient, "the scene's own environment keeps its light")
	assert_ne(shared.sky.sky_material.get_shader_parameter(&"night"), 1.0, "and its sky")


## A cycle with a sky of its own, which the test sets.
func _with_weather() -> SkyWeather:
	var weather := SkyWeather.new()
	weather.clock = _clock
	add_child_autofree(weather)
	weather.set_process(false)
	weather.cover = 0.0
	weather.sun_strength = 0.0
	weather.remembers = 0.0
	var env: WorldEnvironment = ENV_SCENE.instantiate()
	add_child_autofree(env)
	_cycle = SunCycle.new()
	_cycle.clock = _clock
	_cycle.world_environment = env
	_cycle.weather = weather
	add_child_autofree(_cycle)
	_env = env
	_sun = env.get_node("Sun")
	return weather


func test_under_a_clear_sky_the_light_is_as_without_a_weather() -> void:
	var before := {}
	for hour: float in [7.0, 12.0, 19.0, 23.0]:
		_at(BOTH_FULL, hour)
		before[hour] = [_sun.light_energy, _sun.light_color, _env.environment.fog_light_color]
	_with_weather()
	for hour: float in before:
		_at(BOTH_FULL, hour)
		assert_almost_eq(_sun.light_energy, before[hour][0], 0.001, "at %s" % hour)
		assert_true(_sun.light_color.is_equal_approx(before[hour][1]))
		assert_true(_env.environment.fog_light_color.is_equal_approx(before[hour][2]))


func test_a_cloud_dims_the_sun_and_the_moon() -> void:
	var weather := _with_weather()
	for hour: float in [12.0, 23.0]:
		weather.cover = 0.0
		_at(BOTH_FULL, hour)
		var clear := _sun.light_energy
		weather.cover = 1.0
		_at(BOTH_FULL, hour)
		assert_between(_sun.light_energy, clear * CloudCover.LIGHT_LEFT * 0.99, clear * 0.7, "at %s" % hour)
	# As the clouds go over, it changes with them, over some seconds.
	weather.cover = 0.5
	_at(BOTH_FULL, 12.0)
	var last := _sun.light_energy
	var least := last
	var most := last
	for i in 600:
		# 900 m in an hour on the clock: half a second of play in a fair wind.
		weather.drifted += Wind.WAY * 7.5
		_cycle.update()
		if absf(_sun.light_energy - last) > 0.2 * _cycle.day_energy:
			fail_test("a jump from %s to %s" % [last, _sun.light_energy])
			return
		last = _sun.light_energy
		least = minf(least, last)
		most = maxf(most, last)
	assert_almost_eq(most, _cycle.day_energy, 0.01, "at times one is in the sun")
	assert_lt(least, most * 0.5, "and at times in the shade")


func test_a_coloured_sun_colours_the_light_the_clouds_and_the_haze() -> void:
	var weather := _with_weather()
	_at(NO_MOON, 12.0)
	var plain := [_sun.light_color, _sky(&"cloud_light"), _env.environment.fog_light_color]
	for kind: String in SkyWeather.SUN_COLORS:
		weather.sun = kind
		weather.sun_strength = 1.0
		_at(NO_MOON, 12.0)
		var color: Color = SkyWeather.SUN_COLORS[kind]
		assert_gt(_likeness(_sun.light_color, color), 0.98, kind)
		assert_gt(_likeness(_sun.light_color, color), _likeness(plain[0], color))
		var light: Vector3 = _sky(&"cloud_light")
		var linear := color.srgb_to_linear()
		assert_gt(light.normalized().dot(Vector3(linear.r, linear.g, linear.b).normalized()), 0.95, "the clouds have it too")
		assert_ne(_env.environment.fog_light_color, plain[2], "and the haze")
		assert_eq(_sky(&"strange"), 1.0)
	weather.sun_strength = 0.0
	_at(NO_MOON, 12.0)
	assert_eq(_sun.light_color, plain[0], "and all is as it was")
	assert_eq(_sky(&"cloud_light"), plain[1])
