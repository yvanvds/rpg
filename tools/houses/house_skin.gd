extends RefCounted
## What a house is made of while HouseShape builds it (#492; docs/design/houses.md): walls with openings, sheets such as floors and roofs, and the pieces that people laid, sawed and hewed one by
## one: timbers, boards, stones. Each is on a surface by its name ("inside/limewash"; with "/bars" after it for what throws no shadow), with what is solid and what keeps the light out beside it.
## Everything goes through [method bend] (HouseBend), so the whole house is as crooked as its walls, and what fits together on the plan still does.
##
## Each vertex has a color: red is the daylight that comes to it and green the light of the fires that the walls throw back (HouseLight), blue how sooty it is, and alpha how light the piece is
## that it belongs to, or on a limewashed wall which wash that has. Its second UV is how dirty it is there, 0 to 1, and how old the piece looks, from 0, new, to 1.

const HouseBend := preload("res://tools/houses/house_bend.gd")
const HouseStones := preload("res://tools/houses/house_stones.gd")
const HouseHand := preload("res://tools/houses/house_hand.gd")
## What a face is besides seen: solid, and in the way of the light.
const SEEN := 1
const SOLID := 2
const SHADES := 4
const ALL := SEEN | SOLID | SHADES
## Metres that the texture of a surface is wide.
const TILES := {"limewash": 2.6, "ochre": 2.6, "timber": 0.8, "boards": 2.4, "paint": 2.4, "stone": 1.3, "flags": 1.6, "mortar": 1.5, "brick": 0.9, "rope": 0.3, "thatch": 2.5, "slate": 1.0, "turf": 1.8, "brass": 0.6, "iron": 1.0, "glass": 1.0, "bars": 0.8,
		"sail": 1.7, "clay": 2.6, "tar": 2.4, "reed": 2.5, "enamel": 2.6, "blue": 2.6, "green": 2.6, "rose": 2.6, "marble": 1.6, "ashlar": 2.6, "cut": 1.6, "red": 2.6, "grey": 2.6, "gold": 2.6,
		# And what stands round a house (tools/plots/).
		"straw": 1.15, "hay": 1.15, "dark": 0.8, "bark": 0.9, "wicker": 0.5, "soil": 1.6, "sod": 1.7, "sand": 1.9, "matte": 1.0, "cloth": 1.0, "shiny": 1.0, "water": 2.0}
## The textures with boards in them: how many there are across it, and where the first begins. A board that is built is one of those.
const BOARDS_ACROSS := 12.95
const FIRST_BOARD := 0.0355
## Of a piece with nothing of its own, and of what is a whole, such as a wall: it is as old as the part that it belongs to.
const PLAIN := Vector2(0.5, 0.5)


class Surface:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var others := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var _known := {}

	func add(at: Vector3, normal: Vector3, tangent: Vector3, uv: Vector2, soot: float, piece := PLAIN, dirt := 0.0) -> int:
		var key := [at.snappedf(0.0005), normal.snappedf(0.02), uv.snappedf(0.002), Vector4(soot, dirt, piece.x, piece.y).snappedf(0.02)]
		if _known.has(key):
			return _known[key]
		var index := vertices.size()
		_known[key] = index
		vertices.append(at)
		normals.append(normal)
		tangents.append_array([tangent.x, tangent.y, tangent.z, 1.0])
		uvs.append(uv)
		others.append(Vector2(dirt, piece.y))
		colors.append(Color(1.0, 0.0, soot, piece.x))
		return index

	func arrays() -> Array:
		var all := []
		all.resize(Mesh.ARRAY_MAX)
		all[Mesh.ARRAY_VERTEX] = vertices
		all[Mesh.ARRAY_NORMAL] = normals
		all[Mesh.ARRAY_TANGENT] = tangents
		all[Mesh.ARRAY_TEX_UV] = uvs
		all[Mesh.ARRAY_TEX_UV2] = others
		all[Mesh.ARRAY_COLOR] = colors
		all[Mesh.ARRAY_INDEX] = indices
		return all


var surfaces: Dictionary[String, Surface] = {}
## The corners of the triangles that are solid, and of those that keep the light out.
var solid := PackedVector3Array()
var shade := PackedVector3Array()
## Of each triangle of [member shade] the surface it is of.
var shade_of := PackedStringArray()
## Of each timber, on the plan: [{"path": PackedVector3Array, "wide", "deep", "out": the way that it is deep, "gaps": where it isn't}].
var timbers: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
## What the dice showed where each part of the house begins, by its name; and that of the house as it was before something in it was moved: there they fall as they did then ([method begin]).
var thrown: Dictionary[String, int] = {}
var as_before: Dictionary[String, int] = {}
## How worn the edges of a box are, against those in a house.
var wear := 1.0

var _noise := FastNoiseLite.new()
## Where everything is that is on the plan; without it, there.
var bender: HouseBend
## Whose work the next pieces are.
var hand: HouseHand
## Of what is more than one's work, such as a roof: how old it is at a place on the plan, (Vector3) -> 0 to 1.
var ages := Callable()
## What is made of something else than whoever builds it thinks: {surface: the one that it gets}.
var instead := {}


func _init(seed_number := 0) -> void:
	rng.seed = hash([seed_number, "skin"])
	_noise.seed = seed_number
	_noise.frequency = 1.0


## Here [param part] of the house begins.
func begin(part: String) -> void:
	rng.state = as_before.get(part, rng.state)
	thrown[part] = rng.state


## Where a place of the plan is in the house.
func bend(at: Vector3) -> Vector3:
	return bender.at(at) if bender != null else at


## Where the pieces of a flight are whose foot is on the ground or in a cellar: [param place] gives them by how far along it they are, how high and how far aside. The ground stays where it is, and the
## floor it goes up to doesn't (HouseBend), so a flight as [method bend] makes it has all of that in one step, which is then too high to climb (#505). Here every step takes its share. [param run] is how
## far along and [param high] how high its top is.
func shared(place: Callable, run: float, high: float, aside: float) -> Callable:
	var end: Vector3 = place.call(run, high, aside)
	var lifts := bend(end).y - end.y
	if absf(lifts) < 0.1:
		return place
	return func(along: float, up: float, off: float) -> Vector3:
		var at: Vector3 = place.call(along, up, off)
		var wanted := at.y + lifts * clampf(along / run, 0.0, 1.0) * clampf(up / 0.6, 0.0, 1.0)
		var low := wanted - 0.5
		var most := wanted + 0.5
		for i in 12:
			var middle := (low + most) / 2.0
			if bend(Vector3(at.x, middle, at.z)).y < wanted:
				low = middle
			else:
				most = middle
		return Vector3(at.x, (low + most) / 2.0, at.z)


func _bent_way(at: Vector3, normal: Vector3) -> Vector3:
	return bender.way(at, normal) if bender != null else normal


## How light a piece is, and how old it looks: no two are the same.
func piece() -> Vector2:
	return Vector2(clampf(rng.randfn(0.5, 0.2), 0.0, 1.0), clampf(rng.randfn(hand.age, 0.07), 0.0, 1.0) if hand != null else rng.randf())


## The same of a wall.
func _whole(name: String) -> Vector2:
	if hand == null:
		return PLAIN
	if name.ends_with("limewash") or name.ends_with("clay") or name.ends_with("ochre"):
		return Vector2(hand.wash, hand.wash_age.y if name.begins_with("inside") else hand.wash_age.x)
	return Vector2(0.5, hand.age)


func surface(name: String) -> Surface:
	name = instead.get(name, name)
	if name == "outside/limewash" and hand != null and hand.lime == "ochre":
		name = "outside/ochre"
	if not surfaces.has(name):
		surfaces[name] = Surface.new()
	return surfaces[name]


## A flat face with its [param points] in order round it, that looks along [param normal]. [param along] is the way its texture goes, and [param from] where that begins. The [param normals] of its
## corners are as they are in the house, not on the plan.
func face(name: String, points: PackedVector3Array, normal: Vector3, along: Vector3, from := Vector3.ZERO, is_what := ALL, soot := 0.0, normals := PackedVector3Array(), own := PLAIN, laid := PackedVector2Array()) -> void:
	if own == PLAIN:
		own = _whole(name)
	var tile: float = TILES.get(name.get_file(), 1.0)
	var down := normal.cross(along)
	var bent := PackedVector3Array()
	for point in points:
		bent.append(bend(point))
	# Godot sees the side from which the corners go round clockwise.
	var turned := false
	for i in range(1, points.size() - 1):
		var across := (points[i] - points[0]).cross(points[i + 1] - points[0])
		if across.length_squared() > 1e-10:
			turned = across.dot(normal) > 0.0
			break
	if is_what & SEEN:
		var on := surface(name)
		var looks := _bent_way(points[0], normal) if normals.is_empty() else normal
		var corners := PackedInt32Array()
		for i in points.size():
			var at := points[i] - from
			corners.append(on.add(bent[i], normals[i] if not normals.is_empty() else looks, along, (Vector2(at.dot(along), at.dot(down)) if laid.is_empty() else laid[i]) / tile, soot, Vector2(own.x, ages.call(points[i])) if ages.is_valid() else own))
		for i in range(1, points.size() - 1):
			if _is_flat(bent[0], bent[i], bent[i + 1]):
				continue
			on.indices.append_array([corners[0], corners[i + 1], corners[i]] if turned else [corners[0], corners[i], corners[i + 1]])
	for i in range(1, points.size() - 1):
		if _is_flat(bent[0], bent[i], bent[i + 1]):
			continue
		var triangle := PackedVector3Array([bent[0], bent[i + 1], bent[i]] if turned else [bent[0], bent[i], bent[i + 1]])
		if is_what & SOLID:
			solid.append_array(triangle)
		if is_what & SHADES:
			shade.append_array(triangle)
			shade_of.append(name)


static func _is_flat(a: Vector3, b: Vector3, c: Vector3) -> bool:
	return (b - a).cross(c - a).length_squared() < 1e-9


## The numbers from [param from] to [param to] with those of [param also] between them, and no two farther apart than [param step].
static func lines(from: float, to: float, step: float, also: Array = []) -> PackedFloat32Array:
	var marks: Array[float] = [from, to]
	for one: float in also:
		if one > from + 0.02 and one < to - 0.02:
			marks.append(one)
	marks.sort()
	var all := PackedFloat32Array([from])
	for i in range(1, marks.size()):
		if marks[i] - marks[i - 1] < 0.015:
			continue
		var parts := maxi(1, ceili((marks[i] - marks[i - 1]) / step - 0.01))
		for part in range(1, parts + 1):
			all.append(lerpf(marks[i - 1], marks[i], float(part) / parts))
	return all


## An upright wall: from [param origin], which is at height 0, along [param along] from s [param span].x to .y, up from [param foot] to what [param top] says of s, and with
## [param holes] in it, each (s, height) with its size. [param relief] says of (s, height) how far it bulges there, how dirty it is and how sooty: a Vector3. Its corners are at [param also] and
## [param also_up] too.
func wall(name: String, origin: Vector3, along: Vector3, normal: Vector3, span: Vector2, foot: float, top: Callable, holes: Array[Rect2] = [], also: Array = [], step := 0.5, is_what := ALL, soot := 0.0,
		relief := Callable(), also_up: Array = []) -> void:
	var s_marks := []
	var y_marks := []
	if bender != null and bender.levels.y > 0.0:
		y_marks.append_array([bender.levels.x, bender.levels.y])
	for hole in holes:
		s_marks.append_array([hole.position.x, hole.end.x])
		y_marks.append_array([hole.position.y, hole.end.y])
	if is_what & ~SEEN:
		_wall_shapes(span, foot, top, holes, s_marks + (also if not relief.is_valid() else []), y_marks, step, func(shape: Array[Vector2]) -> void:
			var points := PackedVector3Array()
			for at in shape:
				points.append(origin + along * at.x + Vector3.UP * at.y)
			face(name, points, normal, along, origin, is_what & ~SEEN, soot))
	if not is_what & SEEN:
		return
	var on := surface(name)
	var tile: float = TILES.get(name.get_file(), 1.0)
	var own := _whole(name)
	var known: Dictionary[Vector2, int] = {}
	var turned := along.cross(Vector3.UP).dot(normal) > 0.0
	var place := func(at: Vector2) -> Vector3:
		return bend(origin + along * at.x + Vector3.UP * at.y + normal * ((relief.call(at) as Vector3).x if relief.is_valid() else 0.0))
	var corner := func(at: Vector2) -> int:
		var key := at.snappedf(0.001)
		if not known.has(key):
			var here: Vector3 = place.call(at)
			const NEAR := 0.05
			var looks: Vector3 = ((place.call(at + Vector2(NEAR, 0.0)) - here) as Vector3).cross(place.call(at + Vector2(0.0, NEAR)) - here).normalized()
			var is_so: Vector3 = relief.call(at) if relief.is_valid() else Vector3.ZERO
			known[key] = on.add(here, looks if looks.dot(normal) > 0.0 else -looks, along, Vector2(at.x, -at.y) / tile, maxf(soot, is_so.z), own, is_so.y)
		return known[key]
	_wall_shapes(span, foot, top, holes, s_marks + also, y_marks + also_up, minf(step, 0.34) if relief.is_valid() else step, func(shape: Array[Vector2]) -> void:
		var corners := PackedInt32Array()
		for at in shape:
			corners.append(corner.call(at))
		for i in range(1, corners.size() - 1):
			if not _is_flat(on.vertices[corners[0]], on.vertices[corners[i]], on.vertices[corners[i + 1]]):
				on.indices.append_array([corners[0], corners[i + 1], corners[i]] if turned else [corners[0], corners[i], corners[i + 1]]))


## Calls [param does] with each piece of a wall, in (s, height).
func _wall_shapes(span: Vector2, foot: float, top: Callable, holes: Array[Rect2], s_marks: Array, y_marks: Array, step: float, does: Callable) -> void:
	var columns := lines(span.x, span.y, step, s_marks)
	var tops := PackedFloat32Array()
	var highest := foot
	for s in columns:
		tops.append(top.call(s))
		highest = maxf(highest, tops[-1])
	var rows := lines(foot, highest, step, y_marks)
	for i in columns.size() - 1:
		var a := columns[i]
		var b := columns[i + 1]
		for j in rows.size() - 1:
			var middle := Vector2((a + b) / 2.0, (rows[j] + rows[j + 1]) / 2.0)
			if holes.any(func(hole: Rect2) -> bool: return hole.has_point(middle)):
				continue
			var shape := _under([Vector2(a, rows[j]), Vector2(b, rows[j]), Vector2(b, rows[j + 1]), Vector2(a, rows[j + 1])], Vector2(a, tops[i]), Vector2(b, tops[i + 1]))
			if shape.size() >= 3:
				does.call(shape)


## The part of [param shape] that lies under the line from [param a] to [param b].
static func _under(shape: Array[Vector2], a: Vector2, b: Vector2) -> Array[Vector2]:
	var left: Array[Vector2] = []
	for i in shape.size():
		var here := shape[i]
		var next := shape[(i + 1) % shape.size()]
		var here_under := lerpf(a.y, b.y, (here.x - a.x) / (b.x - a.x)) - here.y
		var next_under := lerpf(a.y, b.y, (next.x - a.x) / (b.x - a.x)) - next.y
		if here_under >= -1e-5:
			left.append(here)
		if here_under * next_under < -1e-9:
			left.append(here.lerp(next, here_under / (here_under - next_under)))
	return left


## A floor, a ceiling or a roof: over the squares between [param xs] and [param zs] but where [param leaves_out] says so of their middle, as high as [param height] says of (x, z). It is seen
## from above, or with [param up] false from below.
func sheet(name: String, xs: PackedFloat32Array, zs: PackedFloat32Array, height: Callable, up: bool, leaves_out := Callable(), is_what := ALL, along := Vector3.RIGHT, lay := Callable()) -> void:
	var points: Array[PackedVector3Array] = []
	var normals: Array[PackedVector3Array] = []
	var way := 1.0 if up else -1.0
	for x in xs:
		points.append(PackedVector3Array())
		normals.append(PackedVector3Array())
		for z in zs:
			points[-1].append(Vector3(x, height.call(Vector2(x, z)), z))
			var lean := Vector2(height.call(Vector2(x + 0.06, z)) - height.call(Vector2(x - 0.06, z)), height.call(Vector2(x, z + 0.06)) - height.call(Vector2(x, z - 0.06))) / 0.12
			if not lean.is_finite():
				lean = Vector2.ZERO
			normals[-1].append(_bent_way(points[-1][-1], Vector3(-lean.x, 1.0, -lean.y).normalized() * way) if is_what & SEEN and points[-1][-1].is_finite() else Vector3.UP * way)
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			var middle := Vector2((xs[i] + xs[i + 1]) / 2.0, (zs[j] + zs[j + 1]) / 2.0)
			if leaves_out.is_valid() and leaves_out.call(middle):
				continue
			var corners: Array[Vector2i] = [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]
			# Cut along the corners between which it goes as the middle does, or a valley has teeth.
			var is_at: float = height.call(middle)
			var one := absf((points[i][j].y + points[i + 1][j + 1].y) / 2.0 - is_at)
			var other := absf((points[i + 1][j].y + points[i][j + 1].y) / 2.0 - is_at)
			var turn := 1 if other < one - 1e-4 else 0
			for half in [[0, 1, 2], [0, 2, 3]]:
				var three := PackedVector3Array()
				var threes := PackedVector3Array()
				for corner: int in half:
					var at := corners[(corner + turn) % 4]
					three.append(points[at.x][at.y])
					threes.append(normals[at.x][at.y])
				_slope(name, three, threes, Vector3.UP * way, along, is_what, lay.call(middle, three) if lay.is_valid() else PackedVector2Array())


func _slope(name: String, points: PackedVector3Array, normals: PackedVector3Array, looks: Vector3, along: Vector3, is_what: int, laid: PackedVector2Array) -> void:
	# Measured on the slope, so that nothing is drawn out on a steep one.
	var normal := (points[1] - points[0]).cross(points[2] - points[0]).normalized()
	if normal.dot(looks) < 0.0:
		normal = -normal
	face(name, points, normal, (along - normal * along.dot(normal)).normalized(), Vector3.ZERO, is_what, 0.0, normals, PLAIN, laid)


# -- Pieces ---------------------------------------------------------------------

## A timber along [param path], the middle of it, [param wide] across and [param deep] along [param out], the way its face looks. Somebody hewed it out of a tree: it is nowhere quite as wide, its edges
## are where the round of the trunk left them, and with [param bow] it bends as it grew.
func timber(name: String, path: PackedVector3Array, wide: float, deep: float, out: Vector3, soot := 0.0, is_what := SEEN, bow := 1.0, gaps: Array[Vector2] = []) -> void:
	if name.ends_with("/timber"):
		timbers.append({"path": path, "wide": wide, "deep": deep, "out": out, "gaps": gaps})
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i].distance_to(path[i - 1])
	var points := PackedVector3Array([path[0]])
	for i in range(1, path.size()):
		var parts := maxi(1, roundi(path[i].distance_to(path[i - 1]) / 0.42))
		for part in range(1, parts + 1):
			points.append(path[i - 1].lerp(path[i], float(part) / parts))
	var steps: Dictionary[int, Vector3] = {}
	if name.begins_with("outside/"):
		steps = _steps_of(points, out)
	var cuts := _cuts_of(points, gaps, steps)
	if hand != null:
		bow *= hand.bow
	var tile: float = TILES[name.get_file()]
	var small := minf(wide, deep)
	# Sawn wood has sharper edges than what was hewn.
	var round := clampf(hand.bow, 0.45, 1.15) if hand != null else 1.0
	var aside := (path[-1] - path[0]).cross(out).normalized()
	var bends := Vector3(rng.randf_range(-1.0, 1.0) * 0.016, rng.randf_range(-1.0, 1.0) * 0.007, rng.randf_range(-1.0, 1.0) * 0.005) * minf(length, 4.0) * bow
	var narrows := rng.randf_range(-0.07, 0.07)
	var wanes := PackedFloat32Array()
	for i in 4:
		wanes.append(rng.randf_range(0.13, 0.36) * round)
	var own := piece()
	var starts := Vector2(rng.randf(), rng.randf())
	# Where its middle is in the house; the rest goes by that, so it stays as thick as it is.
	var middles := PackedVector3Array()
	var outs := PackedVector3Array()
	var gone := 0.0
	var shares := PackedFloat32Array()
	for i in points.size():
		if i > 0:
			gone += points[i].distance_to(points[i - 1])
		var t := gone / maxf(length, 0.001)
		shares.append(t)
		var at := points[i] + aside * (bends.x * sin(PI * t) + bends.y * sin(TAU * t)) + out * bends.z * sin(PI * t)
		# At a step only its depth is that of the wall there: along the wall it goes on as it did.
		middles.append(bend(at) if not steps.has(i) else bend(at) + steps[i])
		outs.append(bender.along(at, out) if bender != null else out)
	var on := surface(name)
	var before := PackedInt32Array()
	var ring := PackedVector3Array()
	for i in points.size():
		# Whether it is there before this place and after it.
		var is_before := i > 0 and not _is_in_gap(gaps, (shares[i - 1] + shares[i]) / 2.0 * length)
		var is_after := i < points.size() - 1 and not _is_in_gap(gaps, (shares[i] + shares[i + 1]) / 2.0 * length)
		var dice := rng.state
		var way := (middles[mini(i + 1, points.size() - 1)] - middles[maxi(i - 1, 0)]).normalized()
		var side := way.cross(outs[i]).normalized()
		var ahead := side.cross(way).normalized()
		var w := wide * (1.0 + narrows * (shares[i] * 2.0 - 1.0)) * rng.randf_range(0.955, 1.045) / 2.0
		var d := deep * rng.randf_range(0.97, 1.03) / 2.0
		ring = PackedVector3Array()
		var ways := PackedVector3Array()
		for corner in 4:
			var x: float = [-1.0, 1.0, 1.0, -1.0][corner]
			var y: float = [-1.0, -1.0, 1.0, 1.0][corner]
			var wane := small * clampf(wanes[corner] + rng.randf_range(-0.07, 0.07) * round, 0.06, 0.42)
			var first := side * x * (w - wane) + ahead * y * d
			var second := side * x * w + ahead * y * (d - wane)
			# Round the corners in one direction.
			for one: Vector3 in ([second, first] if x * y > 0.0 else [first, second]):
				ring.append(middles[i] + one)
				ways.append((side * x * (0.42 if one == first else 1.0) + ahead * y * (1.0 if one == first else 0.42)).normalized())
		var here := PackedInt32Array()
		var around := 0.0
		# Dirty where it goes into another.
		var dirt := 0.55 if is_before != is_after else 0.0
		for corner in 9 if is_before or is_after else 0:
			var k := corner % 8
			here.append(on.add(ring[k], ways[k], way.cross(ways[k]).normalized(), starts + Vector2(around, shares[i] * length) / tile, soot, own, dirt))
			around += ring[k].distance_to(ring[(k + 1) % 8])
		for corner in 8 if is_before else 0:
			_two(on, [before[corner], before[corner + 1], here[corner + 1], here[corner]], ways[corner] + ways[(corner + 1) % 8])
		if steps.has(i) or cuts.has(i):
			# The dice fall for the rest of the house as if it were not there.
			rng.state = dice
		if is_before != is_after:
			var end := way * (-1.0 if is_after else 1.0)
			var corners := PackedInt32Array()
			for k in 8:
				var at := ring[k] - middles[i]
				corners.append(on.add(ring[k], end, side, starts + Vector2(at.dot(side), at.dot(ahead)) / tile, soot, own, 0.3))
			for k in range(1, 7):
				_three(on, corners[0], corners[k], corners[k + 1], end)
		before = here
	if is_what & ~SEEN:
		var a := path[0]
		var b := path[-1]
		var way := (b - a).normalized()
		_block((a + b) / 2.0, Basis(way.cross(out).normalized(), way, out.normalized()), Vector3(wide, a.distance_to(b), deep), name, is_what & ~SEEN)


## Where a timber along [param points] goes past the floor that was put on the old walls, the wall behind it comes forward or goes back over a few centimetres, and a timber that is straight from one of
## its points to the next would be in the plaster there (#517). Puts a point where that begins and one where it ends into [param points], if need be, and says of each by its number how far it is aside
## of the wall, so that it stays where the straight one was.
func _steps_of(points: PackedVector3Array, out: Vector3) -> Dictionary[int, Vector3]:
	var steps: Dictionary[int, Vector3] = {}
	if bender == null or bender.levels.y <= 0.0:
		return steps
	const LEAST := 0.02
	var is_up := points[-1].y > points[0].y
	var found: Array[Array] = []
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		for level: float in [bender.levels.x, bender.levels.y] if is_up else [bender.levels.y, bender.levels.x]:
			if (a.y - level) * (b.y - level) >= 0.0:
				continue
			var share := (level - a.y) / (b.y - a.y)
			var at := a.lerp(b, share)
			var off := bend(a).lerp(bend(b), share) - bend(at)
			found.append([i, at, off - out * off.dot(out), absf(off.dot(out))])
	if not found.any(func(one: Array) -> bool: return one[3] > LEAST):
		return steps
	for one in found:
		var i: int = one[0] + steps.size()
		points.insert(i, one[1])
		steps[i] = one[2]
	return steps


## Puts a point into [param points] where each of [param gaps] begins and ends, and says which those are; [param steps] goes on being of the same points as before.
static func _cuts_of(points: PackedVector3Array, gaps: Array[Vector2], steps: Dictionary[int, Vector3]) -> Dictionary[int, bool]:
	var cuts: Dictionary[int, bool] = {}
	for gap in gaps:
		for end: float in [gap.x, gap.y]:
			var gone := 0.0
			for i in range(1, points.size()):
				var long := points[i].distance_to(points[i - 1])
				if end > gone + 0.001 and end < gone + long - 0.001:
					points.insert(i, points[i - 1].lerp(points[i], (end - gone) / long))
					for of: Dictionary in [steps, cuts]:
						var later := of.keys().filter(func(k: int) -> bool: return k >= i)
						later.reverse()
						for k: int in later:
							of[k + 1] = of[k]
							of.erase(k)
					cuts[i] = true
					break
				gone += long
	return cuts


## Whether [param at], in metres along a timber, is in one of its [param gaps].
static func _is_in_gap(gaps: Array[Vector2], at: float) -> bool:
	return gaps.any(func(gap: Vector2) -> bool: return at > gap.x and at < gap.y)


func _two(on: Surface, four: Array, normal: Vector3) -> void:
	_three(on, four[0], four[1], four[2], normal)
	_three(on, four[0], four[2], four[3], normal)


## A triangle that is seen from where [param normal] looks.
func _three(on: Surface, a: int, b: int, c: int, normal: Vector3) -> void:
	var across := (on.vertices[b] - on.vertices[a]).cross(on.vertices[c] - on.vertices[a])
	if across.length_squared() < 1e-12:
		return
	on.indices.append_array([a, c, b] if across.dot(normal) > 0.0 else [a, b, c])


## What is solid of a box, or keeps the light out.
func _block(middle: Vector3, basis: Basis, size: Vector3, name: String, is_what: int) -> void:
	for axis in 3:
		for way: float in [-1.0, 1.0]:
			var u := basis[(axis + 1) % 3] * size[(axis + 1) % 3] / 2.0
			var v := basis[(axis + 2) % 3] * size[(axis + 2) % 3] / 2.0
			var at := middle + basis[axis] * way * size[axis] / 2.0
			face(name, PackedVector3Array([at - u - v, at + u - v, at + u + v, at - u + v]), basis[axis] * way, basis[(axis + 1) % 3], at, is_what)


## A sawed or a cut piece round [param middle], its [param size] along the ways of [param basis]: a board, a slab, a bar. Its corners are not quite where they should be and its edges are worn. Its texture
## goes along the longest side, or with [param grain] along that way of the basis. Along the y of its basis it is in [param parts], so that it bends with a wall that bows (HouseBend.parts).
func box(name: String, middle: Vector3, basis: Basis, size: Vector3, is_what := ALL, soot := 0.0, grain := -1, own := Vector2.INF, parts := 1) -> void:
	if is_what & ~SEEN:
		_block(middle, basis, size, name, is_what & ~SEEN)
	if not is_what & SEEN:
		return
	var on := surface(name)
	var kind := name.get_file()
	var tile: float = TILES[kind]
	var is_board := kind in ["boards", "paint"]
	var half := size / 2.0
	var small := minf(size.x, minf(size.y, size.z))
	var worn := clampf(small * 0.3 * wear, 0.002, 0.03 * wear)
	if own == Vector2.INF:
		own = piece()
	var along := grain if grain >= 0 else (size.max_axis_index() as int)
	var starts := Vector2(rng.randf(), rng.randf())
	var board := rng.randi() % 12
	var offs := PackedVector3Array()
	for i in 8:
		offs.append(Vector3(rng.randf_range(-1.0, 1.0) * minf(half.x * 0.05, 0.012), rng.randf_range(-1.0, 1.0) * minf(half.y * 0.05, 0.012), rng.randf_range(-1.0, 1.0) * minf(half.z * 0.05, 0.012)))
	var found: Dictionary[Vector4i, int] = {}
	# The corner of the box at (x, y, z), each -1 or 1 but y, which goes from -parts to parts, as the face across [axis] has it.
	var corner := func(axis: int, sides: Vector3i) -> int:
		var key := Vector4i(axis, sides.x, sides.y, sides.z)
		if not found.has(key):
			var below := (sides.x + 1) / 2 + (sides.z + 1) * 2
			var up := float(sides.y) / parts
			var place := offs[below].lerp(offs[below + 2], (up + 1.0) / 2.0)
			var ways := Vector3(sides.x, up, sides.z)
			for k in 3:
				place[k] += ways[k] * (half[k] - (worn if k != axis else 0.0))
			var u := along if along != axis else (axis + 1) % 3
			var v := 3 - axis - u
			var uv := Vector2(place[u], place[v]) / tile + starts
			if is_board:
				uv.y = (FIRST_BOARD + board + 0.05 + 0.9 * (place[v] / size[v] + 0.5)) / BOARDS_ACROSS
			var looks := basis[axis] * signf(sides[axis])
			found[key] = on.add(bend(middle + basis * place), looks if parts == 1 else _bent_way(middle + basis * place, looks), basis[u], uv, soot, own, 0.0)
		return found[key]
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for way: int in [-1, 1]:
			for part in parts if axis != 1 else 1:
				var four := []
				for one: Array in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
					var sides := Vector3i()
					sides[axis] = way
					sides[u] = one[0]
					sides[v] = one[1]
					sides.y = sides.y * parts if axis == 1 else 2 * part - parts + 1 + sides.y
					four.append(corner.call(axis, sides))
				_two(on, four, basis[axis] * way)
			# The edge between this face and the next, and the corner of three.
			for other: int in [-1, 1]:
				for part in parts if v == 1 else 1:
					var a := Vector3i()
					a[axis] = way
					a[u] = other
					a.y *= parts
					var b := a
					a[v] = -1 if v != 1 else 2 * part - parts
					b[v] = 1 if v != 1 else 2 * part - parts + 2
					_two(on, [corner.call(axis, a), corner.call(axis, b), corner.call(u, b), corner.call(u, a)], basis[axis] * way + basis[u] * other)
					if axis == 0:
						for one: Vector3i in [a, b]:
							_three(on, corner.call(0, one), corner.call(1, one), corner.call(2, one), basis * Vector3(one.x, signi(one.y), one.z))


## A stone, or anything that was never flat, round [param middle]: its edges are as [param round] as that many metres, and it is [param rough] by so many.
func lump(name: String, middle: Vector3, basis: Basis, size: Vector3, round := 0.05, rough := 0.012, is_what := ALL, soot := 0.0, every := 0.3) -> void:
	if is_what & ~SEEN:
		_block(middle, basis, size, name, is_what & ~SEEN)
	if not is_what & SEEN:
		return
	var on := surface(name)
	var tile: float = TILES[name.get_file()]
	var half := size / 2.0
	round = minf(round, minf(half.x, minf(half.y, half.z)) * 0.95)
	var inner := half - Vector3.ONE * round
	var own := piece()
	var starts := Vector2(rng.randf(), rng.randf())
	var from := Vector3(rng.randf(), rng.randf(), rng.randf()) * 90.0
	var marks: Array[PackedFloat32Array] = []
	for axis in 3:
		var row := PackedFloat32Array([-half[axis]])
		row.append_array(lines(-inner[axis], inner[axis], every))
		row.append(half[axis])
		marks.append(row)
	var place := func(at: Vector3) -> Vector3:
		var core := at.clamp(-inner, inner)
		var way := (at - core).normalized()
		return core + way * (round + rough * _noise.get_noise_3dv(from + at * 5.0) + rough * 1.6 * _noise.get_noise_3dv(from + at * 1.7))
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for way: float in [-1.0, 1.0]:
			var rows: Array[PackedInt32Array] = []
			for a in marks[u]:
				rows.append(PackedInt32Array())
				for b in marks[v]:
					var at := Vector3()
					at[axis] = way * half[axis]
					at[u] = a
					at[v] = b
					var there: Vector3 = place.call(at)
					var normal := (at - at.clamp(-inner, inner)).normalized()
					normal = (normal + 0.5 * rough / 0.012 * Vector3(_noise.get_noise_3dv(from + at * 5.0 + Vector3(9, 0, 0)), _noise.get_noise_3dv(from + at * 5.0 + Vector3(0, 9, 0)), _noise.get_noise_3dv(from + at * 5.0 + Vector3(0, 0, 9))) * 0.4).normalized()
					rows[-1].append(on.add(bend(middle + basis * there), (basis * normal).normalized(), basis[u], starts + Vector2(there[u], there[v]) / tile, soot, own, 0.0))
			for i in rows.size() - 1:
				for j in rows[i].size() - 1:
					_two(on, [rows[i][j], rows[i + 1][j], rows[i + 1][j + 1], rows[i][j + 1]], basis[axis] * way)


## What was turned round: from [param foot] up along [param up], with [param profile] of (radius, height), and [param count] sides. It has no end but where its profile comes to 0.
func lathe(name: String, foot: Vector3, profile: Array[Vector2], count := 12, up := Vector3.UP, soot := 0.0) -> void:
	var on := surface(name)
	var tile: float = TILES[name.get_file()]
	var own := piece()
	var starts := Vector2(rng.randf(), rng.randf())
	var aside := up.cross(Vector3.BACK if absf(up.z) < 0.7 else Vector3.RIGHT).normalized()
	var ahead := aside.cross(up)
	var rows: Array[PackedInt32Array] = []
	var gone := 0.0
	for i in profile.size():
		if i > 0:
			gone += profile[i].distance_to(profile[i - 1])
		var way := profile[mini(i + 1, profile.size() - 1)] - profile[maxi(i - 1, 0)]
		var row := PackedInt32Array()
		for k in count + 1:
			var turn := TAU * k / count
			var out := aside * cos(turn) + ahead * sin(turn)
			var at := foot + out * profile[i].x + up * profile[i].y
			row.append(on.add(bend(at), _bent_way(at, (out * way.y - up * way.x).normalized()), up, starts + Vector2(gone, turn * maxf(profile[i].x, 0.05)) / tile, soot, own))
		rows.append(row)
	for i in rows.size() - 1:
		for k in count:
			var turn := TAU * (k + 0.5) / count
			var way := profile[i + 1] - profile[i]
			_two(on, [rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k]], (aside * cos(turn) + ahead * sin(turn)) * way.y - up * way.x)


## Words that are cut in something, with capitals of [param high] metres, at [param lies]: in the middle of them, and seen from its z. They are of the letters of [CutWords], and of what one sees of the wood in them: so the
## room lights them as it does what they are cut in, by day and by its fire, which a Label3D isn't.
func letters(name: String, text: String, lies: Transform3D, high: float, soot := 0.0) -> void:
	var drawn := TextMesh.new()
	drawn.font = SignTree._letters()
	drawn.font_size = SignTree.DRAWN
	drawn.pixel_size = high / (SignTree.DRAWN * SignTree.CAPITAL)
	drawn.curve_step = 3.0
	drawn.depth = 0.0
	drawn.text = text
	var arrays := drawn.get_mesh_arrays()
	var on := surface(name)
	var tile: float = TILES.get(name.get_file(), 1.0)
	var of_them := PackedInt32Array()
	for point: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		of_them.append(on.add(lies * point, lies.basis.z, lies.basis.x, Vector2(point.x, -point.y) / tile, soot))
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		on.indices.append(of_them[i])



## The stones of a wall or a floor, each laid by itself: [param stones] are their outlines (HouseStones), [param place] says where on the plan a point of those is, and they come [param high] out of it along
## [param normal]. With [param flat] they are worn flat, as a floor is. [param soot] says of a place on the plan how black it is there.
func stones(name: String, laid: Array[PackedVector2Array], place: Callable, normal: Vector3, along: Vector3, high: float, flat := false, soot := Callable()) -> void:
	var on := surface(name)
	var tile: float = TILES[name.get_file()]
	for stone in laid:
		var middle := Vector2.ZERO
		for point in stone:
			middle += point / stone.size()
		var own := piece()
		var starts := Vector2(rng.randf(), rng.randf())
		var turn := rng.randf() * TAU
		var tilts := Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * (0.01 if flat else 0.1)
		var far := 0.0
		for point in stone:
			far += point.distance_to(middle) / stone.size()
		# So far in from its edge it is up.
		var shares := [1.0, clampf(1.0 - 0.018 / far, 0.6, 0.95)] if flat else [1.0, clampf(1.0 - 0.035 / far, 0.5, 0.86)]
		var up := high * (rng.randf_range(0.8, 1.1) if flat else rng.randf_range(0.6, 1.25) * clampf(far / 0.13, 0.6, 1.25))
		var looks := _bent_way(place.call(middle), normal)
		var rings: Array[PackedInt32Array] = []
		for ring in 2:
			var row := PackedInt32Array()
			for point in stone:
				var at: Vector2 = middle + (point - middle) * shares[ring]
				var there: Vector3 = place.call(at)
				var out := ((place.call(point) as Vector3) - (place.call(middle) as Vector3)).normalized()
				var lift := 0.0 if ring == 0 else maxf(up * (1.0 + _noise.get_noise_2dv(at * 7.0) * (0.1 if flat else 0.5)) + tilts.dot(at - middle), 0.004)
				var way := (looks * (0.55 if ring == 0 else 1.0) + out * ((0.6 if flat else 0.9) if ring == 0 else (0.08 if flat else 0.42))).normalized()
				var uv := starts + (at - middle).rotated(turn) / tile
				row.append(on.add(bend(there + normal * lift), way, along.rotated(normal, turn), uv, soot.call(there) if soot.is_valid() else 0.0, own, 1.0 if ring == 0 else 0.12))
			rings.append(row)
		var top: Vector3 = place.call(middle)
		var centre := on.add(bend(top + normal * up * (1.0 if flat else 1.12)), looks, along.rotated(normal, turn), starts, soot.call(top) if soot.is_valid() else 0.0, own, 0.0)
		for i in stone.size():
			var next := (i + 1) % stone.size()
			_two(on, [rings[0][i], rings[0][next], rings[1][next], rings[1][i]], looks)
			_three(on, rings[1][i], rings[1][next], centre, looks)


## A floor of boards over [param rect] but for [param cut], at a height of [param y]: along x, or z if not [param is_x]. No two are as wide, they end where the wood did, and they are hollow or round from
## a life of drying.
func boards(name: String, rect: Rect2, y: float, cut: Rect2, is_x: bool) -> void:
	var on := surface(name)
	var turned := func(at: Rect2) -> Rect2: return at if is_x else Rect2(at.position.y, at.position.x, at.size.y, at.size.x)
	var whole: Rect2 = turned.call(rect)
	var well: Rect2 = turned.call(cut)
	var marks: Array[float] = [whole.position.y]
	var across := whole.position.y
	while across < whole.end.y - 0.001:
		var wide := rng.randf_range(0.19, 0.34)
		var next := across + wide
		for edge: float in [well.position.y, well.end.y, whole.end.y] if cut.has_area() else [whole.end.y]:
			if edge > across + 0.01 and next > edge - 0.13:
				next = edge
				break
		across = minf(next, whole.end.y)
		marks.append(across)
	for row in marks.size() - 1:
		var from := marks[row]
		var to := marks[row + 1]
		var spans: Array[Vector2] = [Vector2(whole.position.x, whole.end.x)]
		if cut.has_area() and (from + to) / 2.0 > well.position.y and (from + to) / 2.0 < well.end.y:
			spans = [Vector2(whole.position.x, well.position.x), Vector2(well.end.x, whole.end.x)]
		for span in spans:
			var s := span.x
			while s < span.y - 0.01:
				var end := s + rng.randf_range(1.7, 4.2)
				if end > span.y - 0.6:
					end = span.y
				_board(on, Vector2(s, end), Vector2(from, to), y, is_x)
				s = end


func _board(on: Surface, long: Vector2, across: Vector2, y: float, is_x: bool) -> void:
	var own := piece()
	var board := rng.randi() % 12
	var starts := rng.randf()
	var lift := rng.randf_range(-0.004, 0.003)
	var hollow := rng.randf_range(-0.005, 0.005)
	var tips := rng.randf_range(-0.004, 0.004)
	var gap := rng.randf_range(0.0025, 0.006)
	# Across it: where, how high, which way it looks and how dirty it is.
	var profile := [[0.0, -0.016, -0.8, 1.0], [0.0, -0.005, -0.7, 0.7], [0.09, 0.0, -0.08, 0.1], [0.5, hollow, 0.0, 0.0], [0.91, 0.0, 0.08, 0.1], [1.0, -0.005, 0.7, 0.7], [1.0, -0.016, 0.8, 1.0]]
	var rows := lines(long.x + 0.002, long.y - 0.002, 0.55)
	var aside := Vector3.BACK if is_x else Vector3.RIGHT
	var ahead := Vector3.RIGHT if is_x else Vector3.BACK
	var before := PackedInt32Array()
	for i in rows.size():
		var here := PackedInt32Array()
		var is_end := i in [0, rows.size() - 1]
		for one: Array in profile:
			var at: Vector3 = ahead * rows[i] + aside * lerpf(across.x + gap, across.y - gap, one[0]) + Vector3.UP * (y + lift + one[1] + tips * (one[0] - 0.5) - (0.003 if is_end else 0.0))
			var uv := Vector2(starts + rows[i] / float(TILES.boards), (FIRST_BOARD + board + 0.05 + 0.9 * one[0]) / BOARDS_ACROSS)
			here.append(on.add(bend(at), _bent_way(at, (Vector3.UP + aside * one[2]).normalized()), ahead, uv, 0.0, own, maxf(one[3], 0.6 if is_end else 0.0)))
		for k in profile.size() - 1 if i > 0 else 0:
			_two(on, [before[k], before[k + 1], here[k + 1], here[k]], Vector3.UP + aside * (profile[k][2] + profile[k + 1][2]))
		before = here


## Boards over a wall, each a little over the one below it, from [param foot] up to what [param top] says of s and round [param holes]; as [method wall] has it.
func clad(name: String, origin: Vector3, along: Vector3, out: Vector3, span: Vector2, foot: float, top: Callable, holes: Array[Rect2] = []) -> void:
	var highest := foot
	for s in lines(span.x, span.y, 0.5):
		highest = maxf(highest, top.call(s))
	var y := foot
	while y < highest - 0.02:
		var high := rng.randf_range(0.17, 0.27)
		var s := span.x
		var beside := holes.filter(func(hole: Rect2) -> bool: return hole.position.y < y + high and hole.end.y > y and hole.end.x > span.x and hole.position.x < span.y)
		beside.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.x < b.position.x)
		for hole: Rect2 in beside + [Rect2(span.y, y, 1.0, high)]:
			_clad_row(name, origin, along, out, Vector2(s, hole.position.x), y, high, top)
			# What is left of the row under it and over it.
			if hole.position.x < span.y - 0.01:
				for part: Vector2 in [Vector2(y, hole.position.y), Vector2(hole.end.y, y + high)]:
					if part.y - part.x > 0.03:
						_clad_row(name, origin, along, out, Vector2(hole.position.x, hole.end.x), part.x, part.y - part.x, top)
			s = hole.end.x
		y += high


func _clad_row(name: String, origin: Vector3, along: Vector3, out: Vector3, span: Vector2, y: float, high: float, top: Callable) -> void:
	var on := surface(name)
	var s := span.x
	while s < span.y - 0.02:
		var end := s + rng.randf_range(1.5, 3.6)
		if end > span.y - 0.5:
			end = span.y
		var own := piece()
		if rng.randf() < 0.08:
			# Somebody nailed a new one there.
			own.y = maxf(own.y - 0.45, 0.0)
		var board := rng.randi() % 12
		var starts := rng.randf()
		var tips := rng.randf_range(-0.012, 0.012)
		var curls := rng.randf_range(-0.004, 0.01)
		# Up it, how far out, how much it looks up and how dirty it is.
		var profile := [[0.0, 0.008, -1.4, 1.0], [0.0, 0.036 + curls, -0.5, 0.55], [0.1, 0.038 + curls, 0.1, 0.1], [0.75, 0.022, 0.12, 0.15], [1.06, 0.012, 0.12, 0.8]]
		var before := PackedInt32Array()
		var columns := lines(s + 0.002, end - 0.002, 0.5)
		for i in columns.size():
			var here := PackedInt32Array()
			var is_end := i in [0, columns.size() - 1]
			var over: float = top.call(columns[i])
			for one: Array in profile:
				var up := minf(y + high * one[0] + tips * (float(i) / maxi(columns.size() - 1, 1) - 0.5), over)
				var at: Vector3 = origin + along * columns[i] + Vector3.UP * up + out * (one[1] - (0.004 if is_end else 0.0))
				var uv := Vector2(starts + columns[i] / float(TILES.boards), (FIRST_BOARD + board + 0.05 + 0.85 * one[0]) / BOARDS_ACROSS)
				here.append(on.add(bend(at), _bent_way(at, (out + Vector3.UP * one[2]).normalized()), along, uv, 0.0, own, maxf(one[3], 0.6 if is_end else 0.0)))
			for k in profile.size() - 1 if i > 0 else 0:
				_two(on, [before[k], before[k + 1], here[k + 1], here[k]], out + Vector3.UP * (profile[k][2] + profile[k + 1][2]) / 2.0)
			before = here
		s = end
