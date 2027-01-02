extends RefCounted
## What the houses by the brook and at the race track of Goldthorpe have that others don't (#570; docs/design/houses.md, "By the brook and at the track"): a front of painted boards before a cowshed, a
## carriage that somebody lives in, with its stove and the pipe of that, the seats of an old stand as a wall, a copper over the fire, and combs of horn in a window.
##
## It builds with what the HouseShape that it is given has, and only where the house's file or the records say so.

const HousePlan := preload("res://tools/houses/house_plan.gd")
const HouseSkin := preload("res://tools/houses/house_skin.gd")
const UP := Vector3.UP
const OUT := Vector3.BACK
const SEEN := HouseSkin.SEEN
## The false front: how far before the wall it stands, how high it is, how far past the ends of the house it goes, and how far it waves.
const BEFORE := 0.42
const FRONT_HIGH := 6.7
const PAST := Vector2(0.18, 0.55)
const WAVES := 0.075
## A board of it, and a brick as he painted them: two courses on a board.
const BOARD := 0.33
const BRICK := 0.43
const JOINT := 0.018
## The windows over those of the house: how wide and high they are, and where their sills are.
const UPPER := Vector3(1.16, 1.45, 4.62)
## A carriage: how high the yellow part of it is.
const BELT := 1.14
const COMB := Vector2(0.17, 0.13)

var shape: RefCounted
var skin: HouseSkin
var plan: HousePlan


func _init(of: RefCounted) -> void:
	shape = of
	skin = of.skin
	plan = of.plan


## All that stands by itself. The walls and the hearth of the carriage are built where the others are.
func build() -> void:
	if plan.how("house", "false_front", false):
		_build_front()
	for room in plan.rooms:
		if plan.how(room.id, "combs", 0) > 0:
			_hang_combs(room, int(plan.how(room.id, "combs", 0)))
		for line: Array in plan.how(room.id, "numbers", []):
			_number_seats(room, line[0], int(line[1]), int(line[2]))


func _astray(most: float) -> float:
	return skin.rng.randf_range(-most, most)


static func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


## A flat shape in paint: [param points] are (along, up) from [param at], and it lies [param off] before that.
func _paint(name: String, at: Transform3D, points: PackedVector2Array, off: float) -> void:
	var corners := PackedVector3Array()
	for point in points:
		corners.append(at * Vector3(point.x, point.y, off))
	skin.face(name, corners, at.basis.z, at.basis.x, at.origin, SEEN, 0.0, PackedVector3Array(), skin.piece())


static func _square(x: float, y: float, wide: float, high: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x, y), Vector2(x + wide, y), Vector2(x + wide, y + high), Vector2(x, y + high)])


# -- The false front ------------------------------------------------------------

## Boards, one storey higher than the house behind them, painted as the front of one of brick (#570): with a hole where there is a door or a window in the wall, and windows with painted curtains where there is none. Over
## that wall they are open, and one sees what is behind them. Where a window looks out of the roof, the gable on top of it is broken.
func _build_front() -> void:
	skin.hand = plan.hands[0]
	var wall: Rect2 = plan.blocks[0].outer()
	var z := wall.end.y + BEFORE
	var ends := Vector2(wall.position.x - PAST.x, wall.end.x + PAST.y)
	var holes: Array[Rect2] = []
	var door: HousePlan.Opening
	var looks_out := NAN
	var notch := Vector2.ZERO
	for opening in plan.openings:
		if opening.along != "x" or opening.at < wall.get_center().y or not opening.is_outside():
			continue
		if opening.look == "dormer":
			looks_out = opening.middle
			notch = Vector2(looks_out - opening.wide / 2.0 - 0.28, looks_out + opening.wide / 2.0 + 0.34)
		elif opening.kind == "door":
			door = opening
			holes.append(Rect2(opening.middle - opening.wide / 2.0 - 0.06, 0.0, opening.wide + 0.12, opening.y + opening.high + 0.05))
		else:
			holes.append(Rect2(opening.middle - opening.wide / 2.0 - 0.05, opening.y - 0.04, opening.wide + 0.1, opening.high + 0.08))
	var low := UPPER.z - 0.25  # Of what is broken out of it.
	var tip := looks_out if not is_nan(looks_out) else (ends.x + ends.y) / 2.0
	var top := func(x: float) -> float:
		if not is_nan(looks_out) and x > notch.x and x < notch.y:
			return low
		return FRONT_HIGH + 0.06 * sin(x * 0.7) + maxf(1.15 - absf(x - tip) * 0.42, 0.0)
	var wave := func(x: float, y: float) -> float: return WAVES * (0.4 + 0.6 * y / FRONT_HIGH) * (sin(x * 0.83 + 0.6) + 0.5 * sin(x * 1.9 + y * 0.35))
	# Where the painter put windows: over those that there are, and between.
	var painted: Array[Rect2] = []
	var x := ends.x + 1.5
	while x < ends.y - 1.1:
		var own := Vector2(UPPER.x, UPPER.y) * Vector2(1.0 + _astray(0.05), 1.0 + _astray(0.04))
		var at := Rect2(x - own.x / 2.0, UPPER.z + _astray(0.05), own.x, own.y)
		if is_nan(looks_out) or at.end.x < notch.x - 0.15 or at.position.x > notch.y + 0.15:
			painted.append(at)
			# In the middle it is open: the curtains are on the boards at its sides.
			holes.append(Rect2(at.position.x + own.x * 0.3, at.position.y + 0.09, own.x * 0.4, own.y - 0.18))
		x += skin.rng.randf_range(2.05, 2.6)
	var chimney := lerpf(ends.x, ends.y, 0.71)
	var shut: Array[Rect2] = []
	x = ends.x + 1.3
	while x < ends.y - 1.1:
		var at := Rect2(x - 0.55, 1.3 + _astray(0.06), 1.1, 1.15)
		if not holes.any(func(hole: Rect2) -> bool: return hole.grow_individual(0.45, 0.0, 0.45, 0.0).intersects(at)) and not shut.any(func(other: Rect2) -> bool: return other.grow(0.6).intersects(at)):
			shut.append(at)
		x += 0.2
	# The house is crooked, and its boards are straight: their ends are where it has those, and what is painted lies flat on them.
	var bender: RefCounted = skin.bender
	var here := func(x: float, y: float) -> Vector3: return skin.bend(Vector3(x, y, z + wave.call(x, y)))
	var on := func(middle: float, y: float) -> Transform3D:
		skin.bender = bender
		var along: Vector3 = (here.call(middle + 0.5, y) - here.call(middle - 0.5, y)).normalized()
		var up: Vector3 = (here.call(middle, y + 0.5) - here.call(middle, y - 0.5)).normalized()
		var basis := Basis(along, up, along.cross(up)).orthonormalized()
		var at := Transform3D(basis, here.call(middle, y) + basis.z * 0.06) * Transform3D(Basis.IDENTITY, Vector3(-middle, -y, 0.0))
		skin.bender = null
		return at
	var lime: String = skin.hand.lime
	skin.hand.lime = "limewash"
	_board_up(ends, top, here, holes, bender)
	for at in painted:
		_paint_window(on.call(at.get_center().x, at.get_center().y), at, true)
	for at in shut:
		_paint_window(on.call(at.get_center().x, at.get_center().y), at, false)
	for hole in holes.slice(0, holes.size() - painted.size()):
		_paint_round(on.call(hole.get_center().x, hole.get_center().y), hole)
	_paint_chimney(on.call(chimney, top.call(chimney)) * Transform3D(Basis(OUT, 0.035), Vector3(chimney, top.call(chimney) - 0.25, -0.05)))
	skin.bender = bender
	_gild(ends, z, top, wave, notch, not is_nan(looks_out))
	_prop_up(ends, z, top, wave, door)
	skin.timber("outside/timber", PackedVector3Array([Vector3(chimney + 0.1, top.call(chimney) + 0.9, z + wave.call(chimney, FRONT_HIGH) - 0.07), Vector3(chimney + 0.15, FRONT_HIGH - 1.0, z - 1.9)]), 0.07, 0.07, UP)
	skin.hand.lime = lime
	# One can't walk through it.
	var middle := (ends.x + ends.y) / 2.0
	for part: Vector2 in [Vector2(ends.x, door.middle - door.wide / 2.0 - 0.06), Vector2(door.middle + door.wide / 2.0 + 0.06, ends.y)] if door != null else [ends]:
		skin.box("outside/boards", Vector3((part.x + part.y) / 2.0, FRONT_HIGH / 2.0, z), Basis.IDENTITY, Vector3(part.y - part.x, FRONT_HIGH, 0.1), HouseSkin.SOLID)
	if door != null:
		skin.box("outside/boards", Vector3(middle, (FRONT_HIGH + door.y + door.high) / 2.0 + 0.05, z), Basis.IDENTITY, Vector3(ends.y - ends.x, FRONT_HIGH - door.y - door.high, 0.1), HouseSkin.SOLID)


## The boards, row by row, each as long as it was, and the bricks that are painted on them.
func _board_up(ends: Vector2, top: Callable, here: Callable, holes: Array[Rect2], bender: RefCounted) -> void:
	var y := 0.03
	var row := 0
	while y < FRONT_HIGH + 1.2:
		var high := BOARD + _astray(0.02)
		var in_it := holes.filter(func(hole: Rect2) -> bool: return hole.position.y < y + high and hole.end.y > y)
		var cuts: Array[float] = [ends.x + _astray(0.03), ends.y + _astray(0.04)]
		var x := ends.x + skin.rng.randf_range(0.8, 3.6)
		while x < ends.y - 0.6:
			cuts.append(x)
			x += skin.rng.randf_range(2.3, 4.2)
		for hole: Rect2 in in_it:
			cuts.append_array([hole.position.x, hole.end.x])
		# Where the top goes up or down they end.
		x = ends.x
		var was_in: bool = top.call(x + 0.001) > y + high * 0.5
		while x < ends.y:
			var is_in: bool = top.call(x) > y + high * 0.5
			if is_in != was_in:
				cuts.append(x - 0.02)
			was_in = is_in
			x += 0.04
		cuts.sort()
		for i in cuts.size() - 1:
			var a := cuts[i]
			var b := cuts[i + 1]
			var middle := (a + b) / 2.0
			if b - a < 0.03 or top.call(middle) < y + high * 0.5:
				continue
			var from := y
			var to := y + high - 0.012
			var is_open := false
			for hole: Rect2 in in_it:
				if middle < hole.position.x or middle > hole.end.x:
					continue
				if hole.position.y - y > 0.05:
					to = minf(to, hole.position.y)
				elif y + high - hole.end.y > 0.05:
					from = maxf(from, hole.end.y)
				else:
					is_open = true
			if is_open or to - from < 0.04:
				continue
			skin.bender = bender
			var left: Vector3 = here.call(a + 0.004, (from + to) / 2.0)
			var right: Vector3 = here.call(b - 0.004, (from + to) / 2.0)
			skin.bender = null
			_put_board(Vector2(a + 0.004, b - 0.004), Vector2(from, to), left, right, ends, row)
		y += high
		row += 1


func _put_board(long: Vector2, up: Vector2, a: Vector3, b: Vector3, ends: Vector2, row: int) -> void:
	var y := (up.x + up.y) / 2.0
	var tilt := _astray(0.006)
	a += OUT * tilt
	b -= OUT * tilt
	var along := (b - a).normalized()
	var basis := Basis(along, along.cross(UP).cross(along).normalized(), along.cross(UP).normalized())
	skin.box("outside/boards", (a + b) / 2.0 - basis.z * 0.016, basis, Vector3(a.distance_to(b), up.y - up.x, 0.032), SEEN, 0.0, 0)
	# What the joints are left in, and the corners, which are of a better stone.
	var at := Transform3D(basis, Vector3(0.0, 0.0, 0.0))
	at.origin = a - along * long.x - basis.y * y
	var high := up.y - up.x
	_paint("outside/ochre", at, _square(long.x + 0.01, up.x + 0.01, long.y - long.x - 0.02, high - 0.02), 0.004)
	for side in 2:
		var wide: float = [0.62, 0.38][(row + side) % 2]
		var from := ends.x if side == 0 else ends.y - wide
		if row % 2 == 0 and from + wide > long.x + 0.05 and from < long.y - 0.05:
			var s := maxf(from, long.x + 0.01)
			_paint("outside/limewash", at, _square(s, up.x + 0.008, minf(from + wide, long.y - 0.01) - s, high - 0.016), 0.011)
	for course in 2:
		var low := up.x + high * course / 2.0 + JOINT / 2.0
		var tall := high / 2.0 - JOINT
		if tall < 0.04:
			continue
		var x := floorf(long.x / BRICK) * BRICK + (BRICK / 2.0 if course == 1 else 0.0) - BRICK
		while x < long.y:
			var s := maxf(x + _astray(0.012), maxf(long.x + 0.012, ends.x + 0.42))
			var e := minf(x + BRICK - JOINT + _astray(0.012), minf(long.y - 0.012, ends.y - 0.42))
			x += BRICK
			if e - s < 0.05:
				continue
			# By hand, with a brush, and by the end of the week he wasn't so careful.
			_paint("outside/brick", at, PackedVector2Array([Vector2(s + _astray(0.006), low + _astray(0.006)), Vector2(e + _astray(0.006), low + _astray(0.006)), Vector2(e + _astray(0.006), low + tall + _astray(0.006)),
					Vector2(s + _astray(0.006), low + tall + _astray(0.006))]), 0.009)


## A strip of wood round a window, nailed on over the bricks.
func _frame(at: Transform3D, strip: Rect2) -> void:
	skin.box("outside/limewash", at * Vector3(strip.get_center().x, strip.get_center().y, -0.04), at.basis, Vector3(strip.size.x, strip.size.y, 0.1), SEEN)


## A window in paint at [param rect] of the front: its frame, and curtains. One that [param is_open] has a hole in its middle; in another it is dark there, with bars, and a plant that never wilts.
func _paint_window(at: Transform3D, rect: Rect2, is_open: bool) -> void:
	const FRAME := 0.1
	var wide := rect.size.x
	var high := rect.size.y
	var x := rect.position.x
	var y := rect.position.y
	var open := wide * 0.3
	for strip: Rect2 in [Rect2(x - FRAME, y - FRAME, wide + 2.0 * FRAME, FRAME), Rect2(x - FRAME, y + high, wide + 2.0 * FRAME, FRAME * 1.3), Rect2(x - FRAME, y, FRAME, high), Rect2(x + wide, y, FRAME, high)]:
		_frame(at, strip)
	if is_open:
		for side: float in [0.0, 1.0]:
			_paint("outside/iron", at, _square(x + side * (wide - open), y, open, high), 0.006)
		for strip: Rect2 in [Rect2(x + open, y, wide - 2.0 * open, 0.09), Rect2(x + open, y + high - 0.09, wide - 2.0 * open, 0.09)]:
			_paint("outside/iron", at, _square(strip.position.x, strip.position.y, strip.size.x, strip.size.y), 0.006)
	else:
		_paint("outside/iron", at, _square(x, y, wide, high), 0.006)
	var wider := 0.29 if is_open else 0.4
	for side: float in [-1.0, 1.0]:
		var edge := rect.get_center().x + side * wide / 2.0
		# Tied up at two fifths of its height.
		var line := PackedVector2Array([Vector2(edge, y + high)])
		for k in 9:
			var t := k / 8.0
			var far := wider * (1.0 - 0.62 * smoothstep(0.0, 0.58, t) + 0.34 * smoothstep(0.62, 1.0, t))
			line.append(Vector2(edge - side * wide * far, y + high * (1.0 - t)))
		line.append(Vector2(edge, y))
		for k in range(1, 9):
			_paint("outside/sail", at, PackedVector2Array([Vector2(edge, line[k].y), line[k], line[k + 1], Vector2(edge, line[k + 1].y)]), 0.012)
		_paint("outside/gold", at, _square(edge - (wide * wider * 0.42 if side > 0.0 else 0.0), y + high * 0.4, wide * wider * 0.42, 0.05), 0.018)
	if not is_open:
		_paint("outside/limewash", at, _square(rect.get_center().x - 0.02, y, 0.04, high), 0.009)
		_paint("outside/limewash", at, _square(x, y + high * 0.52, wide, 0.04), 0.009)
		var pot := Vector2(rect.get_center().x + 0.03, y)
		_paint("outside/brick", at, PackedVector2Array([pot + Vector2(-0.07, 0.0), pot + Vector2(0.07, 0.0), pot + Vector2(0.1, 0.16), pot + Vector2(-0.1, 0.16)]), 0.021)
		for k in 5:
			var turn := lerpf(-1.0, 1.0, k / 4.0)
			_paint("outside/turf", at, PackedVector2Array([pot + Vector2(-0.02, 0.16), pot + Vector2(0.02, 0.16), pot + Vector2(0.17 * turn + 0.03, 0.34 - 0.06 * absf(turn)), pot + Vector2(0.19 * turn, 0.42 - 0.1 * absf(turn))]), 0.022)


## The frame round a hole that has something real behind it.
func _paint_round(at: Transform3D, hole: Rect2) -> void:
	var foot := maxf(hole.position.y - 0.1, 0.06)
	for strip: Rect2 in [Rect2(hole.position.x - 0.12, foot, 0.12, hole.end.y - foot), Rect2(hole.end.x, foot, 0.12, hole.end.y - foot), Rect2(hole.position.x - 0.2, hole.end.y, hole.size.x + 0.4, 0.19)]:
		_frame(at, strip)
	if hole.position.y > 0.2:
		_frame(at, Rect2(hole.position.x - 0.16, hole.position.y - 0.12, hole.size.x + 0.32, 0.12))
	# Its key stone.
	var middle := hole.get_center().x
	_paint("outside/gold", at, PackedVector2Array([Vector2(middle - 0.07, hole.end.y), Vector2(middle + 0.07, hole.end.y), Vector2(middle + 0.11, hole.end.y + 0.24), Vector2(middle - 0.11, hole.end.y + 0.24)]), 0.014)


## The mouldings along its top and over its first floor, in gold or nearly, and a ball on one end of the gable. The other ball came off in the first winter.
func _gild(ends: Vector2, z: float, top: Callable, wave: Callable, notch: Vector2, is_broken: bool) -> void:
	for part: Vector2 in [Vector2(ends.x - 0.06, notch.x), Vector2(notch.y, ends.y + 0.06)] if is_broken else [Vector2(ends.x - 0.06, ends.y + 0.06)]:
		for line: Array in [[0.0, 0.17, 0.2], [-0.2, 0.07, 0.09]]:
			var path := PackedVector3Array()
			var steps := ceili((part.y - part.x) / 0.7)
			for i in steps + 1:
				var x := lerpf(part.x + 0.01, part.y - 0.01, float(i) / steps)
				path.append(Vector3(x, top.call(x) + line[0], z + wave.call(x, FRONT_HIGH) + 0.03))
			skin.timber("outside/gold", path, line[1], line[2], OUT, 0.0, SEEN, 0.3)
	var path := PackedVector3Array()
	for i in 18:
		var x := lerpf(ends.x - 0.03, ends.y + 0.03, i / 17.0)
		path.append(Vector3(x, 3.72 + 0.03 * sin(x * 0.9), z + wave.call(x, 3.72) + 0.035))
	skin.timber("outside/limewash", path, 0.16, 0.1, OUT, 0.0, SEEN, 0.3)
	if not is_broken:
		return
	for x: float in [notch.x, notch.y]:
		var y: float = top.call(x - 0.03 if x == notch.x else x + 0.03)
		skin.timber("outside/gold", PackedVector3Array([Vector3(x, UPPER.z - 0.3, z + wave.call(x, 5.0) + 0.03), Vector3(x, y + 0.06, z + wave.call(x, 6.0) + 0.03)]), 0.09, 0.13, OUT, 0.0, SEEN, 0.3)
	skin.timber("outside/gold", PackedVector3Array([Vector3(notch.x, UPPER.z - 0.25, z + wave.call(notch.x, 4.5) + 0.03), Vector3(notch.y, UPPER.z - 0.25, z + wave.call(notch.y, 4.5) + 0.03)]), 0.1, 0.15, OUT, 0.0, SEEN, 0.3)
	var at := Vector3(notch.x - 0.12, top.call(notch.x - 0.12) + 0.06, z + wave.call(notch.x, 6.0) + 0.02)
	skin.lathe("outside/gold", at, [Vector2(0.0, 0.0), Vector2(0.1, 0.0), Vector2(0.09, 0.05), Vector2(0.045, 0.08), Vector2(0.05, 0.11), Vector2(0.12, 0.17), Vector2(0.145, 0.25), Vector2(0.12, 0.33), Vector2(0.05, 0.38), Vector2(0.0, 0.39)], 12)
	skin.box("outside/iron", Vector3(notch.y + 0.14, top.call(notch.y + 0.14) + 0.14, at.z), Basis(OUT, 0.3), Vector3(0.018, 0.2, 0.018), SEEN)


## Posts behind it, and what holds those: from the side one sees all of it.
func _prop_up(ends: Vector2, z: float, top: Callable, wave: Callable, door: HousePlan.Opening) -> void:
	var roof: RefCounted = shape._roof_of[plan.blocks[0]]
	var eaves: float = roof.parts[0].ground.end.y
	for share: float in [0.012, 0.17, 0.44, 0.61, 0.83, 0.985]:
		var x := lerpf(ends.x, ends.y, share)
		if door != null and absf(x - door.middle) < door.wide / 2.0 + 0.2:
			x = door.middle - door.wide / 2.0 - 0.25
		var high: float = minf(top.call(x), FRONT_HIGH + 0.3) - 0.15
		var back := func(y: float) -> Vector3: return Vector3(x, y, z + wave.call(x, y) - 0.085)
		skin.timber("outside/timber", PackedVector3Array([back.call(0.0), back.call(high * 0.5), back.call(high)]), 0.11, 0.1, OUT, 0.0, SEEN, 0.8)
		var rest := Vector2(x + _astray(0.1), eaves - skin.rng.randf_range(0.5, 1.1))
		if roof.parts[0].ground.has_point(rest):
			skin.timber("outside/timber", PackedVector3Array([back.call(high * 0.9), Vector3(rest.x, roof.top(rest) + 0.02, rest.y)]), 0.085, 0.085, UP, 0.0, SEEN, 1.0)
		else:
			# Past the end of the house it stands on the ground.
			skin.timber("outside/timber", PackedVector3Array([back.call(high * 0.62), Vector3(rest.x, 0.0, z - 1.9)]), 0.1, 0.1, UP, 0.0, HouseSkin.ALL, 1.0)


## The third chimney of the house, on a board: with its bricks, a pot, and the smoke, which goes the same way in every wind.
func _paint_chimney(on: Transform3D) -> void:
	const WIDE := 0.96
	const HIGH := 1.75
	for i in 3:
		skin.box("outside/boards", on * Vector3((i - 1) * WIDE / 3.0, HIGH / 2.0 + _astray(0.02), 0.0), on.basis, Vector3(WIDE / 3.0 - 0.006, HIGH, 0.03), SEEN, 0.0, 1)
	skin.box("outside/boards", on * Vector3(0.0, HIGH - 0.06, 0.02), on.basis, Vector3(WIDE + 0.16, 0.17, 0.045), SEEN, 0.0, 0)
	_paint("outside/ochre", on, _square(-WIDE / 2.0 + 0.01, 0.0, WIDE - 0.02, HIGH - 0.16), 0.018)
	for row in 9:
		for k in range(-1, 3):
			var s := maxf(-WIDE / 2.0 + 0.02, -WIDE / 2.0 + k * 0.36 + (0.18 if row % 2 == 1 else 0.0))
			var e := minf(WIDE / 2.0 - 0.02, -WIDE / 2.0 + (k + 1) * 0.36 - 0.02 + (0.18 if row % 2 == 1 else 0.0))
			if e - s > 0.04:
				_paint("outside/brick", on, _square(s + _astray(0.005), 0.01 + row * 0.172 + _astray(0.004), e - s, 0.152), 0.023)
	_paint("outside/limewash", on, _square(-WIDE / 2.0 - 0.07, HIGH - 0.13, WIDE + 0.14, 0.14), 0.046)
	# The pot, and the smoke, cut out of one board with a saw.
	skin.box("outside/brick", on * Vector3(-0.08, HIGH + 0.18, 0.0), on.basis, Vector3(0.24, 0.36, 0.03), SEEN)
	for puff: Array in [[Vector2(0.02, 0.5), 0.17], [Vector2(0.24, 0.66), 0.22], [Vector2(0.55, 0.74), 0.26], [Vector2(0.9, 0.86), 0.2]]:
		for way: float in [-1.0, 1.0]:
			var round := PackedVector3Array()
			for k in 12:
				var turn := way * TAU * k / 12.0
				round.append(on * Vector3(-0.08 + puff[0].x + cos(turn) * puff[1], HIGH + puff[0].y + sin(turn) * puff[1] * 0.8, way * 0.012))
			skin.face("outside/grey", round, on.basis.z * way, on.basis.x, on.origin, SEEN)


# -- The carriage ---------------------------------------------------------------

## The side of a carriage, as HouseShape._fill() has it: yellow up to its belt and black leather over that, with a thin line of gold round each of its panels.
func fill_coach(origin: Vector3, along: Vector3, out: Vector3, span: Vector2, low: float, high: Callable, holes: Array[Rect2], also: Array, foot: float) -> void:
	if low < BELT:
		skin.wall("outside/paint", origin, along, out, span, low, func(s: float) -> float: return minf(high.call(s), BELT), holes, also, 0.45)
	var from := maxf(low, BELT)
	skin.wall("outside/tar", origin, along, out, span, from, high, holes, also, 0.45)
	if low >= BELT:
		return
	var strip := func(a: Vector2, b: Vector2, wide: float, deep: float, name: String) -> void:
		var way := (b - a).normalized()
		skin.box(name, origin + along * (a.x + b.x) / 2.0 + UP * (a.y + b.y) / 2.0 + out * deep / 2.0, Basis(along * way.x + UP * way.y, (along * way.x + UP * way.y).cross(out) * -1.0, out).orthonormalized(), Vector3(a.distance_to(b), wide, deep), SEEN, 0.0, 0)
	var pieces: Array[Vector2] = [span]
	for hole in holes:
		if hole.position.y > BELT + 0.05 or hole.end.x < span.x or hole.position.x > span.y:
			continue
		var left: Array[Vector2] = []
		for piece in pieces:
			if hole.position.x > piece.x + 0.05:
				left.append(Vector2(piece.x, minf(hole.position.x, piece.y)))
			if hole.end.x < piece.y - 0.05:
				left.append(Vector2(maxf(hole.end.x, piece.x), piece.y))
		pieces = left
	for piece in pieces:
		if piece.y - piece.x < 0.12:
			continue
		strip.call(Vector2(piece.x, BELT), Vector2(piece.y, BELT), 0.09, 0.05, "outside/gold")
		strip.call(Vector2(piece.x, foot + 0.05), Vector2(piece.y, foot + 0.05), 0.12, 0.05, "outside/tar")
		# Lined as its maker lined it, a hand inside of the edges.
		var a := Vector2(piece.x + 0.19, foot + 0.24)
		var b := Vector2(piece.y - 0.19, BELT - 0.15)
		if b.x - a.x > 0.25:
			for line: Array in [[a, Vector2(b.x, a.y)], [Vector2(a.x, b.y), b], [a, Vector2(a.x, b.y)], [Vector2(b.x, a.y), b]]:
				strip.call(line[0], line[1], 0.022, 0.012, "outside/gold")
	# Nails of brass along the leather.
	var s := span.x + 0.12
	while s < span.y - 0.1:
		if not holes.any(func(hole: Rect2) -> bool: return s > hole.position.x - 0.06 and s < hole.end.x + 0.06 and hole.position.y < BELT + 0.12):
			skin.box("outside/brass", origin + along * s + UP * (BELT + 0.085) + out * 0.006, Basis(along, UP, along.cross(UP)) * Basis(Vector3.BACK, PI / 4.0), Vector3(0.022, 0.022, 0.014), SEEN)
		s += 0.13


## The roof of a carriage, of leather over hoops of ash: the hoops show in it, with a seam on each, and there is a rail of brass for the trunks.
static func batten(skin: HouseSkin, part: RefCounted, top: Callable) -> void:
	var ground: Rect2 = part.ground
	var is_x: bool = part.ridge == "x"
	var long := Vector2(ground.position.x, ground.end.x) if is_x else Vector2(ground.position.y, ground.end.y)
	var half := (ground.size.y if is_x else ground.size.x) / 2.0
	var place := func(s: float, a: float, lift: float) -> Vector3:
		var at := Vector2(s, part.middle + a) if is_x else Vector2(part.middle + a, s)
		return Vector3(at.x, top.call(at.clamp(ground.position, ground.end)) + lift, at.y)
	for share: float in [0.004, 0.21, 0.47, 0.76, 0.996]:
		var path := PackedVector3Array()
		for i in 13:
			path.append(place.call(lerpf(long.x, long.y, share), lerpf(-half, half, i / 12.0), 0.008))
		skin.timber("outside/tar" if share > 0.1 and share < 0.9 else "outside/gold", path, 0.05, 0.035, Vector3.RIGHT if is_x else OUT, 0.0, SEEN, 0.2)
	for side: float in [-1.0, 1.0]:
		skin.timber("outside/gold", PackedVector3Array([place.call(long.x, side * half, -0.03), place.call(long.y, side * half, -0.03)]), 0.07, 0.05, (OUT if is_x else Vector3.RIGHT), 0.0, SEEN, 0.2)
		var rail := PackedVector3Array()
		for share: float in [0.12, 0.34, 0.6, 0.85]:
			var at: Vector3 = place.call(lerpf(long.x, long.y, share), side * half * 0.62, 0.0)
			skin.lathe("outside/brass", at - UP * 0.02, [Vector2(0.03, 0.0), Vector2(0.03, 0.03), Vector2(0.012, 0.05), Vector2(0.012, 0.2), Vector2(0.0, 0.2)], 7)
			rail.append(at + UP * 0.18)
		skin.timber("outside/brass", rail, 0.024, 0.024, UP, 0.0, SEEN, 0.1)


## Two treads of iron that fold, before the door of a carriage: [param foot] is under its sill.
func build_coach_step(foot: Vector3, along: Vector3, out: Vector3, wide: float) -> void:
	var basis := Basis(along, UP, along.cross(UP))
	for i in 2:
		var high := HousePlan.PLINTH * (2 - i) / 2.0 - 0.015
		var deep := 0.42 + 0.34 * i
		shape._block_of(foot + out * (deep + 0.1) / 2.0 + UP * (high - 0.4), along, Vector3(wide + 0.1, 0.8, deep + 0.1), "outside/mortar")
		skin.box("outside/tar", foot + out * (deep - 0.15) + UP * (high - 0.018), basis, Vector3(wide * (0.74 + 0.1 * i), 0.034, 0.32), SEEN, 0.0, 0)
		for side: float in [-1.0, 1.0]:
			skin.timber("outside/iron", PackedVector3Array([foot + along * side * wide * 0.33 + UP * (HousePlan.PLINTH - 0.05), foot + along * side * wide * 0.33 + out * (deep - 0.1) + UP * (high - 0.04)]), 0.03, 0.02, along)


## A door of a carriage (on_door: "crest"): its upper half is glass, and on the lower one are the arms of somebody else, with a lion that looks back.
func paint_crest(leaf: HouseSkin, foot: Vector3, along: Vector3, out: Vector3, wide: float, high: float) -> void:
	var basis := Basis(along, UP, along.cross(UP))
	var facing := signf(basis.z.dot(out))
	var glass := Vector3(wide * 0.66, high * 0.3, 0.02)
	var at := foot + UP * high * 0.7
	leaf.box("inside/iron", at + out * 0.004, basis, glass, SEEN, 0.9)
	for side: float in [-1.0, 1.0]:
		leaf.box("inside/brass", at + along * side * (glass.x / 2.0 + 0.02) + out * 0.014, basis, Vector3(0.04, glass.y + 0.08, 0.026), SEEN)
		leaf.box("inside/brass", at + UP * side * (glass.y / 2.0 + 0.02) + out * 0.014, basis, Vector3(glass.x + 0.08, 0.04, 0.026), SEEN)
	# What light there is in it.
	for i in 2:
		leaf.face("inside/blue", _turned(PackedVector3Array([at + along * (-0.2 + 0.16 * i) * wide - UP * glass.y * 0.46 + out * 0.0155, at + along * (-0.12 + 0.14 * i) * wide - UP * glass.y * 0.46 + out * 0.0155, at + along * (0.1 + 0.14 * i) * wide + UP * glass.y * 0.46 + out * 0.0155,
				at + along * (0.02 + 0.16 * i) * wide + UP * glass.y * 0.46 + out * 0.0155]), facing), out, along, at, SEEN)
	at = foot + UP * high * 0.36 + out * 0.016
	var shield := PackedVector3Array()
	for point: Vector2 in [Vector2(-0.15, 0.17), Vector2(0.15, 0.17), Vector2(0.15, 0.0), Vector2(0.1, -0.11), Vector2(0.0, -0.19), Vector2(-0.1, -0.11), Vector2(-0.15, 0.0)]:
		shield.append(at + along * point.x + UP * point.y)
	leaf.face("inside/brass", _turned(shield, facing), out, along, at, SEEN)
	var inner := PackedVector3Array()
	for point in shield:
		inner.append(at + (point - at) * 0.84 + out * 0.004)
	leaf.face("inside/red", _turned(inner, facing), out, along, at, SEEN)
	# The lion, as a heap of pieces of gold: body, head, legs and a tail.
	for piece: Array in [[Vector2(0.0, 0.0), Vector2(0.13, 0.055), 0.5], [Vector2(-0.045, 0.07), Vector2(0.065, 0.06), 0.2], [Vector2(0.055, -0.065), Vector2(0.03, 0.09), 0.15], [Vector2(0.01, -0.075), Vector2(0.026, 0.08), -0.2],
			[Vector2(-0.06, 0.01), Vector2(0.08, 0.024), 0.3], [Vector2(0.075, 0.06), Vector2(0.02, 0.11), -0.35]]:
		leaf.box("inside/brass", at + along * piece[0].x + UP * piece[0].y + out * 0.009, basis * Basis(Vector3.BACK, piece[2]), Vector3(piece[1].x, piece[1].y, 0.008), SEEN)


static func _turned(points: PackedVector3Array, facing: float) -> PackedVector3Array:
	if facing < 0.0:
		points.reverse()
	return points


# -- Hearths --------------------------------------------------------------------

## A stove of iron on a slab, where others have a hearth, with its little door open; the pipe goes out through the wall behind it.
func build_stove(hearth: HousePlan.Hearth) -> void:
	skin.hand = hearth.room.hand
	var at := _stove_at(hearth)
	var way2: Vector2 = HousePlan.WAYS[hearth.side]
	var out := -Vector3(way2.x, 0.0, way2.y)
	var along := UP.cross(out)
	var basis := Basis(along, UP, out)
	skin.lump("inside/stone", at + UP * 0.03, basis, Vector3(1.25, 0.1, 0.84), 0.03, 0.006, SEEN)
	shape._block_of(at + UP * 0.045, along, Vector3(1.2, 0.07, 0.8), "inside/flags")
	shape._block_of(at + UP * 0.55, along, Vector3(0.74, 1.0, 0.56), "inside/flags")
	for side: float in [-1.0, 1.0]:
		for deep: float in [-1.0, 1.0]:
			skin.timber("inside/iron", PackedVector3Array([at + along * side * 0.3 + out * deep * 0.19 + UP * 0.07, at + along * side * 0.24 + out * deep * 0.16 + UP * 0.24]), 0.045, 0.045, out, 0.3)
		skin.box("inside/iron", at + along * side * 0.33 + UP * 0.53, basis, Vector3(0.05, 0.6, 0.5), SEEN, 0.3)
		skin.box("inside/iron", at + along * side * 0.25 + UP * 0.53 + out * 0.235, basis, Vector3(0.14, 0.6, 0.035), SEEN, 0.4)
	skin.box("inside/iron", at + UP * 0.24, basis, Vector3(0.7, 0.05, 0.54), SEEN, 0.3)
	skin.box("inside/iron", at + UP * 0.53 - out * 0.23, basis, Vector3(0.66, 0.6, 0.04), SEEN, 0.9)
	skin.box("inside/iron", at + UP * 0.855, basis, Vector3(0.8, 0.06, 0.6), SEEN, 0.2)
	skin.box("inside/iron", at + UP * 0.77 + out * 0.235, basis, Vector3(0.4, 0.13, 0.035), SEEN, 0.5)
	# The door of it, as wide open as it goes, and a kettle that is nearly on the boil.
	skin.box("inside/iron", at + along * 0.27 + UP * 0.47 + out * 0.4, Basis(UP, 0.25) * basis, Vector3(0.022, 0.42, 0.33), SEEN, 0.3)
	skin.lathe("inside/brass", at + UP * 0.885 - along * 0.2 + out * 0.08, [Vector2(0.0, 0.0), Vector2(0.11, 0.0), Vector2(0.13, 0.05), Vector2(0.115, 0.12), Vector2(0.06, 0.17), Vector2(0.02, 0.18), Vector2(0.02, 0.21), Vector2(0.0, 0.215)], 12)
	skin.timber("inside/iron", PackedVector3Array([at + UP * 1.02 - along * 0.3 + out * 0.08, at + UP * 1.13 - along * 0.2 + out * 0.08, at + UP * 1.02 - along * 0.1 + out * 0.08]), 0.016, 0.016, out)
	shape.strengths.append(0.45)
	shape.fires.append(Transform3D(basis.scaled_local(Vector3(0.62, 0.62, 0.7)), at + UP * 0.235 + out * 0.11))
	# The pipe: up, and out.
	var bend := at + along * 0.14 + UP * 1.62 - out * 0.05
	skin.lathe("inside/iron", at + along * 0.14 + UP * 0.88 - out * 0.05, [Vector2(0.1, 0.0), Vector2(0.1, 0.05), Vector2(0.08, 0.06), Vector2(0.08, 0.74), Vector2(0.0, 0.8)], 12, UP, 0.4)
	skin.lathe("inside/iron", bend + out * 0.07, [Vector2(0.0, 0.0), Vector2(0.07, 0.02), Vector2(0.08, 0.06), Vector2(0.08, 0.95)], 12, -out, 0.4)


func _stove_at(hearth: HousePlan.Hearth) -> Vector3:
	var middle := hearth.rect.get_center()
	return Vector3(middle.x, hearth.room.y, middle.y)


## The pipe of that outside: out of a window that somebody has given up for it, with a sheet of iron in the place of one pane, and up past the eaves.
func build_pipe(hearth: HousePlan.Hearth) -> void:
	skin.hand = hearth.room.hand
	var way2: Vector2 = HousePlan.WAYS[hearth.side]
	var out := Vector3(way2.x, 0.0, way2.y)
	var along := UP.cross(-out)
	var wall := absf(HousePlan._edge(hearth.room.block.outer(), hearth.side)) + 0.012
	var inside := _stove_at(hearth) + along * 0.14 + UP * 1.62
	var at := Vector3(inside.x if out.x == 0.0 else out.x * wall, inside.y, inside.z if out.z == 0.0 else out.z * wall)
	var basis := Basis(along, UP, along.cross(UP))
	var middle := at + along * 0.2 - UP * 0.1
	for x: float in [-0.46, 0.0, 0.46]:
		skin.box("outside/timber", middle + along * x + out * 0.05, basis, Vector3(0.07, 0.96, 0.08), SEEN, 0.0, 1)
	for y: float in [-0.46, 0.0, 0.46]:
		skin.box("outside/timber", middle + UP * y + out * 0.05, basis, Vector3(1.0, 0.06, 0.075), SEEN, 0.0, 0)
	skin.box("outside/iron", middle + out * 0.02, basis, Vector3(0.94, 0.92, 0.02), SEEN, 0.6)
	for pane: Vector2 in [Vector2(0.23, 0.23), Vector2(0.23, -0.23), Vector2(-0.23, -0.23)]:
		skin.box("outside/tar", middle + along * pane.x + UP * pane.y + out * 0.033, basis, Vector3(0.4, 0.4, 0.008), SEEN)
	skin.lathe("outside/iron", at + out * 0.03, [Vector2(0.16, 0.0), Vector2(0.155, 0.02), Vector2(0.085, 0.03), Vector2(0.085, 0.3), Vector2(0.06, 0.36), Vector2(0.0, 0.38)], 12, out, 0.3)
	var roof: RefCounted = shape._roof_of[hearth.room.block]
	var eaves: Rect2 = roof.parts[0].ground
	for part: RefCounted in roof.parts:
		eaves = eaves.merge(part.ground)
	# Past what hangs over, so that it goes up beside that.
	var far: float = maxf(absf(HousePlan._edge(eaves, hearth.side)) - wall + 0.14, 0.3)
	skin.lathe("outside/iron", at + out * 0.3, [Vector2(0.085, 0.0), Vector2(0.085, far - 0.24)], 12, out, 0.3)
	var foot := at + out * far
	var highest := 0.0
	for other in plan.blocks:
		highest = maxf(highest, other.plate + other.pitch * minf(other.rect.size.x, other.rect.size.y) / 2.0)
	var high := highest + 0.75 - foot.y
	skin.lathe("outside/iron", foot - UP * 0.1, [Vector2(0.0, 0.0), Vector2(0.08, 0.015), Vector2(0.088, 0.1), Vector2(0.088, high * 0.5), Vector2(0.1, high * 0.5), Vector2(0.1, high * 0.5 + 0.06), Vector2(0.088, high * 0.5 + 0.07), Vector2(0.088, high + 0.1)], 12, UP, 0.3)
	skin.lathe("outside/iron", foot + UP * (high + 0.07), [Vector2(0.17, 0.0), Vector2(0.18, 0.02), Vector2(0.0, 0.13)], 12, UP, 0.5)
	for i in 3:
		var turn := TAU * i / 3.0
		skin.box("outside/iron", foot + UP * (high + 0.04) + Vector3(cos(turn), 0.0, sin(turn)) * 0.085, Basis.IDENTITY, Vector3(0.012, 0.12, 0.012), SEEN)
	skin.timber("outside/iron", PackedVector3Array([foot + UP * high * 0.55, foot - out * far + UP * (high * 0.55 + 0.05)]), 0.02, 0.02, UP)
	shape.smokes.append(skin.bend(foot + UP * (high + 0.12)))


## A copper to boil linen in, as large as a bath: a ring of stones with the fire under it, and the chimney on its back.
func build_copper(hearth: HousePlan.Hearth, clad: Callable) -> void:
	skin.hand = hearth.room.hand
	var room := hearth.room
	var how: Array = shape._wall_of(hearth.rect, HousePlan.OPPOSITE[hearth.side])
	var out := -(how[2] as Vector3)
	var along: Vector3 = how[1]
	var span: Vector2 = how[3]
	var middle := (span.x + span.y) / 2.0
	var front: Vector3 = how[0]
	var deep := absf(_flat(out).dot(hearth.rect.size))
	const HIGH := 0.86
	const BACK := 0.34
	var hole := Rect2(middle - 0.36, room.y, 0.72, 0.5)
	var flat := func(_s: float) -> float: return room.y + HIGH
	var soot := func(at: Vector3) -> float: return 0.6 * (1.0 - smoothstep(0.1, 0.6, absf((at - front).dot(along) - middle)))
	var holes: Array[Rect2] = [hole]
	clad.call("stones", front, along, out, span, room.y, flat, holes, soot)
	var none: Array[Rect2] = []
	var up := func(s: float) -> float: return minf(room.high + room.y - HousePlan.BOARDS if not shape._is_top(room) else 99.0, plan.ceiling(room, _flat(front - out * (deep - BACK) + along * s)) + 0.03)
	clad.call("plaster", front - out * (deep - BACK), along, out, span, room.y + HIGH - 0.05, up, none, soot)
	for end: float in [span.x, span.y]:
		var looks := along * (-1.0 if end == span.x else 1.0)
		var beside := front + along * end - out * deep
		clad.call("stones", beside, out, looks, Vector2(0.0, deep), room.y, flat, none)
		clad.call("plaster", beside, out, looks, Vector2(0.0, BACK), room.y + HIGH - 0.05, func(_s: float) -> float: return up.call(end), none)
	# Its hole, with the fire, and the slab that the copper hangs in.
	var back := front - out * 0.6
	var a := along * hole.position.x
	var b := along * hole.end.x
	var low := UP * room.y
	var far := UP * (room.y + 0.55)
	skin.face("inside/mortar", PackedVector3Array([back + a + low, back + b + low, back + b + far, back + a + far]), out, along, back, HouseSkin.ALL, 0.95)
	skin.face("inside/mortar", PackedVector3Array([front + a + low, back + a + low, back + a + far, front + a + far]), along, out, back, HouseSkin.ALL, 0.8)
	skin.face("inside/mortar", PackedVector3Array([front + b + low, back + b + low, back + b + far, front + b + far]), -along, out, back, HouseSkin.ALL, 0.8)
	skin.face("inside/iron", PackedVector3Array([front + a + far, front + b + far, back + b + far, back + a + far]), Vector3.DOWN, along, back, HouseSkin.ALL, 1.0)
	skin.face("inside/flags", PackedVector3Array([front + a + low + UP * 0.03, front + b + low + UP * 0.03, back + b + low + UP * 0.03, back + a + low + UP * 0.03]), UP, along, back, HouseSkin.ALL, 0.7)
	var basis := Basis(along, UP, along.cross(UP))
	var on := front + along * middle - out * ((deep - BACK) / 2.0 - 0.02) + UP * (room.y + HIGH)
	skin.box("inside/flags", on, basis, Vector3(span.y - span.x + 0.08, 0.07, deep - BACK + 0.1), SEEN)
	skin.lathe("inside/brass", on - UP * 0.02, [Vector2(0.3, 0.0), Vector2(0.33, 0.12), Vector2(0.37, 0.24), Vector2(0.4, 0.25), Vector2(0.405, 0.275), Vector2(0.38, 0.285), Vector2(0.34, 0.26), Vector2(0.3, 0.16), Vector2(0.0, 0.15)], 20)
	skin.lathe("inside/limewash", on + UP * 0.16, [Vector2(0.315, 0.0), Vector2(0.28, 0.02), Vector2(0.14, 0.045), Vector2(0.0, 0.03)], 14)
	# Its lid beside it against the wall, and the stick that nobody else may use.
	var lid := front + along * (span.y - 0.3) - out * (deep - BACK - 0.04) + UP * (room.y + HIGH + 0.38)
	skin.lathe("inside/boards", lid, [Vector2(0.0, 0.0), Vector2(0.33, 0.0), Vector2(0.33, 0.03), Vector2(0.0, 0.03)], 16, (out + UP * 0.16).normalized())
	skin.timber("inside/timber", PackedVector3Array([on + along * 0.2 + UP * 0.1 + out * 0.1, on + along * 0.62 + UP * 0.75 - out * 0.12]), 0.035, 0.035, out)
	shape._block_of(on + UP * 0.1, along, Vector3(0.8, 0.3, deep - BACK), "inside/flags")
	shape.strengths.append(clampf(sqrt(room.rect.get_area()) / 7.0, 0.5, 1.0))
	var fire := front + along * middle - out * 0.3 + UP * (room.y + 0.05)
	shape.fires.append(Transform3D(Basis(out.cross(UP) * -1.0, UP, out).scaled_local(Vector3(0.85, 0.7, 0.9)), fire))
	for i in 3:
		var turned := along.rotated(UP, [-0.2, 0.3, 0.06][i])
		var log_at: Vector3 = fire + out * [0.09, -0.07, 0.01][i] + UP * [0.06, 0.06, 0.15][i]
		skin.timber("inside/timber", PackedVector3Array([log_at - turned * 0.27, log_at + turned * 0.27]), 0.1, 0.1, UP, 0.75)


# -- Who lives there ------------------------------------------------------------

## Combs of horn that hang on threads behind the window of [param room], [param count] of them, each as wide as the piece was.
func _hang_combs(room: HousePlan.Room, count: int) -> void:
	for opening in plan.openings_of(room):
		if opening.kind != "window":
			continue
		skin.hand = room.hand
		var along := Vector3.RIGHT if opening.along == "x" else Vector3.BACK
		var into := (Vector3.FORWARD if opening.along == "x" else Vector3.LEFT) * (1.0 if opening.rooms[1] == null else -1.0)
		var basis := Basis(along, UP, along.cross(UP))
		var head := (Vector3(0.0, 0.0, opening.at) if opening.along == "x" else Vector3(opening.at, 0.0, 0.0)) + along * opening.middle + UP * (opening.y + opening.high) + into * 0.07
		for i in count:
			var size := COMB * skin.rng.randf_range(0.8, 1.35)
			var at := head + along * ((i + 0.5) / count - 0.5 + _astray(0.03)) * opening.wide - UP * (0.16 + opening.high * 0.62 * skin.rng.randf())
			var turned := basis * Basis(Vector3.BACK, _astray(0.12))
			var name: String = ["inside/reed", "inside/boards", "inside/limewash"][skin.rng.randi() % 3]
			skin.box(name, at, turned, Vector3(size.x, size.y * 0.4, 0.008), SEEN)
			var teeth := 9
			for k in teeth:
				var x := (float(k) / (teeth - 1) - 0.5) * (size.x - 0.012)
				var a := turned * Vector3(x - 0.0045, -size.y * 0.18, 0.0)
				var b := turned * Vector3(x + 0.0045, -size.y * 0.18, 0.0)
				var down := turned * Vector3(0.0, -size.y * (0.62 if k > 0 and k < teeth - 1 else 0.66), 0.0)
				for way: float in [-1.0, 1.0]:
					var off := turned.z * 0.003 * way
					skin.face(name, PackedVector3Array([at + a + off, at + b + off, at + b + down + off, at + a + down + off]), turned.z * way, along, at, SEEN)
			skin.box("inside/rope", (at + head * Vector3(0, 1, 0) + at * Vector3(1, 0, 1)) / 2.0 + UP * size.y * 0.1, Basis.IDENTITY, Vector3(0.004, head.y - at.y - size.y * 0.2, 0.004), SEEN)
		return


## The numbers that are still on the boards of an old stand, in the wall of [param room] at [param side], from [param from] to [param to]: each is white, where somebody's back wore it least, and a board or two he nailed on upside down.
func _number_seats(room: HousePlan.Room, side: String, from: int, to: int) -> void:
	var is_in := side.begins_with("in ")
	var at := side.trim_prefix("in ")
	var how: Array = shape._wall_of(room.rect if is_in else room.block.outer(), at)
	var looks: Vector3 = how[2] * (1.0 if is_in else -1.0)
	var along: Vector3 = UP.cross(looks)
	var holes: Array[Rect2] = []
	for opening in plan.openings_of(room):
		if shape._is_on(opening, room, at):
			holes.append(Rect2(opening.middle - opening.wide / 2.0, opening.y, opening.wide, opening.high).grow(0.14))
	# What is nailed on the sides comes further out of the wall than behind.
	var off := 0.04 if is_in else (0.17 if at == "back" else 0.33)
	skin.hand = room.hand
	var rows: Array = [0.98, 1.4, 0.56] if not is_in else [1.02, 1.42]
	var number := from
	var row := 0
	while number <= to and row < 8:
		var y: float = room.y * float(is_in) + rows[row % rows.size()] + _astray(0.03)
		var turned := 0.0 if row % 3 != 1 else PI
		var s: float = how[3].x + skin.rng.randf_range(0.3, 0.55)
		while s < how[3].y - 0.25 and number <= to:
			var there: Vector3 = how[0] + how[1] * s + UP * y
			if not holes.any(func(hole: Rect2) -> bool: return hole.has_point(Vector2(s, y))) and y < plan.ceiling(room, _flat(how[0] + how[1] * s).clamp(room.rect.position, room.rect.end)) - 0.25:
				var lies := Transform3D(Basis(along, UP, looks) * Basis(Vector3.BACK, turned + _astray(0.02)), there + looks * off)
				skin.letters("inside/enamel" if is_in else "outside/enamel", str(number), lies, 0.19 if not is_in else 0.16)
				number += 1
			s += skin.rng.randf_range(0.5, 0.56)
		row += 1
