class_name HiveGuest
extends Node3D
## What lives in number 14 of the museum of beehives (#498; docs/design/plots.md, "The museum"). Nobody knows what it is. From afar one sees two feelers in the door, which look for something; who comes near sees them go in, and
## hears a hum that is far too low. At night something looks out.
##
## It stands in the door, and its +Z is the way out.

## Whoever is nearer than this, in metres, it has noticed; it comes back when nobody is within the second. Its eyes shut at the third.
const NEAR := Vector3(6.0, 8.5, 4.2)
## How fast it goes in and out, in shares of a second.
const QUICK := 5.0
const SLOW := 0.28
## Metres that it is behind the door when it is in.
const DEEP := 1.05
const DARK := 0.4
const EYES := Vector3(0.085, 0.045, 0.015)
const SHINES := Color(0.75, 0.95, 0.35)
const LOW := 0.31
const LOUD := -7.0
const HEARD := 14.0

## Who it hides from; without one the camera.
var walker: Node3D
## How far it is out, 0 to 1, and how wide its eyes are open.
var out := 0.0
var looks := 0.0

var _hides := false
var _waits := 0.0
var _time := 0.0
var _feelers: Array[Node3D] = []
var _eyes: Array[MeshInstance3D] = []
var _hum: AudioStreamPlayer3D


func _ready() -> void:
	for i in 2:
		_feelers.append(get_node("Feeler%d" % i))
		var eye := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.024 - 0.004 * i
		ball.height = ball.radius * 2.0
		ball.radial_segments = 10
		ball.rings = 6
		var glows := StandardMaterial3D.new()
		glows.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glows.albedo_color = SHINES * 0.55
		ball.material = glows
		eye.mesh = ball
		eye.position = Vector3(EYES.x * (1.0 if i else -1.0), EYES.y + 0.018 * i, EYES.z)
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		eye.visibility_range_end = 45.0
		add_child(eye)
		_eyes.append(eye)
	_hum = AudioStreamPlayer3D.new()
	_hum.name = "Hum"
	_hum.stream = Bees.sound()
	_hum.bus = Bees.BUS
	_hum.pitch_scale = LOW
	_hum.unit_size = 2.0
	_hum.max_distance = HEARD
	_hum.volume_db = LOUD
	add_child(_hum)
	_show()


## Metres to whoever is nearest that it minds.
func _nearest() -> float:
	var who := walker if walker != null else get_viewport().get_camera_3d() as Node3D
	return who.global_position.distance_to(global_position) if who != null else INF


func _process(delta: float) -> void:
	_time += delta
	var away := _nearest()
	if away < NEAR.x:
		_hides = true
		_waits = 2.5
	elif away > NEAR.y and _hides:
		_waits -= delta
		_hides = _waits > 0.0
	var is_dark := SunCycle.shown_twilight < DARK
	out = move_toward(out, 0.0 if _hides or is_dark else 1.0, delta * (QUICK if _hides else SLOW))
	# It blinks, not with both at once.
	looks = move_toward(looks, 1.0 if is_dark and away > NEAR.z else 0.0, delta * 3.0)
	# Its hum is for who is near; when one is very near it holds its breath.
	if away < HEARD and not _hum.playing:
		_hum.play()
	elif away >= HEARD and _hum.playing:
		_hum.stop()
	_hum.volume_db = LOUD - 20.0 * (1.0 - smoothstep(2.2, 4.5, away)) + 2.0 * sin(_time * 0.7)
	_show()


func _show() -> void:
	for i in _feelers.size():
		var t := _time * (0.9 + 0.17 * i) + 2.0 * i
		var reaches := out * (0.82 + 0.18 * sin(0.6 * t))
		_feelers[i].visible = out > 0.01
		_feelers[i].position = Vector3(0, -0.03, -DEEP * (1.0 - reaches))
		_feelers[i].rotation = Vector3(0.16 * sin(1.7 * t) + 0.06 * sin(6.1 * t), 0.2 * sin(1.1 * t + 1.0), 0.0) * out
	for i in _eyes.size():
		var shut := 1.0 - smoothstep(0.03, 0.08, absf(fposmod(_time * 0.21 + 0.013 * i, 1.0) - 0.5))
		_eyes[i].visible = looks > 0.02
		_eyes[i].scale = Vector3(1.0, maxf(looks * (1.0 - shut), 0.05), 0.4)
		_eyes[i].position.x = EYES.x * (1.0 if i else -1.0) + 0.03 * sin(_time * 0.4)
