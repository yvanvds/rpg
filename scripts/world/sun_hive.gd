class_name SunHive
extends Node3D
## A hive on clockwork that turns its face to the sun (#498; docs/design/plots.md, "The museum"): a little at each tick, with all its wheels. At night it goes back to where the sun comes up, faster, so that it is in time.

## Seconds from one tick to the next, and that a tick takes.
const TICKS := 1.1
const TAKES := 0.22
## How far its "Wheels" go at each, by their names, in radians.
const WHEELS: Dictionary[StringName, float] = {&"Wheel0": TAU / 14.0, &"Wheel1": -TAU / 8.0, &"Wheel2": TAU / 17.0, &"Key": TAU / 24.0}
## The most that it turns at a tick.
const MOST := 0.07
## When the sun comes up and goes down ([SunCycle]).
const DAY := Vector2(6.0, 20.0)

## The GameClock (or a stand-in with an "hour").
var clock: Node

var _body: Node3D
var _wheels: Dictionary[Node3D, float] = {}
var _until := 0.0
var _from := 0.0
var _to := 0.0
var _count := 0


func _ready() -> void:
	if clock == null:
		clock = get_node_or_null(^"/root/GameClock")
	_body = get_node(^"Body")
	for id in WHEELS:
		var wheel: Node3D = _body.get_node(NodePath(id))
		_wheels[wheel] = wheel.rotation.y
	_from = wants()
	_to = _from
	_body.rotation.y = _to


## The way it should look at that hour, round Y, seen from itself: where the sun is, and at night where that will be.
func wants() -> float:
	var hour: float = clock.hour if clock != null else 12.0
	var gone := clampf((hour - DAY.x) / (DAY.y - DAY.x), 0.0, 1.0)
	if hour > DAY.y + 0.5:
		gone = 0.0
	# The sun goes from +X by +Z to -X.
	return wrapf(PI / 2.0 - PI * gone - global_rotation.y, -PI, PI)


func _process(delta: float) -> void:
	_until -= delta
	if _until <= 0.0:
		_until += TICKS
		if _until <= 0.0:
			_until = TICKS
		_count += 1
		_from = _to
		_to = _from + clampf(angle_difference(_from, wants()), -MOST, MOST)
	# It jumps, goes a little too far, and settles.
	var t := clampf((TICKS - _until) / TAKES, 0.0, 1.0)
	var gone := 1.0 - pow(1.0 - t, 2.0) * cos(t * PI * 1.5)
	_body.rotation.y = lerpf(_from, _to, gone)
	for wheel in _wheels:
		wheel.basis = Basis(Vector3.UP, _wheels[wheel]) * Basis(Vector3.BACK, WHEELS[wheel.name] * (_count - 1 + gone))
