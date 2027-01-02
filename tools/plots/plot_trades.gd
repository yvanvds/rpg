extends "res://tools/plots/plot_sheds.gd"
## What the trades along a road have in their yards (#569; docs/design/plots.md, "The trades along a road"): a wheelwright, a horse doctor, a mason with his lime, a schoolteacher, and clockmakers who are half as tall.
##
## The things are things as all others (THINGS in plot_things.gd names them too).

const CLOCK_HANDS := "res://scripts/world/clock_hands.gd"
const YELLOW := Color(0.83, 0.58, 0.1)
const BONE := Color(0.8, 0.75, 0.62)
const LIMED := Color(0.9, 0.89, 0.84)
const WET := Color(0.1, 0.14, 0.14)


# -- The wheelwright -----------------------------------------------------------------------

## A wheel "wide" metres on two nails, flat against a wall. "paint" ("#d8a520", or nothing): what colour it has; "gone": so many of its spokes are missing.
func _wall_wheel(how: Dictionary) -> void:
	var radius: float = float(how.get("wide", 0.95)) / 2.0
	var turned := Basis(Vector3.BACK, rng.randf() * TAU)
	var at := Vector3(0, 0, 0.1)
	var spokes: int = how.get("spokes", 8 + rng.randi() % 4)
	var broken: int = rng.randi() % spokes if how.get("gone", 0) else -1
	if how.has("paint"):
		tint(Color(how.paint), func() -> void: _wheel_at(at, radius, 0.06, turned, spokes, IRON, broken, MATTE), 0.1)
		# Lines along its felloes, as on a wagon for feast days.
		tint(Color(0.16, 0.1, 0.07), func() -> void: ring(MATTE, at + Vector3(0, 0, 0.036), radius * 0.89, 0.006, Vector3.BACK))
	else:
		_wheel_at(at, radius, 0.06, turned, spokes, IRON, broken)
	for x: float in [-0.13, 0.16]:
		pole(IRON, PackedVector3Array([Vector3(x, radius * 0.86, -0.06), Vector3(x, radius * 0.87, 0.16), Vector3(x, radius * 0.91, 0.17)]), [0.011, 0.008], 5)


## Where a rim is made red and goes round its wheel: a ring of stones with coals in it and a rim on them, tongs, and a can to have the wheel shrink. "wide" metres (2.1).
func _tyre_pit(how: Dictionary) -> void:
	var radius: float = float(how.get("wide", 2.1)) / 2.0
	var count := ceili(TAU * radius / 0.3)
	for i in count:
		var turn := TAU * (i + off(0.3)) / count
		lump(STONE, Vector3(cos(turn), 0, sin(turn)) * (radius + off(0.06)) + UP * 0.02, Vector3(rng.randf_range(0.24, 0.36), rng.randf_range(0.2, 0.32), rng.randf_range(0.2, 0.28)), 0.06, 0.018, Basis(UP, -turn + PI / 2.0 + off(0.16)))
	tint(Color(0.2, 0.185, 0.17), func() -> void: heap(MATTE, UP * -0.05, [Vector2(radius * 1.02, 0.0), Vector2(radius * 0.82, 0.09), Vector2(radius * 0.45, 0.07), Vector2(0.0, 0.1)] as Array[Vector2], 0.1, 22))
	for i in 26:
		var turn := rng.randf() * TAU
		var away := radius * sqrt(rng.randf()) * 0.84
		tint(SOOT if i % 4 else Color(0.5, 0.47, 0.43), func() -> void: lump(MATTE, Vector3(cos(turn) * away, 0.05, sin(turn) * away), Vector3(rng.randf_range(0.06, 0.15), 0.06, 0.07), 0.02, 0.008, Basis(UP, rng.randf() * PI)))
	var round := PackedVector3Array()
	for k in 29:
		var turn := TAU * k / 28.0
		round.append(Vector3(cos(turn) * radius * 0.66 + 0.06, 0.125 + 0.02 * sin(turn + 0.6), sin(turn) * radius * 0.66 - 0.04))
	tint(RUST, func() -> void: pole(MATTE, round, [0.03, 0.03], 6, false))
	for side: float in [-1.0, 1.0]:
		pole(IRON, PackedVector3Array([Vector3(side * 0.03 + 0.5, 0.16, radius * 0.5), Vector3(0.5 - side * 0.05, 0.2, radius * 0.98), Vector3(0.52 - side * 0.09, 0.05, radius * 1.65)]), [0.014, 0.01], 5)
	solid_round(UP * -0.1, radius * 2.0 + 0.24, 0.27)


## A wagon with three wheels: where the fourth was there are blocks, and on its boards lies a cushion, as everybody sits there. "cushion": its colour.
func _bench_wagon(how: Dictionary) -> void:
	var up := 0.68
	var tilt := Basis.from_euler(Vector3(0.012, 0, -0.03))
	var put := func(at: Vector3) -> Vector3: return UP * up + tilt * at
	for i in 5:
		board(BOARDS, put.call(Vector3(-1.5 + off(0.05), 0, (i - 2) * 0.235)), put.call(Vector3(1.5 + off(0.05), 0, (i - 2) * 0.235)), 0.225, 0.035, Vector3.BACK)
	for z: float in [-0.5, 0.5]:
		beam(put.call(Vector3(-1.56, -0.08, z)), put.call(Vector3(1.56, -0.08, z)), 0.1, 0.1, UP)
	# A side is left, at the back; one leans on it.
	for k in 2:
		board(PAINT, put.call(Vector3(-1.5, 0.18 + 0.22 * k, -0.6)), put.call(Vector3(1.5 - 0.24 * k, 0.18 + 0.22 * k, -0.6)), 0.19, 0.024)
	for x: float in [-1.35, -0.1, 1.2]:
		beam(put.call(Vector3(x, -0.12, -0.56)), put.call(Vector3(x + 0.02, 0.52, -0.66)), 0.05, 0.05)
	for x: float in [-1.0, 1.0]:
		pole(TIMBER, PackedVector3Array([Vector3(x, 0.47, -0.82), Vector3(x, 0.47, 0.82)]), [0.05, 0.05], 8)
		box(TIMBER, Vector3(x, 0.55, 0), Vector3(0.14, 0.14, 1.0))
		for z: float in [-1.0, 1.0]:
			if x > 0.0 and z > 0.0:
				# What is there instead: what was left over of an elm.
				var y := -0.12
				for i in 3:
					var high := rng.randf_range(0.17, 0.22)
					box(TIMBER, Vector3(x + off(0.03), y + high / 2.0, 0.52 + off(0.03)), Vector3(0.4 - 0.05 * i, high, 0.32 - 0.03 * i), Basis(UP, off(0.25)), 0)
					y += high
				solid(Vector3(x, 0.2, 0.52), Vector3(0.42, 0.7, 0.36))
				continue
			_wheel_at(Vector3(x, 0.47, z * 0.74), 0.47 if x > 0.0 else 0.5, 0.06, Basis.IDENTITY, 10 if x > 0.0 else 12)
			solid(Vector3(x, 0.45, z * 0.74), Vector3(0.9, 0.95, 0.1))
	# The pole with which it was drawn, its end on the ground.
	beam(Vector3(-1.1, 0.5, 0), Vector3(-3.0, 0.02, 0.12), 0.085, 0.085)
	tint(Color(how.get("cushion", "#7d3b36")), func() -> void:
		lump(MATTE, put.call(Vector3(0.28, 0.075, 0.2)), Vector3(0.78, 0.13, 0.46), 0.06, 0.012, Basis(UP, 0.07) * tilt)
		for x: float in [-0.09, 0.64]:
			for z: float in [0.0, 0.4]:
				lump(MATTE, put.call(Vector3(x, 0.07, z)), Vector3(0.05, 0.05, 0.05), 0.02, 0.0))
	solid(put.call(Vector3(0, -0.03, 0)), Vector3(3.1, 0.2, 1.2), tilt)
	solid(put.call(Vector3(0, 0.3, -0.62)), Vector3(3.0, 0.5, 0.1), tilt)
	solid(Vector3(-2.05, 0.26, 0.06), Vector3(1.9, 0.1, 0.1), Basis(Vector3.BACK, 0.25))


## Planks that lie for seven years, on each other with slats between, so that the wind goes through: "long" metres (2.9), "layers" of them (7). Boards with stones on them keep off the rain. With a "year" that is chalked on a tag.
func _seasoning(how: Dictionary) -> void:
	var long: float = how.get("long", 2.9)
	var layers: int = how.get("layers", 7)
	var wide: float = how.get("wide", 1.05)
	for x: float in [-0.4, 0.02, 0.41]:
		lump(STONE, Vector3(x * long, -0.02, -wide * 0.33), Vector3(0.3, 0.34, 0.28), 0.06)
		lump(STONE, Vector3(x * long, -0.02, wide * 0.33), Vector3(0.3, 0.34, 0.28), 0.06)
		beam(Vector3(x * long, 0.19, -wide * 0.52), Vector3(x * long, 0.19, wide * 0.52), 0.09, 0.09, UP)
	var y := 0.25
	for i in layers:
		var thick := rng.randf_range(0.045, 0.085)
		var z := -wide / 2.0
		while z < wide / 2.0 - 0.1:
			var own := minf(rng.randf_range(0.2, 0.38), wide / 2.0 + 0.04 - z)
			var from := -long / 2.0 + off(0.14)
			var to := long / 2.0 + off(0.14)
			# As it was sawn: with the bark still on one side of some.
			board(TIMBER if i % 3 else BOARDS, Vector3(from, y + thick / 2.0, z + own / 2.0), Vector3(to, y + thick / 2.0, z + own / 2.0), own - 0.02, thick, Vector3.BACK)
			z += own
		y += thick
		if i < layers - 1:
			for x: float in [-0.42, -0.02, 0.4]:
				beam(Vector3(x * long + off(0.03), y + 0.014, -wide * 0.51), Vector3(x * long + off(0.03), y + 0.014, wide * 0.5), 0.032, 0.028, UP)
			y += 0.028
	for i in 3:
		board(BOARDS, Vector3(-long * 0.54, y + 0.06 + 0.025 * i, wide * (0.38 - 0.38 * i)), Vector3(long * 0.54, y + 0.07 + 0.025 * i, wide * (0.38 - 0.38 * i)), wide * 0.44, 0.024, Vector3(0, -0.14, 1.0))
	for x: float in [-0.33, 0.06, 0.36]:
		lump(STONE, Vector3(x * long, y + 0.17, off(0.2)), Vector3(0.26, 0.15, 0.22), 0.05, 0.02, Basis(UP, off(1.0)))
	if how.has("year"):
		box(BOARDS, Vector3(long * 0.27, y * 0.55, wide / 2.0 + 0.075), Vector3(0.36, 0.19, 0.016), Basis(Vector3.BACK, 0.05), 0, 0.0, true)
		say(how.year, Transform3D(Basis(Vector3.BACK, 0.05), Vector3(long * 0.27, y * 0.55, wide / 2.0 + 0.085)), Vector2(0.4, 0.22), 0.05, how.get("hand", "quick"), "chalk", CHALK)
	solid(Vector3(0, y / 2.0, 0), Vector3(long + 0.1, y + 0.3, wide + 0.08))


## Something under a sheet, which nobody is told about: "long" by "wide" metres and "high"; it has corners, and a wheel.
func _sheeted(how: Dictionary) -> void:
	var half := Vector2(how.get("long", 2.5), how.get("wide", 1.4)) / 2.0
	var high: float = how.get("high", 1.35)
	_wheel_at(Vector3(-half.x * 0.56, 0.36, half.y * 0.93), 0.37, 0.05, Basis(Vector3.RIGHT, -0.04), 12, BRASS)
	_wheel_at(Vector3(half.x * 0.62, 0.27, half.y * 0.9), 0.28, 0.05, Basis.IDENTITY, 10, BRASS)
	# What is under it: a back that is higher, something round in the middle, and something thin that sticks up.
	var tall := func(x: float, z: float) -> float:
		var back := 0.78 + 0.22 * smoothstep(0.1, 0.7, x) - 0.2 * smoothstep(-0.3, -0.9, x)
		return high * (back + 0.1 * exp(-pow((x + 0.25) / 0.16, 2.0) - pow(z / 0.3, 2.0)) - 0.08 * z * z)
	var pale := Color(how.get("color", "#a8a08a"))
	cloth(func(u: float, v: float) -> Vector4:
		var s := Vector2(u * 2.0 - 1.0, v * 2.0 - 1.0) * 1.72
		var on := Vector2(clampf(s.x, -1.0, 1.0), clampf(s.y, -1.0, 1.0))
		var down := clampf((s - on).length() / 0.72, 0.0, 1.0)
		var way := (s - on).normalized() if down > 0.0 else Vector2.ZERO
		var folds := sin((s.x * absf(way.y) + s.y * absf(way.x)) * 9.0 + 2.0 * sin(s.x * 2.0)) * down * down
		var sags := 0.035 * sin(s.x * 5.0 + s.y * 3.0) * (1.0 - down)
		var out := (0.05 + 0.09 * down + 0.06 * folds) * minf(down * 6.0, 1.0)
		var top: float = tall.call(on.x, on.y)
		var low := 0.1 + 0.2 * smoothstep(0.1, 0.9, way.y) + 0.07 * sin(s.x * 3.1 + 1.0)
		return Vector4(on.x * half.x + way.x * out, lerpf(top + sags, low, pow(down, 0.86)), -(on.y * -half.y) + way.y * out, 0.02 * down * down), 42, 34, pale)
	# It is tied round, twice.
	for x: float in [-0.48, 0.34]:
		var top: float = tall.call(x, 0.0) + 0.02
		rope(Vector3(x * half.x, top, half.y * 0.96), Vector3(x * half.x + 0.05, top, -half.y * 0.96), 0.014, -0.02)
		rope(Vector3(x * half.x, top, half.y * 0.96), Vector3(x * half.x - 0.05, 0.28, half.y + 0.19), 0.014)
		rope(Vector3(x * half.x + 0.05, top, -half.y * 0.96), Vector3(x * half.x + 0.08, 0.24, -half.y - 0.19), 0.014)
	solid(UP * high * 0.42, Vector3(half.x * 2.0 + 0.25, high * 0.95, half.y * 2.0 + 0.3))


## Beans along "long" metres (2.6) of old spokes, that stand in pairs with their heads tied together over a rod, as the spokes of no two wheels were as long.
func _bean_spokes(how: Dictionary) -> void:
	var long: float = how.get("long", 2.6)
	var count := maxi(3, roundi(long / 0.42))
	var tops := PackedVector3Array()
	for i in count:
		var x := lerpf(-long / 2.0, long / 2.0, i / float(count - 1)) + off(0.07)
		var high := rng.randf_range(1.3, 1.62)
		tops.append(Vector3(x, high - 0.13, off(0.03)))
		for side: float in [-1.0, 1.0]:
			pole(TIMBER, PackedVector3Array([Vector3(x + off(0.04), -0.2, side * 0.34), Vector3(x + off(0.05), high * 0.6, side * 0.11), Vector3(x + off(0.03), high + off(0.07), -side * 0.05)]), [0.02, 0.029, 0.014], 6)
		ring(ROPE, tops[-1], 0.045, 0.012)
	stick(tops[0] + Vector3(-0.16, 0.02, 0), tops[-1] + Vector3(0.16, 0.02, 0), 0.02, 0.014, BARK, 6, 1.6)
	leaves(int(long * 150.0), func() -> Array:
		var i := rng.randi() % count
		var t := pow(rng.randf(), 0.75)
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var turn := rng.randf() * TAU
		var out := Vector3(cos(turn) * 0.7, 0.25, sin(turn) + side * 0.7).normalized()
		return [Vector3(tops[i].x, t * tops[i].y, side * lerpf(0.34, 0.03, t)) + out * 0.07 + off3(0.05), out], 0.13, LEAVES, 0.12)
	# Flowers: red ones, as the beans that are eaten with their skins have.
	for i in int(long * 9.0):
		var k := rng.randi() % count
		var t := rng.randf_range(0.3, 0.95)
		tint(Color(0.72, 0.13, 0.08), func() -> void: lump(MATTE, Vector3(tops[k].x + off(0.12), t * tops[k].y, (1.0 if i % 2 else -1.0) * (lerpf(0.34, 0.03, t) + 0.12)), Vector3.ONE * 0.034, 0.014, 0.004))
	solid(UP * 0.6, Vector3(long + 0.1, 1.3, 0.4))


# -- The horse doctor ----------------------------------------------------------------------

## To hang a horse in that may not stand: two pairs of legs with a beam over them, tackle, a broad belt of sailcloth, and a winch. "wide" metres between its legs (2.7).
func _horse_sling(how: Dictionary) -> void:
	var half: float = float(how.get("wide", 2.7)) / 2.0
	var high := 3.0
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			beam(Vector3(x * (half + 0.12), -0.5, z * 0.95), Vector3(x * half, high - 0.06, z * 0.07), 0.15, 0.14)
			solid(Vector3(x * (half + 0.06), high / 2.0, z * 0.5), Vector3(0.16, high + 0.2, 0.16), Basis(Vector3.RIGHT, -z * 0.3))
		beam(Vector3(x * (half + 0.08), 1.0, -0.66), Vector3(x * (half + 0.08), 1.03, 0.66), 0.09, 0.1, Vector3.RIGHT)
		# Padded, at the height of a horse that leans on it.
		tint(LINEN.darkened(0.3), func() -> void: pole(MATTE, PackedVector3Array([Vector3(x * (half - 0.06), 1.04, -0.42), Vector3(x * (half - 0.08), 1.03, 0), Vector3(x * (half - 0.06), 1.05, 0.44)]), [0.08, 0.09, 0.075], 9))
	beam(Vector3(-half - 0.36, high, 0.02), Vector3(half + 0.3, high + 0.03, -0.01), 0.19, 0.2)
	# The belt hangs as though there were a horse in it.
	var belt := func(u: float, v: float) -> Vector4:
		var turn := lerpf(-1.15, 1.15, v)
		var at := Vector3((u - 0.5) * 0.86, 1.26 - 0.46 * cos(turn * 1.25), 0.5 * sin(turn))
		return Vector4(at.x, at.y + 0.025 * sin(u * 9.0), at.z, 0.012)
	cloth(belt, 8, 14, Color(0.66, 0.6, 0.46))
	for x: float in [-0.43, 0.43]:
		for z: float in [-1.0, 1.0]:
			rope(Vector3(x, 1.2, z * 0.46), Vector3(x * 0.72, 2.16, z * 0.05), 0.018)
		beam(Vector3(x * 0.72, 2.14, -0.34), Vector3(x * 0.72, 2.16, 0.34), 0.07, 0.07, UP)
		lathe(TIMBER, Vector3(x * 0.72, 2.42, -0.05), [Vector2(0.0, 0.0), Vector2(0.085, 0.01), Vector2(0.085, 0.09), Vector2(0.0, 0.1)], 12, Vector3.BACK)
		for k: float in [-0.03, 0.03]:
			rope(Vector3(x * 0.72 + k, 2.44, 0), Vector3(x * 0.74 + k, high - 0.1, 0), 0.012)
		rope(Vector3(x * 0.72, 2.18, 0), Vector3(x * 0.72, 2.4, 0), 0.016)
	rope(Vector3(0.31, high - 0.12, 0.05), Vector3(half - 0.14, high - 0.1, 0.12), 0.014, 0.06)
	rope(Vector3(half - 0.06, high - 0.1, 0.13), Vector3(half + 0.14, 0.78, 0.5), 0.014)
	pole(TIMBER, PackedVector3Array([Vector3(half + 0.24, 0.74, 0.18), Vector3(half + 0.24, 0.74, 0.8)]), [0.09, 0.09], 10)
	pole(IRON, PackedVector3Array([Vector3(half + 0.24, 0.74, 0.8), Vector3(half + 0.24, 0.74, 0.92), Vector3(half + 0.42, 0.6, 0.94), Vector3(half + 0.42, 0.6, 1.1)]), [0.014, 0.014], 6)


## A box with sand, in which one rolls, when one is a horse: "long" by "wide" metres. The hollow is where the last one did.
func _sandbox(how: Dictionary) -> void:
	var half := Vector2(how.get("long", 3.8), how.get("wide", 3.1)) / 2.0
	# It was made round a horse, and has as many sides as there were logs.
	var corners: Array[Vector3] = []
	for i in 7:
		var turn := TAU * (i + off(0.14)) / 7.0
		corners.append(Vector3(cos(turn) * half.x, 0, sin(turn) * half.y) * (1.0 + off(0.05)))
	for i in 7:
		var a := corners[i]
		var b := corners[(i + 1) % 7]
		var way := (b - a).normalized()
		pole(BARK, PackedVector3Array([a - way * 0.16 + UP * 0.07, (a + b) / 2.0 + UP * (0.09 + off(0.02)), b + way * 0.14 + UP * 0.06]), [0.13, 0.115], 9, true, TIMBER)
	var on := skin.surface(MATTE)
	var first := on.vertices.size()
	tint(SAND, func() -> void:
		cloth(func(u: float, v: float) -> Vector4:
			var turn := u * TAU
			var away := v * 0.97
			# Out to the logs, as far as they are there.
			var k := fposmod(u * 7.0, 7.0)
			var rim := corners[int(k) % 7].lerp(corners[(int(k) + 1) % 7], k - floorf(k))
			var at := rim * away
			var hollow := exp(-pow((at.x + 0.2) / 0.85, 2.0) - pow((at.z - 0.15) / 0.5, 2.0))
			return Vector4(at.x, 0.115 - 0.085 * hollow + 0.03 * sin(at.x * 4.1 + turn) * sin(at.z * 5.0) * smoothstep(1.0, 0.7, v), at.z, 0.0), 35, 9, SAND, MATTE))
	stain(MATTE, first, SAND.darkened(0.3), func(at: Vector3) -> float: return 0.7 * exp(-pow((at.x + 0.2) / 0.7, 2.0) - pow((at.z - 0.15) / 0.38, 2.0)))
	covers = Rect2(-half * 1.04, half * 2.08)


## The skull of a horse at [param there], its teeth down and its nose to +Z, [param size] against that of a large one (0.62 m).
func _horse_skull(there: Transform3D, size := 1.0) -> void:
	var put := func(x: float, y: float, z: float) -> Vector3: return there * (Vector3(x, y, z) * size)
	var ways := there.basis
	tint(BONE, func() -> void:
		var rings := []
		for one: Array in [[0.15, -0.17, 0.05, 0.05], [0.16, -0.12, 0.1, 0.075], [0.17, -0.02, 0.115, 0.09], [0.15, 0.08, 0.1, 0.09], [0.11, 0.2, 0.07, 0.078], [0.06, 0.32, 0.052, 0.06], [0.02, 0.42, 0.045, 0.04], [0.0, 0.46, 0.03, 0.02]]:
			rings.append([put.call(0.0, one[0], one[1]), ways.x * float(one[2]) * size, ways.y * float(one[3]) * size])
		_loft(MATTE, rings, 14)
		for side: float in [-1.0, 1.0]:
			# The cheek, and the jaw with its teeth.
			pole(MATTE, PackedVector3Array([put.call(side * 0.085, 0.17, -0.08), put.call(side * 0.125, 0.14, 0.03), put.call(side * 0.075, 0.09, 0.17)]), [0.018 * size, 0.014 * size], 6)
			_loft(MATTE, [[put.call(side * 0.07, 0.06, -0.14), ways.z * 0.05 * size, ways.x * 0.012 * size], [put.call(side * 0.07, -0.06, -0.1), ways.z * 0.075 * size, ways.x * 0.014 * size], [put.call(side * 0.05, -0.05, 0.12), (ways.y * 0.05 + ways.z * 0.01) * size, ways.x * 0.014 * size], [put.call(side * 0.028, -0.01, 0.36), ways.y * 0.024 * size, ways.x * 0.016 * size]], 8)
			for i in 5:
				lump(MATTE, put.call(side * 0.05, 0.022, 0.1 + 0.032 * i), Vector3(0.02, 0.06, 0.027) * size, 0.006, 0.0, ways)
		for i in 4:
			lump(MATTE, put.call(-0.03 + 0.02 * i, 0.0, 0.45), Vector3(0.017, 0.05, 0.016) * size, 0.005, 0.0, ways))
	tint(SOOT, func() -> void:
		for side: float in [-1.0, 1.0]:
			lump(MATTE, put.call(side * 0.086, 0.17, 0.035), Vector3(0.035, 0.055, 0.065) * size, 0.02 * size, 0.0, ways)
			lump(MATTE, put.call(side * 0.022, 0.065, 0.39), Vector3(0.018, 0.03, 0.075) * size, 0.01 * size, 0.0, ways))


## The bones of a pony, wired together as it stood, on a plinth with its "name" on it; "high" metres to its withers (1.05).
func _pony_bones(how: Dictionary) -> void:
	var high: float = how.get("high", 1.05)
	var foot := 0.2
	for z: float in [-0.5, 0.5]:
		beam(Vector3(-0.3, 0.02, z), Vector3(0.3, 0.02, z), 0.12, 0.2, UP)
	for i in 3:
		board(BOARDS, Vector3((i - 1) * 0.21, foot - 0.035, -0.84 + off(0.02)), Vector3((i - 1) * 0.21, foot - 0.035, 0.86 + off(0.02)), 0.2, 0.045, Vector3.RIGHT)
	var back := PackedVector3Array()
	for one: Vector2 in [Vector2(-0.62, 0.9), Vector2(-0.5, 0.99), Vector2(-0.3, 1.0), Vector2(0.0, 0.95), Vector2(0.25, 0.97), Vector2(0.4, 1.0), Vector2(0.54, 1.1), Vector2(0.66, 1.26), Vector2(0.72, 1.36)]:
		back.append(Vector3(0, foot + one.y * high, one.x * high))
	tint(BONE, func() -> void:
		pole(MATTE, back, [0.021, 0.02, 0.022, 0.02, 0.021, 0.023, 0.025, 0.024, 0.018], 7)
		# Each bone of its back has a thorn on it.
		for i in 30:
			var t := i / 29.0 * (back.size() - 1)
			var at := back[int(t)].lerp(back[mini(int(t) + 1, back.size() - 1)], t - floorf(t))
			lump(MATTE, at, Vector3(0.062, 0.034, 0.032), 0.01, 0.0)
			pole(MATTE, PackedVector3Array([at, at + Vector3(0, 0.05 + 0.045 * exp(-pow((t - 4.6) / 1.1, 2.0)), -0.03)]), [0.009, 0.005], 4)
		# Its tail.
		pole(MATTE, PackedVector3Array([back[0], back[0] + Vector3(0, -0.06, -0.1), back[0] + Vector3(0.02, -0.28, -0.14)]), [0.015, 0.005], 5)
		for side: float in [-1.0, 1.0]:
			for i in 12:
				var z := lerpf(0.36, -0.22, i / 11.0) * high
				var wide := (0.1 + 0.085 * sin(PI * clampf((i + 2.0) / 12.0, 0.0, 1.0))) * high
				var deep := (0.34 + 0.07 * sin(PI * i / 9.0)) * high if i < 9 else (0.34 - 0.06 * (i - 8)) * high
				var top := foot + 0.965 * high
				pole(MATTE, PackedVector3Array([Vector3(0, top, z), Vector3(side * wide * 0.75, top - 0.03, z - 0.02), Vector3(side * wide, top - deep * 0.5, z - 0.05), Vector3(side * wide * (0.62 if i < 8 else 0.9), top - deep, z - 0.03 if i < 8 else z - 0.07)]), [0.011, 0.007], 5)
			# The shoulder and the hip, and the four legs, one of them a little before the others.
			_loft(MATTE, [[Vector3(side * 0.1, foot + 0.97 * high, 0.3 * high), Vector3(0, 0, 0.075), Vector3(0.01, 0, 0)], [Vector3(side * 0.15, foot + 0.78 * high, 0.38 * high), Vector3(0, 0, 0.045), Vector3(0.014, 0, 0)], [Vector3(side * 0.15, foot + 0.68 * high, 0.43 * high), Vector3(0, 0, 0.026), Vector3(0.022, 0, 0)]], 8)
			_loft(MATTE, [[Vector3(side * 0.03, foot + 0.99 * high, -0.36 * high), Vector3(0, 0, 0.05), Vector3(0.02, 0, 0)], [Vector3(side * 0.15, foot + 0.93 * high, -0.36 * high), Vector3(0, 0, 0.045), Vector3(0.018, 0, 0)], [Vector3(side * 0.1, foot + 0.8 * high, -0.52 * high), Vector3(0, 0, 0.04), Vector3(0.02, 0, 0)]], 8)
			var step := 0.06 * side
			for leg: Array in [[[0.68, 0.43], [0.52, 0.34], [0.3, 0.38], [0.12, 0.385], [0.05, 0.42], [0.0, 0.43]], [[0.84, -0.44], [0.58, -0.3], [0.34, -0.5], [0.12, -0.5], [0.05, -0.46], [0.0, -0.45]]]:
				var path := PackedVector3Array()
				for k in leg.size():
					path.append(Vector3(side * lerpf(0.15, 0.13, k / 5.0), foot + float(leg[k][0]) * high, (float(leg[k][1]) + step * k / 5.0) * high))
				for k in 5:
					pole(MATTE, PackedVector3Array([path[k], path[k].lerp(path[k + 1], 0.5), path[k + 1]]), [0.024, 0.014, 0.022] if k < 3 else [0.02, 0.014, 0.018], 6)
					if k > 0:
						lump(MATTE, path[k], Vector3.ONE * 0.052, 0.02, 0.0)
				lathe(MATTE, path[5], [Vector2(0.052, 0.0), Vector2(0.036, 0.055), Vector2(0.0, 0.06)], 9))
	_horse_skull(Transform3D(Basis(Vector3.RIGHT, 0.55), back[-1] + Vector3(0, -0.08, 0.09)), high * 0.72)
	# What keeps him up.
	pole(IRON, PackedVector3Array([Vector3(0, foot, 0.06), Vector3(0, foot + 0.94 * high, 0.06)]), [0.013, 0.013], 6)
	if how.has("name"):
		box(BOARDS, Vector3(0, 0.1, 0.9), Vector3(0.68, 0.15, 0.025), Basis(Vector3.RIGHT, -0.12), 0, 0.0, true)
		say(how.name, Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(0, 0.1, 0.914)), Vector2(0.66, 0.14), 0.062, how.get("hand", "neat"), "paint")
	solid(UP * 0.08, Vector3(0.66, 0.24, 1.74))
	solid(Vector3(0, foot + 0.6 * high, 0), Vector3(0.36, 0.95 * high, 1.25 * high))
	solid(Vector3(0, foot + 1.25 * high, 0.75 * high), Vector3(0.24, 0.5, 0.5))


## A tub to stand in up to one's knees, with a ramp up to it, as what has to stand in it doesn't climb. "wide" metres (1.9), "high" (0.72); the ramp is to the front.
func _leg_tub(how: Dictionary) -> void:
	var wide: float = how.get("wide", 1.9)
	var high: float = how.get("high", 0.72)
	var within := _staves(UP * -0.04, high, wide, UP, 0.0, TIMBER, true, 0.0, 0.05, 0.84)
	tint(WET, func() -> void: _disc(SHINY, UP * high * 0.8, within, UP), 0.0)
	var long := 2.5
	var z := wide / 2.0 + 0.06
	var tilt := atan2(high, long)
	for i in 4:
		var x := (i - 1.5) * 0.29
		board(BOARDS, Vector3(x, high - 0.02, z), Vector3(x, 0.01, z + long), 0.275, 0.05, Vector3.RIGHT)
	for i in 8:
		var t := (i + 0.6) / 8.3
		beam(Vector3(-0.55, lerpf(high, 0.02, t) + 0.025, z + long * t), Vector3(0.55, lerpf(high, 0.02, t) + 0.025 + off(0.006), z + long * t + off(0.03)), 0.05, 0.035, UP)
	for x: float in [-0.5, 0.5]:
		beam(Vector3(x, high - 0.09, z), Vector3(x, -0.06, z + long), 0.09, 0.08, UP)
		beam(Vector3(x, -0.3, z + 0.12), Vector3(x, high - 0.1, z + 0.1), 0.09, 0.09)
		beam(Vector3(x, -0.3, z + 1.1), Vector3(x, high * 0.5, z + 1.1), 0.08, 0.08)
	solid_round(UP * -0.1, wide + 0.08, high + 0.08)
	solid(Vector3(0, high / 2.0 - 0.08, z + long / 2.0), Vector3(1.16, 0.12, sqrt(long * long + high * high)), Basis(Vector3.RIGHT, tilt))


## Bottles on a shelf under a window, "count" of them (11), in the order of what they smell of: that is, as large and as green as they came. "long" metres.
func _bottle_sill(how: Dictionary) -> void:
	var count: int = how.get("count", 11)
	var long: float = how.get("long", 1.15)
	board(BOARDS, Vector3(-long / 2.0, 0, 0.1), Vector3(long / 2.0, 0.004, 0.1), 0.2, 0.03, Vector3.BACK)
	for x: float in [-0.38, 0.4]:
		beam(Vector3(x * long, -0.17, 0.01), Vector3(x * long, -0.02, 0.15), 0.035, 0.03)
	var x := -long / 2.0 + 0.06
	for i in count:
		var half := rng.randf_range(0.022, 0.042)
		var high := rng.randf_range(0.11, 0.24)
		x += half
		if x > long / 2.0 - 0.02:
			break
		var color: Color = [GLASS, Color(0.32, 0.2, 0.06), Color(0.1, 0.2, 0.26), Color(0.42, 0.44, 0.36), Color(0.24, 0.08, 0.06), GLASS.lightened(0.15)][rng.randi() % 6]
		var z := 0.1 + off(0.025)
		tint(color, func() -> void: lathe(SHINY, Vector3(x, 0.015, z), [Vector2(0.0, 0.0), Vector2(half, 0.0), Vector2(half, high * 0.55), Vector2(half * 0.7, high * 0.68), Vector2(half * 0.34, high * 0.76), Vector2(half * 0.34, high), Vector2(half * 0.46, high), Vector2(0.0, high + 0.004)], 9))
		lathe(TIMBER, Vector3(x, 0.014 + high, z), [Vector2(half * 0.28, 0.0), Vector2(half * 0.32, 0.022), Vector2(0.0, 0.024)], 6)
		x += half + rng.randf_range(0.006, 0.045)


# -- The mason -----------------------------------------------------------------------------

## A kiln for lime, as high as a man ("high", 1.75), with a hole to draw it by, and planks up to its mouth. What ran down it is white.
func _lime_kiln(how: Dictionary) -> void:
	var high: float = how.get("high", 1.75)
	var wide := high * 0.56
	var on := skin.surface(STONE)
	var first := on.vertices.size()
	# Course on course of stones, each a little farther in; over the hole there is a long one.
	var rows := 8
	for row in rows:
		var t := (row + 0.5) / rows
		var away := wide * lerpf(1.0, 0.74, t * t)
		var up := high / rows
		var count := ceili(TAU * away / 0.34)
		var starts := rng.randf()
		for i in count:
			var turn := TAU * (i + starts + off(0.12)) / count
			var aside := absf(wrapf(turn - PI / 2.0, -PI, PI)) * away
			if row < 3 and aside < 0.34:
				continue
			lump(STONE, Vector3(cos(turn) * away, up * (row + 0.5) - 0.04 + off(0.008), sin(turn) * away), Vector3(TAU * away / count - 0.008, up - 0.006, 0.34 + off(0.03)), 0.04, 0.012, Basis(UP, -turn + PI / 2.0))
	lump(STONE, Vector3(0, high * 0.4, wide * 0.99), Vector3(0.96, 0.17, 0.34), 0.04, 0.012)
	for x: float in [-1.0, 1.0]:
		lump(STONE, Vector3(x * 0.4, high * 0.15, wide * 1.0), Vector3(0.2, high * 0.42, 0.36), 0.04, 0.012)
	stain(STONE, first, LIMED, func(at: Vector3) -> float: return 0.75 * smoothstep(high * 0.45, high, at.y + 0.3 * sin(atan2(at.z, at.x) * 5.0)) + 0.4 * smoothstep(0.35, 0.0, at.y) * float(at.z > wide * 0.5))
	# Dark within, with what still glows at the bottom, and white heaped up to its mouth.
	dark(Vector3(0, high * 0.16, wide * 0.55), Vector3(0.72, high * 0.52, wide * 0.9), Basis.IDENTITY, SOOT)
	tint(LIMED, func() -> void:
		heap(MATTE, UP * (high - 0.24), [Vector2(wide * 0.66, 0.0), Vector2(wide * 0.5, 0.1), Vector2(wide * 0.2, 0.2), Vector2(0.0, 0.22)] as Array[Vector2], 0.16, 16)
		heap(MATTE, Vector3(0.06, -0.03, wide * 1.28), [Vector2(0.46, 0.0), Vector2(0.3, 0.1), Vector2(0.0, 0.19)] as Array[Vector2], 0.24, 14))
	for i in 9:
		lump(STONE, Vector3(off(wide * 0.45), high + 0.01 + off(0.03), off(wide * 0.45)), Vector3.ONE * rng.randf_range(0.1, 0.17), 0.04, 0.02, Basis.from_euler(off3(1.0)))
	# Up the side, for who carries it.
	for z: float in [-0.13, 0.13]:
		board(BOARDS, Vector3(-wide * 0.74, high - 0.02, z), Vector3(-wide - 1.9, 0.02, z), 0.24, 0.045, Vector3.BACK)
	for i in 6:
		var t := (i + 0.7) / 6.6
		beam(Vector3(lerpf(-wide * 0.74, -wide - 1.9, t), lerpf(high, 0.03, t) + 0.03, -0.24), Vector3(lerpf(-wide * 0.74, -wide - 1.9, t), lerpf(high, 0.03, t) + 0.03, 0.24), 0.045, 0.03, UP)
	solid_round(UP * -0.2, wide * 2.0 + 0.3, high + 0.2)
	var from := Vector3(-wide * 0.74, high, 0)
	var to := Vector3(-wide - 1.9, 0, 0)
	solid((from + to) / 2.0, Vector3(from.distance_to(to), 0.1, 0.5), Basis(Vector3.BACK, atan2(high, from.x - to.x)))


## A pit with lime under boards, "long" by "wide" metres. One board is off it, and it is white in there; the "tag" says since when it lies.
func _lime_pit(how: Dictionary) -> void:
	var half := Vector2(how.get("long", 1.7), how.get("wide", 1.15)) / 2.0
	for side: float in [-1.0, 1.0]:
		beam(Vector3(-half.x - 0.07, 0.07, side * half.y), Vector3(half.x + 0.05, 0.075, side * half.y), 0.13, 0.22)
		beam(Vector3(side * half.x, 0.065, -half.y), Vector3(side * half.x, 0.07, half.y), 0.22, 0.13, UP)
	tint(LIMED, func() -> void:
		box(MATTE, Vector3(0, 0.085, 0), Vector3(half.x * 2.0 - 0.1, 0.02, half.y * 2.0 - 0.1))
		for i in 7:
			lump(MATTE, Vector3(off(half.x), 0.11, half.y * (1.0 if i % 2 else -1.0) + off(0.12)), Vector3(rng.randf_range(0.08, 0.2), 0.025, 0.1), 0.01, 0.01, Basis(UP, off(1.5))))
	var x := -half.x + 0.03
	var is_off := rng.randi_range(2, 3)
	var k := 0
	while x < half.x - 0.08:
		var own := minf(rng.randf_range(0.19, 0.29), half.x - x + 0.03)
		if k != is_off:
			board(BOARDS, Vector3(x + own / 2.0, 0.2, -half.y - rng.randf_range(0.05, 0.12)), Vector3(x + own / 2.0 + off(0.012), 0.2, half.y + rng.randf_range(0.05, 0.12)), own - 0.012, 0.036, Vector3.RIGHT)
		else:
			board(BOARDS, Vector3(x + own * 0.9, 0.245, -half.y - 0.34), Vector3(x + own * 1.5, 0.245, half.y - 0.26), own, 0.036, Vector3.RIGHT)
		x += own
		k += 1
	if how.has("tag"):
		beam(Vector3(half.x + 0.16, -0.25, 0), Vector3(half.x + 0.16, 0.5, 0), 0.04, 0.03)
		box(BOARDS, Vector3(half.x + 0.16, 0.46, 0.028), Vector3(0.42, 0.16, 0.016), Basis.IDENTITY, 0, 0.0, true)
		say(how.tag, Transform3D(Basis.IDENTITY, Vector3(half.x + 0.16, 0.46, 0.038)), Vector2(0.4, 0.15), 0.05, how.get("hand", "neat"), "chalk", CHALK)
	solid(UP * 0.06, Vector3(half.x * 2.0 + 0.16, 0.36, half.y * 2.0 + 0.2))


## Windowsills that were left over from a large house, "count" of them (6), on slats: cut, and each with its groove for the rain.
func _sill_stack(how: Dictionary) -> void:
	var count: int = how.get("count", 6)
	for x: float in [-0.46, 0.44]:
		beam(Vector3(x, -0.04, -0.26), Vector3(x, 0.05, 0.3), 0.08, 0.08, UP)
	var y := 0.08
	for i in count:
		var long := rng.randf_range(1.15, 1.48)
		var deep := rng.randf_range(0.2, 0.25)
		var z := 0.13 if i % 2 else -0.14
		if i % 2 == 0 and i > 0:
			for x: float in [-0.44, 0.42]:
				beam(Vector3(x + off(0.03), y + 0.012, -0.24), Vector3(x + off(0.03), y + 0.012, 0.25), 0.035, 0.022, UP)
			y += 0.024
		lump(CUT_STONE, Vector3(off(0.07), y + 0.055, z), Vector3(long, 0.11, deep), 0.012, 0.002, Basis(UP, off(0.03)))
		tint(SLATE, func() -> void: box(MATTE, Vector3(0, y + 0.111, z + deep * 0.3), Vector3(long * 0.9, 0.003, 0.016)))
		if i % 2 == 1 or i == count - 1:
			y += 0.112
	solid(UP * y / 2.0, Vector3(1.5, y + 0.16, 0.6))


## A doorstep without a door: one stone, "long" metres (1.6), as level as water, on two others.
func _doorstep(how: Dictionary) -> void:
	var long: float = how.get("long", 1.6)
	for x: float in [-0.34, 0.33]:
		lump(STONE, Vector3(x * long, -0.05, 0), Vector3(0.3, 0.3, 0.46), 0.04, 0.008)
	lump(CUT_STONE, UP * 0.19, Vector3(long, 0.19, 0.62), 0.022, 0.002)
	solid(UP * 0.1, Vector3(long, 0.37, 0.64))


## A stone that was put in a garden for how it looks: "size" [wide, high, deep] in metres, leaning by "leans"; "of": "grey", "white", "dark" or "red". A third of it is in the ground.
func _garden_stone(how: Dictionary) -> void:
	var size: Array = how.get("size", [0.6, 0.5, 0.45])
	var wide: float = size[0]
	var high: float = size[1]
	var deep: float = size[2]
	var color: Color = {"white": Color(0.72, 0.7, 0.66), "dark": Color(0.17, 0.18, 0.19), "red": Color(0.43, 0.25, 0.19)}.get(how.get("of", "grey"), Color(0.4, 0.4, 0.37))
	var on := skin.surface(MATTE)
	var first := on.vertices.size()
	var squash := Vector3(wide / 2.0, 1.0, deep / 2.0)
	var top: float = how.get("top", 0.45)
	tint(color, func() -> void:
		heap(MATTE, UP * -high * 0.33, [Vector2(0.86, 0.0), Vector2(0.98, high * 0.42), Vector2(1.0, high * 0.62), Vector2(0.9, high * 0.92), Vector2(lerpf(0.5, 0.8, top), high * 1.2), Vector2(top * 0.6, high * 1.31), Vector2(0.0, high * 1.34)] as Array[Vector2], 0.34, 22, squash, float(how.get("leans", 0.1))), 0.0)
	# Rain and moss go by the way it lies.
	var from := rng.randf() * 9.0
	stain(MATTE, first, Color(0.27, 0.3, 0.17), func(at: Vector3) -> float: return 0.55 * smoothstep(high * 0.5, high * 0.0, at.y + 0.1 * sin(at.x * 11.0 + from)) + 0.4 * smoothstep(0.35, 0.9, sin(at.x * 7.0 + from) * sin(at.z * 8.0 + at.y * 5.0)))
	solid(UP * high * 0.42, Vector3(wide * 0.84, high * 0.96, deep * 0.84))


# -- The school ----------------------------------------------------------------------------

## A pole with a notch for how tall each child is: "marks" [[name, metres], …], the older years with no name any more.
func _height_pole(how: Dictionary) -> void:
	var high := 2.0
	skin.box(TIMBER, Vector3(0, high / 2.0 - 0.25, 0), Basis.IDENTITY, Vector3(0.17, high + 0.5, 0.12), HouseSkin.SEEN, 0.0, 1)
	lump(BRASS, UP * (high + 0.02), Vector3(0.2, 0.05, 0.15), 0.015, 0.0)
	var names: Array = how.get("marks", [])
	tint(SOOT, func() -> void:
		for i in 17:
			var y := rng.randf_range(0.8, 1.72)
			box(MATTE, Vector3(-0.05 + off(0.02), y, 0.0605), Vector3(rng.randf_range(0.02, 0.05), 0.006, 0.004), Basis(Vector3.BACK, off(0.12))))
	var side := 1.0
	for one: Array in names:
		var y: float = one[1]
		tint(SOOT, func() -> void: box(MATTE, Vector3(0.0, y, 0.0615), Vector3(0.165, 0.008, 0.005), Basis(Vector3.BACK, off(0.05))))
		# Its name hangs beside it, on a slip of wood.
		var x := side * 0.2
		box(BOARDS, Vector3(x, y + 0.012, 0.055), Vector3(0.25, 0.085, 0.012), Basis(Vector3.BACK, side * 0.05), 0, 0.0, true)
		say(one[0], Transform3D(Basis(Vector3.BACK, side * 0.05), Vector3(x, y + 0.012, 0.0625)), Vector2(0.235, 0.08), 0.034, how.get("hand", "child"), "paint")
		side = -side
	solid(UP * high / 2.0, Vector3(0.2, high, 0.16))


## The skull of a horse before a board, on which its parts are written, with a thread to each: "parts" [four words].
func _skull_board(how: Dictionary) -> void:
	for x: float in [-0.6, 0.62]:
		beam(Vector3(x, -0.45, -0.05), Vector3(x + off(0.02), 1.72, -0.05), 0.08, 0.07)
		solid(Vector3(x, 0.8, -0.05), Vector3(0.1, 1.7, 0.1))
	for i in 4:
		box(BOARDS, Vector3(off(0.01), 0.86 + 0.215 * i, 0.0), Vector3(1.42 + off(0.03), 0.208, 0.028), Basis.IDENTITY, 0, 0.0, true)
	board(BOARDS, Vector3(-0.8, 1.72, 0.03), Vector3(0.8, 1.72, 0.03), 0.3, 0.024, Vector3(0, -0.3, 1.0))
	box(TIMBER, Vector3(0, 1.0, 0.1), Vector3(0.34, 0.05, 0.2))
	# It looks to the right, along the board.
	_horse_skull(Transform3D(Basis(UP, PI / 2.0 - 0.1), Vector3(-0.1, 1.08, 0.13)), 0.92)
	var words_of: Array = how.get("parts", ["hears", "sees", "chews", "smells"])
	var places := [[Vector2(-0.49, 1.47), Vector2(-0.2, 1.3)], [Vector2(0.03, 1.5), Vector2(-0.06, 1.27)], [Vector2(-0.4, 0.84), Vector2(0.03, 1.08)], [Vector2(0.48, 1.38), Vector2(0.3, 1.17)]]
	for i in mini(4, words_of.size()):
		var at: Vector2 = places[i][0]
		var to: Vector2 = places[i][1]
		say(words_of[i], Transform3D(Basis.IDENTITY, Vector3(at.x, at.y, 0.0155)), Vector2(0.44, 0.1), 0.05, how.get("hand", "neat"), "chalk", CHALK)
		tint(Color(0.5, 0.14, 0.1), func() -> void: pole(MATTE, PackedVector3Array([Vector3(lerpf(at.x, to.x, 0.3), lerpf(at.y, to.y, 0.3), 0.02), Vector3(to.x, to.y, 0.17)]), [0.003, 0.003], 4))
	solid(Vector3(0, 1.2, 0.05), Vector3(1.44, 0.95, 0.3))


## The pole of a wagon over a trestle, with a handle for each of two; one end is always down. "long" metres (3.6).
func _seesaw(how: Dictionary) -> void:
	var half: float = float(how.get("long", 3.6)) / 2.0
	var tilt: float = how.get("tilt", 0.24)
	var mid := Vector3(0, 0.52, 0)
	var way := Vector3(cos(tilt), sin(tilt), 0)
	for z: float in [-1.0, 1.0]:
		beam(Vector3(-0.26, -0.35, z * 0.2), Vector3(0.03, 0.56, z * 0.14), 0.09, 0.08)
		beam(Vector3(0.27, -0.35, z * 0.2), Vector3(-0.02, 0.56, z * 0.14), 0.09, 0.08)
	pole(IRON, PackedVector3Array([Vector3(0, 0.5, -0.26), Vector3(0, 0.5, 0.26)]), [0.022, 0.022], 8)
	pole(TIMBER, PackedVector3Array([mid - way * half, mid + UP * 0.02, mid + way * half]), [0.085, 0.07], 9)
	for side: float in [-1.0, 1.0]:
		var at := mid + way * side * (half - 0.25) + UP * 0.08
		box(BOARDS, at, Vector3(0.44, 0.035, 0.24), Basis(Vector3.BACK, tilt))
		pole(TIMBER, PackedVector3Array([mid + way * side * (half - 0.62), mid + way * side * (half - 0.64) + Vector3(-way.y, way.x, 0) * 0.34]), [0.018, 0.015], 6)
		var top := mid + way * side * (half - 0.64) + Vector3(-way.y, way.x, 0) * 0.33
		pole(TIMBER, PackedVector3Array([top + Vector3(0, 0, -0.15), top + Vector3(0, 0, 0.15)]), [0.015, 0.015], 6)
	tint(Color(how.get("paint", "#7a2f2a")), func() -> void: pole(MATTE, PackedVector3Array([mid - way * (half + 0.05), mid - way * (half - 0.06)]), [0.088, 0.088], 9))
	solid(mid, Vector3(half * 2.0, 0.16, 0.24), Basis(Vector3.BACK, tilt))
	solid(Vector3(0, 0.25, 0), Vector3(0.44, 0.6, 0.42))


## A bench that goes round a young tree, with room left for what it will become: "hole" metres within it (0.9), "wide" over all (1.9). One piece of it isn't there yet.
func _tree_bench(how: Dictionary) -> void:
	var inner: float = float(how.get("hole", 0.9)) / 2.0
	var outer: float = float(how.get("wide", 1.9)) / 2.0
	const PARTS := 6
	var turns := PackedFloat32Array()
	for i in PARTS + 1:
		turns.append(TAU * (i + (off(0.1) if i % PARTS else 0.0)) / PARTS)
	for i in PARTS - 1:
		var middle := (turns[i] + turns[i + 1]) / 2.0
		var way := Vector3(cos(middle), 0, sin(middle))
		var across := Vector3(-way.z, 0, way.x)
		for k in 2:
			var away := lerpf(inner, outer, (k + 0.5) / 2.0)
			var wide := away * tan((turns[i + 1] - turns[i]) / 2.0) + 0.015
			board(BOARDS, way * away - across * wide + UP * (0.45 + off(0.008)), way * away + across * wide + UP * (0.45 + off(0.008)), (outer - inner) / 2.0 - 0.014, 0.042, way)
		solid(way * (inner + outer) / 2.0 + UP * 0.2, Vector3(outer - inner, 0.54, outer * 1.02), Basis(UP, -middle))
	for i in PARTS:
		var foot := Vector3(cos(turns[i]), 0, sin(turns[i]))
		beam(foot * (outer - 0.1) - UP * 0.35, foot * (outer - 0.13) + UP * 0.43, 0.075, 0.075)
		beam(foot * (inner + 0.06) - UP * 0.35, foot * (inner + 0.06) + UP * 0.43, 0.07, 0.07)
		beam(foot * (inner + 0.02) + UP * 0.39, foot * (outer - 0.05) + UP * 0.39, 0.06, 0.07, Vector3(-foot.z, 0, foot.x))


# -- The clockmakers -----------------------------------------------------------------------

## A hand of a clock from [param foot] along [param way], [param long], flat across [param looks]: "kind" 0 a spade, 1 a spear, 2 a ring with a tip (as of a good kitchen clock), 3 plain.
func _hand(foot: Vector3, way: Vector3, long: float, looks: Vector3, kind: int, name := IRON) -> void:
	var across := way.cross(looks).normalized()
	var thick := 0.007
	var flat := func(at: float, half: float) -> void: board(name, foot + way * at, foot + way * (at + half * 2.2), half * 2.0, thick, across, true)
	pole(name, PackedVector3Array([foot, foot + way * long * 0.55, foot + way * long]), [0.011 if long < 0.9 else 0.02, 0.006], 5)
	match kind:
		0:
			_loft(name, [[foot + way * long * 0.62, across * 0.01, looks * thick * 0.5], [foot + way * long * 0.72, across * 0.055, looks * thick * 0.6], [foot + way * long * 0.8, across * 0.042, looks * thick * 0.6], [foot + way * long * 0.96, across * 0.004, looks * thick * 0.4]], 8)
		1:
			_loft(name, [[foot + way * long * 0.5, across * 0.01, looks * thick * 0.5], [foot + way * long * 0.64, across * 0.034, looks * thick * 0.6], [foot + way * long, across * 0.003, looks * thick * 0.4]], 8)
		2:
			ring(name, foot + way * long * 0.7, 0.042, 0.008, looks)
		_:
			flat.call(long * 0.1, 0.016)
	lathe(name, foot - looks * thick, [Vector2(0.0, 0.0), Vector2(0.024, 0.0), Vector2(0.024, thick * 2.0), Vector2(0.0, thick * 2.0)], 10, looks)


## A clock on a wall, "wide" metres, that goes (ClockHands): "ahead", how many hours later it is where it shows the time of; "stopped", the hour at which it stands. "text" is on a board under it.
func _wall_clock(how: Dictionary) -> void:
	var half: float = float(how.get("wide", 0.62)) / 2.0
	lathe(IRON if how.get("of") == "iron" else BRASS, Vector3(0, 0, -0.03), [Vector2(half * 1.12, 0.0), Vector2(half * 1.14, 0.075), Vector2(half * 1.06, 0.1), Vector2(half * 0.99, 0.085), Vector2(half * 0.98, 0.06)], 32, Vector3.BACK)
	tint(Color(how.get("face", "#e6dcc0")), func() -> void: _disc(MATTE, Vector3(0, 0, 0.035), half * 1.0, Vector3.BACK), 0.0)
	tint(SOOT, func() -> void:
		for i in 12:
			var turn := TAU * i / 12.0
			var way := Vector3(sin(turn), cos(turn), 0)
			# A dozen strokes, and at the quarters two, as its numbers are for who stands under it.
			for k: float in ([-0.045, 0.045] if i % 3 == 0 else [0.0]):
				box(MATTE, way * half * 0.83 + Vector3(way.y, -way.x, 0) * k * half + Vector3(0, 0, 0.0365), Vector3(half * 0.045, half * (0.24 if i % 3 == 0 else 0.15), 0.003), Basis(Vector3.BACK, -turn))
		ring(MATTE, Vector3(0, 0, 0.036), half * 0.66, half * 0.008, Vector3.BACK, 1.0, 4))
	if how.has("text"):
		var wide := maxf(0.34, half * 2.0)
		box(BOARDS, Vector3(0, -half * 1.14 - 0.1, 0.01), Vector3(wide, 0.14, 0.022), Basis(Vector3.BACK, off(0.02)), 0, 0.0, true)
		say(how.text, Transform3D(Basis.IDENTITY, Vector3(0, -half * 1.14 - 0.1, 0.0225)), Vector2(wide - 0.02, 0.13), how.get("letters", 0.055), how.get("hand", "neat"), "paint")
	var hours: Variant = _another()
	hours._hand(Vector3.ZERO, UP, half * 0.58, Vector3.BACK, 0)
	var minutes: Variant = _another()
	minutes._hand(Vector3.ZERO, UP, half * 0.86, Vector3.BACK, 1)
	moves.append({"script": CLOCK_HANDS, "at": Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.05)), "set": {"ahead": float(how.get("ahead", 0.0)), "stopped": float(how.get("stopped", -1.0))},
			"parts": [{"name": "Hours", "at": Transform3D.IDENTITY, "stuff": hours}, {"name": "Minutes", "at": Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.014)), "stuff": minutes}]})


## What goes round a bed in twelve parts, "wide" metres (3.6): a rim of stones, a hand's breadth of brass between two parts, and before each the number of its hour on a stone. The plot plants it ([0, 1] is at 12 o'clock, to the back).
func _hour_bed(how: Dictionary) -> void:
	var radius: float = float(how.get("wide", 3.6)) / 2.0
	var count := ceili(TAU * radius / 0.24)
	for i in count:
		var turn := TAU * (i + off(0.25)) / count
		lump(STONE, Vector3(cos(turn), 0, sin(turn)) * (radius + off(0.03)) + UP * 0.02, Vector3(rng.randf_range(0.17, 0.25), rng.randf_range(0.12, 0.2), 0.14), 0.045, 0.016, Basis(UP, -turn + PI / 2.0 + off(0.12)))
	for i in 12:
		var turn := TAU * (i + 0.5) / 12.0
		var way := Vector3(sin(turn), 0, -cos(turn))
		board(BRASS, way * 0.34 + UP * 0.015, way * (radius - 0.12) + UP * 0.02, 0.07, 0.006, UP)
		var at := TAU * i / 12.0
		var to := Vector3(sin(at), 0, -cos(at))
		# The numbers lie so that they are read from the middle of the bed's front.
		var there := Basis(UP, 0.0) * Basis(Vector3.RIGHT, -PI / 2.0 + 0.3)
		lump(CUT_STONE, to * (radius + 0.24) + UP * 0.03, Vector3(0.25, 0.2, 0.13), 0.02, 0.004, there)
		say(str(12 if i == 0 else i), Transform3D(there, to * (radius + 0.24) + UP * 0.03 + there.z * 0.068), Vector2(0.24, 0.2), 0.13, "neat", "paint")
	lathe(BRASS, UP * -0.1, [Vector2(0.05, 0.0), Vector2(0.045, 0.5), Vector2(0.09, 0.55), Vector2(0.1, 0.63), Vector2(0.06, 0.7), Vector2(0.0, 0.72)], 12)
	solid_round(UP * -0.1, 0.2, 0.7)


## A pump for who is half as tall ("size" 0.62), that strikes: under its dial hang two bells, and a hammer on the handle.
func _striking_pump(how: Dictionary) -> void:
	var s: float = how.get("size", 0.62)
	lump(CUT_STONE, Vector3(0, -0.06, 0), Vector3(0.8, 0.34, 0.8) * s, 0.04, 0.012)
	lathe(PAINT, UP * 0.1 * s, _times([Vector2(0.2, 0.0), Vector2(0.2, 0.06), Vector2(0.14, 0.12), Vector2(0.125, 1.1), Vector2(0.16, 1.15), Vector2(0.16, 1.22), Vector2(0.0, 1.24)], s), 16)
	for y: float in [0.3, 0.72, 1.14]:
		_hoop(UP * y * s, 0.14 * s, 0.05 * s, UP, BRASS)
	pole(BRASS, PackedVector3Array([Vector3(0, 0.92, 0.1) * s, Vector3(0, 0.95, 0.34) * s, Vector3(0, 0.84, 0.42) * s]), [0.045 * s, 0.05 * s], 9)
	# The dial on top, which counts how often.
	lathe(BRASS, Vector3(0, 1.58, -0.07) * s, _times([Vector2(0.2, 0.0), Vector2(0.235, 0.02), Vector2(0.235, 0.12), Vector2(0.2, 0.14)], s), 22, Vector3.BACK)
	tint(Color(0.9, 0.86, 0.75), func() -> void: _disc(MATTE, Vector3(0, 1.58, 0.055) * s, 0.205 * s, Vector3.BACK), 0.0)
	tint(SOOT, func() -> void:
		for i in 10:
			var turn := TAU * i / 10.0
			box(MATTE, Vector3(sin(turn) * 0.165, 1.58 + cos(turn) * 0.165, 0.057) * s, Vector3(0.013, 0.045, 0.004) * s, Basis(Vector3.BACK, -turn)))
	_hand(Vector3(0, 1.58, 0.065) * s, Vector3(0.64, 0.77, 0), 0.16 * s, Vector3.BACK, 3)
	pole(IRON, PackedVector3Array([Vector3(0, 1.3, -0.02) * s, Vector3(0, 1.42, -0.02) * s]), [0.05 * s, 0.04 * s], 8)
	for side: float in [-1.0, 1.0]:
		pole(IRON, PackedVector3Array([Vector3(0, 1.32, 0) * s, Vector3(side * 0.27, 1.36, 0) * s, Vector3(side * 0.3, 1.3, 0) * s]), [0.014 * s, 0.012 * s], 6)
		_bell(Vector3(side * 0.3, 1.3, 0) * s, (0.1 if side < 0.0 else 0.085) * s)
	pole(IRON, PackedVector3Array([Vector3(0.12, 1.2, -0.1) * s, Vector3(0.34, 1.12, -0.2) * s, Vector3(0.5, 0.62, -0.26) * s, Vector3(0.53, 0.5, -0.24) * s]), [0.024 * s, 0.018 * s], 7)
	lump(IRON, Vector3(0.37, 1.2, -0.1) * s, Vector3(0.05, 0.05, 0.11) * s, 0.01, 0.0)
	solid(UP * 0.9 * s, Vector3(0.5, 2.0, 0.5) * s)


func _times(profile: Array[Vector2], size: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for one in profile:
		out.append(one * size)
	return out


## A table for who is twice as tall, with a ladder up to it for who isn't; on it stands what customers put down.
func _tall_table(_how: Dictionary) -> void:
	_trestles(1.45, 0.72, 0.998)
	var top := 0.985
	# A mantel clock, a parcel with a string, and a watch on a cloth.
	box(TIMBER, Vector3(-0.42, top + 0.13, -0.06), Vector3(0.22, 0.24, 0.14), Basis(UP, 0.2))
	box(TIMBER, Vector3(-0.42, top + 0.265, -0.06), Vector3(0.28, 0.03, 0.18), Basis(UP, 0.2))
	var looks := Basis(UP, 0.2)
	lathe(BRASS, Vector3(-0.42, top + 0.15, -0.06) + looks * Vector3(0, 0, 0.07), [Vector2(0.075, 0.0), Vector2(0.08, 0.012), Vector2(0.068, 0.014)], 18, looks.z)
	tint(Color(0.9, 0.86, 0.75), func() -> void: _disc(MATTE, Vector3(-0.42, top + 0.15, -0.06) + looks * Vector3(0, 0, 0.079), 0.068, looks.z), 0.0)
	_hand(Vector3(-0.42, top + 0.15, -0.06) + looks * Vector3(0, 0, 0.084), looks * Vector3(-0.5, 0.86, 0), 0.055, looks.z, 3)
	_hand(Vector3(-0.42, top + 0.15, -0.06) + looks * Vector3(0, 0, 0.086), looks * Vector3(-0.86, 0.5, 0), 0.04, looks.z, 3)
	tint(PAPER.darkened(0.15), func() -> void: lump(MATTE, Vector3(0.12, top + 0.075, 0.04), Vector3(0.27, 0.13, 0.2), 0.02, 0.01, Basis(UP, -0.35)))
	rope(Vector3(0.0, top + 0.143, -0.01), Vector3(0.24, top + 0.143, 0.085), 0.005)
	rope(Vector3(0.155, top + 0.143, -0.05), Vector3(0.085, top + 0.143, 0.13), 0.005)
	tint(Color(0.3, 0.1, 0.12), func() -> void: box(MATTE, Vector3(0.5, top + 0.017, 0.05), Vector3(0.24, 0.008, 0.2), Basis(UP, 0.4)))
	lathe(BRASS, Vector3(0.5, top + 0.02, 0.05), [Vector2(0.0, 0.0), Vector2(0.036, 0.002), Vector2(0.036, 0.014), Vector2(0.0, 0.018)], 14)
	# The ladder, at the front.
	var foot := Vector3(-0.1, -0.05, 0.86)
	var ends := Vector3(-0.1, top + 0.1, 0.4)
	for x: float in [-0.14, 0.14]:
		stick(foot + Vector3(x, 0, 0), ends + Vector3(x * 0.85, 0, 0), 0.02, 0.018, TIMBER, 7)
	for i in 5:
		var at := foot.lerp(ends, (i + 0.9) / 5.8)
		stick(at - Vector3(0.14, 0, 0), at + Vector3(0.14, 0, 0), 0.012, 0.011, TIMBER, 5)
	solid(UP * 0.5, Vector3(1.48, 1.02, 0.74))
	solid((foot + ends) / 2.0, Vector3(0.32, 1.1, 0.08), Basis(Vector3.RIGHT, -atan2(foot.z - ends.z, 1.15)))
