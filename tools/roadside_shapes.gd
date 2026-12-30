extends "res://tools/guard_shapes.gd"
## The signpost trees and the umbrella trees that stand by the roads (#463; docs/design/trees-and-foliage.md, "The trees by the roads"), for tools/generate_wonders.gd.
##
## A signpost is a small, sturdy trunk; the branches that point are pieces of their own, which scripts/world/sign_tree.gd puts on it, one for each name. Such a branch grows out of the trunk's middle towards x,
## and its wood is flat, towards z and away from it, where the name comes: the meta "board" of its scene says where. The meta "arms" of a trunk are the places for them, the highest first.
##
## The leaves of an umbrella tree are fans with folds, as the mesh has them open; scenes/world/umbrella_leaf.gdshader folds them, by what a corner says: UV is where it is on its leaf, from side to side (-1 to
## 1) and outwards (0 to 1), CUSTOM0 the place where the leaf turns and which way it grows, as an angle, and CUSTOM1 how long it is, how far it goes to each side, as an angle, a chance, and how far it droops.

const ROADSIDE := {
	"signpost_a": {"high": 3.6, "thick": 0.17, "leans": 0.1, "turns": 0.4, "branches": 5, "moss": 0.0, "arms": 5},
	"signpost_b": {"high": 3.7, "thick": 0.21, "leans": -0.16, "turns": 2.1, "branches": 4, "moss": 0.1, "arms": 5},
	"signpost_c": {"high": 3.55, "thick": 0.15, "leans": 0.2, "turns": 4.4, "branches": 6, "moss": -0.05, "arms": 5},
	"signpost_old": {"high": 3.75, "thick": 0.34, "leans": 0.3, "turns": 1.2, "branches": 3, "moss": 0.3, "arms": 5},
	"signpost_arm_a": {"board": 0.8, "tall": 0.145, "crooked": 0.02},
	"signpost_arm_b": {"board": 1.1, "tall": 0.15, "crooked": 0.03},
	"signpost_arm_c": {"board": 1.45, "tall": 0.15, "crooked": 0.035},
	"signpost_arm_old": {"board": 1.6, "tall": 0.22, "crooked": 0.07},
	"signpost_arm_self": {"board": 0.98, "tall": 0.145, "crooked": 0.02, "back": true},
	"umbrella_tree_a": {"high": 4.55, "thick": 0.15, "leans": 0.12, "tiers": [[4.3, 9, 3.2, 0.5]]},
	"umbrella_tree_b": {"high": 5.6, "thick": 0.21, "leans": 0.2, "tiers": [[4.45, 10, 3.75, 0.55], [5.4, 6, 2.0, 0.35]]},
	"umbrella_tree_c": {"high": 4.15, "thick": 0.13, "leans": 0.55, "tiers": [[3.95, 7, 2.95, 0.6]]},
}
## Metres from the highest branch that points down to each next one, and from it to the top of the trunk.
const ARM_STEP := 0.325
const ARM_BELOW := 0.42
## Metres from the middle of the trunk to where the flat wood begins, and how thick it is, to one side.
const BOARD_FROM := 0.42
## How thick a branch is, to one side, from which on it is solid.
const SOLID_FROM := 0.075
const FLAT := 0.028
const SIGNPOST := "signpost_"
const ARM := "signpost_arm_"
const UMBRELLA := "umbrella_"
## Folds of a leaf to one side; and corners along it, in each level of detail.
const FOLDS := 4
const ALONG: Array[int] = [12, 7, 4]

var _custom: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]


static func build(mesh: ArrayMesh, id: String, level: int) -> PackedVector3Array:
	var made := new()
	made._begin(id, level)
	if id.begins_with(ARM):
		made._arm()
	elif id.begins_with(SIGNPOST):
		made._post()
	else:
		made._umbrella()
	return made._write(mesh)


## What the game has to know of it goes to the scene [param root].
static func tell(root: Node3D, id: String) -> void:
	var made := new()
	made._begin(id, 0)
	if id.begins_with(ARM):
		root.set_meta(&"board", Rect2(BOARD_FROM, -made._how.tall, made._how.board, 2.0 * made._how.tall))
		root.set_meta(&"flat", FLAT)
	elif id.begins_with(SIGNPOST):
		var arms := PackedVector3Array()
		for i in int(made._how.arms):
			arms.append(made._middle(made._how.high - ARM_BELOW - ARM_STEP * i))
		root.set_meta(&"arms", arms)
	else:
		var wide: float = made._how.tiers[0][2]
		root.set_meta(&"roof", Vector4(made._middle(made._how.tiers[0][0]).x, made._how.tiers[0][0], made._middle(made._how.tiers[0][0]).z, wide))


func _begin(id: String, level: int) -> void:
	_level = level
	_how = ROADSIDE[id].duplicate()
	_how["shoulders"] = _how.get("high", 1.0)
	_noise.seed = hash(id) % 10000
	_noise.frequency = 1.0
	_rng.seed = hash(id)


func _bones_at(_up: float) -> Array:
	return []


## It has no skeleton.
func _put(part: Dictionary, corner: Array, normal: Vector3, uv2 := Vector2.ZERO) -> void:
	super(part, [corner[0], corner[1], corner[2], []], normal, uv2)


func _part(material: String) -> Dictionary:
	return super({"guard_bark": "umbrella_bark" if _how.has("tiers") else "signpost_bark", "guard_leaf": "signpost_leaf"}.get(material, material))


## As scenes/world/living_roots.gdshader has it: how bare the wood is, how much moss can grow there, and how light it is.
func _look(at: Vector3, shade: float, worn: float) -> Color:
	var moss := clampf(0.75 + float(_how.get("moss", 0.0)) + 0.8 * _noise.get_noise_3d(at.x * 0.7, at.y * 0.45, at.z * 0.7 + 60.0), 0.0, 1.0)
	return Color(worn, moss, shade) if not _how.has("tiers") else Color(0.4 * moss * (1.0 - smoothstep(0.6, 2.2, at.y)), shade, 0.0)


# -- The trunk ---------------------------------------------------------------------

func _middle(up: float) -> Vector3:
	var t := clampf(up / float(_how.high), 0.0, 1.2)
	var way := Vector2.from_angle(_how.get("turns", 0.7))
	# It leans one way, and rights itself.
	var out: float = _how.leans * sin(t * PI * 0.72) + 0.035 * _noise.get_noise_2d(up * 1.1, 4.0) * smoothstep(0.0, 0.3, t)
	return Vector3(way.x * out, up, way.y * out + 0.06 * _noise.get_noise_2d(up * 0.8, 44.0) * smoothstep(0.0, 0.3, t))


func _thick(up: float) -> float:
	var t := up / float(_how.high)
	if _how.has("tiers"):
		return _how.thick * (1.0 - 0.45 * smoothstep(0.0, 0.75, t) + 0.35 * exp(-pow((up - _how.tiers[0][0] + 0.12) / 0.2, 2.0)))
	return _how.thick * (1.0 - 0.22 * smoothstep(0.0, 0.45, t) + 0.2 * smoothstep(0.7, 0.9, t) - 0.25 * smoothstep(0.93, 1.0, t))


func _on_trunk(turn: float, up: float, _with_knots := true) -> Vector3:
	var way := Vector3(cos(turn), 0.0, sin(turn))
	var wide := _thick(up)
	var slim: bool = _how.has("tiers")
	var twisted := turn + 0.8 * up
	wide *= 1.0 + (0.03 if slim else 0.09) * cos(3.0 * twisted) + (0.02 if slim else 0.05) * cos(5.0 * twisted + 1.3) + (0.08 if slim else 0.22) * _noise.get_noise_3d(way.x * 1.2, up * 1.5, way.z * 1.2)
	wide += _how.thick * 0.12 * _noise.get_noise_3d(way.x * 3.5, up * 4.4, way.z * 3.5)
	var root := pow(0.5 + 0.5 * cos(5.0 * turn + 2.2 * _noise.get_noise_2d(way.x, way.z + 7.0)), 1.6)
	wide += _how.thick * ((0.7 if slim else 1.25) * root + 0.12) * exp(-maxf(up + 0.05, 0.0) / (1.3 * _how.thick))
	return _middle(up) + way * wide


func _trunk() -> void:
	var sides: int = [22, 13, 7][_level]
	var rings: int = [44, 20, 8][_level]
	var rows: Array[Array] = []
	var inside := PackedVector3Array()
	for ring in rings + 1:
		var up: float = lerpf(-0.35, _how.high, pow(float(ring) / rings, 1.2))
		var row := []
		for side in sides + 1:
			var turn := TAU * (side % sides) / sides
			var at := _on_trunk(turn, up)
			if ring == rings:
				at = at.lerp(_middle(up), 0.45)
			row.append(_corner(at, Vector2(float(side) / sides, -up / TILE.y), _look(at, _shade_of(turn, up, at), 0.0), []))
		rows.append(row)
		inside.append(_middle(up))
	var top := []
	for side in sides + 1:
		top.append(_corner(_middle(_how.high) + Vector3.UP * 0.03, Vector2(float(side) / sides, -(_how.high + 0.2) / TILE.y), _look(_middle(_how.high), 0.9, 0.6), []))
	rows.append(top)
	inside.append(_middle(_how.high) + Vector3.DOWN * 0.6)
	_skin(rows, inside, true)


func _shade_of(_turn: float, up: float, at: Vector3) -> float:
	return lerpf(0.55, 1.0, smoothstep(0.0, 0.35, up + 0.5 * maxf((at - _middle(up)).length() / _thick(up) - 1.1, 0.0)))


func _post() -> void:
	_trunk()
	_roots()
	# Its crown: a few crooked branches, with leaves at some ends.
	var bare: bool = _how.moss > 0.2
	for i in int(_how.branches):
		var turn: float = TAU * (i + 0.5 * _rng.randf()) / _how.branches + 0.6
		var way := Vector3(cos(turn), _rng.randf_range(0.7, 2.0), sin(turn)).normalized()
		_twigs(_middle(_how.high - 0.06), way, _rng.randf_range(0.7, 1.15), 0.34 * _how.thick, 0 if not bare or i == 0 else 1, [])
	# Knots, where branches fell off.
	for i in 3 if _level < 2 else 0:
		var turn := _rng.randf() * TAU
		var up := _rng.randf_range(0.5, 1.6)
		var way := Vector3(cos(turn), 0.3, sin(turn)).normalized()
		var at := _middle(up) + way * _thick(up) * 0.6
		_branch(PackedVector3Array([at, at + way * _how.thick * 0.6, at + way * _how.thick * 0.85]), PackedFloat32Array([0.4, 0.3, 0.24].map(func(r: float) -> float: return r * _how.thick)), [9, 6, 4][_level], [], 0.95, 0.9)


# -- A branch that points ----------------------------------------------------------

func _arm() -> void:
	var long: float = _how.board
	var tall: float = _how.tall
	# How far along, how high and how thick it is to one side, and how flat: 0 is round, 1 a board.
	var line: Array[Array] = [[0.0, 0.1, 0.1, 0.0], [0.13, 0.115, 0.115, 0.0], [0.22, 0.085, 0.085, 0.0], [0.31, 0.066, 0.058, 0.0], [BOARD_FROM - 0.04, 0.8 * tall, 0.05, 0.4], [BOARD_FROM, 0.97 * tall, 0.045, 1.0]]
	for i in [7, 4, 1][_level]:
		line.append([BOARD_FROM + long * (i + 1.0) / ([7, 4, 1][_level] + 1.0), tall, 0.045, 1.0])
	line.append_array([[BOARD_FROM + long, 0.96 * tall, 0.045, 1.0], [BOARD_FROM + long + 0.07, 0.6 * tall, 0.044, 0.5], [BOARD_FROM + long + 0.15, 0.3 * tall, 0.034, 0.0], [BOARD_FROM + long + 0.3, 0.018, 0.018, 0.0], [BOARD_FROM + long + 0.42, 0.006, 0.006, 0.0]])
	if _how.has("back"):
		line.resize(line.size() - 2)
		_back(long, tall)
	var sides: int = [28, 16, 8][_level]
	var rows: Array[Array] = []
	var inside := PackedVector3Array()
	for one in line:
		var x: float = one[0]
		var t := clampf((x - BOARD_FROM) / long, 0.0, 1.0)
		var beyond := maxf(x - BOARD_FROM - long, 0.0)
		# The twig at its end goes on upwards; what is flat stays level, or the name would not fit.
		var middle := Vector3(x, 0.9 * beyond * beyond - 0.04 * smoothstep(0.35, 0.0, x) + _how.crooked * 0.6 * sin(3.0 * x), 0.5 * _how.crooked * sin(5.0 * x) * (1.0 - one[3]))
		var row := []
		for side in sides + 1:
			var turn := TAU * (side % sides) / sides
			var c := cos(turn)
			var s := sin(turn)
			# From round to a board with round edges.
			var power := lerpf(1.0, 0.32, one[3])
			var y := signf(c) * pow(absf(c), power)
			var z := signf(s) * pow(absf(s), power)
			var rim := smoothstep(0.7, 0.86, absf(y))
			var edge := 1.0 + (0.16 * _noise.get_noise_2d(x * 4.0, 7.0 + 5.0 * signf(y)) + 0.05 * _noise.get_noise_2d(x * 13.0, 3.0 * signf(y))) * absf(y) * (1.0 if one[3] > 0.0 else 0.4)
			# A lip of bark round the flat wood.
			var deep: float = lerpf(one[2], lerpf(FLAT, one[2], rim), one[3])
			var at := middle + Vector3(0.0, y * one[1] * edge, z * deep)
			var bare: float = one[3] * (1.0 - rim) * smoothstep(0.3, 0.6, absf(z)) * smoothstep(-0.01, 0.05, t) * smoothstep(1.02, 0.95, t)
			row.append(_corner(at, Vector2(float(side) / sides, -x / TILE.y), _look(at + Vector3(0.0, 2.0, 0.0), lerpf(0.55, 1.0, smoothstep(0.05, 0.3, x)) * lerpf(1.0, 0.9, rim * one[3]), bare), []))
		rows.append(row)
		inside.append(middle)
	rows.append((rows[-1] as Array).map(func(_corner_: Array) -> Array: return _corner(inside[-1] + Vector3.RIGHT * 0.02, _corner_[1], _corner_[2], [])))
	inside.append(inside[-1] + Vector3.LEFT * 0.02)
	_skin(rows, inside, false)
	if _level == 2:
		return
	# Twigs that go on from it.
	for i in 3:
		var x: float = BOARD_FROM + long * [0.12, 0.62, 1.05][i] + 0.05 * _rng.randfn()
		var up := 1.0 if i != 1 else -1.0
		var at := Vector3(x, up * tall * (0.85 if i < 2 else 0.4), 0.0)
		var way := Vector3(_rng.randf_range(0.5, 0.9), up, 0.7 * _rng.randfn()).normalized()
		var size: float = _rng.randf_range(0.16, 0.3) * (1.5 if _how.crooked > 0.05 else 1.0)
		_branch(PackedVector3Array([at, at + way * size * 0.5, at + way * size + Vector3(0.0, 0.03, 0.02)]), PackedFloat32Array([0.017, 0.011, 0.004]), [5, 3][_level], [], 0.0, 1.0)
		if i != 1:
			_leaves(at + way * size * 0.8, way, 0.2, [])


## The branch of the Nearly Garden (#466): its end turns round over what it says, and points at its own trunk.
func _back(long: float, tall: float) -> void:
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var from := BOARD_FROM + long
	var steps: int = [12, 8, 5][_level]
	for i in steps + 1:
		var turn := lerpf(-0.42 * PI, 0.5 * PI, float(i) / steps)
		path.append(Vector3(from + 0.1 + 0.19 * cos(turn), 0.17 + 0.19 * sin(turn), 0.03 * sin(2.0 * turn)))
		radii.append(lerpf(0.045, 0.034, float(i) / steps))
	for i in [6, 4, 2][_level]:
		var t: float = (i + 1.0) / [6, 4, 2][_level]
		path.append(Vector3(lerpf(from + 0.1, BOARD_FROM - 0.1, t), 0.36 + 0.02 * sin(5.0 * t), 0.02 * sin(4.0 * t)))
		radii.append(lerpf(0.034, 0.016, t))
	_branch(path, radii, [9, 6, 4][_level], [], 0.2, 1.0)
	# As the head of an arrow.
	for up: float in [-1.0, 1.0]:
		_branch(PackedVector3Array([path[-1], path[-1] + Vector3(0.09, 0.055 * up, 0.0), path[-1] + Vector3(0.2, 0.1 * up, 0.0)]), PackedFloat32Array([0.016, 0.019, 0.009]), [6, 4, 3][_level], [], 0.2, 1.0)


# -- An umbrella tree --------------------------------------------------------------

func _umbrella() -> void:
	_trunk()
	_roots()
	for tier: Array in _how.tiers:
		var middle := _middle(tier[0])
		var count: int = tier[1]
		for i in count:
			var turn := TAU * (i + 0.05 * _rng.randfn()) / count
			var out := Vector3(cos(turn), 0.0, sin(turn))
			var hinge := middle + out * 0.02 + Vector3.DOWN * 0.05 * (i % 2)
			_leaf(hinge, turn, tier[2] * _rng.randf_range(0.94, 1.05), PI / count * 1.42, tier[3])
	if _level < 2:
		# The brass that a tinkerer put round it, below where they turn.
		_metal = Machines._Metal.new(_level)
		var top: float = _how.tiers[0][0]
		_collar(top - 0.17, _thick(top - 0.17) + 0.045, 0.05)
	# A bud on top.
	var end := _middle(_how.high)
	_branch(PackedVector3Array([end + Vector3.DOWN * 0.1, end + Vector3.UP * 0.12, end + Vector3.UP * 0.3, end + Vector3.UP * 0.52]), PackedFloat32Array([0.07, 0.1, 0.075, 0.01]), [9, 6, 4][_level], [], 0.0, 1.0)


## A ring of brass round the trunk at that height.
func _collar(up: float, wide: float, tall: float) -> void:
	var sides: int = [24, 12][_level]
	var middle := _middle(up)
	var profile: Array[Vector2] = [Vector2(wide - 0.03, -tall), Vector2(wide, -tall), Vector2(wide + 0.012, 0.0), Vector2(wide, tall), Vector2(wide - 0.03, tall)]
	for i in profile.size() - 1:
		for side in sides:
			var first: int = _metal.places.size()
			for one: Array in [[side, i], [side + 1, i], [side + 1, i + 1], [side, i + 1]]:
				var turn: float = TAU * one[0] / sides
				var slope := profile[i + 1] - profile[i]
				_metal.places.append(middle + Vector3(cos(turn) * profile[one[1]].x, profile[one[1]].y, sin(turn) * profile[one[1]].x))
				_metal.normals.append(Vector3(cos(turn) * slope.y, -slope.x, sin(turn) * slope.y).normalized())
				_metal.uvs.append(Vector2(float(Machines.Band.BRASS) / Machines.BANDS + 0.03 + 0.1 * (one[1] - i), turn * wide))
			_metal.indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])


func _leaf(hinge: Vector3, turn: float, long: float, half: float, droops: float) -> void:
	var part := _parts.get_or_add("umbrella_leaf", {"at": PackedVector3Array(), "normal": PackedVector3Array(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "colour": PackedColorArray(), "bones": PackedInt32Array(),
			"weights": PackedFloat32Array(), "faces": PackedInt32Array(), "solid": PackedInt32Array()}) as Dictionary
	var across: int = 2 * FOLDS * ([2, 1, 1][_level] as int)
	var along: int = ALONG[_level]
	var first: int = part.at.size()
	var chance := _rng.randf()
	for row in along + 1:
		for i in across + 1:
			var uv := Vector2(2.0 * i / across - 1.0, pow(float(row) / along, 0.8))
			var angle := turn + uv.x * half
			part.at.append(hinge + Vector3(cos(angle), 0.0, sin(angle)) * long * uv.y + Vector3.UP * long * (0.3 * uv.y - 0.72 * droops * uv.y * uv.y))
			part.normal.append(Vector3.UP)
			part.uv.append(uv)
			_custom[0].append_array([hinge.x, hinge.y, hinge.z, turn])
			_custom[1].append_array([long, half, chance, droops])
	for row in along:
		for i in across:
			var at := first + row * (across + 1) + i
			part.faces.append_array([at, at + 1, at + across + 2, at, at + across + 2, at + across + 1])


## A branch is solid when it is as thick as an arm, and so is the tip of an umbrella tree.
func _skin(rows: Array[Array], inside: PackedVector3Array, solid: bool, material := "guard_bark") -> void:
	super(rows, inside, solid or _how.has("tiers") or (rows[0][0][0] as Vector3).distance_to(inside[0]) > SOLID_FROM, material)


func _write(mesh: ArrayMesh) -> PackedVector3Array:
	var leaves: Dictionary = _parts.get("umbrella_leaf", {})
	_parts.erase("umbrella_leaf")
	var solid := super(mesh)
	if not leaves.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = leaves.at
		arrays[Mesh.ARRAY_NORMAL] = leaves.normal
		arrays[Mesh.ARRAY_TEX_UV] = leaves.uv
		arrays[Mesh.ARRAY_CUSTOM0] = _custom[0]
		arrays[Mesh.ARRAY_CUSTOM1] = _custom[1]
		arrays[Mesh.ARRAY_INDEX] = leaves.faces
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
		mesh.surface_set_material(mesh.get_surface_count() - 1, load(MATERIAL % "umbrella_leaf"))
	return solid
