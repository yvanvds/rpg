class_name KettleGourd
extends RestPlant
## A kettle gourd (#465): a large gourd that a tinkerer hung in a frame of brass over a bowl of ember crystals, with a spout, a tap, and a dented cup on a chain. The water in it always boils: it steams, and now
## and then its lid rattles. One that [member boils] "over" has done so for years: its lid hops, and froth runs down its sides (for the garden of #466).
##
## Tea from it comes later (docs/design/nature.md): [method tap] is where that comes out.

const BEGINS := "kettle_gourd_"
## How hard it can boil.
const GENTLY := "gently"
const OVER := "over"
const BOILS: Array[String] = [GENTLY, OVER]
## How much steam comes out of the spout, and how much from under the lid.
const STEAM := {GENTLY: Vector2(1.0, 0.25), OVER: Vector2(1.8, 1.0)}
## Seconds between two rattles of the lid, how long one takes, and how high it hops, in metres.
const RESTS := {GENTLY: Vector2(3.5, 9.0), OVER: Vector2(0.1, 0.9)}
const RATTLES := {GENTLY: Vector2(0.4, 0.9), OVER: Vector2(0.8, 2.2)}
const HOPS := {GENTLY: 0.012, OVER: 0.045}
## Where its tap is open to, from its middle, and how many metres one is from there at the most to use it.
const TAP_REACH := 1.6

## One of [constant BOILS].
var boils := GENTLY:
	set(value):
		boils = value
		if _shape != null:
			_part("Froth").visible = boils == OVER
			_tell(&"boils", STEAM[boils], _part("Steam"))

var _lid: Node3D
var _lid_at: Vector3
var _until := 0.0
var _rattles := 0.0
var _of := 1.0
var _time := 0.0


func _begin(how: Dictionary) -> void:
	_lid = _part("Lid")
	_lid_at = _lid.position
	boils = how.get("boils", GENTLY)
	_until = _chance.randf_range(0.0, RESTS[boils].y)
	for steam: MeshInstance3D in _part("Steam").get_children():
		steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _set_levels() -> void:
	super()
	if _shape == null:
		return
	for level in LEVELS.size():
		# The puffs rise, and go with the wind.
		var steam: MeshInstance3D = _part("Steam").get_child(level)
		steam.custom_aabb = AABB(_lid_at - Vector3(1.8, 0.6, 1.8), Vector3(3.6, 3.4, 3.6))


## Where the tea will come out of its tap, in the world.
func tap() -> Vector3:
	return global_transform * (_shape.get_meta(&"tap") as Vector3)


func _process(delta: float) -> void:
	if not _is_seen():
		return
	_time += delta
	_until -= delta
	if _until <= 0.0:
		if _rattles <= 0.0:
			_of = _chance.randf_range(RATTLES[boils].x, RATTLES[boils].y)
			_rattles = _of
			_until = _of
		else:
			_rattles = 0.0
			_until = _chance.randf_range(RESTS[boils].x, RESTS[boils].y)
	var much := sin(PI * clampf(1.0 - _rattles / _of, 0.0, 1.0)) if _rattles > 0.0 else 0.0
	_rattles = maxf(_rattles - delta, 0.0)
	var hop: float = HOPS[boils] * much
	_lid.position = _lid_at + Vector3.UP * hop * absf(sin(_time * 23.0))
	_lid.rotation = Vector3(sin(_time * 31.0), 0.4 * sin(_time * 13.0), cos(_time * 27.0)) * hop * 2.6
