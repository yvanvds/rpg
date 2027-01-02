extends "res://tools/plots/plot_track.gd"
## What those have who live at the brook of Goldthorpe and at its race track, and where the cart with the cloth goes (#570; docs/design/plots.md, "By the brook and at the track"): a horse that looks better than it is, a wash
## for four people, everything that is white or will be, the company of a gentleman without a house, and what there is to do at the end. What breathes isn't here: the hen and the geese come with the animals.

const BROWN_WATER := Color(0.16, 0.085, 0.04)
const TIN := Color(0.66, 0.68, 0.68)
const ROSES: Array[Color] = [Color(0.62, 0.1, 0.16), Color(0.8, 0.42, 0.47), Color(0.86, 0.72, 0.66), Color(0.7, 0.22, 0.3)]
const BAY := Color(0.13, 0.2, 0.08)


# -- A horse that looks better ------------------------------------------------------------------

## Half a barrel with a bay tree in it that was cut to a ball on a stem. It is "real", or it is a board that was painted by somebody who could, and then one may see that from the side.
func _bay_tub(how: Dictionary) -> void:
	var real: bool = how.get("real", true)
	var within := _staves(Vector3.ZERO, 0.42, 0.6, UP, 0.0, PAINT, true, 0.0, 0.08, 0.9)
	_fill("soil", UP * 0.39, within)
	solid_round(UP * -0.05, 0.64, 0.46)
	var middle := Vector3(off(0.03), 1.42, 0)
	var radius := rng.randf_range(0.34, 0.38)
	if real:
		stick(UP * 0.3, middle - UP * 0.1, 0.028, 0.022, BARK, 7, 1.2)
		tint(BAY.darkened(0.35), func() -> void: lump(MATTE, middle, Vector3.ONE * radius * 1.5, radius * 0.7, 0.03))
		leaves(420, func() -> Array:
			var way := off3(1.0).normalized()
			return [middle + way * radius * (0.95 + off(0.06)), way], 0.13, LEAVES, 0.03)
		solid_round(UP * 0.4, 0.1, 1.1)
		return
	# Everything of this one is as thin as the board that it was sawn from.
	board(BOARDS, Vector3(0, 0.3, 0), Vector3(0, 1.2, 0), 0.07, 0.022, Vector3.RIGHT)
	stick(Vector3(0, 0.34, -0.2), Vector3(0, 1.0, -0.03), 0.016, 0.014, BARK, 5, 0.3)
	var round := PackedVector2Array()
	for i in 26:
		var turn := TAU * i / 26.0
		round.append(Vector2(cos(turn), sin(turn)) * radius * (1.0 + 0.03 * sin(turn * 7.0) + off(0.02)))
	for side: float in [1.0, -1.0]:
		_flat(PackedVector2Array(round), middle + Vector3(0, 0, 0.014 * side), side, BAY.lightened(0.06) if side > 0.0 else Color(0.5, 0.42, 0.3))
	for i in 26:
		var a := round[i]
		var b := round[(i + 1) % 26]
		tint(Color(0.45, 0.37, 0.26), func() -> void: beam(middle + Vector3(a.x, a.y, 0), middle + Vector3(b.x, b.y, 0), 0.008, 0.028, Vector3(a.x, a.y, 0).normalized(), MATTE), 0.0)
	# Each leaf was painted, and light falls on all of them from where there is none.
	for i in 74:
		var turn := rng.randf() * TAU
		var at := Vector2(cos(turn), sin(turn)) * sqrt(rng.randf()) * (radius - 0.05)
		var light := clampf(0.5 + (at.x - at.y * -1.0) / radius * 0.42, 0.0, 1.0)
		_painted_leaf(middle + Vector3(at.x, at.y, 0.0165 + 0.0004 * (i % 6)), rng.randf() * TAU, rng.randf_range(0.045, 0.07), BAY.darkened(0.25).lerp(Color(0.42, 0.53, 0.25), light))
	solid(Vector3(0, 1.0, 0), Vector3(0.3, 1.3, 0.08))


## An outline of one colour, seen from the side of z that [param side] says.
func _flat(outline: PackedVector2Array, at: Vector3, side: float, color: Color) -> void:
	tint(color, func() -> void:
		var on := skin.surface(MATTE)
		var first := on.vertices.size()
		_corner(on, at, Vector3(0, 0, side), Vector2.ZERO, Vector2(0, 0.5), Color(1, 1, 1, 0.5))
		for one in outline:
			_corner(on, at + Vector3(one.x, one.y, 0), Vector3(0, 0, side), one, Vector2(0, 0.5), Color(1, 1, 1, 0.5))
		for i in outline.size():
			var b := first + 1 + i
			var c := first + 1 + (i + 1) % outline.size()
			on.indices.append_array([first, c, b] if side > 0.0 else [first, b, c]), 0.0)


func _painted_leaf(at: Vector3, turn: float, long: float, color: Color) -> void:
	var outline := PackedVector2Array()
	for one: Vector2 in [Vector2(-0.5, 0), Vector2(-0.2, -0.2), Vector2(0.15, -0.19), Vector2(0.5, 0), Vector2(0.15, 0.19), Vector2(-0.2, 0.2)]:
		outline.append((one * long).rotated(turn))
	_flat(outline, at, 1.0, color)


## A trough that a horse is washed from, and comes out of it a year younger: what is in it is brown, and so is the wood as high as that comes. "says": what stands on the board over it.
func _dye_trough(how: Dictionary) -> void:
	var long: float = how.get("long", 2.1)
	var high := 0.56
	var before := skin.surface(BOARDS).vertices.size()
	for side: float in [-1.0, 1.0]:
		board(BOARDS, Vector3(-long / 2.0, high * 0.62, side * 0.27), Vector3(long / 2.0, high * 0.62, side * 0.27), 0.4, 0.045, UP + Vector3(0, 0, side * 0.24))
		box(BOARDS, Vector3(side * (long / 2.0 - 0.09), high * 0.6, 0), Vector3(0.045, 0.4, 0.5))
		for z: float in [-0.24, 0.24]:
			beam(Vector3(side * long * 0.34, -0.4, z), Vector3(side * long * 0.34, high * 0.5, z * 0.8), 0.09, 0.08)
	stain(BOARDS, before, BROWN_WATER.lightened(0.05), func(at: Vector3) -> float: return (1.0 if absf(at.z) < 0.27 + (at.y - high * 0.62) * 0.24 else 0.0) + (smoothstep(0.52, 0.3, at.y) * 0.5 + 0.2 * sin(at.x * 9.0) * float(at.y > 0.3)))
	tint(BROWN_WATER, func() -> void: box(SHINY, Vector3(0, high * 0.66, 0), Vector3(long - 0.22, 0.02, 0.5)), 0.0)
	solid(UP * (high / 2.0 - 0.1), Vector3(long, high + 0.2, 0.66))
	var says: String = how.get("says", "")
	if says == "":
		return
	for x: float in [-0.36, 0.38]:
		beam(Vector3(x, -0.4, -0.44), Vector3(x, 1.28, -0.47), 0.07, 0.06)
	box(BOARDS, Vector3(0, 1.06, -0.42), Vector3(1.24, 0.36, 0.028), Basis(Vector3.BACK, 0.03), 0, 0.0, true)
	say(says, Transform3D(Basis(Vector3.BACK, 0.03), Vector3(0, 1.06, -0.404)), Vector2(1.16, 0.33), how.get("letters", 0.07), how.get("hand", "neat"), "paint")
	solid(Vector3(0, 0.75, -0.44), Vector3(1.2, 1.3, 0.1))


## Boards that go up to one end, where a horse stands with its front feet higher than who comes to look at it believes.
func _ramp(how: Dictionary) -> void:
	var long: float = how.get("long", 3.0)
	var up: float = how.get("rises", 0.42)
	var wide := 1.3
	var slope := Basis(Vector3.BACK, atan2(up, long))
	var a := Vector3(-long / 2.0, 0.0, 0)
	var b := Vector3(long / 2.0, up, 0)
	for z: float in [-0.5, 0.0, 0.52]:
		beam(a + Vector3(0.1, -0.08, z), b + Vector3(-0.04, -0.07, z), 0.1, 0.12)
	var count := roundi(long / 0.235)
	for i in count:
		var at := a.lerp(b, (i + 0.5) / count)
		board(BOARDS, at + Vector3(0, 0.012, -wide / 2.0 + off(0.03)), at + Vector3(0, 0.012 + off(0.006), wide / 2.0 + off(0.03)), long / count - 0.014, 0.04, slope.x)
	for i in 4:
		# So that it doesn't slip, which would be seen.
		var at := a.lerp(b, 0.3 + 0.17 * i) + UP * 0.045
		beam(at + Vector3(0, 0, -0.44 + off(0.03)), at + Vector3(0, 0, 0.45 + off(0.03)), 0.045, 0.025, UP)
	for z: float in [-0.5, 0.52]:
		beam(Vector3(long / 2.0 - 0.14, -0.3, z), Vector3(long / 2.0 - 0.14, up - 0.05, z), 0.12, 0.12)
	box(BOARDS, Vector3(long / 2.0 - 0.06, up / 2.0 - 0.06, 0), Vector3(0.03, up + 0.02, wide - 0.06))
	solid((a + b) / 2.0 - slope.y * 0.14, Vector3(long * 1.01, 0.34, wide), slope)
	# The sides were hung with cloth, which is a good idea, and green.
	for side: float in [-1.0, 1.0]:
		cloth(func(u: float, v: float) -> Vector4:
			var at := a.lerp(b, 0.16 + 0.84 * u)
			var fold := 0.014 * sin(u * 31.0) + 0.008 * sin(u * 71.0)
			return Vector4(at.x, at.y * (1.0 - v) + 0.02 * v, side * (wide / 2.0 + 0.04 + fold * (0.4 + v)), 0.01 * v), 46, 3, Color(0.14, 0.27, 0.19))


## What makes a horse four years younger, on a board: a brush with brown on it, a rasp as long as an arm, and a jar; and the smallest ladder there is, for who does the ears.
func _tooth_board(_how: Dictionary) -> void:
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.16, 0.16]:
			stick(Vector3(x * 1.05, -0.15, z * 1.2), Vector3(x, 0.72, z), 0.026, 0.022, TIMBER, 6, 0.3)
	board(BOARDS, Vector3(-0.66, 0.74, 0), Vector3(0.66, 0.75, 0), 0.46, 0.035, Vector3.BACK, true)
	solid(UP * 0.38, Vector3(1.3, 0.78, 0.46))
	pole(TIMBER, PackedVector3Array([Vector3(-0.5, 0.79, 0.1), Vector3(-0.3, 0.79, 0.07)]), [0.017, 0.015], 7)
	box(IRON, Vector3(-0.06, 0.785, 0.035), Vector3(0.48, 0.02, 0.05), Basis(UP, 0.14))
	box(TIMBER, Vector3(0.36, 0.79, 0.11), Vector3(0.2, 0.03, 0.07), Basis(UP, -0.5))
	tint(BROWN_WATER, func() -> void: box(MATTE, Vector3(0.36, 0.765, 0.11), Vector3(0.18, 0.03, 0.06), Basis(UP, -0.5)))
	_staves(Vector3(0.48, 0.76, -0.09), 0.15, 0.14, UP, 0.0, TIMBER, true, 0.0, 0.0, 0.8)
	tint(BROWN_WATER, func() -> void: _disc(SHINY, Vector3(0.48, 0.885, -0.09), 0.055, UP), 0.0)
	var foot := Vector3(-0.78, -0.03, 0.3)
	var top := Vector3(-0.72, 0.94, 0.06)
	for x: float in [-1.0, 1.0]:
		stick(foot + Vector3(x * 0.14, 0, 0), top + Vector3(x * 0.1, 0, 0), 0.017, 0.014, TIMBER, 6, 0.3)
	for i in 4:
		var at := foot.lerp(top, 0.2 + 0.2 * i)
		stick(at - Vector3(0.14, 0, 0), at + Vector3(0.14, 0, 0), 0.01, 0.009, TIMBER, 5, 0.3)


## What was round a great many walnuts, and turns what it is boiled in brown: a heap of it, "wide" metres.
func _walnut_shells(how: Dictionary) -> void:
	var wide: float = how.get("wide", 0.8)
	tint(WALNUT.lightened(0.04), func() -> void: heap(MATTE, UP * -0.04, [Vector2(wide * 0.5, 0.0), Vector2(wide * 0.36, 0.1), Vector2(wide * 0.17, 0.19), Vector2(0.0, 0.22)] as Array[Vector2], 0.2, 16))
	for i in ceili(wide * 90.0):
		var turn := rng.randf() * TAU
		var away := sqrt(rng.randf()) * wide * 0.62
		var at := Vector3(cos(turn) * away, maxf(0.2 * (1.0 - away / (wide * 0.5)), 0.0) + 0.012, sin(turn) * away)
		tint(Color(0.3, 0.19, 0.1).lerp(WALNUT, rng.randf()), func() -> void: lathe(MATTE, at, [Vector2(0.0, -0.014), Vector2(0.016, -0.004), Vector2(0.019, 0.01), Vector2(0.012, 0.006), Vector2(0.0, -0.004)] as Array[Vector2], 6, (UP + off3(1.1)).normalized()))


# -- The cart to Honeywell -----------------------------------------------------------------------

## A bag for oats with a strap, which hangs from [param top].
func _feed_bag(top: Vector3, color: Color, swings: float) -> void:
	var wide := rng.randf_range(0.14, 0.17)
	var tilt := Basis(Vector3.BACK, swings)
	for x: float in [-1.0, 1.0]:
		tint(LEATHER, func() -> void: pole(MATTE, PackedVector3Array([top, top + tilt * Vector3(x * wide * 0.7, -0.16, 0.03), top + tilt * Vector3(x * wide * 0.95, -0.34, 0.06)]), [0.009, 0.009], 5))
	var bag := []
	var deep := rng.randf_range(0.36, 0.48)
	for one: Vector3 in [Vector3(0.98, -0.31, 0.7), Vector3(1.0, -0.36, 0.78), Vector3(1.04, -0.5, 0.86), Vector3(0.84, -0.64, 0.72), Vector3(0.3, -0.72, 0.3)]:
		bag.append([top + tilt * Vector3(0, -0.31 + (one.y + 0.31) * deep / 0.41, 0.085), tilt * Vector3.RIGHT * one.x * wide, Vector3.BACK * one.z * 0.085])
	tint(color, func() -> void: _loft(MATTE, bag, 12))


## Nosebags on hooks, along a board on a wall: "count" of them, and a hook that has none, as that horse is out.
func _nosebag_hooks(how: Dictionary) -> void:
	var count: int = how.get("count", 4)
	var wide := 0.46 * (count + 1)
	box(BOARDS, Vector3(0, 0, 0.018), Vector3(wide, 0.15, 0.034), Basis(Vector3.BACK, 0.012))
	var x := -wide / 2.0 + 0.2
	var without := rng.randi_range(1, count - 1)
	for i in count + 1:
		pole(IRON, PackedVector3Array([Vector3(x, 0.02, 0.03), Vector3(x, -0.02, 0.1), Vector3(x + off(0.01), 0.035, 0.13)]), [0.009, 0.006], 5)
		if i != without:
			_feed_bag(Vector3(x, 0.0, 0.1), [Color(0.56, 0.45, 0.28), Color(0.43, 0.38, 0.28), Color(0.62, 0.52, 0.37)][i % 3], off(0.05))
		x += rng.randf_range(0.36, 0.5)


## A crate that was sent, and came back, and was sent again: "says" is where to, each line by who had it last, with what was there before struck out ("out").
func _sent_crate(how: Dictionary) -> void:
	var size := Vector3(1.05, 0.7, 0.72)
	var says: Array = how.get("says", [])
	box(DARK, UP * size.y / 2.0, size - Vector3.ONE * 0.06)
	for side: float in [-1.0, 1.0]:
		var y := 0.0
		for part: float in [0.31, 0.38, 0.31]:
			box(BOARDS, Vector3(0, y + size.y * part / 2.0, side * size.z / 2.0), Vector3(size.x, size.y * part - 0.008, 0.024), Basis.IDENTITY, 0, 0.0, true)
			box(BOARDS, Vector3(side * size.x / 2.0, y + size.y * part / 2.0, 0), Vector3(0.024, size.y * part - 0.008, size.z), Basis.IDENTITY, 2)
			y += size.y * part
	for i in 3:
		box(BOARDS, Vector3(0, size.y + 0.012, (i - 1) * size.z / 3.0), Vector3(size.x + 0.05, 0.026, size.z / 3.0 - 0.008), Basis.IDENTITY, 0)
	for x: float in [-1.0, 1.0]:
		box(TIMBER, Vector3(x * (size.x / 2.0 - 0.05), size.y / 2.0, size.z / 2.0 + 0.022), Vector3(0.075, size.y, 0.024))
	solid(UP * size.y / 2.0, size + Vector3.ONE * 0.05)
	var out: int = how.get("out", 0)
	for i in says.size():
		var y := size.y * (0.84 - 0.31 * i)
		say(says[i], Transform3D(Basis(Vector3.BACK, off(0.03)), Vector3(off(0.03), y, size.z / 2.0 + 0.014)), Vector2(size.x - 0.22, 0.2), how.get("letters", 0.085), ["neat", "quick", "brush"][i % 3] if how.get("hands", true) else "neat", "paint")
		if i < out:
			tint(Color(0.07, 0.05, 0.04), func() -> void: box(MATTE, Vector3(off(0.02), y + off(0.01), size.z / 2.0 + 0.0165), Vector3(0.66, 0.018, 0.003), Basis(Vector3.BACK, off(0.05)), -1, 0.0, true), 0.0)
	# It has been in salt water.
	tint(Color(0.62, 0.6, 0.53), func() -> void:
		for i in 9:
			lump(MATTE, Vector3(off(size.x * 0.48), rng.randf_range(0.02, 0.14), size.z / 2.0 + 0.012), Vector3(0.022, 0.02, 0.012), 0.005, 0.002))


## One sunflower, "high" metres, that fell off a cart as a seed; it looks along +Z.
func _sunflower(how: Dictionary) -> void:
	var high: float = how.get("high", 2.0)
	var top := Vector3(0.05, high, 0.02)
	var path := PackedVector3Array([UP * -0.1, Vector3(off(0.03), high * 0.4, off(0.03)), Vector3(0.03, high * 0.82, -0.03), top, top + Vector3(0, -0.03, 0.1)])
	tint(Color(0.24, 0.33, 0.12), func() -> void:
		pole(MATTE, path, [0.019, 0.011], 6)
		for i in 9:
			var turn := i * 2.4
			var from := (path[0] as Vector3).lerp(path[2], 0.24 + 0.085 * i)
			_green(from, Vector3(cos(turn), 0, sin(turn)), rng.randf_range(0.24, 0.34) * (1.0 - 0.04 * i)))
	var looks := Vector3(0, -0.28, 1).normalized()
	var middle := top + Vector3(0, -0.04, 0.12)
	var side := UP.cross(looks).normalized()
	var up := looks.cross(side)
	tint(Color(0.17, 0.1, 0.05), func() -> void: lathe(MATTE, middle - looks * 0.02, [Vector2(0.06, 0.0), Vector2(0.095, 0.02), Vector2(0.06, 0.042), Vector2(0.0, 0.038)] as Array[Vector2], 14, looks))
	tint(Color(0.86, 0.6, 0.06), func() -> void:
		for i in 31:
			var turn := TAU * i / 31.0 + off(0.06)
			var way := side * cos(turn) + up * sin(turn)
			var long := rng.randf_range(0.085, 0.125)
			var across := looks.cross(way) * 0.021
			var root := middle + way * 0.085 - looks * 0.004 * (i % 3)
			for face: float in [1.0, -1.0]:
				_leaf_face(root, root + way * long * 0.5 + across - looks * off(0.012), root + way * long - looks * rng.randf_range(0.0, 0.03), root + way * long * 0.5 - across, looks * face, face))


## A leaf on a stem: two triangles that are seen from both sides.
func _green(from: Vector3, way: Vector3, long: float) -> void:
	var across := way.cross(UP).normalized() * long * 0.36
	var middle := from + way * long * 0.5 + UP * long * 0.18
	for face: float in [1.0, -1.0]:
		_leaf_face(from, middle + across, from + way * long - UP * long * 0.12, middle - across, UP * face, face)


func _leaf_face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, face: float) -> void:
	var on := skin.surface(MATTE)
	var first := on.vertices.size()
	for at: Vector3 in [a, b, c, d]:
		_corner(on, at, normal, Vector2(at.x, at.y), Vector2(0, 0.5), Color(1, 1, 1, rng.randf()))
	# The way round that is seen from where it looks.
	if (c - a).cross(b - a).dot(normal) > 0.0:
		on.indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	else:
		on.indices.append_array([first, first + 2, first + 1, first, first + 3, first + 2])


# -- The wash ------------------------------------------------------------------------------------

## A flat stone for each of "count" people (4), at the edge of the water that lies to -Z of them: each slants down to it, is worn hollow, and has before it what its owner kneels on. Nobody uses that of another.
func _wash_stones(how: Dictionary) -> void:
	var count: int = how.get("count", 4)
	var bends: float = how.get("bends", 0.5)
	var x := 0.0
	var at: Array[Vector3] = []
	for i in count:
		at.append(Vector3(x, 0.0, 0.0))
		x += rng.randf_range(0.92, 1.3)
	for i in count:
		var t := at[i].x / at[-1].x - 0.5
		var foot := Vector3(at[i].x - at[-1].x / 2.0, 0.0, bends * 4.0 * t * t + off(0.09))
		var turned := Basis(UP, -t * bends * 1.6 + off(0.12)) * Basis(Vector3.RIGHT, -0.2 + off(0.04))
		var wide := rng.randf_range(0.56, 0.78)
		var deep := rng.randf_range(0.66, 0.9)
		lump(CUT_STONE if i % 2 else STONE, foot + UP * 0.06, Vector3(wide, 0.3, deep), 0.07, 0.022, turned)
		solid(foot + UP * 0.05, Vector3(wide, 0.28, deep), turned)
		var top := func(a: float, b: float, up := 0.0) -> Vector3: return foot + UP * 0.06 + turned * Vector3(a * wide, 0.152 + up, b * deep)
		match i % 4:
			0:
				# A sack with straw in it.
				_kneeler(foot + turned * Vector3(0, 0, deep * 0.5 + 0.26), turned)
				tint(Color(0.78, 0.74, 0.6), func() -> void: lump(MATTE, top.call(0.3, 0.2, 0.02), Vector3(0.1, 0.045, 0.065), 0.018, 0.004))
			1:
				board(BOARDS, foot + Vector3(-0.3, 0.05, deep * 0.5 + 0.24), foot + Vector3(0.28, 0.06, deep * 0.5 + 0.22), 0.3, 0.035, Vector3.BACK)
				# What one beats it with.
				board(TIMBER, top.call(0.1, 0.1, 0.02), top.call(0.18, -0.24, 0.02), 0.13, 0.03, turned * Vector3.RIGHT)
				pole(TIMBER, PackedVector3Array([top.call(0.1, 0.1, 0.02), top.call(0.06, 0.34, 0.03)]), [0.016, 0.014], 6)
			2:
				# What is left of a sheet that somebody was at.
				tint(LINEN.darkened(0.14), func() -> void:
					for k in 5:
						var a := top.call(off(0.24), off(0.2), 0.02 + 0.014 * k) as Vector3
						pole(MATTE, PackedVector3Array([a + turned * Vector3(-0.17, 0, off(0.06)), a + turned * Vector3(0, 0.025, off(0.05)), a + turned * Vector3(0.16, 0, off(0.06))]), [0.035, 0.042], 7))
				_kneeler(foot + turned * Vector3(0.05, 0, deep * 0.5 + 0.28), turned)
			3:
				# The child's: somebody was small here once, and it is still hers.
				lump(STONE, foot + turned * Vector3(0.02, -0.02, deep * 0.5 + 0.24), Vector3(0.4, 0.16, 0.28), 0.05, 0.02, turned)
				tint(Color(0.78, 0.74, 0.6), func() -> void: lump(MATTE, top.call(-0.3, 0.26, 0.02), Vector3(0.07, 0.035, 0.05), 0.014, 0.004))
	covers = Rect2(-at[-1].x / 2.0 - 0.5, -0.5, at[-1].x + 1.0, 1.4 + bends)


func _kneeler(at: Vector3, turned: Basis) -> void:
	tint(SACK.darkened(0.16), func() -> void: lump(MATTE, at + UP * 0.05, Vector3(0.52, 0.12, 0.34), 0.05, 0.016, turned))


# -- Everything that is white --------------------------------------------------------------------

## A tub of lime, with the brush in it: white inside, and down its side wherever somebody was in a hurry.
func _lime_tub(how: Dictionary) -> void:
	var wide: float = how.get("wide", 0.56)
	var high := wide * 0.72
	var within := _staves(Vector3.ZERO, high, wide, UP, 0.0, TIMBER, true, 0.0, 0.1, 0.78)
	tint(WHITEWASH, func() -> void:
		_disc(MATTE, UP * high * 0.78, within, UP)
		for i in 6:
			var turn := rng.randf() * TAU
			var out := Vector3(cos(turn), 0, sin(turn))
			var down := rng.randf_range(0.12, 0.3)
			pole(MATTE, PackedVector3Array([out * (within + 0.012) + UP * (high - 0.02), out * (wide * 0.5 + 0.022) + UP * (high + 0.006), out * (wide * 0.5 + 0.026) + UP * (high - down)]), [0.022, 0.012], 5)
		# And what is beside it.
		for i in 4:
			var turn := rng.randf() * TAU
			heap(MATTE, Vector3(cos(turn), 0, sin(turn)) * rng.randf_range(0.34, 0.5) + UP * 0.003, [Vector2(rng.randf_range(0.05, 0.12), 0.0), Vector2(0.03, 0.008), Vector2(0.0, 0.01)] as Array[Vector2], 0.3, 9), 0.04)
	var turn := rng.randf() * TAU
	var way := Vector3(cos(turn), 0, sin(turn))
	var from := UP * high * 0.55 - way * within * 0.4
	var to := UP * (high + 0.42) + way * (wide * 0.62)
	stick(from, to, 0.016, 0.014, TIMBER, 6, 0.3)
	tint(WHITEWASH, func() -> void: pole(MATTE, PackedVector3Array([from.lerp(to, 0.18), from.lerp(to, 0.5)]), [0.021, 0.018], 6), 0.03)
	solid_round(UP * -0.1, wide * 1.06, high + 0.1)


## The thing that makes a course flat: a trunk of oak as thick as a table, filled with stones, in a frame with two shafts. It needs two ponies, or one Duncan Coulter. It rolls along z.
func _course_roller(_how: Dictionary) -> void:
	var radius := 0.52
	var long := 1.75
	var middle := UP * (radius - 0.03)
	var profile := PackedVector3Array()
	for i in 8:
		profile.append(middle + Vector3(lerpf(-long / 2.0, long / 2.0, i / 7.0), off(0.008), off(0.008)))
	pole(TIMBER, profile, [radius, radius * 1.02, radius * 0.985, radius], 20)
	for x: float in [-long * 0.46, -0.1, long * 0.45]:
		ring(IRON, middle + Vector3(x, 0, 0), radius + 0.008, 0.02, Vector3.RIGHT, 1.0, 5)
	pole(IRON, PackedVector3Array([middle + Vector3(-long / 2.0 - 0.17, 0, 0), middle + Vector3(long / 2.0 + 0.17, 0, 0)]), [0.035, 0.035], 8)
	for x: float in [-1.0, 1.0]:
		var at := x * (long / 2.0 + 0.1)
		beam(middle + Vector3(at, 0.06, -0.78), middle + Vector3(at * 0.98, 0.07, 0.85), 0.1, 0.12, UP, PAINT)
		# Its shafts lie on the ground, as it was let go of.
		pole(TIMBER, PackedVector3Array([middle + Vector3(at * 0.95, 0.06, 0.78), middle + Vector3(at * 0.56, -0.12, 1.5), Vector3(at * 0.5, 0.05, 2.5)]), [0.045, 0.034], 8)
	for z: float in [-0.72, 0.76]:
		beam(middle + Vector3(-long / 2.0 - 0.12, 0.08, z), middle + Vector3(long / 2.0 + 0.12, 0.08, z), 0.1, 0.1, UP, PAINT)
	# Grass and white, where it went over the line.
	tint(WHITEWASH, func() -> void:
		for i in 6:
			var turn := rng.randf() * PI
			var out := Vector3(0, sin(turn), cos(turn))
			box(MATTE, middle + Vector3(off(0.5), 0, 0) + out * (radius + 0.004), Vector3(rng.randf_range(0.14, 0.4), 0.006, 0.1), Basis(Vector3.RIGHT, atan2(out.z, out.y))), 0.03)
	solid(middle, Vector3(long + 0.4, radius * 1.9, radius * 1.7))
	solid(Vector3(0, 0.2, 1.7), Vector3(1.1, 0.4, 1.5))


## Rails for the course, of every wood that was given: six, on two bearers, and only the first two are white so far.
func _six_rails(how: Dictionary) -> void:
	var long: float = how.get("long", 3.6)
	for x: float in [-0.3, 0.33]:
		stick(Vector3(x * long, 0.03, -0.56), Vector3(x * long + off(0.08), 0.05, 0.6), 0.065, 0.055, BARK, 8, 0.6)
	var woods := [Color(0.55, 0.43, 0.28), Color(0.38, 0.2, 0.12), Color(0.68, 0.6, 0.43), Color(0.27, 0.22, 0.17)]
	for i in 6:
		var z := -0.47 + 0.185 * i + off(0.02)
		var size := rng.randf_range(0.048, 0.066)
		var half := long * rng.randf_range(0.43, 0.54)
		var aside := off(0.18)
		var a := Vector3(-half + aside, 0.1 + size, z + off(0.04))
		var b := Vector3(half + aside, 0.11 + size, z + off(0.04))
		var path := PackedVector3Array([a, a.lerp(b, 0.34) + Vector3(0, 0, off(0.03)), a.lerp(b, 0.7) + Vector3(0, 0, off(0.03)), b])
		if i < 2:
			tint(WHITEWASH, func() -> void: pole(MATTE, path, [size, size * 0.86], 8), 0.05)
		elif i == 4:
			pole(BARK, path, [size, size * 0.8], 8, true, TIMBER)
		else:
			tint(woods[i - 2], func() -> void: pole(MATTE, path, [size, size * 0.86], 8))
	solid(Vector3(0, 0.1, 0), Vector3(long, 0.3, 1.1))


## The bell for the last round, in a sack: he takes it out on the day, so that nobody gets ideas. Its lip shows, as the sack is from before the bell.
func _sacked_bell(_how: Dictionary) -> void:
	lump(TIMBER, UP * 0.08, Vector3(0.5, 0.26, 0.44), 0.04, 0.015, Basis(UP, 0.3))
	var at := Vector3(0.02, 0.21, 0.0)
	lathe(BRASS, at, [Vector2(0.2, 0.0), Vector2(0.205, 0.015), Vector2(0.17, 0.07), Vector2(0.14, 0.14), Vector2(0.1, 0.16)] as Array[Vector2], 18)
	var chance := rng.randf() * 9.0
	cloth(func(u: float, v: float) -> Vector4:
		var turn := TAU * u
		var up := 1.0 - v
		var wide := lerpf(0.2, 0.15, smoothstep(0.0, 0.55, up)) * (1.0 - 0.72 * smoothstep(0.55, 0.74, up)) + 0.085 * smoothstep(0.78, 1.0, up)
		wide *= 1.0 + 0.07 * sin(turn * 5.0 + chance) + 0.045 * sin(turn * 9.0 + up * 4.0)
		return Vector4(at.x + cos(turn) * wide, at.y + 0.045 + 0.02 * sin(turn * 3.0 + chance) + 0.5 * up, at.z + sin(turn) * wide, 0.004 * up), 30, 14, Color(0.5, 0.41, 0.27))
	ring(ROPE, at + UP * 0.4, 0.052, 0.014)
	rope(at + Vector3(0.05, 0.4, 0.02), at + Vector3(0.17, 0.2, 0.1), 0.007, 0.03)
	solid_round(UP * -0.1, 0.5, 0.75)


## Horseshoes that were lost on the course: a heap of them, "wide" metres. He gives them back to who can say which one is his.
func _lost_shoes(how: Dictionary) -> void:
	var wide: float = how.get("wide", 0.9)
	tint(RUST.darkened(0.45), func() -> void: heap(MATTE, UP * -0.03, [Vector2(wide * 0.42, 0.0), Vector2(wide * 0.3, 0.12), Vector2(wide * 0.13, 0.24), Vector2(0.0, 0.27)] as Array[Vector2], 0.16, 14))
	for i in ceili(wide * 78.0):
		var turn := rng.randf() * TAU
		var away := sqrt(rng.randf()) * wide * 0.54
		var up := maxf(0.27 * (1.0 - away / (wide * 0.45)), 0.0)
		var out := (UP + Vector3(cos(turn), 0, sin(turn)) * (0.65 if up > 0.0 else 0.05) + off3(0.35)).normalized()
		_shoe_at(Transform3D(Basis(Quaternion(Vector3.BACK, out)), Vector3(cos(turn) * away, up + 0.022, sin(turn) * away)), rng.randf() * TAU, rng.randf() < 0.78)
	solid_round(UP * -0.1, wide * 0.8, 0.28)


# -- A gentleman at home -------------------------------------------------------------------------

## The step of a carriage, two treads of it, folded out for who comes: it stands before the door by itself, as there is no carriage under it. One goes over it, so it isn't solid.
func _folding_step(_how: Dictionary) -> void:
	for x: float in [-0.25, 0.25]:
		pole(IRON, PackedVector3Array([Vector3(x, 0.17, -0.18), Vector3(x, 0.12, 0.06), Vector3(x, 0.02, 0.2), Vector3(x, 0.055, 0.34)]), [0.013, 0.012], 6)
	for at: Vector3 in [Vector3(0, 0.155, -0.06), Vector3(0, 0.06, 0.27)]:
		box(IRON, at, Vector3(0.58, 0.014, 0.21))
		tint(Color(0.32, 0.07, 0.06), func() -> void: box(MATTE, at + UP * 0.01, Vector3(0.5, 0.012, 0.16)))
		pole(BRASS, PackedVector3Array([at + Vector3(-0.29, 0.004, 0.105), at + Vector3(0.29, 0.004, 0.105)]), [0.009, 0.009], 6)


## A pair of boots, mended, with their toes to +Z and a good deal of polish.
func _mended_boots(_how: Dictionary) -> void:
	for x: float in [-1.0, 1.0]:
		var at := Transform3D(Basis(UP, x * 0.1 + off(0.05)), Vector3(x * 0.075 + off(0.008), 0, off(0.015)))
		tint(Color(0.1, 0.06, 0.045), func() -> void:
			var ring_of := func(y: float, z: float, wide: float, deep: float) -> Array: return [at * Vector3(0, y, z), at.basis.x * wide, at.basis.z * deep]
			_loft(SHINY, [ring_of.call(0.4, -0.07, 0.058, 0.066), ring_of.call(0.37, -0.07, 0.055, 0.063), ring_of.call(0.2, -0.065, 0.045, 0.053), ring_of.call(0.11, -0.055, 0.042, 0.06), ring_of.call(0.04, -0.05, 0.04, 0.068)], 11)
			_loft(SHINY, [[at * Vector3(0, 0.07, -0.11), at.basis.x * 0.034, at.basis.y * 0.045], [at * Vector3(0, 0.072, -0.02), at.basis.x * 0.042, at.basis.y * 0.056], [at * Vector3(0, 0.056, 0.07), at.basis.x * 0.045, at.basis.y * 0.037], [at * Vector3(0, 0.05, 0.14), at.basis.x * 0.03, at.basis.y * 0.024]], 11))
		tint(Color(0.3, 0.19, 0.1), func() -> void:
			lump(MATTE, at * Vector3(0, 0.013, 0.02), Vector3(0.085, 0.024, 0.27), 0.01, 0.0, at.basis)
			# The patch is by the Quills, and better than the boot.
			if x > 0.0:
				lump(MATTE, at * Vector3(0.03, 0.082, 0.05), Vector3(0.035, 0.03, 0.06), 0.008, 0.0, at.basis))


## A bucket of tin, in which one sees oneself.
func _polished_bucket(_how: Dictionary) -> void:
	tint(TIN, func() -> void:
		lathe(SHINY, Vector3.ZERO, [Vector2(0.0, 0.006), Vector2(0.1, 0.0), Vector2(0.103, 0.012), Vector2(0.14, 0.27), Vector2(0.148, 0.275), Vector2(0.137, 0.28), Vector2(0.1, 0.02), Vector2(0.0, 0.018)] as Array[Vector2], 22), 0.02)
	var path := PackedVector3Array()
	for i in 9:
		var turn := PI * i / 8.0
		path.append(Vector3(cos(turn) * 0.142, 0.262, 0) + Basis(Vector3.RIGHT, 1.3) * Vector3(0, sin(turn) * 0.16, 0))
	pole(IRON, path, [0.005, 0.005], 5, false)
	solid_round(UP * -0.1, 0.29, 0.38)


## The garden: "slips" of a bet that was lost, each on its stick, [what it says…], and after them a radish, which came up.
func _slip_row(how: Dictionary) -> void:
	var slips: Array = how.get("slips", [])
	var x := 0.0
	var places := PackedFloat32Array()
	for i in slips.size() + 1:
		places.append(x)
		x += rng.randf_range(0.27, 0.5)
	var half := places[-1] / 2.0
	heap(SOIL, UP * -0.05, [Vector2(half + 0.2, 0.0), Vector2(half + 0.05, 0.07), Vector2(half * 0.5, 0.09), Vector2(0.0, 0.09)] as Array[Vector2], 0.1, 22, Vector3(1, 1, 0.2))
	for i in slips.size():
		var high := rng.randf_range(0.34, 0.5)
		var foot := Vector3(places[i] - half, 0, off(0.05))
		var top := foot + Vector3(off(0.03), high, off(0.03))
		stick(foot - UP * 0.1, top, 0.008, 0.006, BARK, 5, 1.2)
		var turned := Basis(UP, off(0.25)) * Basis(Vector3.RIGHT, -0.35) * Basis(Vector3.BACK, off(0.12))
		var at := top + turned * Vector3(0, -0.02, 0.014)
		tint(Color(0.8, 0.75, 0.6), func() -> void: box(MATTE, at, Vector3(0.25, 0.13, 0.003), turned, -1, 0.0, true))
		say(slips[i], Transform3D(turned, at + turned.z * 0.003), Vector2(0.24, 0.125), 0.024, "quick", "ink")
	var root := Vector3(places[-1] - half, 0.03, 0)
	tint(Color(0.6, 0.07, 0.12), func() -> void: lump(MATTE, root, Vector3(0.045, 0.05, 0.045), 0.02, 0.002))
	tint(Color(0.24, 0.38, 0.13), func() -> void:
		for i in 6:
			var turn := i * 1.05 + off(0.2)
			_green(root + UP * 0.02, Vector3(cos(turn), 0.9, sin(turn)).normalized(), rng.randf_range(0.11, 0.17)))


# -- The far house -------------------------------------------------------------------------------

## A rose in flower: petals round each other, so wide as twice [param half], that looks along [param out].
func _bloom(at: Vector3, out: Vector3, half: float, color: Color) -> void:
	tint(color, func() -> void:
		lathe(MATTE, at, [Vector2(half * 0.3, 0.0), Vector2(half, half * 0.35), Vector2(half * 0.86, half * 0.5), Vector2(half * 0.7, half * 0.32), Vector2(half * 0.5, half * 0.62), Vector2(half * 0.3, half * 0.45), Vector2(0.0, half * 0.68)] as Array[Vector2], 7, out), 0.12)


## Roses along [param stems], each a path: leaves and flowers up to [param away] from it, [param many] leaves to a metre.
func _roses(stems: Array[PackedVector3Array], away: float, many: float, blooms: float, keeps: Callable) -> void:
	var long := 0.0
	var at := PackedFloat32Array()
	for stem in stems:
		pole(BARK, stem, [0.024, 0.007], 6)
		for i in stem.size() - 1:
			long += stem[i].distance_to(stem[i + 1])
		at.append(long)
	var somewhere := func() -> Array:
		var s := rng.randf() * long
		var which := 0
		while at[which] < s:
			which += 1
		var stem := stems[which]
		var t := sqrt(rng.randf_range(0.02, 1.0)) * (stem.size() - 1)
		var i := mini(int(t), stem.size() - 2)
		var out := keeps.call(off3(1.0).normalized()) as Vector3
		return [stem[i].lerp(stem[i + 1], t - i) + out * away * sqrt(rng.randf()) * (0.5 + 0.5 * t / stem.size()), out]
	leaves(ceili(long * many), somewhere, 0.15, "plot/leaves_rose", 0.05)
	for i in ceili(long * blooms):
		var there: Array = somewhere.call()
		_bloom((there[0] as Vector3) + (there[1] as Vector3) * 0.05, there[1], rng.randf_range(0.03, 0.052), ROSES[(i + rng.randi() % 2) % ROSES.size()] if rng.randf() < 0.4 else ROSES[int(at.size()) % 2])


## Roses against a house, "wide" and up to the eaves, "high": from "roots" stems (3) that are as old as the wall.
func _wall_rose(how: Dictionary) -> void:
	var wide: float = how.get("wide", 2.4)
	var high: float = how.get("high", 2.3)
	var roots: int = how.get("roots", 3)
	var stems: Array[PackedVector3Array] = []
	for i in roots:
		var x := lerpf(-wide * 0.36, wide * 0.36, (i + 0.5) / roots) + off(0.16)
		var stem := PackedVector3Array([Vector3(x, -0.1, 0.2)])
		for k in range(1, 6):
			stem.append(Vector3(clampf(x + off(0.16) + (x / wide) * 0.9 * k / 5.0, -wide / 2.0, wide / 2.0), high * k / 5.0 * (1.0 if k < 5 else rng.randf_range(0.93, 1.0)), 0.09 + 0.05 * absf(sin(k * 1.7 + i))))
		stems.append(stem)
		for side: float in [-1.0, 1.0]:
			var from := stem[2 + (i + int(side > 0.0)) % 3]
			stems.append(PackedVector3Array([from, from + Vector3(side * 0.28, 0.22, 0.02), from + Vector3(side * rng.randf_range(0.5, 0.8), rng.randf_range(0.26, 0.55), 0.03)]))
	_roses(stems, 0.27, 52.0, 6.5, func(way: Vector3) -> Vector3: return Vector3(way.x, way.y * 0.8, absf(way.z) * 0.8 + 0.25).normalized())


## A pot as large as a bath, of iron, "wide" metres, on stones with what is left of a fire between them: scrubbed, and there is never anything in it when one looks. "lies": on its side, to dry.
func _bath_pot(how: Dictionary) -> void:
	var wide: float = how.get("wide", 1.35)
	var half := wide / 2.0
	var profile: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(half * 0.55, 0.05 * wide), Vector2(half * 0.9, 0.22 * wide), Vector2(half, 0.42 * wide), Vector2(half * 0.94, 0.55 * wide), Vector2(half * 1.06, 0.6 * wide), Vector2(half * 1.02, 0.615 * wide), Vector2(half * 0.88, 0.55 * wide), Vector2(half * 0.94, 0.42 * wide), Vector2(half * 0.84, 0.24 * wide), Vector2(half * 0.5, 0.09 * wide), Vector2(0.0, 0.045 * wide)]
	if how.get("lies", false):
		var way := Vector3(0, 0.12, 1).normalized()
		lathe(IRON, Vector3(0, half * 1.02, -0.3 * wide), profile, 22, way)
		for x: float in [-1.0, 1.0]:
			lump(STONE, Vector3(x * half * 0.52, 0.05, 0.05), Vector3(0.24, 0.24, 0.3), 0.07, 0.02)
		solid(Vector3(0, half, 0.02), Vector3(wide * 0.9, wide * 0.95, 0.6 * wide))
		return
	var low := 0.24
	lathe(IRON, UP * low, profile, 22)
	for x: float in [-1.0, 1.0]:
		ring(IRON, Vector3(x * (half * 1.03 + 0.03), low + 0.5 * wide, 0), 0.075, 0.014, Vector3(0.35, 0, 1).normalized())
	for i in 7:
		if i == 2:
			continue
		var turn := TAU * (i + 0.3) / 7.0 + off(0.14)
		var out := Vector3(cos(turn), 0, sin(turn))
		lump(STONE, out * half * 0.72 + UP * 0.08, Vector3(rng.randf_range(0.26, 0.38), rng.randf_range(0.34, 0.44), rng.randf_range(0.22, 0.3)), 0.07, 0.025, Basis(UP, -turn + off(0.3)))
	tint(Color(0.24, 0.235, 0.22), func() -> void: heap(MATTE, UP * -0.02, [Vector2(half * 0.66, 0.0), Vector2(half * 0.4, 0.05), Vector2(0.0, 0.08)] as Array[Vector2], 0.2, 14))
	solid_round(UP * -0.1, wide * 1.04, 0.35 + 0.61 * wide)
	covers = Rect2(-half * 1.2, -half * 1.2, wide * 1.2, wide * 1.2)


## A hide in a frame of poles, held out on all sides by a cord that goes round and round; the light comes through where it was scraped.
func _hide_frame(how: Dictionary) -> void:
	var half := Vector2(float(how.get("wide", 1.7)) / 2.0, 0.92)
	var lean := Basis(Vector3.RIGHT, -0.13)
	var put := func(x: float, y: float, z := 0.0) -> Vector3: return Vector3(0, 0.1, 0) + lean * Vector3(x, y + half.y, z)
	for x: float in [-1.0, 1.0]:
		stick(put.call(x * half.x, -half.y - 0.35), put.call(x * half.x * 0.97, half.y + 0.16), 0.042, 0.034, TIMBER, 7, 0.9)
		stick(Vector3(x * half.x * 0.9, -0.15, -0.85), put.call(x * half.x * 0.97, half.y * 0.72, -0.03), 0.03, 0.026, BARK, 6, 0.6)
	for y: float in [-0.94, 0.95]:
		stick(put.call(-half.x - 0.14, y * half.y, 0.03), put.call(half.x + 0.14, y * half.y + off(0.04), 0.03), 0.036, 0.03, TIMBER, 7, 0.9)
	var chance := rng.randf() * 9.0
	var edge := func(turn: float) -> Vector2:
		# A beast without what was in it: a neck, a tail, and four places where there were legs.
		var legs := 0.13 * maxf(0.0, cos(4.0 * turn - PI))
		var wide := 0.77 + legs + 0.05 * sin(3.0 * turn + chance) + 0.02 * sin(9.0 * turn)
		return Vector2(cos(turn) * half.x * wide, sin(turn) * half.y * wide)
	var color: Color = [Color(0.62, 0.5, 0.34), Color(0.5, 0.35, 0.21), Color(0.7, 0.6, 0.44), Color(0.36, 0.23, 0.14)][rng.randi() % 4]
	cloth(func(u: float, v: float) -> Vector4:
		var at := (edge.call(TAU * u) as Vector2) * v
		var there := put.call(at.x, at.y, 0.03 * sin(at.x * 4.0 + chance) * (1.0 - v)) as Vector3
		return Vector4(there.x, there.y, there.z, 0.006 * (1.0 - v)), 40, 7, color)
	var count := 27
	for i in count:
		var turn := TAU * i / count
		var from := (edge.call(turn) as Vector2) * 0.985
		var share := minf(half.x / maxf(absf(cos(turn)), 0.001), half.y * 0.95 / maxf(absf(sin(turn)), 0.001))
		var to := Vector2(cos(turn), sin(turn)) * share
		rope(put.call(from.x, from.y), put.call(to.x, to.y, 0.02), 0.0045, 0.008)
	solid(Vector3(0, half.y + 0.05, -0.02), Vector3(half.x * 2.0 + 0.1, half.y * 2.0, 0.14), lean)


## A horseshoe for each of them, in a row along a wall, with its name under it: "names" from the left; the last one is new, and the place after it is free.
func _named_shoes(how: Dictionary) -> void:
	var names: Array = how.get("names", [])
	var apart := 0.38
	var x := -apart * (names.size() - 1) / 2.0
	for i in names.size():
		var y := off(0.022)
		_shoe_at(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * rng.randf_range(0.95, 1.35)), Vector3(x, y + 0.17, 0.02)), PI + off(0.09), i < names.size() - 2)
		box(BOARDS, Vector3(x, y, 0.014), Vector3(0.33, 0.095, 0.02), Basis(Vector3.BACK, off(0.03)), 0, 0.0, true)
		say(names[i], Transform3D(Basis.IDENTITY, Vector3(x, y, 0.026)), Vector2(0.32, 0.09), how.get("letters", 0.042), "neat", "paint")
		x += apart + off(0.025)
	pole(IRON, PackedVector3Array([Vector3(x, 0.24, -0.01), Vector3(x, 0.245, 0.045)]), [0.006, 0.004], 5)


## A cart with a cloth over it, tied down: one doesn't ask, and there is a hoof that sticks out a little. Its shafts are on the ground before it, as those of any other.
func _cloth_cart(_how: Dictionary) -> void:
	call("_cart", {})
	var tilt := Basis(Vector3.RIGHT, 0.16)
	var put := func(at: Vector3) -> Vector3: return UP * 0.72 + tilt * at
	# A back, a belly, and a shoulder that is higher.
	var tall := func(x: float, z: float) -> float: return 0.44 + 0.2 * exp(-pow((z + 0.55) / 0.42, 2.0) - x * x * 1.6) + 0.27 * exp(-pow((z - 0.42) / 0.4, 2.0) - x * x * 1.2)
	cloth(func(u: float, v: float) -> Vector4:
		var s := Vector2(u * 2.0 - 1.0, v * 2.0 - 1.0) * 1.34
		var on := Vector2(clampf(s.x, -1.0, 1.0), clampf(s.y, -1.0, 1.0))
		var down := clampf((s - on).length() / 0.34, 0.0, 1.0)
		var way := (s - on).normalized() if down > 0.0 else Vector2.ZERO
		var folds := sin((s.x * absf(way.y) + s.y * absf(way.x)) * 13.0 + 2.0 * sin(s.y * 3.0)) * down
		var out := (0.05 + 0.03 * down + 0.025 * folds) * minf(down * 8.0, 1.0)
		var at := Vector3(on.x * 0.75 + way.x * out, lerpf(tall.call(on.x, on.y * 1.2) + 0.012 * sin(s.x * 7.0 + s.y * 5.0), 0.1 + 0.06 * sin(s.y * 4.0), down), on.y * 1.25 + way.y * out)
		var there := put.call(at) as Vector3
		return Vector4(there.x, there.y, there.z, 0.012 * down), 34, 40, Color(0.52, 0.47, 0.37))
	for z: float in [-0.72, 0.1, 0.83]:
		var top: float = tall.call(0.0, z * 0.96) + 0.03
		rope(put.call(Vector3(-0.84, 0.16, z)), put.call(Vector3(0, top, z + 0.04)), 0.012, -0.05)
		rope(put.call(Vector3(0, top, z + 0.04)), put.call(Vector3(0.84, 0.13, z)), 0.012, -0.05)
	tint(Color(0.1, 0.085, 0.07), func() -> void: lathe(MATTE, put.call(Vector3(0.3, 0.13, -1.28)), [Vector2(0.075, 0.0), Vector2(0.058, 0.1), Vector2(0.034, 0.13), Vector2(0.03, 0.24)] as Array[Vector2], 9, Vector3(0.1, 0.12, 1)))


## Hollyhocks, "count" of them (5) over "wide" metres: higher than a door, in flower from the knee up, each in one colour and none of them upright.
func _hollyhocks(how: Dictionary) -> void:
	var count: int = how.get("count", 5)
	var wide: float = how.get("wide", 1.8)
	for i in count:
		var high := rng.randf_range(1.5, 2.45)
		var foot := Vector3(lerpf(-wide / 2.0, wide / 2.0, (i + 0.5) / count) + off(wide * 0.3 / count), -0.08, off(0.24))
		var lean := Vector3(off(0.16), 0, off(0.1) + 0.05)
		var at := func(t: float) -> Vector3: return foot + lean * t * t + UP * high * t
		var color: Color = [Color(0.34, 0.05, 0.12), Color(0.78, 0.4, 0.48), Color(0.84, 0.76, 0.6), Color(0.6, 0.12, 0.22)][(i * 3 + rng.randi() % 2) % 4]
		tint(Color(0.2, 0.28, 0.12), func() -> void:
			pole(MATTE, PackedVector3Array([at.call(0.0), at.call(0.35), at.call(0.7), at.call(1.0)]), [0.016, 0.006], 5)
			for k in 13:
				var t := 0.03 + 0.055 * k
				_green(at.call(t), Vector3(cos(k * 2.4 + i), 0, sin(k * 2.4 + i)), lerpf(0.34, 0.1, k / 12.0) * rng.randf_range(0.8, 1.15))
			for k in 4:
				lump(MATTE, at.call(0.93 + 0.02 * k) + off3(0.014), Vector3.ONE * (0.034 - 0.005 * k), 0.012, 0.002))
		var t := rng.randf_range(0.3, 0.4)
		var turn := rng.randf() * TAU
		while t < 0.92:
			var way := Vector3(cos(turn), 0.25, sin(turn)).normalized()
			_bloom((at.call(t) as Vector3) + way * 0.02, way, lerpf(0.06, 0.026, (t - 0.3) / 0.62), color)
			turn += 2.2 + off(0.4)
			t += rng.randf_range(0.022, 0.04)


## Slates for a roof, on their edge between two stakes, "count" of them (22): they are somebody's, and who that is will be back for them.
func _stood_slates(how: Dictionary) -> void:
	var count: int = how.get("count", 22)
	var long := count * 0.021
	for z: float in [-0.2, 0.2]:
		beam(Vector3(-long / 2.0 - 0.3, 0.02, z), Vector3(long / 2.0 + 0.24, 0.03, z), 0.07, 0.07, UP)
	for side: float in [-1.0, 1.0]:
		stick(Vector3(side * (long / 2.0 + 0.13), -0.2, off(0.1)), Vector3(side * (long / 2.0 + 0.2), 0.5, off(0.1)), 0.03, 0.026, BARK, 6)
	var x := -long / 2.0
	for i in count:
		var high := rng.randf_range(0.42, 0.56)
		var wide := rng.randf_range(0.29, 0.42)
		box(SLATES, Vector3(x, 0.06 + high / 2.0, off(0.03)), Vector3(0.011, high, wide), Basis(Vector3.BACK, -0.17 + off(0.05)) * Basis(UP, off(0.06)))
		x += rng.randf_range(0.016, 0.026)
	solid(UP * 0.3, Vector3(long + 0.4, 0.6, 0.46))
