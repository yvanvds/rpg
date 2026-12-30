class_name BedBush
extends RestPlant
## A bed bush (#465): a large, soft bush with a hollow in it that fits a person, lined with moss and down. It breathes. Who steps in is closed in a little; who steps out is let go, now and then a moment late.
##
## It holds nobody: nothing of it is solid but the low cushion in the hollow, and one walks out through its rim on every side, a little slower ([method pace_at]). Late is at most [constant LATE] seconds, and also
## then one gets on. What is right before the camera is not drawn (scenes/world/bed_bush.gdshaderinc), so there is always something to see.
##
## Sleeping in it comes later (docs/design/nature.md): [member guest] is who is in it, [signal entered] and [signal left] say when, and [method bed] is where one lies.

## Somebody stepped into the hollow, or was let go.
signal entered(who: Node3D)
signal left(who: Node3D)

const BEGINS := "bed_bush_"
## What its scene says: x and z how far the hollow goes, and y how high its floor is; and the same of the whole bush, with in y how high its rim is.
const HOLLOW := &"hollow"
const RIM := &"rim"
## One is in it within so much of its hollow, and out of it beyond so much.
const IN := 0.72
const OUT := 1.02
## Seconds that it takes to close, and to open.
const CLOSES_IN := 1.7
const OPENS_IN := 1.3
## In how many of all times it lets go late, and by how many seconds.
const OFTEN_LATE := 0.3
const LATE := Vector2(0.45, 0.85)
## The share of one's speed that one has in its rim, and when it hasn't let go yet.
const IN_RIM := 0.62
const HELD := 0.3
## Metres above or below it at which one is not in it.
const HIGH := 1.6

## Who may step in: the player.
var walker: Node3D
## Who is in it, or null.
var guest: Node3D
## How far it is closed, 0 to 1.
var closes := 0.0
## How many seconds it holds on yet, though who was in it goes.
var late := 0.0

var _hollow: Vector3
var _rim: Vector3
var _began := false
var _pushed := 0.0


func _begin(_how: Dictionary) -> void:
	_hollow = _shape.get_meta(HOLLOW)
	_rim = _shape.get_meta(RIM)


## The share of their speed that somebody at [param place] has among the bed bushes of [param tree].
static func pace_at(tree: SceneTree, place: Vector3) -> float:
	var pace := 1.0
	for plant: RestPlant in tree.get_nodes_in_group(GROUP):
		if plant is BedBush:
			pace = minf(pace, (plant as BedBush)._pace(place))
	return pace


## Where one lies in it, with the head at the high end: x to one's right, and -z to one's feet.
func bed() -> Transform3D:
	return global_transform * Transform3D(Basis(Vector3.UP, PI), Vector3.UP * _hollow.y)


## How far [param place] is from its middle: 1 is at the edge of the hollow. INF above or below it.
func _out(place: Vector3) -> float:
	var at := global_transform.affine_inverse() * place
	return Vector2(at.x / _hollow.x, at.z / _hollow.z).length() if absf(at.y) < HIGH else INF


func _pace(place: Vector3) -> float:
	var out := _out(place)
	if out < 0.85 or out > _rim.x / _hollow.x:
		return 1.0
	return HELD if late > 0.0 else IN_RIM


func _physics_process(delta: float) -> void:
	if not is_instance_valid(walker) or not walker.is_inside_tree():
		return
	var out := _out(walker.global_position)
	if guest == null and out < IN:
		guest = walker
		late = 0.0
		if not _began:
			# One who slept here, or whose game was saved here, wakes up in it.
			closes = 1.0
		entered.emit(guest)
	elif guest != null and out > OUT:
		if late <= 0.0 and _began and out < _rim.x / _hollow.x and _chance.randf() < OFTEN_LATE:
			late = _chance.randf_range(LATE.x, LATE.y)
		var gone := guest
		guest = null
		left.emit(gone)
	_began = true
	late = maxf(late - delta, 0.0)
	var wants := 1.0 if guest != null or late > 0.0 else 0.0
	var was := Vector2(closes, _pushed)
	closes = move_toward(closes, wants, delta / (CLOSES_IN if wants > closes else OPENS_IN))
	_pushed = move_toward(_pushed, smoothstep(IN, OUT, out) * (1.0 - smoothstep(1.0, 1.35, out * _hollow.x / _rim.x)) if is_finite(out) else 0.0, delta / 0.35)
	if _pushed > 0.0 or was != Vector2(closes, _pushed):
		_tell(&"closes", smoothstep(0.0, 1.0, closes))
		_tell(&"feet", Vector4(walker.global_position.x, walker.global_position.y, walker.global_position.z, _pushed))
