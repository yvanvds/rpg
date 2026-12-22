extends GutTest
## The Universal Animation Library's clips keep the posture they have on the
## library's own mannequin when they play on the base body (#155;
## docs/design/player-character.md, "Animation"). Both are retargeted at import
## onto SkeletonProfileHumanoid with the silhouette fix; its settings decide how
## each bone's turn carries over from one rig to the other.
##
## The mannequin is read straight from the library's .glb (GLTFDocument), so
## it plays the clips as they were made, with no retarget. Through the
## library's idle, the walk and the run (the jog):
##
## - the head stands as far ahead of the ankles as on the mannequin, over
##   the hip height, within LEAN_TOLERANCE, on average over the cycle;
## - each limb and the neck point as on the mannequin, within LIMB_TOLERANCE
##   degrees, on every point checked;
## - the upper back (from the Chest joint to the neck) leans as on the
##   mannequin, within BACK_TOLERANCE degrees, on every point checked;
## - each clavicle turns against the ribcage, away from its rest, as on the
##   mannequin, within SHOULDER_TOLERANCE degrees, on every point checked.
##
## Before #155 the fix's threshold (15°) straightened different bones on the
## two rigs, and the base body's head stood 0.13-0.14 hip heights further
## forwards in every clip, its neck 13° off and its upper back 8-11°. The
## clavicles were 38° off: the mannequin was modelled with its clavicles
## running 38° back from the sternum, the body with its clavicles straight
## out, and a fix that straightens both makes the clips swing the body's
## shoulders back by that much.

const LIBRARY := "res://assets/quaternius_universal_animation_library/UAL1_Standard.glb"
const BONE_MAP := preload("res://assets/characters/bone_maps/quaternius_ual.tres")
const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
## The library's clips checked, by their name on the base body (the game's
## "walk" and "run" play the last two; its idle is built from the first).
const CLIPS: Array[StringName] = [&"Idle", &"Walk", &"Jog_Fwd"]
const LEAN_TOLERANCE := 0.03
const LIMB_TOLERANCE := 3.0
const BACK_TOLERANCE := 5.0
const SHOULDER_TOLERANCE := 5.0
## Points of each cycle checked.
const SHARES := 24
## Bone -> the bone its direction runs to (profile names): the limbs and the
## neck, which the silhouette fix aligns on both rigs. Not the feet: it
## leaves them as modelled, as the two rigs' balls sit differently over
## their soles (docs/design/player-character.md, "Animation").
const SEGMENTS := {
	&"Neck": &"Head",
	&"LeftUpperArm": &"LeftLowerArm", &"LeftLowerArm": &"LeftHand",
	&"RightUpperArm": &"RightLowerArm", &"RightLowerArm": &"RightHand",
	&"LeftUpperLeg": &"LeftLowerLeg", &"LeftLowerLeg": &"LeftFoot",
	&"RightUpperLeg": &"RightLowerLeg", &"RightLowerLeg": &"RightFoot",
}


## A rig to measure: its skeleton, its AnimationPlayer, the skeleton's name
## for each profile bone, and the player's name for each clip.
class Rig:
	var skeleton: Skeleton3D
	var player: AnimationPlayer
	var bones := {}
	var clips := {}

	## The skeleton-space position of profile bone [param bone] as posed.
	func joint(bone: StringName) -> Vector3:
		return skeleton.get_bone_global_pose(skeleton.find_bone(bones.get(bone, bone))).origin

	## The same at rest.
	func rest(bone: StringName) -> Vector3:
		return skeleton.get_bone_global_rest(skeleton.find_bone(bones.get(bone, bone))).origin

	func seek(clip: StringName, share: float) -> void:
		var animation := player.get_animation(clips[clip])
		player.play(clips[clip])
		player.seek(animation.length * share, true)

	## The ribcage's frame, posed or at rest: rigid with the UpperChest bone,
	## whose children the Neck and Shoulder joints are. Up runs from the
	## UpperChest joint to the neck, the side from the right clavicle's
	## origin to the left's, forward is +z at rest.
	func ribcage(at_rest: bool) -> Basis:
		var at := rest if at_rest else joint
		var up: Vector3 = (at.call(&"Neck") - at.call(&"UpperChest")).normalized()
		var side: Vector3 = at.call(&"LeftShoulder") - at.call(&"RightShoulder")
		side = (side - up * up.dot(side)).normalized()
		return Basis(side, up, side.cross(up))

	## The [param side] clavicle (Shoulder to UpperArm) in the ribcage's
	## frame: how far it turns forwards (x) and up (y) from straight out,
	## in degrees.
	func clavicle(side: String, at_rest: bool) -> Vector2:
		var at := rest if at_rest else joint
		var frame := ribcage(at_rest)
		var along: Vector3 = at.call(StringName(side + "UpperArm")) - at.call(StringName(side + "Shoulder"))
		var out := frame.x if side == "Left" else -frame.x
		return Vector2(rad_to_deg(atan2(along.dot(frame.z), along.dot(out))),
				rad_to_deg(atan2(along.dot(frame.y), along.dot(out))))

	## How far the upper back leans forwards, in degrees: the line from the
	## Chest joint to the neck, from straight up.
	func back() -> float:
		var line := joint(&"Neck") - joint(&"Chest")
		return rad_to_deg(atan2(line.z, line.y))

	## How far the head stands ahead of the ankles (the body faces +z), over
	## the hip joints' height above the ankles at rest.
	func lean() -> float:
		var hip := (rest(&"LeftUpperLeg").y + rest(&"RightUpperLeg").y - rest(&"LeftFoot").y - rest(&"RightFoot").y) / 2.0
		return (joint(&"Head").z - (joint(&"LeftFoot").z + joint(&"RightFoot").z) / 2.0) / hip


func _mannequin() -> Rig:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	assert_eq(document.append_from_file(ProjectSettings.globalize_path(LIBRARY), state), OK, "reads the library")
	var scene: Node = document.generate_scene(state)
	add_child_autofree(scene)
	var rig := Rig.new()
	rig.skeleton = scene.find_children("*", "Skeleton3D", true, false)[0]
	rig.player = scene.find_children("*", "AnimationPlayer", true, false)[0]
	var profile := BONE_MAP.profile
	for i in profile.bone_size:
		rig.bones[profile.get_bone_name(i)] = BONE_MAP.get_skeleton_bone_name(profile.get_bone_name(i))
	# The import strips the "_Loop" suffix the .glb's looping clips carry.
	for clip in CLIPS:
		rig.clips[clip] = clip if rig.player.has_animation(clip) else StringName(clip + "_Loop")
	return rig


func _base_body() -> Rig:
	var model: Node3D = BASE_BODY.instantiate()
	add_child_autofree(model)
	var rig := Rig.new()
	rig.skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	rig.player = CharacterAnimations.find_player(model)
	for clip in CLIPS:
		rig.clips[clip] = clip
	return rig


func test_both_rigs_face_the_same_way_and_have_the_clips() -> void:
	for rig: Rig in [_mannequin(), _base_body()]:
		var forward := rig.rest(&"LeftToes") - rig.rest(&"LeftFoot")
		assert_gt(forward.z, absf(forward.x) * 5.0, "the feet point to +z")
		for clip in CLIPS:
			assert_true(rig.player.has_animation(rig.clips[clip]), "has %s" % clip)


func test_the_head_stands_over_the_feet_as_on_the_mannequin() -> void:
	var mannequin := _mannequin()
	var body := _base_body()
	for clip in CLIPS:
		var leans := []
		for rig: Rig in [mannequin, body]:
			var lean := 0.0
			for i in SHARES:
				rig.seek(clip, float(i) / SHARES)
				lean += rig.lean() / SHARES
			leans.append(lean)
		assert_almost_eq(leans[1], leans[0], LEAN_TOLERANCE,
				"%s: the head %.3f hip heights ahead of the ankles, on the mannequin %.3f" % [clip, leans[1], leans[0]])


func test_the_limbs_and_neck_point_as_on_the_mannequin() -> void:
	var mannequin := _mannequin()
	var body := _base_body()
	for clip in CLIPS:
		var worst := {}
		for i in SHARES:
			mannequin.seek(clip, float(i) / SHARES)
			body.seek(clip, float(i) / SHARES)
			for bone: StringName in SEGMENTS:
				var on_mannequin := mannequin.joint(SEGMENTS[bone]) - mannequin.joint(bone)
				var on_body := body.joint(SEGMENTS[bone]) - body.joint(bone)
				worst[bone] = maxf(worst.get(bone, 0.0), rad_to_deg(on_mannequin.angle_to(on_body)))
		for bone: StringName in SEGMENTS:
			assert_lt(worst[bone], LIMB_TOLERANCE, "%s: %s within %.1f° of the mannequin's" % [clip, bone, worst[bone]])


## The upper back leans as on the mannequin. The two rigs split the spine
## differently (the body's UpperChest bone is twice the mannequin's), so the
## line from the Chest joint to the neck is compared: on both it runs from
## the bottom of the ribcage to the top.
func test_the_upper_back_leans_as_on_the_mannequin() -> void:
	var mannequin := _mannequin()
	var body := _base_body()
	for clip in CLIPS:
		var worst := 0.0
		for i in SHARES:
			mannequin.seek(clip, float(i) / SHARES)
			body.seek(clip, float(i) / SHARES)
			worst = maxf(worst, absf(body.back() - mannequin.back()))
		assert_lt(worst, BACK_TOLERANCE, "%s: the upper back within %.1f° of the mannequin's" % [clip, worst])


## The clavicles move against the ribcage as the mannequin's do, from each
## rig's own rest: the clips neither pull the body's shoulder blades back
## nor push them forwards.
func test_the_shoulders_turn_with_the_ribcage_as_on_the_mannequin() -> void:
	var mannequin := _mannequin()
	var body := _base_body()
	for clip in CLIPS:
		var worst := Vector2.ZERO
		for i in SHARES:
			mannequin.seek(clip, float(i) / SHARES)
			body.seek(clip, float(i) / SHARES)
			for side in ["Left", "Right"]:
				var on_mannequin := mannequin.clavicle(side, false) - mannequin.clavicle(side, true)
				var on_body := body.clavicle(side, false) - body.clavicle(side, true)
				worst = worst.max((on_body - on_mannequin).abs())
		assert_lt(worst.x, SHOULDER_TOLERANCE, "%s: the clavicles turn forwards or back within %.1f° of the mannequin's" % [clip, worst.x])
		assert_lt(worst.y, SHOULDER_TOLERANCE, "%s: and up or down within %.1f° of the mannequin's" % [clip, worst.y])
