class_name ToeGround
extends SkeletonModifier3D
## Keeps the feet out of the ground on a body whose legs are shorter than
## the base body's (#159), or whose feet are bigger (#155, #164), layered
## over whatever clip plays.
##
## The clips keep their joint rotations on any body, and the hips' track
## scales with the legs (the skeleton's motion scale), but the feet keep
## about their size. When a heel lifts at toe-off, the trailing ankle is
## then lower than on the base body by about the leg's scale-down times the
## heel's lift, and the toes, which the clip points down there, go into
## the ground: about 2.5 cm on the dwarf preset. Every frame this turns
## each foot's toes up at the ball, about their own hinge (the bone's
## across axis), just far enough that none of their underside lies below
## [constant FLOOR].
##
## A bigger foot (the foot_size shape) reaches further from the ankle to
## the ball, and the clips roll the foot over the ball with the heel up at
## the same pitch on any foot: the longer the foot, the deeper the ball.
## Big feet (foot_size 1) put the ball's underside 3.6 cm into the ground
## in the jog, and 2.4 cm in the walk, as the heel rose (#164). Before the
## toes, this turns each foot up at the ankle, about the foot bone's across
## axis, just far enough that none of the foot's underside ahead of the
## ankle lies below [constant FLOOR]: the heel comes down a little, as a
## long foot's would. The turn stops where it would put the heel lower
## than [constant FLOOR] (or than the heel was).
##
## A smaller foot is the mirror case (#168): it does not reach as far
## down from the ankle with the heel up, and the ball of the foot stays off
## the ground. Small feet (foot_size -1) hovered 1.4 cm above it in the
## jog. So when the foot's underside ahead of the ankle, the toes'
## included, is short of where the base body's would reach from the same
## ankle, in the same pose ([member reference]), less what its ankle
## stands lower at rest, and the foot is near the ground, this turns the
## foot down at the ankle by the difference, but never below
## [constant FLOOR]: fully where the base body's foot would be within
## [constant PLANTED] of the ground, not at all from [constant SWINGING]
## up, so a swinging foot keeps the clip's pitch. With the ball almost
## below the ankle, as the jog rolls over it, a turn lowers the ball
## little, so the turn stops at [constant MAX_DROP]: small feet then touch
## the ground with the toes, about level with it, where the base body's
## ball is 0.7 cm in it.
##
## The ankle, knee and hips keep the clip's pose, so the stride, the
## ground speed and the planted feet do not change.
##
## [method CharacterAppearance.apply] puts one on the skeleton, works out
## the undersides of the shaped feet ([method sole_points], [method fit])
## and makes it [member active], on every body. The base body's own feet
## and toes stay above [constant FLOOR] in its walk and jog, as a body
## with longer legs does, and reach as far as its own, so on those it
## turns nothing.

## The toes' bones, one per foot.
const TOES: Array[StringName] = [&"LeftToes", &"RightToes"]
## The feet's bones (ankle to ball), in the order of [constant TOES].
const FEET: Array[StringName] = [&"LeftFoot", &"RightFoot"]
## How low, in the skeleton's space (y = 0 is the ground), the feet's and
## the toes' underside may go (metres): as deep as a planted sole sits in
## the clips (7 mm on the base body, 10 mm on the dwarf). Turning the toes
## up any further, from a foot that is flat on the ground, bends them up
## off it.
const FLOOR := -0.010
## The furthest the toes, or a foot, are turned up (radians).
const MAX_LIFT := deg_to_rad(60.0)
## The furthest a foot is turned down (radians) ([method foot_drop]). As
## the jog rolls over the ball, the smallest feet (foot_size -1) are 1.3 cm
## short of the base body's reach, with the ball almost below the ankle:
## all of it takes about 18°, and more at the walk's toe-off, which
## points the foot more than it looks right. 12° puts them on the ground,
## level with it, in the jog.
const MAX_DROP := deg_to_rad(12.0)
## The steps [method foot_drop] looks for its turn in (radians).
const _DROP_STEP := deg_to_rad(1.0)
## How far above the ground (metres) a base body's foot may be, in the
## pose a foot has, and the foot still be planted: a foot short of the
## base body's reach is turned down by all of the difference
## ([method foot_drop]). The base body's own planted ball and toes are
## within 1 cm of it in its walk and jog.
const PLANTED := 0.01
## From how far above the ground (metres) a base body's foot would be, in
## the pose a foot has, the foot is in the air and turned down not at
## all; between [constant PLANTED] and this, by a share of the difference.
## In the jog, the foot leaves the ground with the ball 4 cm up.
const SWINGING := 0.04
## The node's name on the skeleton.
const NODE := "ToeGround"
## Directions the underside's points are picked in: from straight ahead (or
## straight back, for the heel) down to straight down, in this many steps
## of 5°, and a little to either side ([method sole_points]). Steps of 15°
## missed points of a big foot's ball by 3 mm.
const _STEPS := 19
const _STEP := deg_to_rad(5.0)
const _SIDES: Array[float] = [-0.3, -0.15, 0.0, 0.15, 0.3]
## How far short of the furthest out, in a direction [method sole_points]
## looks in, an unshaped vertex may be and still be looked at on a shaped
## body (metres). The shapes scale and move the feet, which seldom changes
## which point is the furthest out; looking at every vertex on every apply
## cost about 7 ms.
const _NEAR := 0.005

## Per entry of [constant TOES]: the points of the toes' front and
## underside, in the toes bone's space ([method sole_points]).
var points: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
## Per entry of [constant FEET]: the points of the foot's front and
## underside ahead of the ankle, in the foot bone's space, the toes at
## rest ([method forefoot_points] gives them as the toes are posed).
var forefoot: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
## Per entry of [constant FEET]: the points of [member forefoot], in the
## toes bone's space.
var forefoot_toes: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
## Per entry of [constant FEET]: how much of each point of
## [member forefoot] the toes move (0 to 1).
var forefoot_share: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
## Per entry of [constant FEET]: the points of the heel's back and
## underside (behind the ankle), in the foot bone's space.
var heel: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
## Per entry of [constant FEET]: the points of the foot's front and
## underside ahead of the ankle, the toes' included, the toes at rest, in
## the foot bone's space: how far the foot reaches from the ankle.
var reach: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
## Per entry of [constant FEET]: the base body's (unshaped) [member reach],
## in its own foot bone's space. The bones' rest rotations are the same on
## every body.
var reference: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
## Per entry of [constant FEET]: how much higher the foot's ankle stands
## above its own underside at rest than the base body's does (metres;
## negative when lower), so a foot is short of the base body's reach only
## by what it lacks beyond that ([method foot_drop]).
var reference_offset := PackedFloat32Array([0.0, 0.0])

var _bones := PackedInt32Array([-1, -1])
var _feet := PackedInt32Array([-1, -1])

## [mesh, skin] -> what [method sole_points] needs of the vertices that
## follow the feet and the toes ([method _foot_vertices]).
static var _vertex_cache := {}


## Finds the feet's and the toes' bones on [param skeleton] (the one this
## modifies; it may not be in the tree yet), and takes the undersides'
## points, as [method sole_points] gives them.
func fit(skeleton: Skeleton3D, soles: Dictionary) -> void:
	points = soles.get("toes", points)
	forefoot = soles.get("forefoot", forefoot)
	forefoot_toes = soles.get("forefoot_toes", forefoot_toes)
	forefoot_share = soles.get("forefoot_share", forefoot_share)
	heel = soles.get("heel", heel)
	reach = soles.get("reach", reach)
	reference = soles.get("reference", reference)
	reference_offset = soles.get("reference_offset", reference_offset)
	for side in TOES.size():
		_bones[side] = skeleton.find_bone(TOES[side])
		_feet[side] = skeleton.find_bone(FEET[side])


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	for side in TOES.size():
		var foot := _feet[side]
		var front := forefoot_points(skeleton, side)
		if not front.is_empty():
			var pose := skeleton.get_bone_global_pose(foot)
			var angle := foot_lift(pose, front, heel[side])
			# Most feet reach as far as the base body's: skip the rest.
			if angle == 0.0 and side < reach.size() and side < reference.size() and side < reference_offset.size() \
					and shortfall(pose, reach[side], reference[side], reference_offset[side]) > 0.0:
				angle = foot_drop(pose, underside_points(skeleton, side), reach[side], reference[side],
						reference_offset[side])
			if angle != 0.0:
				_turn(skeleton, foot, angle)
		var bone := _bones[side]
		if bone >= 0 and side < points.size() and not points[side].is_empty():
			# The global pose follows the foot's turn.
			var angle := lift(skeleton.get_bone_global_pose(bone), points[side])
			if angle != 0.0:
				_turn(skeleton, bone, angle)


## The points of foot [param side]'s front and underside ahead of the
## ankle ([member forefoot]), in the foot bone's space, as
## [param skeleton]'s toes are posed now: the ball of the foot bends with
## the toes by each point's [member forefoot_share], as the skin bends it.
## Empty when the foot or its toes have no bone or no points.
func forefoot_points(skeleton: Skeleton3D, side: int) -> PackedVector3Array:
	var front := PackedVector3Array()
	if side >= forefoot.size() or _feet[side] < 0 or _bones[side] < 0 \
			or forefoot_toes[side].size() != forefoot[side].size() \
			or forefoot_share[side].size() != forefoot[side].size():
		return front
	var toes := skeleton.get_bone_global_pose(_feet[side]).affine_inverse() \
			* skeleton.get_bone_global_pose(_bones[side])
	for i in forefoot[side].size():
		front.append(forefoot[side][i].lerp(toes * forefoot_toes[side][i], forefoot_share[side][i]))
	return front


## The points of foot [param side]'s underside ahead of the ankle, the
## toes' included ([method forefoot_points] and [member points]), in the
## foot bone's space, as [param skeleton]'s toes are posed now.
func underside_points(skeleton: Skeleton3D, side: int) -> PackedVector3Array:
	var under := forefoot_points(skeleton, side)
	if under.is_empty() or side >= points.size():
		return under
	var toes := skeleton.get_bone_global_pose(_feet[side]).affine_inverse() \
			* skeleton.get_bone_global_pose(_bones[side])
	for point in points[side]:
		under.append(toes * point)
	return under


## Turns [param bone] by [param angle] about its own x axis, its hinge: a
## local turn, so its global pose turns about that axis.
static func _turn(skeleton: Skeleton3D, bone: int, angle: float) -> void:
	skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone) * Quaternion(Vector3.RIGHT, angle))


## How far (radians, about the foot bone's x axis) the foot, posed at
## [param pose] in the skeleton's space, must turn so that none of
## [param front] (the underside ahead of the ankle, in the bone's space)
## lies below [constant FLOOR] ([method lift]), but no further than keeps
## each of [param back] (the heel) at or above [constant FLOOR], or where
## it was if it was lower. 0.0 when no point of [param front] is below it.
static func foot_lift(pose: Transform3D, front: PackedVector3Array, back: PackedVector3Array) -> float:
	var angle := lift(pose, front)
	if angle == 0.0 or back.is_empty():
		return angle
	var lowest := minf(FLOOR, _lowest(pose, back))
	if _lowest(turned(pose, angle), back) >= lowest:
		return angle
	# The heel would go too low: the largest share of the turn that keeps it.
	var low := 0.0
	var high := 1.0
	for i in 20:
		var middle := (low + high) / 2.0
		if _lowest(turned(pose, angle * middle), back) >= lowest:
			low = middle
		else:
			high = middle
	return angle * low


## How far (radians, about the foot bone's x axis) the foot, posed at
## [param pose] in the skeleton's space, must turn down at the ankle so
## that the lowest of [param front] (its underside ahead of the ankle,
## the toes' included, as they are posed, in the bone's space) comes down
## by what it is short of a base body's foot's reach from the same ankle
## ([method shortfall] of [param rest_front], the same underside with the
## toes at rest, [param reference] and [param offset]). The
## whole difference where the base body's foot would be within
## [constant PLANTED] of the ground, none from [constant SWINGING] up; and
## never below [constant FLOOR], nor further than [constant MAX_DROP]. A
## foot pointing nearly straight down, whose front a turn lowers little,
## turns no further than lowers it.
## 0.0 for a foot that reaches as far as the base body's, or further
## ([method foot_lift] keeps a longer one out of the ground).
static func foot_drop(pose: Transform3D, front: PackedVector3Array, rest_front: PackedVector3Array,
		reference: PackedVector3Array, offset: float) -> float:
	var short := shortfall(pose, rest_front, reference, offset)
	if front.is_empty() or short <= 0.0:
		return 0.0
	var lowest := _lowest(pose, front)
	var planted := clampf((SWINGING - (lowest - short)) / (SWINGING - PLANTED), 0.0, 1.0)
	var drop := minf(short * planted, lowest - FLOOR)
	if drop <= 0.0:
		return 0.0
	var target := lowest - drop
	# Down is whichever way lowers the front.
	var step := _DROP_STEP if _lowest(turned(pose, 0.01), front) < _lowest(turned(pose, -0.01), front) else -_DROP_STEP
	var before := lowest
	for i in range(1, roundi(MAX_DROP / _DROP_STEP) + 1):
		var now := _lowest(turned(pose, step * i), front)
		if now <= target:
			# Between the last step and this one: the smallest turn that
			# reaches the target.
			var low := float(i - 1)
			var high := float(i)
			for j in 16:
				var middle := (low + high) / 2.0
				if _lowest(turned(pose, step * middle), front) > target:
					low = middle
				else:
					high = middle
			return step * low
		if now >= before:
			# Past the lowest it can go (the ball below the ankle, the foot
			# near upright): as low as it goes.
			return step * (i - 1)
		before = now
	return step * roundi(MAX_DROP / _DROP_STEP)


## How much less far down (metres) a foot posed at [param pose] reaches
## from the ankle with [param rest_front] than a base body's foot does
## with [param reference] (both in their foot bone's space), plus
## [param offset], how much higher the foot's ankle stands above its
## underside at rest than the base body's: a foot whose ankle is lower by
## as much as its reach is short stands on the same ground. Negative for
## a foot that reaches further; 0.0 when either has no points.
static func shortfall(pose: Transform3D, rest_front: PackedVector3Array, reference: PackedVector3Array,
		offset: float) -> float:
	if rest_front.is_empty() or reference.is_empty():
		return 0.0
	return _lowest(pose, rest_front) - _lowest(pose, reference) + offset


## [param pose] turned by [param angle] about its own x axis.
static func turned(pose: Transform3D, angle: float) -> Transform3D:
	return Transform3D(pose.basis * Basis(Quaternion(Vector3.RIGHT, angle)), pose.origin)


static func _lowest(pose: Transform3D, bone_points: PackedVector3Array) -> float:
	var lowest := INF
	for point in bone_points:
		lowest = minf(lowest, (pose * point).y)
	return lowest


## How far (radians, about the bone's x axis) the toes, posed at
## [param pose] in the skeleton's space with [param toe_points] in their
## bone's space, must turn so that none of the points lies below
## [constant FLOOR]: the smallest such turn, at most [constant MAX_LIFT].
## 0.0 when none is below it.
static func lift(pose: Transform3D, toe_points: PackedVector3Array) -> float:
	var basis := pose.basis.orthonormalized()
	var axis := basis.x
	var target := FLOOR - pose.origin.y
	var angle := 0.0
	for point in toe_points:
		# The point, from the joint, in the skeleton's space.
		var from_joint := pose.basis * point
		if from_joint.y >= target:
			continue
		# Turned by t about the axis, its height is along + A cos(t) + B sin(t).
		var along := axis * axis.dot(from_joint)
		var square := from_joint - along
		var a := square.y
		var b := axis.cross(square).y
		var reach := sqrt(a * a + b * b)
		if reach < 0.0001:
			continue
		var highest := atan2(b, a)
		var needed := (target - along.y) / reach
		var turn := highest
		if needed < 1.0:
			# The two turns that just reach the floor; the smaller one.
			var spread := acos(clampf(needed, -1.0, 1.0))
			var first := wrapf(highest - spread, -PI, PI)
			var second := wrapf(highest + spread, -PI, PI)
			turn = first if absf(first) < absf(second) else second
		if absf(turn) > absf(angle):
			angle = turn
	return clampf(angle, -MAX_LIFT, MAX_LIFT)


## The points of the feet's and the toes' undersides, in their bones'
## spaces, on [param body] shaped by blend-shape weights [param weights]
## (shape name -> weight) and bound by its skin, whose joints those weights
## moved (CharacterAppearance.apply). Per entry of [constant TOES] (and
## [constant FEET]):
## [br]- "toes": the toes' front and underside, in the toes bone's space;
## [br]- "forefoot": the foot's front and underside ahead of the ankle, in
##   the foot bone's space; "forefoot_toes": the same points in the toes
##   bone's space; "forefoot_share": how much of each the toes move (the
##   skin's weights), as the ball of the foot bends with the toes;
## [br]- "heel": the heel's back and underside, in the foot bone's space;
## [br]- "reach": the foot's front and underside ahead of the ankle, the
##   toes' included, the toes at rest, in the foot bone's space;
##   "reference": the same of the base body, from the unshaped mesh and
##   [param original]'s binds; "reference_offset": how much higher the
##   foot's ankle stands above its underside (reach and heel) at rest than
##   the base body's does (a PackedFloat32Array).
## [br][param size] is the body's size (CharacterAppearance.size_of), which the skin
## has too: a small body is compared with a base body as small.
## [br]The vertices that follow each bone are picked by [param original],
## the skin the body had before any shape moved its joints (the vertices'
## binds are the same in both). The points are the furthest out in
## directions from straight ahead (or back, for the heel) to straight down
## (and a little to either side), the shaped mesh standing as it was
## modelled, so whichever way the foot or the toes turn, the lowest point
## of their underside is near one of them; and the underside of the ball,
## which the toes bend.
static func sole_points(skeleton: Skeleton3D, body: MeshInstance3D, original: Skin,
		weights := {}, size := 1.0) -> Dictionary:
	var soles := {}
	for part in ["toes", "forefoot", "forefoot_toes", "heel"]:
		soles[part] = [] as Array[PackedVector3Array]
	soles.forefoot_share = [] as Array[PackedFloat32Array]
	soles.reach = [] as Array[PackedVector3Array]
	soles.reference = [] as Array[PackedVector3Array]
	soles.reference_offset = PackedFloat32Array()
	var skin := body.skin if body.skin != null else original
	var found := _foot_vertices(skeleton, body.mesh as ArrayMesh, original)
	var shaped: PackedVector3Array = found.base.duplicate()
	for shape: String in weights:
		var weight: float = weights[shape]
		if weight == 0.0 or not found.moves.has(shape):
			continue
		var moves: PackedVector3Array = found.moves[shape]
		for i in shaped.size():
			shaped[i] += moves[i] * weight
	for side in TOES.size():
		var toes := PackedVector3Array()
		var front := PackedVector3Array()
		var front_toes := PackedVector3Array()
		var share := PackedFloat32Array()
		var back := PackedVector3Array()
		var reach := PackedVector3Array()
		var base_reach := PackedVector3Array()
		var offset := 0.0
		var toes_bind: int = found.binds[side * 2]
		var foot_bind: int = found.binds[side * 2 + 1]
		if toes_bind >= 0:
			var to_toes := skin.get_bind_pose(toes_bind)
			for i in _furthest(shaped, found.toes[side]):
				toes.append(to_toes * shaped[i])
			if foot_bind >= 0:
				var to_foot := skin.get_bind_pose(foot_bind)
				var picked := _furthest(shaped, found.front[side])
				for i in found.ball[side]:
					if not picked.has(i):
						picked.append(i)
				for i in picked:
					front.append(to_foot * shaped[i])
					front_toes.append(to_toes * shaped[i])
					share.append(found.shares[i])
				for i in _furthest(shaped, found.back[side]):
					back.append(to_foot * shaped[i])
				reach = front.duplicate()
				for i in _furthest(shaped, found.toes[side]):
					reach.append(to_foot * shaped[i])
				# The base body's, unshaped, on its own joints.
				var base_to_foot := original.get_bind_pose(foot_bind).scaled(Vector3.ONE * size)
				var base_picked := _furthest(found.base, found.front[side])
				for i in found.ball[side]:
					if not base_picked.has(i):
						base_picked.append(i)
				base_picked.append_array(_furthest(found.base, found.toes[side]))
				for i in base_picked:
					base_reach.append(base_to_foot * found.base[i])
				var base_back := PackedVector3Array()
				for i in _furthest(found.base, found.back[side]):
					base_back.append(base_to_foot * found.base[i])
				var foot := skeleton.find_bone(FEET[side])
				if foot >= 0:
					var rest := Transform3D(skeleton.get_bone_global_rest(foot).basis, Vector3.ZERO)
					offset = _lowest(rest, base_reach + base_back) - _lowest(rest, reach + back)
		soles.toes.append(toes)
		soles.forefoot.append(front)
		soles.forefoot_toes.append(front_toes)
		soles.forefoot_share.append(share)
		soles.heel.append(back)
		soles.reach.append(reach)
		soles.reference.append(base_reach)
		soles.reference_offset.append(offset)
	return soles


## Straight ahead, in the mesh's space, of the bone [param to_bone] binds
## (its bind pose): the bone's axis (its y), level. The foot bone runs
## down to the ball; level, it points ahead too.
static func _ahead(to_bone: Transform3D) -> Vector3:
	var ahead := to_bone.basis.inverse() * Vector3.UP
	return Vector3(ahead.x, 0.0, ahead.z).normalized()


## Per direction from [param ahead] down to straight down, and a little to
## either side: {"direction", "near": the entries of [param candidates] (indices
## into [param points], mesh space) at most [constant _NEAR] short of the
## furthest out in it}.
static func _near_by_direction(points: PackedVector3Array, candidates: PackedInt32Array,
		ahead: Vector3) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if candidates.is_empty():
		return found
	var across := ahead.cross(Vector3.UP)
	for step in _STEPS:
		var down := _STEP * step
		for side in _SIDES:
			var direction: Vector3 = ahead * cos(down) + Vector3.DOWN * sin(down) + across * side
			var furthest := -INF
			for i in candidates:
				furthest = maxf(furthest, points[i].dot(direction))
			var near := PackedInt32Array()
			for i in candidates:
				if points[i].dot(direction) >= furthest - _NEAR:
					near.append(i)
			found.append({"direction": direction, "near": near})
	return found


## Per entry of [param by_direction] ([method _near_by_direction], its
## indices into [param points]), the furthest out of its near entries in
## its direction, each once.
static func _furthest(points: PackedVector3Array, by_direction: Array) -> PackedInt32Array:
	var found := PackedInt32Array()
	for entry: Dictionary in by_direction:
		var direction: Vector3 = entry.direction
		var near: PackedInt32Array = entry.near
		var best := near[0]
		for i in near:
			if points[i].dot(direction) > points[best].dot(direction):
				best = i
		if not found.has(best):
			found.append(best)
	return found


## What [method sole_points] needs of [param mesh]'s vertices that follow
## (by a weight of at least 0.5) a foot or a toes bone, as [param skin]
## binds them, worked out once per mesh and skin. Of those, it keeps the
## ones within [constant _NEAR] of the furthest out, unshaped, in a
## direction [method sole_points] looks in: the shapes scale and move the
## feet, so on a shaped body the furthest out is one of them.
## {"binds": the binds of [toes, foot] per side, -1 for a bone the skin
## does not bind; "base": the kept vertices' unshaped positions; "moves":
## blend shape name -> how far the shape at weight 1 moves each of them;
## "shares": each one's weight on its side's toes bone over its weights on
## the foot and the toes; and per side, [method _near_by_direction] of the
## kept ones that follow the toes ("toes"), the foot ahead of the ankle
## ("front") and behind it ("back"), and "ball": those of the foot ahead
## of the ankle that the toes move, below the ball's joint.}
static func _foot_vertices(skeleton: Skeleton3D, mesh: ArrayMesh, skin: Skin) -> Dictionary:
	var key := [mesh, skin]
	if _vertex_cache.has(key):
		return _vertex_cache[key]
	var binds := PackedInt32Array()
	for side in TOES.size():
		for name in [TOES[side], FEET[side]]:
			var bind := -1
			for i in skin.get_bind_count():
				var bone := skin.get_bind_bone(i)
				if (bone >= 0 and bone == skeleton.find_bone(name)) or skin.get_bind_name(i) == name:
					bind = i
					break
			binds.append(bind)
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / vertices.size() if not vertices.is_empty() else 0
	# Per bind of TOES and FEET, the vertices that follow it; per vertex,
	# its toes share.
	var following := {}
	for bind in binds:
		following[bind] = PackedInt32Array()
	var shares := {}
	for v in vertices.size():
		var follow := -1
		for j in per:
			var bind := bones[v * per + j]
			if weights[v * per + j] >= 0.5 and bind >= 0 and binds.has(bind):
				follow = bind
				break
		if follow < 0:
			continue
		following[follow].append(v)
		# Its side's toes and foot binds.
		var pair := binds.find(follow) / 2 * 2
		var on_toes := 0.0
		var on_foot := 0.0
		for j in per:
			if bones[v * per + j] == binds[pair]:
				on_toes += weights[v * per + j]
			elif bones[v * per + j] == binds[pair + 1]:
				on_foot += weights[v * per + j]
		shares[v] = on_toes / (on_toes + on_foot)
	# Per part, per side: _near_by_direction's entries, or the ball's
	# vertices; their indices are the mesh's for now.
	var parts := {"toes": [], "front": [], "back": [], "ball": []}
	for side in TOES.size():
		var toes_bind := binds[side * 2]
		var foot_bind := binds[side * 2 + 1]
		var toes: Array[Dictionary] = []
		var front: Array[Dictionary] = []
		var back: Array[Dictionary] = []
		var ball := PackedInt32Array()
		if toes_bind >= 0:
			var to_toes := skin.get_bind_pose(toes_bind)
			toes = _near_by_direction(vertices, following[toes_bind], _ahead(to_toes))
			if foot_bind >= 0:
				var to_foot := skin.get_bind_pose(foot_bind)
				var ahead := _ahead(to_foot)
				var ankle := to_foot.affine_inverse().origin
				var ball_joint := to_toes.affine_inverse().origin
				var ahead_of_ankle := PackedInt32Array()
				var behind := PackedInt32Array()
				for v in following[foot_bind]:
					if (vertices[v] - ankle).dot(ahead) > 0.0:
						ahead_of_ankle.append(v)
						if shares[v] > 0.0 and vertices[v].y < ball_joint.y:
							ball.append(v)
					else:
						behind.append(v)
				front = _near_by_direction(vertices, ahead_of_ankle, ahead)
				back = _near_by_direction(vertices, behind, -ahead)
		parts.toes.append(toes)
		parts.front.append(front)
		parts.back.append(back)
		parts.ball.append(ball)
	# The kept vertices; each part's indices become indices into them.
	var kept := {}
	var result := {"binds": binds, "base": PackedVector3Array(), "shares": PackedFloat32Array(), "moves": {},
			"toes": [], "front": [], "back": [], "ball": []}
	var keep := func(v: int) -> int:
		if not kept.has(v):
			kept[v] = result.base.size()
			result.base.append(vertices[v])
			result.shares.append(shares[v])
		return kept[v]
	for side in TOES.size():
		for part in ["toes", "front", "back"]:
			var entries: Array[Dictionary] = []
			for entry: Dictionary in parts[part][side]:
				var near := PackedInt32Array()
				for v in entry.near:
					near.append(keep.call(v))
				entries.append({"direction": entry.direction, "near": near})
			result[part].append(entries)
		var ball := PackedInt32Array()
		for v in parts.ball[side]:
			ball.append(keep.call(v))
		result.ball.append(ball)
	var shapes := mesh.surface_get_blend_shape_arrays(0)
	for shape in shapes.size():
		# The shapes hold positions, not offsets, in both blend-shape modes.
		var targets: PackedVector3Array = shapes[shape][Mesh.ARRAY_VERTEX]
		var moved := PackedVector3Array()
		moved.resize(kept.size())
		var any := false
		for v: int in kept:
			moved[kept[v]] = targets[v] - vertices[v]
			any = any or not moved[kept[v]].is_zero_approx()
		if any:
			result.moves[String(mesh.get_blend_shape_name(shape))] = moved
	_vertex_cache[key] = result
	return result
