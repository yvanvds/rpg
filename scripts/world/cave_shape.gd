class_name CaveShape
extends RefCounted
## The shape of one cave of data/world/caves.json (#383; docs/design/world-building.md, "A cave"):
## where in the hill there is air, where its floor is, which vertices of the ground it makes a hole
## of, and the mesh of its rock.
##
## All of it is in the cave's own metres: x to the right of the way in, y up from the ground at the
## mouth and -z ahead, as a node there sees it that looks in ([member place]).
##
## Give it the ground with [method look_at_ground] before that gets its hole. After that nothing here
## touches a node or the terrain, so [method build] can run on a thread.

## Metres between the points at which the rock is worked out.
const CELL := 0.4
## Metres between the vertices of the ground (Terrain3D's vertex_spacing).
const SPACING := 2.0
## The ground's hole is made of squares of so many metres, each round a vertex, and of the vertices between two of
## those. Only the nearest level of detail of the ground has any of them: from farther away it is whole.
const SQUARE := 2.0 * SPACING
## Metres that the rock of the mouth goes on past the hole, down into the ground.
const RIM := 3.2
## So many metres past the hole it is still over the ground everywhere.
const COVER := 0.4
## The ground gets a hole where there would be less than this over the cave.
const LEAST_ROOF := 0.8
## The rock over the mouth is so thick, and begins so many metres in.
const BROW := 0.8
const BROW_FROM := Vector2(1.0, 3.2)
## Metres under the floor, and past the smooth walls and roof, that still count as in the cave.
const UNDER := 8.0
const BESIDE := 2.6
## How round the way is across: 2 is an ellipse, and more a square.
const ROUND := 2.6
## How far the rock goes in and out, in metres, in the way and in the chambers, and on the floor.
const ROUGH_WAY := 0.32
const ROUGH_CHAMBER := 0.9
const ROUGH_FLOOR := 0.06
## Metres over which the floor goes up into the walls.
const FOOT := 0.7
## The same for the rock of the mouth, out in the open.
const ROUGH_OUTSIDE := 0.65
## Beside the hole the cave stays so far under the ground, or that would hang in it.
const LIP := 0.25
const ROCK := -1.0e6

const _CORNERS := [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(0, 1, 0), Vector3i(1, 1, 0),
		Vector3i(0, 0, 1), Vector3i(1, 0, 1), Vector3i(0, 1, 1), Vector3i(1, 1, 1)]
const _EDGES := [0, 1, 2, 3, 4, 5, 6, 7, 0, 2, 1, 3, 4, 6, 5, 7, 0, 4, 1, 5, 2, 6, 3, 7]


## Where a place is in the cave, seen from above.
class Section:
	## From the middle (0) to the wall (1), and beyond.
	var out := INF
	var floor := 0.0
	var high := 0.0
	## Half the width.
	var half := 0.0
	## Metres in from the mouth.
	var along := 0.0
	var chamber := false

	## Metres past the wall; less than 0 inside it.
	func beyond() -> float:
		return (out - 1.0) * half


## Where the cave is in the world.
var place: Transform3D
## The vertices of the ground that have to go, in the world.
var holes := PackedVector3Array()
## What is wrong with it, or "".
var problem := ""
## The rock, after [method build]: the arrays of a surface. ARRAY_COLOR has in r how much daylight comes
## there, and in g how much it is out in the open.
var arrays := []

var _way := PackedVector3Array()
var _sizes := PackedVector2Array()
var _metres := PackedFloat32Array()
var _chambers: Array[Dictionary] = []
var _daylight := 16.0
var _noise := FastNoiseLite.new()
var _crags := FastNoiseLite.new()
## The cells between four vertices of the ground that are open, by their middle, and those round them that are whole. Where one
## corner of a cell goes only the triangle at it does for sure: then that corner follows, and for the whole half the opposite one.
var _open: Array[PackedVector2Array] = []
var _whole: Array[PackedVector2Array] = []
## All of the cells that may be open.
var _maybe_open: Array[PackedVector2Array] = []
var _open_area := Rect2()
## The grid: its first point, and how many there are each way.
var _from := Vector3.ZERO
var _count := Vector3i.ZERO
## Of each column of the grid: the ground's height, how far it is from where that is open for sure, and from where it may be; INF
## where that is far.
var _ground := PackedFloat32Array()
var _aside := PackedFloat32Array()
var _past := PackedFloat32Array()


## The cave [param data] of the file; its mouth is put at y = 0 until [method look_at_ground].
func _init(data: Dictionary) -> void:
	place = Transform3D(Basis(Vector3.UP, deg_to_rad(-float(data.heading))), Vector3(data.mouth[0], 0, data.mouth[1]))
	for point: Array in data.way:
		var at := Vector3(point[1], point[2], -point[0])
		_metres.append(0.0 if _way.is_empty() else _metres[-1] + Vector2(at.x - _way[-1].x, at.z - _way[-1].z).length())
		_way.append(at)
		_sizes.append(Vector2(point[3] / 2.0, point[4]))
	for chamber: Dictionary in data.get("chambers", []):
		_chambers.append({"at": Vector3(chamber.at[1], chamber.at[2], -chamber.at[0]), "half": chamber.across / 2.0, "high": chamber.high})
	_daylight = data.get("daylight", _daylight)
	_noise.seed = data.get("seed", 1)
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.16
	_noise.fractal_octaves = 3
	_crags.seed = _noise.seed + 1
	_crags.noise_type = FastNoiseLite.TYPE_CELLULAR
	_crags.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	_crags.frequency = 0.55
	_crags.fractal_type = FastNoiseLite.FRACTAL_NONE


## Puts the mouth on the ground, and finds which of its vertices have to go. [param height_at] gives the
## ground's height at a place in the world, NAN where there is none, and has no hole yet.
func look_at_ground(height_at: Callable) -> void:
	place.origin.y = height_at.call(place.origin)
	if is_nan(place.origin.y):
		problem = "there is no ground at its mouth"
		return
	var box := AABB(_way[0], Vector3.ZERO)
	for i in _way.size():
		box = box.merge(AABB(_way[i], Vector3.ZERO).grow(_sizes[i].x)).expand(_way[i] + Vector3.UP * _sizes[i].y)
	for chamber in _chambers:
		box = box.merge(AABB(chamber.at, Vector3.ZERO).grow(chamber.half)).expand(chamber.at + Vector3.UP * chamber.high)
	var margin := SQUARE + RIM
	var inverse := place.affine_inverse()
	var world := place * box.grow(margin)
	for z in range(floori(world.position.z / SQUARE), ceili(world.end.z / SQUARE)):
		for x in range(floori(world.position.x / SQUARE), ceili(world.end.x / SQUARE)):
			if _opens(Vector3(x, 0, z) * SQUARE, height_at, inverse):
				holes.append(Vector3(x + 0.5, 0, z + 0.5) * SQUARE)
	_join_holes()
	if holes.is_empty():
		problem = "its mouth does not come out of the ground"
		return
	_from = Vector3(box.position.x - margin, box.position.y - 2.0, box.position.z - margin)
	_from = (_from / CELL).floor() * CELL
	var to := box.end + Vector3(margin, 3.0, margin)
	_count.x = ceili((to.x - _from.x) / CELL) + 1
	_count.z = ceili((to.z - _from.z) / CELL) + 1
	_ground.resize(_count.x * _count.z)
	_aside.resize(_count.x * _count.z)
	_aside.fill(INF)
	_past.resize(_count.x * _count.z)
	_past.fill(INF)
	for k in _count.z:
		for i in _count.x:
			var here := place * Vector3(_from.x + i * CELL, 0, _from.z + k * CELL)
			var past := _to_nearest(_maybe_open, Vector2(here.x, here.z)) if _open_area.grow(RIM + CELL).has_point(Vector2(here.x, here.z)) else INF
			if past < RIM + CELL:
				var ground := float(height_at.call(here)) - place.origin.y
				_aside[k * _count.x + i] = _to_hole(here)
				_past[k * _count.x + i] = past
				_ground[k * _count.x + i] = ground
				to.y = maxf(to.y, ground + 2.0)
				_from.y = minf(_from.y, floorf((ground - 3.0) / CELL) * CELL)
	_count.y = ceili((to.y - _from.y) / CELL) + 1


## Whether the ground of the square with [param corner] comes too near to the cave.
func _opens(corner: Vector3, height_at: Callable, inverse: Transform3D) -> bool:
	for step_z in 9:
		for step_x in 9:
			var at := corner + Vector3(step_x, 0, step_z) * SQUARE / 8.0
			var here := inverse * at
			var section := section_at(here.x, here.z)
			if section.out > 1.0:
				continue
			var ground: float = float(height_at.call(at)) - place.origin.y
			for under: float in [0.0, LEAST_ROOF / 2.0, LEAST_ROOF]:
				if _air_of(section, ground - under) > 0.05:
					return true
	return false


## Adds the vertices between two squares, and finds which cells are open.
func _join_holes() -> void:
	for a in holes.duplicate():
		for ahead: Vector3 in [Vector3(SQUARE, 0, 0), Vector3(0, 0, SQUARE)]:
			if a + ahead in holes:
				holes.append(a + ahead / 2.0)
	# Middle of a cell -> the corners of it that go.
	var gone: Dictionary[Vector2, PackedVector2Array] = {}
	for hole in holes:
		for beside: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			var corner := Vector2(hole.x, hole.z)
			var middle := corner + beside * SPACING / 2.0
			if gone.is_empty():
				_open_area = Rect2(middle, Vector2.ZERO)
			gone[middle] = gone.get(middle, PackedVector2Array()) + PackedVector2Array([corner])
			_open_area = _open_area.expand(middle)
	_open_area = _open_area.grow(SPACING / 2.0)
	for z in range(-1, roundi(_open_area.size.y / SPACING) + 1):
		for x in range(-1, roundi(_open_area.size.x / SPACING) + 1):
			var middle := _open_area.position + (Vector2(x, z) + Vector2.ONE / 2.0) * SPACING
			var corners: PackedVector2Array = gone.get(middle, PackedVector2Array())
			if corners.is_empty():
				_whole.append(PackedVector2Array([middle]))
			else:
				_maybe_open.append(PackedVector2Array([middle]))
				_open.append(PackedVector2Array([middle, corners[0]]) if corners.size() == 1 else PackedVector2Array([middle]))
				if corners.size() == 1:
					_whole.append(PackedVector2Array([middle, 2.0 * middle - corners[0]]))


## Metres from [param at], in the world, to where the ground is open for sure; inside that less than 0, to where it is not.
func _to_hole(at: Vector3) -> float:
	var here := Vector2(at.x, at.z)
	var away := _to_nearest(_open, here)
	return away if away > 0.0 else -maxf(_to_nearest(_whole, here), 0.0)


## Metres from [param here] to the nearest of [param cells], or halves of cells.
static func _to_nearest(cells: Array[PackedVector2Array], here: Vector2) -> float:
	var nearest := INF
	for cell in cells:
		var beside := (here - cell[0]).abs() - Vector2.ONE * SPACING / 2.0
		var away := beside.max(Vector2.ZERO).length() + minf(maxf(beside.x, beside.y), 0.0)
		if cell.size() > 1:
			var from := (here - cell[1]).abs()
			away = maxf(away, (from.x + from.y - SPACING) * sqrt(0.5))
		nearest = minf(nearest, away)
	return nearest


## Where [param x], [param z] is in the cave: in the way or a chamber, whichever it is farther in.
func section_at(x: float, z: float) -> Section:
	var found: Section = null
	for section in _sections_at(x, z):
		if found == null or section.beyond() < found.beyond():
			found = section
	return found


## Where [param x], [param z] is in the way, at what is nearest of it, and in each chamber.
func _sections_at(x: float, z: float) -> Array[Section]:
	var way := Section.new()
	for i in _way.size() - 1:
		var a := _way[i]
		var b := _way[i + 1]
		var ahead := Vector2(b.x - a.x, b.z - a.z)
		var share := clampf(Vector2(x - a.x, z - a.z).dot(ahead) / ahead.length_squared(), 0.0, 1.0)
		var size := _sizes[i].lerp(_sizes[i + 1], share)
		var out := Vector2(x - lerpf(a.x, b.x, share), z - lerpf(a.z, b.z, share)).length() / size.x
		if out < way.out:
			way.out = out
			way.floor = lerpf(a.y, b.y, share)
			way.high = size.y
			way.half = size.x
			way.along = lerpf(_metres[i], _metres[i + 1], share)
	var found: Array[Section] = [way]
	for chamber in _chambers:
		var room := Section.new()
		room.out = Vector2(x - chamber.at.x, z - chamber.at.z).length() / chamber.half
		room.floor = chamber.at.y
		room.high = chamber.high
		room.half = chamber.half
		room.along = _metres[-1]
		room.chamber = true
		found.append(room)
	return found


## How far [param y] is from the rock of a smooth cave: more than 0 in the air.
func _air_of(section: Section, y: float) -> float:
	var up := y - section.floor
	var out := pow(pow(section.out, ROUND) + pow(maxf(up, 0.0) / section.high, ROUND), 1.0 / ROUND)
	var wall := (1.0 - out) * minf(section.half, section.high)
	var foot := maxf(FOOT - absf(wall - up), 0.0) / FOOT
	return minf(wall, up) - foot * foot * FOOT * 0.25


## The height of the cave's floor under [param at] (in the cave's metres), or NAN when that is not in the cave: beside
## it, or above its roof. Who fell through the floor is still in it.
func floor_at(at: Vector3) -> float:
	var section := section_at(at.x, at.z)
	if section.beyond() > BESIDE or at.y < section.floor - UNDER or at.y > section.floor + section.high + BESIDE:
		return NAN
	return section.floor


## How much of the light from outside comes to [param at], from 1 at the mouth to 0.
func daylight_at(at: Vector3) -> float:
	return daylight_along(section_at(at.x, at.z).along)


func daylight_along(metres: float) -> float:
	var left := 1.0 - smoothstep(0.0, _daylight, metres)
	return left * left * left


## The boxes for the light inside, one after the other along the way and one for each chamber:
## [the middle of its floor, its size, how far it is turned, its daylight].
func rooms(long: float) -> Array[Array]:
	var found: Array[Array] = []
	for i in _way.size() - 1:
		var length := _metres[i + 1] - _metres[i]
		var parts := ceili(length / long)
		for part in parts:
			var share := (part + 0.5) / parts
			var a := _way[i]
			var b := _way[i + 1]
			var size := _sizes[i].max(_sizes[i + 1])
			var ahead := b - a
			found.append([a.lerp(b, share), Vector3(2.0 * size.x, size.y + absf(ahead.y) / parts, length / parts),
					atan2(-ahead.x, -ahead.z), daylight_along(lerpf(_metres[i], _metres[i + 1], share))])
	for chamber in _chambers:
		found.append([chamber.at, Vector3(2.0 * chamber.half, chamber.high, 2.0 * chamber.half), 0.0, daylight_along(_metres[-1])])
	return found


## The middle of the floor [param metres] in from the mouth, through a chamber at the end, and straight on before the mouth.
func on_way(metres: float) -> Vector3:
	var line := _way.duplicate()
	for chamber in _chambers:
		line.append(chamber.at)
	if metres <= 0.0:
		return line[0] + (line[0] - line[1]).normalized() * -metres
	for i in line.size() - 1:
		var length := Vector2(line[i + 1].x - line[i].x, line[i + 1].z - line[i].z).length()
		if metres < length:
			return line[i].lerp(line[i + 1], metres / length)
		metres -= length
	return line[-1]


## The mouth: the middle of its sill, its width and its height, some metres in, where the rock over it begins.
func mouth() -> Array:
	var share := clampf(BROW_FROM.y / _metres[1], 0.0, 1.0)
	return [_way[0].lerp(_way[1], share), _sizes[0].lerp(_sizes[1], share)]


## Makes the rock ([member arrays]).
func build() -> void:
	var air := PackedFloat32Array()
	air.resize(_count.x * _count.y * _count.z)
	air.fill(ROCK)
	# Of each column: the first and the last point that is worked out, and the ground's own rock.
	var first := PackedInt32Array()
	var last := PackedInt32Array()
	var tops := PackedFloat32Array()
	first.resize(_count.x * _count.z)
	last.resize(_count.x * _count.z)
	tops.resize(_count.x * _count.z)
	first.fill(_count.y)
	last.fill(-1)
	tops.fill(INF)
	for k in _count.z:
		for i in _count.x:
			_fill_column(k * _count.x + i, i, k, air, first, last, tops)
	_wrap(air, first, last, tops)


func _fill_column(column: int, i: int, k: int, air: PackedFloat32Array, first: PackedInt32Array, last: PackedInt32Array, tops: PackedFloat32Array) -> void:
	var x := _from.x + i * CELL
	var z := _from.z + k * CELL
	var past := _past[column]
	var open := past < RIM
	var section := section_at(x, z)
	var low := INF
	var high := -INF
	var sections: Array[Section] = []
	for part in _sections_at(x, z):
		if part.beyond() < BESIDE:
			sections.append(part)
			low = minf(low, part.floor - 1.0)
			high = maxf(high, part.floor + part.high + 2.0)
	if sections.is_empty() and not open:
		return
	if open:
		var top := _top_at(section, _ground[column], past, x, z)
		tops[column] = top
		low = minf(low, top - 1.0)
		high = maxf(high, top + 1.2)
	first[column] = maxi(floori((low - _from.y) / CELL), 0)
	last[column] = mini(ceili((high - _from.y) / CELL), _count.y - 1)
	# At the edge of the hole, and just inside it, the ground is over the cave or its floor comes up to it.
	var at_edge := open and _aside[column] > -1.5 * CELL
	var buried := open and _ground[column] > section.floor + (0.8 if at_edge else 0.5)
	var under_ground := buried and at_edge
	var rough_outside := lerpf(ROUGH_OUTSIDE, 0.15, smoothstep(0.3 * RIM, 0.8 * RIM, past))
	# Its bumps never bring the rock under the edge of the ground.
	var most := 0.6 * maxf(tops[column] - _ground[column], 0.0) + 2.0 * maxf(past - COVER, 0.0)
	for j in range(first[column], last[column] + 1):
		var y := _from.y + j * CELL
		var found := ROCK
		var noise := _noise.get_noise_3d(x, y * 1.3, z)
		for part in sections:
			var air_there := _air_of(part, y)
			if absf(air_there) < 2.5:
				# Rough walls, that lean out more than in, and a floor that one can walk on.
				var much := smoothstep(0.2, 1.6, y - part.floor)
				var rough := ROUGH_CHAMBER if part.chamber else ROUGH_WAY
				air_there += rough * much * (1.6 * noise + 0.25) + ROUGH_FLOOR * (1.0 - much) * 2.0 * noise
			found = maxf(found, air_there)
		if under_ground:
			found = minf(found, _ground[column] - LIP - y)
		elif open and not buried:
			found = minf(found, y - _ground[column] - 0.12 + 0.4 * maxf(-_aside[column] - CELL, 0.0))
		if open:
			var crags := _crags.get_noise_3d(x, y, z) * smoothstep(0.3, 1.2, y - section.floor)
			found = maxf(found, y - tops[column] + minf(rough_outside * (noise + crags), most))
		air[column * _count.y + j] = found
	if open:
		for j in range(last[column] + 1, _count.y):
			air[column * _count.y + j] = 1.0


## How high the rock of the mouth stands [param past] metres from the hole: a little over the ground in it, over that
## as a brow, and past the hole down into the ground.
func _top_at(section: Section, ground: float, past: float, x: float, z: float) -> float:
	if past > COVER:
		# It does not end in a line.
		past += 1.4 * maxf(_noise.get_noise_2d(2.0 * x + 50.0, 2.0 * z), 0.0) * smoothstep(COVER, 2.0 * COVER, past)
	var lift := lerpf(0.55, -1.4, smoothstep(0.0, RIM, past))
	if section.along < 1.0 and lift > 0.0:
		# The sill that one walks over.
		lift *= lerpf(0.22, 1.0, smoothstep(1.0, 1.9, section.out))
	var in_from_mouth := smoothstep(BROW_FROM.x, BROW_FROM.y, section.along)
	if in_from_mouth > 0.0:
		var beside := maxf(section.out - 0.6, 0.0) * section.half / 1.8
		var over := section.floor + section.high + BROW - ground
		lift = maxf(lift, over * in_from_mouth * exp(-beside * beside) - 3.0 * smoothstep(0.4 * RIM, RIM, past))
	return ground + lift


## Puts a skin over the rock: a vertex in each cell that the surface goes through, in the middle of where it
## cuts the cell's edges, and a face over each edge that it cuts (surface nets).
func _wrap(air: PackedFloat32Array, first: PackedInt32Array, last: PackedInt32Array, tops: PackedFloat32Array) -> void:
	var up := 1
	var east := _count.y
	var south := _count.y * _count.x
	var offsets := PackedInt32Array()
	for corner: Vector3i in _CORNERS:
		offsets.append(corner.x * east + corner.y * up + corner.z * south)
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var vertex_of := PackedInt32Array()
	vertex_of.resize(air.size())
	vertex_of.fill(-1)
	for k in _count.z - 1:
		for i in _count.x - 1:
			var column := k * _count.x + i
			var others := [column, column + 1, column + _count.x, column + _count.x + 1]
			var low := _count.y
			var high := -1
			for other: int in others:
				low = mini(low, first[other])
				high = maxi(high, last[other])
			for j in range(maxi(low - 1, 0), mini(high + 1, _count.y - 1)):
				var here := column * _count.y + j
				var mask := 0
				for corner in 8:
					if air[here + offsets[corner]] > 0.0:
						mask |= 1 << corner
				if mask == 0 or mask == 255:
					continue
				vertex_of[here] = vertices.size()
				var at := _vertex_in(air, here, offsets, mask) + Vector3(i, j, k)
				at = _from + at * CELL
				vertices.append(at)
				colors.append(_light_on(at, column))
				# The three edges from its first corner, whose cells are all there by now.
				var is_air := mask & 1 == 1
				if i > 0 and k > 0 and (mask >> 2 & 1 == 1) != is_air:
					_face(indices, vertex_of, here, east, south, is_air)
				if j > 0 and k > 0 and (mask >> 1 & 1 == 1) != is_air and not _is_rim(tops, column, column + 1, j):
					_face(indices, vertex_of, here, south, up, is_air)
				if i > 0 and j > 0 and (mask >> 4 & 1 == 1) != is_air and not _is_rim(tops, column, column + _count.x, j):
					_face(indices, vertex_of, here, up, east, is_air)
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var across := (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a])
		normals[a] += across
		normals[b] += across
		normals[c] += across
	for i in normals.size():
		normals[i] = normals[i].normalized() if normals[i].length_squared() > 1e-12 else Vector3.UP
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices


## Whether the ground's own rock ends between two columns at the height [param j]: there it is open, under the ground.
func _is_rim(tops: PackedFloat32Array, column: int, other: int, j: int) -> bool:
	return is_inf(tops[column]) != is_inf(tops[other]) and _from.y + j * CELL > minf(tops[column], tops[other]) - 0.6


static func _vertex_in(air: PackedFloat32Array, here: int, offsets: PackedInt32Array, mask: int) -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	for edge in 12:
		var a: int = _EDGES[2 * edge]
		var b: int = _EDGES[2 * edge + 1]
		if (mask >> a & 1) == (mask >> b & 1):
			continue
		var from := air[here + offsets[a]]
		var to := air[here + offsets[b]]
		# Where nothing was worked out it is halfway.
		var share := from / (from - to) if from > ROCK and to > ROCK else 0.5
		sum += Vector3(_CORNERS[a]).lerp(Vector3(_CORNERS[b]), share)
		count += 1
	return sum / count


## Two triangles over the edge that the four cells round it share: [param here] and those before it by
## [param one] and by [param other]. Their fronts are to the air.
static func _face(indices: PackedInt32Array, vertex_of: PackedInt32Array, here: int, one: int, other: int, is_air: bool) -> void:
	var a := vertex_of[here]
	var b := vertex_of[here - one]
	var c := vertex_of[here - one - other]
	var d := vertex_of[here - other]
	if mini(mini(a, b), mini(c, d)) < 0:
		return
	if is_air:
		indices.append_array([a, c, b, a, d, c])
	else:
		indices.append_array([a, b, c, a, c, d])


func _light_on(at: Vector3, column: int) -> Color:
	var open := 0.0
	if _aside[column] < RIM:
		open = smoothstep(-0.9, -0.1, at.y - _ground[column])
	var section := section_at(at.x, at.z)
	return Color(maxf(daylight_along(section.along), open), open, 0.0)
