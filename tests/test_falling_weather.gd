extends GutTest
## What falls out of the sky (FallingWeather, OpenSky; #387, #388): rain, snow and the magical kinds as the weather has them, and none of it under a roof or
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


func test_dust_falls_alone_and_lights_things_at_night() -> void:
	_weather.now.dust = 1.0
	await wait_physics_frames(60)
	assert_true(_is_shown("dust"))
	for other: String in Weather.FALLS:
		if other != "dust":
			assert_false(_falling.parts_of(other).near.visible, other)
	var lights := _falling.find_children("*", "OmniLight3D", true, false)
	assert_eq(lights.size(), FallingWeather.QUALITY.medium.lights)
	assert_false(lights.any(func(light: OmniLight3D) -> bool: return light.visible), "by day one wouldn't see them")
	# A stand-in for the night, which is not in the tree and so has no light.
	_falling.sun_cycle = autofree(SunCycle.new())
	await wait_process_frames(3)
	assert_true(lights.all(func(light: OmniLight3D) -> bool: return light.visible))
	for light: OmniLight3D in lights:
		assert_between(light.global_position.y, 0.0, 4.0, "on the way down to the ground")
	_weather.now.dust = 0.0
	await wait_process_frames(2)
	assert_false(lights.any(func(light: OmniLight3D) -> bool: return light.visible))


func _told(what: String, part: String, name_: StringName) -> Variant:
	return ((_falling.parts_of(what)[part] as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter(name_)


func test_ember_rain_is_a_fine_warm_drizzle_with_sparks_that_also_go_up() -> void:
	_weather.now.rain = 0.25
	await wait_process_frames(2)
	var rain: Vector2 = _told("rain", "near", &"size")
	var speed: float = _told("rain", "near", &"way").y
	_weather.now.merge(Weather.KINDS.embers, true)
	await wait_process_frames(2)
	assert_true(_is_shown("embers"))
	assert_true(_is_shown("rain"))
	assert_lt(_told("rain", "near", &"size").y, rain.y, "finer than rain")
	assert_gt(_told("rain", "near", &"way").y, speed, "and slower")
	var light: Vector3 = _told("rain", "near", &"light")
	assert_gt(light.x, 1.5 * light.z, "in a warm light")
	assert_gt(_told("embers", "near", &"rises"), 0.0)
	assert_lt(_told("embers", "near", &"way").y, 0.0)
	assert_gt(_told("embers", "near", &"way_up").y, 0.0)


func test_quiet_snow_hangs_evenly_in_the_air() -> void:
	_weather.now.quiet = 1.0
	_weather.now.snow = 0.5
	await wait_process_frames(3)
	var way: Vector3 = _told("quiet", "near", &"way")
	assert_eq(Vector2(way.x, way.z), Vector2.ZERO, "straight down")
	assert_gt(way.y, 0.2 * _told("snow", "near", &"way").y, "far slower than snow")
	assert_eq(_told("quiet", "near", &"fallen"), _told("quiet", "near", &"fallen_fast"), "all together")
	# Of the first 1,000, which are there in a thinner fall too, each eighth of the box has as many.
	var places: PackedVector3Array = _falling.parts_of("quiet").near.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var eighths := PackedInt32Array()
	eighths.resize(8)
	for i in 1000:
		var place := places[4 * i]
		eighths[int(place.x >= 0.5) + 2 * int(place.y >= 0.5) + 4 * int(place.z >= 0.5)] += 1
	for count in eighths:
		assert_between(count, 115, 135)


func test_a_better_quality_has_more_of_it() -> void:
	var before := 0
	for quality: String in FallingWeather.QUALITY:
		_falling.quality = quality
		var mesh: Mesh = _falling.parts_of("rain").near.mesh
		var count: int = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() / 4
		assert_eq(count, FallingWeather.QUALITY[quality].near)
		assert_gt(count, before)
		before = count
		for what: String in FallingWeather.LOOKS:
			var many: float = FallingWeather.LOOKS[what].get("many", 1.0)
			assert_eq((_falling.parts_of(what).near.mesh as Mesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() / 4,
					int(many * FallingWeather.QUALITY[quality].near), "%s goes by the setting too" % what)
		assert_eq(_falling.parts_of("rain").has("splashes"), quality != "low")
		assert_false(_falling.parts_of("snow").has("splashes"), "snow doesn't splash")
