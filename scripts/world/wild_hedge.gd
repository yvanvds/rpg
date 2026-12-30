class_name WildHedge
extends RestPlant
## A piece of the hedge of the Nearly Garden (#466; docs/design/trees-and-foliage.md, "The Nearly Garden") that has been cutting itself for years, into animals that nobody has ever seen. The shears of a tinkerer still
## stand by some of them, on clockwork that has not run down: now and then they swing to another place, look at it for a moment, and snip.

const BEGINS := "failed_hedge_"
## Seconds between two times that they cut, how many snips they make then, and how long one takes.
const RESTS := Vector2(3.0, 9.0)
const SNIPS := Vector2i(1, 4)
const SNIP := 0.42
## Seconds in which they swing to another place, and that they wait there before they cut.
const SWINGS := 1.5
const LOOKS := 0.5
## How far they swing to either side, up and down, and how far they open, in radians.
const ASIDE := 0.5
const UP := Vector2(-0.12, 0.3)
const OPEN := 0.42
## How far they stand open while nothing happens.
const AJAR := 0.12
## Radians that the key turns in a second; and as much more while they do something.
const TURNS := 0.5
const TURNS_MORE := 3.0
const CLIPPINGS := 9
const LEAF := Color(0.2, 0.3, 0.09)

## Whether it has shears.
var cuts := false
## How often they have cut since it came.
var snips := 0

var _arm: Node3D
var _key: Node3D
var _upper: Node3D
var _lower: Node3D
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _way := 0.0
## Seconds until they swing; and since then.
var _until := 0.0
var _since := -1.0
var _planned := 0
var _falls: CPUParticles3D


func _begin(_how: Dictionary) -> void:
	cuts = _shape.has_node("Arm")
	if not cuts:
		return
	_arm = _part("Arm")
	_key = _part("Key")
	_upper = _part("Arm/Upper")
	_lower = _part("Arm/Lower")
	_way = _arm.rotation.y
	_until = _chance.randf_range(0.5, RESTS.x)
	_open(AJAR)
	_falls = CPUParticles3D.new()
	_falls.name = "Clippings"
	_falls.emitting = false
	_falls.one_shot = true
	_falls.explosiveness = 0.9
	_falls.amount = CLIPPINGS
	_falls.lifetime = 1.6
	_falls.direction = Vector3.UP
	_falls.spread = 70.0
	_falls.initial_velocity_min = 0.2
	_falls.initial_velocity_max = 0.8
	_falls.gravity = Vector3(0.3, -3.2, 0.2)
	_falls.damping_min = 0.5
	_falls.damping_max = 1.2
	_falls.angular_velocity_min = -300.0
	_falls.angular_velocity_max = 300.0
	_falls.particle_flag_rotate_y = true
	_falls.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_falls.emission_sphere_radius = 0.12
	_falls.scale_amount_min = 0.6
	_falls.scale_amount_max = 1.3
	var leaf := QuadMesh.new()
	leaf.size = Vector2(0.028, 0.045)
	var green := StandardMaterial3D.new()
	green.albedo_color = LEAF
	green.cull_mode = BaseMaterial3D.CULL_DISABLED
	green.roughness = 0.8
	leaf.material = green
	_falls.mesh = leaf
	_falls.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_falls.position = Vector3.RIGHT * 0.35
	_upper.get_parent().add_child(_falls)
	_falls.position = _upper.position + Vector3.RIGHT * 0.4


## Has them cut at once, a few times.
func snip() -> void:
	if not cuts:
		return
	_from = _to
	_to = Vector2(_chance.randf_range(-ASIDE, ASIDE), _chance.randf_range(UP.x, UP.y))
	_planned = _chance.randi_range(SNIPS.x, SNIPS.y)
	_since = 0.0


func _process(delta: float) -> void:
	if not cuts or not _is_seen():
		return
	_key.rotation.z += (TURNS + (TURNS_MORE if _since >= 0.0 else 0.0)) * delta
	if _since < 0.0:
		_until -= delta
		if _until <= 0.0:
			snip()
		return
	var before := _since
	_since += delta
	var swung := smoothstep(0.0, 1.0, _since / SWINGS)
	var at := _from.lerp(_to, swung)
	# It trembles when it stops, as what is on a spring does.
	var shakes := 0.03 * exp(-5.0 * maxf(_since - SWINGS, 0.0)) * sin(34.0 * _since) * float(_since > SWINGS)
	_arm.rotation = Vector3(0.0, _way + at.x + shakes, at.y)
	var cutting := _since - SWINGS - LOOKS
	if cutting < 0.0:
		_open(lerpf(AJAR, OPEN, smoothstep(-LOOKS, 0.0, cutting)))
		return
	if cutting >= _planned * SNIP:
		_open(AJAR)
		_since = -1.0
		_until = _chance.randf_range(RESTS.x, RESTS.y)
		return
	# Slowly open, and shut at once.
	var t := fposmod(cutting, SNIP) / SNIP
	_open(OPEN * (1.0 - smoothstep(0.0, 0.22, t) + smoothstep(0.45, 1.0, t)))
	if floori(cutting / SNIP) > floori((before - SWINGS - LOOKS) / SNIP):
		snips += 1
		_falls.restart()


func _open(wide: float) -> void:
	_upper.rotation.z = wide
	_lower.rotation.z = -wide
