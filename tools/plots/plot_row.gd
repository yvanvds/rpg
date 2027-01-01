extends "res://tools/plots/plot_trades.gd"
## What those have who reap the wheat and own none of it (#571; docs/design/plots.md, "The Row"): things made of other things, and straw. And what lies on the threshing floor, which is nobody's.
##
## The things are things as all others (THINGS in plot_things.gd names them too).

const EARS := Color(0.78, 0.6, 0.26)
const CHAFF := Color(0.83, 0.72, 0.47)
const WHITEWASH := Color(0.84, 0.83, 0.77)


# -- An alehouse of what there was -----------------------------------------------------------

## A table that was the door of a barn: its battens, its hinges and the hole for the latch are still in it. It lies on barrels, or on what there was.
func _barn_table(how: Dictionary) -> void:
	var long: float = how.get("long", 2.35)
	var tilt := Basis.from_euler(Vector3(off(0.012), 0, 0.014))
	var up := 0.75
	var count := 6
	var z := -0.55
	for i in count:
		var wide := rng.randf_range(0.155, 0.215)
		var gone := rng.randf_range(0.03, 0.2) if i in [0, 4] else 0.0
		tint(Color(0.47, 0.19, 0.12), func() -> void: board(PAINT, UP * up + tilt * Vector3(-long / 2.0 + off(0.03) + gone, 0, z + wide / 2.0), UP * up + tilt * Vector3(long / 2.0 + off(0.03), 0, z + wide / 2.0), wide - 0.008, 0.038, Vector3.BACK), 0.14)
		z += wide
	for x: float in [-0.36, 0.33]:
		board(BOARDS, UP * (up - 0.04) + tilt * Vector3(x * long, 0, -0.52), UP * (up - 0.04) + tilt * Vector3(x * long + 0.02, 0, 0.56), 0.16, 0.035, Vector3.RIGHT)
		pole(IRON, PackedVector3Array([UP * (up + 0.023) + tilt * Vector3(x * long, 0, -0.56), UP * (up + 0.023) + tilt * Vector3(x * long + 0.01, 0, 0.1)]), [0.018, 0.009], 5)
	# On a barrel, a stump and a stone.
	_staves(Vector3(-long * 0.33, -0.04, 0.02), up - 0.04, 0.52, UP, 0.12, TIMBER, true)
	pole(BARK, PackedVector3Array([Vector3(long * 0.34, -0.1, 0.04), Vector3(long * 0.35, up - 0.06, 0)]), [0.23, 0.2], 11, true, TIMBER)
	# Somebody's two mugs.
	for at: Vector2 in [Vector2(0.24, 0.2), Vector2(-0.62, -0.16)]:
		tint(CLAY, func() -> void: lathe(MATTE, UP * (up + 0.02) + tilt * Vector3(at.x, 0, at.y), [Vector2(0.04, 0.0), Vector2(0.047, 0.05), Vector2(0.04, 0.115), Vector2(0.034, 0.115), Vector2(0.034, 0.02), Vector2(0.0, 0.02)] as Array[Vector2], 11))
	solid(UP * (up / 2.0), Vector3(long, up, 1.12))


## Nine that were the posts of a fence, sawn off, as somebody set them up; two lie, and so does what is thrown at them. Nobody has sawn two as long.
func _skittles(_how: Dictionary) -> void:
	for i in 9:
		var at := Vector3((i % 3 - 1) * 0.36 + off(0.09), 0, (i / 3 - 1) * 0.34 + off(0.09))
		var high := rng.randf_range(0.34, 0.5)
		var thick := rng.randf_range(0.045, 0.062)
		if i in [2, 7]:
			var way := Vector3(off(1.0), 0, off(1.0)).normalized()
			pole(TIMBER, PackedVector3Array([at + UP * thick, at + UP * thick + way * high]), [thick, thick * 0.93], 7)
			continue
		var top := at + Vector3(off(0.025), high, off(0.025))
		pole(TIMBER, PackedVector3Array([at + UP * -0.05, top, top + UP * 0.05]), [thick, thick * 0.95, thick * 0.35], 7)
		tint(Color(0.66, 0.2, 0.12) if i != 4 else Color(0.2, 0.33, 0.5), func() -> void: ring(MATTE, at.lerp(top, 0.8), thick * 0.98, 0.009, UP, 1.0, 4))
	lump(TIMBER, Vector3(0.75, 0.08, 1.15), Vector3.ONE * 0.19, 0.09, 0.01)
	covers = Rect2(-0.8, -0.7, 1.7, 2.0)


## A board on a wall with words on it: "lines", with what stands over them ("title"), "wide" metres, "letters" high, by a "hand".
func _wall_board(how: Dictionary) -> void:
	var wide: float = how.get("wide", 1.2)
	var lines: Array = how.get("lines", [])
	var letters: float = how.get("letters", 0.06)
	var hand: String = how.get("hand", "quick")
	var row := letters * 2.0
	var high := row * lines.size() + letters * 3.6
	var y := -high / 2.0
	for part: float in [0.44, 0.56]:
		skin.box(BOARDS, Vector3(off(0.02), y + high * part / 2.0, 0.05), Basis.IDENTITY, Vector3(wide + off(0.04), high * part - 0.006, 0.032), HouseSkin.SEEN, 0.0, 0)
		y += high * part
	for x: float in [-0.4, 0.41]:
		box(TIMBER, Vector3(x * wide, 0, 0.012), Vector3(0.07, high * 0.9, 0.045))
	say(how.get("title", ""), Transform3D(Basis.IDENTITY, Vector3(0, high / 2.0 - letters * 1.5, 0.07)), Vector2(wide - 0.08, letters * 2.4), letters * 1.3, hand, "paint")
	for i in lines.size():
		say_from(lines[i], Transform3D(Basis.IDENTITY, Vector3(-wide / 2.0 + 0.08, high / 2.0 - letters * 3.0 - row * (i + 0.5), 0.07)), Vector2(wide - 0.14, row), letters, hand, "paint")


## A board on a post with a bracket, of which nobody knows any longer what was going to be on it: it sticks out along z, "wide" and "high".
func _blank_sign(how: Dictionary) -> void:
	var wide: float = how.get("wide", 0.95)
	var high: float = how.get("high", 0.55)
	beam(Vector3(0, -0.4, 0), Vector3(off(0.1), 2.98, off(0.06)), 0.15, 0.14)
	lump(STONE, Vector3(0.12, 0.03, 0.1), Vector3(0.3, 0.2, 0.26), 0.07, 0.02)
	lump(STONE, Vector3(-0.14, 0.02, -0.06), Vector3(0.26, 0.17, 0.24), 0.06, 0.02)
	var at := Vector3(0.0, 2.04, 0.08)
	pole(IRON, PackedVector3Array([at + Vector3(0, high + 0.2, -0.05), at + Vector3(0, high + 0.19, wide + 0.3)]), [0.02, 0.014], 6)
	pole(IRON, PackedVector3Array([at + Vector3(0, high - 0.16, -0.05), at + Vector3(0, high + 0.17, wide * 0.6)]), [0.012, 0.012], 5)
	for z: float in [0.28, wide + 0.12]:
		rope(at + Vector3(0, high + 0.18, z), at + Vector3(0.01, high - 0.03, z + off(0.02)), 0.009)
	board(BOARDS, at + Vector3(0.0, high * 0.72, 0.16), at + Vector3(0.015, high * 0.69, wide + 0.22), high * 0.52, 0.03)
	board(BOARDS, at + Vector3(0.0, high * 0.22, 0.2), at + Vector3(0.015, high * 0.2, wide + 0.17), high * 0.44, 0.028)
	box(BOARDS, at + Vector3(-0.028, high * 0.46, wide * 0.5), Vector3(0.022, high * 0.9, 0.09))
	solid(UP * 1.2, Vector3(0.18, 2.6, 0.18))


## The last sheaf of a harvest, which hangs until the next one is in; "long" metres, with a ribbon ("color").
func _last_sheaf(how: Dictionary) -> void:
	var long: float = how.get("long", 0.85)
	pole(IRON, PackedVector3Array([Vector3(0, long * 0.52, -0.06), Vector3(0, long * 0.54, 0.12), Vector3(0, long * 0.58, 0.13)]), [0.011, 0.008], 5)
	_bound(Vector3(0.02, long * 0.5, 0.12), Vector3(-0.03, -long * 0.34, 0.15), 0.085)
	for i in 7:
		tuft(STRAW, Vector3(off(0.07) - 0.03, -long * 0.3, 0.15 + off(0.05)), Vector3(off(0.35), -1.0, 0.1 + off(0.2)), long * 0.3, 9, 0.05)
	tint(Color(how.get("color", "#8c2f22")), func() -> void:
		ring(MATTE, Vector3(0, long * 0.16, 0.13), 0.068, 0.014, UP)
		for side: float in [-1.0, 1.0]:
			board(MATTE, Vector3(side * 0.02, long * 0.15, 0.2), Vector3(side * 0.09, -long * 0.12, 0.23), 0.045, 0.004, Vector3.RIGHT))


## Straw from [param foot] to [param top], tied in the middle, where it is so [param thick]; its ears are at the top.
func _bound(foot: Vector3, top: Vector3, thick: float) -> void:
	var tied := foot.lerp(top, 0.52)
	pole(STRAW, PackedVector3Array([foot, foot.lerp(top, 0.3), tied, foot.lerp(top, 0.78), top]), [thick * 1.3, thick * 1.02, thick * 0.8, thick * 1.12, thick * 1.3], 9)
	ring(ROPE, tied, thick * 0.83, 0.011, top - foot, 1.0, 4)
	var way := (top - foot).normalized()
	for i in 5:
		tuft(STRAW, top + off3(thick * 0.6), way + off3(0.3), 0.19, 7, thick * 0.7)
		tuft(STRAW, foot + off3(thick * 0.5), -way + off3(0.25), 0.12, 6, thick * 0.8)


## Hops up strings along a wall, from the ground to "high" metres, "wide" (3.2) along it. They go where the strings go, and then on.
func _hop_wall(how: Dictionary) -> void:
	var wide: float = how.get("wide", 3.2)
	var high: float = how.get("high", 2.0)
	var lines := []
	var x := -wide / 2.0 + 0.15
	while x < wide / 2.0:
		var line := [Vector3(x, 0.0, 0.34 + off(0.07)), Vector3(x + off(0.28), high * rng.randf_range(0.82, 1.06), 0.07)]
		rope(line[0], line[1], 0.006)
		pole(TIMBER, PackedVector3Array([(line[0] as Vector3) + UP * -0.15, (line[0] as Vector3) + UP * 0.16]), [0.018, 0.018], 5)
		lines.append(line + [rng.randf_range(0.55, 1.08), rng.randf_range(0.12, 0.24)])
		x += rng.randf_range(0.36, 0.72)
	leaves(ceili(wide * high * 105.0), func() -> Array:
		var line: Array = lines[rng.randi() % lines.size()]
		var t := sqrt(rng.randf()) * float(line[2])
		var at: Vector3 = (line[0] as Vector3).lerp(line[1], minf(t, 1.0))
		if t > 1.0:
			# Past the end of its string it goes along the eaves, and hangs.
			at += Vector3((t - 1.0) * 7.0, -absf(off(0.2)), 0.05)
		var turn := rng.randf() * PI
		var out := Vector3(cos(turn), off(0.3), sin(turn)).normalized()
		return [at + out * float(line[3]) * sqrt(rng.randf()) * (0.5 + 0.9 * t), (out + UP * 0.3).normalized()], 0.19, LEAVES, 0.05)
	tint(Color(0.66, 0.72, 0.36), func() -> void:
		for i in ceili(wide * high * 9.0):
			var line: Array = lines[rng.randi() % lines.size()]
			var t := rng.randf_range(0.45, 1.0) * minf(float(line[2]), 1.0)
			lathe(MATTE, (line[0] as Vector3).lerp(line[1], t) + Vector3(off(0.2), -0.06, 0.12 + rng.randf() * 0.14), [Vector2(0.0, 0.0), Vector2(0.018, 0.014), Vector2(0.021, 0.03), Vector2(0.0, 0.052)] as Array[Vector2], 6), 0.1)


# -- Forty reapers ---------------------------------------------------------------------------

## Benches, in the stack in which they wait for the one evening: "count" of them, and no two were made by the same man. The upper ones lie upside down.
func _bench_stack(how: Dictionary) -> void:
	var count: int = how.get("count", 7)
	var place := [0.0, 0.0]
	for i in count:
		var pile := i % 2
		var long := rng.randf_range(1.75, 2.35)
		var high := rng.randf_range(0.4, 0.47)
		var upside := i >= 2
		var foot: float = place[pile]
		var turned := Basis(UP, off(0.09) + 0.03 * i) * Basis(Vector3.BACK, PI if upside else 0.0) * Basis(Vector3.RIGHT, off(0.02))
		var middle := Vector3(off(0.1), foot + (0.02 if upside else high - 0.02), (pile - 0.5) * 0.46 + off(0.03))
		var put := func(at: Vector3) -> Vector3: return middle + turned * at
		board(BOARDS, put.call(Vector3(-long / 2.0, 0, 0)), put.call(Vector3(long / 2.0, 0, 0)), rng.randf_range(0.24, 0.31), 0.042, turned * Vector3.BACK)
		for x: float in [-1.0, 1.0]:
			if i % 3 == 1:
				board(BOARDS, put.call(Vector3(x * long * 0.38, -0.02, 0)), put.call(Vector3(x * long * 0.4, -high + 0.02, 0)), 0.24, 0.035, turned * Vector3.BACK)
			else:
				for z: float in [-1.0, 1.0]:
					stick(put.call(Vector3(x * long * 0.38, -0.01, z * 0.06)), put.call(Vector3(x * long * 0.43, -high + 0.02, z * 0.13)), 0.024, 0.019, TIMBER, 6, 0.3)
		# The next lies on this one's seat, or between its legs.
		place[pile] = foot + (high if not upside else 0.085)
	var top := maxf(place[0], place[1]) + 0.35
	solid(UP * top * 0.5, Vector3(2.2, top, 0.95))


## Sickles on nails in a wall, in as many "rows" as there was room for under the eaves, "count" of them over "wide" metres; "gone" of them are being sharpened.
func _wall_sickles(how: Dictionary) -> void:
	var count: int = how.get("count", 40)
	var rows: int = how.get("rows", 2)
	var wide: float = how.get("wide", 4.4)
	var gone: int = how.get("gone", 2)
	var missing := {}
	for k in gone:
		missing[rng.randi() % count] = true
	var each := ceili(float(count) / rows)
	for i in count:
		var row := i / each
		var x := lerpf(-wide / 2.0, wide / 2.0, (i % each + 0.5 * (row % 2) + 0.25) / each) + off(0.035)
		var at := Vector3(x, 0.5 * (rows - 1) / 2.0 - 0.5 * row + off(0.04) + 0.05 * sin(x * 1.3 + row), 0.0)
		pole(IRON, PackedVector3Array([at + Vector3(0, 0, -0.04), at + Vector3(0, 0.012, 0.07)]), [0.006, 0.005], 4)
		if missing.has(i):
			continue
		var size := rng.randf_range(0.88, 1.12)
		var swings := Basis(Vector3.BACK, off(0.16))
		var path := PackedVector3Array()
		for k in 9:
			var turn := lerpf(-0.5, PI * 1.02, k / 8.0)
			path.append(at + swings * (Vector3(cos(turn) * 0.125 - 0.02, -0.125 + sin(turn) * 0.135, 0.045) * size))
		pole(IRON, path, [0.006, 0.014, 0.018, 0.019, 0.018, 0.015, 0.012, 0.008, 0.003], 4)
		var end := path[0]
		pole(TIMBER, PackedVector3Array([end, end + swings * Vector3(-0.03, -0.155 * size, 0.0)]), [0.014, 0.019], 6)


## Straw, stuffed into the join between two parts of a wall, "high" metres of it, and it comes out again.
func _straw_seam(how: Dictionary) -> void:
	var high: float = how.get("high", 1.8)
	var path := PackedVector3Array()
	var radii := []
	var count := ceili(high / 0.16)
	for i in count + 1:
		path.append(Vector3(0.035 * sin(i * 1.3) + off(0.018), high * i / count, 0.0))
		radii.append(rng.randf_range(0.035, 0.07))
	pole(STRAW, path, radii, 7)
	for i in count * 3:
		var at := path[rng.randi() % path.size()] + Vector3(off(0.03), off(0.08), 0.03)
		tuft(STRAW, at, Vector3(off(0.8), -0.4 + off(0.5), 1.0), rng.randf_range(0.08, 0.2), 6, 0.03)
	for i in ceili(high / 0.5):
		# A lath is nailed over it where it came out most.
		var y := high * (i + 0.5) / ceili(high / 0.5) + off(0.1)
		board(TIMBER, Vector3(-0.17, y + off(0.03), 0.065), Vector3(0.17, y + off(0.03), 0.065), 0.05, 0.016)


## Where a pig lives: stones, a roof of old boards with straw on it, a low wall round where she lies in the sun, and over the door a board with her "name", which isn't to be said aloud.
func _pigsty(how: Dictionary) -> void:
	for side: float in [-1.0, 1.0]:
		for i in 9:
			var y := 0.11 + 0.23 * (i / 3)
			lump(STONE, Vector3(side * 0.94 + off(0.02), y, -0.98 + 0.42 * (i % 3) + off(0.03)), Vector3(0.27, 0.25, rng.randf_range(0.4, 0.48)), 0.06, 0.02, Basis.from_euler(off3(0.06)))
	for i in 15:
		lump(STONE, Vector3(-0.78 + 0.39 * (i % 5) + off(0.03), 0.11 + 0.24 * (i / 5), -1.14), Vector3(rng.randf_range(0.36, 0.44), 0.26, 0.25), 0.06, 0.02, Basis.from_euler(off3(0.05)))
	# The front: a low hole between two boards.
	for x: float in [-0.68, 0.66]:
		board(BOARDS, Vector3(x, -0.2, 0.02), Vector3(x + off(0.02), 0.84, 0.02), 0.44, 0.03, Vector3.RIGHT)
	box(DARK, Vector3(0, 0.38, -0.12), Vector3(0.95, 0.8, 0.05))
	board(BOARDS, Vector3(-0.98, 0.86, 0.04), Vector3(0.98, 0.84, 0.04), 0.24, 0.03, UP, true)
	say(how.get("name", ""), Transform3D(Basis.IDENTITY, Vector3(0.02, 0.85, 0.059)), Vector2(1.5, 0.2), 0.1, "child", "paint")
	for i in 6:
		var x := -0.98 + 0.39 * i
		board(BOARDS, Vector3(x + off(0.02), 0.72 + off(0.01), -1.38), Vector3(x + off(0.03), 1.05 + off(0.015), 0.3), 0.37, 0.028, Vector3.RIGHT)
	heap(STRAW, Vector3(-0.15, 0.82, -0.75), [Vector2(0.84, 0.0), Vector2(0.7, 0.14), Vector2(0.38, 0.27), Vector2(0.0, 0.34)] as Array[Vector2], 0.3, 15, Vector3(1.0, 1.0, 0.7))
	for i in 12:
		tuft(STRAW, Vector3(off(0.85), 0.96, -0.6 + off(0.5)), Vector3(off(1.0), 0.3, off(1.0)), 0.24, 6, 0.08)
	# Her wall, that she has leaned on, open where one puts the trough in.
	for k in 15:
		var t := k / 14.0
		var turn := lerpf(-0.12, PI + 0.12, t)
		if t > 0.62 and t < 0.76:
			continue
		var at := Vector3(cos(turn) * 1.18, 0, 0.16 + sin(turn) * 1.72)
		var faces := Basis(UP, -turn + PI / 2.0 + off(0.1))
		lump(STONE, at + UP * 0.1, Vector3(rng.randf_range(0.34, 0.46), 0.3, 0.26), 0.07, 0.025, faces)
		if rng.randf() < 0.86:
			lump(STONE, at + Vector3(off(0.03), 0.33, off(0.03)), Vector3(rng.randf_range(0.3, 0.44), 0.22, 0.24), 0.07, 0.025, faces)
		solid(at + UP * 0.2, Vector3(0.42, 0.55, 0.28), faces)
	for i in 16:
		tuft(STRAW, Vector3(off(0.7), 0.03, 0.2 + rng.randf() * 1.1), Vector3(off(1.0), 0.12, off(1.0)), 0.26, 6, 0.12)
	tint(Color(0.17, 0.12, 0.08), func() -> void: heap(MATTE, Vector3(0.1, -0.05, 0.85), [Vector2(0.95, 0.0), Vector2(0.7, 0.07), Vector2(0.0, 0.085)] as Array[Vector2], 0.16, 16))
	solid(Vector3(0, 0.5, -0.55), Vector3(2.1, 1.2, 1.5))


# -- Who rides -------------------------------------------------------------------------------

## A barrel that hangs on four ropes between posts, on which one learns to stay on a horse, and under it straw to fall on. It was pulled from all sides, and the posts show it.
func _riding_barrel(_how: Dictionary) -> void:
	var middle := Vector3(0.03, 1.12, 0.02)
	_staves(middle + Vector3(-0.44, 0, 0), 0.88, 0.58, Vector3.RIGHT, 0.12, TIMBER, true)
	# A sack for a saddle, and a rope to hold on by.
	cloth(func(u: float, v: float) -> Vector4:
		var turn := lerpf(-1.25, 1.25, v)
		return Vector4(middle.x + lerpf(-0.23, 0.22, u) + 0.015 * sin(v * 9.0), middle.y + cos(turn) * 0.315, middle.z + sin(turn) * 0.33, 0.0), 5, 9, SACK)
	ring(ROPE, middle + Vector3(0.05, 0, 0), 0.328, 0.011, Vector3.RIGHT)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var foot := Vector3(x * 1.45 + off(0.1), 0, z * 1.1 + off(0.1))
			var top := foot + Vector3(x * rng.randf_range(0.03, 0.2), rng.randf_range(1.85, 2.15), z * rng.randf_range(0.03, 0.18))
			stick(foot + UP * -0.6, top, 0.075, 0.058, BARK, 8)
			var tied := foot.lerp(top, 0.86)
			rope(tied, middle + Vector3(x * 0.36, 0.1, z * 0.27), 0.014, 0.07)
			for k in 3:
				ring(ROPE, tied + UP * 0.03 * (k - 1), 0.072, 0.012, top - foot, 1.0, 4)
			solid((foot + top) / 2.0, Vector3(0.16, 2.0, 0.16))
	heap(STRAW, UP * -0.06, [Vector2(1.15, 0.0), Vector2(0.95, 0.12), Vector2(0.5, 0.17), Vector2(0.0, 0.15)] as Array[Vector2], 0.24, 20, Vector3(1.0, 1.0, 0.85))
	for i in 46:
		var turn := rng.randf() * TAU
		var away := rng.randf_range(0.3, 1.5)
		tuft(STRAW, Vector3(cos(turn) * away, 0.1 if away < 0.9 else 0.02, sin(turn) * away * 0.85), Vector3(cos(turn), 0.2, sin(turn)), 0.25, 5, 0.12)
	solid(middle, Vector3(0.95, 0.6, 0.6))


## Flails over a beam on two forked posts, "count" of them: a handle, a strap of eel skin, and what hits.
func _flails(how: Dictionary) -> void:
	var count: int = how.get("count", 5)
	var long := 0.34 * count + 0.55
	for x: float in [-1.0, 1.0]:
		var foot := Vector3(x * long * 0.46, 0, off(0.05))
		stick(foot + UP * -0.5, foot + Vector3(off(0.05), 1.5, 0), 0.06, 0.05, BARK, 7)
		for z: float in [-1.0, 1.0]:
			stick(foot + UP * 1.46, foot + Vector3(off(0.02), 1.72, z * 0.13), 0.036, 0.024, BARK, 6, 0.3)
		solid(foot + UP * 0.8, Vector3(0.14, 1.7, 0.16))
	stick(Vector3(-long * 0.56, 1.57, 0), Vector3(long * 0.57, 1.55, 0), 0.05, 0.04, BARK, 8)
	for i in count:
		var x := lerpf(-long * 0.36, long * 0.37, i / maxf(count - 1, 1.0)) + off(0.06)
		var side := 1.0 if i % 2 else -1.0
		var head := Vector3(x, 1.63, side * 0.05)
		# The handle hangs at the one side, what hits at the other.
		var foot := Vector3(x + off(0.05), rng.randf_range(0.24, 0.42), side * rng.randf_range(0.11, 0.17))
		pole(TIMBER, PackedVector3Array([foot, foot.lerp(head, 0.5) + off3(0.008), head + Vector3(0, -0.06, side * 0.03)]), [0.017, 0.018, 0.015], 6)
		var hits := Vector3(x + off(0.03), 1.52, -side * 0.085)
		tint(Color(0.2, 0.13, 0.08), func() -> void: pole(MATTE, PackedVector3Array([head + Vector3(0, -0.05, side * 0.03), Vector3(x, 1.645, 0), hits]), [0.009, 0.009], 4, false))
		pole(TIMBER, PackedVector3Array([hits, hits + Vector3(off(0.02), -0.62 + off(0.05), -side * 0.02)]), [0.024, 0.031], 7)
	solid(Vector3(0, 1.1, 0), Vector3(long * 0.8, 1.1, 0.3))


## Where three hens live, on legs, with a straw lid; and round it a rail as at the races, painted white, that a hen walks under. "round" metres (2.3): how far away that is.
func _hen_course(how: Dictionary) -> void:
	var half := Vector2(0.52, 0.42)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			stick(Vector3(x * half.x, -0.3, z * half.y), Vector3(x * half.x * 0.97, 1.02, z * half.y * 0.97), 0.035, 0.03, BARK, 6, 0.4)
	board(BOARDS, Vector3(-half.x - 0.05, 0.42, 0), Vector3(half.x + 0.05, 0.43, 0), half.y * 2.1, 0.03, Vector3.BACK)
	for k in 4:
		var y := 0.52 + 0.145 * k
		board(BOARDS, Vector3(-half.x, y, -half.y), Vector3(half.x, y + off(0.01), -half.y), 0.14, 0.02)
		for x: float in [-1.0, 1.0]:
			board(BOARDS, Vector3(x * half.x, y, -half.y), Vector3(x * half.x, y + off(0.01), half.y), 0.14, 0.02)
		for side: float in [-1.0, 1.0]:
			if k == 3:
				continue
			board(BOARDS, Vector3(side * half.x, y, half.y), Vector3(side * 0.15, y + off(0.008), half.y), 0.14, 0.02)
	board(BOARDS, Vector3(-half.x, 0.955, half.y), Vector3(half.x, 0.955, half.y), 0.15, 0.02)
	box(DARK, Vector3(0, 0.66, half.y - 0.06), Vector3(0.4, 0.5, 0.03))
	board(BOARDS, Vector3(0.02, 0.4, half.y + 0.02), Vector3(0.12, -0.03, half.y + 0.78), 0.19, 0.02, Vector3.RIGHT)
	for i in 4:
		var t := 0.2 + 0.2 * i
		box(TIMBER, Vector3(0.02 + 0.1 * t, 0.42 - 0.43 * t, half.y + 0.02 + 0.76 * t), Vector3(0.18, 0.018, 0.025), Basis(Vector3.RIGHT, 0.5))
	thatch(Vector2(0.75, 0.66), func(at: Vector2) -> float: return 1.42 - absf(at.y) * 0.62 + 0.025 * sin(at.x * 6.0), 0.15)
	solid(UP * 0.7, Vector3(1.12, 1.35, 0.9))
	# The course: an oval, as far as the paint went.
	var round: float = how.get("round", 2.3)
	var count := 15
	var tops := PackedVector3Array()
	for i in count + 1:
		var turn := TAU * (i % count) / count + 0.5
		tops.append(Vector3(cos(turn) * round * 1.22, 0.43 + 0.022 * sin(turn * 3.0), sin(turn) * round * 0.84) + Vector3(0.08 * sin(turn * 2.0 + 1.0), 0, 0.06 * cos(turn * 3.0)))
	var opens := 3
	for i in count:
		var foot := tops[i] * Vector3(1, 0, 1)
		tint(WHITEWASH, func() -> void: stick(foot + UP * -0.2, tops[i] + Vector3(off(0.02), 0.045, off(0.02)), 0.026, 0.021, MATTE, 6, 0.3), 0.07)
		if i == opens:
			continue
		if i == opens + 1:
			# Here the pot was empty.
			stick(tops[i], tops[i + 1], 0.02, 0.017, BARK, 6, 0.5)
		else:
			tint(WHITEWASH, func() -> void: stick(tops[i], tops[i + 1], 0.021, 0.018, MATTE, 6, 0.5), 0.07)


# -- Straw -----------------------------------------------------------------------------------

## A stack of straw, "wide" metres and "high", with a hat on: a cap of thatch that was laid on top, tied down with ropes with a stone at each end, and a knot of straw on its tip. It stands on stones, for the mice. "slice": so much of it was taken out, and one sees how.
func _hat_stack(how: Dictionary) -> void:
	var wide: float = how.get("wide", 3.0)
	var high: float = how.get("high", 3.4)
	var r := wide / 2.0
	for i in 9:
		var turn := TAU * i / 9.0 + off(0.2)
		lump(STONE, Vector3(cos(turn), 0, sin(turn)) * r * 0.82 + UP * 0.05, Vector3(0.42, 0.36, 0.34), 0.08, 0.02, Basis(UP, -turn))
	var lean := Vector3(off(0.16), 0, off(0.16))
	heap(STRAW, UP * 0.16, [Vector2(r * 0.5, 0.0), Vector2(r * 0.93, 0.02), Vector2(r * 0.99, high * 0.16), Vector2(r * 1.07, high * 0.34), Vector2(r * 1.05, high * 0.5), Vector2(r * 0.9, high * 0.62), Vector2(r * 0.4, high * 0.72)] as Array[Vector2], 0.1, 30, Vector3.ONE, 0.03)
	for i in ceili(wide * high * 20.0):
		var turn := rng.randf() * TAU
		var out := Vector3(cos(turn), 0, sin(turn))
		var t := rng.randf()
		tuft(STRAW, out * r * (0.96 + 0.1 * sin(t * 2.6)) + UP * (0.22 + high * 0.56 * t), out + UP * rng.randf_range(-0.9, -0.1), 0.17, 6, 0.09)
	# The hat, which sits a little askew.
	var brim := high * 0.575
	var askew := Transform3D(Basis.from_euler(Vector3(off(0.09), rng.randf() * TAU, 0.05 + off(0.07))), lean * 0.4 + UP * brim)
	var hat: Array[Vector2] = [Vector2(r * 0.86, 0.04), Vector2(r * 1.3, -0.1), Vector2(r * 1.31, 0.04), Vector2(r * 1.02, high * 0.13), Vector2(r * 0.68, high * 0.27), Vector2(r * 0.36, high * 0.39), Vector2(r * 0.13, high * 0.47), Vector2(0.0, high * 0.485)]
	var rows := []
	for one in hat:
		rows.append([askew * Vector3(0, one.y, 0), askew.basis.x * maxf(one.x, 0.01), askew.basis.z * maxf(one.x, 0.01) * 0.97])
	tint(Color(0.8, 0.74, 0.62), func() -> void: _loft(STRAW, rows, 26))
	for i in ceili(wide * 34.0):
		var turn := rng.randf() * TAU
		var out := askew.basis * Vector3(cos(turn), 0, sin(turn))
		tuft(STRAW, askew.origin + out * r * 1.27 + UP * (-0.05 + 0.04 * sin(turn)), out * 0.5 + UP * -1.0, 0.2, 6, 0.07)
		var t := rng.randf()
		tuft(STRAW, askew * (Vector3(cos(turn), 0, sin(turn)) * lerpf(r * 1.2, r * 0.2, t) + UP * lerpf(0.03, high * 0.44, t)), out * 0.8 + UP * -0.55, 0.16, 5, 0.06)
	var tip := askew * Vector3(0, high * 0.45, 0)
	_bound(tip, tip + askew.basis.y * 0.52 + off3(0.06), 0.075)
	for i in 5:
		var turn := TAU * i / 5.0 + off(0.25)
		var path := PackedVector3Array()
		for one: Vector2 in [hat[6], hat[5], hat[4], hat[3], hat[2]]:
			path.append(askew * (Vector3(cos(turn), 0, sin(turn)) * (one.x + 0.02) + UP * (one.y + 0.02)))
		pole(ROPE, path, [0.014, 0.014], 5, false)
		var end := path[-1]
		var hangs := end + Vector3(off(0.03), -rng.randf_range(0.25, 0.6), off(0.03))
		rope(end, hangs, 0.012)
		lump(STONE, hangs + UP * -0.07, Vector3(0.15, 0.2, 0.13), 0.05, 0.02, Basis(UP, turn))
	if how.get("slice", false):
		for i in 7:
			var turn := PI / 2.0 + off(0.7)
			lump(STRAW, Vector3(cos(turn) * r * 1.35, 0.12, sin(turn) * (r + 0.25 + rng.randf() * 0.5)), Vector3(0.6, 0.3, 0.44), 0.13, 0.07, Basis(UP, off(1.5)))
	for i in 40:
		var turn := rng.randf() * TAU
		var away := r * rng.randf_range(0.95, 1.6)
		tuft(STRAW, Vector3(cos(turn) * away, 0.03, sin(turn) * away), Vector3(cos(turn), 0.1, sin(turn)), 0.28, 5, 0.12)
	solid_round(UP * -0.1, wide * 1.02, high * 0.75)


## The wheel that twists a rope: a large one that somebody turns, three hooks that it drives by a belt, and before it a seat, so low that only a child of four can sit on it. What it has done so far goes to a post "long" metres away (5).
func _rope_wheel(how: Dictionary) -> void:
	var long: float = how.get("long", 5.0)
	for x: float in [-0.5, 0.52]:
		beam(Vector3(x, -0.3, -0.06), Vector3(x * 0.9, 1.62, -0.06), 0.1, 0.09)
		beam(Vector3(x * 1.15, 0.05, -0.52), Vector3(x * 1.1, 0.06, 0.4), 0.12, 0.1, UP)
		beam(Vector3(x * 0.97, 0.9, -0.08), Vector3(x * 1.12, 0.08, -0.48), 0.07, 0.06)
	beam(Vector3(-0.62, 1.56, -0.06), Vector3(0.62, 1.58, -0.06), 0.16, 0.08, Vector3.BACK)
	_wheel_at(Vector3(0, 0.84, 0.03), 0.56, 0.055, Basis(Vector3.BACK, rng.randf() * 3.0), 7, TIMBER)
	pole(IRON, PackedVector3Array([Vector3(0, 0.84, -0.12), Vector3(0, 0.84, 0.13), Vector3(0.14, 0.95, 0.14), Vector3(0.14, 0.95, 0.3)]), [0.016, 0.016], 6)
	pole(TIMBER, PackedVector3Array([Vector3(0.14, 0.95, 0.19), Vector3(0.14, 0.95, 0.32)]), [0.022, 0.022], 7)
	var far := Vector3(0.25, 0.86, -long)
	for i in 3:
		var x := -0.24 + 0.24 * i
		lathe(TIMBER, Vector3(x, 1.57, 0.0), [Vector2(0.05, 0.0), Vector2(0.03, 0.03), Vector2(0.05, 0.06), Vector2(0.0, 0.06)] as Array[Vector2], 9, Vector3.BACK)
		pole(IRON, PackedVector3Array([Vector3(x, 1.57, 0.03), Vector3(x, 1.57, -0.2), Vector3(x + 0.03, 1.54, -0.23), Vector3(x, 1.51, -0.2)]), [0.008, 0.008], 5)
		# Three strands, and where they meet they are one rope already.
		rope(Vector3(x, 1.52, -0.21), Vector3(0.09 + 0.02 * i, 1.1, -long * 0.52), 0.017, 0.14, STRAW)
	rope(Vector3(0.11, 1.1, -long * 0.52), far, 0.034, 0.1, STRAW)
	for side: float in [-1.0, 1.0]:
		rope(Vector3(side * 0.56, 0.9, 0.05), Vector3(side * 0.29, 1.6, 0.04), 0.007, 0.0)
	stick(far * Vector3(1, 0, 1) + UP * -0.5, far + UP * 0.22, 0.07, 0.06, BARK, 8)
	solid(far * Vector3(1, 0.5, 1), Vector3(0.16, 1.1, 0.16))
	# Her seat, with a cushion of plaited straw.
	for x: float in [-0.13, 0.13]:
		board(BOARDS, Vector3(x - 0.72, 0, 0.5), Vector3(x - 0.72, 0.2, 0.5), 0.24, 0.025, Vector3.BACK)
	board(BOARDS, Vector3(-0.92, 0.21, 0.5), Vector3(-0.52, 0.215, 0.5), 0.27, 0.028, Vector3.BACK)
	lathe(STRAW, Vector3(-0.72, 0.225, 0.5), [Vector2(0.14, 0.0), Vector2(0.155, 0.025), Vector2(0.12, 0.05), Vector2(0.0, 0.055)] as Array[Vector2], 12)
	for i in 26:
		tuft(STRAW, Vector3(off(0.9), 0.03, -rng.randf() * long * 0.6), Vector3(off(1.0), 0.12, off(1.0)), 0.3, 5, 0.12)
	solid(Vector3(0, 0.8, 0), Vector3(1.2, 1.7, 0.5))


## Horse collars of straw and leather on pegs in a wall, "count" of them: from that of a pony to one that a man can stand in.
func _wall_collars(how: Dictionary) -> void:
	var count: int = how.get("count", 5)
	var x := 0.0
	var sizes := []
	for i in count:
		sizes.append(lerpf(0.5, 1.12, i / maxf(count - 1, 1.0)) * rng.randf_range(0.95, 1.05))
	var long := 0.0
	for size: float in sizes:
		long += size * 0.62 + 0.14
	x = -long / 2.0
	for i in count:
		var size: float = sizes[i]
		x += size * 0.31 + 0.07
		var top := Vector3(x, 0.05 + off(0.05), 0.0)
		pole(TIMBER, PackedVector3Array([top + Vector3(0, 0, -0.06), top + Vector3(0, 0.035, 0.24)]), [0.02, 0.016], 6)
		var middle := top + Vector3(0, -size * 0.44, 0.0)
		for layer in 2:
			var path := PackedVector3Array()
			for k in 21:
				var turn := TAU * k / 20.0 + PI / 2.0
				# Narrow at the top, where the neck is, and wide below.
				var out := (0.155 + 0.05 * sin(turn - PI)) * size
				path.append(middle + Vector3(cos(turn) * out * 1.22 + off(0.002), sin(turn) * size * 0.39, 0.07 + 0.075 * size * layer))
			if layer == 0:
				pole(STRAW, path, [0.062 * size, 0.062 * size], 7, false)
			else:
				tint(Color(0.23, 0.12, 0.06), func() -> void: pole(MATTE, path, [0.043 * size, 0.043 * size], 7, false))
		for k in 5:
			var turn := -PI / 2.0 + (k - 2) * 0.5
			tuft(STRAW, middle + Vector3(cos(turn) * 0.19 * size, sin(turn) * size * 0.4, 0.09), Vector3(cos(turn), sin(turn) - 0.4, 0.4), 0.1, 4, 0.02)
		x += size * 0.31 + 0.07


## Hats of straw that dry on turnips, so that they know how large a head is: "count" of them, on what stands there; one turnip has none.
func _drying_hats(how: Dictionary) -> void:
	var count: int = how.get("count", 6)
	var x := 0.0
	var long := 0.44 * count
	var bare: int = how.get("bare", 2)
	board(BOARDS, Vector3(-long / 2.0 - 0.08, 0.5, 0), Vector3(long / 2.0 + 0.1, 0.53, 0.02), 0.34, 0.035, Vector3.BACK)
	for at: float in [-0.4, 0.42]:
		lump(STRAW, Vector3(at * long, 0.22, 0), Vector3(0.52, 0.52, 0.42), 0.14, 0.05, Basis(UP, off(0.3)))
	for i in count:
		x = -long / 2.0 + 0.44 * (i + 0.5) + off(0.05)
		var foot := Vector3(x, 0.55 + 0.03 * x / long, off(0.05))
		var size := rng.randf_range(0.085, 0.108)
		tint(Color(0.82, 0.77, 0.66), func() -> void: lathe(MATTE, foot, [Vector2(0.0, 0.0), Vector2(size * 0.6, 0.015), Vector2(size, size * 0.8), Vector2(size * 0.8, size * 1.5), Vector2(0.0, size * 1.75)] as Array[Vector2], 11))
		tint(Color(0.45, 0.2, 0.33), func() -> void: lathe(MATTE, foot + UP * size * 1.05, [Vector2(size * 1.005, 0.0), Vector2(size * 0.84, size * 0.5), Vector2(0.0, size * 0.74)] as Array[Vector2], 11))
		if i == bare:
			leaves(9, func() -> Array: return [foot + Vector3(off(0.05), size * 1.9, off(0.05)), Vector3(off(0.5), 1.0, off(0.5)).normalized()], 0.17)
			continue
		var brim := size * rng.randf_range(1.9, 2.5)
		var askew := (UP + off3(0.16)).normalized()
		tint(Color(1.0, 0.95, 0.8), func() -> void: lathe(STRAW, foot + UP * size * 0.95, [Vector2(size * 1.0, 0.012), Vector2(brim, -0.02), Vector2(brim, -0.008), Vector2(size * 1.12, 0.022), Vector2(size * 1.07, size * 0.75), Vector2(size * 0.8, size * 1.12), Vector2(0.0, size * 1.2)] as Array[Vector2], 15, askew))
		if i % 2 == 0:
			tint(Color(["#7c2f2a", "#3a4f6b", "#54613a"][i / 2 % 3]), func() -> void: ring(MATTE, foot + UP * size * 0.95 + askew * 0.035, size * 1.12, 0.012, askew, 1.0, 4))
	solid(UP * 0.35, Vector3(long + 0.2, 0.75, 0.4))


## Where the lime has come off a wall of bales: an uneven place of "wide" by "high" metres, in which one sees the straw, and two ropes round it.
func _bared_bales(how: Dictionary) -> void:
	var half := Vector2(how.get("wide", 1.3), how.get("high", 0.8)) / 2.0
	for row in 3:
		for k in 3:
			var at := Vector2((k - 1) * 0.7 + 0.28 * (row % 2), (row - 1) * 0.66) * half
			var size := Vector3(half.x * rng.randf_range(0.66, 0.86), half.y * rng.randf_range(0.66, 0.84), 0.09)
			if row != 1 and k == (2 if row == 0 else 0):
				size *= Vector3(0.6, 0.7, 1.0)
			lump(STRAW, Vector3(at.x, at.y, 0.005), size, 0.04, 0.022, Basis(Vector3.BACK, off(0.07)))
			tuft(STRAW, Vector3(at.x, at.y, 0.04), Vector3(off(0.8), -0.6, 1.0), 0.12, 9, 0.1)
	for x: float in [-0.3, 0.36]:
		pole(ROPE, PackedVector3Array([Vector3(x * half.x + off(0.02), -half.y * 0.9, 0.05), Vector3(x * half.x, 0, 0.068), Vector3(x * half.x + off(0.02), half.y * 0.9, 0.05)]), [0.009, 0.009], 4, false)


# -- Who had a farm --------------------------------------------------------------------------

## A plough, oiled and dry, as if it were needed tomorrow: a beam, two handles, the knife, the share and the board that turns the earth. Or one that "lies" on its side, where the horses were taken out of it (#579).
func _plough(how: Dictionary) -> void:
	var lies: bool = how.get("lies", false)
	# It stands on its sole, and its beam lies on a block.
	var nose := Vector3(0.03, 0.56, 1.45)
	var root := Vector3(0.0, 0.34, -0.3)
	pole(TIMBER, PackedVector3Array([root, Vector3(0.0, 0.58, 0.25), Vector3(0.02, 0.62, 0.85), nose]), [0.052, 0.058, 0.05, 0.04], 8)
	beam(Vector3(0, 0.06, -0.5), Vector3(0, 0.05, 0.36), 0.1, 0.08, UP)
	beam(Vector3(0.0, 0.06, -0.3), root + UP * 0.14, 0.09, 0.07)
	beam(Vector3(0, 0.06, 0.2), Vector3(0, 0.58, 0.28), 0.1, 0.05)
	for x: float in [-1.0, 1.0]:
		pole(TIMBER, PackedVector3Array([Vector3(x * 0.03, 0.1, -0.34), Vector3(x * 0.16, 0.55, -0.86), Vector3(x * 0.27, 0.88, -1.3), Vector3(x * 0.3, 0.9, -1.5)]), [0.034, 0.03, 0.024, 0.024], 7)
	stick(Vector3(-0.17, 0.56, -0.88), Vector3(0.17, 0.57, -0.88), 0.018, 0.018, TIMBER, 6, 0.0)
	# Its share, which the ground has polished.
	tint(Color(0.4, 0.38, 0.35), func() -> void: _loft(SHINY, [[Vector3(0.02, 0.05, 0.74), Vector3(0.008, 0, 0), Vector3(0, 0.008, 0)], [Vector3(0.05, 0.07, 0.5), Vector3(0.07, -0.015, 0), Vector3(0, 0.03, 0.01)], [Vector3(0.09, 0.11, 0.24), Vector3(0.13, -0.05, 0), Vector3(0.008, 0.035, 0)]], 8))
	# The board, which twists as it goes back.
	tint(Color(0.34, 0.3, 0.26), func() -> void:
		_loft(SHINY, [[Vector3(0.07, 0.13, 0.36), Vector3(0.02, 0.07, 0), Vector3(0.012, -0.004, 0)], [Vector3(0.12, 0.2, 0.08), Vector3(0.05, 0.14, 0), Vector3(0.012, -0.006, 0)], [Vector3(0.21, 0.25, -0.24), Vector3(0.12, 0.15, 0), Vector3(0.011, -0.01, 0)], [Vector3(0.33, 0.27, -0.5), Vector3(0.17, 0.1, 0), Vector3(0.007, -0.01, 0)]], 10))
	pole(IRON, PackedVector3Array([Vector3(0.02, 0.8, 0.62), Vector3(0.02, 0.4, 0.66), Vector3(0.02, 0.12, 0.74)]), [0.022, 0.02, 0.005], 5)
	box(IRON, Vector3(0.02, 0.63, 0.63), Vector3(0.14, 0.1, 0.09))
	pole(IRON, PackedVector3Array([nose, nose + Vector3(0, 0.02, 0.1)]), [0.03, 0.03], 7)
	ring(IRON, nose + Vector3(0.0, -0.02, 0.16), 0.055, 0.012, Vector3.RIGHT)
	if lies:
		_laid(Transform3D(Basis(Vector3.BACK, deg_to_rad(83.0)), Vector3(0.35, 0.2, 0)))
		solid(Vector3(-0.05, 0.25, 0.0), Vector3(0.95, 0.5, 2.7))
		return
	box(TIMBER, Vector3(0.03, 0.22, 1.3), Vector3(0.34, 0.5, 0.2), Basis(UP, 0.2))
	solid(Vector3(0, 0.35, 0.1), Vector3(0.45, 0.75, 2.6))


## Puts all that was made so far of this thing somewhere else, as [param there].
func _laid(there: Transform3D) -> void:
	for surface: HouseSkin.Surface in skin.surfaces.values():
		for i in surface.vertices.size():
			surface.vertices[i] = there * surface.vertices[i]
			surface.normals[i] = there.basis * surface.normals[i]
			var along := there.basis * Vector3(surface.tangents[i * 4], surface.tangents[i * 4 + 1], surface.tangents[i * 4 + 2])
			for k in 3:
				surface.tangents[i * 4 + k] = along[k]


## Of old oak, from some other house, and much wider than the door behind it ("wide", 2.1): hollow in the middle from the feet of people who don't live here.
func _oak_threshold(how: Dictionary) -> void:
	var wide: float = how.get("wide", 2.1)
	var count := 13
	var rows := []
	for i in count:
		var t := i / (count - 1.0)
		var worn := 0.045 * exp(-pow((t - 0.47) / 0.2, 2.0))
		var end := 0.93 if i in [0, count - 1] else 1.0
		# Its corners were round before it came here.
		rows.append([Vector3((t - 0.5) * wide, 0.045 - worn * 0.5, 0.012 * sin(t * 5.0)), Vector3(0, 0, 0.245 * end), UP * (0.1 - worn * 0.5) * end])
	_old_oak(TIMBER, rows)
	for x: float in [-0.43, 0.44]:
		# Where its posts stood.
		box(DARK, Vector3(x * wide, 0.141, -0.06), Vector3(0.13, 0.012, 0.1))
	solid(Vector3(0, 0.02, 0), Vector3(wide, 0.17, 0.47))


## As _loft(), with four corners that are a little round: [param rows] of [middle, half its depth, half its height].
func _old_oak(name: String, rows: Array) -> void:
	var on := skin.surface(name)
	var own := skin.piece()
	var tile: float = HouseSkin.TILES.get(name.get_file(), 1.0)
	var around: Array[Vector2] = [Vector2(-1, -1), Vector2(-1, 0.72), Vector2(-0.86, 1), Vector2(0, 1), Vector2(0.86, 1), Vector2(1, 0.72), Vector2(1, -1)]
	var sides: Array[PackedInt32Array] = []
	for i in rows.size():
		var row := PackedInt32Array()
		var gone := 0.0
		for k in around.size():
			var at: Vector3 = rows[i][0] + rows[i][1] * around[k].x + rows[i][2] * around[k].y
			if k > 0:
				gone += at.distance_to(rows[i][0] + rows[i][1] * around[k - 1].x + rows[i][2] * around[k - 1].y)
			var before := around[maxi(k - 1, 0)]
			var after := around[mini(k + 1, around.size() - 1)]
			var way: Vector3 = rows[i][1] * (after.x - before.x) + rows[i][2] * (after.y - before.y)
			var slopes: Vector3 = (rows[mini(i + 1, rows.size() - 1)][0] + rows[mini(i + 1, rows.size() - 1)][2]) - (rows[maxi(i - 1, 0)][0] + rows[maxi(i - 1, 0)][2])
			var normal := way.cross(slopes).normalized()
			if normal.dot(rows[i][1] * around[k].x + rows[i][2] * around[k].y * 2.0) < 0.0:
				normal = -normal
			row.append(on.add(at, normal, slopes.normalized(), Vector2(at.x, gone) / tile, 0.0, own))
		sides.append(row)
	for i in rows.size() - 1:
		for k in around.size() - 1:
			skin._two(on, [sides[i][k], sides[i][k + 1], sides[i + 1][k + 1], sides[i + 1][k]], on.normals[sides[i][k]] + on.normals[sides[i + 1][k + 1]])
	for i: int in [0, rows.size() - 1]:
		var way := Vector3.LEFT if i == 0 else Vector3.RIGHT
		for k in range(1, around.size() - 1):
			skin._three(on, sides[i][0], sides[i][k], sides[i][k + 1], way)


## A key on a nail, as long as a hand, that fits nothing here.
func _wall_key(_how: Dictionary) -> void:
	pole(IRON, PackedVector3Array([Vector3(0, 0.1, -0.05), Vector3(0, 0.11, 0.05)]), [0.007, 0.006], 5)
	var askew := Basis(Vector3.BACK, 0.07)
	ring(IRON, askew * Vector3(0, 0.055, 0.03), 0.042, 0.009, Vector3.BACK, 1.0, 5)
	pole(IRON, PackedVector3Array([askew * Vector3(0, 0.014, 0.03), askew * Vector3(0, -0.185, 0.03)]), [0.01, 0.009], 6)
	lump(IRON, askew * Vector3(0, 0.005, 0.03), Vector3(0.032, 0.022, 0.026), 0.008, 0.0)
	box(IRON, askew * Vector3(0.026, -0.15, 0.03), Vector3(0.045, 0.02, 0.009), askew)
	box(IRON, askew * Vector3(0.022, -0.176, 0.03), Vector3(0.036, 0.018, 0.009), askew)
	# It has hung here long enough to have drawn itself on the clay.
	tint(RUST, func() -> void: box(MATTE, Vector3(-0.012, -0.12, 0.002), Vector3(0.02, 0.24, 0.004), askew), 0.0)


# -- The threshing floor ---------------------------------------------------------------------

## Chaff, as the wind from the sea left it: a drift "long" metres, high where it came to rest and thin where it came from (the front).
func _chaff(how: Dictionary) -> void:
	var long: float = how.get("long", 2.6)
	var high: float = how.get("high", 0.3)
	tint(CHAFF, func() -> void: heap(MATTE, UP * -0.05, [Vector2(long / 2.0, 0.0), Vector2(long * 0.4, high * 0.3), Vector2(long * 0.24, high * 0.78), Vector2(long * 0.1, high), Vector2(0.0, high * 1.03)] as Array[Vector2], 0.34, 24, Vector3(1.0, 1.0, 0.52), 0.22), 0.05)
	for i in ceili(long * 42.0):
		var turn := rng.randf() * TAU
		var t := sqrt(rng.randf()) * 1.3
		var at := Vector3(cos(turn) * long * 0.5 * t, 0, sin(turn) * long * 0.27 * t)
		at.y = maxf(high * (1.0 - t) * 0.8, 0.012)
		tuft(STRAW, at, Vector3(off(1.0), rng.randf() * 0.5, -0.4 + off(0.8)), rng.randf_range(0.07, 0.24), 4, 0.1)


## Sheaves that lie open on a floor to be threshed, their ears to the middle, in two rows that were neat this morning: "long" metres, "tied": those that wait on a heap at the end.
func _thresh_rows(how: Dictionary) -> void:
	var long: float = how.get("long", 3.4)
	for side: float in [-1.0, 1.0]:
		var x := -long / 2.0
		while x < long / 2.0:
			var wide := rng.randf_range(0.24, 0.4)
			if rng.randf() < 0.86:
				var foot := Vector3(x + off(0.1), 0.07, side * (1.02 + off(0.12)))
				var top := Vector3(x + off(0.18), 0.085, side * (0.1 + off(0.09)))
				lump(STRAW, (foot + top) / 2.0, Vector3(wide * 1.15, 0.15, foot.distance_to(top)), 0.07, 0.035, Basis.looking_at((top - foot) * Vector3(1, 0, 1)))
				for k in 3:
					tint(Color(1.0, 0.86, 0.6), func() -> void: tuft(STRAW, top + Vector3(off(0.12), 0.0, 0), Vector3(off(0.4), 0.12, -side), 0.22, 7, 0.07))
					tuft(STRAW, foot + Vector3(off(0.12), 0, 0), Vector3(off(0.4), 0.05, side), 0.2, 6, 0.07)
			x += wide
	for i in int(how.get("tied", 7)):
		var y := 0.15 + 0.24 * (i / 4)
		var z := -0.5 + 0.33 * (i % 4) + 0.15 * (i / 4) + off(0.05)
		_bound(Vector3(long / 2.0 + 0.5 + off(0.06), y, z), Vector3(long / 2.0 + 1.5 + off(0.08), y + off(0.05), z + off(0.1)), 0.13)
	covers = Rect2(-long / 2.0 - 0.3, -1.3, long + 1.9, 2.6)


## A sheet between two poles, from behind which one throws the corn up, so that the wind takes what is light; patched, and full of wind. And under it what fell straight down.
func _winnow_sheet(how: Dictionary) -> void:
	var wide: float = how.get("wide", 3.0)
	var high: float = how.get("high", 1.9)
	var tops: Array[Vector3] = []
	for x: float in [-1.0, 1.0]:
		var foot := Vector3(x * wide / 2.0, 0, off(0.05))
		var top := foot + Vector3(x * rng.randf_range(0.04, 0.16), high + rng.randf_range(0.1, 0.3), off(0.1))
		stick(foot + UP * -0.5, top, 0.05, 0.036, BARK, 7)
		solid((foot + top) / 2.0, Vector3(0.12, high, 0.12))
		tops.append(foot.lerp(top, 0.88))
		# A stay, as it pulls.
		var peg := foot + Vector3(x * 0.55, 0.0, -1.05)
		rope(tops[-1], peg, 0.01, 0.02)
		stick(peg + UP * -0.2, peg + UP * 0.12, 0.022, 0.02, TIMBER, 5, 0.0)
	var place := func(u: float, v: float) -> Vector4:
		var top := tops[0].lerp(tops[1], u) + UP * -0.11 * sin(u * PI)
		var low := Vector3(lerpf(-0.94, 0.92, u) * wide / 2.0, 0.28 + 0.13 * sin(u * 4.0 + 0.6), 0.1)
		var at := top.lerp(low, v)
		# The wind comes from the front.
		at.z -= 0.46 * sin(u * PI) * sin(v * PI * 0.85) + 0.02 * sin(u * 21.0 + v * 5.0)
		return Vector4(at.x, at.y, at.z, 0.09 * sin(u * PI) * sin(v * PI))
	cloth(place, 15, 11, Color(0.71, 0.65, 0.5))
	for one: Array in [[0.24, 0.55, 0.13, Color(0.5, 0.42, 0.3)], [0.66, 0.3, 0.1, Color(0.42, 0.46, 0.44)]]:
		cloth(func(u: float, v: float) -> Vector4:
			var at: Vector4 = place.call(float(one[0]) + (u - 0.5) * float(one[2]), float(one[1]) + (v - 0.5) * 0.19)
			return Vector4(at.x, at.y, at.z + 0.012, at.w), 3, 3, one[3])
	tint(EARS, func() -> void: heap(MATTE, Vector3(0.2, -0.03, 0.75), [Vector2(0.72, 0.0), Vector2(0.5, 0.14), Vector2(0.24, 0.28), Vector2(0.0, 0.34)] as Array[Vector2], 0.13, 20), 0.04)
	# The fan that it is thrown with, as wide as a man can hold, lies on the corn.
	var fan := Basis(Vector3.RIGHT, 0.5) * Basis(UP, 0.4)
	for i in 7:
		var t := (i - 3) / 3.0
		stick(Vector3(-0.35, 0.16, 0.78) + fan * Vector3(t * 0.4, 0.06 * t * t, -0.26 + 0.1 * t * t), Vector3(-0.35, 0.16, 0.78) + fan * Vector3(t * 0.43, 0.09 * t * t, 0.27), 0.026, 0.022, WICKER, 5, 0.3)
	ring(WICKER, Vector3(-0.35, 0.2, 0.78), 0.43, 0.018, fan * UP, 1.0, 5)
