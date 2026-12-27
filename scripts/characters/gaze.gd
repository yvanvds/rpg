class_name Gaze
extends SkeletonModifier3D
## Turns a character's head towards what it looks at, over whatever clip plays
## (docs/design/player-character.md, "Movement and liveliness"; #281). For a
## character on the base body; a KayKit stand-in gets none ([method of]).
##
## [codeblock]
## var gaze := Gaze.of(model)          # Null for a KayKit model.
## gaze.look_at_point(other_eyes)      # Every step, while it looks.
## gaze.let_go()                       # The head goes back to the clip's pose.
## [/codeblock]
##
## The turn is shared by the neck ([constant NECK_SHARE]) and the head. It is a
## spring, so the head starts and stops gently, and a target that jumps, comes back
## or goes away never makes the head jump. The head turns no further from the
## chest than [constant MAX_YAW], [constant MAX_UP] and [constant MAX_DOWN]. What
## goes round further than [constant LET_GO_YAW] is let go of, and looked at again
## from [constant TAKE_UP_YAW].
##
## The clip's own small movements of the head (a nod, the idle's breathing) stay on
## top: the turn is measured from where the clip has held the head lately.
##
## The eyes are turned by a [FaceLife] (#286), which asks [method for_eyes] where to: they
## get there first, and turn back in the head as it follows. [member tilt] leans the head to
## one side, for a mood.
##
## Godot's LookAtModifier3D turns one bone. Two of them, on the neck and the head,
## made the head jump by over 20 degrees in one frame as a target went round the
## character.

const NODE := "Gaze"
const CHEST := &"UpperChest"
const NECK := &"Neck"
const HEAD := &"Head"
## The middle between the eyes, in the head bone's space, in metres, on a body of the base body's size
## (CharacterAppearance.size_of).
const EYES := Vector3(0.0, 0.07, 0.075)
## How far above a KayKit model's head joint its eyes are.
const KAYKIT_EYES := 0.35
## Half the height of the plain base body's head, and of a KayKit model's.
const BASE_HEAD := 0.115
const KAYKIT_HEAD := 0.45
## The way the face looks, above the head bone's forward axis. (The bind pose has
## the chin up, and the eyes level.)
const FACE_PITCH := deg_to_rad(14.0)

## How far the face turns to the side from the chest, and up and down from level.
const MAX_YAW := deg_to_rad(65.0)
const MAX_UP := deg_to_rad(28.0)
const MAX_DOWN := deg_to_rad(32.0)
## How much of the way up and down is left with the head turned right to the side,
## where the chin would go into the shoulder.
const PITCH_AT_SIDE := 0.6
## The angle from straight ahead at which a target is let go of, and the one within
## which it is looked at (again).
const LET_GO_YAW := deg_to_rad(105.0)
const TAKE_UP_YAW := deg_to_rad(88.0)
## The neck's part of the turn.
const NECK_SHARE := 0.45

## How quickly the head turns: the spring's rate, per second. It is most of the way
## there after about 4 / rate seconds.
const QUICKNESS := 6.5
## The rate it goes back at.
const RETURN_QUICKNESS := 4.0
## The fastest the head turns, in radians per second.
const MAX_SPEED := deg_to_rad(200.0)
## How long, in seconds, the clip holds the head somewhere else before the turn
## makes up for it.
const CLIP_SETTLE_SEC := 1.0
## The rate the head leans to one side at.
const TILT_RATE := 3.0
## Where the eyes look when they look at nothing: how far up from level.
const AHEAD_PITCH := deg_to_rad(-4.0)
## Less than this, in radians (and radians per second), is no turn.
const STILL := 0.0005

## What the head leaves to the eyes, as yaw (to the character's left) and pitch (up)
## from the head bone's forward axis, in radians; zero when nothing is looked at.
var left_for_eyes := Vector2.ZERO
## How far the head leans to the character's left, in radians. It gets there gently.
var tilt := 0.0

var _target := Vector3.ZERO
var _looking := false
var _quickness := QUICKNESS
## Whether the target is too far round to be looked at.
var _out_of_reach := false
## The turn added to the clip's pose, as yaw and pitch, and how fast it changes.
var _turn := Vector2.ZERO
var _speed := Vector2.ZERO
## Where the clip has held the face lately, as yaw and pitch.
var _clip := Vector2.ZERO
var _at_rest := true
var _leaning := 0.0
## How far up the head bone's forward axis points.
var _head_pitch := 0.0
var _chest := -1
var _neck := -1
var _head := -1


## The gaze of the character whose model is [param model], which gets one the first
## time. Null for a KayKit model.
static func of(model: Node) -> Gaze:
	var skeleton := skeleton_of(model)
	if skeleton == null or skeleton.find_bone(HEAD) < 0 or skeleton.find_bone(NECK) < 0:
		return null
	var gaze := skeleton.get_node_or_null(NODE) as Gaze
	if gaze == null:
		gaze = Gaze.new()
		gaze.name = NODE
		skeleton.add_child(gaze)
	return gaze


## Where the eyes of [param model], a base body or a KayKit model, are in the world,
## in the clip's pose; [constant Vector3.INF] when it has no head.
static func eyes_of(model: Node) -> Vector3:
	return eyes_on(skeleton_of(model))


## As [method eyes_of], for the model's [param skeleton] (cheaper).
static func eyes_on(skeleton: Skeleton3D) -> Vector3:
	if skeleton == null:
		return Vector3.INF
	var bone := skeleton.find_bone(HEAD)
	if bone >= 0:
		return skeleton.global_transform * (skeleton.get_bone_global_pose(bone) * (EYES * CharacterAppearance.size_of(skeleton)))
	bone = skeleton.find_bone(&"head")
	if bone < 0:
		return Vector3.INF
	return skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin + Vector3.UP * KAYKIT_EYES


## Half the height of the head of [param model], from the chin to the crown without the
## hair, in metres: the eyes are halfway.
static func head_radius_of(model: Node) -> float:
	var skeleton := skeleton_of(model)
	var body := skeleton.get_node_or_null(^"Body") as MeshInstance3D if skeleton != null else null
	var eyes := skeleton.get_node_or_null(^"Eyes") as MeshInstance3D if skeleton != null else null
	if body == null or eyes == null:
		return KAYKIT_HEAD
	if not CharacterAppearance.is_baked(model):
		return BASE_HEAD  # The box round its mesh has room for every shape.
	return (body.get_aabb().end.y - eyes.get_aabb().get_center().y) \
			* CharacterAppearance.size_of(model) * CharacterAppearance.race_head_of(model)


## The skeleton of [param model], or null.
static func skeleton_of(model: Node) -> Skeleton3D:
	var skeletons := model.find_children("*", "Skeleton3D", true, false) if model != null else []
	return skeletons[0] if not skeletons.is_empty() else null


## Looks at [param point], in the world, until [method let_go]. Call it again as the
## point moves. [param quickness] is the rate the head turns at.
func look_at_point(point: Vector3, quickness := QUICKNESS) -> void:
	_target = point
	_quickness = quickness
	_looking = true


## Looks at nothing any more: the head goes back to the clip's pose.
func let_go() -> void:
	_looking = false


## Whether it looks at something, within reach.
func is_looking() -> bool:
	return _looking and not _out_of_reach


## How far the head is turned from the clip's pose, as yaw (to the character's left)
## and pitch (up), in radians.
func get_turn() -> Vector2:
	return _turn


## Where the eyes have to turn to from the head bone's forward axis, as yaw and pitch in
## radians: to what is looked at, or else ahead, about level.
func for_eyes() -> Vector2:
	return left_for_eyes if is_looking() else Vector2(0.0, AHEAD_PITCH - _head_pitch)


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or not _find_bones(skeleton):
		return
	var head := skeleton.get_bone_global_pose(_head)
	_leaning = lerpf(_leaning, tilt, 1.0 - exp(-TILT_RATE * delta))
	if _at_rest and not _looking and absf(_leaning) < STILL:
		_head_pitch = angles_of(head.basis.z).y
		return
	var clip := angles_of(head.basis * _face_axis())
	_clip = clip if _at_rest else _clip + (clip - _clip) * (1.0 - exp(-delta / CLIP_SETTLE_SEC))

	var eyes := EYES * CharacterAppearance.size_of(skeleton)
	var above := Vector3.UP * eyes.y * head.basis.get_scale().y
	var to_target := skeleton.global_transform.affine_inverse() * _target - head.origin - above
	var aim := angles_of(to_target)
	_out_of_reach = absf(aim.x) > (TAKE_UP_YAW if _out_of_reach else LET_GO_YAW)
	var wanted := Vector2.ZERO
	if is_looking():
		var side := clampf(aim.x, -MAX_YAW, MAX_YAW)
		var room := lerpf(1.0, PITCH_AT_SIDE, absf(side) / MAX_YAW)
		wanted = Vector2(side, clampf(aim.y, -MAX_DOWN * room, MAX_UP * room)) - _clip
	_spring(wanted, _quickness if is_looking() else RETURN_QUICKNESS, delta)
	_at_rest = not is_looking() and _turn.length() < STILL and _speed.length() < STILL and absf(_leaning) < STILL
	if _at_rest:
		_turn = Vector2.ZERO
		_speed = Vector2.ZERO
		left_for_eyes = Vector2.ZERO
		_head_pitch = angles_of(head.basis.z).y
		return

	# Within the neck's limits, wherever the clip has the chest; but never against
	# the clip, when that goes further itself.
	var chest := angles_of(skeleton.get_bone_global_pose(_chest).basis.z).x if _chest >= 0 else 0.0
	var face := Vector2(
			clampf(clip.x + _turn.x, minf(clip.x, chest - MAX_YAW), maxf(clip.x, chest + MAX_YAW)),
			clampf(clip.y + _turn.y, minf(clip.y, -MAX_DOWN), maxf(clip.y, MAX_UP)))
	var from := _facing(clip).inverse()
	_set_global_basis(skeleton, _neck,
			_facing(clip.lerp(face, NECK_SHARE)) * from * skeleton.get_bone_global_pose(_neck).basis)
	var facing := _facing(face)
	var turned := Basis(facing.z, -_leaning) * facing * from * head.basis
	_set_global_basis(skeleton, _head, turned)
	_head_pitch = angles_of(turned.z).y
	left_for_eyes = Vector2.ZERO
	if is_looking():
		var from_eyes := to_target + above - turned * eyes
		left_for_eyes = angles_of(turned.inverse() * from_eyes)


## Moves the turn towards [param wanted] by a critically damped spring of rate
## [param rate] over [param delta] seconds; the same at any frame rate.
func _spring(wanted: Vector2, rate: float, delta: float) -> void:
	# A spring further off than this would go faster than the head may.
	var offset := (_turn - wanted).limit_length(MAX_SPEED * exp(1.0) / rate)
	var from := _turn - offset
	var push := (_speed + offset * rate) * delta
	var decay := exp(-rate * delta)
	_turn = from + (offset + push) * decay
	_speed = (_speed - push * rate) * decay


## The yaw (to +x, the character's left) and pitch (up) of [param direction].
static func angles_of(direction: Vector3) -> Vector2:
	if direction.is_zero_approx():
		return Vector2.ZERO
	return Vector2(atan2(direction.x, direction.z), asin(clampf(direction.normalized().y, -1.0, 1.0)))


## The rotation that turns forward (+z) to the yaw and pitch of [param angles].
static func _facing(angles: Vector2) -> Basis:
	return Basis(Vector3.UP, angles.x) * Basis(Vector3.RIGHT, -angles.y)


static func _face_axis() -> Vector3:
	return Vector3(0.0, sin(FACE_PITCH), cos(FACE_PITCH))


static func _set_global_basis(skeleton: Skeleton3D, bone: int, basis: Basis) -> void:
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)).basis
	skeleton.set_bone_pose_rotation(bone, (parent.inverse() * basis).get_rotation_quaternion())


func _find_bones(skeleton: Skeleton3D) -> bool:
	if _head < 0:
		_chest = skeleton.find_bone(CHEST)
		_neck = skeleton.find_bone(NECK)
		_head = skeleton.find_bone(HEAD)
	return _head >= 0 and _neck >= 0
