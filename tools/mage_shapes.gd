extends "res://tools/garden_shapes.gd"
## What mages made in the desert (#459; docs/design/trees-and-foliage.md, "The trees that mages made"), for tools/generate_wonders.gd: the water trees, with the brass tap that tinkerers put
## in them, and the burning bush.
##
## The tap of a water tree is on its side towards z, and one stands before it there: TAP in scripts/world/wonder_field.gd says where. The flames of the bush are cards that
## scenes/world/bush_fire.gdshader moves: a corner says in UV how many metres it is to the side of its card and whether it is above, and in UV2 how high the flame is, in metres, or below 0
## that it is a spark, and a chance.

const Machines := preload("res://tools/tree_machines.gd")
## Id -> what is made, as KINDS has it.
## water_tree: trunk: how high it is up to its crown; belly: how thick, to one side; wide: how far the crown goes out; tap: which, or none.
const MADE := {
	"water_tree_a": ["water_tree", {"trunk": 3.5, "belly": 0.92, "wide": 2.1, "arms": 6, "tap": "bucket"}],
	"water_tree_b": ["water_tree", {"trunk": 2.9, "belly": 1.14, "wide": 2.3, "arms": 7, "tap": "trough"}],
	"water_tree_c": ["water_tree", {"trunk": 4.2, "belly": 0.86, "wide": 2.0, "arms": 5, "tap": "mended"}],
	"water_tree_wild": ["water_tree", {"trunk": 4.6, "belly": 1.2, "wide": 2.6, "arms": 7, "tap": ""}],
	"burning_bush": ["burning_bush", {"stems": 15, "high": 1.35, "wide": 1.35, "leaves": 70, "card": 0.5}],
}
## How thick a trunk is against its belly, from the ground to its crown: as a bottle.
const BOTTLE: Array[float] = [0.93, 0.97, 1.0, 1.0, 0.96, 0.87, 0.74, 0.59, 0.45, 0.35, 0.3]
## Sides round a trunk, in each level of detail; and rings up it.
const AROUND: Array[int] = [56, 28, 14]
const UP: Array[int] = [34, 16, 8]
## Of what one bumps into instead of the twigs of the bush: how far out and how high.
const HULL: Array[Vector2] = [Vector2(1.15, -0.2), Vector2(1.2, 0.45), Vector2(0.75, 1.15), Vector2(0.02, 1.9)]
const BRASS := Machines.Band.BRASS
const COPPER := Machines.Band.COPPER
const IRON := Machines.Band.IRON

var _metal: Machines._Metal
var _bottle := {}


static func build(mesh: ArrayMesh, id: String, level: int) -> Variant:
	var made := new()
	made._noise.seed = hash(id) % 10000
	made._noise.frequency = 1.0
	made._metal = Machines._Metal.new(level)
	made._metal.chance.seed = hash(id)
	var solid: Variant = made._made(mesh, id, MADE[id], level)
	if solid != null and id == "burning_bush":
		return made._hull()
	return solid


func _write(mesh: ArrayMesh) -> PackedVector3Array:
	if not _metal.places.is_empty():
		_parts["water_brass"] = {"arrays": _metal.arrays()}
	return super(mesh)


# -- The trunk ---------------------------------------------------------------------

func _water_tree(how: Dictionary) -> bool:
	_bottle = how
	var sides: int = AROUND[_level]
	var rings: int = UP[_level]
	var rows: Array[Array] = []
	var inside := PackedVector3Array()
	for ring in rings + 1:
		# Closer together at its foot, where the roots go out.
		var up: float = lerpf(-0.25, how.trunk, pow(float(ring) / rings, 1.15))
		var row := []
		for side in sides + 1:
			var turn := TAU * (side % sides) / sides
			row.append([_on_trunk(turn, up), Vector2(4.0 * side / sides, -up / 1.5), 1.0])
		rows.append(row)
		inside.append(_middle(up))
	_skin("water_bark", 0.0, rows, inside)
	_arms(how)
	if not how.tap.is_empty():
		call("_tap_" + how.tap)
		_green()
	else:
		_marked()
	return true


## The middle of the trunk at that height: it leans a little, and rights itself.
func _middle(up: float) -> Vector3:
	var t := clampf(up / _bottle.trunk, 0.0, 1.0)
	return Vector3(0.16 * _noise.get_noise_1d(3.0) * 4.0 * t * t, up, 0.1 * _noise.get_noise_1d(9.0) * 4.0 * t * t)


## The place on its skin, seen from its middle in the direction [param turn]: PI / 2 is towards z.
func _on_trunk(turn: float, up: float) -> Vector3:
	var t := clampf(up / _bottle.trunk, 0.0, 1.0) * (BOTTLE.size() - 1)
	var i := mini(floori(t), BOTTLE.size() - 2)
	var wide: float = cubic_interpolate(BOTTLE[i], BOTTLE[i + 1], BOTTLE[maxi(i - 1, 0)], BOTTLE[mini(i + 2, BOTTLE.size() - 1)], t - i)
	var way := Vector3(cos(turn), 0.0, sin(turn))
	# Not quite round, tight, with a few folds where it is full, and roots that go into the ground.
	wide *= 1.0 + 0.03 * cos(2.0 * turn + 1.0) + 0.025 * cos(3.0 * turn + _noise.get_noise_1d(20.0) * 9.0) + 0.05 * _noise.get_noise_3d(way.x * 0.9, up * 0.55, way.z * 0.9)
	wide -= 0.022 * pow(0.5 + 0.5 * cos(up * 13.0 + 1.4 * sin(turn * 2.0 + up)), 9.0) * smoothstep(0.55, 0.8, up / _bottle.trunk)
	var root := pow(0.5 + 0.5 * cos(turn * 5.0 + 2.5 * _noise.get_noise_2d(way.x, way.z)), 2.0)
	var low := exp(-maxf(up, -0.1) / 0.17)
	return _middle(up) + way * (_bottle.belly * wide + 0.26 * low * root)


## The branches round its top, short and thick, and the leaves at their ends.
func _arms(how: Dictionary) -> void:
	var grows := {"high": how.trunk + 1.35, "wide": how.wide, "crooked": 0.24, "forks": 2}
	var limbs := []
	var ends := []
	var top := _middle(how.trunk)
	for arm in int(how.arms):
		var turn: float = TAU * arm / how.arms + _rng.randf_range(-0.25, 0.25)
		var out := Vector3(cos(turn), 0.0, sin(turn))
		var from := top + Vector3.DOWN * (0.1 + 0.3 * (arm % 2)) + out * 0.03
		_grow(grows, from, (out * 0.8 + Vector3.UP * _rng.randf_range(0.7, 1.1)).normalized(), how.wide * _rng.randf_range(0.38, 0.5), how.belly * 0.155, 1, limbs, ends)
	_grow(grows, top + Vector3.DOWN * 0.2, Vector3.UP, 0.75, how.belly * 0.21, 1, limbs, ends)
	for limb: Array in limbs:
		if _level == 2 and limb[2] == 3:
			continue
		var path: PackedVector3Array = limb[0]
		var radii: PackedFloat32Array = limb[1]
		for i in radii.size():
			# Swollen as the trunk is, and blunt.
			radii[i] = maxf(radii[i], 0.022) * (1.1 + 0.12 * sin(i * 2.6 + limb[2]))
		_bark("water_bark", path, radii, maxi([[10, 8, 6], [7, 5, 4], [5, 4, 3]][_level][limb[2] - 1], 3), Vector2(1.0, 1.5))
	for i in ends.size():
		var numbers := Vector2(_rng.randf() * TAU, _rng.randf_range(0.27, 0.37))
		if _level < 2 or i % 2 == 0:
			_rosette(ends[i][0], ((ends[i][1] as Vector3) + Vector3.UP * 0.55).normalized(), numbers.x, numbers.y * [1.0, 1.18, 1.5][_level])


## Thick leaves round the end of a branch, that open as a flower does.
func _rosette(at: Vector3, up: Vector3, start: float, size: float) -> void:
	var one := up.cross(Vector3(0.31, 0.2, 0.93)).normalized()
	var other := up.cross(one)
	var count: int = [12, 7, 6][_level]
	var part := _part("water_leaf")
	for k in count:
		var t := (k + 0.5) / count
		var turn := start + k * 2.39996
		var out := one * cos(turn) + other * sin(turn)
		var way := (out * lerpf(0.35, 1.0, sqrt(t)) + up * lerpf(1.0, 0.02, t)).normalized()
		var over := (up - way * up.dot(way)).normalized()
		var aside := way.cross(over)
		var long := size * lerpf(0.72, 1.0, t) * (0.9 + 0.2 * sin(k * 5.1))
		var wide: float = long * [0.18, 0.24, 0.27][_level]
		var foot := at - up * 0.05 * t + out * 0.012
		var half := foot + way * long * 0.45 - over * long * 0.06
		var tip := foot + way * long + over * long * 0.05
		var sky := lerpf(1.0, 0.6, t)
		var corners: Array = [[foot, (over - way * 0.3).normalized()], [half - aside * wide, (over * 0.55 - aside).normalized()], [half + aside * wide, (over * 0.55 + aside).normalized()], [tip, over]]
		var first: int = part.at.size()
		for i in 4:
			_corner(part, corners[i][0], corners[i][1], Vector2(0.0, i / 3.0), Vector2(FRUIT, sky * [0.55, 0.9, 0.9, 1.0][i]))
		if _level == 0:
			# As thick as a finger: a back and a hollow front.
			_corner(part, half + over * wide * 0.1, over, Vector2.ZERO, Vector2(FRUIT, sky))
			_corner(part, half - over * wide * 0.75, -over, Vector2.ZERO, Vector2(FRUIT, sky * 0.6))
			for face: Array in [[0, 1, 4], [0, 4, 2], [1, 3, 4], [4, 3, 2], [0, 5, 1], [0, 2, 5], [1, 5, 3], [5, 2, 3]]:
				part.faces.append_array(face.map(func(i: int) -> int: return first + i))
		else:
			part.faces.append_array([first, first + 1, first + 2, first + 1, first + 3, first + 2])


# -- The taps ----------------------------------------------------------------------

const AHEAD := PI / 2.0


## The place [param out] metres before the bark, so many to the right of the middle of its front, seen from before it.
func _front(right: float, up: float, out := 0.0) -> Vector3:
	var turn := AHEAD - right / float(_bottle.belly)
	var at := _on_trunk(turn, up)
	return at + Vector3(cos(turn), 0.0, sin(turn)) * out


## The band of a metal round the trunk, with rivets, and a clasp in front with a bolt on each side.
func _band(up: float, wide: float, metal: Machines.Band, tilt := 0.0) -> void:
	var sides: int = AROUND[_level]
	# The edge of its cross section: how far up and how far before the bark.
	var edge: Array[Vector2] = [Vector2(-0.5 * wide, -0.03), Vector2(-0.5 * wide, 0.022), Vector2(-0.36 * wide, 0.034), Vector2(0.36 * wide, 0.034), Vector2(0.5 * wide, 0.022), Vector2(0.5 * wide, -0.03)]
	var place := func(side: int, i: int) -> Vector3:
		var turn := TAU * (side % sides) / sides
		var high: float = up + edge[i].x + tilt * cos(turn)
		return _on_trunk(turn, high) + Vector3(cos(turn), 0.0, sin(turn)) * edge[i].y
	var along := _metal.chance.randf()
	for side in sides:
		var turns := [TAU * side / sides, TAU * (side + 1) / sides]
		var ways: Array = turns.map(func(turn: float) -> Vector3: return Vector3(cos(turn), 0.0, sin(turn)))
		var step: float = (place.call(side + 1, 2) as Vector3).distance_to(place.call(side, 2))
		for i in edge.size() - 1:
			var lies := (edge[i + 1] - edge[i]).normalized()
			var normals: Array[Vector3] = []
			for way: Vector3 in [ways[0], ways[1], ways[1], ways[0]]:
				normals.append((way * lies.x - Vector3.UP * lies.y).normalized())
			var across := 0.02 + 0.28 * float(i) / (edge.size() - 1)
			_metal_face([place.call(side, i), place.call(side + 1, i), place.call(side + 1, i + 1), place.call(side, i + 1)], normals, metal,
					[Vector2(across, along), Vector2(across, along + step / Machines.TILE), Vector2(across + 0.056, along + step / Machines.TILE), Vector2(across + 0.056, along)])
		along += step / Machines.TILE
	if _level == 0:
		for i in 20:
			var turn := TAU * (i + 0.5) / 20.0
			var way := Vector3(cos(turn), 0.0, sin(turn))
			_knob(_on_trunk(turn, up + tilt * cos(turn)) + way * 0.03, way, 0.02, metal)


## A face of metal with a place in the texture of its own: [param uvs] are across its band, 0 to 1/3, and along it.
func _metal_face(corners: Array, normals: Array[Vector3], metal: Machines.Band, uvs: Array) -> void:
	var first: int = _metal.places.size()
	for i in 4:
		_metal.places.append(corners[i])
		_metal.normals.append(normals[i])
		_metal.uvs.append(Vector2(float(metal) / Machines.BANDS + clampf(uvs[i].x, 0.01, 0.32), uvs[i].y))
	var turns: bool = ((corners[1] as Vector3) - corners[0]).cross((corners[2] as Vector3) - corners[0]).dot(normals[0] + normals[2]) > 0.0
	_metal.indices.append_array([first, first + 2, first + 1, first, first + 3, first + 2] if turns else [first, first + 1, first + 2, first, first + 2, first + 3])


## A frame whose x goes [param ahead].
static func _along(at: Vector3, ahead: Vector3) -> Transform3D:
	var x := ahead.normalized()
	var y := (Vector3.UP - x * x.y).normalized() if absf(x.y) < 0.95 else Vector3.RIGHT.slide(x).normalized()
	return Transform3D(Basis(x, y, x.cross(y)), at)


## The head of a rivet or a bolt.
func _knob(at: Vector3, way: Vector3, size: float, metal := BRASS) -> void:
	if _level < 2:
		_metal.lathe(_along(at, way), [Vector2(-0.2 * size, size), Vector2(0.45 * size, 0.8 * size), Vector2(0.75 * size, 0.0)], [6, 4][_level], metal)


## The way of a tube between two places on the front, each [right, up, out], as _front() has them.
func _tube(way: Array, size: float) -> void:
	var line := PackedVector3Array()
	for at: Array in way:
		line.append(_front(at[0], at[1], at[2]))
	_metal.pipe(line, size)


## A wheel to turn, that looks [param way]: a round rim, spokes that bend a little, and a knob.
func _valve_wheel(at: Vector3, way: Vector3, size: float, spokes := 5, gone := -1) -> void:
	var stands := _along(at, way)
	var rim: Array[Vector2] = []
	var thick := 0.11 * size
	var round_: int = [8, 6, 4][_level]
	for i in round_ + 1:
		var turn := -TAU * i / round_
		rim.append(Vector2(thick * cos(turn), size - thick + thick * sin(turn)))
	_metal.lathe(stands, rim, Machines.ROUND[_level] + 4, BRASS)
	for spoke in spokes:
		if spoke == gone:
			continue
		var out := stands.basis * Vector3(0.0, cos(TAU * spoke / spokes), sin(TAU * spoke / spokes))
		var from := at + out * size * 0.86
		var to := at - way.normalized() * size * 0.12 + out * size * 0.1
		_metal.box(_along((from + to) / 2.0, from - to), Vector3(from.distance_to(to), 0.1 * size, 0.14 * size), BRASS)
	_metal.lathe(stands, [Vector2(-0.3 * size, 0.0), Vector2(-0.3 * size, 0.2 * size), Vector2(0.08 * size, 0.2 * size), Vector2(0.16 * size, 0.1 * size), Vector2(0.18 * size, 0.0)], Machines.THIN[_level] + 2, BRASS)


## A dial on a drum of brass that looks [param way], its needle at [param shows], from -1 to 1.
func _gauge(at: Vector3, way: Vector3, size: float, shows: float) -> void:
	var stands := _along(at, way)
	var deep := 0.5 * size
	_metal.lathe(stands, [Vector2(-deep, 0.0), Vector2(-deep, 0.86 * size), Vector2(-0.2 * deep, 0.9 * size), Vector2(0.0, 1.08 * size), Vector2(0.28 * deep, 1.08 * size), Vector2(0.36 * deep, 0.98 * size), Vector2(0.3 * deep, 0.87 * size), Vector2(0.05 * deep, 0.85 * size)],
			Machines.ROUND[_level], BRASS)
	var part := _part("water_dial")
	var first := _corner(part, stands * Vector3(0.08 * deep, 0, 0), way.normalized(), Vector2.ZERO, Vector2.ZERO)
	var count: int = [20, 12, 7][_level]
	for i in count:
		var turn := TAU * i / count
		_corner(part, stands * Vector3(0.08 * deep, cos(turn) * 0.87 * size, sin(turn) * 0.87 * size), way.normalized(), Vector2.ZERO, Vector2.ZERO)
	for i in count:
		_face(part, first, first + 1 + i, first + 1 + (i + 1) % count, false)
	if _level == 2:
		return
	for i in 9 if _level == 0 else 0:
		var turn := lerpf(-2.2, 2.2, i / 8.0)
		var mark := stands * Transform3D(Basis(Vector3.RIGHT, turn), Vector3.ZERO)
		_metal.box(mark * Transform3D(Basis.IDENTITY, Vector3(0.12 * deep, 0.7 * size, 0.0)), Vector3(0.006, (0.2 if i % 2 == 0 else 0.12) * size, 0.045 * size), IRON)
	var needle := stands * Transform3D(Basis(Vector3.RIGHT, 2.2 * shows), Vector3.ZERO)
	_metal.box(needle * Transform3D(Basis.IDENTITY, Vector3(0.2 * deep, 0.24 * size, 0.0)), Vector3(0.008, 0.78 * size, 0.055 * size), IRON)
	_knob(at + way.normalized() * 0.16 * deep, way, 0.09 * size)


## The body of a valve, upright, from which the water goes on to the spout.
func _valve(at: Vector3, size: float) -> void:
	var stands := Transform3D(Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK), at)
	_metal.lathe(stands, [Vector2(-1.5 * size, 0.0), Vector2(-1.5 * size, 0.8 * size), Vector2(-1.1 * size, 0.85 * size), Vector2(-0.8 * size, 1.25 * size), Vector2(0.0, 1.45 * size), Vector2(0.8 * size, 1.25 * size), Vector2(1.1 * size, 0.85 * size),
			Vector2(1.35 * size, 1.15 * size), Vector2(1.75 * size, 1.15 * size), Vector2(1.9 * size, 0.5 * size), Vector2(2.2 * size, 0.0)], Machines.ROUND[_level] / 2 + 4, BRASS)
	for i in 6 if _level == 0 else 0:
		_knob(at + Vector3(cos(TAU * i / 6.0) * 0.95 * size, 1.75 * size, sin(TAU * i / 6.0) * 0.95 * size), Vector3.UP, 0.17 * size, IRON)


## A plate that is bolted on the bark in front, from the one height to the other.
func _plate(right: float, from: float, to: float, wide: float, metal := BRASS, roll := 0.0) -> void:
	var middle := _front(right, (from + to) / 2.0, 0.035)
	var up := (_front(right, to) - _front(right, from)).normalized()
	var out := (middle - _middle((from + to) / 2.0)) * Vector3(1, 0, 1)
	out = (out - up * out.dot(up)).normalized()
	var stands := Transform3D(Basis(out, up, out.cross(up)) * Basis(Vector3.RIGHT, roll), middle)
	var high := to - from
	_metal.box(stands, Vector3(0.05, high, wide), metal)
	_metal.box(stands, Vector3(0.085, high * 0.86, wide * 0.72), metal)
	for y: float in [-0.44, 0.44]:
		for z: float in [-0.4, 0.4]:
			_knob(stands * Vector3(0.03, y * high, z * wide), out, 0.024, IRON)


## Loops of corners, each of [where, sky, edge], one outside or inside the other; and its front is outside where they go up and inside where they go down.
func _loops(material: String, rows: Array[Array], tiles := Vector2.ZERO) -> void:
	var part := _part(material)
	var first: int = part.at.size()
	var count: int = rows[0].size() - 1
	var along := 0.0
	for row in rows.size():
		if row > 0:
			along += (rows[row][0][0] as Vector3).distance_to(rows[row - 1][0][0])
		for i in count + 1:
			var here := i % count
			var round_: Vector3 = (rows[row][(here + 1) % count][0] as Vector3) - rows[row][(here + count - 1) % count][0]
			var on: Vector3 = (rows[mini(row + 1, rows.size() - 1)][here][0] as Vector3) - rows[maxi(row - 1, 0)][here][0]
			var normal := round_.cross(on).normalized()
			_corner(part, rows[row][i][0], normal if normal.is_normalized() else Vector3.UP, Vector2(rows[row][i][1], rows[row][i][2]) if tiles == Vector2.ZERO else Vector2(tiles.x * i / count, -along / tiles.y), Vector2(0.0, 1.0))
	for row in rows.size() - 1:
		for i in count:
			var at := first + row * (count + 1) + i
			_face(part, at, at + 1, at + count + 2, true)
			_face(part, at, at + count + 2, at + count + 1, true)


## A bucket of staves with hoops of brass, and its handle, that lies to one side.
func _bucket(at: Vector3, size: float, water := 0.72) -> void:
	var sides: int = [22, 12, 7][_level]
	var rows: Array[Array] = []
	for one: Array in [[0.001, 0.02, 0.5], [0.78, 0.0, 0.5], [0.8, 0.02, 1.0], [0.9, 0.5, 1.0], [1.0, 1.0, 1.0], [0.9, 1.0, 1.0], [0.84, 0.7, 0.7], [0.74, 0.12, 0.4], [0.001, 0.12, 0.3]]:
		var row := []
		for side in sides + 1:
			var turn := -TAU * (side % sides) / sides
			var stave := 1.0 - (0.018 * float(side % 2) if _level == 0 else 0.0)
			row.append([at + Vector3(cos(turn) * one[0] * stave * 0.19, one[1] * 0.34, sin(turn) * one[0] * stave * 0.19) * size, one[2], 0.5])
		rows.append(row)
	_loops("water_wood", rows, Vector2(3.0, 0.7))
	for hoop: Array in [[0.24, 0.853], [0.8, 0.968]]:
		var stands := Transform3D(Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK), at + Vector3.UP * hoop[0] * 0.34 * size)
		var wide: float = hoop[1] * 0.19 * size
		_metal.lathe(stands, [Vector2(-0.02 * size, wide - 0.006), Vector2(-0.02 * size, wide + 0.005), Vector2(0.02 * size, wide + 0.008), Vector2(0.02 * size, wide - 0.004)], sides, BRASS)
	var line := PackedVector3Array()
	for i in 7:
		var turn := PI * i / 6.0
		line.append(at + Vector3(cos(turn) * 0.19, 0.3 + sin(turn) * 0.07, sin(turn) * 0.19) * size)
	if _level < 2:
		_metal.pipe(line, 0.007 * size)
	_pool(at + Vector3.UP * water * 0.34 * size, Vector2.ONE * 0.165 * size, 2.0)


## Still water in a vessel: a round of so many metres to each side, or with [param square] above 2 one with corners.
func _pool(at: Vector3, half: Vector2, square: float) -> void:
	var rows: Array[Array] = []
	var count: int = [20, 12, 8][_level]
	for i in count + 1:
		rows.append([[at, 1.0, 0.3], [at + _round(TAU * i / count, half, square), 1.0, 0.3]])
	_sheet("garden_water", rows, false)


static func _round(turn: float, half: Vector2, square: float) -> Vector3:
	var way := Vector2.from_angle(turn)
	way /= pow(pow(absf(way.x), square) + pow(absf(way.y), square), 1.0 / square)
	return Vector3(way.x * half.x, 0.0, way.y * half.y)


## A trough, hewn out of one stone: how long and wide it is, to each side, and how high.
func _trough(at: Vector3, half: Vector2, high: float) -> void:
	var sides: int = [44, 24, 12][_level]
	var rows: Array[Array] = []
	for one: Array in [[0.0, -0.12, 0.6, 0.3], [0.02, 0.3, 0.85, 0.4], [-0.01, 0.8, 1.0, 0.5], [-0.02, 0.96, 1.0, 0.8], [-0.045, 1.0, 1.0, 0.9], [-0.1, 1.0, 1.0, 0.8], [-0.125, 0.95, 0.9, 0.6], [-0.15, 0.45, 0.5, 0.3], [-0.2, 0.35, 0.4, 0.3]]:
		var row := []
		for side in sides + 1:
			var turn := -TAU * (side % sides) / sides
			var on: Vector3 = _round(turn, half + Vector2.ONE * one[0], 5.0) + Vector3.UP * one[1] * high
			row.append([at + on * (1.0 + 0.07 * _noise.get_noise_3dv(on * 2.3)), one[2], one[3]])
		rows.append(row)
	_loops("garden_stone", rows)
	var floor_: Array[Array] = []
	for i in 9:
		floor_.append([[at + Vector3.UP * 0.4 * high, 0.4, 0.3], [at + _round(TAU * i / 8.0, half - Vector2.ONE * 0.14, 5.0) + Vector3.UP * 0.4 * high, 0.4, 0.3]])
	_sheet("garden_stone", floor_, false)
	_pool(at + Vector3.UP * 0.82 * high, half - Vector2.ONE * 0.125, 5.0)


## A flat stone on which something stands, and one can.
func _slab(at: Vector3, size: Vector3) -> void:
	_stone(at, size, 0.3)


## The usual one: a tube from high up the trunk to a valve before a plate, a wheel on it, a spout, a gauge, and a bucket on a flat stone.
func _tap_bucket() -> void:
	_band(1.72, 0.14, BRASS)
	_band(0.92, 0.12, BRASS)
	_plate(0.0, 0.98, 1.66, 0.36)
	_tube([[0.0, 2.72, -0.1], [0.0, 2.72, 0.2], [0.0, 2.2, 0.17], [0.0, 1.62, 0.25], [0.0, 1.42, 0.25]], 0.052)
	_clamp(0.0, 2.3)
	var valve := _front(0.0, 1.27, 0.27)
	_valve(valve, 0.085)
	_tube([[0.0, 1.27, -0.05], [0.0, 1.27, 0.24]], 0.06)
	_wheel_on(valve, 0.2)
	_spout(valve, 0.36, 0.84)
	_tube([[0.18, 1.62, 0.05], [0.3, 1.78, 0.1], [0.3, 1.89, 0.11]], 0.022)
	_gauge(_front(0.3, 2.08, 0.16), Vector3(0.22, 0.06, 1.0), 0.15, -0.35)
	var below := Vector3(valve.x, 0.0, valve.z + 0.36)
	_slab(below + Vector3.UP * 0.02, Vector3(0.36, 0.09, 0.3))
	_bucket(below + Vector3.UP * 0.105, 1.0)
	_wet(below, 1.35)


## The one where caravans water their mules: two spouts, a large wheel, and a trough of stone.
func _tap_trough() -> void:
	_band(1.62, 0.18, BRASS)
	_band(0.86, 0.14, BRASS)
	_plate(0.0, 0.94, 1.54, 0.62)
	for sided: float in [-1.0, 1.0]:
		_tube([[0.2 * sided, 2.34, -0.1], [0.2 * sided, 2.34, 0.2], [0.2 * sided, 1.9, 0.18], [0.2 * sided, 1.42, 0.27]], 0.045)
		_clamp(0.2 * sided, 1.98)
	var valve := _front(0.0, 1.24, 0.3)
	_tube([[-0.36, 1.32, 0.26], [0.36, 1.32, 0.26]], 0.062)
	_valve(valve, 0.1)
	_wheel_on(valve, 0.27)
	var trough := Vector3(0.0, 0.0, valve.z + 0.34)
	for sided: float in [-1.0, 1.0]:
		var from := _front(0.34 * sided, 1.32, 0.26)
		_metal.pipe(PackedVector3Array([from, Vector3(from.x, 1.3, trough.z), Vector3(from.x, 0.82, trough.z)]), 0.04)
		_nozzle(Vector3(from.x, 0.82, trough.z), 0.04)
	_tube([[0.46, 1.55, 0.03], [0.5, 1.72, 0.08], [0.5, 1.83, 0.09]], 0.022)
	_gauge(_front(0.5, 2.04, 0.14), Vector3(0.45, 0.05, 1.0), 0.17, 0.2)
	_trough(trough, Vector2(0.82, 0.36), 0.52)
	for one: Array in [[-1.12, 0.1, 0.2], [1.14, -0.12, 0.17], [1.02, 0.36, 0.12]]:
		_stone(trough + Vector3(one[0], 0.0, one[1]), Vector3(one[2], 0.6 * one[2], 0.85 * one[2]), one[1] * 9.0)
	_bucket(trough + Vector3(-1.05, 0.0, 0.55), 0.85, 0.0)
	_wet(trough, 1.75)


## One that has been mended for a hundred years: bands of three kinds, patches, sleeves on its tube, a gauge that hangs askew, an older tap that is shut, and jars below.
func _tap_mended() -> void:
	_band(2.2, 0.1, COPPER, 0.05)
	_band(1.66, 0.15, BRASS)
	_band(0.98, 0.09, IRON, -0.04)
	_band(0.82, 0.09, BRASS, 0.02)
	_plate(-0.02, 1.04, 1.58, 0.34)
	_plate(-0.62, 1.2, 1.5, 0.3, COPPER, 0.2)
	_plate(0.7, 1.82, 2.1, 0.26, COPPER, -0.3)
	_tube([[0.12, 3.2, -0.1], [0.12, 3.2, 0.16], [0.1, 2.7, 0.15], [-0.12, 2.35, 0.17], [-0.02, 1.85, 0.2], [-0.02, 1.4, 0.24]], 0.046)
	_clamp(-0.03, 2.5)
	for one: Array in [[0.11, 2.93, IRON], [-0.07, 2.12, COPPER], [-0.02, 1.68, IRON]]:
		_metal.lathe(_along(_front(one[0], one[1], 0.165), _front(one[0], one[1] + 0.1, 0.165) - _front(one[0], one[1], 0.165)), [Vector2(-0.09, 0.045), Vector2(-0.08, 0.068), Vector2(0.0, 0.074), Vector2(0.08, 0.068), Vector2(0.09, 0.045)], Machines.THIN[_level], one[2])
	var valve := _front(-0.02, 1.26, 0.27)
	_tube([[-0.02, 1.26, -0.05], [-0.02, 1.26, 0.24]], 0.056)
	_valve(valve, 0.078)
	_wheel_on(valve, 0.19, 2)
	_spout(valve, 0.34, 0.8)
	# The older one, shut with a cap.
	_tube([[0.62, 1.32, -0.05], [0.62, 1.32, 0.2], [0.62, 1.18, 0.24]], 0.038)
	_knob(_front(0.62, 1.12, 0.24), Vector3.DOWN, 0.06, IRON)
	_tube([[-0.24, 1.6, 0.03], [-0.36, 1.8, 0.09]], 0.02)
	_gauge(_front(-0.38, 1.98, 0.14), Vector3(-0.35, -0.12, 1.0), 0.14, -0.95)
	# What the tube leans on.
	var below := Vector3(valve.x, 0.0, valve.z + 0.34)
	_pole(below + Vector3(-0.62, -0.1, 0.12), valve + Vector3(-0.05, 0.02, 0.03), 0.032)
	_slab(below + Vector3.UP * 0.02, Vector3(0.3, 0.08, 0.27))
	_bucket(below + Vector3.UP * 0.095, 0.92)
	_jars({"jars": [[below.x + 0.68, below.z - 0.14, 0.74, 0.27, true], [below.x + 0.56, below.z + 0.36, 0.22, 0.22, false]]})
	_wet(below, 1.3)


## Holds a tube against the bark.
func _clamp(right: float, up: float) -> void:
	var at := _front(right, up, 0.17)
	var out := (at - _middle(up)) * Vector3(1, 0, 1)
	_metal.box(_along(at - out.normalized() * 0.07, out), Vector3(0.18, 0.05, 0.15), BRASS)


## The wheel of a valve, on a spindle that leans to who stands before it.
func _wheel_on(valve: Vector3, size: float, gone := -1) -> void:
	var way := Vector3(0.0, 1.0, 0.95).normalized()
	var from := valve + Vector3.UP * 0.12
	var at := from + way * (0.14 + 0.45 * size)
	_metal.lathe(_along(from, way), [Vector2(0.0, 0.022), Vector2(from.distance_to(at), 0.022)], Machines.THIN[_level], IRON)
	_valve_wheel(at, way, size, 5, gone)


func _spout(valve: Vector3, out: float, down_to: float) -> void:
	var end := Vector3(valve.x, down_to, valve.z + out)
	_metal.pipe(PackedVector3Array([valve - Vector3.UP * 0.05, Vector3(valve.x, valve.y - 0.03, valve.z + out - 0.05), end]), 0.043)
	_nozzle(end, 0.043)


func _nozzle(at: Vector3, size: float) -> void:
	_metal.lathe(_along(at + Vector3.UP * 0.02, Vector3.DOWN), [Vector2(-0.02, size), Vector2(0.0, 1.5 * size), Vector2(0.05, 1.35 * size), Vector2(0.07, 1.55 * size), Vector2(0.08, 1.1 * size), Vector2(0.05, 0.8 * size), Vector2(0.05, 0.0)], Machines.THIN[_level] + 2, BRASS)


# -- What is round it --------------------------------------------------------------

var _wet_at := Vector3.ZERO
var _wet_wide := 0.0


## Where the ground is dark from what was spilt: a box in which scenes/world/wet_ground.gdshader darkens what lies there.
func _wet(at: Vector3, wide: float) -> void:
	_wet_at = at
	_wet_wide = wide
	if _level == 2:
		return
	var part := _part("wet_ground")
	var first: int = part.at.size()
	for i in 8:
		var way := Vector3(-1.0 if i & 1 == 0 else 1.0, -0.45 if i & 2 == 0 else 0.3, -1.0 if i & 4 == 0 else 1.0)
		_corner(part, at + way * Vector3(wide, 1.0, wide), Vector3.UP, Vector2(way.x, way.z), Vector2(way.y, wide))
	for face: Array in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		part.faces.append_array([first + face[0], first + face[1], first + face[2], first + face[0], first + face[2], first + face[3]])


## The little green that lives on what is spilt.
func _green() -> void:
	var grows := []
	for i in 26:
		var turn := i * 2.39996 + 0.4
		var numbers := [_rng.randf(), _rng.randf(), _rng.randf()]
		var at := _wet_at + Vector3(cos(turn), 0.0, sin(turn) * 0.9) * _wet_wide * lerpf(0.5, 0.95, sqrt(numbers[0]))
		at.y = -0.015
		# Not where one stands to draw water, and not in the wood.
		if at.z > _wet_at.z + 0.1 and absf(at.x - _wet_at.x) < 0.55 or at.distance_to(_on_trunk(atan2(at.z, at.x), 0.05)) < 0.1 or Vector2(at.x, at.z).length() < Vector2(_on_trunk(atan2(at.z, at.x), 0.05).x, _on_trunk(atan2(at.z, at.x), 0.05).z).length():
			continue
		var cell: String = ["onion", "onion", "sage", "onion", "dill", "lavender"][i % 6]
		grows.append([cell, at, lerpf(0.2, 0.42, numbers[1]) * (0.75 if cell == "sage" else 1.0), 2 if cell == "onion" else 3])
	for one: Array in grows:
		_tuft(one[0], one[1], one[2], one[3])


## Somebody has found the wild one: a peg stands before it, with a spoon on a string.
func _marked() -> void:
	var at := Vector3(0.7, 0.0, _bottle.belly + 0.75)
	_pole(at - Vector3.UP * 0.2, at + Vector3(0.06, 1.15, 0.02), 0.028)
	_pole(at + Vector3(-0.16, 1.02, 0.04), at + Vector3(0.26, 1.08, 0.0), 0.012)
	for one: Array in [[-0.12, 0.2], [0.22, 0.26]]:
		var from := at + Vector3(one[0], 1.04, 0.03)
		_pole(from, from - Vector3.UP * one[1], 0.0035, false)
		_spoon(from - Vector3.UP * one[1], _rng.randf() * TAU)


# -- The burning bush --------------------------------------------------------------

func _burning_bush(how: Dictionary) -> bool:
	var stems := _stems(how)
	_flames(stems)
	# Twigs with green leaves, at the ends of the stems and along their upper half, so that the bush is round.
	var twigs := []
	for i in 104:
		var stem: PackedVector3Array = stems[i % stems.size()]
		var at := _at(stem, _rng.randf_range(0.5, 1.0) if i >= stems.size() else 1.0)
		var out := (at * Vector3(0.8, 0.7, 0.8) + Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()) * 0.42 + Vector3.UP * 0.15).normalized()
		var size := _rng.randf_range(0.26, 0.44)
		if _level == 0 or i % (_level + 1) == 0:
			twigs.append([at - out * size * 0.3, out, (Vector3.UP + out.cross(Vector3(0.3, 0.1, 0.9)) * 0.5).normalized(), size * [1.0, 1.3, 1.6][_level]])
	for twig: Array in twigs:
		_card("pomegranate", twig[0], twig[1], twig[2], twig[3], 0.1, 0.1)
	_leaves(how, stems.map(func(stem: PackedVector3Array) -> Array: return [stem[-1], (stem[-1] - stem[-2]).normalized()]) + stems.map(func(stem: PackedVector3Array) -> Array: return [_at(stem, 0.65), (stem[-1] - stem[-2]).normalized()]))
	return true


## Its stems: they come out of the ground close together and go all ways, crooked, and each has thorny side shoots. The shoots come after the stems.
func _stems(how: Dictionary) -> Array:
	var stems := []
	var shoots := []
	for i in int(how.stems):
		var turn: float = i * 2.39996 + _rng.randf_range(-0.3, 0.3)
		# From nearly upright in the middle to nearly level.
		var rise := lerpf(1.45, 0.32, sqrt((i + 0.5) / how.stems))
		var out := Vector3(cos(turn), 0.0, sin(turn))
		var long: float = lerpf(how.wide, how.high, sin(rise)) * _rng.randf_range(0.85, 1.05)
		var stem := _crooked(out * 0.1 + Vector3.DOWN * 0.08, (out * cos(rise) + Vector3.UP * sin(rise)).normalized(), long, 7)
		stems.append([stem, 0.036])
		for k in 3:
			var way := (stem[4 + k] - stem[3 + k]).normalized()
			var aside := way.cross(Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn())).normalized()
			shoots.append([_crooked(stem[3 + k], (way + aside * 0.9).normalized(), long * _rng.randf_range(0.28, 0.42), 4), 0.014])
	for one: Array in stems + shoots:
		var path: PackedVector3Array = one[0]
		var radii := PackedFloat32Array()
		for i in path.size():
			radii.append(one[1] * lerpf(1.0, 0.3, float(i) / (path.size() - 1)))
		if one[1] > 0.03 or _level < 2:
			_bark("thorn_bark", path, radii, [6, 4, 3][_level], Vector2(1.0, 0.7))
	return (stems + shoots).map(func(one: Array) -> PackedVector3Array: return one[0])


func _crooked(from: Vector3, way: Vector3, long: float, parts: int) -> PackedVector3Array:
	var path := PackedVector3Array([from])
	for i in parts:
		path.append(path[-1] + way * long / parts)
		way = (way + Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()) * 0.2).normalized()
	return path


## Flames along the branches, the highest in the middle, small ones on the twigs, and sparks.
func _flames(stems: Array) -> void:
	var part := _part("bush_fire")
	var card := func(foot: Vector3, high: float, wide: float, kind: float) -> void:
		var first: int = part.at.size()
		var chance := _rng.randf()
		for corner: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]:
			_corner(part, foot + Vector3.UP * corner.y * high, Vector3.UP, Vector2(corner.x * wide, corner.y), Vector2(kind, chance))
		part.faces.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	var count := 74
	for i in count:
		var foot := _at(stems[(i * 7) % stems.size()], _rng.randf_range(0.2, 0.9))
		var numbers := [_rng.randf(), _rng.randf()]
		if _level == 1 and i % 2 == 1 or _level == 2 and i % 4 > 0:
			_rng.randf()
			continue
		var away := Vector2(foot.x, foot.z).length()
		# What is low and in the middle burns highest.
		var high: float = lerpf(1.25, 0.55, smoothstep(0.2, 1.35, away)) * lerpf(0.7, 1.15, numbers[0]) * [1.0, 1.1, 1.3][_level]
		foot.y = maxf(foot.y * 0.8 - 0.12, 0.02)
		card.call(foot, high, high * lerpf(0.25, 0.34, numbers[1]) * [1.0, 1.25, 1.7][_level], high)
	if _level == 0:
		for i in 14:
			card.call(Vector3(_rng.randf_range(-0.6, 0.6), 0.9, _rng.randf_range(-0.6, 0.6)), 1.9, 0.011, -0.011)


## What is solid of the bush: a cap over all of it that nobody can stand on, or one would be caught between its twigs.
func _hull() -> PackedVector3Array:
	var faces := PackedVector3Array()
	for i in HULL.size() - 1:
		for side in 12:
			var ways: Array = [side, side + 1].map(func(k: int) -> Vector3: return Vector3(cos(TAU * k / 12.0), 0.0, sin(TAU * k / 12.0)))
			var low: Array = ways.map(func(way: Vector3) -> Vector3: return way * HULL[i].x + Vector3.UP * HULL[i].y)
			var high: Array = ways.map(func(way: Vector3) -> Vector3: return way * HULL[i + 1].x + Vector3.UP * HULL[i + 1].y)
			faces.append_array([low[0], low[1], high[1], low[0], high[1], high[0]])
	return faces
