extends "res://tools/plots/plot_punctual.gd"
## What stands round a grand house (#504; docs/design/plots.md, "Round a grand house"): stables, clipped yews, a round dovecote, what one mounts a horse from, and the piers of a gate for carriages.
##
## The things are things as all others (THINGS in plot_things.gd names them too).

const LIME := "outside/limewash"
const CUT_STONE := "outside/cut"
const SLATES := "outside/slate"
## The darkest green of a garden, and what is between it.
const YEW := Color(0.25, 0.38, 0.22)
const IN_YEW := Color(0.085, 0.125, 0.055)
## A box for one horse: how wide and deep it is, how thick its walls are, how high to the eaves, and its door, which the tallest goes through with a saddle on the arm.
const BOX := Vector2(3.3, 4.3)
const BOX_WALL := 0.34
const BOX_EAVES := 3.15
const BOX_DOOR := Vector2(1.5, 2.68)
const BOX_FOOT := 1.6
const BOX_RISES := 0.84
## How far the way up to each door reaches, and how far down.
const BOX_RAMP := Vector2(2.7, 1.2)


# -- Stables ------------------------------------------------------------------------------

## A piece of a limed wall between two places seen from above, from one height to another: a little hollow, its edges gone soft.
func _wall(from: Vector2, to: Vector2, low: float, high: float, thick := BOX_WALL) -> void:
	var way := (to - from).normalized()
	var flat := Vector3(way.x, 0, way.y)
	var middle := (from + to) / 2.0
	skin.lump(LIME, Vector3(middle.x, (low + high) / 2.0, middle.y), Basis(flat, UP, flat.cross(UP)), Vector3(from.distance_to(to), high - low, thick), 0.045, 0.014, HouseSkin.SEEN, 0.0, 0.7)


## Stables under one roof of slate, for as many horses as it has "boxes" (4). Each has a door in two halves that stands open: they are out. "names": what is on the brass beside each door; "shoes": over how many of them hang
## the shoes of one that won.
func _stable(how: Dictionary) -> void:
	var boxes: int = how.get("boxes", 4)
	var names: Array = how.get("names", [])
	var shoes: int = how.get("shoes", 0)
	var deep := BOX.y / 2.0
	var ends := PackedFloat32Array([0.0])
	for i in boxes:
		ends.append(ends[-1] + BOX.x + off(0.16))
	var long := ends[-1] + BOX_WALL
	for i in ends.size():
		ends[i] -= ends[-1] / 2.0 if i < ends.size() - 1 else 0.0
	ends[-1] = -ends[0]
	var left := ends[0] - BOX_WALL / 2.0
	var right := ends[-1] + BOX_WALL / 2.0
	var ridge := BOX_EAVES + (deep + BOX_WALL) * BOX_RISES
	# The back, in pieces as the years made them, and the two ends with their gables.
	for i in boxes:
		_wall(Vector2(ends[i] - 0.06, -deep - BOX_WALL / 2.0), Vector2(ends[i + 1] + 0.06, -deep - BOX_WALL / 2.0), -BOX_FOOT, BOX_EAVES + 0.03)
	solid(Vector3(0, BOX_EAVES / 2.0, -deep - BOX_WALL / 2.0), Vector3(long, BOX_EAVES + 1.2, BOX_WALL))
	for side: float in [-1.0, 1.0]:
		var x := left + BOX_WALL / 2.0 if side < 0.0 else right - BOX_WALL / 2.0
		_wall(Vector2(x, -deep - BOX_WALL), Vector2(x, deep + BOX_WALL), -BOX_FOOT, BOX_EAVES)
		solid(Vector3(x, BOX_EAVES / 2.0, 0), Vector3(BOX_WALL, BOX_EAVES + 1.2, deep * 2.0 + BOX_WALL * 2.0))
		for face: float in [-1.0, 1.0]:
			skin.face(LIME, PackedVector3Array([Vector3(x + face * BOX_WALL * 0.46, BOX_EAVES - 0.04, -deep - BOX_WALL), Vector3(x + face * BOX_WALL * 0.46, BOX_EAVES - 0.04, deep + BOX_WALL), Vector3(x + face * BOX_WALL * 0.46, ridge - 0.02, 0)]),
					Vector3(face, 0, 0), Vector3.BACK, Vector3.ZERO, HouseSkin.SEEN)
		# A round hole in the gable, for the owl.
		lathe(CUT_STONE, Vector3(x + side * BOX_WALL * 0.4, BOX_EAVES + 0.72, 0), [Vector2(0.15, 0.0), Vector2(0.27, 0.0), Vector2(0.26, 0.09), Vector2(0.16, 0.1), Vector2(0.15, 0.0)], 14, Vector3(side, 0, 0))
		tint(SOOT, func() -> void: _disc(MATTE, Vector3(x + side * BOX_WALL * 0.48, BOX_EAVES + 0.72, 0), 0.17, Vector3(side, 0, 0)))
	_stable_roof(left, right, deep + BOX_WALL, ridge)
	for i in boxes:
		_stable_box(ends[i], ends[i + 1], deep, str(names[i]) if i < names.size() else "", i < shoes, i == 0)
	_quoins(left, right, deep + BOX_WALL)
	for z: float in [-1.0, 1.0]:
		solid(Vector3((left + right) / 2.0, (BOX_EAVES + ridge) / 2.0 + 0.15, z * (deep + 0.3) / 2.0), Vector3(long + 0.5, 0.14, (deep + 0.8) * sqrt(1.0 + BOX_RISES * BOX_RISES)), Basis(Vector3.RIGHT, z * atan(BOX_RISES)))


## Slates on rafters, over what is from [param left] to [param right] and [param deep] to each side.
func _stable_roof(left: float, right: float, deep: float, ridge: float) -> void:
	var count := roundi((right - left) / 1.15)
	for i in count + 1:
		var x := lerpf(left + 0.1, right - 0.1, float(i) / count) + off(0.05)
		for z: float in [-1.0, 1.0]:
			beam(Vector3(x, BOX_EAVES - 0.3 * BOX_RISES - 0.03, z * (deep + 0.3)), Vector3(x, ridge - 0.06, 0), 0.1, 0.13, Vector3.RIGHT)
		if i % 3 == 1:
			beam(Vector3(x, BOX_EAVES + 0.02, -deep + 0.1), Vector3(x, BOX_EAVES + 0.02, deep - 0.1), 0.17, 0.19, Vector3.RIGHT)
	# What the slates are nailed on: from below one sees boards.
	for z: float in [-1.0, 1.0]:
		var down := Vector3(0, -BOX_RISES, z).normalized()
		var out := Vector3(0, 1, z * BOX_RISES).normalized()
		var far := (deep + 0.34) * sqrt(1.0 + BOX_RISES * BOX_RISES)
		var s := 0.0
		while s < far - 0.05:
			var wide := minf(rng.randf_range(0.19, 0.3), far - s)
			var at := Vector3(0, ridge + 0.02, 0) + down * (s + wide / 2.0) + out * 0.005
			board(BOARDS, at + Vector3(left - 0.14, 0, 0), at + Vector3(right + 0.14, 0, 0), wide - 0.006, 0.024, down)
			s += wide
	for z: float in [-1.0, 1.0]:
		_slates(left - 0.17, right + 0.17, z, (deep + 0.4) * sqrt(1.0 + BOX_RISES * BOX_RISES), ridge + 0.045)
	var line := PackedVector3Array()
	for i in 6:
		line.append(Vector3(lerpf(left - 0.18, right + 0.18, i / 5.0), ridge + 0.07 + off(0.012), off(0.01)))
	pole(SLATES, line, [0.07, 0.066], 6)


## One side of a roof of slates, [param far] metres down from a ridge that is [param high]: each slate with only what one sees of it, as there are hundreds.
func _slates(left: float, right: float, side: float, far: float, high: float) -> void:
	const THICK := 0.026
	const ROWS := 9
	var down := Vector3(0, -BOX_RISES, side).normalized()
	var out := Vector3(0, 1, side * BOX_RISES).normalized()
	var s := 0.0
	for i in ROWS:
		# The rows are wide at the eaves and narrow at the ridge.
		var row := far / ROWS * (0.8 + 0.4 * (i + 0.5) / ROWS)
		var x := left
		while x < right - 0.02:
			var wide := rng.randf_range(0.28, 0.52)
			if right - x - wide < 0.2:
				wide = right - x
			var hangs := off(0.012)
			var from := Vector3(x + 0.003, high, 0) + down * maxf(s - 0.06, 0.0) + out * 0.026
			var to := Vector3(x + 0.003, high, 0) + down * (s + row + hangs) + out * (THICK * 2.0 + off(0.004))
			var along := Vector3((wide - 0.006), 0, 0)
			var thick := out * THICK
			var own := skin.piece()
			var starts := Vector3(rng.randf(), rng.randf(), rng.randf()) * 3.0
			skin.face(SLATES, PackedVector3Array([from, from + along, to + along, to]), out, Vector3.RIGHT, starts, HouseSkin.SEEN, 0.0, PackedVector3Array(), own)
			skin.face(SLATES, PackedVector3Array([to, to + along, to + along - thick, to - thick]), down, Vector3.RIGHT, starts, HouseSkin.SEEN, 0.0, PackedVector3Array(), own)
			for end: float in [0.0, 1.0]:
				skin.face(SLATES, PackedVector3Array([from + along * end, to + along * end, to + along * end - thick]), Vector3(end * 2.0 - 1.0, 0, 0), down, starts, HouseSkin.SEEN, 0.0, PackedVector3Array(), own)
			x += wide
		s += row


## The front of one box, from the middle of one wall to that of the next, and what is in it.
func _stable_box(from: float, to: float, deep: float, named: String, has_shoes: bool, is_first: bool) -> void:
	var z := deep + BOX_WALL / 2.0
	var middle := (from + to) / 2.0 + off(0.14)
	var half := BOX_DOOR.x / 2.0
	var high := BOX_DOOR.y + off(0.03)
	_wall(Vector2(from - 0.04, z), Vector2(middle - half - 0.13, z), -BOX_FOOT, BOX_EAVES)
	_wall(Vector2(middle + half + 0.13, z), Vector2(to + 0.04, z), -BOX_FOOT, BOX_EAVES)
	_wall(Vector2(middle - half - 0.3, z), Vector2(middle + half + 0.3, z), high + 0.2, BOX_EAVES + 0.02)
	_wall(Vector2(middle - half - 0.3, z), Vector2(middle + half + 0.3, z), -BOX_FOOT, -0.02)
	solid(Vector3((from + middle - half) / 2.0, BOX_EAVES / 2.0, z), Vector3(middle - half - from, BOX_EAVES + 1.2, BOX_WALL))
	solid(Vector3((to + middle + half) / 2.0, BOX_EAVES / 2.0, z), Vector3(to - middle - half, BOX_EAVES + 1.2, BOX_WALL))
	solid(Vector3(middle, (high + BOX_EAVES) / 2.0 + 0.05, z), Vector3(BOX_DOOR.x, BOX_EAVES - high + 0.1, BOX_WALL))
	# Cut stone round the door, long and short by turns, and one over it.
	for side: float in [-1.0, 1.0]:
		var y := 0.0
		var is_long := rng.randf() < 0.5
		while y < high - 0.05:
			var up := minf(rng.randf_range(0.3, 0.46), high - y)
			if high - y - up < 0.16:
				up = high - y
			var wide := 0.34 if is_long else 0.21
			lump(CUT_STONE, Vector3(middle + side * (half + wide / 2.0), y + up / 2.0, z), Vector3(wide, up - 0.012, BOX_WALL + 0.05), 0.02, 0.006)
			is_long = not is_long
			y += up
	lump(CUT_STONE, Vector3(middle + off(0.03), high + 0.11, z), Vector3(BOX_DOOR.x + 0.66, 0.24, BOX_WALL + 0.06), 0.025, 0.008)
	lump(CUT_STONE, Vector3(middle, -0.16, z), Vector3(BOX_DOOR.x + 0.2, 0.36, BOX_WALL + 0.12), 0.05, 0.012)
	_stable_ramp(middle, half + 0.24, z + BOX_WALL / 2.0 + 0.03)
	_stable_leaves(middle, half, high, z + BOX_WALL / 2.0)
	# Who lives there.
	if not named.is_empty():
		var at := Vector3(middle - half - 0.68, 1.68 + off(0.02), z + BOX_WALL / 2.0 + 0.012)
		var wide := 0.5
		box(BRASS, at, Vector3(wide, 0.13, 0.012), Basis(Vector3.BACK, off(0.012)))
		cut(named, Transform3D(Basis.IDENTITY, at + Vector3(0, 0, 0.008)), Vector2(wide, 0.13), 0.052)
	if has_shoes:
		for i in rng.randi_range(1, 3):
			_horseshoe(Vector3(middle + (i - 1) * 0.24 + off(0.03), high + 0.34 + off(0.015), z + BOX_WALL / 2.0 + 0.018), off(0.16))
	_in_stable(from, to, deep, is_first)


## The way up to a door where the land falls off along the row: a horse doesn't take steps. On flat land all of it is in the ground.
func _stable_ramp(middle: float, half: float, z: float) -> void:
	var far := z + BOX_RAMP.x
	var left := Vector3(middle - half, -0.03, z)
	var right := Vector3(middle + half, -0.03, z)
	var along := Vector3(0, -BOX_RAMP.y, BOX_RAMP.x)
	var out := Vector3(0, BOX_RAMP.x, BOX_RAMP.y).normalized()
	skin.face(STONE, PackedVector3Array([left, right, right + along, left + along]), out, Vector3.RIGHT, Vector3.ZERO, HouseSkin.SEEN)
	for side: float in [-1.0, 1.0]:
		var top := left if side < 0.0 else right
		skin.face(STONE, PackedVector3Array([top, top + along, top + Vector3(0, -BOX_RAMP.y, 0)]), Vector3(side, 0, 0), Vector3.BACK, Vector3.ZERO, HouseSkin.SEEN)
		beam(top + Vector3(-side * 0.05, -0.03, 0), top + along + Vector3(-side * 0.05 + off(0.03), -0.03, 0), 0.17, 0.13, Vector3.RIGHT, CUT_STONE)
	solid(Vector3(middle, -0.03 - BOX_RAMP.y / 2.0, (z + far) / 2.0) - out * 0.15, Vector3(half * 2.0, 0.3, BOX_RAMP.length()), Basis(Vector3.RIGHT, atan2(BOX_RAMP.y, BOX_RAMP.x)))


## The two halves of a door, folded back against the wall on their hinges, and not as far as each other.
func _stable_leaves(middle: float, half: float, high: float, z: float) -> void:
	var side := 1.0
	var waist := 1.28
	# Painted again every spring.
	var age := skin.hand.age
	skin.hand.age = 0.0
	for part: Vector2 in [Vector2(0.06, waist), Vector2(waist + 0.02, high - 0.03)]:
		var turn := deg_to_rad(rng.randf_range(6.0, 13.0))
		var way := Vector3(side * cos(turn), 0, sin(turn))
		var out := Vector3(-side * sin(turn), 0, cos(turn))
		var hinge := Vector3(middle + side * (half + 0.03), 0, z + 0.07)
		var wide := half * 2.0 - 0.04
		var count := 7
		for i in count:
			var at := hinge + way * (wide * (i + 0.5) / count)
			board(PAINT, at + UP * (part.x + off(0.008)), at + UP * (part.y + off(0.008)), wide / count - 0.007, 0.032, way)
		for y: float in [part.x + 0.17, part.y - 0.17]:
			var on := hinge + out * 0.03
			box(PAINT, on + way * wide / 2.0 + UP * y, Vector3(wide - 0.06, 0.13, 0.03), Basis(way, UP, way.cross(UP)))
			box(IRON, on + out * 0.019 + way * wide * 0.36 + UP * y, Vector3(wide * 0.74, 0.045, 0.008), Basis(way, UP, way.cross(UP)))
			pole(IRON, PackedVector3Array([hinge + UP * (y - 0.06), hinge + UP * (y + 0.06)]), [0.017, 0.017], 7)
		beam(hinge + out * 0.03 + way * 0.1 + UP * (part.x + 0.24), hinge + out * 0.03 + way * (wide - 0.1) + UP * (part.y - 0.24), 0.11, 0.026, out, PAINT)
		solid(hinge + way * wide / 2.0 + UP * (part.x + part.y) / 2.0, Vector3(wide, part.y - part.x, 0.07), Basis(way, UP, way.cross(UP)))
	skin.hand.age = age


## Straw on its floor, what it eats from and out of, and the boards that it has on one side.
func _in_stable(from: float, to: float, deep: float, is_first: bool) -> void:
	var middle := (from + to) / 2.0
	tint(Color(0.3, 0.25, 0.18), func() -> void: box(MATTE, Vector3(middle, -0.1, 0), Vector3(to - from, 0.2, deep * 2.0)))
	solid(Vector3(middle, -0.1, 0), Vector3(to - from, 0.2, deep * 2.0))
	heap(STRAW, Vector3(middle, -0.03, -0.25), [Vector2(1.5, 0.0), Vector2(1.35, 0.06), Vector2(1.0, 0.09), Vector2(0.55, 0.075), Vector2(0.0, 0.07)], 0.2, 20, Vector3(0.95, 1.0, 1.2), 0.1)
	heap(STRAW, Vector3(to - 0.8 + off(0.1), 0.0, -deep + 0.75), [Vector2(0.75, 0.0), Vector2(0.6, 0.14), Vector2(0.3, 0.24), Vector2(0.0, 0.27)], 0.3, 14, Vector3(1, 1, 0.8), 0.25)
	if not is_first:
		for z: float in [-deep + 0.1, 0.0, deep - 0.1]:
			beam(Vector3(from, -0.1, z), Vector3(from, BOX_EAVES - 0.05, z), 0.14, 0.14)
		var y := 0.04
		while y < 2.15:
			var wide := rng.randf_range(0.2, 0.3)
			board(BOARDS, Vector3(from + off(0.006), y + wide / 2.0, -deep), Vector3(from + off(0.006), y + wide / 2.0, deep), wide - 0.008, 0.045, UP)
			y += wide
		beam(Vector3(from, y + 0.03, -deep), Vector3(from, y + 0.03, deep), 0.1, 0.08, UP)
		solid(Vector3(from, BOX_EAVES / 2.0, 0), Vector3(0.09, BOX_EAVES + 0.3, deep * 2.0))
	# A manger in the corner, worn by teeth, and a rack for hay over it.
	var wall := -deep + 0.28
	box(BOARDS, Vector3(from + 0.75, 0.86, wall + 0.24), Vector3(1.0, 0.28, 0.045))
	box(BOARDS, Vector3(from + 0.75, 0.74, wall), Vector3(1.0, 0.045, 0.5))
	for x: float in [0.26, 1.24]:
		box(BOARDS, Vector3(from + x, 0.84, wall), Vector3(0.045, 0.3, 0.5))
		beam(Vector3(from + x, 0.0, wall + 0.18), Vector3(from + x, 0.74, wall + 0.18), 0.09, 0.08)
	solid(Vector3(from + 0.75, 0.5, wall), Vector3(1.05, 1.0, 0.55))
	for i in 9:
		var x := from + 0.3 + i * 0.113
		pole(IRON, PackedVector3Array([Vector3(x, 1.45, -deep + 0.03), Vector3(x, 1.62, -deep + 0.22), Vector3(x, 2.02, -deep + 0.36)]), [0.009, 0.009, 0.009], 4)
	pole(IRON, PackedVector3Array([Vector3(from + 0.28, 2.02, -deep + 0.36), Vector3(from + 1.24, 2.02, -deep + 0.36)]), [0.013, 0.013], 5)
	heap(HAY, Vector3(from + 0.76, 1.58, -deep + 0.17), [Vector2(0.3, 0.0), Vector2(0.44, 0.2), Vector2(0.4, 0.4), Vector2(0.2, 0.52), Vector2(0.0, 0.55)], 0.35, 12, Vector3(1, 1, 0.34))


## Cut stones up the corners of its front, long and short by turns.
func _quoins(left: float, right: float, z: float) -> void:
	for side: float in [-1.0, 1.0]:
		var x := left if side < 0.0 else right
		var y := -0.5
		var is_long := rng.randf() < 0.5
		while y < BOX_EAVES - 0.1:
			var up := minf(rng.randf_range(0.28, 0.42), BOX_EAVES - y)
			var wide := 0.46 if is_long else 0.28
			lump(CUT_STONE, Vector3(x - side * (wide / 2.0 - 0.025), y + up / 2.0, z - 0.14), Vector3(wide, up - 0.012, 0.34), 0.022, 0.007)
			is_long = not is_long
			y += up


func _horseshoe(at: Vector3, turn: float) -> void:
	var path := PackedVector3Array()
	for i in 9:
		var a := lerpf(-0.72, PI + 0.72, i / 8.0) + PI + turn
		path.append(at + Vector3(cos(a) * 0.068, sin(a) * 0.08, 0))
	pole(IRON, path, [0.012, 0.014, 0.016, 0.017, 0.018, 0.017, 0.016, 0.014, 0.012], 6)


# -- What one gets on and off a horse with ------------------------------------------------------

## A stone to get on a horse from: two steps, and the upper was the doorstep of another house. In its middle it is as hollow as feet made it.
func _mounting_block(_how: Dictionary) -> void:
	lump(STONE, Vector3(0, -0.02, 0.28), Vector3(1.02, 0.56, 0.52), 0.06, 0.03)
	for x: float in [-0.27, 0.28]:
		lump(STONE, Vector3(x, 0.08, -0.3), Vector3(0.56, 0.76, 0.6), 0.06, 0.035)
	# The step: it is too long for what it lies on.
	var half := Vector2(0.72, 0.31)
	var chance := rng.randf() * 9.0
	var top := func(at: Vector2) -> float: return 0.63 - 0.062 * exp(-pow((at.x - 0.05) / 0.3, 2.0)) * (0.75 + 0.25 * at.y / half.y) - 0.012 * pow(absf(at.x) / half.x, 6.0) + 0.004 * sin(at.x * 9.0 + chance)
	_worn_step(CUT_STONE, Vector3(0, 0, -0.29), half, top, 0.17)
	solid(Vector3(0, 0.0, 0.28), Vector3(1.0, 0.54, 0.5))
	solid(Vector3(0, 0.2, -0.29), Vector3(1.4, 0.8, 0.6))


## A stone whose top is as high as [param top] says of (x, z), and that is so [param thick].
func _worn_step(name: String, at: Vector3, half: Vector2, top: Callable, thick: float) -> void:
	var xs := HouseSkin.lines(-half.x, half.x, 0.07)
	var zs := HouseSkin.lines(-half.y, half.y, 0.1)
	var high := func(there: Vector2) -> float: return at.y + float(top.call(there - Vector2(at.x, at.z)))
	var moved := func(marks: PackedFloat32Array, by: float) -> PackedFloat32Array:
		var all := PackedFloat32Array()
		for mark in marks:
			all.append(mark + by)
		return all
	xs = moved.call(xs, at.x)
	zs = moved.call(zs, at.z)
	skin.sheet(name, xs, zs, high, true, Callable(), HouseSkin.SEEN)
	for side: float in [-1.0, 1.0]:
		for i in xs.size() - 1:
			var z := at.z + side * half.y
			var a := Vector3(xs[i], high.call(Vector2(xs[i], z)), z)
			var b := Vector3(xs[i + 1], high.call(Vector2(xs[i + 1], z)), z)
			skin.face(name, PackedVector3Array([a, b, Vector3(b.x, at.y + 0.63 - thick, z), Vector3(a.x, at.y + 0.63 - thick, z)]), Vector3(0, 0, side), Vector3.RIGHT, Vector3.ZERO, HouseSkin.SEEN)
		for i in zs.size() - 1:
			var x := at.x + side * half.x
			var a := Vector3(x, high.call(Vector2(x, zs[i])), zs[i])
			var b := Vector3(x, high.call(Vector2(x, zs[i + 1])), zs[i + 1])
			skin.face(name, PackedVector3Array([a, b, Vector3(x, at.y + 0.63 - thick, b.z), Vector3(x, at.y + 0.63 - thick, a.z)]), Vector3(side, 0, 0), Vector3.BACK, Vector3.ZERO, HouseSkin.SEEN)


## A pump of iron, and on it a horse's head of brass, which the water comes out of. Polished every week, where a hand gets at it.
func _horse_pump(_how: Dictionary) -> void:
	lump(CUT_STONE, Vector3(0, -0.06, 0), Vector3(0.74, 0.34, 0.7), 0.05, 0.015)
	lathe(IRON, Vector3(0, 0.1, 0), [Vector2(0.2, 0.0), Vector2(0.2, 0.06), Vector2(0.13, 0.12), Vector2(0.105, 0.2), Vector2(0.1, 0.75), Vector2(0.125, 0.79), Vector2(0.125, 0.84), Vector2(0.1, 0.88), Vector2(0.105, 1.0), Vector2(0.15, 1.06), Vector2(0.14, 1.1), Vector2(0.0, 1.11)], 16)
	# The neck comes up out of it and bends over; the head hangs from that.
	var foot := Vector3(0, 1.14, -0.02)
	pole(BRASS, PackedVector3Array([foot + Vector3(0, 0, -0.03), foot + Vector3(0, 0.16, -0.045), foot + Vector3(0, 0.31, 0.0), foot + Vector3(0, 0.41, 0.085), foot + Vector3(0, 0.43, 0.15)]), [0.135, 0.12, 0.1, 0.085, 0.06], 14)
	pole(BRASS, PackedVector3Array([foot + Vector3(0, 0.455, 0.06), foot + Vector3(0, 0.415, 0.16), foot + Vector3(0, 0.33, 0.25), foot + Vector3(0, 0.24, 0.325), foot + Vector3(0, 0.2, 0.362)]), [0.062, 0.082, 0.066, 0.05, 0.042], 14)
	# The jaw, the nostrils, the eyes, and ears that are laid back.
	lump(BRASS, foot + Vector3(0, 0.33, 0.14), Vector3(0.085, 0.13, 0.15), 0.035, 0.0, Basis(Vector3.RIGHT, 0.5))
	for side: float in [-1.0, 1.0]:
		lump(BRASS, foot + Vector3(side * 0.03, 0.226, 0.375), Vector3(0.028, 0.034, 0.026), 0.011, 0.0)
		lump(IRON, foot + Vector3(side * 0.069, 0.375, 0.185), Vector3(0.016, 0.026, 0.03), 0.007, 0.0)
		pole(BRASS, PackedVector3Array([foot + Vector3(side * 0.04, 0.49, 0.06), foot + Vector3(side * 0.052, 0.545, 0.035), foot + Vector3(side * 0.05, 0.6, 0.02)]), [0.024, 0.02, 0.002], 7)
	# Its mane, lock by lock, and the spout in its mouth.
	for i in 9:
		var t := i / 8.0
		var at := foot + Vector3(off(0.008), lerpf(0.1, 0.49, t), lerpf(-0.17, 0.03, pow(t, 1.6)) + 0.008)
		lump(BRASS, at, Vector3(0.05, 0.085, 0.06), 0.02, 0.004, Basis(Vector3.RIGHT, lerpf(0.1, 1.0, t)))
	pole(IRON, PackedVector3Array([foot + Vector3(0, 0.215, 0.35), foot + Vector3(0, 0.18, 0.41), foot + Vector3(0, 0.12, 0.425)]), [0.022, 0.022, 0.024], 9)
	# The handle is at the side, where one doesn't get wet.
	pole(IRON, PackedVector3Array([Vector3(0.08, 1.02, -0.02), Vector3(0.2, 1.05, -0.04), Vector3(0.3, 1.0, -0.06), Vector3(0.36, 0.72, -0.08), Vector3(0.37, 0.48, -0.1), Vector3(0.4, 0.4, -0.1)]), [0.022, 0.02, 0.018, 0.016, 0.016, 0.02], 7)
	solid(Vector3(0, 0.6, 0), Vector3(0.42, 2.2, 0.4))


# -- In the garden -----------------------------------------------------------------------------

## A yew that is clipped every year, "high" metres (2.2) and "wide" (1.2), into a "shape": "cone", "egg", "tiers" (two balls on a skirt), or "drum" (with a knob). Two that were meant to be the same never are.
func _yew(how: Dictionary) -> void:
	var high: float = float(how.get("high", 2.2)) * (1.0 + off(0.035))
	var half: float = float(how.get("wide", 1.2)) / 2.0 * (1.0 + off(0.04))
	var shape: String = how.get("shape", "cone")
	# How wide it is, as a share of its half, at a share of its height.
	var profile: Array[Vector2] = []
	match shape:
		"egg":
			for i in 13:
				var t := i / 12.0
				profile.append(Vector2(0.78 * sqrt(maxf(1.0 - pow(absf(t - 0.38) / (0.4 if t < 0.38 else 0.62), 2.3), 0.0)) + 0.22 * (1.0 - t), t))
		"tiers":
			for i in 25:
				var t := i / 24.0
				var tier := [[0.0, 0.4, 1.0], [0.42, 0.72, 0.72], [0.74, 1.0, 0.45]].filter(func(one: Array) -> bool: return t <= one[1])[0] as Array
				var s := clampf((t - tier[0]) / (tier[1] - tier[0]), 0.0, 1.0)
				profile.append(Vector2(tier[2] * (0.24 + 0.76 * sqrt(maxf(1.0 - pow(absf(s - 0.42) / 0.58, 2.6), 0.0))) if t < 1.0 else 0.0, t))
		"drum":
			profile.assign([Vector2(0.92, 0.0), Vector2(1.0, 0.1), Vector2(0.98, 0.35), Vector2(0.94, 0.58), Vector2(0.8, 0.64), Vector2(0.4, 0.67), Vector2(0.34, 0.72), Vector2(0.44, 0.8), Vector2(0.44, 0.88), Vector2(0.3, 0.96), Vector2(0.0, 1.0)])
		_:
			profile.assign([Vector2(0.9, 0.0), Vector2(1.0, 0.07), Vector2(0.94, 0.16), Vector2(0.72, 0.42), Vector2(0.47, 0.68), Vector2(0.24, 0.89), Vector2(0.12, 0.97), Vector2(0.0, 1.0)])
	# It has a side that the wind is on, and somebody who cut from a ladder that stood a little askew.
	var from := Vector3(rng.randf(), rng.randf(), rng.randf()) * 40.0
	var aside := Vector3(off(0.05), 0, off(0.05)) * high
	var place := func(t: float, turn: float) -> Array:
		var i := 0
		while i < profile.size() - 2 and profile[i + 1].y < t:
			i += 1
		var a := profile[i]
		var b := profile[i + 1]
		var share := clampf((t - a.y) / maxf(b.y - a.y, 0.0001), 0.0, 1.0)
		var way := Vector3(cos(turn), 0, sin(turn))
		var round := half * lerpf(a.x, b.x, share) * (1.0 + 0.13 * skin._noise.get_noise_3dv(from + way * 1.3 + UP * t * 2.0))
		var slope := (b.x - a.x) * half / maxf((b.y - a.y) * high, 0.0001)
		return [way * round + UP * (t * high + 0.03) + aside * t * t, (way - UP * slope).normalized(), round]
	# Between the leaves it is dark, in rings that get as wide as it is.
	var on := skin.surface(DARK)
	var before := on.vertices.size()
	var rings: Array[PackedInt32Array] = []
	const SIDES := 12
	for i in 15:
		var t := i / 14.0
		var ring := PackedInt32Array()
		for k in SIDES:
			var there: Array = place.call(t, TAU * k / SIDES)
			var out := there[1] as Vector3
			ring.append(on.add((there[0] as Vector3) - out * minf(0.065, float(there[2]) * 0.7) - UP * (0.25 if i == 0 else 0.0), out, Vector3.RIGHT, Vector2(k, t), 0.0))
		rings.append(ring)
	for i in rings.size() - 1:
		for k in SIDES:
			var l := (k + 1) % SIDES
			skin._two(on, [rings[i][k], rings[i][l], rings[i + 1][l], rings[i + 1][k]], on.normals[rings[i][k]] + on.normals[rings[i + 1][l]])
	for i in range(before, on.vertices.size()):
		on.colors[i] = Color(IN_YEW, 0.0)
		on.others[i] = Vector2(0.0, 0.6)
	# By how much of its skin there is, so that the leaves are as many everywhere.
	var areas := PackedFloat32Array([0.0])
	for i in 40:
		areas.append(areas[-1] + maxf(float(place.call((i + 0.5) / 40.0, 0.0)[2]), 0.02) * (1.0 + absf(((place.call((i + 0.5) / 40.0, 0.0)[1]) as Vector3).y) * 2.0))
	var leafy := skin.surface(LEAVES)
	var first := leafy.vertices.size()
	leaves(ceili(TAU * half * 0.66 * high * 190.0), func() -> Array:
		var at := rng.randf() * areas[-1]
		var i := 0
		while areas[i + 1] < at:
			i += 1
		return place.call((i + rng.randf()) / 40.0, rng.randf() * TAU).slice(0, 2), 0.18, LEAVES, 0.012)
	for i in range(first, leafy.vertices.size()):
		leafy.colors[i] = Color(leafy.colors[i].r * YEW.r * 1.9, leafy.colors[i].g * YEW.g * 1.9, leafy.colors[i].b * YEW.b * 1.9, leafy.colors[i].a)
	solid_round(UP * -0.3, half * 1.5, high * 0.85 + 0.3)


## A pier of a gate that a carriage goes through, "high" metres (2.25), of cut stone on a foot, with a ball on it.
func _gate_pier(how: Dictionary) -> void:
	var high: float = how.get("high", 2.25)
	lump(CUT_STONE, Vector3(0, -0.05, 0), Vector3(0.78, 0.7, 0.78), 0.05, 0.012)
	var y := 0.3
	while y < high - 0.22:
		var up := minf(rng.randf_range(0.27, 0.4), high - 0.2 - y)
		if high - 0.2 - y - up < 0.14:
			up = high - 0.2 - y
		lump(CUT_STONE, Vector3(off(0.006), y + up / 2.0, off(0.006)), Vector3(0.58, up - 0.012, 0.58), 0.028, 0.006, Basis(UP, off(0.012)))
		y += up
	lump(CUT_STONE, Vector3(0, high - 0.12, 0), Vector3(0.74, 0.13, 0.74), 0.035, 0.005)
	lump(CUT_STONE, Vector3(0, high, 0), Vector3(0.84, 0.12, 0.84), 0.04, 0.005)
	var ball: float = float(how.get("ball", 0.25)) * (1.0 + off(0.04))
	var round: Array[Vector2] = [Vector2(0.17, 0.0), Vector2(0.11, 0.06), Vector2(0.11, 0.1)]
	for i in 9:
		var a := lerpf(-1.1, PI / 2.0, i / 8.0)
		round.append(Vector2(ball * cos(a), 0.09 + ball * (1.0 + sin(a)) - ball * (1.0 + sin(-1.1)) + 0.01))
	lathe(CUT_STONE, Vector3(0, high + 0.05, 0), round, 18)
	solid(Vector3(0, high / 2.0, 0), Vector3(0.64, high + 0.8, 0.64))


## A round house for doves: limed, a little wider at its foot, with two rows of holes that each have a stone to land on, and a hat of slates with a lantern on it that they get in by as well.
func _dovecote(how: Dictionary) -> void:
	var wide: float = how.get("wide", 2.0)
	var high: float = how.get("high", 5.0)
	var lean := Vector3(off(0.05), 0, off(0.05))
	var at := func(y: float, out: float, turn: float) -> Vector3:
		return Vector3(cos(turn), 0, sin(turn)) * (wide * (1.0 + 0.1 * pow(1.0 - clampf(y / high, 0.0, 1.0), 2.0)) + out) + UP * y + lean * y
	var profile: Array[Vector2] = []
	for i in 14:
		var y := lerpf(-1.2, high, i / 13.0)
		profile.append(Vector2(wide * (1.0 + 0.1 * pow(1.0 - clampf(y / high, 0.0, 1.0), 2.0)) * (1.0 + off(0.004)), y + 1.2))
	lathe(LIME, UP * -1.2, profile, 34, (UP + lean).normalized())
	# Two courses of cut stone round it.
	for course: Vector2 in [Vector2(0.06, 0.3), Vector2(high * 0.55, 0.15)]:
		var count := roundi(TAU * wide / 0.62)
		for i in count:
			var turn := TAU * (i + off(0.06)) / count
			var out := Vector3(cos(turn), 0, sin(turn))
			lump(CUT_STONE, at.call(course.x + off(0.01), 0.0, turn), Vector3(TAU * wide * (1.1 if course.x < 1.0 else 1.0) / count - 0.012, course.y, 0.2), 0.03, 0.01, Basis(out.cross(UP) * -1.0, UP, out))
	# The holes, and who is home.
	var doves := 0
	for row in 2:
		var count := 8 - row
		for i in count:
			var turn := TAU * (i + 0.25 + 0.5 * row + off(0.09)) / count
			var out := Vector3(cos(turn), 0, sin(turn))
			var y := high * (0.68 + 0.15 * row) + off(0.03)
			var turned := Basis(out.cross(UP) * -1.0, UP, out)
			tint(SOOT, func() -> void:
				box(MATTE, at.call(y + 0.1, 0.006, turn), Vector3(0.17, 0.2, 0.012), turned)
				_disc(MATTE, at.call(y + 0.2, 0.014, turn), 0.085, out))
			lump(CUT_STONE, at.call(y - 0.03, 0.06, turn), Vector3(0.36, 0.055, 0.22), 0.02, 0.004, turned)
			if rng.randf() < 0.34 and doves < 5:
				doves += 1
				_dove(at.call(y, 0.1, turn) + turned.x * off(0.08), turn + off(0.9))
	# A small door, for who takes the eggs out.
	var front := PI / 2.0
	for i in 4:
		board(PAINT, at.call(0.3, 0.06, front) + Vector3(0.165 * (i - 1.5), 0, 0), at.call(1.55, 0.05, front) + Vector3(0.165 * (i - 1.5), 0, 0), 0.16, 0.03, Vector3.RIGHT)
	for y: float in [0.5, 1.3]:
		box(IRON, at.call(y, 0.08, front) + Vector3(-0.05, 0, 0), Vector3(0.5, 0.045, 0.01))
	for side: float in [-1.0, 1.0]:
		for i in 3:
			lump(CUT_STONE, at.call(0.5 + 0.42 * i, 0.0, front) + Vector3(side * (0.45 if i % 2 == 0 else 0.42), 0, 0), Vector3(0.26 if i % 2 == 0 else 0.19, 0.41, 0.2), 0.025, 0.006)
	lump(CUT_STONE, at.call(1.66, 0.0, front), Vector3(1.1, 0.2, 0.22), 0.025, 0.006)
	# The hat: every ring of slates lies with its foot on the one below it.
	var tip := UP * high + lean * high
	const RINGS := 9
	var rises := wide * 1.02
	for i in RINGS:
		var low := Vector2(lerpf(wide + 0.36, 0.5, float(i) / RINGS), lerpf(-0.14, rises, float(i) / RINGS))
		var top := Vector2(lerpf(wide + 0.36, 0.5, (i + 1.25) / RINGS), lerpf(-0.14, rises, (i + 1.25) / RINGS))
		var count := maxi(9, roundi(TAU * low.x / 0.4))
		var starts := rng.randf()
		for k in count:
			var turn := TAU * (k + starts) / count
			var out := Vector3(cos(turn), 0, sin(turn))
			var a := tip + out * low.x + UP * (low.y + 0.035)
			var b := tip + out * top.x + UP * top.y
			var up := (b - a).normalized()
			var side := out.cross(UP) * -1.0
			box(SLATES, (a + b) / 2.0 + up * off(0.012), Vector3(TAU * low.x / count + 0.012, a.distance_to(b), 0.022), Basis(side, up, side.cross(up)), 0)
	lathe(BOARDS, tip + UP * -0.1, [Vector2(wide + 0.3, 0.0), Vector2(0.5, rises - 0.04)], 24)
	# The lantern stands on six posts, with a small hat of its own and a ball of brass.
	var loft := tip + UP * (rises - 0.06)
	for i in 6:
		var turn := TAU * (i + 0.2) / 6.0
		beam(loft + Vector3(cos(turn), 0, sin(turn)) * 0.4, loft + Vector3(cos(turn), 0, sin(turn)) * 0.37 + UP * 0.62, 0.075, 0.075)
	lathe(SLATES, loft + UP * 0.58, [Vector2(0.56, 0.0), Vector2(0.58, 0.035), Vector2(0.34, 0.27), Vector2(0.14, 0.56), Vector2(0.0, 0.74)], 12)
	lathe(BRASS, loft + UP * 1.27, [Vector2(0.03, 0.0), Vector2(0.03, 0.05), Vector2(0.085, 0.09), Vector2(0.105, 0.155), Vector2(0.075, 0.23), Vector2(0.012, 0.26), Vector2(0.0, 0.5)], 12)
	_dove(tip + Vector3(wide * 0.55, rises * 0.48, wide * 0.5), 2.0)
	solid_round(UP * -1.0, wide * 2.06, high + 1.0)


## A white dove that sits there, looking along [param turn].
func _dove(at: Vector3, turn: float) -> void:
	var ahead := Vector3(cos(turn), 0, sin(turn))
	var turned := Basis(UP.cross(ahead), UP, ahead)
	var size := 1.0 + off(0.08)
	tint(Color(0.86, 0.85, 0.81), func() -> void:
		lump(MATTE, at + UP * 0.085 * size, Vector3(0.1, 0.11, 0.2) * size, 0.048 * size, 0.0, turned * Basis(Vector3.RIGHT, -0.35))
		lump(MATTE, at + (UP * 0.17 + ahead * 0.085) * size, Vector3(0.06, 0.065, 0.065) * size, 0.028 * size, 0.0, turned)
		box(MATTE, at + (UP * 0.055 - ahead * 0.14) * size, Vector3(0.07, 0.015, 0.13) * size, turned * Basis(Vector3.RIGHT, -0.3)), 0.03)
	tint(Color(0.55, 0.3, 0.22), func() -> void:
		box(MATTE, at + (UP * 0.166 + ahead * 0.125) * size, Vector3(0.012, 0.012, 0.03) * size, turned)
		for side: float in [-1.0, 1.0]:
			box(MATTE, at + turned.x * side * 0.022 + UP * 0.02, Vector3(0.01, 0.05, 0.01), turned))


## A chair of turned sticks with a seat of rushes: low, as it was made for somebody who shells peas.
func _chair(_how: Dictionary) -> void:
	var half := Vector2(0.21, 0.2)
	var seat := 0.42
	for x: float in [-1.0, 1.0]:
		stick(Vector3(x * half.x * 1.08, -0.04, half.y * 1.05), Vector3(x * half.x, seat + 0.03, half.y), 0.021, 0.019, TIMBER, 8, 0.3)
		stick(Vector3(x * half.x, -0.04, -half.y * 1.15), Vector3(x * half.x * 0.98, seat, -half.y), 0.021, 0.021, TIMBER, 8, 0.3)
		stick(Vector3(x * half.x * 0.98, seat - 0.02, -half.y), Vector3(x * half.x * 0.94, 1.02 + off(0.01), -half.y - 0.1), 0.021, 0.016, TIMBER, 8, 0.3)
		for y: float in [0.14, 0.27]:
			stick(Vector3(x * half.x, y, half.y), Vector3(x * half.x, y + 0.01, -half.y), 0.012, 0.012, TIMBER, 6, 0.3)
	for y: float in [0.18, 0.3]:
		stick(Vector3(-half.x, y, half.y), Vector3(half.x, y, half.y), 0.012, 0.012, TIMBER, 6, 0.3)
	for i in 4:
		var y := 0.55 + 0.135 * i
		box(TIMBER, Vector3(0, y, -half.y - 0.1 * (y - seat) / 0.6), Vector3(half.x * 1.94, 0.052 + 0.006 * i, 0.014), Basis(Vector3.RIGHT, -0.16) * Basis(Vector3.BACK, off(0.02)))
	lump(WICKER, Vector3(0, seat + 0.005, 0), Vector3(half.x * 2.0 + 0.03, 0.05, half.y * 2.0 + 0.03), 0.022, 0.006)
	# A cushion, flat by now.
	tint(Color(0.47, 0.2, 0.16), func() -> void: lump(MATTE, Vector3(0.005, seat + 0.05, 0.0), Vector3(half.x * 1.75, 0.055, half.y * 1.75), 0.027, 0.008, Basis(UP, off(0.1))))
	solid(Vector3(0, 0.3, 0), Vector3(0.44, 0.62, 0.44))
	solid(Vector3(0, 0.75, -half.y - 0.05), Vector3(0.42, 0.6, 0.08))
