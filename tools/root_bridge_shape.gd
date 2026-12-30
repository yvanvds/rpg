extends RefCounted
## The shape of a bridge of living roots (#464; docs/design/trees-and-foliage.md, "The bridges of roots"), for tools/generate_root_bridges.gd: out of what
## data/world/root_bridges.json says of one, and the ground at its place.
##
## In its own space the middle of the brook is the origin, at the height of the water; -z is the way over it and x is to the right. A place on it is said by how many metres it is
## along the way ([code]s[/code]), to the right of its middle ([code]u[/code]) and above its floor ([code]v[/code]).

const TreeWonders := preload("res://tools/tree_wonders.gd")

## Half of how wide its floor is, and how far from the middle its rails are.
const HALF := 0.86
const RAIL := 0.98
const RAIL_HIGH := 0.95
## Metres that it goes on in the ground past each end, and how deep it is there.
const PAST := 1.1
const PAST_DEEP := 0.5
## Metres from one row to the next in each LOD, which share of its sides a root has there, and of its twigs how many there are.
const STEPS: Array[float] = [0.17, 0.36, 0.8]
const SIDES: Array[float] = [1.0, 0.65, 0.42]
const TWIGS: Array[float] = [1.0, 0.75, 0.4]
## Repeats of the bark on a metre.
const DENSITY := 0.42
## How thick its floor is where it is solid.
const DEEP := 0.4
## Metres of each piece of what is solid.
const SOLID := 1.0
## From the middle to the inner side of the wall that stands for a rail, and to its outer side.
const WALL := Vector2(RAIL - 0.05, RAIL + 0.07)

var data: Dictionary
## How high the ground is over the water, at (x, z) of its own space.
var ground: Callable
var _from: float
var _to: float
var _kink: float
## The heights of its ends, and how they tilt to the right.
var _ends := Vector2.ZERO
var _tilts := Vector2.ZERO
var _uneven := FastNoiseLite.new()


func _init(of: Dictionary, height: Callable) -> void:
	data = of
	ground = height
	_from = -data["from"]
	_to = data["to"]
	_kink = data.get("kink", 0.0)
	_uneven.seed = int(data.seed) * 97
	_uneven.frequency = 0.35
	for i in 2:
		var s := _from if i == 0 else _to
		_ends[i] = ground.call(0.0, -s)
		_tilts[i] = clampf((ground.call(HALF, -s) - ground.call(-HALF, -s)) / (2.0 * HALF), -0.14, 0.14)


## How far to the right its middle is there.
func aside(s: float) -> float:
	if _kink == 0.0:
		# No root grows quite straight.
		return 0.12 * sin(PI * _share(s)) * sin(s * 0.9 + float(data.seed))
	var t := _share(s)
	return _kink * (smoothstep(0.04, 0.38, t) - 2.0 * smoothstep(0.4, 0.6, t) + smoothstep(0.62, 0.96, t))


## How high its floor is there, in its middle, over the water.
func floor_high(s: float) -> float:
	var t := _share(s)
	var high: float = lerpf(_ends.x, _ends.y, smoothstep(0.0, 1.0, t)) + data.rise * sin(PI * t)
	if _kink != 0.0:
		# Neither half is quite as high as the other.
		high -= 0.16 * exp(-pow((t - 0.5) / 0.09, 2.0))
	var past := maxf(_from - s, s - _to)
	return high + 0.02 if past <= 0.0 else high + 0.02 - PAST_DEEP * past / PAST


func place(s: float, u: float, v: float) -> Vector3:
	var tilt := lerpf(_tilts.x, _tilts.y, _share(s)) * (1.0 - 0.8 * sin(PI * _share(s)))
	return Vector3(aside(s) + u, floor_high(s) + tilt * u + v, -s)


func _share(s: float) -> float:
	return clampf((s - _from) / (_to - _from), 0.0, 1.0)


func _wave(s: float, which: float) -> float:
	return _uneven.get_noise_2d(s * 1.6, which * 37.0) * 1.6


## Where a tree of it stands, on the ground.
func foot(tree: Dictionary) -> Vector3:
	return Vector3(tree.aside, ground.call(tree.aside, -tree.along), -tree.along)


## The middle of its floor, from end to end, for who asks how high it is ([RootBridges]).
func line() -> PackedVector3Array:
	var found := PackedVector3Array()
	var count := ceili((_to - _from + 2.0 * PAST) / 0.4)
	for i in count + 1:
		found.append(place(lerpf(_from - PAST, _to + PAST, float(i) / count), 0.0, 0.0))
	return found


## The arrays of its wood in a [param lod].
func wood(lod: int) -> Array:
	var pieces: Array = _floor(lod) + _rails(lod) + _roots_of_trees(lod)
	var all := TreeWonders._joined(pieces)
	all[Mesh.ARRAY_COLOR] = _wear(all[Mesh.ARRAY_VERTEX], all[Mesh.ARRAY_NORMAL])
	return all


## What is solid of its floor, and the wall up to each rail: the corners of convex blocks. A wall is straight and in one piece, because who walks pressed against a rail is held up at any seam in it; so it
## goes down to below the floor in the middle of the arch, where nobody can stand up straight anyway.
func blocks() -> Array[PackedVector3Array]:
	var found: Array[PackedVector3Array] = []
	var count := ceili((_to - _from + 2.0 * PAST) / SOLID)
	for i in count:
		var ends := [lerpf(_from - PAST, _to + PAST, float(i) / count), lerpf(_from - PAST, _to + PAST, float(i + 1) / count)]
		found.append(_ring(ends[0], -WALL.y, WALL.y, 0.0) + _ring(ends[1], -WALL.y, WALL.y, 0.0))
	count = ceili((_to - _from) / SOLID)
	for side: float in [-1.0, 1.0]:
		var wall := PackedVector3Array()
		for i in count + 1:
			var s := lerpf(_from, _to, float(i) / count)
			var high := RAIL_HIGH * smoothstep(0.0, 0.4, minf(s - _from, _to - s))
			# With a kink it is made of pieces, and otherwise it is one, which is straight.
			var bent := aside(s) if _kink == 0.0 else 0.0
			var ring := _ring(s, side * WALL.x - bent, side * WALL.y - bent, high)
			if _kink != 0.0 and i > 0:
				found.append(wall.slice(-4) + ring)
			wall.append_array(ring)
		if _kink == 0.0:
			found.append(wall)
	return found


## The faces of the thick roots round its trees, which are solid too.
func solid_roots() -> PackedVector3Array:
	var faces := PackedVector3Array()
	for piece: Array in _roots_of_trees(1, true):
		for i: int in piece[Mesh.ARRAY_INDEX]:
			faces.append(piece[Mesh.ARRAY_VERTEX][i])
	return faces


## The corners of a cut through a block, from below the floor to [param high] above it.
func _ring(s: float, left: float, right: float, high: float) -> PackedVector3Array:
	return [place(s, left, high), place(s, right, high), place(s, right, -DEEP), place(s, left, -DEEP)]


## The leaves of its twigs in a [param lod]: cards that hang from its edges, with their stems up, as painterly_foliage.gdshader takes them.
func twigs(lod: int) -> Array:
	var chance := RandomNumberGenerator.new()
	chance.seed = int(data.seed) * 13 + 5
	var hanging: bool = data.kind == "willow"
	var places := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var count := roundi((_to - _from) * (5.2 if hanging else 4.2))
	for i in count:
		var s := lerpf(_from + 0.9, _to - 0.9, (i + chance.randf()) / count)
		var side := 1.0 if i % 2 == 0 else -1.0
		var from_rail := chance.randf() < 0.3
		var top := place(s, side * (RAIL + 0.05), RAIL_HIGH - 0.08 if from_rail else -0.04)
		var long := chance.randf_range(0.4, 0.62) if from_rail else chance.randf_range(0.6, 1.15)
		if not hanging:
			long *= 0.72
		# Its tips stay out of the water.
		long = minf(long, maxf(top.y - 0.08, 0.2) * 1.08)
		var wide := long * chance.randf_range(0.75, 1.0) if hanging else long * 1.05
		var away := Vector3(side, 0, 0)
		var down := (Vector3.DOWN + away * chance.randf_range(0.05, 0.28)) if hanging else (Vector3.DOWN * chance.randf_range(0.3, 1.0) + away * 0.8 + Vector3.BACK * chance.randf_range(-0.6, 0.6))
		down = down.normalized()
		var across := Vector3.BACK.rotated(Vector3.UP, chance.randf_range(-0.7, 0.7)).slide(down).normalized()
		var luck := chance.randf()
		if chance.randf() > TWIGS[lod]:
			continue
		var first := places.size()
		wide *= 1.0 if lod == 0 else 1.15
		for corner: Vector2 in [Vector2(-0.5, 0), Vector2(0.5, 0), Vector2(0.5, 1), Vector2(-0.5, 1)]:
			places.append(top + across * corner.x * wide + down * corner.y * long)
			normals.append((away + Vector3.UP * 0.7).normalized())
			uvs.append(Vector2(corner.x + 0.5, 1.0 - corner.y))
			colors.append(Color(0.75 if corner.y == 0.0 else 1.0, luck, 0.0))
		indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = places
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## The flattened roots that one walks on, with thinner ones that wind across them, a thick one along each edge, and those below that bear it.
func _floor(lod: int) -> Array:
	var pieces := []
	var rows := ceili((_to - _from + 2.0 * PAST) / STEPS[lod])
	var along := func(i: int) -> float: return lerpf(_from - PAST, _to + PAST, float(i) / rows)
	var count := 6
	for strand in count:
		var middle := lerpf(-HALF + 0.13, HALF - 0.13, strand / (count - 1.0))
		var some := PackedVector3Array()
		var wide := PackedFloat32Array()
		var high := PackedFloat32Array()
		for i in rows + 1:
			var s: float = along.call(i)
			var sway := 0.085 * _wave(s, strand) + 0.03 * sin(s * 1.7 + strand * 2.1)
			wide.append(0.175 * (1.0 + 0.22 * _wave(s, strand + 20.0)))
			high.append(0.085)
			some.append(place(s, middle + sway, -high[-1] + 0.012 + 0.014 * sin(s * 2.3 + strand * 1.9)))
		pieces.append(_flat(some, wide, high, _sides(10, lod), strand))
	# They wind from one side to the other and back, on top, no higher than a doorstep's edge is worn.
	for strand in 4 if lod < 2 else 0:
		var some := PackedVector3Array()
		var wide := PackedFloat32Array()
		var high := PackedFloat32Array()
		for i in rows + 1:
			var s: float = along.call(i)
			var turn := s * (0.55 + 0.1 * strand) * (1.0 if strand % 2 == 0 else -1.0) + strand * 1.6
			wide.append(0.065 + 0.015 * _wave(s, strand + 40.0))
			high.append(0.034)
			some.append(place(s, (HALF - 0.06) * sin(turn), -0.018 + 0.016 * cos(turn * 3.0)))
		pieces.append(_flat(some, wide, high, _sides(7, lod), 50 + strand))
	for side: float in [-1.0, 1.0]:
		for strand in 2:
			var some := PackedVector3Array()
			var wide := PackedFloat32Array()
			for i in rows + 1:
				var s: float = along.call(i)
				var turn := s * 0.8 * side + strand * PI + float(data.seed)
				wide.append((0.105 if strand == 0 else 0.07) * (1.0 + 0.2 * _wave(s, 60.0 + strand + side)))
				some.append(place(s, side * (RAIL + 0.02 + 0.05 * cos(turn) * (0.4 + strand)), 0.0 + 0.05 * sin(turn) * (0.4 + strand)))
			pieces.append(_flat(some, wide, wide, _sides(8, lod), 60 + strand))
	for strand in 3:
		var some := PackedVector3Array()
		var wide := PackedFloat32Array()
		for i in rows + 1:
			var s: float = along.call(i)
			var t := _share(s)
			wide.append(0.15 * (1.0 + 0.25 * _wave(s, 80.0 + strand)) * lerpf(1.35, 1.0, sin(PI * t)))
			some.append(place(s, 0.52 * (strand - 1) + 0.16 * _wave(s, 90.0 + strand), -0.24 - 0.3 * (1.0 - sin(PI * t)) + 0.05 * sin(s * 1.3 + strand)))
		pieces.append(_flat(some, wide, wide, _sides(9, lod), 80 + strand))
	return pieces


## The rails: from the tree at that side, or out of the ground, along each edge, and into the ground at the other end; and what holds them up.
func _rails(lod: int) -> Array:
	var pieces := []
	var chance := RandomNumberGenerator.new()
	chance.seed = int(data.seed) * 31 + 7
	for side: float in [-1.0, 1.0]:
		var tops := _rail_line(side, RAIL_HIGH, STEPS[lod])
		for strand in (3 if lod < 2 else 1):
			# Two that wind round each other as a hand's rope, and one halfway up.
			var some := PackedVector3Array()
			var wide := PackedFloat32Array()
			var long := 0.0
			var line_of := tops if strand < 2 else _rail_line(side, 0.5, STEPS[lod])
			for i in line_of.size():
				long += line_of[i].distance_to(line_of[maxi(i - 1, 0)])
				var turn := long * 2.1 + strand * PI + side
				var loose := 0.055 if strand < 2 else 0.05
				some.append(line_of[i] + Vector3(cos(turn), sin(turn), 0) * loose * (0.6 if strand == 0 else 1.0) + Vector3.UP * 0.05 * _wave(long, 100.0 + strand * side))
				var ends := minf(i, line_of.size() - 1 - i) / 6.0
				wide.append(([0.062, 0.042, 0.04][strand] as float) * (1.0 + 0.2 * _wave(long, 110.0 + strand)) * lerpf(1.7, 1.0, clampf(ends, 0.0, 1.0)))
			pieces.append(_flat(some, wide, wide, _sides(7, lod), 100 + strand + int(side)))
		var count := roundi((_to - _from - 0.8) / 0.62)
		for i in count + 1:
			var s := lerpf(_from + 0.45, _to - 0.45, (i + chance.randf_range(-0.22, 0.22)) / count)
			var leans := chance.randf_range(-0.34, 0.34)
			var thick := chance.randf_range(0.03, 0.05)
			var forks := chance.randf() < 0.4
			if lod == 2 and i % 2 == 1:
				continue
			for branch in (2 if forks and lod == 0 else 1):
				var some := PackedVector3Array()
				var wide := PackedFloat32Array()
				var rows := [8, 5, 3][lod] as int
				for row in rows + 1:
					var t := float(row) / rows
					var on := s + leans * t * (1.0 if branch == 0 else -0.9 * smoothstep(0.3, 1.0, t) + 0.3 * t)
					some.append(place(on, side * (RAIL + 0.02 + 0.06 * sin(t * 3.4 + i)), lerpf(-0.12, RAIL_HIGH + 0.04 * _wave(on, 100.0), t)))
					wide.append(thick * (0.7 if branch == 1 else 1.0) * lerpf(1.6, 0.85, minf(t * 2.5, 1.0)))
				pieces.append(_flat(some, wide, wide, _sides(6, lod), 130 + i))
	return pieces


## The middle of a rail at a [param side], [param high] over the floor.
func _rail_line(side: float, high: float, step: float) -> PackedVector3Array:
	var found := PackedVector3Array()
	var ends: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	for end in 2:
		var s := _from + 0.35 if end == 0 else _to - 0.35
		var outward := -1.0 if end == 0 else 1.0
		var from := place(s, side * RAIL, high)
		var tree: Variant = _tree_at(end, side)
		var to: Vector3
		var by: Vector3
		if tree != null:
			# Out of its trunk, a little higher than the rail, from the side that looks to the water.
			to = foot(tree) + Vector3(-side * 0.12, high + 0.45, -outward * -0.05)
			by = from + Vector3(0, 0.1, -outward * 0.45)
		else:
			to = Vector3(from.x + side * 0.5, 0.0, from.z - outward * 1.15)
			to.y = ground.call(to.x, to.z) - 0.3
			by = from + Vector3(side * 0.05, 0.06, -outward * 0.75)
		var rows := maxi(ceili(from.distance_to(to) / step * 1.3), 3)
		for row in rows + 1:
			var t := float(row) / rows
			ends[end].append(from.bezier_interpolate(from.lerp(by, 0.7), by.lerp(to, 0.25), to, t))
	ends[0].reverse()
	found.append_array(ends[0])
	var count := ceili((_to - _from - 0.7) / step)
	for i in range(1, count):
		found.append(place(lerpf(_from + 0.35, _to - 0.35, float(i) / count), side * RAIL, high))
	found.append_array(ends[1])
	return found


## The tree at that [param end] (0 or 1) and [param side], or null.
func _tree_at(end: int, side: float) -> Variant:
	for tree: Dictionary in data.trees:
		if (tree.along > 0.0) == (end == 1) and signf(tree.aside) == side:
			return tree
	return null


## The roots of each tree: some into the bridge, along its edge and below it, some down the bank, and others round it into the ground, but none across the way.
func _roots_of_trees(lod: int, only_thick := false) -> Array:
	var pieces := []
	var chance := RandomNumberGenerator.new()
	chance.seed = int(data.seed) * 17 + 3
	var number := 0
	for tree: Dictionary in data.trees:
		var stands := foot(tree)
		var over := -signf(tree.along)  # Which way the water is, along s.
		var side := signf(tree.aside)
		var thick: float = (0.27 if data.kind == "willow" else 0.2) * tree.size
		var lines: Array[PackedVector3Array] = []
		var wides: Array[float] = []
		# Into the edge of the floor, and two below it.
		for i in 3:
			var on: float = tree.along + over * [2.1, 2.9, 3.4][i]
			var end := place(on, side * [RAIL, 0.6, 0.1][i], [-0.06, -0.3, -0.34][i])
			var from := stands + Vector3(-side * 0.1, 0.62 - 0.2 * i, 0)
			var knee := stands + Vector3(-side * [0.45, 0.35, 0.2][i], 0.5 - 0.3 * i, -over * [0.75, 0.9, 1.0][i])
			lines.append(_bent(from, knee, end + Vector3(0, -0.05, over * 0.9), end, 1.0))
			wides.append(thick * [1.0, 0.85, 0.8][i])
		# Down the bank, into the water.
		for i in 2:
			var out := Vector3(side * [0.35, 1.1][i], 0, -over * [2.5, 2.1][i])
			var to := stands + out
			to.y = ground.call(to.x, to.z) - 0.25
			lines.append(_bent(stands + Vector3.UP * 0.5, stands + out * 0.3 + Vector3.UP * 0.32, _over_ground(stands + out * 0.7, 0.12), to, 1.0))
			wides.append(thick * 0.8)
		# Round it, on the side where nobody walks.
		for i in 5:
			var turn := lerpf(-0.5, 2.6, (i + 0.5) / 5.0) + chance.randf_range(-0.2, 0.2)
			var out := Vector3(side, 0, 0).rotated(Vector3.UP, turn * side * over) * chance.randf_range(1.3, 2.3)
			if absf((stands + out).x) < RAIL + 0.35:
				out.x = side * (RAIL + 0.45) - stands.x
			var to := stands + out
			to.y = ground.call(to.x, to.z) - 0.22
			lines.append(_bent(stands + Vector3.UP * 0.5, stands + out * 0.25 + Vector3.UP * 0.28, _over_ground(stands + out * 0.65, 0.08), to, 1.0))
			wides.append(thick * chance.randf_range(0.6, 0.85))
		for i in lines.size():
			number += 1
			var rows := maxi(roundi(_long(lines[i]) / STEPS[lod]), 4)
			var some := PackedVector3Array()
			var wide := PackedFloat32Array()
			for row in rows + 1:
				var t := float(row) / rows
				some.append(_along(lines[i], t) + Vector3(_wave(t * 3.0, number), 0.4 * _wave(t * 3.0, number + 0.5), _wave(t * 3.0, number + 0.3)) * 0.1 * sin(PI * t))
				wide.append(wides[i] * lerpf(1.25, 0.42, pow(t, 0.75)))
			if only_thick:
				# What is thin, and what comes to the floor or goes below it, is in nobody's way.
				var last := 0
				while last < some.size() and wide[last] > 0.13 and absf(some[last].x - aside(-some[last].z)) - wide[last] > RAIL:
					last += 1
				if last < 2:
					continue
				some = some.slice(0, last)
				wide = wide.slice(0, last)
			pieces.append(_flat(some, wide, wide, _sides(9, lod), 200 + number))
	return pieces


func _over_ground(at: Vector3, high: float) -> Vector3:
	return Vector3(at.x, ground.call(at.x, at.z) + high, at.z)


static func _bent(from: Vector3, one: Vector3, other: Vector3, to: Vector3, _much: float) -> PackedVector3Array:
	var found := PackedVector3Array()
	for i in 25:
		found.append(from.bezier_interpolate(one, other, to, i / 24.0))
	return found


static func _long(some: PackedVector3Array) -> float:
	var long := 0.0
	for i in range(1, some.size()):
		long += some[i].distance_to(some[i - 1])
	return long


static func _along(some: PackedVector3Array, share: float) -> Vector3:
	var at := share * (some.size() - 1)
	var i := mini(int(at), some.size() - 2)
	return some[i].lerp(some[i + 1], at - i)


static func _sides(count: int, lod: int) -> int:
	return maxi(roundi(count * SIDES[lod]), 3)


## A root along [param some] places, so [param wide] to its sides and so [param high] up and down (its radii), uneven as wood is.
func _flat(some: PackedVector3Array, wide: PackedFloat32Array, high: PackedFloat32Array, sides: int, number: int) -> Array:
	var places := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var along := number * 0.37
	var girth := 0.0
	for i in wide.size():
		girth += PI * (wide[i] + high[i]) / wide.size()
	var repeats := maxf(1.0, roundf(girth * DENSITY)) if girth > 0.8 else 0.5
	for row in some.size():
		var ahead := (some[mini(row + 1, some.size() - 1)] - some[maxi(row - 1, 0)]).normalized()
		if row > 0:
			along += some[row].distance_to(some[row - 1])
		var side := ahead.cross(Vector3.UP if absf(ahead.y) < 0.9 else Vector3.BACK).normalized()
		var up := side.cross(ahead).normalized()
		for column in sides + 1:
			var turn := TAU * (column % sides) / sides
			var lumps := 1.0 + 0.3 * _uneven.get_noise_3d(cos(turn) * 4.0, sin(turn) * 4.0 + number * 11.0, along * 1.3)
			places.append(some[row] + (side * cos(turn) * wide[row] + up * sin(turn) * high[row]) * lumps)
			uvs.append(Vector2(repeats * float(column) / sides + number * 0.31, along * DENSITY))
	for row in some.size() - 1:
		for column in sides:
			var a := row * (sides + 1) + column
			indices.append_array([a, a + sides + 2, a + sides + 1, a, a + 1, a + sides + 2])
	return TreeWonders._surface(places, uvs, indices)


## How bare each place is where feet and hands go (red), how much moss can grow there (green), and how much light of the sky comes to it (blue).
func _wear(places: PackedVector3Array, normals: PackedVector3Array) -> PackedColorArray:
	var found := PackedColorArray()
	for i in places.size():
		var s := -places[i].z
		var on := place(s, places[i].x - aside(s), 0.0)
		var u := absf(places[i].x - aside(s))
		var v := places[i].y - on.y
		var feet := smoothstep(0.78, 0.2, u) * smoothstep(-0.1, -0.02, v) * smoothstep(0.25, 0.1, v)
		var hands := 0.62 * smoothstep(RAIL_HIGH - 0.06, RAIL_HIGH + 0.02, v) * smoothstep(RAIL_HIGH + 0.25, RAIL_HIGH + 0.12, v) * smoothstep(0.2, 0.05, absf(u - RAIL)) * smoothstep(-0.2, 0.4, normals[i].y)
		var under := smoothstep(0.05, -0.5, v) * smoothstep(RAIL + 0.3, 0.3, u)
		found.append(Color(maxf(feet, hands), smoothstep(-0.05, 0.15, places[i].y), clampf(1.0 - 0.6 * under, 0.0, 1.0)))
	return found
