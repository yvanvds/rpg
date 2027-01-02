extends "res://tools/plots/plot_bank.gd"
## What stands at the race track of Goldthorpe (#506; docs/design/plots.md, "The race track"): the stand with the Hall's box in it, the stalls, the bell and the post of the finish, and the board with the odds. All of wood, of
## whatever wood there was. What is long stands in pieces that don't quite line up, and each foot goes down to where the ground is there ("spans" in THINGS).

const VELVET := Color(0.45, 0.06, 0.055)
const GILT := Color(0.66, 0.5, 0.2)
## The stand: how high its lowest floor is, and how much higher each next one; how deep one is, and the way along the back.
const LOWEST := 1.0
const ROW_UP := 0.34
const ROW_DEEP := 0.95
const ALONG_BACK := 1.15
const SEAT := 0.43
## Where its front is, and how wide the way up between the benches is.
const STAND_FRONT := 3.2
const AISLE := 1.05
## The box: from where to where, and how high its floor and the landing behind it are.
const BOX_FROM := -2.9
const BOX_TO := 2.5
const BOX_UP := 2.05
const BOX_BACK := -0.9
const LANDING_UP := LOWEST + ROW_UP * 5.0
const LANDING_BACK := -3.65
const BOX_ROOF := Vector2(5.35, 4.95)


func _f_board(f: Transform3D, name: String, from: Vector3, to: Vector3, wide: float, thick: float, across := UP) -> void:
	board(name, f * from, f * to, wide, thick, f.basis * across)


func _f_beam(f: Transform3D, from: Vector3, to: Vector3, wide: float, deep: float) -> void:
	beam(f * from, f * to, wide, deep, f.basis * Vector3.BACK)


func _f_solid(f: Transform3D, middle: Vector3, size: Vector3) -> void:
	solid(f * middle, size, f.basis)


## How high the ground is at a place of that frame, and a foot that goes into it there.
func _f_ground(f: Transform3D, x: float, z: float) -> float:
	var at := f * Vector3(x, 0, z)
	return under.call(Vector2(at.x, at.z))


func _f_foot(f: Transform3D, x: float, z: float) -> Vector3:
	var at := f * Vector3(x, 0, z)
	return f.affine_inverse() * _in(at.x, at.z)


## Boards side by side from [param from] to [param to] along x, each in as many lengths as there were, over [param z0] to [param z1].
func _f_floor(f: Transform3D, from: float, to: float, z0: float, z1: float, y: float) -> void:
	var count := maxi(1, roundi(absf(z1 - z0) / 0.3))
	var wide := absf(z1 - z0) / count
	for i in count:
		var z := lerpf(z0, z1, (i + 0.5) / count)
		var x := from
		while x < to - 0.05:
			var end := minf(x + rng.randf_range(2.2, 4.1), to)
			if to - end < 0.7:
				end = to
			_f_board(f, BOARDS, Vector3(x + 0.004, y - 0.022 + off(0.005), z + off(0.006)), Vector3(end - 0.004, y - 0.022 + off(0.005), z + off(0.006)), wide - 0.014, 0.042, Vector3.BACK)
			x = end


# -- The stand ------------------------------------------------------------------------------

## For two hundred, if they like each other. In the middle is the Hall's box with a stair of its own; on its left six benches, and on its right five, which somebody else built, later, and not in the same direction. Nobody
## has walls. What holds up the roof of the box stands before the seats of everybody else.
func _race_stand(how: Dictionary) -> void:
	var left := Transform3D(Basis(UP, deg_to_rad(5.0)), Vector3(BOX_FROM, 0, 0.6)) * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.6))
	var right := Transform3D(Basis(UP, deg_to_rad(-4.0)), Vector3(BOX_TO, 0, 0.6)) * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.6))
	_seats(left, -float(how.get("left", 9.6)), 0.0, 6, -6.1, -8.9)
	_seats(right, 0.0, float(how.get("right", 8.4)), 5, 4.9, 7.5)
	_hall_box()
	# From the landing one goes half a step down to who sits on the right.
	_f_board(right, BOARDS, Vector3(0.62, LANDING_UP - 0.19, -2.62), Vector3(0.62, LANDING_UP - 0.19, -1.62), 0.3, 0.045, Vector3.RIGHT)
	for z: float in [-2.5, -1.76]:
		_f_board(right, BOARDS, Vector3(0.5, LANDING_UP - 0.28, z), Vector3(0.76, LANDING_UP - 0.28, z), 0.15, 0.045)
	_f_solid(right, Vector3(0.5, LANDING_UP - 0.25, -2.12), Vector3(0.56, 0.16, 1.0))
	_den(right)


## One part of it, from [param from] to [param to] in its own frame: [param rows] benches, a way up between them at [param aisle], and a stair at the back at [param stair].
func _seats(f: Transform3D, from: float, to: float, rows: int, aisle: float, stair: float) -> void:
	var middle := (from + to) / 2.0
	var top := LOWEST + ROW_UP * (rows - 1)
	var behind := STAND_FRONT - ROW_DEEP * rows
	var back := behind - ALONG_BACK
	for i in rows:
		var y := LOWEST + ROW_UP * i
		var z := STAND_FRONT - ROW_DEEP * i
		_f_floor(f, from + off(0.05), to + off(0.05), z, z - ROW_DEEP, y)
		_f_solid(f, Vector3(middle, y - 0.09, z - ROW_DEEP / 2.0), Vector3(to - from, 0.18, ROW_DEEP))
		_f_board(f, BOARDS, Vector3(from, y - 0.13, z - 0.03), Vector3(middle + off(0.9), y - 0.13 + off(0.02), z - 0.03), 0.17, 0.035)
		if i < rows - 1:
			# Two steps to each bench: nobody has legs for one.
			_f_board(f, BOARDS, Vector3(aisle - AISLE / 2.0 + 0.04, y + ROW_UP / 2.0 - 0.025, z - ROW_DEEP + 0.2), Vector3(aisle + AISLE / 2.0 - 0.04, y + ROW_UP / 2.0 - 0.025 + off(0.01), z - ROW_DEEP + 0.2), 0.36, 0.045, Vector3.BACK)
			_f_board(f, BOARDS, Vector3(aisle - AISLE / 2.0 + 0.08, y + ROW_UP / 4.0 - 0.02, z - ROW_DEEP + 0.34), Vector3(aisle + AISLE / 2.0 - 0.08, y + ROW_UP / 4.0 - 0.02, z - ROW_DEEP + 0.34), ROW_UP / 2.0 - 0.05, 0.035)
			_f_solid(f, Vector3(aisle, y + ROW_UP / 4.0, z - ROW_DEEP + 0.19), Vector3(AISLE, ROW_UP / 2.0, 0.38))
		for part: Vector2 in [Vector2(from + 0.12, aisle - AISLE / 2.0), Vector2(aisle + AISLE / 2.0, to - 0.12)]:
			_bench_row(f, part, y, z - ROW_DEEP + 0.15)
	_f_floor(f, from, to, behind, back, top)
	_f_solid(f, Vector3(middle, top - 0.09, behind - ALONG_BACK / 2.0), Vector3(to - from, 0.18, ALONG_BACK))
	# What it stands on: a row of posts under each end of a beam that goes up with the benches, and crosses behind.
	var at := PackedFloat32Array([from + 0.12])
	while to - at[-1] > 2.9:
		at.append(at[-1] + rng.randf_range(1.9, 2.6))
	at.append(to - 0.12)
	for i in at.size():
		var x := at[i]
		_f_beam(f, Vector3(x, LOWEST - 0.3, STAND_FRONT - 0.1), Vector3(x + off(0.03), top - 0.3, behind), 0.11, 0.2)
		for z: float in [STAND_FRONT - 0.16, lerpf(STAND_FRONT, behind, 0.52), behind - 0.05, back + 0.14]:
			var high := lerpf(LOWEST, top, clampf((STAND_FRONT - z) / (STAND_FRONT - behind), 0.0, 1.0)) - 0.2
			_f_beam(f, _f_foot(f, x + off(0.06), z + off(0.05)), Vector3(x, high, z), rng.randf_range(0.12, 0.16), 0.13)
			_f_solid(f, Vector3(x, high / 2.0, z), Vector3(0.15, high, 0.15))
		_f_beam(f, Vector3(x, top - 0.14, behind + 0.1), Vector3(x, top - 0.14, back + 0.02), 0.11, 0.16)
		if i > 0 and i % 2 == 1:
			for turn: float in [-1.0, 1.0]:
				var low := Vector3(at[i - 1] if turn > 0.0 else x, 0, back + 0.14 + 0.08 * turn)
				low.y = _f_ground(f, low.x, low.z) + rng.randf_range(0.15, 0.4)
				_f_board(f, BOARDS, low, Vector3(x if turn > 0.0 else at[i - 1], top - rng.randf_range(0.28, 0.5), low.z), 0.13, 0.032)
	# So that nobody falls off behind, who leans back to laugh.
	var free := STAIR / 2.0 + 0.12
	for part: Vector2 in [Vector2(from, stair - free), Vector2(stair + free, to)]:
		if part.y - part.x > 0.4:
			_rail(f, Vector3(part.x, top, back + 0.05), Vector3(part.y, top, back + 0.05))
	_rail(f, Vector3(from + 0.05, LOWEST, STAND_FRONT - 0.06), Vector3(to - 0.05, LOWEST, STAND_FRONT - 0.06))
	var outer := from + 0.05 if from < -1.0 else to - 0.05
	_rail(f, Vector3(outer, LOWEST, STAND_FRONT - 0.1), Vector3(outer, top, behind + 0.2))
	_rail(f, Vector3(outer, top, behind + 0.2), Vector3(outer, top, back + 0.05))
	_f_stairs(f, stair, back, top)


func _rail(f: Transform3D, from: Vector3, to: Vector3) -> void:
	var count := maxi(1, roundi(from.distance_to(to) / 2.1))
	for i in count + 1:
		var at := from.lerp(to, float(i) / count)
		stick(f * (at - UP * 0.2), f * (at + Vector3(off(0.03), 1.02 + off(0.05), off(0.03))), 0.042, 0.036, TIMBER, 7)
		if i > 0:
			_handrail(f * from.lerp(to, float(i - 1) / count), f * at)


func _bench_row(f: Transform3D, part: Vector2, y: float, z: float) -> void:
	if part.y - part.x < 0.5:
		return
	var x := part.x
	while x < part.y - 0.05:
		var end := minf(x + rng.randf_range(2.3, 3.6), part.y)
		if part.y - end < 0.8:
			end = part.y
		var high := y + SEAT - 0.025 + off(0.012)
		_f_board(f, BOARDS, Vector3(x + 0.01, high, z + off(0.012)), Vector3(end - 0.01, high + off(0.014), z + off(0.012)), 0.26 + off(0.015), 0.045, Vector3.BACK)
		for leg: float in [x + 0.3, end - 0.34]:
			_f_board(f, BOARDS, Vector3(leg, y, z), Vector3(leg + off(0.02), y + SEAT - 0.05, z), 0.2, 0.04, Vector3.BACK)
		x = end
	_f_solid(f, Vector3((part.x + part.y) / 2.0, y + SEAT / 2.0, z), Vector3(part.y - part.x, SEAT, 0.26))


## A stair down behind it, from [param top] to where the ground is there.
func _f_stairs(f: Transform3D, x: float, from: float, top: float, is_grand := false) -> void:
	var far := from - 3.0
	var low := _f_ground(f, x, far)
	var count := ceili((top - low) / TREAD.x)
	far = from - TREAD.y * (count - 1)
	low = _f_ground(f, x, far)
	var falls := (top - low) / count
	for i in range(1, count):
		var y := top - falls * i
		var z := from - TREAD.y * (i - 0.5)
		_f_board(f, BOARDS, Vector3(x - STAIR / 2.0 - 0.03, y - 0.025 + off(0.004), z + off(0.008)), Vector3(x + STAIR / 2.0 + 0.03 + off(0.03), y - 0.025, z + off(0.008)), TREAD.y + 0.02, 0.045, Vector3.BACK)
		_f_solid(f, Vector3(x, y - 0.15, z), Vector3(STAIR, 0.3, TREAD.y + 0.01))
		if is_grand:
			tint(VELVET, func() -> void:
				box(MATTE, f * Vector3(x, y + 0.006, z), Vector3(0.62, 0.014, TREAD.y + 0.03), f.basis, -1, 0.0, true)
				box(MATTE, f * Vector3(x, y - falls / 2.0 + 0.01, z - TREAD.y / 2.0 - 0.006), Vector3(0.62, falls, 0.014), f.basis, -1, 0.0, true))
	for side: float in [-1.0, 1.0]:
		var at := x + side * (STAIR / 2.0 + 0.01)
		_f_board(f, TIMBER, Vector3(at, top - 0.18, from), Vector3(at, low - 0.05, far - 0.1), 0.22, 0.06)
		at = x + side * (STAIR / 2.0 + 0.05)
		_handrail(f * Vector3(at, top, from - 0.05), f * Vector3(at, low + 0.06, far))
		var foot := _f_foot(f, at, far)
		if is_grand:
			_f_beam(f, foot, Vector3(at, low + 1.12, far), 0.11, 0.11)
			lathe(BRASS, f * Vector3(at, low + 1.12, far), [Vector2(0.03, 0.0), Vector2(0.024, 0.03), Vector2(0.058, 0.07), Vector2(0.06, 0.1), Vector2(0.03, 0.14), Vector2(0.0, 0.15)], 12)
		else:
			stick(f * foot, f * Vector3(at, low + 1.1, far), 0.045, 0.04, BARK, 6)


## With a roof, a carpet and seven chairs. Six are for sitting on.
func _hall_box() -> void:
	var f := Transform3D.IDENTITY
	var middle := (BOX_FROM + BOX_TO) / 2.0
	var wide := BOX_TO - BOX_FROM
	var front := STAND_FRONT + 0.2
	_f_floor(f, BOX_FROM, BOX_TO, front, BOX_BACK, BOX_UP)
	solid(Vector3(middle, BOX_UP - 0.1, (front + BOX_BACK) / 2.0), Vector3(wide, 0.2, front - BOX_BACK))
	_f_floor(f, BOX_FROM - 0.36, BOX_TO + 0.34, BOX_BACK, LANDING_BACK, LANDING_UP)
	solid(Vector3(middle, LANDING_UP - 0.09, (BOX_BACK + LANDING_BACK) / 2.0), Vector3(wide + 0.7, 0.18, BOX_BACK - LANDING_BACK))
	for x: float in [BOX_FROM - 0.25, middle - 0.4, BOX_TO + 0.2]:
		beam(Vector3(x, LANDING_UP - 0.15, BOX_BACK), Vector3(x, LANDING_UP - 0.15, LANDING_BACK + 0.02), 0.11, 0.2, UP)
		beam(_in(x + off(0.05), LANDING_BACK + 0.14), Vector3(x, LANDING_UP - 0.2, LANDING_BACK + 0.14), 0.15, 0.14)
		solid(Vector3(x, LANDING_UP / 2.0 - 0.1, LANDING_BACK + 0.14), Vector3(0.16, LANDING_UP, 0.16))
	# The corners go up to the roof.
	var posts := [Vector2(BOX_FROM + 0.08, front - 0.1), Vector2(BOX_TO - 0.08, front - 0.1), Vector2(BOX_FROM + 0.08, BOX_BACK), Vector2(BOX_TO - 0.08, BOX_BACK)]
	for i in posts.size():
		var at: Vector2 = posts[i]
		# The one that should be at the front on the right isn't: it stood in the way of a chair.
		var high := _roof_at(at.y) if i != 1 else BOX_UP + 0.9
		beam(_in(at.x, at.y), Vector3(at.x, high - 0.05, at.y), 0.14, 0.14, Vector3.BACK, PAINT)
		solid(Vector3(at.x, high / 2.0, at.y), Vector3(0.16, high, 0.16))
	_pillar(Vector3(BOX_TO + 1.55, 0, STAND_FRONT - 0.34))
	_box_walls(front)
	# Down to the chairs, over the carpet.
	for i in 2:
		var y := LANDING_UP - (LANDING_UP - BOX_UP) / 3.0 * (i + 1)
		var z := BOX_BACK + 0.06 + 0.3 * (i + 0.5)
		box(BOARDS, Vector3(-0.2, y - 0.1, z), Vector3(1.1, 0.2, 0.31))
		solid(Vector3(-0.2, (y + BOX_UP) / 2.0, z), Vector3(1.1, y - BOX_UP, 0.31))
	tint(VELVET, func() -> void:
		box(MATTE, Vector3(-0.2, BOX_UP + 0.012, 1.55), Vector3(4.3, 0.016, 3.0), Basis(UP, 0.02), -1, 0.0, true)
		for i in 2:
			var y := LANDING_UP - (LANDING_UP - BOX_UP) / 3.0 * (i + 1)
			box(MATTE, Vector3(-0.2, y + 0.008, BOX_BACK + 0.06 + 0.3 * (i + 0.5)), Vector3(0.7, 0.014, 0.32), Basis.IDENTITY, -1, 0.0, true)
		box(MATTE, Vector3(-0.2, LANDING_UP + 0.008, (BOX_BACK + LANDING_BACK) / 2.0), Vector3(0.66, 0.014, BOX_BACK - LANDING_BACK), Basis(UP, 0.012), -1, 0.0, true))
	tint(GILT, func() -> void:
		for side: float in [-1.0, 1.0]:
			box(MATTE, Vector3(-0.2 + 2.06 * side, BOX_UP + 0.013, 1.55 + side * 0.04), Vector3(0.05, 0.019, 2.9), Basis(UP, 0.02), -1, 0.0, true))
	for at: Array in [[-2.05, 2.2, 0.1], [-1.05, 2.3, -0.06], [-0.1, 2.36, 0.03], [1.0, 2.26, -0.14], [-1.7, 1.0, 0.2], [-0.55, 1.12, -0.1], [1.45, 0.86, -0.42]]:
		_gilt_chair(Transform3D(Basis(UP, at[2]), Vector3(at[0], BOX_UP + 0.02, at[1])), at[0] == -0.1)
	_box_roof(front)
	for part: Vector2 in [Vector2(BOX_FROM - 0.32, -0.2 - STAIR / 2.0 - 0.1), Vector2(-0.2 + STAIR / 2.0 + 0.1, BOX_TO + 0.3)]:
		_rail(f, Vector3(part.x, LANDING_UP, LANDING_BACK + 0.05), Vector3(part.y, LANDING_UP, LANDING_BACK + 0.05))
	_rail(f, Vector3(BOX_TO + 0.3, LANDING_UP, LANDING_BACK + 0.05), Vector3(BOX_TO + 0.3, LANDING_UP, -2.85))
	_f_stairs(f, -0.2, LANDING_BACK, LANDING_UP, true)
	box(BOARDS, Vector3(-0.2 + STAIR / 2.0 + 0.55, LANDING_UP + 0.72, LANDING_BACK - 0.05), Vector3(0.86, 0.28, 0.03), Basis(Vector3.BACK, 0.02), 0, 0.0, true)
	for x: float in [0.28, 0.84]:
		box(BOARDS, Vector3(-0.2 + STAIR / 2.0 + x, LANDING_UP + 0.74, LANDING_BACK - 0.012), Vector3(0.07, 0.68, 0.06), Basis(Vector3.BACK, off(0.03)))
	say("THE HALL", Transform3D(Basis(UP, PI) * Basis(Vector3.BACK, -0.02), Vector3(-0.2 + STAIR / 2.0 + 0.55, LANDING_UP + 0.72, LANDING_BACK - 0.0665)), Vector2(0.84, 0.27), 0.115, "neat", "paint", VELVET)


func _roof_at(z: float) -> float:
	return lerpf(BOX_ROOF.x, BOX_ROOF.y, (STAND_FRONT + 0.7 - z) / (STAND_FRONT + 2.3)) - 0.1


## It had to stand somewhere.
func _pillar(at: Vector3) -> void:
	var high := _roof_at(at.z)
	beam(_in(at.x, at.z, 0.6), at + UP * (high - 0.05), 0.3, 0.3, Vector3.BACK, PAINT)
	for y: float in [LOWEST + 0.1, high - 0.3]:
		box(PAINT, at + UP * y, Vector3(0.4, 0.16, 0.4))
	tint(GILT, func() -> void: box(MATTE, at + UP * (high - 0.44), Vector3(0.36, 0.06, 0.36)))
	solid(at + UP * high / 2.0, Vector3(0.32, high, 0.32))
	box(BOARDS, at + Vector3(0, LOWEST + 1.28, -0.162), Vector3(0.44, 0.34, 0.024), Basis(Vector3.BACK, 0.03), 1, 0.0, true)
	say("THIS POST\nHAS WON\nEVERY RACE\nI HAVE SEEN", Transform3D(Basis(UP, PI) * Basis(Vector3.BACK, -0.03), at + Vector3(0, LOWEST + 1.28, -0.1755)), Vector2(0.42, 0.32), 0.039, "quick", "chalk", CHALK)


func _box_walls(front: float) -> void:
	# Painted boards to the height of a hand, and a cushion on them for the elbows.
	var x := BOX_FROM
	while x < BOX_TO - 0.04:
		var wide := minf(rng.randf_range(0.19, 0.3), BOX_TO - x)
		box(PAINT, Vector3(x + wide / 2.0, BOX_UP + 0.25 + off(0.01), front + 0.02), Vector3(wide - 0.008, 1.28 + off(0.02), 0.032), Basis(Vector3.BACK, off(0.006)), 1)
		x += wide
	for side: float in [-1.0, 1.0]:
		var at := BOX_FROM if side < 0.0 else BOX_TO
		var z := BOX_BACK
		while z < front - 0.04:
			var wide := minf(rng.randf_range(0.2, 0.3), front - z)
			box(PAINT, Vector3(at, BOX_UP + 0.42, z + wide / 2.0), Vector3(0.032, 0.98 + off(0.02), wide - 0.008), Basis(Vector3.RIGHT, off(0.006)), 1)
			z += wide
		beam(Vector3(at, BOX_UP + 0.92, BOX_BACK), Vector3(at, BOX_UP + 0.92, front), 0.09, 0.07, UP)
		solid(Vector3(at, BOX_UP + 0.48, (front + BOX_BACK) / 2.0), Vector3(0.1, 1.0, front - BOX_BACK))
		# A back wall on both sides of the door, up to the roof, against the draught and the Row.
		var door := -0.2 + side * 0.62
		var back := at
		while absf(back - door) > 0.04:
			var wide := minf(rng.randf_range(0.2, 0.3), absf(back - door))
			box(PAINT, Vector3(back - side * wide / 2.0, (BOX_UP + _roof_at(BOX_BACK)) / 2.0, BOX_BACK), Vector3(wide - 0.008, _roof_at(BOX_BACK) - BOX_UP, 0.032), Basis(Vector3.BACK, off(0.004)), 1)
			back -= side * wide
		solid(Vector3((at + door) / 2.0, (BOX_UP + _roof_at(BOX_BACK)) / 2.0, BOX_BACK), Vector3(absf(at - door), _roof_at(BOX_BACK) - BOX_UP, 0.1))
	solid(Vector3((BOX_FROM + BOX_TO) / 2.0, BOX_UP + 0.45, front), Vector3(BOX_TO - BOX_FROM, 0.95, 0.12))
	beam(Vector3(BOX_FROM - 0.05, BOX_UP + 0.9, front), Vector3(BOX_TO + 0.05, BOX_UP + 0.9, front), 0.16, 0.06, UP)
	tint(VELVET, func() -> void: lump(MATTE, Vector3((BOX_FROM + BOX_TO) / 2.0, BOX_UP + 0.945, front), Vector3(BOX_TO - BOX_FROM - 0.3, 0.07, 0.15), 0.03, 0.01))


func _gilt_chair(f: Transform3D, is_hers: bool) -> void:
	var high := 1.24 if is_hers else 1.02
	tint(GILT, func() -> void:
		for x: float in [-0.2, 0.2]:
			stick(f * Vector3(x, 0, 0.2), f * Vector3(x, 0.42, 0.19), 0.019, 0.024, MATTE, 6, 0.3)
			stick(f * Vector3(x, 0, -0.22), f * Vector3(x, 0.42, -0.19), 0.019, 0.024, MATTE, 6, 0.3)
			stick(f * Vector3(x, 0.42, -0.19), f * Vector3(x * 0.96, high, -0.27), 0.022, 0.018, MATTE, 6, 0.3)
			if is_hers:
				stick(f * Vector3(x * 1.1, 0.66, -0.21), f * Vector3(x * 1.1, 0.64, 0.17), 0.018, 0.022, MATTE, 6, 0.3)
				stick(f * Vector3(x * 1.1, 0.42, 0.15), f * Vector3(x * 1.1, 0.65, 0.16), 0.016, 0.016, MATTE, 6, 0.3)
		box(MATTE, f * Vector3(0, 0.4, 0), Vector3(0.45, 0.05, 0.43), f.basis)
		box(MATTE, f * Vector3(0, high - 0.02, -0.27), Vector3(0.44, 0.07, 0.03), f.basis * Basis(Vector3.BACK, off(0.02))))
	tint(VELVET, func() -> void:
		lump(MATTE, f * Vector3(0, 0.45, 0.01), Vector3(0.42, 0.08, 0.4), 0.035, 0.006, f.basis)
		lump(MATTE, f * Vector3(0, (0.52 + high) / 2.0, -0.235), Vector3(0.35, high - 0.62, 0.05), 0.022, 0.005, f.basis * Basis(Vector3.RIGHT, -0.13)))
	solid(f * Vector3(0, 0.25, 0), Vector3(0.44, 0.5, 0.44), f.basis)
	solid(f * Vector3(0, high / 2.0 + 0.2, -0.24), Vector3(0.42, high - 0.4, 0.07), f.basis)


## Boards over the box and as far as the pillar, a trimming of cut wood along the front, and a flag.
func _box_roof(front: float) -> void:
	var from := BOX_FROM - 0.35
	var to := BOX_TO + 1.95
	var z0 := front + 0.5
	var z1 := BOX_BACK - 0.6
	for z: float in [front - 0.1, STAND_FRONT - 0.34, BOX_BACK]:
		beam(Vector3(from + 0.1, _roof_at(z) - 0.02, z), Vector3(to - 0.1 if z != BOX_BACK else BOX_TO + 0.2, _roof_at(z) - 0.02, z), 0.15, 0.13, UP)
	var x := from
	while x < to - 0.04:
		var wide := minf(rng.randf_range(0.21, 0.3), to - x)
		var up := 0.085 + 0.026 * (rng.randi() % 2)
		board(BOARDS, Vector3(x + wide / 2.0, _roof_at(z0) + up, z0 + off(0.03)), Vector3(x + wide / 2.0 + off(0.02), _roof_at(z1) + up, z1 + off(0.05)), wide + 0.05, 0.028, Vector3.RIGHT)
		x += wide
	var slant := atan((_roof_at(z0) - _roof_at(z1)) / (z0 - z1))
	solid(Vector3((from + to) / 2.0, (_roof_at(z0) + _roof_at(z1)) / 2.0 + 0.08, (z0 + z1) / 2.0), Vector3(to - from, 0.1, z0 - z1), Basis(Vector3.RIGHT, -slant))
	# Each piece of it was cut round by hand; some came off and weren't found.
	x = from
	while x < to - 0.1:
		var wide := rng.randf_range(0.2, 0.26)
		if not _is_off(14.0):
			tint(VELVET if roundi(x * 4.3) % 2 == 0 else PALE, func() -> void:
				box(MATTE, Vector3(x + wide / 2.0, _roof_at(z0) - 0.06, z0 + 0.035), Vector3(wide - 0.008, 0.24, 0.02), Basis(Vector3.BACK, off(0.02)))
				_disc(MATTE, Vector3(x + wide / 2.0, _roof_at(z0) - 0.18, z0 + 0.04), wide / 2.0 - 0.006, Vector3.BACK))
		x += wide
	var foot := Vector3(middle_of(from, to) - 0.9, _roof_at(0.6) + 0.05, 0.6)
	stick(foot - UP * 0.3, foot + UP * 1.75, 0.035, 0.022, TIMBER, 7, 0.5)
	lathe(BRASS, foot + UP * 1.74, [Vector2(0.02, 0.0), Vector2(0.045, 0.04), Vector2(0.03, 0.08), Vector2(0.0, 0.1)], 10)
	for half in 2:
		cloth(func(u: float, v: float) -> Vector4:
			var out := u * 1.15
			return Vector4(foot.x + out, foot.y + 1.62 - (v + half) * 0.34 - 0.12 * u * u, foot.z + 0.09 * sin(u * 6.0) * u, 0.22 * u), 8, 3, VELVET if half == 0 else PALE)


static func middle_of(from: float, to: float) -> float:
	return (from + to) / 2.0


## Under the lowest bench on the right, where one sees best: straw, a few things to sit on, and what was eaten there.
func _den(f: Transform3D) -> void:
	var at := Vector3(2.6, _f_ground(f, 2.6, 2.3), 2.3)
	heap(STRAW, f * (at - UP * 0.03), [Vector2(1.0, 0.0), Vector2(0.85, 0.05), Vector2(0.5, 0.07), Vector2(0.0, 0.05)] as Array[Vector2], 0.2, 14, Vector3(1.4, 1.0, 0.7))
	for i in 3:
		lump(TIMBER, f * (at + Vector3(-0.9 + 0.8 * i + off(0.15), 0.1, off(0.12))), Vector3(0.24, 0.22, 0.22), 0.05, 0.01, Basis(UP, off(1.5)))
	tint(Color(0.55, 0.42, 0.22), func() -> void:
		for i in 7:
			lump(MATTE, f * (at + Vector3(off(1.1), 0.05, 0.35 + off(0.3))), Vector3(0.028, 0.05, 0.028), 0.012, 0.002, Basis.from_euler(off3(1.5))))


# -- The stalls -----------------------------------------------------------------------------

## Of boards, side by side, with their doors to the ring. "stalls": of each {"wide", "named", "window", "open", "hands", "chalk"}. Each has its own roof, since each was built when there was a horse for it.
func _race_stalls(how: Dictionary) -> void:
	var stalls: Array = how.get("stalls", [{}, {}, {}])
	var wides := PackedFloat32Array()
	var long := 0.0
	for one: Dictionary in stalls:
		wides.append(float(one.get("wide", 2.5)) + off(0.12))
		long += wides[-1]
	var turn := off(0.02) - 0.035 * (stalls.size() - 1) / 2.0
	var corner := Vector3(-long / 2.0, 0, 0)
	for i in stalls.size():
		turn += 0.035 + off(0.02) if i > 0 else 0.0
		var f := Transform3D(Basis(UP, turn), corner)
		f.origin.z += off(0.07)
		_race_stall(f, wides[i], stalls[i], i == stalls.size() - 1)
		corner += f.basis.x * wides[i]


## One of them, from its left corner at the front; its ground is that of its own middle.
func _race_stall(f: Transform3D, wide: float, one: Dictionary, is_last: bool) -> void:
	var deep := 2.9 + off(0.12)
	var low := _f_ground(f, wide / 2.0, -deep / 2.0)
	var front := low + rng.randf_range(2.42, 2.66) + (0.2 if one.get("window", false) else 0.0)
	var back := front - rng.randf_range(0.38, 0.5)
	for x: float in [0.06, wide - 0.06] if is_last else [0.06]:
		for z: float in [-0.06, -deep]:
			var high := front if z > -1.0 else back
			_f_beam(f, _f_foot(f, x, z), Vector3(x + off(0.03), high, z), 0.13, 0.12)
			_f_solid(f, Vector3(x, (high + low) / 2.0, z), Vector3(0.14, high - low + 0.3, 0.14))
	# Boards that stand, on rails; here and there one is missing at the top, where a horse was bored.
	var walls: Array[Array] = [[Vector3(0.08, 0, -deep), Vector3(wide - 0.04, 0, -deep)], [Vector3(0.05, 0, -deep), Vector3(0.05, 0, -0.1)]]
	if is_last:
		walls.append([Vector3(wide - 0.05, 0, -deep), Vector3(wide - 0.05, 0, -0.1)])
	for wall: Array in walls:
		_upright_boards(f, wall[0], wall[1], low, func(z: float) -> float: return lerpf(front, back, -z / deep) - 0.06)
	_f_beam(f, Vector3(0, front - 0.05, -0.05), Vector3(wide, front - 0.05 + off(0.02), -0.05), 0.12, 0.14)
	_f_beam(f, Vector3(0, back - 0.05, -deep), Vector3(wide, back - 0.05, -deep), 0.12, 0.12)
	# The front: boards to the chest, and among them a door.
	var door := 1.2
	var from := clampf(wide * 0.5 - door / 2.0 + off(0.25), 0.3, wide - door - 0.2) if not one.get("window", false) else wide - door - 0.45
	var chest := func(_z: float) -> float: return low + 1.28
	for part: Vector2 in [Vector2(0.1, from), Vector2(from + door, wide - 0.06)]:
		if part.y - part.x > 0.12:
			var is_tall: bool = one.get("window", false) and part.x < 0.2
			_upright_boards(f, Vector3(part.x, 0, -0.06), Vector3(part.y, 0, -0.06), low, (func(_z: float) -> float: return front - 0.1) if is_tall else chest)
			if is_tall:
				_window(f * Transform3D(Basis.IDENTITY, Vector3(middle_of(part.x, part.y), low + 1.62, -0.035)))
	_stall_door(f * Transform3D(Basis(UP, -1.9 if one.get("open", false) else off(0.02)), Vector3(from, low, -0.02)), door)
	if one.get("open", false):
		tint(Color(0.24, 0.2, 0.15), func() -> void: box(MATTE, f * Vector3(from + door / 2.0, low - 0.03, -0.1), Vector3(door, 0.08, 0.3), f.basis))
	# Its roof.
	var slant := Vector3(0, back - front, -deep)
	var rows := 5
	for row in rows:
		var t := (row + 0.5) / rows
		var at := Vector3(0, front + 0.05, 0.42).lerp(Vector3(0, back + 0.02, -deep - 0.28), 1.0 - t) + UP * 0.02
		var joint := wide * rng.randf_range(0.3, 0.7)
		for part: Vector2 in [Vector2(-0.07, joint), Vector2(joint, wide + 0.07)]:
			_f_board(f, BOARDS, at + Vector3(part.x, off(0.008), 0), at + Vector3(part.y, off(0.008), 0), (deep + 0.9) / rows + 0.02, 0.03, slant.normalized().rotated(Vector3.RIGHT, 0.035))
	_f_solid(f * Transform3D(Basis(Vector3.RIGHT, atan((front - back) / deep)), Vector3(wide / 2.0, (front + back) / 2.0 + 0.06, -deep / 2.0 + 0.05)), Vector3.ZERO, Vector3(wide, 0.08, deep + 0.7))
	heap(STRAW, f * Vector3(wide / 2.0, low - 0.03, -deep / 2.0), [Vector2(1.0, 0.0), Vector2(0.9, 0.06), Vector2(0.5, rng.randf_range(0.07, 0.13)), Vector2(0.0, 0.08)] as Array[Vector2], 0.2, 14, Vector3(wide * 0.45, 1, deep * 0.46))
	var named: String = one.get("named", "")
	if not named.is_empty():
		var tilt := f.basis * Basis(Vector3.BACK, off(0.03))
		var long := HandWords.width_of(named, "neat", 0.13) + 0.2
		var at := f * Vector3(from + door / 2.0 + off(0.1), front - 0.13, 0.055)
		box(BOARDS, at, Vector3(long, 0.23, 0.026), tilt, 0, 0.0, true)
		say(named, Transform3D(tilt, at + tilt.z * 0.0145), Vector2(long - 0.02, 0.22), 0.13, "neat", "paint", VELVET.darkened(0.3))
	var chalk: String = one.get("chalk", "")
	if not chalk.is_empty():
		var at := f * Vector3(from + door / 2.0, low + 0.86, 0.06)
		box(BOARDS, at, Vector3(0.94, 0.24, 0.022), f.basis * Basis(Vector3.BACK, 0.04), 0, 0.0, true)
		say(chalk, Transform3D(f.basis * Basis(Vector3.BACK, 0.04), at + f.basis.z * 0.0125), Vector2(0.92, 0.23), 0.07, "quick", "chalk", CHALK)
	if one.get("hands", false):
		_brown_hands(f * Transform3D(Basis(UP, PI), Vector3(wide * 0.55, low, -deep - 0.022)))


## Boards on their ends from [param from] to [param to], from the ground to as high as [param high] says of their z.
func _upright_boards(f: Transform3D, from: Vector3, to: Vector3, low: float, high: Callable) -> void:
	var way := (to - from).normalized()
	var long := from.distance_to(to)
	var s := 0.0
	while s < long - 0.03:
		var wide := minf(rng.randf_range(0.17, 0.29), long - s)
		var at := from + way * (s + wide / 2.0)
		var top: float = high.call(at.z) + off(0.015)
		if _is_off(16.0):
			top -= rng.randf_range(0.15, 0.5)
		_f_board(f, BOARDS, Vector3(at.x, low - 0.06 + off(0.03), at.z), Vector3(at.x + off(0.012), top, at.z + off(0.006)), wide - rng.randf_range(0.006, 0.022), 0.026, way)
		s += wide
	var up: float = (float(high.call(from.z)) + float(high.call(to.z))) / 2.0
	solid(f * ((from + to) / 2.0 + UP * (low + up) / 2.0), Vector3(long, up - low + 0.2, 0.09), f.basis * Basis(way, UP, way.cross(UP)))


func _stall_door(f: Transform3D, wide: float) -> void:
	var count := 5
	for i in count:
		_f_board(f, BOARDS, Vector3(wide * (i + 0.5) / count, 0.06 + off(0.02), 0), Vector3(wide * (i + 0.5) / count, 1.22 + off(0.02), 0), wide / count - 0.012, 0.028, Vector3.RIGHT)
	for y: float in [0.28, 1.02]:
		_f_board(f, BOARDS, Vector3(0.03, y, 0.03), Vector3(wide - 0.03, y + off(0.02), 0.03), 0.13, 0.026)
		box(IRON, f * Vector3(0.22, y, 0.048), Vector3(0.46, 0.04, 0.008), f.basis)
	_f_board(f, BOARDS, Vector3(0.08, 0.34, 0.03), Vector3(wide - 0.08, 0.96, 0.03), 0.11, 0.024)
	# Gnawed, and a bolt that a clever one can't reach.
	box(IRON, f * Vector3(wide - 0.1, 0.72, 0.05), Vector3(0.2, 0.03, 0.022), f.basis)
	solid(f * Vector3(wide / 2.0, 0.62, 0.01), Vector3(wide - 0.04, 1.2, 0.07), f.basis)


## The only one that has something to look out of, with a curtain.
func _window(f: Transform3D) -> void:
	tint(SOOT, func() -> void: box(SHINY, f * Vector3(0, 0, 0.0), Vector3(0.84, 0.7, 0.03), f.basis))
	for side: float in [-1.0, 1.0]:
		box(PAINT, f * Vector3(side * 0.44, 0, 0.012), Vector3(0.07, 0.84, 0.05), f.basis)
		box(PAINT, f * Vector3(0, side * 0.38, 0.012), Vector3(0.94, 0.07, 0.05), f.basis)
		tint(VELVET, func() -> void: box(MATTE, f * Vector3(side * 0.3, 0.02, 0.016), Vector3(0.2, 0.64, 0.01), f.basis * Basis(Vector3.BACK, side * 0.05)))
	box(PAINT, f * Vector3(0.01, 0, 0.016), Vector3(0.03, 0.7, 0.03), f.basis)
	box(PAINT, f * Vector3(0, -0.45, 0.05), Vector3(1.0, 0.045, 0.14), f.basis)


## Of somebody who dyed a horse and then leaned on the wall to look at it.
func _brown_hands(f: Transform3D) -> void:
	tint(WALNUT, func() -> void:
		for hand: Array in [[-0.34, 1.42, 0.2, 1.0], [0.06, 1.38, -0.12, -1.0], [0.5, 1.24, -0.5, -1.0]]:
			var on := f * Transform3D(Basis(Vector3.BACK, hand[2]), Vector3(hand[0], hand[1], 0.004))
			lump(MATTE, on * Vector3.ZERO, Vector3(0.085, 0.09, 0.006), 0.003, 0.002, on.basis)
			for i in 4:
				var lean := (i - 1.5) * 0.13
				lump(MATTE, on * Vector3((i - 1.5) * 0.024, 0.085 - 0.006 * absf(i - 1.5), 0), Vector3(0.018, 0.075, 0.006), 0.003, 0.001, on.basis * Basis(Vector3.BACK, -lean))
			lump(MATTE, on * Vector3(hand[3] * 0.06, 0.02, 0), Vector3(0.02, 0.06, 0.006), 0.003, 0.001, on.basis * Basis(Vector3.BACK, -hand[3] * 0.8)), 0.25)


# -- The finish -----------------------------------------------------------------------------

## A ship's bell on a post: by hand for the start, and by a wire for who comes in first. On a day without a race the wire hangs on its nail. Its front looks along the finish.
func _finish_bell(_how: Dictionary) -> void:
	beam(UP * -0.7, Vector3(0.03, 3.05, 0), 0.2, 0.19, Vector3.BACK, PAINT)
	beam(Vector3(0.02, 2.86, -0.1), Vector3(0.03, 2.9, 0.8), 0.13, 0.12, Vector3.RIGHT)
	beam(Vector3(0.02, 2.3, 0.05), Vector3(0.03, 2.84, 0.5), 0.09, 0.09, Vector3.RIGHT)
	gable_roof(BOARDS, 1.15, 0.36, 2.98, 3.24, 0.05, 1, Transform3D(Basis.IDENTITY, Vector3(0.02, 0, 0.35)))
	_bell(Vector3(0.03, 2.82, 0.52), 0.21)
	tint(Color(0.75, 0.7, 0.58), func() -> void:
		pole(MATTE, PackedVector3Array([Vector3(0.03, 2.4, 0.52), Vector3(0.05, 2.0, 0.53), Vector3(0.04, 1.5, 0.5)]), [0.013, 0.015], 6)
		lump(MATTE, Vector3(0.04, 1.47, 0.5), Vector3(0.06, 0.1, 0.06), 0.028, 0.004))
	# From the clapper over a wheel and down the post, and what is left of it on its nail.
	ring(BRASS, Vector3(0.03, 2.78, 0.14), 0.05, 0.012, Vector3.RIGHT, 1.0, 6)
	rope(Vector3(0.03, 2.44, 0.5), Vector3(0.03, 2.74, 0.17), 0.004, 0.0, IRON)
	rope(Vector3(0.12, 2.76, 0.12), Vector3(0.135, 1.3, 0.1), 0.004, 0.0, IRON)
	for i in 5:
		ring(IRON, Vector3(0.14 + 0.008 * i, 1.14 + off(0.02), 0.1 + off(0.015)), 0.15 + off(0.012), 0.0045, Vector3(1, off(0.12), off(0.12)), 1.0, 4)
	stick(Vector3(0.09, 1.28, 0.1), Vector3(0.2, 1.3, 0.1), 0.008, 0.006, IRON, 5, 0.1)
	solid(Vector3(0, 1.5, 0), Vector3(0.22, 3.1, 0.22))


## The other end of the finish: one sees from the far bend that it is there.
func _finish_post(_how: Dictionary) -> void:
	beam(UP * -0.7, Vector3(-0.02, 3.5, 0), 0.16, 0.16, Vector3.BACK, PAINT)
	tint(SIGNAL, func() -> void:
		for y: float in [0.75, 1.65, 2.55]:
			box(MATTE, Vector3(-0.005 * y, y, 0), Vector3(0.18, 0.42, 0.18), Basis(UP, off(0.02))))
	for side: float in [-1.0, 1.0]:
		var out := Vector3(0, 0, side)
		tint(PALE, func() -> void: _disc(MATTE, Vector3(-0.02, 3.72, 0) + out * 0.035, 0.46, out))
		tint(SIGNAL, func() -> void: _disc(MATTE, Vector3(-0.02, 3.72, 0) + out * 0.042, 0.29, out))
	lathe(TIMBER, Vector3(-0.02, 3.72, -0.034), [Vector2(0.47, 0.0), Vector2(0.47, 0.068)], 22, Vector3.BACK)
	stick(Vector3(0.07, 1.1, 0), Vector3(0.17, 1.13, 0), 0.009, 0.006, IRON, 5, 0.1)
	solid(Vector3(0, 1.75, 0), Vector3(0.18, 3.5, 0.18))


## A black board that hangs in a frame by two hinges, so that one can turn it: "lines" on the front and "before" on the back, each [horse, owner, figure], under "title" and "title_before".
func _odds_board(how: Dictionary) -> void:
	var size := Vector2(2.5, 1.56)
	var low := 0.86
	for side: float in [-1.0, 1.0]:
		var x := side * (size.x / 2.0 + 0.16)
		beam(Vector3(x, -0.6, 0), Vector3(x + off(0.03), low + size.y + 0.34, off(0.03)), 0.13, 0.12)
		stick(Vector3(x, 0.9, -0.03), Vector3(x + side * 0.1, -0.2, -0.75), 0.045, 0.04, BARK, 7)
		solid(Vector3(x, 1.3, 0), Vector3(0.15, 2.7, 0.15))
	beam(Vector3(-size.x / 2.0 - 0.36, low + size.y + 0.3, 0), Vector3(size.x / 2.0 + 0.3, low + size.y + 0.34, 0), 0.12, 0.1, UP)
	# It is as well oiled as anything in the county.
	for y: float in [low + 0.3, low + size.y - 0.26]:
		lathe(BRASS, Vector3(-size.x / 2.0 - 0.05, y - 0.09, 0), [Vector2(0.03, 0.0), Vector2(0.03, 0.18), Vector2(0.0, 0.19)], 10)
		box(BRASS, Vector3(-size.x / 2.0 + 0.12, y, 0.03), Vector3(0.34, 0.055, 0.012))
		tint(Color(0.09, 0.07, 0.03), func() -> void: box(SHINY, Vector3(-size.x / 2.0 - 0.052, y - 0.16, 0.036), Vector3(0.022, 0.13, 0.006)))
	tint(SLATE.darkened(0.45), func() -> void: box(MATTE, Vector3(0, low + size.y / 2.0, 0), Vector3(size.x, size.y, 0.04), Basis.IDENTITY, -1, 0.0, true), 0.0)
	for y: float in [low - 0.01, low + size.y + 0.01]:
		board(TIMBER, Vector3(-size.x / 2.0, y, 0), Vector3(size.x / 2.0, y, 0), 0.06, 0.06, UP, true)
	for face: float in [1.0, -1.0]:
		var on := Transform3D(Basis.IDENTITY if face > 0.0 else Basis(UP, PI), Vector3(0, 0, face * 0.0215))
		var y := low + size.y - 0.15
		say(how.get("title" if face > 0.0 else "title_before", ""), on * Transform3D(Basis.IDENTITY, Vector3(0.1, y, 0)), Vector2(size.x - 0.2, 0.24), 0.1, "quick", "chalk", CHALK)
		for line: Array in how.get("lines" if face > 0.0 else "before", []):
			y -= 0.213
			for column: Array in [[line[0], -size.x / 2.0 + 0.06, 1.16, 0.073], [line[1], -0.04, 0.78, 0.062], [line[2], 0.66, 0.58, 0.085]]:
				say_from(column[0], on * Transform3D(Basis.IDENTITY, Vector3(column[1], y + off(0.008), 0)), Vector2(column[2], 0.2), column[3], "quick", "chalk", CHALK)
	solid(Vector3(0, low + size.y / 2.0, 0), Vector3(size.x, size.y, 0.1))


# -- What one only finds who looks ------------------------------------------------------------

## A piece of drainpipe under the turf, its end to the course, with a wire over it; and what was given to who was in it, and what he left.
func _ferret_pipe(_how: Dictionary) -> void:
	var middle := Vector3(0, 0.05, 0)
	tint(CLAY.darkened(0.25), func() -> void: lathe(MATTE, middle - Vector3(0, 0, 0.5), [Vector2(0.1, 0.0), Vector2(0.1, 0.44), Vector2(0.118, 0.45), Vector2(0.118, 0.52), Vector2(0.088, 0.52), Vector2(0.082, 0.3)], 14, Vector3.BACK))
	tint(Color(0.03, 0.025, 0.02), func() -> void: _disc(MATTE, middle + Vector3(0, 0, -0.16), 0.084, Vector3.BACK))
	for i in 4:
		var t := (i - 1.5) * 0.042
		pole(IRON, PackedVector3Array([middle + Vector3(t, -0.1, 0.03), middle + Vector3(t, 0.1, 0.03)]), [0.0025, 0.0025], 4)
		pole(IRON, PackedVector3Array([middle + Vector3(-0.1, t, 0.034), middle + Vector3(0.1, t, 0.034)]), [0.0025, 0.0025], 4)
	heap(SOIL, Vector3(0, -0.06, -0.42), [Vector2(0.4, 0.0), Vector2(0.33, 0.14), Vector2(0.2, 0.22), Vector2(0.0, 0.25)] as Array[Vector2], 0.2, 12, Vector3(1.0, 1.0, 1.05))
	for i in 14:
		tuft(LEAVES if i % 3 else STRAW, Vector3(off(0.36), 0.1, -0.42 + off(0.3)), Vector3(off(0.4), 1, off(0.4)), 0.16, 5, 0.09)
	tint(CRUST, func() -> void: lump(MATTE, Vector3(0.19, 0.02, 0.2), Vector3(0.075, 0.04, 0.05), 0.018, 0.006, Basis(UP, 0.7)))
	tint(Color(0.07, 0.05, 0.03), func() -> void:
		for i in 3:
			lump(MATTE, Vector3(-0.17 + 0.013 * i, 0.008, 0.15 + 0.008 * i), Vector3(0.012, 0.01, 0.026), 0.005, 0.001, Basis(UP, off(0.8))))
