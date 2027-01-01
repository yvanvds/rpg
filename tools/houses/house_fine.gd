extends RefCounted
## What is fine about a rich house (#504; docs/design/houses.md, "Plaster and white paint"): rooms with a flat ceiling, a cornice, panelling and white frames instead of beams and posts, doors with six panels, a
## stair with white balusters, a front of brick under lime with lines in it as if it were stone, and a porch on four pillars.
##
## Only a house that was drawn has it, in the parts that were built of limed brick. A room of another part, or one of which "fine" in the file of the house is false, is built as in any house.

const HousePlan := preload("res://tools/houses/house_plan.gd")
const HouseSkin := preload("res://tools/houses/house_skin.gd")
const HouseStones := preload("res://tools/houses/house_stones.gd")
const HouseRoof := preload("res://tools/houses/house_roof.gd")
const UP := Vector3.UP
const WHITE := "inside/enamel"
const WHITE_OUT := "outside/enamel"
const PLASTER := "inside/limewash"
## The frame of a door or a window: how wide, and how far it comes out of the wall.
const FRAME := 0.14
const FRAME_OUT := 0.045
const AROUND: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.026, 0.0), Vector2(0.026, 0.082), Vector2(FRAME_OUT, 0.094), Vector2(FRAME_OUT, 0.128), Vector2(0.034, FRAME), Vector2(0.0, FRAME)]
## The mouldings, from below to above: (out of the wall, up).
const RAIL_AT := 0.93
const SKIRTING: Array[Vector2] = [Vector2(0.034, 0.0), Vector2(0.034, 0.13), Vector2(0.026, 0.155), Vector2(0.014, 0.17)]
const RAIL: Array[Vector2] = [Vector2(0.014, 0.83), Vector2(0.032, 0.845), Vector2(0.04, 0.88), Vector2(0.05, 0.89), Vector2(0.05, 0.918), Vector2(0.03, RAIL_AT), Vector2(0.0, RAIL_AT)]
const CORNICE: Array[Vector2] = [Vector2(0.0, -0.21), Vector2(0.018, -0.21), Vector2(0.018, -0.17), Vector2(0.045, -0.145), Vector2(0.06, -0.1), Vector2(0.105, -0.05), Vector2(0.125, -0.045), Vector2(0.125, -0.018), Vector2(0.17, 0.0)]
## Round the edge of a well, over the ceiling under it and the floor beside it.
const EDGE: Array[Vector2] = [Vector2(-0.07, 0.0), Vector2(-0.07, -0.13), Vector2(0.012, -0.13), Vector2(0.018, -0.09), Vector2(0.006, -0.075), Vector2(0.006, 0.09), Vector2(0.03, 0.118), Vector2(0.03, 0.148), Vector2(-0.05, 0.153)]
## Outside: a line between the floors, what the eaves rest on, and what is over a window.
const COURSE: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.045, 0.015), Vector2(0.055, 0.12), Vector2(0.03, 0.15), Vector2(0.0, 0.18)]
const EAVES: Array[Vector2] = [Vector2(0.0, -0.36), Vector2(0.035, -0.36), Vector2(0.035, -0.24), Vector2(0.08, -0.19), Vector2(0.1, -0.13), Vector2(0.19, -0.1), Vector2(0.19, -0.03), Vector2(0.24, 0.0), Vector2(0.0, 0.0)]
const HEAD: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.03, 0.0), Vector2(0.03, 0.09), Vector2(0.07, 0.13), Vector2(0.12, 0.145), Vector2(0.12, 0.18), Vector2(0.0, 0.215)]
const SILL: Array[Vector2] = [Vector2(0.0, -0.1), Vector2(0.06, -0.1), Vector2(0.075, -0.075), Vector2(0.11, -0.065), Vector2(0.11, -0.012), Vector2(0.0, 0.012)]
## The lines in the lime: how wide and high the stones are that one should think of.
const BLOCK := Vector2(0.86, 0.42)
## Its pillars, and how high what lies on them is.
const PILLARS := [-2.42, -0.98, 0.98, 2.42]
const PILLAR := 2.94
const BEAM := 0.4
const PORCH_PITCH := 0.29
## The stones of the floor in the hall, white and black.
const CHEQUER := 0.56

var shape: RefCounted
var skin: HouseSkin
var plan: HousePlan
## The part of the house that is being built, for what of it nobody sees.
var block_here: HousePlan.Block


func _init(of: RefCounted) -> void:
	shape = of
	skin = of.skin
	plan = of.plan


static func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


func _astray(most: float) -> float:
	return skin.rng.randf_range(-most, most)


func is_fine(room: HousePlan.Room) -> bool:
	return plan.is_drawn and room != null and plan.how(room.id, "fine", room.hand.walls == "limed_brick" and room.is_flat)


## Whether the outside round [param opening] is white.
func is_limed(opening: HousePlan.Opening) -> bool:
	return plan.is_drawn and opening.is_outside() and _inside_of(opening).hand.walls == "limed_brick"


static func _inside_of(opening: HousePlan.Opening) -> HousePlan.Room:
	return opening.rooms[0] if opening.rooms[0] != null else opening.rooms[1]


## With what its walls are washed.
func wash_of(room: HousePlan.Room) -> String:
	return "inside/" + plan.how(room.id, "wash", "limewash")


## Of what in [param room] is washed as its walls, though who builds it thinks that it is white.
func washes(room: HousePlan.Room) -> Dictionary:
	return {PLASTER: wash_of(room)} if is_fine(room) else {}


# -- Mouldings ------------------------------------------------------------------

## A moulding from [param a] to [param b]: [param profile] goes round it from below to above, each point so far [param out] of the wall and so far [param up]. Its ends are cut at a corner: for each metre
## out, and up, [param at_a] and [param at_b] say how much shorter it is there.
func mould(name: String, a: Vector3, b: Vector3, out: Vector3, profile: Array[Vector2], at_a := Vector2.ZERO, at_b := Vector2.ZERO, up := UP, soot := 0.0) -> void:
	const STEP := 0.7
	var long := a.distance_to(b)
	if long < 0.01:
		return
	var on := skin.surface(name)
	var tile: float = HouseSkin.TILES[name.get_file()]
	var own := skin._whole(name)
	var way := (b - a) / long
	var count := maxi(1, ceili(long / STEP))
	var starts := Vector2(skin.rng.randf(), skin.rng.randf())
	var gone := 0.0
	for i in profile.size() - 1:
		var step := profile[i + 1] - profile[i]
		var normal := (out * step.y - up * step.x).normalized()
		var rows: Array[PackedInt32Array] = []
		for one: Vector2 in [profile[i], profile[i + 1]]:
			var row := PackedInt32Array()
			for j in count + 1:
				var s := lerpf(at_a.dot(one), long - at_b.dot(one), float(j) / count)
				var at := a + way * s + out * one.x + up * one.y
				# What lies deepest holds the dust.
				row.append(on.add(skin.bend(at), skin._bent_way(at, normal), way, starts + Vector2(s, gone) / tile, soot, own, 0.3 if normal.y > 0.7 else 0.0))
			gone += step.length() / 2.0
			rows.append(row)
		for j in count:
			skin._two(on, [rows[0][j], rows[0][j + 1], rows[1][j + 1], rows[1][j]], normal)


## The edges of [param outline], a room without what stands in it against its walls: [from, to, the way into the room, how its two ends are cut]. An end in a corner of the room is cut off, one round a corner of
## what stands there is longer.
static func edges_of(outline: PackedVector2Array) -> Array[Array]:
	var found: Array[Array] = []
	var count := outline.size()
	for i in count:
		var a := outline[i]
		var b := outline[(i + 1) % count]
		var way := (b - a).normalized()
		var into := Vector2(-way.y, way.x)
		if not Geometry2D.is_point_in_polygon((a + b) / 2.0 + into * 0.02, outline):
			into = -into
		var before := (a - outline[(i + count - 1) % count]).normalized()
		var after := (outline[(i + 2) % count] - b).normalized()
		found.append([a, b, into, Vector2(-before.dot(into), after.dot(into))])
	return found


## The room on the plan, but for [param gone].
static func outline_of(rect: Rect2, gone: Array[Rect2]) -> PackedVector2Array:
	var left := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	for one in gone:
		# Through the wall, or a sliver of it stays.
		var more := one
		for side: String in HousePlan.WAYS:
			if absf(HousePlan._edge(one, side) - HousePlan._edge(rect, side)) < 0.03:
				more = more.merge(Rect2(more.position + HousePlan.WAYS[side] * 0.4, more.size))
		var largest := PackedVector2Array()
		for part in Geometry2D.clip_polygons(left, PackedVector2Array([more.position, Vector2(more.end.x, more.position.y), more.end, Vector2(more.position.x, more.end.y)])):
			if not Geometry2D.is_polygon_clockwise(part) and (largest.is_empty() or HouseStones.area(part) > HouseStones.area(largest)):
				largest = part
		left = largest
	return left


## What is left of [param span] without [param gaps].
static func left_of(span: Vector2, gaps: Array[Vector2]) -> Array[Vector2]:
	var parts: Array[Vector2] = [span]
	for gap in gaps:
		var left: Array[Vector2] = []
		for part in parts:
			for one: Vector2 in [Vector2(part.x, minf(part.y, gap.x)), Vector2(maxf(part.x, gap.y), part.y)]:
				if one.y - one.x > 0.01:
					left.append(one)
		parts = left
	return parts


# -- Rooms ----------------------------------------------------------------------

func build_room(room: HousePlan.Room) -> void:
	skin.hand = room.hand
	var rect := room.rect
	var lid := room.y + room.high - HousePlan.BOARDS
	var is_top: bool = shape._is_top(room)
	var well: Rect2 = shape._well(room)
	var hole_over: Rect2 = shape._hole_over(room)
	for side: String in HousePlan.WAYS:
		skin.begin("%s, %s" % [room.id, side])
		var how: Array = shape._wall_of(rect, side)
		var holes: Array[Rect2] = []
		for opening in plan.openings_of(room):
			if shape._is_on(opening, room, side):
				holes.append(Rect2(opening.middle - opening.wide / 2.0, opening.y, opening.wide, opening.high))
		var top := lid + 0.04 if is_top else room.y + room.high
		skin.wall(wash_of(room), how[0], how[1], how[2], how[3], room.y, func(_s: float) -> float: return top, holes, [], 0.5, HouseSkin.ALL, 0.0, _brushed(room.y))
	skin.begin("%s, floor" % room.id)
	var leaves_out := (func(at: Vector2) -> bool: return well.has_point(at)) if well.has_area() else Callable()
	var leaves_over := (func(at: Vector2) -> bool: return hole_over.has_point(at)) if hole_over.has_area() else Callable()
	var lines := [[], []]
	for one: Rect2 in [well, hole_over]:
		if one.has_area():
			lines[0].append_array([one.position.x, one.end.x])
			lines[1].append_array([one.position.y, one.end.y])
	var xs := HouseSkin.lines(rect.position.x, rect.end.x, 0.5, lines[0])
	var zs := HouseSkin.lines(rect.position.y, rect.end.y, 0.5, lines[1])
	var is_stone: bool = plan.how(room.id, "floor", "boards") == "chequers"
	skin.sheet("inside/boards", xs, zs, func(_at: Vector2) -> float: return room.y, true, leaves_out, HouseSkin.SOLID)
	skin.sheet("inside/flags" if is_stone else "inside/boards", xs, zs, func(_at: Vector2) -> float: return room.y - 0.022, true, leaves_out, HouseSkin.SHADES)
	skin.sheet("inside/mortar" if is_stone else "inside/iron", xs, zs, func(_at: Vector2) -> float: return room.y - (0.012 if is_stone else 0.017), true, leaves_out, HouseSkin.SEEN)
	if is_stone:
		_lay_chequers(rect, room.y)
	else:
		skin.boards("inside/boards", rect, room.y, well, room.floor_number > 0)
	skin.begin("%s, ceiling" % room.id)
	skin.sheet(PLASTER, xs, zs, func(_at: Vector2) -> float: return lid, false, leaves_over, HouseSkin.SEEN | HouseSkin.SHADES)
	skin.sheet(PLASTER, xs, zs, func(_at: Vector2) -> float: return lid - 0.03, false, leaves_over, HouseSkin.SOLID)
	_add_mouldings(room, lid, hole_over)
	if hole_over.has_area():
		_edge_well(room, lid, hole_over)


## Plaster that one brushed smooth: only a little dirt at its foot.
func _brushed(foot: float) -> Callable:
	var noise := FastNoiseLite.new()
	noise.seed = skin.rng.randi() & 0xFFFF
	noise.frequency = 0.5
	return func(at: Vector2) -> Vector3: return Vector3(0.004 * noise.get_noise_2dv(at), 0.25 * (1.0 - smoothstep(0.0, 0.5, at.y - foot)), 0.0)


## Squares of white and of black stone on their points: no two quite as large, and each as it was laid.
func _lay_chequers(rect: Rect2, y: float) -> void:
	var half := CHEQUER / sqrt(2.0)
	var ends := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	var across := ceili(rect.size.x / half) + 1
	var along := ceili(rect.size.y / half) + 1
	var corners := {}
	var corner := func(at: Vector2i) -> Vector2:
		if not corners.has(at):
			corners[at] = rect.get_center() + Vector2(at) * half + Vector2(_astray(0.005), _astray(0.005))
		return corners[at]
	for i in range(-across, across + 1):
		for j in range(-along, along + 1):
			if posmod(i + j, 2) == 1:
				continue
			var middle: Vector2 = corner.call(Vector2i(i, j))
			var stone := PackedVector2Array()
			for way: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
				var at: Vector2 = corner.call(Vector2i(i, j) + way)
				stone.append(at + (middle - at).normalized() * 0.006)
			for part in Geometry2D.intersect_polygons(stone, ends):
				if HouseStones.area(part) < 0.004:
					continue
				var black := posmod(i, 2) == 1
				skin.stones("inside/flags" if black else "inside/marble", [part], func(at: Vector2) -> Vector3: return Vector3(at.x, y - 0.012, at.y), UP, Vector3.RIGHT, 0.013, true, func(_at: Vector3) -> float: return 0.72 if black else 0.0)


## Its cornice, its panelling up to where the back of a chair comes, and a rose in the middle of the ceiling of a large one.
func _add_mouldings(room: HousePlan.Room, lid: float, hole_over: Rect2) -> void:
	var rect := room.rect
	var stands: Array[Rect2] = []
	for hearth in plan.hearths:
		if hearth.room == room and not hearth.is_sham:
			stands.append(hearth.rect)
	stands.append_array(room.breasts)
	for edge in edges_of(outline_of(rect, stands)):
		var a := Vector3(edge[0].x, 0.0, edge[0].y)
		var b := Vector3(edge[1].x, 0.0, edge[1].y)
		var into := Vector3(edge[2].x, 0.0, edge[2].y)
		var way := (b - a).normalized()
		var long := a.distance_to(b)
		var cut: Vector2 = edge[3]
		# Not over a stair: there the wall goes on.
		var gaps: Array[Vector2] = []
		if hole_over.has_area() and _touches(hole_over, a, b):
			gaps.append(_span_on(hole_over, a, way))
		for part in left_of(Vector2(0.0, long), gaps):
			mould(PLASTER, a + way * part.x + UP * lid, a + way * part.y + UP * lid, into, CORNICE, Vector2(cut.x if part.x < 0.01 else 0.0, 0.0), Vector2(cut.y if part.y > long - 0.01 else 0.0, 0.0))
		var side := ""
		for one: String in HousePlan.WAYS:
			if absf(HousePlan._edge(rect, one) - (edge[0].x if one in ["left", "right"] else edge[0].y)) < 0.01 and absf(HousePlan.WAYS[one].dot(edge[2]) + 1.0) < 0.01:
				side = one
		gaps = []
		if side.is_empty():
			# The front of a hearth is stone, with a shelf; the breast over it, in the room above, is panelled as the walls.
			if stands.any(func(one: Rect2) -> bool: return not one in room.breasts and one.grow(0.02).has_point((edge[0] + edge[1]) / 2.0) and _is_front(one, rect, edge[2])):
				continue
		for opening in plan.openings_of(room) if not side.is_empty() else []:
			if shape._is_on(opening, room, side):
				var middle: float = way.dot((Vector3.RIGHT if opening.along == "x" else Vector3.BACK) * opening.middle - Vector3(a.x if opening.along == "x" else 0.0, 0.0, a.z if opening.along == "z" else 0.0))
				var half := opening.wide / 2.0 + FRAME - 0.004
				gaps.append(Vector2(middle - half, middle + half))
				if opening.kind == "window" and opening.y > room.y + 0.3:
					_panel_under(a + way * middle + UP * room.y, way, into, opening.wide, opening.y - room.y)
		for stair in plan.stairs:
			for one: Array in [[stair.from, stair.rect], [stair.to, stair.well]]:
				if one[0] == room and _touches(one[1], a, b):
					gaps.append(_span_on(one[1], a, way))
		for part in left_of(Vector2(0.0, long), gaps):
			if part.y - part.x < 0.03:
				continue
			var from := a + way * part.x + UP * room.y
			var to := a + way * part.y + UP * room.y
			_panel_wall(from, to, into, Vector2(cut.x if part.x < 0.01 else 0.0, 0.0), Vector2(cut.y if part.y > long - 0.01 else 0.0, 0.0))
	if rect.get_area() > 24.0:
		_adorn_ceiling(rect, lid, hole_over)


## Whether [param into] is where the front of [param stands] looks, in [param rect].
static func _is_front(stands: Rect2, rect: Rect2, into: Vector2) -> bool:
	for side: String in HousePlan.WAYS:
		if absf(HousePlan._edge(stands, side) - HousePlan._edge(rect, side)) < 0.03 and HousePlan.WAYS[side].dot(into) < -0.9:
			return true
	return false


static func _touches(rect: Rect2, a: Vector3, b: Vector3) -> bool:
	return rect.grow(0.05).intersects(Rect2(_flat(a), Vector2.ZERO).expand(_flat(b)).grow(0.01))


static func _span_on(rect: Rect2, a: Vector3, way: Vector3) -> Vector2:
	var one := _flat(way).dot(rect.position - _flat(a))
	var other := _flat(way).dot(rect.end - _flat(a))
	return Vector2(minf(one, other), maxf(one, other))


## The white panels from [param from] to [param to], with a board at the floor and a rail over them.
func _panel_wall(from: Vector3, to: Vector3, into: Vector3, at_a: Vector2, at_b: Vector2) -> void:
	var profile := SKIRTING.duplicate()
	profile.append_array(RAIL)
	mould(WHITE, from, to, into, profile, at_a, at_b)
	var way := (to - from).normalized()
	var long := from.distance_to(to)
	# As many as there is room for, and the one in the corner is what was left.
	var count := roundi(long / 1.05)
	var wide := (long - 0.1 * (count + 1)) / maxi(count, 1)
	if count == 0:
		count = 1 if long > 0.34 else 0
		wide = long - 0.2
	for i in count:
		_panel(from + way * (0.1 + (wide + 0.1) * i + wide / 2.0) + UP * 0.5, way, into, Vector2(wide, 0.5))


## One panel, with a slope round it: a little flat piece that comes out of the wall.
func _panel(middle: Vector3, way: Vector3, into: Vector3, size: Vector2, from := 0.014, slope := 0.035, out := 0.014, on := WHITE) -> void:
	var corners := []
	for one: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		corners.append([middle + way * one.x * size.x / 2.0 + UP * one.y * size.y / 2.0 + into * (from - 0.002), middle + way * one.x * (size.x / 2.0 - slope) + UP * one.y * (size.y / 2.0 - slope) + into * (from + out),
				middle + way * one.x * (size.x / 2.0 - slope - 0.008) + UP * one.y * (size.y / 2.0 - slope - 0.008) + into * (from + out * 0.55)])
	var own := skin._whole(on)
	for i in 4:
		var next := (i + 1) % 4
		var aside: Vector3 = [-UP, way, UP, -way][i]
		skin.face(on, PackedVector3Array([corners[i][0], corners[next][0], corners[next][1], corners[i][1]]), (into + aside * 0.6).normalized(), [way, UP, way, UP][i], middle, HouseSkin.SEEN, 0.0, PackedVector3Array(), own)
		skin.face(on, PackedVector3Array([corners[i][1], corners[next][1], corners[next][2], corners[i][2]]), (into - aside).normalized(), [way, UP, way, UP][i], middle, HouseSkin.SEEN, 0.0, PackedVector3Array(), own)
	skin.face(on, PackedVector3Array([corners[0][2], corners[1][2], corners[2][2], corners[3][2]]), into, way, middle, HouseSkin.SEEN, 0.0, PackedVector3Array(), own)


## Between the frames of a window, which go down to the floor: a panel, and the sill.
func _panel_under(foot: Vector3, way: Vector3, into: Vector3, wide: float, high: float) -> void:
	var profile := SKIRTING.duplicate()
	profile.append_array([Vector2(0.014, high - 0.05), Vector2(0.06, high - 0.045), Vector2(0.075, high - 0.02), Vector2(0.06, high), Vector2(0.0, high + 0.002)])
	mould(WHITE, foot - way * wide / 2.0, foot + way * wide / 2.0, into, profile)
	if high > 0.45:
		_panel(foot + UP * (0.17 + high - 0.05) / 2.0, way, into, Vector2(wide - 0.16, high - 0.36))


## A rose, and a raised line along the walls.
func _adorn_ceiling(rect: Rect2, lid: float, hole: Rect2) -> void:
	const IN := 0.62
	const LINE: Array[Vector2] = [Vector2(0.035, 0.0), Vector2(0.035, 0.014), Vector2(0.012, 0.028), Vector2(-0.012, 0.028), Vector2(-0.035, 0.014), Vector2(-0.035, 0.0)]
	var gone: Array[Rect2] = []
	if hole.has_area():
		gone.append(hole)
	var left := outline_of(rect, gone)
	var inner := Geometry2D.offset_polygon(left, -IN, Geometry2D.JOIN_MITER)
	if inner.is_empty():
		return
	for edge in edges_of(inner[0]):
		mould(PLASTER, Vector3(edge[0].x, lid, edge[0].y), Vector3(edge[1].x, lid, edge[1].y), Vector3(edge[2].x, 0.0, edge[2].y), LINE, Vector2(edge[3].x, 0.0), Vector2(edge[3].y, 0.0), Vector3.DOWN)
	var around := Rect2(left[0], Vector2.ZERO)
	for point in left:
		around = around.expand(point)
	var middle := around.get_center() if not hole.has_area() else HousePlan._beyond(hole, Vector2(0.0, 1.0), 0.1).get_center() + Vector2(0.0, (rect.end.y - hole.end.y) / 2.0)
	if hole.has_area() and rect.end.y - hole.end.y < 1.9:
		return
	var large := clampf(minf(around.size.x, around.size.y) * 0.1, 0.34, 0.62)
	skin.lathe(PLASTER, Vector3(middle.x, lid + 0.003, middle.y), [Vector2(large, 0.0), Vector2(large, 0.02), Vector2(large * 0.9, 0.035), Vector2(large * 0.82, 0.02), Vector2(large * 0.66, 0.018), Vector2(large * 0.56, 0.046),
			Vector2(large * 0.42, 0.05), Vector2(large * 0.3, 0.03), Vector2(large * 0.2, 0.07), Vector2(large * 0.08, 0.1), Vector2(0.0, 0.1)], 20, Vector3.DOWN)


## The edge of the floor round the well over [param room], seen from below and from upstairs.
func _edge_well(room: HousePlan.Room, lid: float, well: Rect2) -> void:
	for side: String in HousePlan.WAYS:
		var how: Array = shape._wall_of(well, side)
		var into: Vector3 = how[2]
		var a: Vector3 = how[0] + how[1] * how[3].x + UP * lid
		var b: Vector3 = how[0] + how[1] * how[3].y + UP * lid
		var is_wall := absf(HousePlan._edge(well, side) - HousePlan._edge(room.rect, side)) < 0.05
		mould(WHITE, a, b, into, EDGE, Vector2(1.0, 0.0), Vector2(1.0, 0.0))
		if not is_wall:
			# What is behind it, where it hangs under the ceiling.
			skin.face(WHITE, PackedVector3Array([a - into * 0.07 - UP * 0.13, b - into * 0.07 - UP * 0.13, b - into * 0.07, a - into * 0.07]), -into, how[1], a, HouseSkin.SEEN)


# -- Openings -------------------------------------------------------------------

## The white frame of [param opening] in its room number [param i], which looks along [param looks].
func frame(opening: HousePlan.Opening, i: int, foot: Vector3, along: Vector3, looks: Vector3) -> void:
	var room := opening.rooms[i]
	var half := opening.wide / 2.0
	var at := foot + looks * opening.thick / 2.0
	var low := room.y - opening.y if opening.kind == "door" or opening.y - room.y < 1.2 else 0.0
	_surround(WHITE, at, along, looks, half, low, opening.high)
	if room.floor_number == 0 and opening.kind == "door":
		mould(WHITE, at + along * (-half - FRAME) + UP * (opening.high + FRAME), at + along * (half + FRAME) + UP * (opening.high + FRAME), looks, HEAD, Vector2(-1.0, 0.0), Vector2(-1.0, 0.0))
		_end_caps(WHITE, at + UP * (opening.high + FRAME), along, looks, half + FRAME, HEAD)


## A frame round three sides of an opening round [param at], from [param low] to [param high].
func _surround(name: String, at: Vector3, along: Vector3, looks: Vector3, half: float, low: float, high: float, profile := AROUND) -> void:
	for way: float in [-1.0, 1.0]:
		mould(name, at + along * half * way + UP * low, at + along * half * way + UP * high, looks, profile, Vector2.ZERO, Vector2(0.0, -1.0), along * way)
	mould(name, at - along * half + UP * high, at + along * half + UP * high, looks, profile, Vector2(0.0, -1.0), Vector2(0.0, -1.0), UP)


## The two ends of a moulding that stands by itself, back to the wall.
func _end_caps(name: String, at: Vector3, along: Vector3, looks: Vector3, half: float, profile: Array[Vector2]) -> void:
	for way: float in [-1.0, 1.0]:
		mould(name, at + along * half * way - looks * 0.0, at + along * half * way + looks * 0.001, along * way, profile, Vector2(0.0, 0.0), Vector2(-1.0, 0.0))


## A window that slides up: two frames, one over the other, each with its bars.
func build_window(opening: HousePlan.Opening, foot: Vector3, along: Vector3, outward: Vector3) -> void:
	var half := opening.wide / 2.0
	var high := opening.high
	var across := maxi(2, roundi(opening.wide / 0.36))
	for name: String in [WHITE_OUT + "/bars", WHITE + "/bars"]:
		var off := outward * (0.02 if name.begins_with("outside") else -0.02)
		var bar := func(a: Vector3, b: Vector3, wide: float) -> void:
			var way := (b - a).normalized()
			skin.box(name, foot + off + (a + b) / 2.0, Basis(way, way.cross(outward), outward), Vector3(a.distance_to(b), wide, 0.04), HouseSkin.SEEN)
		for y: float in [0.035, high / 2.0, high - 0.03]:
			bar.call(-along * half + UP * y, along * half + UP * y, 0.07 if y < 0.1 else 0.055)
		for y: float in [high * 0.26, high * 0.74]:
			bar.call(-along * half + UP * y, along * half + UP * y, 0.022)
		for i in across + 1:
			var s := lerpf(-half + 0.027, half - 0.027, float(i) / across)
			bar.call(along * s, along * s + UP * high, 0.055 if i in [0, across] else 0.022)


## Round [param opening] on the outside: a white frame, a sill, and something over it that keeps off the rain.
func surround(opening: HousePlan.Opening, foot: Vector3, along: Vector3, outward: Vector3) -> void:
	var half := opening.wide / 2.0
	var at := foot + outward * opening.thick / 2.0
	var room := _inside_of(opening)
	if opening.look == "dormer":
		return
	_surround(WHITE_OUT, at, along, outward, half, 0.0 if opening.kind == "window" else -0.02, opening.high)
	if opening.kind == "window":
		mould("outside/limewash", at - along * (half + FRAME + 0.05), at + along * (half + FRAME + 0.05), outward, SILL)
		_end_caps("outside/limewash", at, along, outward, half + FRAME + 0.05, SILL)
	if room.floor_number == 0:
		mould(WHITE_OUT, at + along * (-half - FRAME) + UP * (opening.high + FRAME), at + along * (half + FRAME) + UP * (opening.high + FRAME), outward, HEAD, Vector2(-1.0, 0.0), Vector2(-1.0, 0.0))
		_end_caps(WHITE_OUT, at + UP * (opening.high + FRAME), along, outward, half + FRAME, HEAD)


## A leaf with panels, two next to each other when it is wide enough, in [param leaf]: round [param middle], [param wide], and with its knob on the side [param away] from its hinge.
func dress_leaf(leaf: HouseSkin, middle: Vector3, along: Vector3, out: Vector3, wide: float, high: float, thick: float, away: float) -> void:
	var house := skin
	skin = leaf
	var basis := Basis(along, UP, along.cross(UP))
	skin.box(WHITE, middle + UP * high / 2.0, basis, Vector3(wide, high - 0.012, thick - 0.016), HouseSkin.ALL)
	var columns := 2 if wide > 0.78 else 1
	var own := (wide - 0.11 * (columns + 1)) / columns
	for looks: Vector3 in [out, -out]:
		for column in columns:
			var s := -wide / 2.0 + 0.11 + own / 2.0 + column * (own + 0.11)
			for row: Vector2 in [Vector2(0.22, 0.84), Vector2(1.04, 1.78), Vector2(1.9, high - 0.13)]:
				_panel(middle + along * s + UP * (row.x + row.y) / 2.0, along, looks, Vector2(own, row.y - row.x), thick / 2.0 - 0.006, 0.03, 0.012)
		var knob := middle + along * away * (wide / 2.0 - 0.058) + UP * 1.0 + looks * (thick / 2.0 - 0.004)
		skin.lathe("inside/brass", knob, [Vector2(0.032, 0.0), Vector2(0.032, 0.006), Vector2(0.011, 0.012), Vector2(0.011, 0.034), Vector2(0.027, 0.046), Vector2(0.03, 0.06), Vector2(0.018, 0.074), Vector2(0.0, 0.077)], 10, looks)
	skin = house


# -- Outside --------------------------------------------------------------------

## Whether the wall of [param block] at [param at], so high, is in another part of the house or under its roof.
func _is_hidden(block: HousePlan.Block, at: Vector2, y: float) -> bool:
	for other: HousePlan.Block in shape._roof_of:
		if other != block and other.host == null and block.host == null and other.outer().grow(0.02).has_point(at) and y < shape._roof_of[other].under(at) + 0.1:
			return true
	return false


## The wall from [param origin] along [param along], as HouseShape has it: brick under so much lime that one sees no brick, with lines drawn in it that make large stones of it.
func fill(origin: Vector3, along: Vector3, out: Vector3, span: Vector2, low: float, high: Callable, holes: Array[Rect2], also: Array, foot: float) -> void:
	const GAP := 0.014
	var noise := FastNoiseLite.new()
	noise.seed = skin.rng.randi() & 0xFFFF
	noise.frequency = 0.6
	# It was washed again when its lines were drawn again.
	var age := skin.hand.age
	skin.hand.age = 0.1 + 0.18 * age
	skin.wall("outside/ashlar", origin, along, out, span, low, high, holes, also, 0.45, HouseSkin.ALL, 0.0, func(at: Vector2) -> Vector3: return Vector3(-0.004, clampf(0.45 + 0.5 * (1.0 - smoothstep(0.0, 0.5, at.y - foot)), 0.0, 1.0), 0.0))
	var is_odd := roundi(low / BLOCK.y) % 2 == 1
	var y := HousePlan.PLINTH + BLOCK.y * floorf((low - HousePlan.PLINTH) / BLOCK.y)
	var most := -INF
	for s in HouseSkin.lines(span.x, span.y, 0.5, also):
		most = maxf(most, high.call(s))
	while y < most:
		var s := span.x - (0.0 if is_odd else BLOCK.x / 2.0) - skin.rng.randf() * 0.1
		is_odd = not is_odd
		while s < span.y:
			var wide := BLOCK.x * skin.rng.randf_range(0.86, 1.14)
			var parts: Array[Rect2] = [Rect2(s, y, wide, BLOCK.y).intersection(Rect2(span.x, low, span.y - span.x, most - low))]
			s += wide
			for hole in holes:
				var left: Array[Rect2] = []
				for part in parts:
					left.append_array(_without(part, hole.grow(0.1)))
				parts = left
			var laid: Array[PackedVector2Array] = []
			for part in parts:
				if part.size.x < 0.06 or part.size.y < 0.05 or block_here != null and _is_hidden(block_here, _flat(origin + along * part.get_center().x + out * 0.1), part.end.y):
					continue
				var stone := PackedVector2Array([part.position, Vector2(part.end.x, part.position.y)])
				for i in 3:
					var over := lerpf(part.end.x, part.position.x, i / 2.0)
					stone.append(Vector2(over, minf(part.end.y, high.call(over) + GAP)))
				if stone[2].y < part.position.y + 0.05 or stone[4].y < part.position.y + 0.05:
					if stone[3].y < part.position.y + 0.05:
						continue
					stone[2].y = maxf(stone[2].y, part.position.y + 0.02)
					stone[4].y = maxf(stone[4].y, part.position.y + 0.02)
				if absf(stone[2].y - stone[4].y) < 0.001 and absf(stone[3].y - stone[2].y) < 0.001:
					stone.remove_at(3)
				var middle := part.get_center()
				for i in stone.size():
					stone[i] += Vector2(-signf(stone[i].x - middle.x), -signf(stone[i].y - middle.y)) * GAP / 2.0 + Vector2(_astray(0.003), _astray(0.003))
				laid.append(stone)
			skin.stones("outside/ashlar", laid, func(at: Vector2) -> Vector3: return origin + along * at.x + UP * at.y, out, along, 0.007, true)
		y += BLOCK.y
	skin.hand.age = age


## The foot of such a wall, of cut stone, smooth, with a slope on top where the rain runs off; deep enough for a hill. [param cuts] are the places along it where doors are, two by two.
func build_foot(origin: Vector3, along: Vector3, out: Vector3, from: float, to: float, high: float) -> void:
	const SLOPE: Array[Vector2] = [Vector2(0.09, -0.09), Vector2(0.105, -0.075), Vector2(0.105, -0.05), Vector2(0.0, 0.035)]
	skin.wall("outside/cut", origin + out * 0.09, along, out, Vector2(from, to), -HousePlan.FOOTING, func(_s: float) -> float: return high - 0.085, [], [], 0.6)
	mould("outside/cut", origin + along * from + UP * high, origin + along * to + UP * high, out, SLOPE, Vector2(0.0, 0.0), Vector2(0.0, 0.0))


## What is left of [param part] beside and over and under [param hole].
static func _without(part: Rect2, hole: Rect2) -> Array[Rect2]:
	if not part.intersects(hole):
		return [part]
	var left: Array[Rect2] = []
	var low := maxf(part.position.x, hole.position.x)
	var high := minf(part.end.x, hole.end.x)
	left.append(Rect2(part.position, Vector2(low - part.position.x, part.size.y)))
	left.append(Rect2(high, part.position.y, part.end.x - high, part.size.y))
	left.append(Rect2(low, part.position.y, high - low, hole.position.y - part.position.y))
	left.append(Rect2(low, hole.end.y, high - low, part.end.y - hole.end.y))
	return left.filter(func(one: Rect2) -> bool: return one.size.x > 0.0 and one.size.y > 0.0)


## The stretches of the wall at [param side] of [param block] that one sees at [param y].
func _seen(block: HousePlan.Block, side: String, y: float) -> Array[Vector2]:
	const STEP := 0.1
	var how: Array = shape._wall_of(block.outer(), side)
	var out := -(how[2] as Vector3)
	var found: Array[Vector2] = []
	var s: float = how[3].x + STEP / 2.0
	while s < how[3].y:
		if not _is_hidden(block, _flat(how[0] + how[1] * s + out * 0.08), y):
			if found.is_empty() or found[-1].y < s - STEP * 0.6:
				found.append(Vector2(s - STEP / 2.0, s + STEP / 2.0))
			else:
				found[-1].y = minf(s + STEP / 2.0, how[3].y)
		s += STEP
	return found


## What is on the limed wall at [param side] of [param block]: stones at its corners, a line over the lowest floor, and a cornice under the eaves, which in a gable goes up with the roof.
func finish_outside(block: HousePlan.Block, side: String) -> void:
	if block.host != null or plan.builder(block).walls != "limed_brick":
		return
	skin.hand = plan.builder(block)
	var how: Array = shape._wall_of(block.outer(), side)
	var origin: Vector3 = how[0]
	var along: Vector3 = how[1]
	var out := -(how[2] as Vector3)
	var span: Vector2 = how[3]
	var roof: HouseRoof = shape._roof_of[block]
	var ends := func(part: Vector2) -> Array: return [Vector2(-1.0 if part.x < span.x + 0.02 else 0.0, 0.0), Vector2(-1.0 if part.y > span.y - 0.02 else 0.0, 0.0)]
	if block.floors > 1:
		var y := block.level(1) - 0.16
		for part in _seen(block, side, y):
			var cut: Array = ends.call(part)
			mould("outside/limewash", origin + along * part.x + UP * y, origin + along * part.y + UP * y, out, COURSE, cut[0], cut[1])
	var is_gable := (block.ridge == "x") == (side in ["left", "right"]) and block.hips[0 if side in ["left", "back"] else 1] == 0.0
	var eaves: float = roof.under(_flat(origin + along * span.x))
	for part in _seen(block, side, eaves - 0.2):
		var cut: Array = ends.call(part)
		mould(WHITE_OUT, origin + along * part.x + UP * eaves, origin + along * part.y + UP * eaves, out, EAVES, cut[0], cut[1])
	if is_gable:
		var middle := (span.x + span.y) / 2.0
		var peak: float = roof.under(_flat(origin + along * middle))
		if not _is_hidden(block, _flat(origin + along * middle + out * 0.08), peak - 0.4):
			for end: float in [span.x, span.y]:
				var a := origin + along * end + UP * eaves
				var b := origin + along * middle + UP * peak
				var way := (b - a).normalized()
				var up := UP - way * way.y
				up = up.normalized()
				# Cut where the two meet, upright.
				var lean := way.y / sqrt(1.0 - way.y * way.y)
				mould(WHITE_OUT, a, b, out, EAVES, Vector2(0.0, -lean), Vector2(0.0, lean), up)
	_add_corner_stones(block, side, origin, along, out, span, eaves - 0.36)


## Long and short stones at the corners of a wall that one sees.
func _add_corner_stones(block: HousePlan.Block, side: String, origin: Vector3, along: Vector3, out: Vector3, span: Vector2, top: float) -> void:
	const LONG := Vector2(0.66, 0.42)
	var age := skin.hand.age
	skin.hand.age = 0.1 + 0.18 * age
	for end: float in [span.x, span.y]:
		var way := 1.0 if end == span.x else -1.0
		var laid: Array[PackedVector2Array] = []
		var y := HousePlan.PLINTH + 0.02
		var i := 0 if side in ["front", "back"] else 1
		while y < top - 0.1:
			var high := minf(BLOCK.y, top - y)
			var wide := (LONG.x if i % 2 == 0 else LONG.y) + _astray(0.03)
			var at := origin + along * end
			if not _is_hidden(block, _flat(at + along * way * 0.1 + out * 0.1), y + high) and not _is_hidden(block, _flat(at - along * way * 0.1 - out * 0.1), y + high):
				var from := end - way * 0.02
				var to := end + way * wide
				laid.append(PackedVector2Array([Vector2(from, y + 0.012), Vector2(to + _astray(0.004), y + 0.012 + _astray(0.003)), Vector2(to + _astray(0.004), y + high - 0.012), Vector2(from, y + high - 0.012)]))
			y += high
			i += 1
		skin.stones("outside/ashlar", laid, func(at: Vector2) -> Vector3: return origin + along * at.x + UP * at.y, out, along, 0.028, true)
	skin.hand.age = age


## Broad steps of stone to [param opening], all along [param wide], from the ground up.
func build_steps(foot: Vector3, along: Vector3, out: Vector3, wide: float, high: float, count: int) -> void:
	const DEEP := 0.36
	for i in count:
		var top := high * (count - i) / (count + 1.0)
		var far := DEEP * (i + 0.5)
		var long := wide + 0.24 * i
		shape._block_of(foot + out * far + UP * (top / 2.0 - 0.4), along, Vector3(long, top + 0.8, DEEP), "outside/stone")
		var s := -long / 2.0
		while s < long / 2.0 - 0.05:
			var own := minf(skin.rng.randf_range(0.8, 1.35), long / 2.0 - s)
			if long / 2.0 - s - own < 0.5:
				own = long / 2.0 - s
			skin.lump("outside/stone", foot + along * (s + own / 2.0) + out * (far + _astray(0.006)) + UP * (top - 0.1), Basis(along, UP, along.cross(UP)), Vector3(own - 0.012, 0.2, DEEP + 0.07), 0.03, 0.005, HouseSkin.SEEN)
			s += own


## Four pillars before the front door, and a low gable on them. In the second from the left there is a hole, where bees live.
func build_porch(porch: HousePlan.Porch) -> void:
	skin.hand = porch.hand
	var ground := porch.rect
	var y := HousePlan.PLINTH - 0.01
	var middle := ground.get_center()
	shape._block_of(Vector3(middle.x, y - 0.4, middle.y), Vector3.RIGHT, Vector3(ground.size.x, 0.8, ground.size.y), "outside/stone")
	var xs := HouseSkin.lines(ground.position.x, ground.end.x, 0.5)
	var zs := HouseSkin.lines(ground.position.y, ground.end.y, 0.5)
	skin.sheet("outside/mortar", xs, zs, func(_at: Vector2) -> float: return y - 0.012, true, Callable(), HouseSkin.SEEN)
	skin.stones("outside/stone", HouseStones.lay(Vector2(ground.position.x, ground.end.x), ground.position.y, func(_s: float) -> float: return ground.end.y, [], Vector2(0.86, 0.72), 0.012, skin.rng),
			func(at: Vector2) -> Vector3: return Vector3(at.x, y - 0.012, at.y), UP, Vector3.RIGHT, 0.014, true)
	for side: String in ["left", "right", "front"]:
		var how: Array = shape._wall_of(ground, side)
		var out := -(how[2] as Vector3)
		skin.wall("outside/mortar", how[0] - out * 0.02, how[1], out, how[3], -HousePlan.FOOTING, func(_s: float) -> float: return y - 0.02)
		if side != "front":
			shape._lay_stones("outside/stone", how[0], how[1], out, how[3], -0.3, func(_s: float) -> float: return y - 0.02)
	build_steps(Vector3(middle.x, 0.0, ground.end.y), Vector3.RIGHT, Vector3.BACK, ground.size.x, HousePlan.PLINTH, 2)
	var front := ground.end.y - 0.32
	for i in PILLARS.size():
		var foot := Vector3(PILLARS[i], y, front)
		_stand_pillar(foot)
		if i == 1:
			_let_in_bees(foot + UP * 2.06 + Vector3.BACK * 0.168)
	for way: float in [-1.0, 1.0]:
		# Half of one against the wall, where the beam ends.
		var at := Vector3(PILLARS[3] * way, y, ground.position.y + 0.07)
		skin.box(WHITE_OUT, at + UP * (PILLAR / 2.0), Basis.IDENTITY, Vector3(0.34, PILLAR, 0.14), HouseSkin.ALL)
		for one: Array in [[0.06, 0.12], [PILLAR - 0.045, 0.09]]:
			skin.box(WHITE_OUT, at + UP * one[0], Basis.IDENTITY, Vector3(0.44, one[1], 0.24), HouseSkin.SEEN)
	# What lies on them goes round three sides.
	const ROUND: Array[Vector2] = [Vector2(-0.34, 0.0), Vector2(0.0, 0.0), Vector2(0.0, 0.12), Vector2(0.018, 0.12), Vector2(0.018, 0.25), Vector2(0.05, 0.27), Vector2(0.08, 0.31), Vector2(0.16, 0.325), Vector2(0.16, 0.38), Vector2(0.2, BEAM), Vector2(-0.34, BEAM)]
	var low := y + PILLAR
	var line := front + 0.17
	var far := PILLARS[3] + 0.17 as float
	var corners := [Vector3(-far, low, ground.position.y - 0.05), Vector3(-far, low, line), Vector3(far, low, line), Vector3(far, low, ground.position.y - 0.05)]
	for i in 3:
		var out: Vector3 = [Vector3.LEFT, Vector3.BACK, Vector3.RIGHT][i]
		mould(WHITE_OUT, corners[i], corners[i + 1], out, ROUND, Vector2(0.0 if i == 0 else -1.0, 0.0), Vector2(0.0 if i == 2 else -1.0, 0.0))
		var a: Vector3 = corners[i] - out * 0.34
		var b: Vector3 = corners[i + 1] - out * 0.34
		skin.face(WHITE_OUT, PackedVector3Array([a, b, b + UP * BEAM, a + UP * BEAM]), -out, (b - a).normalized(), a, HouseSkin.SEEN)
	var ceiling := HouseSkin.lines(-far + 0.3, far - 0.3, 0.6)
	skin.sheet(WHITE_OUT, ceiling, HouseSkin.lines(ground.position.y - 0.02, line - 0.3, 0.6), func(_at: Vector2) -> float: return low + 0.16, false, Callable(), HouseSkin.SEEN)
	skin.sheet(WHITE_OUT, ceiling, HouseSkin.lines(ground.position.y - 0.02, line, 0.6), func(_at: Vector2) -> float: return low, false, Callable(), HouseSkin.SOLID)
	# Its gable: plaster, in a white frame that goes up with the slates.
	var plate := low + BEAM - 0.02
	var roof: HouseRoof = HouseRoof.over_porch(Rect2(-far, ground.position.y, far * 2.0, line - ground.position.y), plate + 0.02, PORCH_PITCH, skin.rng.randi(), 0.06, 0.25)
	roof.stuff = "slate"
	roof.thick = 0.1
	roof.parts[0].sags = 0.01
	roof.parts[0].sharp = 0.004
	roof.build(skin)
	var peak: float = roof.under(Vector2(0.0, line))
	skin.face("outside/ashlar", PackedVector3Array([Vector3(-far, plate, line - 0.06), Vector3(far, plate, line - 0.06), Vector3(0.0, peak, line - 0.06)]), Vector3.BACK, Vector3.RIGHT, Vector3.ZERO, HouseSkin.SEEN | HouseSkin.SHADES)
	for end: float in [-1.0, 1.0]:
		var a := Vector3(far * end + 0.2 * end, roof.under(Vector2(far * end, line)) - 0.2 * PORCH_PITCH, line - 0.06)
		var b := Vector3(0.0, peak, line - 0.06)
		var way := (b - a).normalized()
		var up := (UP - way * way.y).normalized()
		var lean := way.y / sqrt(1.0 - way.y * way.y)
		mould(WHITE_OUT, a, b, Vector3.BACK, [Vector2(0.0, -0.15), Vector2(0.05, -0.15), Vector2(0.07, -0.1), Vector2(0.14, -0.08), Vector2(0.14, -0.02), Vector2(0.2, 0.01)] as Array[Vector2], Vector2(0.0, -lean), Vector2(0.0, lean), up)


func _stand_pillar(foot: Vector3) -> void:
	skin.box(WHITE_OUT, foot + UP * 0.06, Basis.IDENTITY, Vector3(0.46, 0.12, 0.46), HouseSkin.SEEN)
	var high := PILLAR
	# Thickest at a third of its height, as one makes them.
	skin.lathe(WHITE_OUT, foot, [Vector2(0.215, 0.12), Vector2(0.222, 0.15), Vector2(0.205, 0.18), Vector2(0.182, 0.195), Vector2(0.192, 0.22), Vector2(0.168, 0.245), Vector2(0.17, high * 0.34), Vector2(0.158, high * 0.7), Vector2(0.14, high - 0.26),
			Vector2(0.158, high - 0.245), Vector2(0.158, high - 0.225), Vector2(0.14, high - 0.21), Vector2(0.142, high - 0.14), Vector2(0.2, high - 0.09), Vector2(0.0, high - 0.085)] as Array[Vector2], 18)
	skin.box(WHITE_OUT, foot + UP * (high - 0.045), Basis.IDENTITY, Vector3(0.43, 0.09, 0.43), HouseSkin.SEEN)
	shape._block_of(foot + UP * high / 2.0, Vector3.RIGHT, Vector3(0.32, high, 0.32), WHITE_OUT)


## A hole round [param at] in a hollow pillar, grey at its edge from so many feet.
func _let_in_bees(at: Vector3) -> void:
	skin.lathe("outside/boards", at - Vector3.BACK * 0.012, [Vector2(0.036, 0.0), Vector2(0.032, 0.014), Vector2(0.024, 0.016)] as Array[Vector2], 10, Vector3.BACK)
	skin.lathe("outside/tar", at - Vector3.BACK * 0.01, [Vector2(0.03, 0.0), Vector2(0.026, 0.012), Vector2(0.0, 0.0125)] as Array[Vector2], 10, Vector3.BACK, 1.0)
	shape.bees.append(Transform3D(Basis.IDENTITY, at + Vector3.BACK * 0.02))


## A chimney as the town likes them: straight up, of brick, with two white lines under its top and three pots on it. All that the house has beside that of the old kitchen are the same, and one of them has no hearth
## under it.
func build_stack(hearth: HousePlan.Hearth) -> void:
	const SIZE := Vector2(1.5, 0.78)
	const OVER := 1.0
	const UNDER: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.05, 0.02), Vector2(0.06, 0.11), Vector2(0.0, 0.13)]
	var block := hearth.room.block
	var highest := hearth.room
	for room in plan.rooms:
		if room.block != block or room.floor_number <= hearth.room.floor_number or not room.rect.intersects(hearth.rect.grow(-0.1)):
			continue
		for taken in room.taken:
			if hearth.rect.grow(0.05).encloses(taken) and not shape._is_stair(taken) and not taken in room.breasts:
				shape._build_breast(hearth, room, taken)
		if room.floor_number > highest.floor_number:
			highest = room
	skin.hand = hearth.room.hand
	var roof: HouseRoof = shape._roof_of[block]
	var middle := hearth.rect.get_center()
	var size := SIZE if hearth.side in ["back", "front"] else Vector2(SIZE.y, SIZE.x)
	var is_x := block.ridge == "x"
	var ridge := block.rect.get_center()
	var end := roof.top(Vector2(middle.x, ridge.y) if is_x and block.hips == Vector2.ZERO else Vector2(ridge.x, middle.y) if not is_x else ridge) + OVER + _astray(0.03)
	var least := plan.ceiling(highest, middle)
	var starts := end
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			starts = minf(starts, roof.top(middle + Vector2(x, z) * size) - 0.3)
			least = maxf(least, plan.ceiling(highest, middle + Vector2(x, z) * size))
	# Under the roof it is as wide as its breast would be.
	var start := minf(least + 0.1, starts)
	if hearth.is_sham:
		# No breast hides what comes through the ceiling.
		start = maxf(start, least + 0.06)
	shape.flues.append({"hearth": hearth, "rings": [Vector3(middle.x, start, middle.y), Vector3(middle.x, end, middle.y)] as Array[Vector3], "sizes": [size, size] as Array[Vector2], "is_round": false})
	var ground := Rect2(middle - size / 2.0, size)
	for side: String in HousePlan.WAYS:
		var how: Array = shape._wall_of(ground, side)
		var out := -(how[2] as Vector3)
		var top := func(_s: float) -> float: return end
		skin.wall("outside/mortar", how[0], how[1], out, how[3], start, top, [], [], 0.5)
		shape.HouseShore.new(shape)._lay_bricks(how[0], how[1], out, how[3], maxf(starts, start), top, [] as Array[Rect2])
		for y: float in [end - 0.42, end - 0.13]:
			mould("outside/limewash", how[0] + how[1] * how[3].x + UP * y, how[0] + how[1] * how[3].y + UP * y, out, UNDER, Vector2(-1.0, 0.0), Vector2(-1.0, 0.0))
	skin.box("outside/mortar", Vector3(middle.x, end - 0.01, middle.y), Basis.IDENTITY, Vector3(size.x + 0.04, 0.05, size.y + 0.04), HouseSkin.SEEN)
	for i in 3:
		var along := Vector3(float(size.x > size.y), 0.0, float(size.y > size.x))
		var foot := Vector3(middle.x, end, middle.y) + along * (i - 1) * 0.44
		var high := 0.42 + _astray(0.04)
		skin.lathe("outside/clay", foot, [Vector2(0.15, 0.0), Vector2(0.14, 0.05), Vector2(0.115, high * 0.6), Vector2(0.115, high - 0.08), Vector2(0.15, high - 0.06), Vector2(0.15, high), Vector2(0.1, high), Vector2(0.09, high - 0.15), Vector2(0.0, high - 0.15)] as Array[Vector2], 10)
	if not hearth.is_sham:
		shape.smokes.append(skin.bend(Vector3(middle.x, end + 0.45, middle.y)))
