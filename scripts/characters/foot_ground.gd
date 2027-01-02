class_name FootGround
extends SkeletonModifier3D
## Stands a character's feet on the ground that is under them, on a slope, a step or a stone (#392;
## docs/design/player-character.md, "Feet on the ground"), layered over whatever clip plays.
##
## The clips are made for flat ground as high as the character's collision shape, and that touches a slope at its side: the
## body then hovers over the ground under its middle. So this brings the body to the ground under its middle,
## and each foot as high over the ground under it, and as level with that, as the clip has it over a flat floor. The knees
## bend for it, and where a leg that stands is too short, the hips come down a little.
##
## It moves only what is seen, in the renderer's time: whoever reads the bones otherwise ([Footfalls], [Gaze]) gets the clip's.
## The feet keep the clip's place seen from above, so prints and strides are where they were.
##
## [method put_on] puts it on a model that a [CharacterBody3D] walks with. In the air, in the water and on a ladder it does nothing.

const NODE := "FootGround"
## The bones of the hips, and of the thigh, the shin, the foot and the toes of each leg, on the rigs there are
## (CharacterAnimations).
const RIGS: Array[Dictionary] = [
	{"hips": &"Hips", "legs": [[&"LeftUpperLeg", &"LeftLowerLeg", &"LeftFoot", &"LeftToes"],
			[&"RightUpperLeg", &"RightLowerLeg", &"RightFoot", &"RightToes"]]},
	{"hips": &"hips", "legs": [[&"upperleg.l", &"lowerleg.l", &"foot.l", &"toes.l"],
			[&"upperleg.r", &"lowerleg.r", &"foot.r", &"toes.r"]]},
]
## Metres that the ground under the body's middle or a foot may be above or below the character, or it is something else: a
## table beside them, the floor under the edge that they stand on.
const REACH := 0.45
## Steeper ground than this (the y of its normal) is the side of something: a foot doesn't lie along it.
const STEEPEST := 0.6
## How soon the body and the feet follow a step in the ground, a second. A slope they follow at once.
const QUICKNESS := 14.0
## Seconds in which it begins when the character lands, and ends when they jump.
const EASES := 0.12
## The hips come down so that a leg that stands is no longer than this share of its length, but no further than so many metres.
const STRETCH := 0.99
const LOWERS := 0.25
## Metres that the ball of a foot is above where it is at rest, where it still stands, and where it doesn't any more: for a
## body of the base body's size (CharacterAppearance.size_of).
const STANDS := 0.03
const SWINGS := 0.12
## Metres in a frame that are no walk: the character was put somewhere else.
const PUT := 1.0


## The ground under a point that moves.
class _Ground:
	var height := NAN
	var normal := Vector3.UP
	var place := Vector3.ZERO

	## Goes on to [param at] over ground that is [param now] high there.
	func follow(at: Vector3, now: float, its_normal: Vector3, delta: float) -> void:
		var moved := at - place
		place = at
		if is_nan(height) or moved.length() > PUT:
			height = now
			normal = its_normal
			return
		var share := 1.0 - exp(-QUICKNESS * delta)
		normal = normal.lerp(its_normal, share).normalized()
		# Along the slope at once, and only what is left is a step.
		height = lerpf(height - (its_normal.x * moved.x + its_normal.z * moved.z) / its_normal.y, now, share)


class _Leg:
	var thigh: int
	var shin: int
	var foot: int
	var toes: int
	## How high the ball of the foot is at rest.
	var rests_at: float
	var ground := _Ground.new()


var character: CharacterBody3D

var _size := 1.0
var _hips := -1
var _legs: Array[_Leg] = []
var _middle := _Ground.new()
## From 0 (the clip's pose) to 1.
var _amount := 0.0
var _lowered := 0.0


## Has [param model], which [param who] walks with, stand on the ground. Null for a model without the bones of a rig.
static func put_on(model: Node, who: CharacterBody3D) -> FootGround:
	var skeleton := Gaze.skeleton_of(model)
	if skeleton == null:
		return null
	var found := skeleton.get_node_or_null(NODE) as FootGround
	if found == null:
		found = FootGround.new()
		found.name = NODE
		if not found._find_bones(skeleton):
			found.free()
			return null
		# After the ToeGround, which fits the feet to a flat floor.
		skeleton.add_child(found)
	found.character = who
	found._size = CharacterAppearance.size_of(skeleton)
	return found


## How far the body is moved down now, in metres, below where the character is.
func get_lowered() -> float:
	return (_lowered - _middle.height + _middle.place.y) * _amount if is_finite(_middle.height) else 0.0


func _find_bones(skeleton: Skeleton3D) -> bool:
	for rig in RIGS:
		_hips = skeleton.find_bone(rig.hips)
		_legs.clear()
		for names: Array in rig.legs:
			var bones := names.map(func(bone: StringName) -> int: return skeleton.find_bone(bone))
			if _hips < 0 or -1 in bones:
				break
			var leg := _Leg.new()
			leg.thigh = bones[0]
			leg.shin = bones[1]
			leg.foot = bones[2]
			leg.toes = bones[3]
			leg.rests_at = skeleton.get_bone_global_rest(leg.toes).origin.y
			_legs.append(leg)
		if _legs.size() == 2:
			return true
	return false


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or not is_instance_valid(character) or not character.is_inside_tree():
		return
	var stands: bool = character.is_on_floor() and character.get(&"swimming") != true and character.get(&"climbing") != true
	_amount = move_toward(_amount, 1.0 if stands else 0.0, delta / EASES)
	if _amount == 0.0:
		_middle.height = NAN
		for leg in _legs:
			leg.ground.height = NAN
		_lowered = 0.0
		return
	# As they are drawn, between two steps of the physics.
	var at := character.get_global_transform_interpolated().origin
	var body := skeleton.get_global_transform_interpolated()
	var size := body.basis.get_scale().y
	var turned := body.basis.orthonormalized()
	_find_ground(_middle, at, at.y, Vector3.UP, delta)
	var down := _middle.height - at.y
	var soles: Array[Transform3D] = []
	var wanted := 0.0
	for leg in _legs:
		var foot := skeleton.get_bone_global_pose(leg.foot)
		var ball := skeleton.get_bone_global_pose(leg.toes).origin
		var under := body * ball
		_find_ground(leg.ground, Vector3(under.x, at.y, under.z), _middle.height, _middle.normal, delta)
		# The foot as it is over a flat floor, laid on the slope at its ball.
		var normal := (turned.inverse() * leg.ground.normal).normalized()
		var tilt := Basis(Quaternion(Vector3.UP, normal))
		var lifted := Vector3(ball.x, (leg.ground.height - at.y) / size + ball.y / normal.y, ball.z)
		var sole := Transform3D(tilt * foot.basis, lifted + tilt * (foot.origin - ball))
		soles.append(sole)
		var hip := skeleton.get_bone_global_pose(leg.thigh).origin + Vector3.UP * down / size
		var planted := 1.0 - smoothstep(STANDS * _size, SWINGS * _size, ball.y - leg.rests_at)
		wanted = maxf(wanted, planted * _too_far(hip, sole.origin, STRETCH * _length(skeleton, leg)) * size)
	_lowered = lerpf(_lowered, minf(wanted, LOWERS), 1.0 - exp(-QUICKNESS * delta))
	var hips := skeleton.get_bone_global_pose(_hips)
	hips.origin.y += (down - _lowered) / size * _amount
	var before := _legs.map(func(leg: _Leg) -> Transform3D: return skeleton.get_bone_global_pose(leg.foot))
	skeleton.set_bone_global_pose(_hips, hips)
	for i in _legs.size():
		_reach(skeleton, _legs[i], (before[i] as Transform3D).interpolate_with(soles[i], _amount))


## Has [param ground] follow what is under [param at], a point as high as the character. Where that is nothing they could stand
## on, it is [param otherwise] high.
func _find_ground(ground: _Ground, at: Vector3, otherwise: float, its_normal: Vector3, delta: float) -> void:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * REACH, at + Vector3.DOWN * REACH,
			character.collision_mask, [character.get_rid()])
	var hit := character.get_world_3d().direct_space_state.intersect_ray(ray)
	var height := otherwise
	if not hit.is_empty() and not hit.collider is CharacterBody3D:
		height = hit.position.y
		its_normal = hit.normal if hit.normal.y > STEEPEST else Vector3.UP
		if hit.collider is Terrain3D:
			# What is drawn, which is up to 6 cm from what is solid.
			height = GroundHeight.at(hit.collider, hit.position, height)
	ground.follow(at, height, its_normal, delta)


## How far [param hip] has to come down to be [param length] from [param ankle].
static func _too_far(hip: Vector3, ankle: Vector3, length: float) -> float:
	var aside := Vector2(hip.x - ankle.x, hip.z - ankle.z).length()
	return maxf(hip.y - ankle.y - sqrt(maxf(length * length - aside * aside, 0.0)), 0.0)


static func _length(skeleton: Skeleton3D, leg: _Leg) -> float:
	var knee := skeleton.get_bone_global_pose(leg.shin).origin
	return skeleton.get_bone_global_pose(leg.thigh).origin.distance_to(knee) + knee.distance_to(skeleton.get_bone_global_pose(leg.foot).origin)


## Turns the thigh and the shin so that the foot is at [param sole], as far as they reach; the knee points where it did.
static func _reach(skeleton: Skeleton3D, leg: _Leg, sole: Transform3D) -> void:
	var thigh := skeleton.get_bone_global_pose(leg.thigh)
	var shin := skeleton.get_bone_global_pose(leg.shin)
	var ankle := skeleton.get_bone_global_pose(leg.foot).origin
	var upper := thigh.origin.distance_to(shin.origin)
	var lower := shin.origin.distance_to(ankle)
	var toward := (sole.origin - thigh.origin).normalized()
	var far := clampf(thigh.origin.distance_to(sole.origin), absf(upper - lower) + 0.01, (upper + lower) * 0.9995)
	# Which way the knee is out of the straight line, and for a straight leg to the front.
	var straight := (ankle - thigh.origin).normalized()
	var out := (shin.origin - thigh.origin).slide(straight) + Vector3.BACK * 0.01
	out = (Quaternion(straight, toward) * out).slide(toward).normalized()
	var along := (upper * upper - lower * lower + far * far) / (2.0 * far)
	var knee := thigh.origin + toward * along + out * sqrt(maxf(upper * upper - along * along, 0.0))
	var foot := thigh.origin + toward * far
	thigh.basis = Basis(Quaternion((shin.origin - thigh.origin).normalized(), (knee - thigh.origin).normalized())) * thigh.basis
	var shin_basis := Basis(Quaternion((ankle - shin.origin).normalized(), (foot - knee).normalized())) * shin.basis
	skeleton.set_bone_global_pose(leg.thigh, thigh)
	skeleton.set_bone_global_pose(leg.shin, Transform3D(shin_basis, knee))
	skeleton.set_bone_global_pose(leg.foot, Transform3D(sole.basis, foot))
