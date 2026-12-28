class_name SunCycle
extends Node
## Lights the world by the GameClock (docs/design/day-and-night.md). The sun rises in the east at
## [member sunrise_hour], stands highest in the south halfway through the day and sets in the west at
## [member sunset_hour]. At night the two moons light it ([Moons]): the light comes from the one that
## gives the most, in the colour of all that is up, and without any there is a little light of the
## stars. The sky, fog, ambient light and the fill lights of global illumination go along.
##
## There is one light with shadows, the scene's "Sun". Where another one becomes the strongest it goes
## out and comes back from there, and nobody sees it turn.
##
## With a [member weather] it paints the clouds too (#386; docs/design/sky-and-weather.md), and gives the sun the colour of the
## day. The light then is what the clouds over the camera leave of it; the ground and the grass work out from that what comes to
## them (scenes/shaders/cloud_cover.gdshaderinc).
##
## Works on a WorldEnvironment like scenes/env/world_environment.tscn (with
## its "Sun" DirectionalLight3D). Its Environment and its sky are copied first, so the
## shared resources are never changed.

## The group of these nodes, for GraphicsApplier.
const GROUP := &"sun_cycle"
## The player's graphics setting "clouds" -> the places along a line of sight, and from each towards the light, at which the clouds
## are looked at, and whether at half the resolution and not at a quarter.
const CLOUDS := {
	"low": {"steps": 36, "light": 2, "fine": false},
	"medium": {"steps": 32, "light": 3, "fine": true},
	"high": {"steps": 48, "light": 4, "fine": true},
	"ultra": {"steps": 72, "light": 5, "fine": true},
}
const SKY_SHADER := preload("res://scenes/env/sky.gdshader")
## The sine of the sun's height at which it is as dark as it gets, and at which it is day.
const DARK_AT := -0.35
const DAY_AT := 0.15
## Where the light of the stars comes from.
const STARS_FROM := Vector3(0.25, 0.94, 0.23)
## The colour of the light that magical weather has of its own, in linear light, and how much of it there is from all round and in the haze, by day
## and at night.
const MAGIC_LIGHT := {
	"dust": {"color": Color(1.0, 0.8, 0.35), "round": Vector2(0.02, 0.055), "haze": Vector2(0.03, 0.012)},
	"embers": {"color": Color(1.0, 0.34, 0.1), "round": Vector2(0.06, 0.06), "haze": Vector2(0.1, 0.02)},
}
## So little light of the "Sun" is always left: the painterly shaders fill the shade while SDFGI is on
## only where there is some (painterly_gi_fill()).
const LEAST_ENERGY := 0.004
## The pole that the stars turn round, over the north, square to the sun's way.
const POLE := Vector3(0.0, 0.574, -0.819)

## The WorldEnvironment holding the sun.
@export var world_environment: WorldEnvironment
## When the sun rises and sets, in hours.
@export var sunrise_hour := 6.0
@export var sunset_hour := 20.0
## The sun's highest elevation, at midday, in degrees.
@export_range(10.0, 90.0) var max_elevation_deg := 55.0
@export var day_energy := 1.1
@export var day_color := Color(1, 0.94, 0.84)
@export var dusk_color := Color(1, 0.62, 0.38)

@export_group("Night")
## The light of the large moon when it is full and high, of the small one, and of the stars.
@export var large_moon_energy := 0.3
@export var small_moon_energy := 0.16
@export var starlight_energy := 0.06
## The colour of the night's light, and how much of a moon's own colour is in the light that it gives.
@export var night_color := Color(0.6, 0.72, 1.0)
@export_range(0.0, 1.0) var moon_tint := 0.55
## Ambient light at night as a fraction of the day's, with the large moon full and with no moon, its colour,
## and how much of it is the sky's own: that is too dark to see the land by.
@export_range(0.0, 1.0) var moonlit_ambient := 0.4
@export_range(0.0, 1.0) var night_ambient := 0.32
@export var night_ambient_color := Color(0.44, 0.6, 1.0)
@export_range(0.0, 1.0) var night_sky_contribution := 0.2
## How many times as much of the fill lights is left as of the ambient light, whose place they take while
## SDFGI is on: that finds almost no light in the sky at night.
@export var night_fill := 3.0
## How much colour is left at night, as a fraction of the day's: by so little light one sees less of it.
@export_range(0.0, 1.0) var night_saturation := 0.78
## The sky at night with the large moon full, overhead and at the horizon, where the fog has its colour
## too; and how light it still is with no moon.
@export var night_top_color := Color(0.05, 0.085, 0.2)
@export var night_horizon_color := Color(0.15, 0.21, 0.36)
@export_range(0.0, 1.0) var moonless_sky := 0.6

## The GameClock (or a stand-in with an "hour" property, and a "day" if it is not always the first).
var clock: Node

## What the sky does; without one there are no clouds.
var weather: SkyWeather
## What the weather takes of the light; without one nothing.
var now: Weather
## A key of [constant CLOUDS].
var clouds := "medium"

## How much of the fill lights is left: they shine through a roof, so less for who is under one ([Caves]).
var fill_share := 1.0

## How far the day has begun, 0 to 1, as the shaders have it now: for what else goes by it, such as [WonderField].
static var shown_twilight := 0.0

var _sun: DirectionalLight3D
var _environment: Environment
var _sky: ShaderMaterial
## The lights that fill the shade under global illumination -> their energy and
## colour by day.
var _fill_lights: Dictionary[DirectionalLight3D, Dictionary] = {}
var _cloud_map: ImageTexture
var _day_ambient_color := Color.WHITE
var _day_contribution := 1.0
var _day_saturation := 1.0
var _day_fog := 1.0
var _day_fog_color := Color.WHITE


func _init() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	if clock == null:
		clock = get_node_or_null("/root/GameClock")
	if world_environment == null:
		return
	_sun = world_environment.get_node_or_null("Sun") as DirectionalLight3D
	if _sun != null:
		# It goes on in each frame, and not with the physics (#354).
		_sun.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for node in world_environment.get_children():
		var fill := node as DirectionalLight3D
		if fill != null and fill.is_in_group(GraphicsApplier.FILL_LIGHT_GROUP):
			_fill_lights[fill] = {"energy": fill.light_energy, "color": fill.light_color}
	if world_environment.environment != null:
		_environment = world_environment.environment.duplicate()
		var material := _environment.sky.sky_material as ShaderMaterial if _environment.sky != null else null
		if material != null and material.shader == SKY_SHADER:
			_sky = material.duplicate()
			_environment.sky = _environment.sky.duplicate()
			_environment.sky.sky_material = _sky
		world_environment.environment = _environment
		_day_ambient_color = _environment.ambient_light_color
		_day_contribution = _environment.ambient_light_sky_contribution
		_day_saturation = _environment.adjustment_saturation
		_day_fog = _environment.fog_light_energy
		_day_fog_color = _environment.fog_light_color
	if weather != null and _sky != null:
		_put_up_clouds()
	update()


func _exit_tree() -> void:
	show_twilight(0.0)
	RenderingServer.global_shader_parameter_set(&"cloud_state", Vector4(0.0, 0.0, 0.0, 1.0))


func _process(_delta: float) -> void:
	update()


## Tells the shaders, and [member shown_twilight], how far the day has begun, 0 to 1.
static func show_twilight(share: float) -> void:
	shown_twilight = share
	RenderingServer.global_shader_parameter_set(&"twilight", share)


## Puts the sun and the moons where the clock says.
func update() -> void:
	if clock == null or _sun == null:
		return
	var hour: float = clock.hour
	var day := _day()
	var to_sun := sun_direction(hour)
	var dark := darkness(hour)
	var sun_color := day_color.lerp(dusk_color, clampf(1.0 - to_sun.y / 0.5, 0.0, 1.0))
	var strange := weather.sun_strength if weather != null else 0.0
	if strange > 0.0:
		sun_color = sun_color.lerp(weather.sun_color(), 0.85 * strange)

	# All that gives light now: [energy, where it comes from, colour]. Light from below the horizon would
	# light the ground from beneath: near sunrise and sunset it stays a little above it.
	var lights := [[day_energy * daylight(hour), _lift(to_sun, 8.0), sun_color],
			[starlight_energy * dark, STARS_FROM.normalized(), night_color]]
	var moonlight := 0.0
	for moon: int in Moons.ALL:
		var energy := moon_energy(moon, day, hour) * dark
		moonlight += energy / large_moon_energy
		lights.append([energy, _lift(Moons.direction(moon, day, hour), 10.0), night_color.lerp(Moons.color(moon), moon_tint)])
	moonlight = clampf(moonlight, 0.0, 1.0)
	var strongest := _strongest(lights)
	var through := now.light_left() if is_instance_valid(now) else Vector3.ONE
	var left := _light_through_clouds(strongest)
	_shine(strongest, left * through.x)
	show_twilight(1.0 - dark)

	var ambient := lerpf(1.0, lerpf(night_ambient, moonlit_ambient, moonlight), dark) * through.y
	for fill in _fill_lights:
		fill.light_energy = _fill_lights[fill].energy * ambient * lerpf(1.0, night_fill, pow(dark, 3.0)) * fill_share
		fill.light_color = _fill_lights[fill].color.lerp(night_ambient_color, dark)
	if _environment == null:
		return
	var moonlit := lerpf(moonless_sky, 1.0, moonlight)
	var horizon := _dimmed(night_horizon_color, moonlit)
	# In its colour, and not in its energy: what mirrors the sky is dimmed by that too, and the sky is dark already.
	_environment.ambient_light_color = _dimmed(_day_ambient_color.lerp(night_ambient_color, dark), ambient)
	_environment.ambient_light_sky_contribution = lerpf(_day_contribution, night_sky_contribution, dark)
	_environment.adjustment_saturation = _day_saturation * lerpf(1.0, night_saturation, dark)
	_environment.fog_light_color = _dimmed(_day_fog_color, _day_fog).lerp(horizon, dark)
	_environment.fog_light_energy = 1.0
	if _sky != null:
		_paint_sky(day, hour, to_sun, sun_color, dark, _dimmed(night_top_color, moonlit), horizon)
		if weather != null:
			_paint_clouds(to_sun, sun_color, lights, horizon, dark, through.z)
	if is_instance_valid(now):
		_tint_by_magic(dark)


## Magic dust and sparks in the air give a little light of their own, which one sees at night, and colour the haze.
func _tint_by_magic(dark: float) -> void:
	for kind: String in MAGIC_LIGHT:
		var much: float = now.now[kind]
		if much > 0.0:
			var magic: Dictionary = MAGIC_LIGHT[kind]
			var glow: Color = magic.color * much
			_environment.ambient_light_color = _with_light(_environment.ambient_light_color, glow * lerpf(magic.round.x, magic.round.y, dark))
			_environment.fog_light_color = _with_light(_environment.fog_light_color, glow * lerpf(magic.haze.x, magic.haze.y, dark))
			if kind == "embers" and weather != null and _sky != null:
				# The clouds that they come from glow a little beneath.
				var round_them: Vector3 = _sky.get_shader_parameter(&"cloud_sky")
				_sky.set_shader_parameter(&"cloud_sky", round_them + Vector3(glow.r, glow.g, glow.b) * lerpf(0.2, 0.05, dark))


func _put_up_clouds() -> void:
	_cloud_map = ImageTexture.create_from_image(CloudCover.map())
	RenderingServer.global_shader_parameter_set(&"cloud_map", _cloud_map)
	_sky.set_shader_parameter(&"billows", load(CloudCover.BILLOWS))
	var land := weather.cleared_land()
	_sky.set_shader_parameter(&"cleared", ImageTexture.create_from_image(land[0]))
	_sky.set_shader_parameter(&"cleared_at", Vector4(land[1].position.x, land[1].position.y, land[1].size.x, land[1].size.y))


## The strongest of [param lights], with its energy, where it comes from, and the colour of all of them. It is the weaker the less
## that one leads, so that it is out when another one takes over.
func _strongest(lights: Array) -> Array:
	var first: Array = lights[0]
	var second := 0.0
	var all := 0.0
	var color := Color.BLACK
	for light: Array in lights:
		all += light[0]
		color += light[2] * light[0]
		if light[0] > first[0]:
			second = first[0]
			first = light
		elif light != first:
			second = maxf(second, light[0])
	var lead := smoothstep(0.0, 1.0, (first[0] - second) / (0.5 * first[0])) if first[0] > 0.0 else 0.0
	return [first[0] * lead, first[1], Color(color / all, 1.0) if all > 0.0 else night_color]


## Has the one light be [param light], of which the clouds leave this [param share].
func _shine(light: Array, share: float) -> void:
	var from: Vector3 = light[1]
	_sun.global_basis = Basis.looking_at(-from, Vector3.UP if absf(from.y) < 0.999 else Vector3.FORWARD)
	_sun.light_color = light[2]
	_sun.light_energy = maxf(light[0] * share, LEAST_ENERGY)


## The share of [param light] that comes through the clouds to the camera. It tells the shaders of what is far away.
func _light_through_clouds(light: Array) -> float:
	if weather == null:
		return 1.0
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var at := camera.global_position if camera != null else Vector3.ZERO
	var share := CloudCover.light_at(at, light[1], weather.cover, weather.drifted)
	RenderingServer.global_shader_parameter_set(&"cloud_state", Vector4(weather.drifted.x, weather.drifted.y, weather.cover, 1.0 / share))
	RenderingServer.global_shader_parameter_set(&"cloud_way", light[1])
	return share


## The clouds have the light of the sun longer than the land, from below the horizon too, and then that of the moons. In bad weather
## only this [param share] of the light is left in them.
func _paint_clouds(to_sun: Vector3, sun_color: Color, lights: Array, horizon: Color, dark: float, share: float) -> void:
	var red := Color(1.0, 0.36, 0.2)
	var late := sun_color.lerp(red, 1.0 - smoothstep(-0.1, 0.12, to_sun.y))
	var high := lights.duplicate()
	high[0] = [day_energy * smoothstep(-0.16, 0.05, to_sun.y), to_sun, late]
	var light := _strongest(high)
	var shine: Color = light[2].srgb_to_linear() * light[0] * share
	_sky.set_shader_parameter(&"cloud_from", light[1])
	_sky.set_shader_parameter(&"cloud_light", Vector3(shine.r, shine.g, shine.b))
	var by_day := _linear(&"sky_top_color").lerp(_linear(&"sky_horizon_color"), 0.55) * 0.62
	var by_night := horizon.srgb_to_linear() * 0.7
	var round_them := by_day.lerp(by_night, dark) * share
	_sky.set_shader_parameter(&"cloud_sky", Vector3(round_them.r, round_them.g, round_them.b))
	var quality: Dictionary = CLOUDS[clouds]
	_sky.set_shader_parameter(&"cloud_steps", quality.steps)
	_sky.set_shader_parameter(&"cloud_light_steps", quality.light)
	_sky.set_shader_parameter(&"cloud_fine", quality.fine)
	_sky.set_shader_parameter(&"remembers", weather.remembers)
	_sky.set_shader_parameter(&"strange", weather.sun_strength)
	# In the haze under a closed sky there is no colour.
	var closed := smoothstep(0.55, 1.0, weather.cover)
	var fog := _environment.fog_light_color.srgb_to_linear()
	_environment.fog_light_color = _dimmed(Color(fog.lerp(Color.WHITE * fog.get_luminance() * 0.8, 0.7 * closed), 1.0).linear_to_srgb()
			* Color.WHITE.lerp(sun_color, 0.35 * weather.sun_strength * (1.0 - dark)), share)


func _paint_sky(day: int, hour: float, to_sun: Vector3, sun_color: Color, dark: float, top: Color, horizon: Color) -> void:
	_sky.set_shader_parameter(&"to_sun", to_sun)
	var shine := sun_color.srgb_to_linear() * day_energy
	_sky.set_shader_parameter(&"sun_light", Vector3(shine.r, shine.g, shine.b))
	_sky.set_shader_parameter(&"dusk", exp(-pow((to_sun.y + 0.05) / 0.12, 2.0)))
	_sky.set_shader_parameter(&"night", dark)
	_sky.set_shader_parameter(&"night_top_color", top)
	_sky.set_shader_parameter(&"night_horizon_color", horizon)
	# A little more than once round each day.
	_sky.set_shader_parameter(&"to_stars", Basis(POLE.normalized(), fposmod((day + hour / 24.0) * 1.01, 1.0) * TAU))
	var ways := PackedVector3Array()
	var suns := PackedVector3Array()
	var colors := PackedColorArray()
	var parts := Vector2.ZERO
	for moon: int in Moons.ALL:
		var way := Moons.direction(moon, day, hour)
		ways.append(way)
		suns.append(_from_moon_to_sun(way, to_sun, Moons.phase(moon, day, hour)))
		colors.append(Moons.color(moon))
		parts[moon] = Moons.lit(moon, day, hour)
	_sky.set_shader_parameter(&"to_moon", ways)
	_sky.set_shader_parameter(&"moon_to_sun", suns)
	_sky.set_shader_parameter(&"moon_color", colors)
	_sky.set_shader_parameter(&"moon_lit", parts)


## Unit vector from the ground towards the sun at [param hour]; below the
## horizon (y < 0) at night.
func sun_direction(hour: float) -> Vector3:
	# 0 at sunrise (east, +X), PI/2 at midday (south, +Z), PI at sunset
	# (west), and on round below the horizon through the night.
	var day_length := sunset_hour - sunrise_hour
	var since_sunrise := TimeOfDay.wrap_hour(hour - sunrise_hour)
	var t := since_sunrise / day_length * PI
	if since_sunrise > day_length:
		t = PI + (since_sunrise - day_length) / (24.0 - day_length) * PI
	var elevation := asin(sin(t) * sin(deg_to_rad(max_elevation_deg)))
	return Vector3(cos(t), 0.0, sin(t)) * cos(elevation) + Vector3.UP * sin(elevation)


## The light that [param moon] gives on a dark night: the more the fuller it is, and little while it is low.
func moon_energy(moon: int, day: int, hour: float) -> float:
	var whole := large_moon_energy if moon == Moons.LARGE else small_moon_energy
	return whole * pow(Moons.lit(moon, day, hour), 1.5) * smoothstep(0.0, 0.3, Moons.direction(moon, day, hour).y)


## How much daylight there is at [param hour], from 0 (night) to 1 (day),
## ramping up over the first hour or so after sunrise and down before sunset.
func daylight(hour: float) -> float:
	return smoothstep(-0.1, 0.15, sun_direction(hour).y)


## How dark the sky is at [param hour], from 0 (day) to 1 (night): it still gets darker for a
## while after the sun's last light is gone.
func darkness(hour: float) -> float:
	return 1.0 - smoothstep(DARK_AT, DAY_AT, sun_direction(hour).y)


## The light that falls on level ground from all round, without the sun and the moons: the ambient light and
## the sky's own, which is nearly that overhead. For what does not get it from the environment
## (Continent._renew_sky_for_water()).
func light_from_above() -> Color:
	if _environment == null or _sky == null:
		return Color.BLACK
	var top := _linear(&"sky_top_color").lerp(_linear(&"night_top_color"), _sky.get_shader_parameter(&"night"))
	var light := _environment.ambient_light_color.srgb_to_linear().lerp(top, _environment.ambient_light_sky_contribution)
	return _dimmed(light.linear_to_srgb(), _environment.ambient_light_energy)


## The light that is in the air, which the haze has and what falls through it, in linear light.
func light_in_air() -> Color:
	return _environment.fog_light_color.srgb_to_linear() * _environment.fog_light_energy if _environment != null else Color.BLACK


func _linear(color: StringName) -> Color:
	return (_sky.get_shader_parameter(color) as Color).srgb_to_linear()


func _day() -> int:
	var day: Variant = clock.get(&"day")
	return day if day is int else 1


## Where the sun is as seen from a moon that is [param way] from here, so that as much of it is lit as its
## [param phase] says, on the side of the sun.
static func _from_moon_to_sun(way: Vector3, to_sun: Vector3, phase: float) -> Vector3:
	var aside := to_sun - way * to_sun.dot(way)
	aside = aside.normalized() if aside.length_squared() > 1e-6 else way.cross(Vector3.UP).normalized()
	return way * cos(phase * TAU) + aside * absf(sin(phase * TAU))


## [param color] with [param share] of its light.
static func _dimmed(color: Color, share: float) -> Color:
	var linear := color.srgb_to_linear() * share
	linear.a = 1.0
	return linear.linear_to_srgb()


## [param color] with [param light], in linear light, added.
static func _with_light(color: Color, light: Color) -> Color:
	var linear := color.srgb_to_linear() + light
	linear.a = 1.0
	return linear.linear_to_srgb()


## [param direction] raised to at least [param min_elevation_deg] above the
## horizon, keeping its compass heading.
static func _lift(direction: Vector3, min_elevation_deg: float) -> Vector3:
	var elevation := maxf(asin(clampf(direction.y, -1.0, 1.0)), deg_to_rad(min_elevation_deg))
	var heading := Vector3(direction.x, 0.0, direction.z).normalized()
	return heading * cos(elevation) + Vector3.UP * sin(elevation)
