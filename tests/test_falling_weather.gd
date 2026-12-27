extends GutTest
## What falls out of the sky (FallingWeather, OpenSky; #387): rain and snow as the weather has them, and none of it under a roof or
## below the water. How it looks is judged by eye, with tools/render_sky_look.gd.

var _camera: Camera3D
var _weather: Weather
var _falling: FallingWeather
var _player: CharacterBody3D


## A pond 1 m deep on the ground at z < 0.
class Pond extends WaterLevel:
	func at(place: Vector3) -> Water:
		if place.z >= 0.0:
			return null
		var here := Water.new()
		here.ground = 0.0
		here.level = 1.0
		here.surface = 1.0
		return here


func before_each() -> void:
	_camera = Camera3D.new()
	add_child_autofree(_camera)
	_camera.global_position = Vector3(0.5, 3.0, 4.5)
	_camera.make_current()
	_player = CharacterBody3D.new()
	_player.add_child(_box(Vector3(0.6, 1.8, 0.6)))
	add_child_autofree(_player)
	_player.global_position = Vector3(0.5, 0.95, 4.5)
	_solid(Vector3(0, -0.5, 0), Vector3(80, 1, 80))
	_weather = Weather.new()
	_weather.who = _player
	add_child_autofree(_weather)
	_weather.set_process(false)
	_weather.now = Weather.FAIR.duplicate()
	_falling = FallingWeather.new()
	_falling.weather = _weather
	add_child_autofree(_falling)
	var pond: Pond = add_child_autofree(Pond.new())
	_falling.begin(null, pond, _player)


func after_all() -> void:
	RenderingServer.global_shader_parameter_set(&"rain_state", Vector4.ZERO)


func _box(size: Vector3) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	return shape


func _solid(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.add_child(_box(size))
	add_child_autofree(body)
	body.global_position = at


func _is_shown(what: String) -> bool:
	return _falling.parts_of(what).values().all(func(part: MeshInstance3D) -> bool: return part.visible)


func test_each_thing_that_falls_has_a_look() -> void:
	assert_eq(FallingWeather.LOOKS.keys(), Weather.FALLS)
	for what: String in Weather.FALLS:
		assert_true(Weather.FAIR.has(what))
		for box: Vector3 in FallingWeather.LOOKS[what].box:
			for i in 3:
				assert_eq(fposmod(FallingWeather.FAR, box[i]), 0.0, "nothing jumps when it begins again")


func test_it_falls_as_the_weather_says_and_not_under_water() -> void:
	await wait_process_frames(2)
	assert_false(_falling.parts_of("rain").near.visible)
	_weather.now.rain = 0.6
	await wait_process_frames(2)
	assert_true(_is_shown("rain"))
	assert_false(_falling.parts_of("snow").near.visible)
	var near: ShaderMaterial = _falling.parts_of("rain").near.material_override
	assert_almost_eq(float(near.get_shader_parameter(&"amount")), 0.6, 0.001)
	_camera.global_position = Vector3(0.5, 0.5, -4.5)
	await wait_process_frames(2)
	assert_false(_falling.parts_of("rain").near.visible, "the camera is under water")
	_camera.global_position.y = 2.0
	await wait_process_frames(2)
	assert_true(_is_shown("rain"))


func test_it_comes_down_on_the_highest_that_there_is() -> void:
	_solid(Vector3(8, 4, 8), Vector3(4, 0.2, 4))
	_weather.now.rain = 1.0
	await wait_physics_frames(60)
	var tops := _falling.open_sky
	assert_almost_eq(tops.top_at(Vector3(4.5, 0, 4.5)), 0.0, 0.01, "the ground")
	assert_almost_eq(tops.top_at(Vector3(8.5, 0, 8.5)), 4.1, 0.01, "the roof")
	assert_almost_eq(tops.top_at(Vector3(0.5, 0, -6.5)), 1.0, 0.01, "the water, and not its bed")
	assert_almost_eq(tops.top_at(_player.global_position), 0.0, 0.01, "nobody is a roof")
	assert_eq(tops.top_at(Vector3(200, 0, 0)), OpenSky.NOTHING, "it hasn't looked there")
	assert_eq(_weather.rain_on(Vector3(8.5, 1.7, 8.5)), 0.0, "it is dry under the roof")
	assert_eq(_weather.rain_on(Vector3(8.5, 5.0, 8.5)), 1.0, "and not on it")
	assert_eq(_weather.rain_on(_player.global_position), 1.0)
	assert_eq(_weather.words(Vector3(8.5, 1.7, 8.5)), "")
	assert_eq(_weather.words(_player.global_position), "rain")


func test_a_better_quality_has_more_of_it() -> void:
	var before := 0
	for quality: String in FallingWeather.QUALITY:
		_falling.quality = quality
		var mesh: Mesh = _falling.parts_of("rain").near.mesh
		var count: int = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() / 4
		assert_eq(count, FallingWeather.QUALITY[quality].near)
		assert_gt(count, before)
		before = count
		assert_eq(_falling.parts_of("rain").has("splashes"), quality != "low")
		assert_false(_falling.parts_of("snow").has("splashes"), "snow doesn't splash")
