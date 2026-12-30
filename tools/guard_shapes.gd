extends RefCounted
## The guard trees (#460; docs/design/trees-and-foliage.md, "The guard trees"), for tools/generate_wonders.gd: a thick, knotted trunk that leans forward, limbs that end in clubs, hardly a leaf; and what
## lies in the ring that they beat bare.
##
## A tree is a mesh with a skeleton, which scripts/world/guard_tree.gd moves. Its limbs are laid by GuardTree.pose(), as they hang by themselves. Each begins in a burl round the place where it turns, half in
## the trunk: so no crack opens there, however it turns. The front of a tree is towards z.
##
## The colour of a corner says how mossy it can be there (red), how much light comes there (green), and how far the bark is beaten off (blue): scenes/world/guard_bark.gdshader.

const Machines := preload("res://tools/tree_machines.gd")
const MATERIAL := "res://assets/wonders/%s.tres"
## Id -> of a tree: how far it strikes, in metres; how high its trunk goes, how thick it is and how high its shoulders are; how far those are before its foot; the limbs, of each the way it grows, as an angle
## from x over z, how much higher it begins, how thick it is, how large its club, and how far off and how much higher the club hangs; its branches, and the stumps of limbs that broke off, as [way, height].
const KINDS := {
	"guard_tree_a": {"strikes": 7.6, "high": 5.7, "thick": 0.8, "shoulders": 4.15, "leans": 0.5, "branches": 5,
			"limbs": [[0.95, 0.0, 0.33, 0.56, 4.1, -1.55], [2.3, 0.15, 0.35, 0.6, 3.5, -1.2], [3.95, -0.25, 0.28, 0.5, 3.9, -1.4], [5.45, 0.1, 0.3, 0.52, 4.3, -0.9]], "stumps": [[0.1, 3.0]]},
	"guard_tree_b": {"strikes": 7.0, "high": 4.7, "thick": 1.06, "shoulders": 3.5, "leans": 0.35, "branches": 4,
			"limbs": [[1.35, 0.1, 0.4, 0.68, 3.9, -1.0], [3.3, 0.0, 0.36, 0.6, 3.6, -0.9], [5.6, 0.1, 0.34, 0.58, 3.8, -0.75]], "stumps": [[2.45, 2.6], [4.5, 3.5]]},
	"guard_tree_c": {"strikes": 8.3, "high": 6.7, "thick": 0.76, "shoulders": 4.8, "leans": 0.75, "branches": 6,
			"limbs": [[0.7, 0.3, 0.3, 0.52, 4.6, -1.7], [1.95, -0.2, 0.33, 0.6, 3.7, -1.95], [3.6, 0.35, 0.27, 0.48, 4.1, -1.2], [5.0, 0.0, 0.29, 0.5, 4.4, -1.5]], "stumps": [[2.75, 3.7], [5.9, 4.3]]},
	"guard_limb": {},
	"guard_shield": {},
	"guard_clod": {},
}
## How deep in the trunk a limb turns, against how thick that is there; and how far it goes on behind that, in metres.
const DEEP := 0.66
const BEHIND := 0.5
## Metres that a tile of the bark covers.
const TILE := Vector2(1.25, 1.7)
## Rings and sides, in each level of detail: of a trunk and of a limb.
const TRUNK_RINGS: Array[int] = [58, 26, 12]
const TRUNK_SIDES: Array[int] = [48, 22, 11]
const LIMB_STEP: Array[float] = [0.13, 0.3, 0.62]
const LIMB_SIDES: Array[int] = [16, 9, 5]
## The cells of the texture of the leaves.
const CELLS := 2

var _level := 0
var _how := {}
var _parts := {}
var _limbs: Array[Dictionary] = []
var _bones: Array[Transform3D] = []
var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _knots: Array[Vector4] = []
var _metal: Machines._Metal


## Whether that kind has a skeleton, and is not only lying about.
static func moves(id: String) -> bool:
	return KINDS[id].has("strikes")


## The surfaces of the kind [param id] in [param mesh], in that level of detail; and the corners of the faces that are solid.
static func build(mesh: ArrayMesh, id: String, level: int) -> PackedVector3Array:
	var made := new()
	made._begin(id, level)
	if moves(id):
		made._tree()
	else:
		made.call("_" + id)
	return made._write(mesh)


## Gives the scene [param root] of a tree the skeleton that its meshes go by, and what the game has to know.
static func give_skeleton(root: Node3D, id: String) -> void:
	var made := new()
	made._begin(id, 0)
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton"
	for bone in GuardTree.TRUNK.size():
		skeleton.add_bone(GuardTree.TRUNK[bone])
		skeleton.set_bone_parent(bone, bone - 1)
		skeleton.set_bone_rest(bone, made._bones[bone - 1].affine_inverse() * made._bones[bone] if bone > 0 else made._bones[0])
	var limbs := []
	var hangs := GuardTree.TRUNK.size() - 1
	for number in made._limbs.size():
		var limb := made._limbs[number]
		limbs.append({"shoulder": limb.shoulder, "long": limb.long, "rest": limb.rest, "bone": skeleton.get_bone_count()})
		for i in GuardTree.PARTS:
			var bone := skeleton.get_bone_count()
			skeleton.add_bone("limb_%d_%d" % [number, i])
			skeleton.set_bone_parent(bone, hangs)
			skeleton.set_bone_rest(bone, made._bones[hangs].affine_inverse() * (limb.parts[i] as Transform3D))
	skeleton.reset_bone_poses()
	root.add_child(skeleton)
	skeleton.owner = root
	root.set_meta(GuardTree.REACH, KINDS[id].strikes)
	root.set_meta(GuardTree.LIMBS, limbs)
	# Wherever it moves its limbs, it is seen.
	var box := AABB(Vector3(-1, 0, -1) * 9.5 + Vector3.DOWN * 2.0, Vector3(19.0, 15.0, 19.0))
	for part in root.find_children("*_LOD?", "MeshInstance3D", false, false):
		(part as MeshInstance3D).skeleton = part.get_path_to(skeleton) if part.is_inside_tree() else ^"../Skeleton"
		(part as MeshInstance3D).custom_aabb = box


func _begin(id: String, level: int) -> void:
	_level = level
	_how = KINDS[id]
	_noise.seed = hash(id) % 10000
	_noise.frequency = 1.0
	_rng.seed = hash(id)
	if not moves(id):
		return
	_bones = [Transform3D.IDENTITY, Transform3D(Basis.IDENTITY, _middle(1.5)), Transform3D(Basis.IDENTITY, _middle(_how.shoulders - 1.0))]
	for i in 11:
		# Where a knot is on the trunk: which way, how high, how large, and how far it stands out.
		_knots.append(Vector4(_rng.randf() * TAU, _rng.randf_range(0.7, _how.high - 0.6), _rng.randf_range(0.2, 0.42), _rng.randf_range(0.08, 0.24)))
	for one: Array in _how.limbs:
		var turn: float = one[0]
		var up: float = _how.shoulders + one[1]
		var shoulder := _middle(up).lerp(_on_trunk(turn, up, false), DEEP)
		var off := Vector2(_how.strikes - GuardTree.CLUB - 0.3, shoulder.y)
		# Long enough to come down as far as it strikes, also beside the way that it grows.
		var long: float = off.length() / 0.96
		var rest := Vector3(turn, one[4], one[5])
		_limbs.append({"shoulder": shoulder, "long": long, "rest": rest, "thick": one[2], "club": one[3], "turn": turn, "up": up, "parts": GuardTree.pose(shoulder, rest, long)})


# -- The trunk ---------------------------------------------------------------------

## Its middle at that height: it stands with its shoulders forward, and its head a little back again.
func _middle(up: float) -> Vector3:
	var t := up / float(_how.shoulders)
	var ahead: float = _how.leans * (smoothstep(0.05, 1.05, t) - 0.35 * smoothstep(1.0, 1.45, t))
	var aside := 0.2 * sin(t * 2.6 + _noise.get_noise_1d(5.0) * 6.0) * smoothstep(0.0, 0.4, t)
	return Vector3(aside, up, ahead)


## How thick it is at that height.
func _thick(up: float) -> float:
	var t := up / float(_how.shoulders)
	var wide := lerpf(1.18, 0.9, smoothstep(0.0, 0.42, t))
	wide += 0.36 * smoothstep(0.55, 0.95, t) - 0.62 * smoothstep(1.02, 1.36, t)
	return _how.thick * maxf(wide, 0.3)


func _on_trunk(turn: float, up: float, with_knots := true) -> Vector3:
	var way := Vector3(cos(turn), 0.0, sin(turn))
	var wide := _thick(up)
	# Thick strands that wind round it.
	var twisted := turn + 0.42 * up + 0.5 * _noise.get_noise_2d(up * 0.35, 30.0)
	wide *= 1.0 + 0.075 * cos(5.0 * twisted) + 0.05 * cos(8.0 * twisted + 1.3) + 0.12 * _noise.get_noise_3d(way.x * 1.1, up * 0.6, way.z * 1.1)
	if with_knots:
		wide += 0.05 * _noise.get_noise_3d(way.x * 3.5, up * 2.4, way.z * 3.5)
		for knot in _knots:
			var off := Vector2(angle_difference(turn, knot.x) * wide, up - knot.y).length() / knot.z
			wide += knot.w * (exp(-off * off * 1.6) - 0.55 * exp(-off * off * 14.0))
		for limb in _limbs:
			# The bark swells round where a limb comes out.
			var off: float = Vector2(angle_difference(turn, limb.turn) * wide, up - limb.up).length() / (0.55 + limb.thick)
			wide += 0.26 * exp(-off * off * 1.3)
	# Its roots grip the ground.
	var root := pow(0.5 + 0.5 * cos(6.0 * turn + 2.2 * _noise.get_noise_2d(way.x, way.z + 7.0) + 0.6), 1.7)
	wide += _how.thick * (1.15 * root + 0.1) * exp(-maxf(up + 0.1, 0.0) / 0.42)
	return _middle(up) + way * wide


func _tree() -> void:
	var sides: int = TRUNK_SIDES[_level]
	var rings: int = TRUNK_RINGS[_level]
	var rows: Array[Array] = []
	var inside := PackedVector3Array()
	var tiles := roundi(TAU * _how.thick / TILE.x)
	for ring in rings + 1:
		var up: float = lerpf(-0.6, _how.high, pow(float(ring) / rings, 1.12))
		var row := []
		for side in sides + 1:
			var turn := TAU * (side % sides) / sides
			var at := _on_trunk(turn, up)
			if ring == rings:
				at = at.lerp(_middle(up), 0.55) + Vector3.DOWN * 0.1
			row.append(_corner(at, Vector2(float(tiles) * side / sides, -up / TILE.y), _look(at, _shade_of(turn, up, at), 0.0), _bones_at(up)))
		rows.append(row)
		inside.append(_middle(up))
	var top := []
	for side in sides + 1:
		top.append(_corner(_middle(_how.high) + Vector3.DOWN * 0.25, Vector2(float(tiles) * side / sides, -(_how.high + 0.4) / TILE.y), Color(0.0, 0.25, 0.7), _bones_at(_how.high)))
	rows.append(top)
	inside.append(_middle(_how.high) + Vector3.DOWN * 0.6)
	_skin(rows, inside, true)
	_roots()
	for limb in _limbs:
		_limb(limb)
	_crown()


## Little light comes between the roots, in the hollows and round the limbs.
func _shade_of(turn: float, up: float, at: Vector3) -> float:
	var out := (at - _middle(up)).length() / _thick(up)
	var shade := lerpf(0.62, 1.0, smoothstep(0.85, 1.08, out)) if up > 0.9 else lerpf(0.5, 1.0, smoothstep(0.0, 0.9, up + 0.4 * (out - 1.2)))
	for limb in _limbs:
		var off := Vector2(angle_difference(turn, limb.turn) * _thick(up), up - limb.up).length()
		shade = minf(shade, lerpf(0.4, 1.0, smoothstep(limb.thick + 0.2, limb.thick + 0.75, off)))
	return shade


## Where moss can grow on it, how light it is there, and how far the bark is gone.
func _look(at: Vector3, shade: float, worn: float) -> Color:
	return Color(clampf(0.5 + 1.1 * _noise.get_noise_3d(at.x * 0.7, at.y * 0.45, at.z * 0.7 + 60.0), 0.0, 1.0), shade, worn)


## The three bones of the trunk at that height.
func _bones_at(up: float) -> Array:
	var first := smoothstep(0.7, 2.3, up)
	var second := smoothstep(_how.shoulders - 1.9, _how.shoulders - 0.5, up)
	return [[0, 1.0 - first], [1, first * (1.0 - second)], [2, first * second]]


## Roots that go on from the trunk, over the ground and into it.
func _roots() -> void:
	for i in 7 if _level < 2 else 0:
		var turn := TAU * (i + 0.35 * _rng.randf()) / 7.0
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		var long: float = _how.thick * _rng.randf_range(1.5, 2.6)
		var from: float = _how.thick * 1.1
		var bends := _rng.randf_range(-0.7, 0.7)
		for k in 8:
			var t := k / 7.0
			var way := Vector3(cos(turn + bends * t * t), 0.0, sin(turn + bends * t * t))
			var thick: float = _how.thick * lerpf(0.3, 0.07, pow(t, 0.7))
			path.append(way * (from + long * t) + Vector3.UP * (0.42 * _how.thick * pow(1.0 - t, 2.4) - 0.25 * thick - 0.3 * pow(t, 6.0)))
			radii.append(thick)
		_branch(path, radii, [9, 6, 4][_level], [[0, 1.0]], 0.0, 0.62)


# -- The limbs ---------------------------------------------------------------------

## The bones of a limb at [param along] metres from its shoulder, and how much each counts.
func _bones_along(number: int, along: float, long: float) -> Array:
	var at := clampf(along / long * GuardTree.PARTS - 0.5, 0.0, GuardTree.PARTS - 1.0)
	var first := mini(floori(at), GuardTree.PARTS - 2)
	var share := smoothstep(0.0, 1.0, at - first)
	var bone := GuardTree.TRUNK.size() + number * GuardTree.PARTS + first
	return [[bone, 1.0 - share], [bone + 1, share]]


## A place on a limb as it hangs, given as if it were straight up from its shoulder.
func _bent(limb: Dictionary, bones: Array, straight: Vector3) -> Vector3:
	var found := Vector3.ZERO
	for one: Array in bones:
		var i: int = (one[0] - GuardTree.TRUNK.size()) % GuardTree.PARTS
		found += (limb.parts[i] as Transform3D) * (straight - Vector3.UP * i * limb.long / GuardTree.PARTS) * one[1]
	return found


## How thick a limb is at [param along] metres from its shoulder, [param turn] round it.
func _limb_wide(limb: Dictionary, number: int, along: float, turn: float) -> float:
	var t: float = along / limb.long
	var wide: float = limb.thick * lerpf(1.0, 0.68, smoothstep(0.0, 0.7, t))
	# The burl in which it turns, and its elbow.
	wide += (0.2 + 0.32 * limb.thick) * exp(-pow(along / 0.42, 2.0)) + 0.3 * limb.thick * exp(-pow((t - 0.37) / 0.05, 2.0)) + 0.16 * limb.thick * exp(-pow((t - 0.62) / 0.035, 2.0))
	# The club: the wood swells into it from far down the arm, and it ends blunt.
	var from: float = along - (limb.long - 2.6 * limb.club)
	if from > 0.0:
		var in_club := clampf(from / (3.6 * limb.club), 0.0, 1.0)
		var fist: float = 0.92 * limb.club * smoothstep(0.0, 0.68, in_club) * sqrt(maxf(1.0 - pow(maxf(in_club - 0.66, 0.0) / 0.34, 2.6), 0.0))
		wide = lerpf(maxf(wide, fist), fist, smoothstep(0.5, 0.75, in_club))
		# With lumps as knuckles, most of them near its end.
		for k in 9:
			var angle := TAU * (k * 0.382 + 0.2 * _chance_of(number, k))
			var up := 0.5 + 0.42 * _chance_of(number, k + 20)
			var off := Vector2(angle_difference(turn, angle) * 0.9, (in_club - up) * 3.6).length() / (0.4 + 0.25 * _chance_of(number, k + 40))
			wide += limb.club * 0.27 * exp(-off * off * 1.9) * smoothstep(1.0, 0.86, in_club)
	wide *= 1.0 + 0.1 * cos(3.0 * (turn + 0.9 * along) + number) + 0.2 * _noise.get_noise_3d(cos(turn) * 0.9, along * 0.9 + 20.0 * number, sin(turn) * 0.9) + 0.09 * _noise.get_noise_3d(cos(turn) * 2.6, along * 2.8 + 20.0 * number, sin(turn) * 2.6)
	return maxf(wide, 0.0)


func _chance_of(number: int, k: int) -> float:
	return fposmod(sin((number * 57.0 + k + _noise.seed % 97) * 12.9898) * 43758.5453, 1.0)


## How far aside of a straight line it is there: it grew crooked.
func _crook(limb: Dictionary, number: int, along: float) -> Vector3:
	var t := clampf(along / limb.long, 0.0, 1.0)
	return Vector3(_noise.get_noise_2d(along * 0.38, 50.0 + 9.0 * number), 0.0, _noise.get_noise_2d(along * 0.38, 80.0 + 9.0 * number)) * 0.75 * sin(PI * t)


func _limb(limb: Dictionary) -> void:
	var number := _limbs.find(limb)
	var sides: int = LIMB_SIDES[_level]
	var end: float = limb.long + limb.club
	var rings := ceili((end + BEHIND) / LIMB_STEP[_level])
	var tiles := maxi(roundi(TAU * limb.thick / TILE.x), 1)
	var rows: Array[Array] = []
	var inside := PackedVector3Array()
	for ring in rings + 1:
		var along := lerpf(-BEHIND, end, float(ring) / rings)
		var bones := _bones_along(number, along, limb.long)
		var crook := _crook(limb, number, along)
		var worn := smoothstep(limb.long - 1.6 * limb.club, limb.long - 0.1 * limb.club, along)
		var row := []
		for side in sides + 1:
			var turn := TAU * (side % sides) / sides
			var wide := _limb_wide(limb, number, along, turn) * (1.0 if ring < rings else 0.0)
			var at := _bent(limb, bones, Vector3(cos(turn) * wide, along, sin(turn) * wide) + crook)
			var shade := lerpf(0.42, 1.0, smoothstep(0.35, 0.95, along))
			row.append(_corner(at, Vector2(float(tiles) * side / sides, -along / TILE.y), _look(at, shade, worn * clampf(0.75 + 0.9 * _noise.get_noise_3dv(at * 2.2), 0.0, 1.0)), bones))
		rows.append(row)
		inside.append(_bent(limb, bones, Vector3.UP * along + crook))
	_skin(rows, inside, false)
	if _level == 2:
		return
	# Pegs of broken branches on the club.
	for k in 5:
		var along: float = limb.long + limb.club * lerpf(-0.7, 0.45, _chance_of(number, 90 + k))
		var turn := TAU * (k + 0.5 * _chance_of(number, 95 + k)) / 5.0
		var bones := _bones_along(number, along, limb.long)
		var out := Vector3(cos(turn), 0.25, sin(turn)).normalized()
		var start := Vector3.UP * along + out * _limb_wide(limb, number, along, turn) * 0.75
		var long: float = limb.club * lerpf(0.4, 0.75, _chance_of(number, 100 + k))
		_branch(PackedVector3Array([_bent(limb, bones, start), _bent(limb, bones, start + out * long * 0.6), _bent(limb, bones, start + out * long)]), PackedFloat32Array([0.24 * limb.club, 0.17 * limb.club, 0.11 * limb.club]),
				[7, 5, 3][_level], bones, 0.9, 1.0)
	# What broke off along it, and a few twigs that still live.
	for k in 6:
		var along: float = limb.long * lerpf(0.2, 0.84, (k + _chance_of(number, 60 + k)) / 6.0)
		var turn := TAU * _chance_of(number, 70 + k)
		var bones := _bones_along(number, along, limb.long)
		var out := Vector3(cos(turn), 0.55, sin(turn)).normalized()
		var start := Vector3.UP * along + _crook(limb, number, along) + Vector3(cos(turn), 0.0, sin(turn)) * _limb_wide(limb, number, along, turn) * 0.5
		var lives := k % 3 == 1
		var long := (0.7 if lives else 0.3) + 0.35 * _chance_of(number, 80 + k)
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		for i in 5:
			var t := i / 4.0
			path.append(_bent(limb, bones, start + out * long * t + Vector3(0.0, 0.18 * long * t * t, 0.12 * sin(5.0 * t + k))))
			radii.append(limb.thick * lerpf(0.34, 0.05 if lives else 0.2, t))
		_branch(path, radii, [7, 4, 3][_level], bones, 0.0 if lives else 0.55, 1.0)
		if lives:
			_leaves(path[-1], path[-1] - path[-3], 0.5, bones)


# -- The rest ----------------------------------------------------------------------

## What is left of its crown: a few crooked branches, bare but for some leaves at their ends; and the stumps of limbs that it lost.
func _crown() -> void:
	var hangs := [[2, 1.0]]
	for i in int(_how.branches):
		var turn: float = TAU * (i + 0.5 * _rng.randf()) / _how.branches + 0.6
		var up: float = _how.high - _rng.randf_range(0.15, 0.75)
		var way := Vector3(cos(turn), _rng.randf_range(0.9, 2.2), sin(turn)).normalized()
		_twigs(_middle(up).lerp(_on_trunk(turn, up), 0.4), way, _rng.randf_range(1.5, 2.5), 0.2 * _how.thick, 0, hangs)
	for stump: Array in _how.stumps:
		var at := _middle(stump[1]).lerp(_on_trunk(stump[0], stump[1], false), 0.7)
		var way := Vector3(cos(stump[0]), 0.35, sin(stump[0])).normalized()
		_branch(PackedVector3Array([at, at + way * 0.45, at + way * 0.72, at + way * 0.86]), PackedFloat32Array([0.36, 0.27, 0.24, 0.16]), [11, 7, 5][_level], hangs, 0.9, 0.9)


func _twigs(from: Vector3, way: Vector3, long: float, thick: float, tier: int, bones: Array) -> void:
	var path := PackedVector3Array([from])
	var radii := PackedFloat32Array([thick])
	var parts := 6 - tier
	for i in parts:
		var turns := Vector3(_rng.randfn(), _rng.randfn() * 0.6, _rng.randfn()) * 0.33
		way = (way + turns + Vector3.UP * 0.08).normalized()
		path.append(path[-1] + way * long / parts)
		radii.append(thick * lerpf(1.0, 0.2, (i + 1.0) / parts))
	if _level < 2 or tier == 0:
		_branch(path, radii, [[9, 6, 4], [5, 4, 3], [3, 3, 3]][tier][_level], bones, 0.0, 1.0)
	if tier == 2 or tier == 1 and _rng.randf() < 0.35:
		# Hardly any leaves.
		if _rng.randf() < 0.3:
			_leaves(path[-1], way, 0.62, bones)
		if tier == 2:
			return
	for k in 2 + tier % 2:
		var at := _rng.randi_range(2, parts)
		var aside := way.cross(Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn())).normalized()
		_twigs(path[at], (way * 0.55 + aside * 0.8 + Vector3.UP * 0.25).normalized(), long * _rng.randf_range(0.42, 0.6), radii[at] * 0.72, tier + 1, bones)


## Wood along a path, that ends in a point, or broken: then that end is [param worn].
func _branch(path: PackedVector3Array, radii: PackedFloat32Array, sides: int, bones: Array, worn: float, shade: float) -> void:
	var rows: Array[Array] = []
	var inside := PackedVector3Array()
	var one := Vector3.ZERO
	var along := 0.0
	var tiles := maxi(roundi(TAU * radii[0] / TILE.x), 1)
	for i in path.size() + 1:
		var last := i == path.size()
		var k := mini(i, path.size() - 1)
		var ahead := (path[mini(k + 1, path.size() - 1)] - path[maxi(k - 1, 0)]).normalized()
		one = (one - ahead * one.dot(ahead)).normalized() if one != Vector3.ZERO else ahead.cross(Vector3(0.13, 0.31, 1.0)).normalized()
		var other := ahead.cross(one)
		if i > 0 and not last:
			along += path[i].distance_to(path[i - 1])
		var row := []
		for side in sides + 1:
			var turn := TAU * (side % sides) / sides
			var ragged := 1.0 + 0.12 * _noise.get_noise_3d(cos(turn), along * 2.0, sin(turn) + path[0].x)
			var at := path[k] + (one * cos(turn) + other * sin(turn)) * (0.0 if last else radii[k] * ragged)
			if worn > 0.0 and k == path.size() - 1:
				# Splinters where it broke.
				at += ahead * radii[k] * (0.9 * _noise.get_noise_2d(3.0 * turn, path[0].y * 5.0) if not last else -0.5)
			var gone := worn * smoothstep(0.55, 0.95, float(i) / path.size())
			row.append(_corner(at, Vector2(float(tiles) * side / sides, -along / TILE.y), _look(at, shade, gone), bones))
		rows.append(row)
		inside.append(path[k] - (ahead * 0.05 if last else Vector3.ZERO))
	_skin(rows, inside, false)


## Two cards with some leaves on a twig.
func _leaves(at: Vector3, way: Vector3, size: float, bones: Array) -> void:
	var up := way.normalized()
	var one := up.cross(Vector3(0.31, 0.2, 0.93)).normalized()
	var part := _part("guard_leaf")
	var chance := _rng.randf()
	for card in 2 if _level < 2 else 1:
		var aside := one.rotated(up, PI / 2.0 * card + chance)
		var facing := aside.cross(up)
		var cell := Vector2(_rng.randi() % CELLS, _rng.randi() % CELLS) / CELLS
		var first: int = part.at.size()
		for corner: Vector2 in [Vector2(-0.5, 0.0), Vector2(0.5, 0.0), Vector2(0.5, 1.0), Vector2(-0.5, 1.0)]:
			var place := at + (aside * corner.x + up * (corner.y - 0.08)) * size
			_put(part, _corner(place, cell + Vector2(corner.x + 0.5, 1.0 - corner.y) / CELLS, Color.WHITE, bones), (facing * 0.4 + (place - at).normalized() * 0.5 + Vector3.UP * 0.4).normalized(), Vector2(0.05 * corner.y, chance))
		part.faces.append_array([first, first + 1, first + 2, first, first + 2, first + 3])


# -- What lies in the ring ---------------------------------------------------------

## A limb that broke off, with its club still on it.
func _guard_limb() -> void:
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	for i in 12:
		var t := i / 11.0
		path.append(Vector3(lerpf(-1.25, 1.2, t), 0.12 + 0.16 * sin(PI * t) - 0.06 * t + 0.09 * smoothstep(0.7, 1.0, t), 0.3 * sin(3.3 * t) - 0.1))
		radii.append(0.13 - 0.045 * sin(PI * minf(t * 1.25, 1.0)) + 0.13 * exp(-pow((t - 0.86) / 0.1, 2.0)) - 0.07 * smoothstep(0.93, 1.0, t))
	path.reverse()
	radii.reverse()
	_branch(path, radii, [12, 7, 5][_level], [], 0.95, 0.85)
	for k in 3 if _level < 2 else 1:
		var at := path[3 + 2 * k]
		var way := Vector3(-0.4, 0.5 - 0.35 * k, 0.8 if k % 2 == 0 else -0.8).normalized()
		_branch(PackedVector3Array([at, at + way * 0.18, at + way * 0.36]), PackedFloat32Array([0.06, 0.04, 0.03]), [6, 4, 3][_level], [], 0.9, 0.9)


## A round shield of boards with a rim and a boss of iron, driven in on one side: it lies tilted, half in the earth.
func _guard_shield() -> void:
	_metal = Machines._Metal.new(_level)
	var lies := Transform3D(Basis(Vector3.RIGHT, 0.42) * Basis(Vector3.BACK, 0.2), Vector3(0.0, 0.1, 0.0))
	var dent := func(at: Vector3) -> Vector3:
		# The blow came down on this side.
		var off := Vector2(at.x - 0.17, at.z + 0.12).length()
		return lies * (at + Vector3.DOWN * (0.15 * exp(-off * off * 22.0) + 0.13 * at.length_squared()))
	var sides: int = [36, 18, 10][_level]
	for face in 2:
		var rows: Array[Array] = []
		var inside := PackedVector3Array()
		var under := -0.025 if face == 1 else 0.0
		for ring in 7:
			var row := []
			for side in sides + 1:
				var turn := TAU * (side % sides) / sides
				var at := Vector3(cos(turn), 0.0, sin(turn)) * 0.43 * ring / 6.0
				row.append(_corner(dent.call(at) + lies.basis.y * under, Vector2(at.x, at.z) * 1.4, Color(0.0, 0.8, 0.35), []))
			rows.append(row)
			inside.append(lies * (Vector3.UP * (-1.0 if face == 0 else 1.0)))
		_skin(rows, inside, false)
	var add := func(profile: Array[Vector2], steps: int) -> void:
		for i in profile.size() - 1:
			for side in steps:
				var corners := []
				var normals: Array[Vector3] = []
				for one: Array in [[side, i], [side + 1, i], [side + 1, i + 1], [side, i + 1]]:
					var turn: float = TAU * one[0] / steps
					corners.append(dent.call(Vector3(cos(turn) * profile[one[1]].x, 0.0, sin(turn) * profile[one[1]].x)) + lies.basis.y * profile[one[1]].y)
					var slope := profile[i + 1] - profile[i]
					normals.append((lies.basis * Vector3(cos(turn) * slope.y, -slope.x, sin(turn) * slope.y)).normalized())
				_metal_face(corners, normals)
	add.call([Vector2(0.462, -0.03), Vector2(0.462, 0.016), Vector2(0.425, 0.026), Vector2(0.4, 0.004)] as Array[Vector2], sides)
	add.call([Vector2(0.115, 0.0), Vector2(0.108, 0.018), Vector2(0.075, 0.03), Vector2(0.06, 0.062), Vector2(0.03, 0.085), Vector2(0.001, 0.09)] as Array[Vector2], sides / 2)


func _metal_face(corners: Array, normals: Array[Vector3]) -> void:
	var first: int = _metal.places.size()
	for i in 4:
		_metal.places.append(corners[i])
		_metal.normals.append(normals[i])
		_metal.uvs.append(Vector2(float(Machines.Band.IRON) / Machines.BANDS + 0.16 + 0.1 * [0, 0, 1, 1][i], (corners[i] as Vector3).x + (corners[i] as Vector3).z))
	var turns: bool = ((corners[1] as Vector3) - corners[0]).cross((corners[2] as Vector3) - corners[0]).dot(normals[0] + normals[2]) > 0.0
	_metal.indices.append_array([first, first + 2, first + 1, first, first + 3, first + 2] if turns else [first, first + 1, first + 2, first, first + 2, first + 3])


## A piece of turf that was torn out and lies on its side: earth and roots, and the grass still on it.
func _guard_clod() -> void:
	var sides: int = [14, 9, 6][_level]
	var rows: Array[Array] = []
	var inside := PackedVector3Array()
	var lies := Transform3D(Basis(Vector3.RIGHT, 0.7) * Basis(Vector3.UP, 0.4), Vector3(0.0, 0.1, 0.0))
	var profile: Array[Vector2] = [Vector2(0.0, -0.13), Vector2(0.14, -0.12), Vector2(0.23, -0.05), Vector2(0.27, 0.03), Vector2(0.24, 0.075), Vector2(0.12, 0.09), Vector2(0.0, 0.09)]
	for one in profile:
		var row := []
		for side in sides + 1:
			var turn := TAU * (side % sides) / sides
			var way := Vector3(cos(turn), 0.0, sin(turn))
			var wide := one.x * (1.0 + 0.55 * _noise.get_noise_3d(way.x * 1.3, one.y * 6.0, way.z * 1.3) + 0.3 * _noise.get_noise_3d(way.x * 4.0, one.y * 14.0, way.z * 4.0))
			row.append(_corner(lies * (way * wide + Vector3.UP * one.y), Vector2(3.0 * side / sides, one.y * 2.0 + one.x), Color(0.0, lerpf(0.7, 1.0, smoothstep(-0.1, 0.05, one.y)), 0.0), []))
		rows.append(row)
		inside.append(lies * Vector3.ZERO)
	_skin(rows, inside, false, "guard_earth")
	var part := _part("guard_grass")
	for i in [16, 9, 4][_level]:
		var turn := _rng.randf() * TAU
		var root := Vector3(cos(turn), 0.0, sin(turn)) * 0.2 * sqrt(_rng.randf()) + Vector3.UP * 0.07
		var way := Vector3(cos(turn) * _rng.randf_range(0.1, 0.8), 1.0, sin(turn) * _rng.randf_range(0.1, 0.8)).normalized()
		var aside := way.cross(Vector3(_rng.randfn(), 0.2, _rng.randfn())).normalized()
		var high := _rng.randf_range(0.17, 0.32)
		var first: int = part.at.size()
		var chance := _rng.randf()
		for corner: Vector2 in [Vector2(-0.5, 0.0), Vector2(0.5, 0.0), Vector2(0.5, 1.0), Vector2(-0.5, 1.0)]:
			# The grass of the desert's texture: tools/generate_desert_textures.py.
			_put(part, _corner(lies * (root + aside * corner.x * high * 0.9 + way * corner.y * high), Vector2(0.01 + 0.23 * (corner.x + 0.5), 0.99 - 0.23 * corner.y), Color.WHITE, []), Vector3.UP, Vector2(0.02 * corner.y, chance))
		part.faces.append_array([first, first + 1, first + 2, first, first + 2, first + 3])


# -- Meshes ------------------------------------------------------------------------

func _part(material: String) -> Dictionary:
	return _parts.get_or_add(material, {"at": PackedVector3Array(), "normal": PackedVector3Array(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "colour": PackedColorArray(), "bones": PackedInt32Array(),
			"weights": PackedFloat32Array(), "faces": PackedInt32Array(), "solid": PackedInt32Array()})


static func _corner(at: Vector3, uv: Vector2, colour: Color, bones: Array) -> Array:
	return [at, uv, colour, bones]


func _put(part: Dictionary, corner: Array, normal: Vector3, uv2 := Vector2.ZERO) -> void:
	part.at.append(corner[0])
	part.normal.append(normal)
	part.uv.append(corner[1])
	part.uv2.append(uv2)
	part.colour.append(corner[2])
	for i in 4 if not (corner[3] as Array).is_empty() else 0:
		var has: bool = i < corner[3].size()
		part.bones.append(corner[3][i][0] if has else 0)
		part.weights.append(corner[3][i][1] if has else 0.0)


## Faces between rows of corners, the last of each row again the first; [param inside] is of each row the place that it goes round.
func _skin(rows: Array[Array], inside: PackedVector3Array, solid: bool, material := "guard_bark") -> void:
	var part := _part(material)
	var first: int = part.at.size()
	var count: int = rows[0].size() - 1
	for row in rows.size():
		for i in count + 1:
			var here := i % count
			var round_: Vector3 = (rows[row][(here + 1) % count][0] as Vector3) - rows[row][(here + count - 1) % count][0]
			var on: Vector3 = (rows[mini(row + 1, rows.size() - 1)][here][0] as Vector3) - rows[maxi(row - 1, 0)][here][0]
			var normal := round_.cross(on).normalized()
			var out: Vector3 = rows[row][here][0] - inside[row]
			if not normal.is_normalized():
				normal = (inside[row] - inside[maxi(row - 1, 0)]).normalized() if out.length() < 1e-4 and row > 0 else out.normalized()
			if not normal.is_normalized():
				normal = Vector3.UP
			elif normal.dot(out) < 0.0 and out.length() > 1e-4:
				normal = -normal
			_put(part, rows[row][i], normal)
	for row in rows.size() - 1:
		for i in count:
			var at := first + row * (count + 1) + i
			for face: Array in [[at, at + 1, at + count + 2], [at, at + count + 2, at + count + 1]]:
				_face(part, face, solid)


## A face whose front is the side that its normals are on.
static func _face(part: Dictionary, face: Array, solid: bool) -> void:
	var facing: Vector3 = ((part.at[face[2]] as Vector3) - part.at[face[0]]).cross((part.at[face[1]] as Vector3) - part.at[face[0]])
	if facing.length_squared() < 1e-14:
		return
	if facing.dot((part.normal[face[0]] as Vector3) + part.normal[face[1]] + part.normal[face[2]]) < 0.0:
		face = [face[0], face[2], face[1]]
	part.faces.append_array(face)
	if solid:
		part.solid.append_array(face)


func _write(mesh: ArrayMesh) -> PackedVector3Array:
	var solid := PackedVector3Array()
	for material: String in _parts:
		var part: Dictionary = _parts[material]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		for what: Array in [[Mesh.ARRAY_VERTEX, "at"], [Mesh.ARRAY_NORMAL, "normal"], [Mesh.ARRAY_TEX_UV, "uv"], [Mesh.ARRAY_TEX_UV2, "uv2"], [Mesh.ARRAY_COLOR, "colour"], [Mesh.ARRAY_INDEX, "faces"], [Mesh.ARRAY_BONES, "bones"],
				[Mesh.ARRAY_WEIGHTS, "weights"]]:
			if not part[what[1]].is_empty():
				arrays[what[0]] = part[what[1]]
		for i: int in part.solid:
			solid.append(part.at[i])
		_add(mesh, arrays, material)
	if _metal != null:
		_add(mesh, _metal.arrays(), "water_brass")
	return solid


static func _add(mesh: ArrayMesh, arrays: Array, material: String) -> void:
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.index()
	tool.generate_tangents()
	tool.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, load(MATERIAL % material))
