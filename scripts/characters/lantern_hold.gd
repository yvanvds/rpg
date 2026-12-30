class_name LanternHold
extends WeaponHold
## The left arm that carries a [Lantern] (docs/design/gear.md, "The lantern"; #507), layered over whatever clip plays:
## the fingers close round its handle, the upper arm is a little out from the side, and the forearm is lifted
## forwards, so that the lantern hangs in front of the leg and beside it. A little of the clip's swing is left.
##
## [constant UPPER_ARM_OUT] and the others are where the arm goes, in the skeleton's space (the character faces +Z).

const UPPER_ARM_OUT := deg_to_rad(22.0)
const UPPER_ARM_AHEAD := deg_to_rad(18.0)
const FOREARM_OUT := deg_to_rad(14.0)
const FOREARM_AHEAD := deg_to_rad(68.0)
## How far ahead the hand points, from straight down.
const HAND_AHEAD := deg_to_rad(45.0)
## How much is left of the way in which the clip swings the arm.
const SWINGS := 0.06
## And how much the arm goes along with the shoulder.
const GOES_ALONG := 0.3

var lantern: Lantern
var size := 1.0

var _upper_way := Vector3.DOWN
var _fore_way := Vector3.DOWN
var _hand_turn := Basis.IDENTITY
var _forearm_turn := Basis.IDENTITY
var _forearm_axis := Vector3.DOWN


func _init() -> void:
	side = "Left"


func fit() -> void:
	super()
	var skeleton := get_skeleton()
	if skeleton == null or _hand < 0 or _upper_arm < 0 or _forearm < 0:
		return
	_upper_way = _way(UPPER_ARM_OUT, UPPER_ARM_AHEAD)
	_fore_way = _way(FOREARM_OUT, FOREARM_AHEAD)
	var frame := hand_frame(skeleton, side)
	var along: Vector3 = frame.along
	var across: Vector3 = frame.across
	var points := _way(0.0, HAND_AHEAD)
	# The index finger ahead, and the palm to the leg.
	var ahead := Vector3(0.0, sin(HAND_AHEAD), cos(HAND_AHEAD))
	_hand_turn = (Basis(points, ahead, points.cross(ahead)) * Basis(along, across, along.cross(across)).inverse()).orthonormalized()
	var rest := skeleton.get_bone_rest(_hand)
	_forearm_turn = (_hand_turn * rest.basis.orthonormalized().inverse()).orthonormalized()
	_forearm_axis = (_forearm_turn * rest.origin).normalized()


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or _hand < 0 or _upper_arm < 0 or _forearm < 0:
		return
	for bone: int in _poses:
		skeleton.set_bone_pose_rotation(bone, _poses[bone])
	_reach(skeleton)
	_set_global_rotation(skeleton, _hand, _hand_turn)
	if lantern == null or not lantern.is_inside_tree():
		return
	var place := skeleton.get_global_transform_interpolated() if skeleton.is_physics_interpolated_and_enabled() else skeleton.global_transform
	var hand := place * skeleton.get_bone_global_pose(_hand)
	var along := (hand.basis * handle_axis) * Vector3(1.0, 0.0, 1.0)
	lantern.hang(delta, hand * handle_point, along, hand, size * place.basis.get_scale().x, place.basis)


## Bends the arm so that the wrist is where it belongs to the body, and not to the shoulder, which a run throws to and fro.
func _reach(skeleton: Skeleton3D) -> void:
	var shoulder := skeleton.get_bone_global_pose(_upper_arm).origin
	var elbow := skeleton.get_bone_global_pose(_forearm).origin
	var wrist := skeleton.get_bone_global_pose(_hand).origin
	var upper := shoulder.distance_to(elbow)
	var fore := elbow.distance_to(wrist)
	var from := skeleton.get_bone_global_rest(_upper_arm).origin.lerp(shoulder, GOES_ALONG)
	var way := (from + _upper_way * upper + _fore_way * fore).lerp(wrist, SWINGS) - shoulder
	var far := clampf(way.length(), absf(upper - fore) + 0.001, (upper + fore) * 0.995)
	way = way.normalized()
	# The elbow stays behind that line and out from the side.
	var along := (upper * upper - fore * fore + far * far) / (2.0 * far)
	var bend := (_upper_way - way * _upper_way.dot(way)).normalized()
	var new_elbow := shoulder + way * along + bend * sqrt(maxf(upper * upper - along * along, 0.0))
	_turn_bone(skeleton, _upper_arm, Quaternion((elbow - shoulder).normalized(), (new_elbow - shoulder).normalized()))
	var reaches := (shoulder + way * far - new_elbow).normalized()
	_set_global_rotation(skeleton, _forearm, Basis(Quaternion(_forearm_axis, reaches)) * _forearm_turn)


## Down, but so far out from the side and ahead.
func _way(out: float, ahead: float) -> Vector3:
	return Vector3(-_inward.x * sin(out), -cos(out) * cos(ahead), cos(out) * sin(ahead))
