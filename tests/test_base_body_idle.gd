extends GutTest
## The base body's idle (#109; docs/DESIGN.md, "Animation"): a relaxed,
## upright stance built by tools/build_base_body_idle.gd from the Universal
## Animation Library's idle, which the player, the base-body NPCs and the
## creator play for "idle".
##
## At the three race presets, through the whole cycle: the head and the
## shoulders stand over the hips, not ahead of them; the feet stand about
## hip-width apart, side by side, pointing straight ahead, and stay
## planted, the ball of each foot on the ground and the ankles level; the
## knees are soft, not locked and not crouched; and the hands hang
## relaxed, neither clenched nor curled to grip. The library's own idle
## (the first one) fails each of the stance checks.

const BASE_BODY := preload("res://scenes/characters/base_body.tscn")
const LIBRARY := "res://assets/characters/animations/base_body_idle.res"
const IDLE := &"base_body/Idle"
## The library's idle, before #109.
const LIBRARY_IDLE := &"Idle"
const RACES: Array[String] = ["human", "elf", "dwarf"]
## Points of the cycle checked.
const SHARES := 8


func _model(race: String) -> Node3D:
	var model: Node3D = BASE_BODY.instantiate()
	add_child_autofree(model)
	CharacterAppearance.preset(race).apply(model)
	return model


func _skeleton(model: Node) -> Skeleton3D:
	return model.find_children("*", "Skeleton3D", true, false)[0]


## Skeleton-space positions of the joints [param bones] of [param model]
## with [param clip] at [param time].
func _joints(model: Node, clip: StringName, time: float, bones: Array) -> Dictionary:
	var player := CharacterAnimations.find_player(model)
	player.play(clip)
	player.seek(time, true)
	var skeleton := _skeleton(model)
	var joints := {}
	for bone: String in bones:
		joints[bone] = skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin
	return joints


## How the stance stands: {"head", "shoulders"}: how far ahead of the hips
## the head and the neck stand; "width": the ankles' spread over the hip
## joints'; "stagger": one ankle ahead of the other; "knee": the more bent
## knee's angle (degrees, 180 straight); each length over the hip height.
func _stance(model: Node, clip: StringName, time: float) -> Dictionary:
	var j := _joints(model, clip, time, ["Hips", "Neck", "Head", "LeftUpperLeg", "RightUpperLeg",
			"LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot"])
	var ankles: Vector3 = (j.LeftFoot + j.RightFoot) / 2.0
	var hip: float = (j.LeftUpperLeg.y + j.RightUpperLeg.y) / 2.0 - ankles.y
	var knee := 180.0
	for side in ["Left", "Right"]:
		var thigh: Vector3 = j[side + "LowerLeg"] - j[side + "UpperLeg"]
		var shin: Vector3 = j[side + "Foot"] - j[side + "LowerLeg"]
		knee = minf(knee, 180.0 - rad_to_deg(thigh.angle_to(shin)))
	return {
		"head": (j.Head.z - j.Hips.z) / hip,
		"shoulders": (j.Neck.z - j.Hips.z) / hip,
		"width": absf(j.LeftFoot.x - j.RightFoot.x) / absf(j.LeftUpperLeg.x - j.RightUpperLeg.x),
		"stagger": absf(j.LeftFoot.z - j.RightFoot.z) / hip,
		"knee": knee,
	}


func test_the_base_body_plays_the_relaxed_idle() -> void:
	var model := _model("human")
	var player := CharacterAnimations.find_player(model)
	assert_eq(CharacterAnimations.clip_for(player, &"idle"), IDLE)
	assert_eq(player.get_animation_library(&"base_body").resource_path, LIBRARY)
	assert_eq(player.get_animation(IDLE).loop_mode, Animation.LOOP_LINEAR, "it loops")
	assert_true(CharacterAnimations.play(player, &"idle"))
	assert_eq(player.current_animation, String(IDLE))


func test_it_stands_upright_over_feet_a_hip_apart_on_soft_knees() -> void:
	for race in RACES:
		var model := _model(race)
		var length := CharacterAnimations.find_player(model).get_animation(IDLE).length
		for i in SHARES:
			var stance := _stance(model, IDLE, length * i / SHARES)
			var label := "%s at %d%%" % [race, 100 * i / SHARES]
			assert_between(stance.head, -0.05, 0.1, "%s: the head over the hips" % label)
			assert_between(stance.shoulders, -0.05, 0.05, "%s: the shoulders over the hips" % label)
			assert_lt(stance.width, 1.4, "%s: the feet about hip-width apart" % label)
			assert_lt(stance.stagger, 0.1, "%s: the feet side by side" % label)
			assert_between(stance.knee, 145.0, 175.0, "%s: soft knees (%.0f°)" % [label, stance.knee])
	# The library's idle, which this replaces, is the braced one. Its head
	# stands 0.06 hip heights ahead of the hips (over 0.1 before the
	# retarget stopped bending the base body forwards, #155).
	var old := _stance(_model("human"), LIBRARY_IDLE, 0.0)
	assert_gt(old.head, 0.05, "the library's idle pushes the head forwards")
	assert_gt(old.width, 1.4, "and stands wide")
	assert_gt(old.stagger, 0.1, "with one foot ahead")


func test_the_feet_stay_planted_through_the_cycle() -> void:
	var model := _model("human")
	var length := CharacterAnimations.find_player(model).get_animation(IDLE).length
	var start := _joints(model, IDLE, 0.0, ["LeftFoot", "RightFoot"])
	for i in range(1, SHARES):
		var now := _joints(model, IDLE, length * i / SHARES, ["LeftFoot", "RightFoot"])
		for foot: String in start:
			assert_lt(now[foot].distance_to(start[foot]), 0.01, "%s at %d%%" % [foot, 100 * i / SHARES])


## The base body's rest pitches the foot about 25° down from the ankle to
## the ball of the foot (the toes' joint), as it was modelled (#155). The
## library's clips pitch it down about 30°, and put the ball on the
## ground: this idle puts it where the library's idle does, on
## the ground on every body (the dwarf's too, #156). Both feet point
## straight ahead, neither turned in nor out.
func test_the_feet_point_straight_ahead_ball_on_the_ground_ankles_level() -> void:
	var library_pitch := 0.0
	for race in RACES:
		var model := _model(race)
		var length := CharacterAnimations.find_player(model).get_animation(IDLE).length
		var old := _joints(model, LIBRARY_IDLE, 0.0, ["LeftFoot", "LeftToes"])
		library_pitch = rad_to_deg(asin((old.LeftFoot.y - old.LeftToes.y) / old.LeftFoot.distance_to(old.LeftToes)))
		for i in SHARES:
			var label := "%s at %d%%" % [race, 100 * i / SHARES]
			var j := _joints(model, IDLE, length * i / SHARES, ["LeftFoot", "LeftToes", "RightFoot", "RightToes"])
			for side in ["Left", "Right"]:
				var ankle: Vector3 = j[side + "Foot"]
				var ball: Vector3 = j[side + "Toes"]
				assert_almost_eq(ball.y, old.LeftToes.y, 0.01, "%s: the ball of the %s foot as low as the library's" % [label, side])
				assert_between(ball.y, -0.01, 0.01, "%s: the ball of the %s foot on the ground" % [label, side])
				var pitch := rad_to_deg(asin((ankle.y - ball.y) / ankle.distance_to(ball)))
				assert_almost_eq(pitch, library_pitch, 5.0, "%s: the %s foot pitched as the library's" % [label, side])
				# The foot points straight ahead (the body faces +z, its
				# left is +x): positive turns the toes out.
				var out := 1.0 if side == "Left" else -1.0
				var turn := rad_to_deg(atan2((ball.x - ankle.x) * out, ball.z - ankle.z))
				assert_between(turn, -3.0, 3.0, "%s: the %s foot points straight ahead (%.1f°)" % [label, side, turn])
			assert_almost_eq(j.LeftFoot.y, j.RightFoot.y, 0.005, "%s: the ankles level" % label)
	assert_gt(library_pitch, 20.0, "the library's idle pitches the foot down")


func test_the_hands_hang_open() -> void:
	var model := _model("human")
	var skeleton := _skeleton(model)
	var player := CharacterAnimations.find_player(model)
	for side in ["Left", "Right"]:
		for finger in ["Thumb", "Index", "Middle", "Little"]:
			var joints := ["Metacarpal", "Proximal", "Distal"] if finger == "Thumb" else ["Proximal", "Intermediate", "Distal"]
			var curl := func(clip: StringName) -> float:
				player.play(clip)
				player.seek(0.0, true)
				var bend := 0.0
				for joint: String in joints:
					var bone := skeleton.find_bone(side + finger + joint)
					bend += skeleton.get_bone_pose_rotation(bone).angle_to(skeleton.get_bone_rest(bone).basis.get_rotation_quaternion())
				return rad_to_deg(bend)
			var fist: float = curl.call(LIBRARY_IDLE)
			var relaxed: float = curl.call(IDLE)
			var label := "%s %s" % [side, finger.to_lower()]
			assert_lt(relaxed, fist * 0.4, "%s: curls %.0f°, the library's fist %.0f°: not a grip" % [label, relaxed, fist])
			assert_gt(relaxed, 15.0, "%s: and still curls a little, as a hand at rest" % label)
