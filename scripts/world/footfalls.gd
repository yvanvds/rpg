class_name Footfalls
extends RefCounted
## Says when a character puts a foot down, where and how hard (#335; docs/design/world-building.md, "Tracks in
## snow and sand"), from the bones as the animation has them: so it follows the gait, whatever clip plays. For
## [GroundTracks], which asks it once a frame.
##
## A foot is down when the ball of it is near the ground that the character stands on and stays behind as the character
## goes on, and it counts once, until it is lifted again. It does not know what ground that is.

## The group of the characters whose feet leave tracks besides the player's.
const GROUP := &"leaves_tracks"
## The bones of the ankle and the ball of each foot, left and right, on the rigs there are (CharacterAnimations).
const RIGS: Array[Array] = [
	[&"LeftFoot", &"LeftToes", &"RightFoot", &"RightToes"],
	[&"foot.l", &"toes.l", &"foot.r", &"toes.r"],
]
## These lengths are the base body's: a smaller race's go by its size (CharacterAppearance.size_of).
## Metres that the ball of a foot is above where it is at rest: from the first down it is on the ground, from the second
## up it is lifted.
const DOWN := 0.03
const LIFTED := 0.055
## A foot that goes along with at least the first share of the character's speed doesn't come down, however low it is, and with
## the second it is lifted. Measured over so many seconds at least, and not when the character goes slower than so many m/s.
const ALONG := 0.6
const LEFT := 0.9
const MEASURED := 0.02
const STANDS := 0.5
## A foot that slides or turns this far on the ground, in metres and radians, leaves another print there.
const SLID := 0.13
## And while the character walks: the feet of a gait that doesn't fit its speed glide, those of the KayKit walk by 0.46 m.
const SLID_WALKING := 0.55
const TURNED := 0.5
## A foot that is down and points this far down (the y of its direction) stands on its toes, about to be lifted: it leaves
## no other print, though it seems to turn round where it tips over.
const ON_TOES := -0.8
## The length of a foot against that from the ankle to the ball, and how far the ball is before its middle, against its length.
const LENGTH := 2.0
const BALL := 0.2
## Seconds in the air after which it is a landing, and for how long the feet then come down harder.
const FELL := 0.18
const LANDS := 0.3


## A foot that comes down.
class Fall:
	## The middle of the foot, on the ground the character stands on, and which way its toes point (x, z).
	var place: Vector3
	var way: Vector2
	var left: bool
	## Metres from the heel to the toes.
	var length: float
	## 1 for a walk, up to 1.5 for a run and 2 for a landing; less where it only slides.
	var force := 1.0
	## How fast the character goes, in m/s.
	var speed := 0.0


class _Foot:
	var ankle: int
	var ball: int
	var left: bool
	## How high the ball is at rest, and how far from the ankle.
	var rests_at: float
	var length: float
	var down := false
	var goes_along := false
	var was := Vector2.INF
	## Where it last left a print.
	var place := Vector2.INF
	var way := Vector2.ZERO


var character: CharacterBody3D

var _skeleton: Skeleton3D
var _feet: Array[_Foot] = []
var _in_air := 0.0
var _since_landing := INF
var _hardest := 0.0
var _was := Vector2.INF
var _measured := 0.0


func _init(who: CharacterBody3D) -> void:
	character = who


## The feet that came down since the last time, [param delta] seconds ago.
func step(delta: float) -> Array[Fall]:
	var falls: Array[Fall] = []
	if not is_instance_valid(_skeleton) or not _skeleton.is_inside_tree():
		_find_feet()
	# Flying (the walk on the continent), and in the water.
	var walks: bool = character.is_physics_processing() and character.get(&"swimming") != true and character.get(&"climbing") != true
	_in_air = 0.0 if character.is_on_floor() and walks else _in_air + delta
	if _in_air > 0.0:
		_hardest = maxf(_hardest, _in_air)
		if _in_air > FELL or not walks:
			for foot in _feet:
				foot.down = false
			return falls
	elif _hardest > 0.0:
		if _hardest > FELL and walks:
			_since_landing = 0.0
		_hardest = 0.0
	_since_landing += delta
	var drawn := character.get_global_transform_interpolated().origin - character.global_position
	var speed := Vector2(character.velocity.x, character.velocity.z).length()
	var body := _skeleton.global_transform if _skeleton != null else Transform3D.IDENTITY
	_see_which_go_along(delta, body, drawn)
	var size := CharacterAppearance.size_of(_skeleton)
	for foot in _feet:
		var ankle := _skeleton.get_bone_global_pose(foot.ankle).origin
		var ball := _skeleton.get_bone_global_pose(foot.ball).origin
		var above := ball.y - foot.rests_at
		if foot.goes_along or above > (LIFTED if foot.down else DOWN) * size:
			foot.down = false
			continue
		var toward := body.basis * (ball - ankle)
		var way := Vector2(toward.x, toward.z)
		if way.length() < 0.02 or (foot.down and toward.normalized().y < ON_TOES):
			continue
		way = way.normalized()
		var at := body * ball
		var place := Vector2(at.x, at.z) + Vector2(drawn.x, drawn.z) - way * BALL * foot.length
		var slides := foot.down
		foot.down = true
		# One that touches the ground twice in a step stands in its own print; but who jumps on the spot lands in it.
		if (slides or _since_landing >= LANDS) and foot.place.distance_to(place) < (SLID_WALKING if speed > STANDS else SLID) * size \
				and absf(foot.way.angle_to(way)) < TURNED:
			continue
		foot.place = place
		foot.way = way
		var fall := Fall.new()
		fall.place = Vector3(place.x, character.global_position.y, place.y)
		fall.way = way
		fall.left = foot.left
		fall.length = foot.length
		fall.speed = speed
		fall.force = 0.6 if slides else 2.0 if _since_landing < LANDS else lerpf(1.0, 1.5, smoothstep(2.0, 5.0, speed))
		falls.append(fall)
	return falls


func _see_which_go_along(delta: float, body: Transform3D, drawn: Vector3) -> void:
	_measured += delta
	if _measured < MEASURED:
		return
	var here := Vector2(character.global_position.x + drawn.x, character.global_position.z + drawn.z)
	var moved := here.distance_to(_was) if _was.is_finite() else 0.0
	for foot in _feet:
		var at := body * _skeleton.get_bone_global_pose(foot.ball).origin + drawn
		var place := Vector2(at.x, at.z)
		foot.goes_along = moved > STANDS * _measured and foot.was.is_finite() and foot.was.distance_to(place) > (LEFT if foot.down else ALONG) * moved
		foot.was = place
	_was = here
	_measured = 0.0


func _find_feet() -> void:
	_feet.clear()
	_skeleton = null
	for node: Skeleton3D in character.find_children("*", "Skeleton3D", true, false):
		for bones: Array in RIGS:
			if bones.any(func(bone: StringName) -> bool: return node.find_bone(bone) < 0):
				continue
			_skeleton = node
			for side in 2:
				var foot := _Foot.new()
				foot.ankle = node.find_bone(bones[2 * side])
				foot.ball = node.find_bone(bones[2 * side + 1])
				foot.left = side == 0
				var ball := node.get_bone_global_rest(foot.ball).origin
				foot.rests_at = ball.y
				foot.length = LENGTH * (ball - node.get_bone_global_rest(foot.ankle).origin).length()
				_feet.append(foot)
			return
