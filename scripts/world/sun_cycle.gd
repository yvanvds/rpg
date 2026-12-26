class_name SunCycle
extends Node
## Moves the sun with the GameClock: it rises in the east at
## [member sunrise_hour], stands highest in the south halfway through the day
## and sets in the west at [member sunset_hour]. At night a
## dim, cool moonlight stands in for it, and the sky, fog, ambient light and
## the fill lights of global illumination dim.
##
## Works on a WorldEnvironment like scenes/env/world_environment.tscn (with
## its "Sun" DirectionalLight3D). Its Environment is copied first, so the
## shared resource is never changed.

## The WorldEnvironment holding the sun.
@export var world_environment: WorldEnvironment
## When the sun rises and sets, in hours.
@export var sunrise_hour := 6.0
@export var sunset_hour := 20.0
## The sun's highest elevation, at midday, in degrees.
@export_range(10.0, 90.0) var max_elevation_deg := 55.0
## The moon's highest elevation, at midnight, in degrees.
@export_range(10.0, 90.0) var moon_elevation_deg := 40.0
@export var day_energy := 1.1
@export var night_energy := 0.12
@export var day_color := Color(1, 0.94, 0.84)
@export var dusk_color := Color(1, 0.62, 0.38)
@export var night_color := Color(0.55, 0.65, 0.9)
## Ambient and sky light at night, as a fraction of the day's.
@export_range(0.0, 1.0) var night_ambient := 0.3

## The GameClock (or a stand-in with an "hour" property).
var clock: Node

var _sun: DirectionalLight3D
var _environment: Environment
## The lights that fill the shade under global illumination -> their energy
## by day.
var _fill_lights: Dictionary[DirectionalLight3D, float] = {}
var _day_ambient := 1.0
var _day_background := 1.0
var _day_fog := 1.0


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
			_fill_lights[fill] = fill.light_energy
	if world_environment.environment != null:
		_environment = world_environment.environment.duplicate()
		world_environment.environment = _environment
		_day_ambient = _environment.ambient_light_energy
		_day_background = _environment.background_energy_multiplier
		_day_fog = _environment.fog_light_energy
	update()


func _process(_delta: float) -> void:
	update()


## Puts the sun where the clock says.
func update() -> void:
	if clock == null or _sun == null:
		return
	var hour: float = clock.hour
	var light := daylight(hour)
	# Light from below the horizon would light the ground from beneath: near
	# sunrise and sunset the light stays a little above it.
	var to_light := _lift(sun_direction(hour), 8.0) if light > 0.0 else moon_direction(hour)
	_sun.global_basis = Basis.looking_at(-to_light, Vector3.UP if absf(to_light.y) < 0.999 else Vector3.FORWARD)
	var sun_height := sun_direction(hour).y
	var warm := clampf(1.0 - sun_height / 0.5, 0.0, 1.0)
	_sun.light_color = night_color.lerp(day_color.lerp(dusk_color, warm), light)
	_sun.light_energy = lerpf(night_energy, day_energy, light)
	var ambient := lerpf(night_ambient, 1.0, light)
	for fill in _fill_lights:
		fill.light_energy = _fill_lights[fill] * ambient
	if _environment != null:
		_environment.ambient_light_energy = _day_ambient * ambient
		_environment.background_energy_multiplier = _day_background * ambient
		_environment.fog_light_energy = _day_fog * ambient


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


## Unit vector towards the moonlight at night, which crosses the sky from
## east to west between sunset and sunrise.
func moon_direction(hour: float) -> Vector3:
	var t := TimeOfDay.wrap_hour(hour - sunset_hour) / (24.0 - sunset_hour + sunrise_hour) * PI
	var elevation := asin(sin(t) * sin(deg_to_rad(moon_elevation_deg)))
	return _lift(Vector3(cos(t), 0.0, sin(t)) * cos(elevation) + Vector3.UP * sin(elevation), 10.0)


## How much daylight there is at [param hour], from 0 (night) to 1 (day),
## ramping up over the first hour or so after sunrise and down before sunset.
func daylight(hour: float) -> float:
	return smoothstep(-0.1, 0.15, sun_direction(hour).y)


## [param direction] raised to at least [param min_elevation_deg] above the
## horizon, keeping its compass heading.
static func _lift(direction: Vector3, min_elevation_deg: float) -> Vector3:
	var elevation := maxf(asin(clampf(direction.y, -1.0, 1.0)), deg_to_rad(min_elevation_deg))
	var heading := Vector3(direction.x, 0.0, direction.z).normalized()
	return heading * cos(elevation) + Vector3.UP * sin(elevation)
