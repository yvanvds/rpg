class_name Gesture
extends SkeletonModifier3D
## Moves a character's upper body as someone who speaks, over whatever clip plays
## (docs/design/npcs.md, "Speaking"; #312). The hips and the legs keep that clip's pose,
## so the feet stay where they are. For a character on the base body; a KayKit stand-in
## gets none ([method of]).
##
## [codeblock]
## var gesture := Gesture.of(model)    # Null for a KayKit model.
## gesture.start()                     # The hands rise, and move until ...
## gesture.stop()                      # ... they sink back into the clip's pose.
## [/codeblock]
##
## The movement comes from the rig's talk clip ([CharacterAnimations]). The shoulders,
## arms and hands take that clip's pose. The spine, neck and head keep the posture of the
## clip that plays, and only move along with the talk clip's own small movements: that one
## stands in another stance, bent forward with the hips turned, and going over into it
## would read as a step.
##
## A hand that holds a weapon or a tool doesn't gesture (#319): while the [WeaponHold] is
## at work, that arm keeps the clip's pose, and the free one turns outwards, clear of
## what the other holds.
##
## It goes first of the skeleton's modifiers: a [WeaponHold] and the [Gaze] work on the
## pose it leaves.

const NODE := "Gesture"
## How long the hands take to rise out of the clip's pose, and to sink back, in seconds.
const BLEND_SEC := 0.5
## The bones that take the talk clip's pose: these and all that hang from them.
const ARMS: Array[StringName] = [&"LeftShoulder", &"RightShoulder"]
## The bones that only take its movements.
const TRUNK: Array[StringName] = [&"Spine", &"Chest", &"UpperChest", &"Neck", &"Head"]
## The talk clip's back is bent this much further forward than the idle's, and its arms
## hang from that: over the upright back they are turned down by it, or the hands would
## come up to the chest (and to a beard, or the head of a staff).
const UPPER_ARMS: Array[StringName] = [&"LeftUpperArm", &"RightUpperArm"]
const ARMS_DOWN := deg_to_rad(12.0)
## The arm a [WeaponHold] holds with, of [constant ARMS].
const HOLDING_ARM := &"RightShoulder"
## How far the free arm turns outwards about the upright while the other one holds
## something. The talk clip's hands meet before the belly, where a staff or its hand is.
const FREE_ARM_OUT := deg_to_rad(40.0)
## In how many places of the clip its mean pose is measured.
const MEAN_SAMPLES := 24

## How far the gesture has come in, from 0 (the clip's pose) to 1. It eases.
var _raised := 0.0
var _on := false
## How far the holding arm is left out, from 0 (both gesture) to 1. It eases too, for a
## weapon that is taken up or put away meanwhile.
var _holding := 0.0
var _time := 0.0
var _clip: Animation
## Per bone that takes part, its index and its track in the clip, the arms' first.
var _bones := PackedInt32Array()
var _tracks := PackedInt32Array()
var _arm_count := 0
## The upper arms, of [member _bones].
var _upper_arms := PackedInt32Array()
## The bones of the arm that may hold something, of [member _bones].
var _holding_arm := PackedInt32Array()
## Per bone of the trunk, the inverse of the clip's mean rotation.
var _from_mean: Array[Quaternion] = []


## The gesture of the character whose model is [param model], which gets one the first
## time. Null for a model without the base body's rig.
static func of(model: Node) -> Gesture:
	var skeleton := Gaze.skeleton_of(model)
	if skeleton == null or skeleton.find_bone(ARMS[0]) < 0:
		return null
	var gesture := skeleton.get_node_or_null(NODE) as Gesture
	if gesture != null:
		return gesture
	var player := CharacterAnimations.find_player(model)
	var clip_name := CharacterAnimations.clip_for(player, &"talk") if player != null else &""
	if clip_name == &"":
		return null
	gesture = Gesture.new()
	gesture.name = NODE
	gesture._fit(skeleton, player.get_animation(clip_name))
	skeleton.add_child(gesture)
	skeleton.move_child(gesture, 0)
	return gesture


## Starts to gesture, or goes on when it still does.
func start() -> void:
	if _raised == 0.0:
		_time = 0.0
		_holding = 1.0 if _holds_something() else 0.0
	_on = true


## Lets the hands sink back into the clip's pose.
func stop() -> void:
	_on = false


## How long the gesture takes once through, in seconds.
func length() -> float:
	return _clip.length


## How much of the gesture shows, from 0 to 1.
func weight() -> float:
	return smoothstep(0.0, 1.0, _raised)


## Whether the character has a weapon or a tool in the hand, not put away.
func _holds_something() -> bool:
	var skeleton := get_skeleton()
	var hold := skeleton.get_node_or_null(CharacterGear.HOLD_NODE) as WeaponHold if skeleton != null else null
	return hold != null and hold.active


func _process_modification_with_delta(delta: float) -> void:
	_raised = move_toward(_raised, 1.0 if _on else 0.0, delta / BLEND_SEC)
	var skeleton := get_skeleton()
	if _raised == 0.0 or skeleton == null:
		return
	_holding = move_toward(_holding, 1.0 if _holds_something() else 0.0, delta / BLEND_SEC)
	var shows := weight()
	var held := smoothstep(0.0, 1.0, _holding)
	for i in _bones.size():
		var pose := skeleton.get_bone_pose_rotation(_bones[i])
		var talk := _clip.rotation_track_interpolate(_tracks[i], _time)
		if i >= _arm_count:
			talk = pose * _from_mean[i - _arm_count] * talk
		elif _bones[i] in _upper_arms:
			# About the character's side axis, as the shoulder is held now.
			var shoulder := skeleton.get_bone_global_pose(skeleton.get_bone_parent(_bones[i])).basis
			var side := (shoulder.get_rotation_quaternion().inverse() * Vector3.RIGHT).normalized()
			talk = Quaternion(side, ARMS_DOWN) * talk
			if _bones[i] not in _holding_arm:
				var up := (shoulder.get_rotation_quaternion().inverse() * Vector3.UP).normalized()
				talk = Quaternion(up, FREE_ARM_OUT * held) * talk
		var share := shows * (1.0 - held) if _bones[i] in _holding_arm else shows
		skeleton.set_bone_pose_rotation(_bones[i], pose.slerp(talk, share))
	_time = fposmod(_time + delta, _clip.length)


## Finds the bones on [param skeleton] and their tracks in [param clip].
func _fit(skeleton: Skeleton3D, clip: Animation) -> void:
	_clip = clip
	var tracks := {}
	for track in clip.get_track_count():
		if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			tracks[clip.track_get_path(track).get_concatenated_subnames()] = track
	var arms: Array[int] = []
	for bone in skeleton.get_bone_count():
		if StringName(skeleton.get_bone_name(bone)) in ARMS or skeleton.get_bone_parent(bone) in arms:
			arms.append(bone)
			if skeleton.get_bone_name(bone) == HOLDING_ARM or skeleton.get_bone_parent(bone) in _holding_arm:
				_holding_arm.append(bone)
	for bone in arms:
		_add(bone, tracks.get(skeleton.get_bone_name(bone), -1))
	_arm_count = _bones.size()
	for bone_name in UPPER_ARMS:
		_upper_arms.append(skeleton.find_bone(bone_name))
	for bone_name in TRUNK:
		if _add(skeleton.find_bone(bone_name), tracks.get(String(bone_name), -1)):
			_from_mean.append(_mean(clip, _tracks[-1]).inverse())


func _add(bone: int, track: int) -> bool:
	if bone < 0 or track < 0:
		return false
	_bones.append(bone)
	_tracks.append(track)
	return true


## The mean rotation of [param track] over [param clip].
static func _mean(clip: Animation, track: int) -> Quaternion:
	var first := clip.rotation_track_interpolate(track, 0.0)
	var sum := Vector4.ZERO
	for i in MEAN_SAMPLES:
		var at := clip.rotation_track_interpolate(track, clip.length * i / MEAN_SAMPLES)
		var one := Vector4(at.x, at.y, at.z, at.w)
		sum += one if at.dot(first) >= 0.0 else -one
	sum = sum.normalized()
	return Quaternion(sum.x, sum.y, sum.z, sum.w)
