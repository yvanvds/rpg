class_name ToeGround
extends SkeletonModifier3D
## Keeps the toes out of the ground on a body whose legs are shorter than
## the base body's (#159), or whose feet are bigger (#155), layered over
## whatever clip plays.
##
## The clips keep their joint rotations on any body, and the hips' track
## scales with the legs (the skeleton's motion scale), but the feet keep
## about their size. When a heel lifts at toe-off, the trailing ankle is
## then lower than on the base body by about the leg's scale-down times the
## heel's lift, and the toes, which the clip points down there, go into
## the ground: about 2.5 cm on the dwarf preset. Every frame this turns
## each foot's toes up at the ball, about their own hinge (the bone's
## across axis), just far enough that none of their underside lies below
## [constant FLOOR]. The ankle, knee and hips keep the clip's pose, so the
## stride, the ground speed and the planted feet do not change.
##
## A bigger foot (the foot_size shape) reaches further ahead of the ball,
## and the clip's toe-off, which since #155 the base body plays as the
## library's mannequin does, puts its toes about 3 cm into the ground.
##
## [method CharacterAppearance.apply] puts one on the skeleton, works out
## the toes' underside ([method fit]) and makes it [member active], on
## every body. The base body's own toes stay above [constant FLOOR] in its
## walk and jog, as a body with longer legs does, so on those it turns
## nothing.

## The toes' bones, one per foot.
const TOES: Array[StringName] = [&"LeftToes", &"RightToes"]
## How low, in the skeleton's space (y = 0 is the ground), the toes'
## underside may go (metres): as deep as a planted sole sits in the clips
## (7 mm on the base body, 10 mm on the dwarf). Turning the toes up any
## further, from a foot that is flat on the ground, bends them up off it.
const FLOOR := -0.010
## The furthest the toes are turned up (radians).
const MAX_LIFT := deg_to_rad(60.0)
## The node's name on the skeleton.
const NODE := "ToeGround"

## Per entry of [constant TOES]: the points of the toes' front and
## underside, in the toes bone's space ([method sole_points]).
var points: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]

var _bones := PackedInt32Array([-1, -1])

## [mesh, skin] -> what sole_points gave for them.
static var _sole_cache := {}


## Finds the toes' bones on [param skeleton] (the one this modifies; it
## may not be in the tree yet), and takes their points.
func fit(skeleton: Skeleton3D, toe_points: Array[PackedVector3Array]) -> void:
	points = toe_points
	for side in TOES.size():
		_bones[side] = skeleton.find_bone(TOES[side])


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	for side in TOES.size():
		var bone := _bones[side]
		if bone >= 0 and side < points.size() and not points[side].is_empty():
			var angle := lift(skeleton.get_bone_global_pose(bone), points[side])
			if angle != 0.0:
				# The bone's own x axis is its hinge, so the turn is a local
				# one: the toes' global pose turns about that axis.
				skeleton.set_bone_pose_rotation(bone,
						skeleton.get_bone_pose_rotation(bone) * Quaternion(Vector3.RIGHT, angle))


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


## The points of the toes' front and underside, per entry of
## [constant TOES], in the toes bone's space, from [param mesh]'s unshaped
## vertices that follow that bone most, bound by [param skin] (the
## skeleton's skin before any shape moved its joints). The points are the
## furthest out in directions from straight ahead to straight down (and a
## little to either side), the mesh standing as it was modelled, so
## whichever way the toes turn, the lowest point of their underside is near
## one of them. Worked out once per mesh.
static func sole_points(skeleton: Skeleton3D, mesh: ArrayMesh, skin: Skin) -> Array[PackedVector3Array]:
	var key := [mesh, skin]
	if _sole_cache.has(key):
		return _sole_cache[key]
	var result: Array[PackedVector3Array] = []
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / vertices.size() if not vertices.is_empty() else 0
	for name in TOES:
		var bind := -1
		for i in skin.get_bind_count():
			var bone := skin.get_bind_bone(i)
			if (bone >= 0 and bone == skeleton.find_bone(name)) or skin.get_bind_name(i) == name:
				bind = i
				break
		var found := PackedVector3Array()
		if bind < 0 or per == 0:
			result.append(found)
			continue
		var to_bone := skin.get_bind_pose(bind)
		var toes: Array[Vector3] = []
		for v in vertices.size():
			for j in per:
				if bones[v * per + j] == bind and weights[v * per + j] >= 0.5:
					toes.append(vertices[v])
					break
		if toes.is_empty():
			result.append(found)
			continue
		# Straight ahead: the bone's axis (its y), level, in the mesh's space.
		var ahead := to_bone.basis.inverse() * Vector3.UP
		ahead = Vector3(ahead.x, 0.0, ahead.z).normalized()
		var across := ahead.cross(Vector3.UP)
		for step in 7:
			var down := deg_to_rad(15.0 * step)
			for side in [-0.3, 0.0, 0.3]:
				var direction: Vector3 = ahead * cos(down) + Vector3.DOWN * sin(down) + across * side
				var best := toes[0]
				for point in toes:
					if point.dot(direction) > best.dot(direction):
						best = point
				var local := to_bone * best
				if not found.has(local):
					found.append(local)
		result.append(found)
	_sole_cache[key] = result
	return result

