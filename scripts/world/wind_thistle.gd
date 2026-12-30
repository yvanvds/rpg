class_name WindThistle
extends RestPlant
## A weathervane thistle (#465): as high as a person, with a head that turns with the wind and a small bell of brass. Before it rains or snows it closes, and when it is closed the bell rings: who hears or sees
## that has time to look for a roof. It opens again when it is over.
##
## It goes by the [Wind] and the [Weather] that are in the tree: it knows what the weather does [constant AHEAD] hours from now ([method Weather.ahead]), or it goes by [member feels] when that is set.
## The game has no sound yet; [signal rang] is for when it has.

## Its bell began to ring: it will rain.
signal rang
## It closes, or opens.
signal turned(closing: bool)

const BEGINS := "wind_thistle_"
## How many hours of the game before the rain it closes; an hour is a minute.
const AHEAD := 0.65
## How much of it has to come before it feels it.
const FEELS := 0.04
## What it closes for.
const FROM: Array[String] = ["rain", "snow", "embers"]
## Seconds that it takes to close and to open, and that it waits after it is over: each its own.
const CLOSES_IN := 4.2
const OPENS_IN := 11.0
const WAITS := Vector2(12.0, 40.0)
## How far its head leans over, in degrees: when there is no wind, and in a storm. Closed it holds itself up.
const LEANS := Vector2(16.0, 74.0)
const LEANS_CLOSED := 0.45
## How many degrees it turns to and fro without wind, and in a strong one.
const WANDERS := Vector2(150.0, 9.0)
## How fast the bell swings, in turns of a circle in a second, how fast it comes to rest, and how far it goes when it rings, in degrees.
const SWINGS := 1.25
const RESTS := 0.22
const RINGS := 38.0
## The longest step of the swing, in seconds: with a longer one it would swing ever farther.
const STEP := 0.034

## How sure it is that it will rain, 0 to 1, in place of what the [Weather] says; below 0 that counts.
var feels := -1.0
## How far it is closed, 0 to 1.
var closed := 0.0
## How far the bell swings now, in radians.
var swing := 0.0

var _head: Node3D
var _bell: Node3D
var _wants := false
var _began := false
var _until := 0.0
var _waits := 20.0
var _time := 0.0
var _turn := 0.0
var _speed := 0.0
var _rings := 0.0
var _until_knock := 0.0


func _begin(_how: Dictionary) -> void:
	_head = _part("Head")
	_bell = _part("Bell")
	_waits = _chance.randf_range(WAITS.x, WAITS.y)
	_time = _chance.randf() * 100.0


## Whether it will rain or snow, or does so already.
func feels_rain() -> bool:
	if feels >= 0.0:
		return feels > FEELS
	var weather := get_tree().get_first_node_in_group(Weather.GROUP) as Weather
	if weather == null:
		return false
	var comes := weather.ahead(AHEAD)
	return FROM.any(func(part: String) -> bool: return weather.now[part] > FEELS or comes[part] > FEELS)


## Whether the bell rings.
func is_ringing() -> bool:
	return _rings > 0.0


func _process(delta: float) -> void:
	_time += delta
	var wants := feels_rain()
	if not _began:
		# As it is when one comes there.
		_began = true
		_wants = wants
		closed = float(wants)
		_show()
	elif wants != _wants:
		_wants = wants
		_until = 0.0 if wants else _waits
		if wants:
			turned.emit(true)
	if _until > 0.0:
		_until -= delta
		if _until <= 0.0:
			turned.emit(false)
	elif closed != float(_wants):
		closed = move_toward(closed, float(_wants), delta / (CLOSES_IN if _wants else OPENS_IN))
		_show()
		if closed == 1.0:
			_rings = 9.0
			rang.emit()
	if _is_seen():
		_go_with_wind(delta)


func _show() -> void:
	for part: MeshInstance3D in _head.get_children():
		part.set_blend_shape_value(0, smoothstep(0.0, 1.0, closed))


func _go_with_wind(delta: float) -> void:
	var wind := get_tree().get_first_node_in_group(Wind.GROUP) as Wind
	var strength := wind.strength if wind != null else 0.2
	# Without wind it looks about; in a strong one it points the way that goes, and shakes.
	var to_and_fro := sin(_time * 0.31) * 0.6 + sin(_time * 0.17 + 1.7) * 0.4
	var turn := deg_to_rad(lerpf(WANDERS.x, WANDERS.y, smoothstep(0.03, 0.4, strength)) * to_and_fro) + 0.09 * strength * sin(_time * 5.3)
	_turn = lerp_angle(_turn, turn, 1.0 - exp(-1.6 * delta))
	var gust := 0.5 + 0.5 * sin(_time * 1.1 + 0.7 * sin(_time * 0.53))
	var lean := deg_to_rad(lerpf(LEANS.x, LEANS.y, smoothstep(0.0, 0.9, strength * lerpf(0.75, 1.2, gust)))) * lerpf(1.0, LEANS_CLOSED, closed)
	var way := Vector3(Wind.WAY.x, 0.0, Wind.WAY.y).rotated(Vector3.UP, _turn)
	var axis := (global_basis.orthonormalized().inverse() * Vector3.UP.cross(way)).normalized()
	_head.basis = Basis(axis, lean)
	# The bell is a pendulum, that the closing head pulls at each time it swings back.
	_rings = maxf(_rings - delta, 0.0)
	_until_knock -= delta
	var turns := TAU * SWINGS
	if _rings > 0.0 and Vector2(swing, _speed / turns).length() < deg_to_rad(RINGS):
		_speed += 9.0 * signf(_speed if _speed != 0.0 else 1.0) * minf(delta, STEP)
	elif _until_knock <= 0.0:
		_until_knock = _chance.randf_range(0.5, 1.6)
		_speed += 0.55 * strength * strength * _chance.randf_range(-1.0, 1.0)
	var steps := ceili(delta / STEP)
	for step in steps:
		_speed += -turns * turns * swing * delta / steps
		_speed *= exp(-RESTS * 2.0 * delta / steps)
		swing = clampf(swing + _speed * delta / steps, -1.2, 1.2)
	_bell.rotation = Vector3(0.3 * swing, 0.0, swing)
