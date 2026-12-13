class_name WeaponHold
extends SkeletonModifier3D
## The right hand's hold on a worn weapon (docs/DESIGN.md, "Gear"), layered
## over whatever clip plays (idle, walk, run...). CharacterGear.wear puts
## one on the skeleton with a weapon, and take_off removes it.
##
## - The four fingers close round the weapon's handle, as a hand closes:
##   all three joints bend together, the knuckle's fastest, and when a
##   phalanx meets the handle its joint and those before it stop while the
##   rest close on, each up to its limit. The thumb closes over the other
##   side.
## - The wrist turns the fist so the weapon points as near as it can to
##   [member carry_direction] (down along the leg): every frame, on top of
##   the clip's hand rotation, it bends towards the little finger or the
##   thumb, within a wrist's reach ([constant MAX_ULNAR],
##   [constant MAX_RADIAL]). So the weapon hangs down as the clip swings
##   the arm, as far as the wrist allows, and never so far that its tip
##   reaches the ground under the feet ([constant GROUND_CLEARANCE]). (It
##   does not twist the hand: that turns a sword's guard into the thigh.)
##
## The fist is worked out from the skeleton's rests ([method fit]), so it
## follows the hand's size and shape; CharacterGear calls fit again when the
## look changes. Every frame, the finger and thumb rotations replace the
## clip's.

const HAND := &"RightHand"
const FINGERS: Array[String] = ["Index", "Middle", "Ring", "Little"]
const PHALANGES: Array[String] = ["Proximal", "Intermediate", "Distal"]
const THUMB: Array[StringName] = [&"RightThumbMetacarpal", &"RightThumbProximal", &"RightThumbDistal"]
## How far each finger joint may bend (radians): knuckle, middle, end.
const BEND_LIMITS: Array[float] = [deg_to_rad(95.0), deg_to_rad(105.0), deg_to_rad(80.0)]
## A fingertip's length, past the distal joint, as a share of the middle
## phalanx (there is no tip bone).
const TIP_SHARE := 0.85
## How far a finger's bone lies from its palm-side skin (metres): the
## phalanges keep this far from the handle's surface.
const FINGER_HALF_THICKNESS := 0.009
## How fast each finger joint closes, relative to the others: knuckle,
## middle, end.
const CLOSE_RATES: Array[float] = [1.0, 0.9, 0.6]
## The thumb's bends (radians), at its proximal and distal joints, across
## the handle.
const THUMB_BENDS: Array[float] = [deg_to_rad(35.0), deg_to_rad(40.0)]
## The search step when closing a joint (radians).
const STEP := deg_to_rad(2.0)
## How far the wrist may bend towards the little finger (ulnar) and the
## thumb (radial) (radians).
const MAX_ULNAR := deg_to_rad(40.0)
const MAX_RADIAL := deg_to_rad(20.0)
## How far above the soles (the skeleton's y = 0) the weapon's tip keeps
## (metres): the wrist bends no further than that.
const GROUND_CLEARANCE := 0.05

## The handle's radius (metres).
var handle_radius := 0.016
## Where the handle runs through the fist, in the hand bone's rest space:
## a point on its axis and its direction (CharacterGear sets these).
var handle_point := Vector3.ZERO
var handle_axis := Vector3.RIGHT
## How far the weapon reaches past its grip (metres).
var reach := 0.0
## Where the weapon should point, in the skeleton's space (a unit vector;
## CharacterGear.carry_direction).
var carry_direction := Vector3.DOWN

## Bone index -> the local pose rotation it holds (fingers and thumb).
var _poses := {}
var _hand := -1
## The palm's normal (hand_frame()), and the sign of a turn about it that
## bends the wrist towards the little finger.
var _palm := Vector3.BACK
var _ulnar := 1.0


## Works the fist out from the skeleton's rests: [member handle_point],
## [member handle_axis] and [member handle_radius] must be set.
func fit() -> void:
	_poses.clear()
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	_hand = skeleton.find_bone(HAND)
	if _hand < 0:
		return
	var frame := hand_frame(skeleton)
	var across: Vector3 = frame.across
	var palm: Vector3 = frame.palm
	for finger in FINGERS:
		_fit_finger(skeleton, finger, across, palm)
	_fit_thumb(skeleton)
	_palm = palm
	# Towards the little finger, the across axis (little to index) turns
	# towards the fingers.
	_ulnar = 1.0 if (Quaternion(palm, 0.3) * across).dot(frame.along) > 0.0 else -1.0


## The hand's axes in its bone's rest space, from the knuckles' rests:
## "along" from the wrist to the middle knuckle, "across" from the little
## to the index knuckle (square to along), "palm" out of the palm, the side
## the fingers curl to.
static func hand_frame(skeleton: Skeleton3D) -> Dictionary:
	var hand := skeleton.find_bone(HAND)
	var index := _local_rest_origin(skeleton, hand, &"RightIndexProximal")
	var middle := _local_rest_origin(skeleton, hand, &"RightMiddleProximal")
	var little := _local_rest_origin(skeleton, hand, &"RightLittleProximal")
	var tip := _local_rest_origin(skeleton, hand, &"RightMiddleDistal")
	var along := middle.normalized()
	var across := index - little
	across = (across - along * across.dot(along)).normalized()
	var palm := along.cross(across).normalized()
	if palm.dot(tip - middle) < 0.0:
		palm = -palm
	return {"along": along, "across": across, "palm": palm, "middle": middle}


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or _hand < 0:
		return
	for bone: int in _poses:
		skeleton.set_bone_pose_rotation(bone, _poses[bone])
	# The skeleton puts the clip's poses back after each update, so this
	# turns the clip's hand afresh every frame.
	var pose := skeleton.get_bone_pose_rotation(_hand)
	skeleton.set_bone_pose_rotation(_hand, pose * wrist_turn(skeleton, pose))


## The turn of the wrist, in the hand's space, that points the weapon as
## near as it can to [member carry_direction], for the hand's clip
## rotation [param pose]: a bend about the palm's normal, within its limits.
func wrist_turn(skeleton: Skeleton3D, pose: Quaternion) -> Quaternion:
	var parent := skeleton.get_bone_parent(_hand)
	var arm := skeleton.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	var target := ((arm * Basis(pose)).inverse() * carry_direction).normalized()
	# The bend about the palm's normal that brings the handle's axis
	# nearest the target: the angle between their shadows on the palm.
	var handle := handle_axis - _palm * handle_axis.dot(_palm)
	var aim := target - _palm * target.dot(_palm)
	if handle.length_squared() < 0.000001 or aim.length_squared() < 0.000001:
		return Quaternion.IDENTITY
	var bend := clampf(handle.signed_angle_to(aim, _palm) * _ulnar, -MAX_RADIAL, MAX_ULNAR)
	# Less bend while the tip would reach the ground under the feet.
	var hand := skeleton.get_bone_global_pose(_hand)
	var tip := handle_point + handle_axis * reach
	while bend > -MAX_RADIAL and (hand * (Quaternion(_palm, bend * _ulnar) * tip)).y < GROUND_CLEARANCE:
		bend = maxf(bend - STEP, -MAX_RADIAL)
	return Quaternion(_palm, bend * _ulnar)


## Closes one finger round the handle, in the plane through its knuckle
## square to [param across].
func _fit_finger(skeleton: Skeleton3D, finger: String, across: Vector3, palm: Vector3) -> void:
	var bones: Array[int] = []
	for phalanx in PHALANGES:
		bones.append(skeleton.find_bone("Right" + finger + phalanx))
	if bones.has(-1):
		return
	var knuckle := _local_rest_origin(skeleton, _hand, skeleton.get_bone_name(bones[0]))
	var lengths: Array[float] = [skeleton.get_bone_rest(bones[1]).origin.length(),
			skeleton.get_bone_rest(bones[2]).origin.length()]
	lengths.append(lengths[1] * TIP_SHARE)
	# The plane's axes: u along the straight finger, v towards the palm side.
	var straight := _hand_space_basis(skeleton, bones[0]) * skeleton.get_bone_rest(bones[1]).origin
	var u := (straight - across * straight.dot(across)).normalized()
	var v := across.cross(u)
	if v.dot(palm) < 0.0:
		v = -v
	# Where the handle's axis crosses the plane.
	var meet := handle_axis.dot(across)
	var centre3 := handle_point
	if absf(meet) > 0.001:
		centre3 = handle_point + handle_axis * (knuckle - handle_point).dot(across) / meet
	var centre := Vector2((centre3 - knuckle).dot(u), (centre3 - knuckle).dot(v))
	var reach := handle_radius + FINGER_HALF_THICKNESS
	# The finger closes all its joints together, the knuckle's most, until
	# a phalanx meets the handle; that joint and those before it stop, and
	# the rest close on.
	var bends: Array[float] = [0.0, 0.0, 0.0]
	var moving := 0
	while moving < 3:
		var trial := bends.duplicate()
		var changed := false
		for i in range(moving, 3):
			var next := minf(trial[i] + STEP * CLOSE_RATES[i], BEND_LIMITS[i])
			changed = changed or next > trial[i]
			trial[i] = next
		if not changed:
			break
		var touching := _touching(trial, lengths, centre, reach, moving)
		if touching < 0:
			bends = trial
		else:
			moving = maxi(moving, touching + 1)
	# Turning u towards v about the hand-space axis w is a turn by +bend.
	var w := u.cross(v)
	for i in 3:
		var local_axis := (_hand_space_basis(skeleton, bones[i]).inverse() * w).normalized()
		_poses[bones[i]] = skeleton.get_bone_rest(bones[i]).basis.get_rotation_quaternion() \
				* Quaternion(local_axis, bends[i])


## Turns the thumb's proximal and distal joints across the handle, about
## the axis they bend on: square to the thumb and to the palm's normal.
func _fit_thumb(skeleton: Skeleton3D) -> void:
	var bones: Array[int] = []
	for bone_name in THUMB:
		bones.append(skeleton.find_bone(bone_name))
	if bones.has(-1):
		return
	var palm: Vector3 = hand_frame(skeleton).palm
	for i in 2:
		var bone := bones[i + 1]
		var basis := _hand_space_basis(skeleton, bone)
		var direction := basis * Vector3.UP
		var axis := direction.cross(palm).normalized()
		# Bend towards the palm side.
		if (Quaternion(axis, 0.3) * direction).dot(palm) < direction.dot(palm):
			axis = -axis
		_poses[bone] = skeleton.get_bone_rest(bone).basis.get_rotation_quaternion() \
				* Quaternion((basis.inverse() * axis).normalized(), THUMB_BENDS[i])


## [param bone]'s rest basis in the hand bone's rest space.
func _hand_space_basis(skeleton: Skeleton3D, bone: int) -> Basis:
	var basis := Basis.IDENTITY
	while bone >= 0 and bone != _hand:
		basis = skeleton.get_bone_rest(bone).basis * basis
		bone = skeleton.get_bone_parent(bone)
	return basis


static func _local_rest_origin(skeleton: Skeleton3D, hand: int, bone_name: StringName) -> Vector3:
	var bone := skeleton.find_bone(bone_name)
	if bone < 0:
		return Vector3.ZERO
	return skeleton.get_bone_global_rest(hand).affine_inverse() * skeleton.get_bone_global_rest(bone).origin


## The first phalanx from [param first] to 2 of a finger bent by
## [param bends] that comes within [param reach] of [param centre], in the
## finger's plane; -1 if none.
static func _touching(bends: Array, lengths: Array[float], centre: Vector2, reach: float, first: int) -> int:
	var point := Vector2.ZERO
	var angle := 0.0
	for i in 3:
		angle += bends[i]
		var end := point + Vector2.from_angle(angle) * lengths[i]
		if i >= first and _segment_distance(centre, point, end) < reach:
			return i
		point = end
	return -1


static func _segment_distance(point: Vector2, from: Vector2, to: Vector2) -> float:
	return point.distance_to(Geometry2D.get_closest_point_to_segment(point, from, to))
