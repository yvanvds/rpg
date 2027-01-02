class_name LadderHold
extends SkeletonModifier3D
## Puts a body on a ladder (#584; docs/design/player-character.md, "Climbing"): its feet and hands on the rungs where [PlayerClimbing] has them, its knees beside them, and
## its back as it goes with that, layered over the clip of standing still. It fits every body, for each limb reaches for its rung as far as it is long.
##
## As [FootGround] it moves only what is seen, in the renderer's time.

const NODE := "LadderHold"
const SIDES: Array[String] = ["Left", "Right"]
const SPINE: Array[String] = ["Spine", "Chest", "UpperChest"]
## Seconds in which the body lets go when they fall, and how soon the head looks the other way, a second.
const LETS_GO := 0.16
const LOOKS := 4.0
## How far a body leans to the ladder, more than the ladder itself, in radians, and how far its chest turns with the arm that reaches up.
const LEANS := 0.09
const TURNS := 0.1
const ROLLS := 0.07
## How far they look up as they go up, and down as they go down.
const LOOKS_UP := 0.3
const LOOKS_DOWN := -0.5
## The knees point so far outward, at least and at most, and stay so far from the ladder, in metres.
const KNEES_OUT := 0.35
const KNEES_MOST := 1.0
const KNEES_CLEAR := 0.03
## On a rung the heel hangs by so much, and the toes point outward.
const HEELS := 0.12
const TOES_OUT := 0.14
## How far a foot and a hand come away from the ladder on their way, as a share of the leg and of the arm.
const FOOT_COMES := 0.16
const HAND_COMES := 0.14
## How the fingers close round a rung, joint by joint, and how open they are on their way.
const CLOSED: Array[float] = [1.0, 1.25, 0.75]
const THUMB_CLOSED: Array[float] = [0.15, 0.45, 0.5]
const OPEN := 0.3
## The fingers go up over a rung, tilted so far to the ladder, and round a pole so far up.
const OVER_RUNG := 0.55
const ON_POLE := 0.35
## From the middle of the palm to its skin, for a hand of a human.
const PALM := 0.022


class _Limb:
	var upper: int
	var lower: int
	var end: int
	## How the end is at rest, in the skeleton's space, and of a foot the way from the ankle to the ball.
	var rest: Basis
	var ball := Vector3.ZERO
	## Of a hand: its axes in its own space (along, across, out of the palm), which hand it is, and its fingers: bone, axis, bend, rest.
	var axes := Basis.IDENTITY
	var turn := 1.0
	var long := 0.1
	var fingers: Array[Array] = []


var _hips := -1
var _spine: PackedInt32Array = []
var _neck := -1
var _head := -1
var _feet: Array[_Limb] = []
var _hands: Array[_Limb] = []
var _course: PlayerClimbing
var _amount := 0.0
var _lets_go := false
var _view := 0.0
## Where the ladder was from them as they let go, and how far up they were.
var _from := Transform3D.IDENTITY
var _way := 0.0


## Has [param model] able to hold a ladder. Null for a model without the bones for it.
static func put_on(model: Node) -> LadderHold:
	var skeleton := Gaze.skeleton_of(model)
	if skeleton == null:
		return null
	var found := skeleton.get_node_or_null(NODE) as LadderHold
	if found == null:
		found = LadderHold.new()
		found.name = NODE
		if not found._find_bones(skeleton):
			found.free()
			return null
		skeleton.add_child(found)
	return found


## Takes hold as [param course] says, for as long as that goes on.
func hold(course: PlayerClimbing) -> void:
	_course = course
	_amount = 1.0
	_lets_go = false
	_view = 0.0


## Lets go: at once, or as one does who falls.
func let_go(at_once: bool) -> void:
	_lets_go = true
	if at_once:
		_course = null
		_amount = 0.0


func is_holding() -> bool:
	return _course != null and not _lets_go


func _find_bones(skeleton: Skeleton3D) -> bool:
	_hips = skeleton.find_bone("Hips")
	_neck = skeleton.find_bone("Neck")
	_head = skeleton.find_bone("Head")
	if -1 in [_hips, _neck, _head]:
		return false
	for bone in SPINE:
		if skeleton.find_bone(bone) >= 0:
			_spine.append(skeleton.find_bone(bone))
	for side in SIDES:
		var foot := _limb(skeleton, [side + "UpperLeg", side + "LowerLeg", side + "Foot"])
		var hand := _limb(skeleton, [side + "UpperArm", side + "LowerArm", side + "Hand"])
		var toes := skeleton.find_bone(side + "Toes")
		if foot == null or hand == null or toes < 0 or skeleton.find_bone(side + "MiddleDistal") < 0:
			return false
		foot.ball = skeleton.get_bone_global_rest(toes).origin - skeleton.get_bone_global_rest(foot.end).origin
		var frame := WeaponHold.hand_frame(skeleton, side)
		hand.axes = Basis(frame.along, frame.across, frame.palm)
		hand.turn = signf((frame.along as Vector3).cross(frame.across).dot(frame.palm))
		hand.long = (frame.middle as Vector3).length()
		_find_fingers(skeleton, side, hand)
		_feet.append(foot)
		_hands.append(hand)
	return true


func _limb(skeleton: Skeleton3D, names: Array[String]) -> _Limb:
	var limb := _Limb.new()
	limb.upper = skeleton.find_bone(names[0])
	limb.lower = skeleton.find_bone(names[1])
	limb.end = skeleton.find_bone(names[2])
	if -1 in [limb.upper, limb.lower, limb.end]:
		return null
	limb.rest = skeleton.get_bone_global_rest(limb.end).basis.orthonormalized()
	return limb


func _find_fingers(skeleton: Skeleton3D, side: String, hand: _Limb) -> void:
	var closes := hand.axes.x.cross(hand.axes.z)
	var add := func(called: String, axis: Vector3, bend: float) -> void:
		var bone := skeleton.find_bone(side + called)
		if bone < 0:
			return
		var turned := hand.rest.inverse() * skeleton.get_bone_global_rest(bone).basis.orthonormalized()
		hand.fingers.append([bone, (turned.inverse() * axis).normalized(), bend, skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()])
	for finger in WeaponHold.FINGERS:
		for joint in 3:
			add.call(finger + WeaponHold.PHALANGES[joint], closes, CLOSED[joint])
	for joint in 3:
		# Across the palm, to the little finger.
		add.call(WeaponHold.THUMB[joint], hand.axes.y.cross(hand.axes.z) * -1.0, THUMB_CLOSED[joint])


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if _course == null or skeleton == null:
		return
	if not is_instance_valid(_course.ladder):
		let_go(true)
		return
	if _lets_go or not _course.is_sound():
		_amount = move_toward(_amount, 0.0, delta / LETS_GO)
		if _amount == 0.0:
			_course = null
			return
	else:
		# As they are drawn, between two steps of the physics.
		var part := Engine.get_physics_interpolation_fraction() if skeleton.is_physics_interpolated_and_enabled() else 1.0
		_way = lerpf(_course.way_before, _course.way, part)
		_from = skeleton.get_global_transform_interpolated().affine_inverse() * _course.ladder.global_transform
	_view = lerpf(_view, LOOKS_UP if _course.heading > 0 else LOOKS_DOWN, 1.0 - exp(-LOOKS * delta))
	_hold(skeleton)


func _hold(skeleton: Skeleton3D) -> void:
	# The skeleton's space as it is when they look straight at the ladder.
	var ahead := _from.basis.orthonormalized() * Basis(Vector3.UP, PI)
	var size := 1.0 / _from.basis.get_scale().x
	var share := _course.get_share(_way) * _amount
	var feet: Array[PlayerClimbing.Spot] = []
	var hands: Array[PlayerClimbing.Spot] = []
	var clip_feet: Array[Transform3D] = []
	for side in 2:
		feet.append(_course.foot(side, _way))
		hands.append(_course.hand(side, _way))
		clip_feet.append(skeleton.get_bone_global_pose(_feet[side].end))

	var tilt := _course.ladder.get_slant() + LEANS
	var hips := skeleton.get_bone_global_pose(_hips)
	hips.origin += _from.basis * _course.hips(_way) * _amount
	hips.basis = ahead * Basis(Vector3.RIGHT, tilt * share) * ahead.inverse() * hips.basis

	var footing := _course.get_footing(_way) * _amount
	var wanted: Array[Transform3D] = []
	for side in 2:
		wanted.append(clip_feet[side].interpolate_with(_sole(_feet[side], feet[side], side, ahead), footing))
	# No leg that stands gets longer than it is.
	var lower := 0.0
	for side in 2:
		var thigh := hips * (skeleton.get_bone_global_pose(_hips).affine_inverse() * skeleton.get_bone_global_pose(_feet[side].upper)).origin
		var long := _course.body.leg * 0.992
		lower = maxf(lower, FootGround._too_far(thigh, wanted[side].origin, long) * (1.0 - feet[side].swings) * footing)
	hips.origin.y -= lower
	skeleton.set_bone_global_pose(_hips, hips)

	# The chest goes with the higher hand.
	var higher := clampf((hands[1].at.y - hands[0].at.y) / (_course.body.arm * 0.8), -1.0, 1.0) * share
	var turn := Basis(Vector3.UP, TURNS * higher / _spine.size()) * Basis(Vector3.BACK, ROLLS * higher / _spine.size())
	for bone in _spine:
		_turn(skeleton, bone, ahead * turn * ahead.inverse())

	for side in 2:
		_bend_leg(skeleton, side, wanted[side], feet[side].kind * footing, ahead, size)
	for side in 2:
		_reach_for(skeleton, side, hands[side], ahead, size)
	var looks := (-tilt - _view) * share
	_turn(skeleton, _neck, ahead * Basis(Vector3.RIGHT, looks * 0.4) * ahead.inverse())
	_turn(skeleton, _head, ahead * Basis(Vector3.RIGHT, looks * 0.6) * ahead.inverse())


## Where the ankle is, and how the foot lies, for the ball of it to be at [param spot].
func _sole(foot: _Limb, spot: PlayerClimbing.Spot, side: int, ahead: Basis) -> Transform3D:
	var outward := 1.0 if side == 0 else -1.0
	var turned := ahead * Basis(Vector3.UP, TOES_OUT * outward * spot.kind) * Basis(Vector3.RIGHT, -HEELS * spot.kind + 0.35 * spot.swings)
	var comes := Vector3(0.0, 0.25, 1.0) * spot.swings * _course.body.leg * FOOT_COMES
	return Transform3D(turned * foot.rest, _from * (spot.at + comes) - turned * foot.ball)


## Bends a leg to [param sole]. On a rung the knee goes beside the ladder and not into it.
func _bend_leg(skeleton: Skeleton3D, side: int, sole: Transform3D, on_rung: float, ahead: Basis, size: float) -> void:
	var leg := _feet[side]
	var hip := skeleton.get_bone_global_pose(leg.upper).origin
	var knee := skeleton.get_bone_global_pose(leg.lower).origin
	var upper := hip.distance_to(knee)
	var lower := knee.distance_to(skeleton.get_bone_global_pose(leg.end).origin)
	var toward := (sole.origin - hip).normalized()
	var far := clampf(hip.distance_to(sole.origin), absf(upper - lower) + 0.01, (upper + lower) * 0.9995)
	var along := (upper * upper - lower * lower + far * far) / (2.0 * far)
	var bow := sqrt(maxf(upper * upper - along * along, 0.0))
	var front := ahead.z.slide(toward).normalized()
	var beside := (ahead.x * (1.0 if side == 0 else -1.0)).slide(toward).slide(front).normalized()
	# How far the middle of the bow is from the ladder, and how far the knee may go to it.
	var off := (_from.basis * _course.ladder.point(0.0, 1.0)).normalized()
	var room := (hip + toward * along - _from.origin).dot(off) * size - KNEES_CLEAR
	var most := acos(clampf(room / maxf(-bow * front.dot(off) * size, 0.001), 0.0, 1.0))
	var angle := lerpf(0.06, clampf(most, KNEES_OUT, KNEES_MOST), on_rung)
	_bend(skeleton, leg, sole, front * cos(angle) + beside * sin(angle), 1.0)


func _reach_for(skeleton: Skeleton3D, side: int, spot: PlayerClimbing.Spot, ahead: Basis, size: float) -> void:
	var arm := _hands[side]
	var grip := _course.get_grip(side, _way) * _amount
	if grip == 0.0:
		return
	var outward := ahead.x * (1.0 if side == 0 else -1.0)
	var up := (_from.basis * _course.ladder.point(1.0, 0.0)).normalized()
	var off := (_from.basis * _course.ladder.point(0.0, 1.0)).normalized()
	# Over a rung from above, or round a pole from its outside.
	var along := (up * cos(OVER_RUNG) - off * sin(OVER_RUNG)).slerp((up * sin(ON_POLE) - off * cos(ON_POLE)).normalized(), spot.kind)
	var palm := (-off * cos(OVER_RUNG) - up * sin(OVER_RUNG)).slerp(-outward, spot.kind)
	palm = palm.slide(along).normalized()
	var across := palm.cross(along) * arm.turn
	var turned := Basis(along, across, palm) * arm.axes.inverse()
	var open := maxf(spot.swings, 1.0 - grip)
	var thick := (_course.ladder.thick * lerpf(0.6, 1.0, spot.kind) + PALM * _course.body.hand / 0.12) / size
	var at := _from * spot.at + off * spot.swings * _course.body.arm * HAND_COMES / size
	var wrist := at - along * arm.long * 0.8 - palm * thick
	# What is out of reach is let go.
	var shoulder := skeleton.get_bone_global_pose(arm.upper).origin
	grip *= 1.0 - smoothstep(1.02, 1.2, shoulder.distance_to(wrist) * size / _course.body.arm)
	var elbow := Vector3.DOWN * 0.7 + outward * 0.55 + off * 0.35
	_bend(skeleton, arm, Transform3D(turned, wrist), elbow, grip)
	for finger: Array in arm.fingers:
		var closed: Quaternion = finger[3] * Quaternion(finger[1], finger[2] * lerpf(1.0, OPEN, open))
		skeleton.set_bone_pose_rotation(finger[0], skeleton.get_bone_pose_rotation(finger[0]).slerp(closed, grip))


## Turns a limb so that its end is at [param goal], as far as it reaches, with the joint in its middle out to [param out]; [param share] of it, from where the clip has it.
func _bend(skeleton: Skeleton3D, limb: _Limb, goal: Transform3D, out: Vector3, share: float) -> void:
	var first := skeleton.get_bone_global_pose(limb.upper)
	var second := skeleton.get_bone_global_pose(limb.lower)
	var end := skeleton.get_bone_global_pose(limb.end)
	var upper := first.origin.distance_to(second.origin)
	var lower := second.origin.distance_to(end.origin)
	if share < 1.0:
		var line := (end.origin - first.origin).normalized()
		var was := (second.origin - first.origin).slide(line)
		out = (was.normalized() if was.length() > 0.001 else out.normalized()).lerp(out.normalized(), share)
		goal = Transform3D(end.basis.orthonormalized(), end.origin).interpolate_with(goal, share)
	var toward := (goal.origin - first.origin).normalized()
	var far := clampf(first.origin.distance_to(goal.origin), absf(upper - lower) + 0.01, (upper + lower) * 0.9995)
	var along := (upper * upper - lower * lower + far * far) / (2.0 * far)
	var middle := first.origin + toward * along + out.slide(toward).normalized() * sqrt(maxf(upper * upper - along * along, 0.0))
	first.basis = _onto(first.basis, second.origin - first.origin, middle - first.origin)
	skeleton.set_bone_global_pose(limb.upper, first)
	second = skeleton.get_bone_global_pose(limb.lower)
	second.basis = _onto(second.basis, skeleton.get_bone_global_pose(limb.end).origin - second.origin, first.origin + toward * far - second.origin)
	skeleton.set_bone_global_pose(limb.lower, second)
	skeleton.set_bone_global_pose(limb.end, Transform3D(goal.basis, first.origin + toward * far))


static func _onto(basis: Basis, from: Vector3, to: Vector3) -> Basis:
	return Basis(Quaternion(from.normalized(), to.normalized())) * basis


## Turns [param bone], with all that hangs on it, by [param turn], in the skeleton's space.
static func _turn(skeleton: Skeleton3D, bone: int, turn: Basis) -> void:
	var pose := skeleton.get_bone_global_pose(bone)
	pose.basis = turn * pose.basis
	skeleton.set_bone_global_pose(bone, pose)
