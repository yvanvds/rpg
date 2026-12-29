extends RefCounted
## The shape of a windharp (#457; docs/design/trees-and-foliage.md, "The windharp"), for tools/generate_trees.gd: a bare, flat tree that is spread like a fan
## across the wind, with rows of holes and slits that the wind wore through its boughs.
##
## The tree generator makes round branches. So this one is drawn flat first, as how far each place of the fan is from the edge of the wood: boughs that are broad as an antler and end in tines,
## which run into one another where they meet, with the holes taken out. From that comes a skin on both sides, round towards every edge. The fan lies in x and y; the wind blows
## along z, to which it leans and curves. All is in metres.
##
## The keys of "fan" in the data of a species:
##
## - "trunks": of each [how far to a side it stands, degrees that it leans to that side, how high its boughs begin, half its width];
## - "boughs" of each trunk, "spread" over so many degrees, "long" [the outermost, the middle one], and "wide", half the width of the broadest place of one;
## - "thick": half how thick the trunk is; "lean": how far its top stands downwind; "cup": how far the sides of the fan curve that way, where it is as wide as high.

const KEYS: Array[String] = ["boughs", "spread", "wide", "thick", "lean", "cup"]
## From place to place in the flat drawing, and how far it goes into the ground.
const CELL := 0.05
const DEEP := 0.55
## How the wood runs over where boughs meet.
const RUNS_OVER := 0.16
## The triangles of each LOD, about; and up to which height it is solid.
const TRIANGLES: Array[int] = [11000, 5500, 3000]
const SOLID_TO := 2.6
const STEPS := 9


## A bough, a tine, a root or a trunk: the line along its middle, half its width at each of its points, and how thick its wood is.
class Rib:
	var line := PackedVector2Array()
	var wide := PackedFloat32Array()
	var thick := 0.1
	var box := Rect2()
	## How far each of its points is along it.
	var along := PackedFloat32Array()

	func done() -> Rib:
		along.append(0.0)
		box = Rect2(line[0], Vector2.ZERO)
		var most := 0.0
		for i in line.size():
			if i > 0:
				along.append(along[-1] + line[i].distance_to(line[i - 1]))
			box = box.expand(line[i])
			most = maxf(most, wide[i])
		box = box.grow(most + 0.35)
		return self

	## How far that place is from its edge, less than 0 inside it; and how far along it and to its side it is.
	func at(place: Vector2) -> Vector3:
		var best := Vector3(INF, 0.0, 0.0)
		for i in line.size() - 1:
			var step := line[i + 1] - line[i]
			var t := clampf((place - line[i]).dot(step) / step.length_squared(), 0.0, 1.0)
			var away := place - (line[i] + step * t)
			var off := away.length() - lerpf(wide[i], wide[i + 1], t)
			if off < best.x:
				best = Vector3(off, lerpf(along[i], along[i + 1], t), signf(step.cross(away)) * away.length())
		return best


var _ribs: Array[Rib] = []
## Of each hole: its middle, the way it is long, and half how long and how wide it is.
var _holes: Array[Array] = []
var _fan: Dictionary
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _high := 0.0
var _half_wide := 0.0
## The drawing: its first place, how many there are, and of each how far inside the wood it is, how thick that is at most, and its rib with where on that it is.
var _from := Vector2.ZERO
var _count := Vector2i.ZERO
var _inside := PackedFloat32Array()
var _thick := PackedFloat32Array()
var _rib := PackedInt32Array()


## What is wrong with a [param fan] of a species, or "".
static func problem(fan: Dictionary) -> String:
	for key in KEYS:
		if not fan.get(key) is float:
			return "fan: it needs a \"%s\", a number" % key
	var good := func(value: Variant, size: int) -> bool:
		return value is Array and value.size() == size and value.all(func(one: Variant) -> bool: return one is float)
	if not good.call(fan.get("long"), 2):
		return "fan.long: it is not [the outermost, the middle one]"
	if not fan.get("trunks") is Array or fan.trunks.is_empty() or not fan.trunks.all(func(trunk: Variant) -> bool: return good.call(trunk, 4)):
		return "fan.trunks: it is not a list of four numbers each"
	for key: String in fan:
		if key not in KEYS and key not in ["long", "trunks"]:
			return "fan: unknown \"%s\"" % key
	return ""


## The arrays of the bark in each LOD, and last the faces of what is solid.
static func build(fan: Dictionary, chance_seed: int, metres_of_bark: float) -> Array:
	var made := new()
	made._fan = fan
	made._rng.seed = chance_seed
	made._noise.seed = chance_seed
	made._noise.frequency = 1.0
	made._grow()
	made._draw()
	var whole: Array = made._skin(metres_of_bark)
	var found := []
	for most in TRIANGLES:
		found.append(_fewer(whole, most))
	found.append(_solid(found[1]))
	return found


# -- What there is -----------------------------------------------------------------

## A rib from [param from] on, that goes [param way] degrees from upright, to the right, and comes [param bends] degrees nearer to upright on its way.
func _add(from: Vector2, way: float, bends: float, long: float, thick: float, wide: Callable) -> Rib:
	var rib := Rib.new()
	rib.thick = thick
	var place := from
	var sways := _rng.randf_range(-6.0, 6.0)
	for i in STEPS + 1:
		var t := float(i) / STEPS
		rib.line.append(place)
		rib.wide.append(wide.call(t))
		var turn := deg_to_rad(way - signf(way) * bends * t + sways * sin(t * TAU))
		place += Vector2(sin(turn), cos(turn)) * long / STEPS
	_ribs.append(rib.done())
	return rib


func _grow() -> void:
	for trunk: Array in _fan.trunks:
		var foot := Vector2(trunk[0], -DEEP)
		var hub: float = trunk[2]
		var half: float = trunk[3]
		var stem := _add(foot, trunk[1], 0.0, hub + DEEP + 0.45, _fan.thick, func(t: float) -> float:
				var up := t * (hub + DEEP + 0.45) - DEEP
				return half * (1.0 + 0.75 * exp(-maxf(up + 0.1, 0.0) / 0.22)) * lerpf(1.0, 0.8, t))
		var count := int(_fan.boughs)
		for i in count:
			# From the one side to the other, not quite evenly.
			var over := 2.0 * (i + _rng.randf_range(-0.16, 0.16)) / (count - 1) - 1.0
			var way: float = trunk[1] * 0.5 + over * _fan.spread / 2.0
			var long := lerpf(_fan.long[1], _fan.long[0], absf(over)) * _rng.randf_range(0.86, 1.1)
			var from := stem.line[-1].lerp(stem.line[-3], 0.15 + 0.8 * absf(over))
			_bough(from, way, long, _fan.wide * _rng.randf_range(0.8, 1.15))
		# Slits where the boughs part.
		for i in 3:
			var at := stem.line[-1] + Vector2((i - 1) * 0.55 * half, _rng.randf_range(-0.2, 0.1))
			_holes.append([at, Vector2((i - 1) * 0.25, 1.0).normalized(), _rng.randf_range(0.16, 0.27), 0.05])


func _bough(from: Vector2, way: float, long: float, wide: float) -> void:
	var broadest := _rng.randf_range(0.5, 0.66)
	var thick := 0.36 * wide + 0.03
	var blade := _add(from, way, absf(way) * 0.3, long, thick, func(t: float) -> float:
			return lerpf(0.62 * wide, wide, smoothstep(0.0, broadest, t)) if t < broadest else lerpf(wide, 0.05, pow((t - broadest) / (1.0 - broadest), 0.8)))
	# It ends in tines, as an antler does.
	var tines := _rng.randi_range(2, 4)
	for i in tines:
		var t := lerpf(0.5, 0.86, (i + _rng.randf_range(0.0, 0.7)) / tines)
		var place := t * STEPS
		var at := blade.line[int(place)].lerp(blade.line[int(place) + 1], fmod(place, 1.0))
		var ahead := blade.line[int(place) + 1] - blade.line[int(place)]
		var own_way := rad_to_deg(atan2(ahead.x, ahead.y)) + (1.0 if i % 2 == 0 else -1.0) * _rng.randf_range(20.0, 38.0)
		_add(at, own_way, 12.0, long * _rng.randf_range(0.2, 0.36), 0.05, func(u: float) -> float: return lerpf(0.42 * wide, 0.045, pow(u, 0.7)))
	# The wind wore holes into it, in a row along its middle, or two where it is broad; one in four is a long slit.
	var at := 0.2 * long
	while at < 0.86 * long:
		var place := at / long * STEPS
		var middle := blade.line[int(place)].lerp(blade.line[int(place) + 1], fmod(place, 1.0))
		var ahead := (blade.line[int(place) + 1] - blade.line[int(place)]).normalized()
		var half := lerpf(blade.wide[int(place)], blade.wide[int(place) + 1], fmod(place, 1.0))
		var is_slit := _rng.randf() < 0.28
		var hole := Vector2(_rng.randf_range(0.27, 0.42) if is_slit else _rng.randf_range(0.09, 0.17), clampf(half * _rng.randf_range(0.36, 0.52), 0.04, 0.15))
		if half > 0.24 and not is_slit:
			for side: float in [-1.0, 1.0]:
				_holes.append([middle + ahead.orthogonal() * side * 0.47 * half + ahead * _rng.randf_range(-0.05, 0.05), ahead, hole.x, minf(hole.y, 0.26 * half)])
		else:
			_holes.append([middle, ahead, hole.x, hole.y * (0.75 if is_slit else 1.0)])
		at += 2.0 * hole.x + _rng.randf_range(0.09, 0.16)


# -- The drawing -------------------------------------------------------------------

func _draw() -> void:
	var box := _ribs[0].box
	for rib in _ribs:
		box = box.merge(rib.box)
	_from = Vector2(box.position.x, -DEEP)
	_count = Vector2i(((box.end - _from) / CELL).ceil()) + Vector2i.ONE
	_high = 0.0
	for rib in _ribs:
		for place in rib.line:
			_high = maxf(_high, place.y)
			_half_wide = maxf(_half_wide, absf(place.x))
	for y in _count.y:
		for x in _count.x:
			var place := _from + Vector2(x, y) * CELL
			var off := 1.0
			var nearest := INF
			var which := 0
			var thick := 0.0
			var weight := 0.0
			for i in _ribs.size():
				if not _ribs[i].box.has_point(place):
					continue
				var one := _ribs[i].at(place).x
				var much := exp(-maxf(one + 0.2, 0.0) / 0.07)
				thick += much * _ribs[i].thick
				weight += much
				if one < nearest:
					nearest = one
					which = i
				var over := clampf(0.5 + 0.5 * (off - one) / RUNS_OVER, 0.0, 1.0)
				off = lerpf(off, one, over) - RUNS_OVER * over * (1.0 - over)
			for hole in _holes:
				var away: Vector2 = place - hole[0]
				if absf(away.x) > 0.6 or absf(away.y) > 0.6:
					continue
				var on := Vector2(away.dot(hole[1]) / hole[2], away.cross(hole[1]) / hole[3])
				off = maxf(off, (1.0 - on.length()) * hole[3] * lerpf(1.0, 1.4, clampf(absf(on.x), 0.0, 1.0)))
			_inside.append(-off)
			_thick.append(thick / weight if weight > 0.0 else 0.05)
			_rib.append(which)


## Where the middle of the wood is at that place: it leans and curves away from the wind, and is nowhere quite flat.
func _middle(place: Vector2) -> float:
	var up := maxf(place.y, 0.0) / _high
	var aside := place.x / maxf(_half_wide, 1.0)
	return _fan.lean * pow(up, 1.5) + _fan.cup * aside * aside * smoothstep(0.1, 0.6, up) + 0.55 * smoothstep(0.15, 0.7, up) * _noise.get_noise_2d(place.x * 0.42, place.y * 0.3)


# -- The skin ----------------------------------------------------------------------

## The skin of the drawing, with the grain of the bark along each rib, which has [param metres_of_bark] to a repeat.
func _skin(metres_of_bark: float) -> Array:
	var made := {"at": PackedVector3Array(), "normal": PackedVector3Array(), "uv": PackedVector2Array(), "faces": PackedInt32Array(), "known": {}, "bark": metres_of_bark}
	for y in _count.y - 1:
		for x in _count.x - 1:
			var corners: Array[Vector2i] = [Vector2i(x, y), Vector2i(x + 1, y), Vector2i(x + 1, y + 1), Vector2i(x, y + 1)]
			# Round the square: the corners that are wood, and where the edge goes through a side. Two pieces of wood that meet only in the middle are one.
			var ring: Array[Vector4i] = []
			var ribs := {}
			for i in 4:
				var one := corners[i]
				var other := corners[(i + 1) % 4]
				if _inside_at(one) > 0.0:
					ring.append(Vector4i(one.x, one.y, one.x, one.y))
					ribs[_rib[one.y * _count.x + one.x]] = ribs.get(_rib[one.y * _count.x + one.x], 0) + 1
				if (_inside_at(one) > 0.0) != (_inside_at(other) > 0.0):
					# The same whichever square asks.
					ring.append(Vector4i(one.x, one.y, other.x, other.y) if one < other else Vector4i(other.x, other.y, one.x, one.y))
			if ring.size() < 3:
				continue
			var rib: int = ribs.keys()[0]
			for one: int in ribs:
				if ribs[one] > ribs[rib]:
					rib = one
			for side: float in [1.0, -1.0]:
				var numbers := ring.map(func(where: Vector4i) -> int: return _corner(made, where, side, rib))
				for i in range(1, numbers.size() - 1):
					# Seen from its front a face goes round with the clock.
					made.faces.append_array([numbers[0], numbers[i + 1], numbers[i]] if side > 0.0 else [numbers[0], numbers[i], numbers[i + 1]])
	_add_roots(made)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = made.at
	arrays[Mesh.ARRAY_NORMAL] = made.normal
	arrays[Mesh.ARRAY_TEX_UV] = made.uv
	arrays[Mesh.ARRAY_INDEX] = made.faces
	return arrays


func _inside_at(cell: Vector2i) -> float:
	return _inside[cell.y * _count.x + cell.x]


## The number of a corner of the skin on that [param side]: at a place of the drawing, or between two of them where the edge of the wood is.
func _corner(made: Dictionary, where: Vector4i, side: float, rib: int) -> int:
	var key := [where, side, rib]
	if made.known.has(key):
		return made.known[key]
	var one := Vector2i(where.x, where.y)
	var other := Vector2i(where.z, where.w)
	var is_edge := one != other
	var share := 0.0
	if is_edge:
		share = _inside_at(one) / (_inside_at(one) - _inside_at(other))
	var place := _from + Vector2(one).lerp(Vector2(other), share) * CELL
	var outward := _outward(one).lerp(_outward(other), share)
	outward = outward.normalized() if outward.length() > 0.001 else Vector2.ZERO
	var most := lerpf(_thick[one.y * _count.x + one.x], _thick[other.y * _count.x + other.x], share)
	# Round towards the edge, up to where it is as thick as it gets.
	var out := 1.0 if is_edge else 1.0 - minf(_inside_at(one) / most, 1.0)
	var z := side * most * sqrt(1.0 - out * out)
	# How the middle of the wood goes there.
	var slope := Vector2(_middle(place + Vector2(0.05, 0)) - _middle(place - Vector2(0.05, 0)), _middle(place + Vector2(0, 0.05)) - _middle(place - Vector2(0, 0.05))) / 0.1
	var face := side * sqrt(1.0 - out * out)
	var normal := Vector3(outward.x * out - slope.x * face, outward.y * out - slope.y * face, face)
	var on := _ribs[rib].at(place)
	made.known[key] = made.at.size()
	made.at.append(Vector3(place.x, place.y, _middle(place) + z))
	made.normal.append(normal.normalized())
	# Each rib has its own piece of the bark, and what is round goes on round it.
	made.uv.append(Vector2(on.z * (1.0 + 0.4 * out) + 0.37 * rib + (0.5 if side < 0.0 else 0.0), -on.y + 0.61 * rib) / made.bark)
	return made.known[key]


## Which way it is to the nearest edge there, as long as that is steep.
func _outward(cell: Vector2i) -> Vector2:
	var x := clampi(cell.x, 1, _count.x - 2)
	var y := clampi(cell.y, 1, _count.y - 2)
	return -Vector2(_inside_at(Vector2i(x + 1, y)) - _inside_at(Vector2i(x - 1, y)), _inside_at(Vector2i(x, y + 1)) - _inside_at(Vector2i(x, y - 1))) / (2.0 * CELL)


## Roots that hold it against the wind, on both sides of the fan, from the foot of each trunk into the ground.
func _add_roots(made: Dictionary) -> void:
	for trunk: Array in _fan.trunks:
		# They begin within the trunk, where that is at their height.
		const HIGH := 0.34
		var begins := Vector2(trunk[0] + tan(deg_to_rad(trunk[1])) * (HIGH + DEEP), HIGH)
		for i in 6:
			var turn := deg_to_rad([35.0, 90.0, 140.0, 215.0, 275.0, 325.0][i] + _rng.randf_range(-14.0, 14.0))
			var way := Vector3(cos(turn), 0.0, sin(turn))
			var long := _rng.randf_range(0.7, 1.15)
			var thick := _rng.randf_range(0.13, 0.19)
			var bends := _rng.randf_range(-0.5, 0.5)
			var first: int = made.at.size()
			const RINGS := 7
			const SIDES := 9
			for ring in RINGS + 1:
				var t := float(ring) / RINGS
				var middle := Vector3(begins.x, lerpf(begins.y, -0.42, pow(t, 0.75)), _middle(begins)) + way.rotated(Vector3.UP, bends * t) * (0.04 + long * t)
				var along := (way.rotated(Vector3.UP, bends * (t + 0.5)) * long + Vector3.DOWN * lerpf(1.2, 0.35, t)).normalized()
				var side := along.cross(Vector3.UP).normalized()
				var over := side.cross(along)
				var radius := thick * lerpf(1.0, 0.35, t)
				for k in SIDES + 1:
					var angle := TAU * (k % SIDES) / SIDES
					var out := side * cos(angle) + over * sin(angle) * 1.25
					made.at.append(middle + out * radius)
					made.normal.append(out.normalized())
					made.uv.append(Vector2(0.9 * k / SIDES, long * t) / made.bark + Vector2(0.23 * i, 0.0))
			for ring in RINGS:
				for k in SIDES:
					var a := first + ring * (SIDES + 1) + k
					var b := a + SIDES + 1
					made.faces.append_array([a, a + 1, b + 1, a, b + 1, b])


# -- Fewer of them -----------------------------------------------------------------

## [param arrays] with about [param most] triangles.
static func _fewer(arrays: Array, most: int) -> Array:
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.generate_tangents()
	arrays = tool.commit_to_arrays()
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.size() / 3 <= most:
		return arrays
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	importer.generate_lods(60.0, 60.0, [])
	for lod in importer.get_surface_lod_count(0):
		var fewer := importer.get_surface_lod_indices(0, lod)
		if indices.size() / 3 > most * 1.35 and fewer.size() < indices.size():
			indices = fewer
	# Only the corners that are left.
	var from := importer.get_surface_arrays(0)
	var kept := {}
	var numbers := PackedInt32Array()
	for i in indices:
		numbers.append(kept.get_or_add(i, kept.size()))
	var made := []
	made.resize(Mesh.ARRAY_MAX)
	for which: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TANGENT]:
		var each := 4 if which == Mesh.ARRAY_TANGENT else 1
		var values: Variant = from[which].duplicate()
		values.resize(kept.size() * each)
		var at := 0
		for i: int in kept:
			for k in each:
				values[at] = from[which][i * each + k]
				at += 1
		made[which] = values
	made[Mesh.ARRAY_INDEX] = numbers
	return made


static func _solid(arrays: Array) -> PackedVector3Array:
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var faces := PackedVector3Array()
	for i in range(0, indices.size(), 3):
		if minf(at[indices[i]].y, minf(at[indices[i + 1]].y, at[indices[i + 2]].y)) < SOLID_TO:
			for k in 3:
				faces.append(at[indices[i + k]])
	return faces
