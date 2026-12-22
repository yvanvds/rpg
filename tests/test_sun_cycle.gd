extends GutTest
## SunCycle: the sun follows the game clock across the sky, and the light
## dims at night, without touching the shared environment resource.

const ENV_SCENE := preload("res://scenes/env/world_environment.tscn")
const GameClockScript := preload("res://scripts/world/game_clock.gd")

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
	_to_light(12.0)
	var day_energy := _sun.light_energy
	var day_ambient := _env.environment.ambient_light_energy
	_to_light(1.0)
	assert_almost_eq(_sun.light_energy, _cycle.night_energy, 0.001, "moonlight at night")
	assert_lt(_sun.light_energy, day_energy * 0.5)
	assert_lt(_env.environment.ambient_light_energy, day_ambient * 0.5, "the ambient light dims")
	assert_eq(_cycle.daylight(12.0), 1.0)
	assert_eq(_cycle.daylight(1.0), 0.0)
	assert_between(_cycle.daylight(_cycle.sunrise_hour + 0.25), 0.01, 0.99, "dawn is in between")
	assert_between(_cycle.daylight(_cycle.sunset_hour - 0.25), 0.01, 0.99, "dusk is in between")


## The lights that fill the shade under global illumination (#252) stand in
## for the ambient light, so they dim as it does.
func test_the_fill_lights_dim_with_the_ambient_light() -> void:
	var fill: DirectionalLight3D = _env.get_node("GiFill1")
	_to_light(12.0)
	var day_fill := fill.light_energy
	var day_ambient := _env.environment.ambient_light_energy
	assert_gt(day_fill, 0.0)
	_to_light(1.0)
	assert_almost_eq(fill.light_energy / day_fill, _env.environment.ambient_light_energy / day_ambient, 0.001)
	assert_lt(fill.light_energy, day_fill * 0.5)
	_to_light(12.0)
	assert_almost_eq(fill.light_energy, day_fill, 0.001, "and come back by day")


func test_the_shared_environment_is_not_changed() -> void:
	var probe: WorldEnvironment = ENV_SCENE.instantiate()
	var shared := probe.environment
	probe.free()
	var ambient := shared.ambient_light_energy
	assert_ne(_env.environment, shared, "the cycle works on a copy")
	_to_light(1.0)
	assert_eq(shared.ambient_light_energy, ambient, "the scene's own environment keeps its light")
