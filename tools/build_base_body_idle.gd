extends SceneTree
## Builds the base body's idle (docs/design/player-character.md, "Animation",
## #109): a relaxed, upright stance, written as an AnimationLibrary with one
## clip, IDLE, to res://assets/characters/animations/base_body_idle.res, which
## scenes/characters/base_body.tscn loads as its "base_body" library
## (CharacterAnimations.BASE_BODY_CLIPS plays it as "base_body/Idle").
##
## It is made from the Quaternius Universal Animation Library's idle (CC0),
## as the base body plays it after the retarget (which, since #155, keeps
## the clip's posture as on the library's mannequin). That clip's stance is
## a fighter's: feet wide and staggered, knees bent, fists clenched, one arm
## swung back, the head pushed forwards. So this keeps only the clip's
## motion (its breathing, sway and the hips' bob: each bone's turn away
## from its mean over the cycle, and the hips' move away from theirs,
## damped by HIPS_MOTION), SLOW times slower, and plays it over a pose of
## its own:
##
## - The spine, neck and head stand upright: the base body's rest, each bone
##   pitched (PITCH) and rolled (ROLL) from it, over the pelvis as it was
##   modelled. The weight rests on the left leg: that hip rises and the
##   shoulders tilt back the other way.
## - The shoulders sit at rest.
## - The upper arms hang ARM_OUT from straight down, out to the side, and
##   ARM_FORWARD forwards, turned there from the clip's by the shortest
##   turn. The forearms and the hands keep the clip's turn in the body's
##   space, so the hand hangs as WeaponHold expects: its wrist bend brings a
##   carried weapon to its carry from there. The fingers curl gently, as
##   CURL says, and the thumb THUMB_SHARE of the clip's fist: a hand at
##   rest, not a grip. The left arm mirrors the right.
## - The feet stand where the rest puts them, FOOT_SPREAD further apart,
##   the free (right) one STAGGER ahead, both pointing straight ahead,
##   at the clip's ankle height and pitched down as the
##   clip's are. The hips stand HIPS_AHEAD ahead of the ankles and
##   WEIGHT_SHIFT towards the left foot, at
##   the height that bends the knees to KNEE on average, and low enough that
##   neither knee straightens past MIN_BEND. Each frame both legs reach the
##   feet (two-bone IK, knees forwards), so they stay planted while the hips
##   move.
##
## The clip is solved on the base body as it is (the human, unshaped) and
## stored as the retargeted clips are, so it plays on every body as they
## do: the hips' position scaled by the skeleton's motion_scale.
##
## The output is deterministic. It is an asset (tools/asset_manifest.json):
## a run builds it when missing or draft, or with --only idle or --all; it
## refuses to overwrite it once approved without --force. From the repo
## root, then import:
##
##     godot --headless -s tools/build_base_body_idle.gd -- --only idle
##     godot --headless --import

const AssetManifest := preload("res://tools/asset_manifest.gd")
const OUT := "res://assets/characters/animations/base_body_idle.res"
## The base body's model and the animation library the clip comes from, put
## together as scenes/characters/base_body.tscn does (which also loads OUT).
const BODY := "res://assets/characters/base_body/base_body.glb"
const SOURCE_LIBRARY := "res://assets/quaternius_universal_animation_library/UAL1_Standard.glb"
## The clip it starts from, in the library above.
const SOURCE := &"Idle"
## The clip's name in the library this writes.
const IDLE := &"Idle"
const FPS := 30.0
## How many times slower than the clip this plays. The clip breathes twice
## per loop, once every 1.25 s, out of breath; at rest a breath takes about
## 4.5 s (12 to 15 a minute). So one loop takes 9 s.
const SLOW := 3.6

## How far each bone of the spine pitches forwards (degrees, negative is
## back) from the base body's rest, about the body's side axis, carrying
## the bones above it. The retarget stands the rest's lower back (Spine)
## and neck straight up, about 13° and 19° back from how the body was
## modelled (#155): Spine and Neck bring them about that far forwards
## again.
const PITCH := {&"Hips": 0.0, &"Spine": 14.0, &"Chest": -3.0, &"UpperChest": 3.0, &"Neck": 4.0, &"Head": 2.0}
## How far each bone of the spine rolls (degrees) about the body's forward
## axis, carrying the bones above it; positive raises the left side. The
## weight rests on the left leg: the pelvis rises on that side and the
## shoulders tilt back the other way (contrapposto).
const ROLL := {&"Hips": 3.0, &"Spine": -2.0, &"Chest": -2.0, &"UpperChest": -1.5, &"Neck": 1.5, &"Head": 1.0}
## How far the hips stand towards the left (standing) foot, in metres.
const WEIGHT_SHIFT := 0.025
## How far the hips stand ahead of the ankles' midpoint, in metres: where
## this idle stood them before #155 (the rest's hips stood there then).
const HIPS_AHEAD := 0.063
## The upper arms' hang from straight down (degrees).
const ARM_OUT := 12.0
const ARM_FORWARD := 6.0
## A relaxed hand's curl of each finger's joints, knuckle to tip (degrees),
## more towards the little finger, as a hand at rest hangs; each about the
## axis the clip's fist curls it about. The thumb turns THUMB_SHARE of the
## fist's way.
const CURL := {
	"Index": [16.0, 26.0, 10.0],
	"Middle": [20.0, 30.0, 12.0],
	"Ring": [24.0, 34.0, 14.0],
	"Little": [28.0, 38.0, 16.0],
}
const THUMB_SHARE := 0.25
## The knees' bend at the hips' mean height: the angle between thigh and
## shin, in degrees (180 is straight).
const KNEE := 168.0
## The least either knee bends on any frame (degrees from straight).
const MIN_BEND := 4.0
## The feet: how much further apart than at rest, and how far the free
## (right) one stands ahead of the other (metres). Both point straight ahead.
const FOOT_SPREAD := 0.02
const STAGGER := 0.06
## How much of the clip's motion plays over the pose: each bone's turn from
## its mean, and the hips' move from theirs. Near-straight legs turn a small
## bob of the hips into a large bend of the knees, so the hips move less.
const MOTION := 1.0
const HIPS_MOTION := 0.3

const SPINE: Array[StringName] = [&"Hips", &"Spine", &"Chest", &"UpperChest", &"Neck", &"Head"]
const LEGS := {
	&"Left": [&"LeftUpperLeg", &"LeftLowerLeg", &"LeftFoot", &"LeftToes"],
	&"Right": [&"RightUpperLeg", &"RightLowerLeg", &"RightFoot", &"RightToes"],
}
const FINGERS: Array[String] = ["ThumbMetacarpal", "ThumbProximal", "ThumbDistal",
	"IndexProximal", "IndexIntermediate", "IndexDistal", "MiddleProximal", "MiddleIntermediate",
	"MiddleDistal", "RingProximal", "RingIntermediate", "RingDistal", "LittleProximal",
	"LittleIntermediate", "LittleDistal"]

var _skeleton: Skeleton3D
var _rest_global: Array[Transform3D] = []


func _init() -> void:
	var manifest: RefCounted = AssetManifest.open()
	var build: Variant = manifest.select("build_base_body_idle.gd", {"idle": [OUT]}, OS.get_cmdline_user_args())
	if build == null:
		quit(1)
		return
	if build.is_empty():
		quit()
		return
	_build.call_deferred(manifest)


func _build(manifest: RefCounted) -> void:
	var model := Node3D.new()
	root.add_child(model)
	var body: Node3D = load(BODY).instantiate()
	body.name = &"Model"
	model.add_child(body)
	var player := AnimationPlayer.new()
	model.add_child(player)
	player.root_node = NodePath("../Model")
	player.add_animation_library(&"", load(SOURCE_LIBRARY))
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	var library := AnimationLibrary.new()
	library.add_animation(IDLE, build_idle(player, _skeleton))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	# Keep the file's UID across rebuilds, so the output stays the same.
	var uid := ResourceLoader.get_resource_uid(OUT) if FileAccess.file_exists(OUT) else ResourceUID.INVALID_ID
	var err := ResourceSaver.save(library, OUT)
	if err == OK and uid != ResourceUID.INVALID_ID:
		err = ResourceSaver.set_uid(OUT, uid)
	model.free()
	if err != OK:
		push_error("build_base_body_idle.gd: could not write %s: %s" % [OUT, error_string(err)])
		quit(1)
		return
	print("build_base_body_idle.gd: wrote %s" % OUT)
	manifest.record([OUT], "res://tools/build_base_body_idle.gd")
	quit()


## The idle, solved on [param skeleton] (an unshaped base body) from the
## clip SOURCE as [param player] plays it there.
func build_idle(player: AnimationPlayer, skeleton: Skeleton3D) -> Animation:
	_skeleton = skeleton
	var count := skeleton.get_bone_count()
	_rest_global.resize(count)
	for bone in count:
		_rest_global[bone] = skeleton.get_bone_global_rest(bone)
	var source: Animation = player.get_animation(SOURCE)
	var frames := roundi(source.length * SLOW * FPS)

	# The clip's pose at each frame, as the base body plays it.
	var rotations: Array = []  # per frame: Array[Quaternion] per bone
	var hips_positions: Array[Vector3] = []
	var hips := skeleton.find_bone(&"Hips")
	player.play(SOURCE)
	for frame in frames:
		player.seek(frame / (FPS * SLOW), true)
		var pose: Array[Quaternion] = []
		for bone in count:
			pose.append(skeleton.get_bone_pose_rotation(bone))
		rotations.append(pose)
		hips_positions.append(skeleton.get_bone_pose_position(hips))
	player.stop()
	skeleton.reset_bone_poses()

	var means: Array[Quaternion] = []
	for bone in count:
		var per_frame: Array[Quaternion] = []
		for pose: Array[Quaternion] in rotations:
			per_frame.append(pose[bone])
		means.append(_mean(per_frame))
	var mean_hips := Vector3.ZERO
	for position in hips_positions:
		mean_hips += position / frames

	var base := _base_pose(means)
	var forward := _forward()

	var animation := Animation.new()
	animation.length = frames / FPS
	animation.loop_mode = Animation.LOOP_LINEAR
	animation.step = 1.0 / FPS
	var tracks := {}
	for bone in count:
		var track := animation.add_track(Animation.TYPE_ROTATION_3D)
		animation.track_set_path(track, NodePath("%GeneralSkeleton:" + skeleton.get_bone_name(bone)))
		tracks[bone] = track
	var hips_track := animation.add_track(Animation.TYPE_POSITION_3D)
	animation.track_set_path(hips_track, NodePath("%GeneralSkeleton:Hips"))

	var leg_bones := []
	for side: StringName in LEGS:
		for name: StringName in LEGS[side]:
			leg_bones.append(skeleton.find_bone(name))
	var feet := _feet(forward, _globals(means, mean_hips))
	var hips_base := _hips_for_knees(base, feet)
	# Lower the hips until both legs reach their feet on every frame, with
	# the knee bent at least MIN_BEND: a leg at full stretch would leave
	# its foot short of the ground.
	for _i in 20:
		var short := 0.0
		for frame in frames:
			var local: Array[Quaternion] = []
			for bone in count:
				var motion: Quaternion = (means[bone].inverse() * rotations[frame][bone]).normalized()
				local.append((base[bone] * Quaternion.IDENTITY.slerp(motion, MOTION)).normalized())
			var globals := _globals(local, hips_base + (hips_positions[frame] - mean_hips) * HIPS_MOTION)
			for side: StringName in LEGS:
				short = maxf(short, _overreach(globals, side, feet))
		if short <= 0.0:
			break
		hips_base.y -= short + 0.0005
	for frame in frames + 1:
		var pose: Array[Quaternion] = rotations[frame % frames]
		var local: Array[Quaternion] = []
		for bone in count:
			var motion := (means[bone].inverse() * pose[bone]).normalized()
			local.append((base[bone] * Quaternion.IDENTITY.slerp(motion, MOTION)).normalized())
		var hips_position := hips_base + (hips_positions[frame % frames] - mean_hips) * HIPS_MOTION
		_reach_feet(local, hips_position, feet, forward)
		var time := frame / FPS
		for bone in count:
			var key_frames: bool = bone in leg_bones or not _same(rotations, bone)
			if key_frames or frame == 0:
				animation.rotation_track_insert_key(tracks[bone], time, local[bone])
		animation.position_track_insert_key(hips_track, time, hips_position / skeleton.motion_scale)
	return animation


## Whether bone [param bone] keeps one rotation through [param rotations].
static func _same(rotations: Array, bone: int) -> bool:
	for pose: Array[Quaternion] in rotations:
		if not pose[bone].is_equal_approx(rotations[0][bone]):
			return false
	return true


## The mean of [param quaternions] (all on one side, summed, normalized):
## near enough for the small spread of an idle.
static func _mean(quaternions: Array[Quaternion]) -> Quaternion:
	var sum := Quaternion(0, 0, 0, 0)
	for q in quaternions:
		var aligned := q if q.dot(quaternions[0]) >= 0.0 else -q
		sum = Quaternion(sum.x + aligned.x, sum.y + aligned.y, sum.z + aligned.z, sum.w + aligned.w)
	return sum.normalized()


## Skeleton-space forwards: from the left ankle to its toes, level.
func _forward() -> Vector3:
	var foot := _rest_global[_skeleton.find_bone(&"LeftFoot")].origin
	var toes := _rest_global[_skeleton.find_bone(&"LeftToes")].origin
	return Vector3(toes.x - foot.x, 0.0, toes.z - foot.z).normalized()


## The pose the clip's motion plays over: each bone's local rotation.
func _base_pose(means: Array[Quaternion]) -> Array[Quaternion]:
	var count := _skeleton.get_bone_count()
	var base: Array[Quaternion] = []
	for bone in count:
		base.append(means[bone])
	# The root stays at rest: the clip's mean turn of it (about 3° back)
	# would carry the whole pose with it, and this pose places the hips
	# itself (HIPS_AHEAD).
	for bone in count:
		if _skeleton.get_bone_parent(bone) < 0:
			base[bone] = _skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
	var forward := _forward()
	var side := Vector3.UP.cross(forward).normalized()
	for name in SPINE:
		var bone := _skeleton.find_bone(name)
		var turned := _spine_global(bone, side, forward)
		var parent := _skeleton.get_bone_parent(bone)
		var parent_basis := Basis.IDENTITY if parent < 0 else _spine_global(parent, side, forward)
		base[bone] = (parent_basis.inverse() * turned).get_rotation_quaternion()
	for arm in ["Left", "Right"]:
		var shoulder := _skeleton.find_bone(arm + "Shoulder")
		base[shoulder] = _skeleton.get_bone_rest(shoulder).basis.get_rotation_quaternion()
	# The right arm, the one that holds a weapon: the clip's upper arm turned
	# the shortest way to hang as set.
	var lower := _skeleton.find_bone(&"RightLowerArm")
	for finger in FINGERS:
		var bone := _skeleton.find_bone("Right" + finger)
		if bone >= 0:
			base[bone] = _relaxed(bone, finger, means[bone])
	var hips_rest := _skeleton.get_bone_rest(_skeleton.find_bone(&"Hips")).origin
	var globals := _globals(base, hips_rest)
	var upper := _skeleton.find_bone(&"RightUpperArm")
	var out := signf(_rest_global[upper].origin.x - _rest_global[_skeleton.find_bone(&"Hips")].origin.x)
	var target := (Vector3.DOWN * cos(deg_to_rad(ARM_OUT)) + Vector3(out, 0, 0) * sin(deg_to_rad(ARM_OUT))).normalized()
	target = (target * cos(deg_to_rad(ARM_FORWARD)) + forward * sin(deg_to_rad(ARM_FORWARD))).normalized()
	var now := (globals[lower].origin - globals[upper].origin).normalized()
	var upper_global := Basis(Quaternion(now, target)) * globals[upper].basis
	base[upper] = (globals[_skeleton.get_bone_parent(upper)].basis.inverse() * upper_global).get_rotation_quaternion()
	globals = _globals(base, hips_rest)
	# The forearm and the hand keep the turn they have in the clip, in the
	# skeleton's space: the hand hangs as WeaponHold expects (its wrist bend
	# brings a carried weapon to its carry from there).
	var clip_globals := _globals(means, hips_rest)
	base[lower] = (globals[upper].basis.inverse() * clip_globals[lower].basis).get_rotation_quaternion()
	# The left arm mirrors the right: the right's turn from rest, mirrored
	# across the body's middle plane.
	globals = _globals(base, hips_rest)
	var mirror := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))
	for part: String in ["UpperArm", "LowerArm", "Hand"] + FINGERS:
		var right := _skeleton.find_bone("Right" + part)
		var left := _skeleton.find_bone("Left" + part)
		if left < 0 or right < 0:
			continue
		var turn := globals[right].basis * _rest_global[right].basis.inverse()
		var left_global := (mirror * turn * mirror) * _rest_global[left].basis
		base[left] = (globals[_skeleton.get_bone_parent(left)].basis.inverse() * left_global).get_rotation_quaternion()
		globals = _globals(base, hips_rest)
	return base


## The local rotation of the finger joint [param bone] ([param finger],
## e.g. "IndexProximal") in a relaxed hand: turned from rest about the axis
## the clip's fist ([param fist]) curls it about, by CURL degrees, or the
## thumb by THUMB_SHARE of the fist's turn.
func _relaxed(bone: int, finger: String, fist: Quaternion) -> Quaternion:
	var rest := _skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
	var turn := rest.inverse() * fist
	if finger.begins_with("Thumb"):
		return rest * Quaternion.IDENTITY.slerp(turn, THUMB_SHARE)
	for joint: int in 3:
		var name: String = ["Proximal", "Intermediate", "Distal"][joint]
		if finger.ends_with(name):
			var curl: float = CURL[finger.trim_suffix(name)][joint]
			return rest * Quaternion(turn.get_axis().normalized(), deg_to_rad(curl))
	return rest


## The skeleton-space basis of [param bone] (a spine bone or its parent)
## with the spine pitched and rolled as PITCH and ROLL say.
func _spine_global(bone: int, side: Vector3, forward: Vector3) -> Basis:
	var pitch := 0.0
	var roll := 0.0
	for name in SPINE:
		pitch += PITCH.get(name, 0.0)
		roll += ROLL.get(name, 0.0)
		if _skeleton.find_bone(name) == bone:
			# Pitching forwards turns the top towards forward (about up ×
			# forward); rolling turns the left side up (about forward, for
			# a skeleton whose left is +x).
			return Basis(side, deg_to_rad(pitch)) * Basis(forward, deg_to_rad(roll)) * _rest_global[bone].basis
	return _rest_global[bone].basis


## Each bone's skeleton-space transform for local rotations [param local],
## the rest's positions, and the hips at [param hips_position].
func _globals(local: Array[Quaternion], hips_position: Vector3) -> Array[Transform3D]:
	var count := _skeleton.get_bone_count()
	var globals: Array[Transform3D] = []
	globals.resize(count)
	var hips := _skeleton.find_bone(&"Hips")
	for bone in _parents_first():
		var origin := hips_position if bone == hips else _skeleton.get_bone_rest(bone).origin
		var transform := Transform3D(Basis(local[bone]), origin)
		var parent := _skeleton.get_bone_parent(bone)
		globals[bone] = transform if parent < 0 else globals[parent] * transform
	return globals


func _parents_first() -> Array[int]:
	var order: Array[int] = []
	var queue: Array[int] = []
	for bone in _skeleton.get_bone_count():
		if _skeleton.get_bone_parent(bone) < 0:
			queue.append(bone)
	while not queue.is_empty():
		var bone: int = queue.pop_front()
		order.append(bone)
		queue.append_array(_skeleton.get_bone_children(bone))
	return order


## Where each foot stands: {side: Transform3D of the ankle (Foot bone),
## skeleton space}.
func _feet(forward: Vector3, clip: Array[Transform3D]) -> Dictionary:
	var feet := {}
	var hips_x := _rest_global[_skeleton.find_bone(&"Hips")].origin.x
	for side: StringName in LEGS:
		var foot := _skeleton.find_bone(LEGS[side][2])
		var rest := _rest_global[foot]
		var out := signf(rest.origin.x - hips_x)
		var origin := rest.origin + Vector3(out * FOOT_SPREAD / 2.0, 0, 0)
		origin += forward * (-STAGGER / 2.0 if side == &"Left" else STAGGER / 2.0)
		# The foot pitches down as far as the clip's does, on average, so the
		# ball of the foot is on the ground, and stands at the clip's ankle
		# height. The rest's own pitch is counted: the retarget leaves the
		# rest foot pointing down, as it was modelled (#155).
		var toes := _skeleton.find_bone(LEGS[side][3])
		var along := clip[toes].origin - clip[foot].origin
		var down := atan2(-along.y, Vector2(along.x, along.z).length())
		var at_rest := _rest_global[toes].origin - rest.origin
		var level := Vector3(at_rest.x, 0.0, at_rest.z)
		down -= atan2(-at_rest.y, level.length())
		level = level.normalized()
		var pitch := Basis(level.cross(Vector3.UP).normalized(), -down)
		origin.y = clip[foot].origin.y
		# And it points straight ahead.
		var turn := Basis(Quaternion(level, forward))
		feet[side] = Transform3D(turn * pitch * rest.basis, origin)
	return feet


## Where the hips stand, at rest's place over the feet, for the knees to
## bend to KNEE with the pose [param local] and the feet at [param feet].
func _hips_for_knees(local: Array[Quaternion], feet: Dictionary) -> Vector3:
	var rest := _skeleton.get_bone_rest(_skeleton.find_bone(&"Hips")).origin
	var ahead: float = (feet[&"Left"].origin.z + feet[&"Right"].origin.z) / 2.0 + HIPS_AHEAD
	var below := rest.y - 0.3
	var above := rest.y + 0.1
	for _i in 40:
		var middle := (below + above) / 2.0
		var globals := _globals(local, Vector3(rest.x + WEIGHT_SHIFT, middle, ahead))
		var reach := 0.0
		var wanted := 0.0
		for side: StringName in LEGS:
			var thigh := _skeleton.find_bone(LEGS[side][0])
			var shin := _skeleton.find_bone(LEGS[side][1])
			var foot := _skeleton.find_bone(LEGS[side][2])
			var upper := _rest_global[shin].origin.distance_to(_rest_global[thigh].origin)
			var lower := _rest_global[foot].origin.distance_to(_rest_global[shin].origin)
			reach += globals[thigh].origin.distance_to(feet[side].origin)
			wanted += sqrt(upper * upper + lower * lower - 2.0 * upper * lower * cos(deg_to_rad(KNEE)))
		if reach > wanted:
			above = middle
		else:
			below = middle
	return Vector3(rest.x + WEIGHT_SHIFT, (below + above) / 2.0, ahead)


## How far the [param side] leg, posed as [param globals], falls short of
## reaching its foot in [param feet] with the knee bent at least MIN_BEND
## (metres; 0 or less when it reaches).
func _overreach(globals: Array[Transform3D], side: StringName, feet: Dictionary) -> float:
	var thigh := _skeleton.find_bone(LEGS[side][0])
	var shin := _skeleton.find_bone(LEGS[side][1])
	var foot := _skeleton.find_bone(LEGS[side][2])
	var upper := _rest_global[shin].origin.distance_to(_rest_global[thigh].origin)
	var lower := _rest_global[foot].origin.distance_to(_rest_global[shin].origin)
	var longest := sqrt(upper * upper + lower * lower - 2.0 * upper * lower * cos(deg_to_rad(180.0 - MIN_BEND)))
	return globals[thigh].origin.distance_to(feet[side].origin) - longest


## Sets the legs in [param local] so each foot stands where [param feet]
## puts it, with the hips at [param hips_position]: two-bone IK, the knee
## towards [param forward].
func _reach_feet(local: Array[Quaternion], hips_position: Vector3, feet: Dictionary, forward: Vector3) -> void:
	for side: StringName in LEGS:
		var globals := _globals(local, hips_position)
		var thigh := _skeleton.find_bone(LEGS[side][0])
		var shin := _skeleton.find_bone(LEGS[side][1])
		var foot := _skeleton.find_bone(LEGS[side][2])
		var hip := globals[thigh].origin
		var ankle: Vector3 = feet[side].origin
		var upper := _rest_global[shin].origin.distance_to(_rest_global[thigh].origin)
		var lower := _rest_global[foot].origin.distance_to(_rest_global[shin].origin)
		var reach := clampf(hip.distance_to(ankle), 0.001, upper + lower - 0.0001)
		var along := (ankle - hip).normalized()
		var pole := (forward - along * forward.dot(along)).normalized()
		# The knee: law of cosines along the hip-to-ankle line.
		var a := (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
		var h := sqrt(maxf(upper * upper - a * a, 0.0))
		var knee := hip + along * a + pole * h
		var thigh_global := _aim(_rest_global[thigh].basis, _rest_global[thigh].origin, _rest_global[shin].origin,
				hip, knee, forward)
		var shin_global := _aim(_rest_global[shin].basis, _rest_global[shin].origin, _rest_global[foot].origin,
				knee, ankle, forward)
		var parent := globals[_skeleton.get_bone_parent(thigh)].basis
		local[thigh] = (parent.inverse() * thigh_global).get_rotation_quaternion()
		local[shin] = (thigh_global.inverse() * shin_global).get_rotation_quaternion()
		var foot_global: Basis = feet[side].basis
		local[foot] = (shin_global.inverse() * foot_global).get_rotation_quaternion()
		var toes := _skeleton.find_bone(LEGS[side][3])
		if toes >= 0:
			local[toes] = _skeleton.get_bone_rest(toes).basis.get_rotation_quaternion()


## [param rest_basis] turned so the segment that ran from [param rest_from]
## to [param rest_to] runs from [param from] to [param to], its forward
## side towards [param forward].
static func _aim(rest_basis: Basis, rest_from: Vector3, rest_to: Vector3, from: Vector3, to: Vector3,
		forward: Vector3) -> Basis:
	var frame_from := _frame((rest_to - rest_from).normalized(), forward)
	var frame_to := _frame((to - from).normalized(), forward)
	return (frame_to * frame_from.inverse() * rest_basis).orthonormalized()


## An orthonormal basis with Y along [param along] and Z towards
## [param forward].
static func _frame(along: Vector3, forward: Vector3) -> Basis:
	var z := (forward - along * forward.dot(along)).normalized()
	var x := along.cross(z).normalized()
	return Basis(x, along, z)
