extends RefCounted
## The thatch of a house (#492; docs/design/houses.md, "The roof"): one roof, or all that join each other as one. Its outside is a map of heights over the ground that it covers, the highest
## of its parts at each place, so where an addition meets the old house it closes by itself; and it is nowhere lower than what the rooms under it need, so no thatch is in a room.

const HousePlan := preload("res://tools/houses/house_plan.gd")
const HouseSkin := preload("res://tools/houses/house_skin.gd")
## How thick it is, straight up, and so far its underside is over the slope that the rooms' ceilings have.
const THICK := 0.44
const CLEAR := 0.2
## How far it hangs over the low walls, and over the ends.
const EAVES := 0.55
const VERGE := 0.38
## How far the middle of the ridge has come down, of the oldest part and of what was added.
const SAGS := 0.42
const SAGS_NEW := 0.1
## And how far the ridge of the oldest part has come down at its free end, and its eaves there: a corner always gives way first.
const GIVES_WAY := 0.3
## How far it is lifted over a window under it.
const EYEBROW := 0.42
## The straw on the ridge: how far down it comes on each side, how deep its points are and how far apart, and how thick it is.
const CAP := 0.6
const CAP_POINTS := 0.13
const CAP_EVERY := 0.62
const CAP_THICK := 0.09


## A part of it: over which ground, and how high there.
class Part:
	var ground := Rect2()  # That it covers, with what hangs over.
	var reach := Rect2()  # That and as far as it goes on under another part.
	var ridge := "x"
	var slope: Callable  # (Vector2) -> the height of the rooms' slope.
	var half := 0.0  # From under the ridge to the inside of the low wall.
	var middle := 0.0
	var ends := Vector2.ZERO  # Of its ridge.
	var pitch := 1.0
	var sags := 0.0
	var gives_way := 0  # -1 or 1: at the start or the end of its ridge.
	var gives_side := 1.0  # And on which side of it.
	var age := 0.5  # How old its reed looks (HouseHand).
	var points := 1.0  # How far the points of the straw on its ridge come down against the usual.
	var brows := PackedFloat32Array()  # Where along it, and on which side (-1 or 1): two numbers each.

	func along(at: Vector2) -> float:
		return at.x if ridge == "x" else at.y

	func across(at: Vector2) -> float:
		return (at.y if ridge == "x" else at.x) - middle


var parts: Array[Part] = []
var thick := THICK
## The insides of the walls under it: there it has no underside. The rooms' ceiling there: (Vector2) -> height.
var walls: Array[Rect2] = []
var ceiling := Callable()
var noise := FastNoiseLite.new()


func _init(seed_number: int) -> void:
	noise.seed = seed_number
	noise.frequency = 0.45
	noise.fractal_octaves = 2


## The roof over [param block] and all that joins it.
static func over(plan: HousePlan, block: HousePlan.Block, seed_number: int) -> RefCounted:
	var roof: RefCounted = load("res://tools/houses/house_roof.gd").new(seed_number)
	for one in plan.blocks:
		if one != block and not HousePlan.joined(one, block):
			continue
		var part := Part.new()
		part.ridge = one.ridge if not one.is_lean() else ("x" if one.ridge in ["front", "back"] else "z")
		part.slope = one.slope
		part.pitch = one.pitch
		part.half = (one.rect.size.y if part.ridge == "x" else one.rect.size.x) / 2.0
		part.middle = one.rect.get_center().y if part.ridge == "x" else one.rect.get_center().x
		# All eaves of what joins are as low, or they would not meet.
		var eaves := EAVES if one.is_lean() else clampf((EAVES + HousePlan.WALL) * HousePlan.PITCH / one.pitch - HousePlan.WALL, 0.25, 0.8)
		var hangs := Vector2(VERGE, eaves) if part.ridge == "x" else Vector2(eaves, VERGE)
		part.ground = one.outer().grow_individual(hangs.x, hangs.y, hangs.x, hangs.y)
		if one.parent != null and not one.joins:
			part.ground = _end_at(part.ground, one)
		var reach := plan.over(one)
		part.reach = part.ground.merge(reach)
		if one.is_lean():
			part.sags = 0.0
		else:
			part.sags = SAGS if one.parent == null else SAGS_NEW
			if one.parent == null:
				var joins := plan.blocks.filter(func(other: HousePlan.Block) -> bool: return HousePlan.joined(other, one))
				part.gives_way = 1 if not joins.is_empty() and joins[0].side in ["left", "back"] else -1
				if not plan.sags.is_empty():
					part.gives_way = -1 if plan.sags.ends_with("left") else 1
					part.gives_side = -1.0 if plan.sags.begins_with("back") else 1.0
		part.age = plan.builder(one).age
		part.points = plan.builder(one).points
		part.ends = Vector2(reach.position.x, reach.end.x) if part.ridge == "x" else Vector2(reach.position.y, reach.end.y)
		for opening in plan.openings:
			if opening.kind == "window" and opening.is_outside() and opening.along == part.ridge and not one.is_lean():
				var inside: HousePlan.Room = opening.rooms[0] if opening.rooms[0] != null else opening.rooms[1]
				if inside.block == one and inside.floor_number == one.floors - 1:
					part.brows.append_array([opening.middle, signf(opening.at - part.middle)])
		roof.parts.append(part)
		roof.walls.append(one.outer())
	# Those of a lean-to under its eaves too.
	roof.ceiling = func(at: Vector2) -> float:
		var high := -INF
		for one in plan.rooms:
			if one.floor_number == one.block.floors - 1 and (one.block == block or HousePlan.joined(one.block, block) or one.block.parent == block) and one.rect.grow(HousePlan.WALL * 0.6).has_point(at):
				high = maxf(high, plan.ceiling(one, at))
		return high
	return roof


## The roof of the porch, which goes on [param into_wall].
static func over_porch(ground: Rect2, plate: float, pitch: float, seed_number: int, into_wall := 0.1, age := 0.5) -> RefCounted:
	var roof: RefCounted = load("res://tools/houses/house_roof.gd").new(seed_number)
	var part := Part.new()
	part.ridge = "z"
	part.pitch = pitch
	part.half = ground.size.x / 2.0
	part.middle = ground.get_center().x
	part.slope = func(at: Vector2) -> float: return plate + pitch * (part.half - absf(at.x - part.middle))
	part.ground = ground.grow_individual(0.3, into_wall, 0.3, 0.28)
	part.reach = part.ground
	part.ends = Vector2(ground.position.y, ground.end.y)
	part.sags = 0.05
	part.age = age
	roof.parts.append(part)
	roof.thick = 0.3
	return roof


## Stops [param ground] in the wall of the older part.
static func _end_at(ground: Rect2, block: HousePlan.Block) -> Rect2:
	var inside := block.rect.grow(HousePlan.WALL * 0.55)
	match block.side:
		"left": ground.size.x = inside.end.x - ground.position.x
		"right": ground = Rect2(inside.position.x, ground.position.y, ground.end.x - inside.position.x, ground.size.y)
		"back": ground.size.y = inside.end.y - ground.position.y
		"front": ground = Rect2(ground.position.x, inside.position.y, ground.size.x, ground.end.y - inside.position.y)
	return ground


## How high the outside of the thatch is.
func top(at: Vector2) -> float:
	var high := -INF
	for part in parts:
		var here := _top_of(part, at)
		if high == -INF or here == -INF:
			high = maxf(high, here)
			continue
		# Round in the valley; but not where one of them ends, or it would have a step there.
		var over: float = 0.45 * _far_from_end(part, at) * parts.filter(func(other: Part) -> bool: return other != part).map(func(other: Part) -> float: return _far_from_end(other, at)).max()
		var near := maxf(over - absf(high - here), 0.0) / maxf(over, 0.001)
		high = maxf(high, here) + near * near * over * 0.25
	high += 0.04 * noise.get_noise_2d(at.x, at.y) + 0.02 * noise.get_noise_2d(at.x * 3.1 + 40.0, at.y * 3.1)
	if ceiling.is_valid():
		high = maxf(high, ceiling.call(at) + 0.05 + thick)
	return high


func under(at: Vector2) -> float:
	return top(at) - thick


func _far_from_end(part: Part, at: Vector2) -> float:
	var end := part.reach.end - at
	var start := at - part.reach.position
	return clampf(minf(minf(end.x, end.y), minf(start.x, start.y)) / 0.8, 0.0, 1.0)


func _top_of(part: Part, at: Vector2) -> float:
	if not part.reach.grow(0.002).has_point(at):
		return -INF
	var high: float = part.slope.call(at) + CLEAR + thick
	if part.ends == Vector2.ZERO:
		return high
	var a := absf(part.across(at))
	var is_lean := part.sags == 0.0
	if not is_lean:
		high -= part.pitch * (sqrt(a * a + 0.09) - a)
		var t := clampf(inverse_lerp(part.ends.x, part.ends.y, part.along(at)), 0.0, 1.0)
		high -= part.sags * sin(PI * t) * (1.0 - 0.7 * minf(a / part.half, 1.0))
		if part.gives_way != 0:
			var near := smoothstep(0.45, 1.0, t if part.gives_way > 0 else 1.0 - t)
			high -= GIVES_WAY * near * maxf(1.0 - a / part.half, 0.6 * smoothstep(part.half, part.half + 0.4, a) * float(part.across(at) * part.gives_side > 0.0))
	else:
		# The low edge of a lean-to hangs a little too.
		high -= 0.05 * sin(part.along(at) * 0.9)
	for i in range(0, part.brows.size(), 2):
		if signf(part.across(at)) == part.brows[i + 1]:
			high += EYEBROW * exp(-pow((part.along(at) - part.brows[i]) / 0.78, 2.0)) * smoothstep(part.half - 1.5, part.half + 0.35, a)
	return high


## How old the reed looks that one sees there: that of the part which is on top.
func age(at: Vector3) -> float:
	var highest := -INF
	var is_so := parts[0].age
	for part in parts:
		var here := _top_of(part, Vector2(at.x, at.z).clamp(part.reach.position, part.reach.end) if parts.size() == 1 else Vector2(at.x, at.z))
		if here > highest:
			highest = here
			is_so = part.age
	return is_so


func build(skin: HouseSkin) -> void:
	skin.ages = age
	var xs := []
	var zs := []
	var bounds := parts[0].ground
	for part in parts:
		bounds = bounds.merge(part.ground)
		xs.append_array([part.ground.position.x, part.ground.end.x])
		zs.append_array([part.ground.position.y, part.ground.end.y])
		if part.ridge == "x":
			zs.append(part.middle)
		else:
			xs.append(part.middle)
	for wall in walls:
		xs.append_array([wall.position.x, wall.end.x])
		zs.append_array([wall.position.y, wall.end.y])
	var across := HouseSkin.lines(bounds.position.x, bounds.end.x, 0.3, xs)
	var deep := HouseSkin.lines(bounds.position.y, bounds.end.y, 0.3, zs)
	var is_out := func(at: Vector2) -> bool:
		return not parts.any(func(part: Part) -> bool: return part.ground.has_point(at))
	skin.sheet("outside/thatch", across, deep, top, true, is_out)
	skin.sheet("outside/thatch", across, deep, under, false, func(at: Vector2) -> bool:
		return is_out.call(at) or walls.any(func(wall: Rect2) -> bool: return wall.has_point(at)))
	_close_edges(skin, across, deep, is_out)
	for part in parts:
		if part.sags > 0.0:
			skin.ages = func(_at: Vector3) -> float: return part.age
			_cap(skin, part)
	skin.ages = Callable()


## The cut ends of the reed, all round: rounded, and with their own shade under them.
func _close_edges(skin: HouseSkin, xs: PackedFloat32Array, zs: PackedFloat32Array, is_out: Callable) -> void:
	var edges: Array[Array] = []
	var ways: Dictionary[Vector2i, Vector2] = {}
	var is_in := func(i: int, j: int) -> bool:
		return i >= 0 and j >= 0 and i < xs.size() - 1 and j < zs.size() - 1 and not is_out.call(Vector2((xs[i] + xs[i + 1]) / 2.0, (zs[j] + zs[j + 1]) / 2.0))
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			if not is_in.call(i, j):
				continue
			for side: Array in [[Vector2i(0, -1), Vector2i(i, j), Vector2i(i + 1, j)], [Vector2i(0, 1), Vector2i(i, j + 1), Vector2i(i + 1, j + 1)],
					[Vector2i(-1, 0), Vector2i(i, j), Vector2i(i, j + 1)], [Vector2i(1, 0), Vector2i(i + 1, j), Vector2i(i + 1, j + 1)]]:
				if is_in.call(i + side[0].x, j + side[0].y):
					continue
				edges.append(side)
				for corner: Vector2i in [side[1], side[2]]:
					ways[corner] = ways.get(corner, Vector2.ZERO) + Vector2(side[0])
	# How far out and down each row of the edge is, and how much it looks up.
	var rows := [[0.0, 0.0, 1.5], [0.075, 0.035, 0.9], [0.13, 0.13, 0.3], [0.13, 0.5 * thick, -0.05], [0.07, 0.86 * thick, -0.45], [-0.06, thick, -0.9]]
	for edge in edges:
		for row in rows.size() - 1:
			var points := PackedVector3Array()
			var normals := PackedVector3Array()
			for one: Array in [[edge[1], row], [edge[2], row], [edge[2], row + 1], [edge[1], row + 1]]:
				var at := Vector2(xs[one[0].x], zs[one[0].y])
				var out := ways[one[0]].normalized()
				var how: Array = rows[one[1]]
				points.append(Vector3(at.x + out.x * how[0], top(at) - how[1], at.y + out.y * how[0]))
				normals.append(Vector3(out.x, how[2], out.y).normalized())
			var looks := Vector3(edge[0].x, 0.0, edge[0].y)
			skin.face("outside/thatch", points, looks, Vector3(-looks.z, 0.0, looks.x), Vector3.ZERO, HouseSkin.ALL, 0.35 if row > 0 else 0.15, normals)


## A second layer over the ridge, cut in points below.
func _cap(skin: HouseSkin, part: Part) -> void:
	var from := part.ground.position.x if part.ridge == "x" else part.ground.position.y
	var to := part.ground.end.x if part.ridge == "x" else part.ground.end.y
	var place := func(s: float, a: float) -> Vector2: return Vector2(s, part.middle + a) if part.ridge == "x" else Vector2(part.middle + a, s)
	var stations := HouseSkin.lines(from - 0.03, to + 0.03, CAP_EVERY / 4.0)
	var profile := [-1.0, -0.72, -0.4, -0.14, 0.14, 0.4, 0.72, 1.0]
	var scale := minf(part.half / 2.8, 1.0)
	var half_wide := func(s: float) -> float: return scale * (CAP + CAP_POINTS * part.points * (absf(fposmod(s / CAP_EVERY, 1.0) * 2.0 - 1.0) * 2.0 - 1.0)) / sqrt(1.0 + part.pitch * part.pitch) * 1.35
	var height := func(at: Vector2) -> float: return top(at.clamp(part.ground.position, part.ground.end))
	var up := func(s: float, share: float, lift: float) -> Vector3:
		var at: Vector2 = place.call(s, half_wide.call(s) * share)
		return Vector3(at.x, height.call(at) + lift, at.y)
	for i in stations.size() - 1:
		var middle: Vector2 = place.call((stations[i] + stations[i + 1]) / 2.0, 0.0)
		# Where another roof is higher, it is under that.
		if parts.any(func(other: Part) -> bool: return other != part and _top_of(other, middle) > _top_of(part, middle) - 0.05):
			continue
		for j in profile.size() - 1:
			var points := PackedVector3Array()
			var normals := PackedVector3Array()
			for one: Array in [[i, j], [i, j + 1], [i + 1, j + 1], [i + 1, j]]:
				points.append(up.call(stations[one[0]], profile[one[1]], CAP_THICK))
				var lean: float = part.pitch * clampf(profile[one[1]] * 2.5, -1.0, 1.0)
				normals.append(Vector3(0.0, 1.0, lean).normalized() if part.ridge == "x" else Vector3(lean, 1.0, 0.0).normalized())
			var looks := (normals[0] + normals[2]).normalized()
			var along := Vector3.RIGHT if part.ridge == "x" else Vector3.BACK
			skin.face("outside/thatch", points, looks, along, Vector3.ZERO, HouseSkin.SEEN, 0.12, normals)
		for side: float in [-1.0, 1.0]:
			var looks := Vector3(0.0, -0.3, side) if part.ridge == "x" else Vector3(side, -0.3, 0.0)
			skin.face("outside/thatch", PackedVector3Array([up.call(stations[i], side, CAP_THICK), up.call(stations[i + 1], side, CAP_THICK), up.call(stations[i + 1], side * 0.97, -0.02), up.call(stations[i], side * 0.97, -0.02)]),
					looks.normalized(), Vector3.RIGHT if part.ridge == "x" else Vector3.BACK, Vector3.ZERO, HouseSkin.SEEN, 0.5)
	for end: float in [stations[0], stations[-1]]:
		var looks := (Vector3.RIGHT if part.ridge == "x" else Vector3.BACK) * (-1.0 if end == stations[0] else 1.0)
		for j in profile.size() - 1:
			skin.face("outside/thatch", PackedVector3Array([up.call(end, profile[j], CAP_THICK), up.call(end, profile[j + 1], CAP_THICK), up.call(end, profile[j + 1], -0.1), up.call(end, profile[j], -0.1)]),
					looks, Vector3(looks.z, 0.0, looks.x), Vector3.ZERO, HouseSkin.SEEN, 0.35)
