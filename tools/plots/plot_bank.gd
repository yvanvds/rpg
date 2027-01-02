extends "res://tools/plots/plot_clock.gd"
## What those have who live at the far end of the Row of Goldthorpe and at its brook (#579; docs/design/plots.md, "The far end of the Row"): who ploughs, who picks stones, who gleans, who catches rats, and who has the last farm.

const WARM_HEAP := "res://scripts/world/warm_heap.gd"
const WHEAT := Color(0.93, 0.76, 0.42)


# -- Who ploughs ------------------------------------------------------------------------------

## A stable for a team, open at the front: a back and two ends limed white, and between them stalls in which each stands beside the next, under slates. "names": who stands where, from the left; of each the stall is as
## wide as she is. Nobody who stands in it can be seen from her name: they are out.
func _team_stable(how: Dictionary) -> void:
	var names: Array = how.get("names", ["", "", "", "", "", ""])
	var deep := BOX.y / 2.0 + 0.15
	var ends := PackedFloat32Array([0.0])
	for i in names.size():
		ends.append(ends[-1] + rng.randf_range(1.84, 2.34))
	var long := ends[-1]
	for i in ends.size():
		ends[i] -= long / 2.0
	var left := ends[0] - BOX_WALL
	var right := ends[-1] + BOX_WALL
	var front := deep + BOX_WALL / 2.0
	var ridge := BOX_EAVES + (deep + BOX_WALL) * BOX_RISES
	for i in names.size():
		_wall(Vector2(ends[i] - 0.06, -front), Vector2(ends[i + 1] + 0.06, -front), -BOX_FOOT, BOX_EAVES + 0.03)
	solid(Vector3(0, BOX_EAVES / 2.0, -front), Vector3(long + 2.0 * BOX_WALL, BOX_EAVES + 1.2, BOX_WALL))
	for side: float in [-1.0, 1.0]:
		var x := (left if side < 0.0 else right) - side * BOX_WALL / 2.0
		_wall(Vector2(x, -deep - BOX_WALL), Vector2(x, deep + BOX_WALL), -BOX_FOOT, BOX_EAVES)
		solid(Vector3(x, BOX_EAVES / 2.0, 0), Vector3(BOX_WALL, BOX_EAVES + 1.2, (deep + BOX_WALL) * 2.0))
		for face: float in [-1.0, 1.0]:
			var on := x + face * BOX_WALL * 0.46
			skin.face(LIME, PackedVector3Array([Vector3(on, BOX_EAVES - 0.04, -deep - BOX_WALL), Vector3(on, BOX_EAVES - 0.04, deep + BOX_WALL), Vector3(on, ridge - 0.02, 0)]), Vector3(face, 0, 0), Vector3.BACK, Vector3.ZERO, HouseSkin.SEEN)
	_stable_roof(left, right, deep + BOX_WALL, ridge)
	for z: float in [-1.0, 1.0]:
		solid(Vector3((left + right) / 2.0, (BOX_EAVES + ridge) / 2.0 + 0.15, z * (deep + 0.3) / 2.0), Vector3(right - left + 0.5, 0.14, (deep + 0.8) * sqrt(1.0 + BOX_RISES * BOX_RISES)), Basis(Vector3.RIGHT, z * atan(BOX_RISES)))
	# What carries the roof at the front: posts on stones, and arms up to a beam in two lengths.
	var joint := ends[3] if ends.size() > 4 else ends[-1]
	beam(Vector3(left + 0.1, BOX_EAVES - 0.16, front), Vector3(joint + 0.3, BOX_EAVES - 0.14, front), 0.2, 0.2, UP)
	if joint < ends[-1]:
		beam(Vector3(joint + 0.3, BOX_EAVES - 0.15, front + 0.015), Vector3(right - 0.1, BOX_EAVES - 0.16, front), 0.21, 0.19, UP)
	for i in range(1, ends.size() - 1):
		var x := ends[i] + off(0.03)
		var foot := Vector3(x + off(0.03), 0.12, front + off(0.03))
		lump(CUT_STONE, Vector3(foot.x, -0.14, foot.z), Vector3(rng.randf_range(0.36, 0.44), 0.56, 0.38), 0.05, 0.015, Basis(UP, off(0.25)))
		beam(foot, Vector3(x, BOX_EAVES - 0.24, front), 0.18, 0.17)
		solid(Vector3(x, BOX_EAVES / 2.0, front), Vector3(0.2, BOX_EAVES, 0.2))
		for side: float in [-1.0, 1.0]:
			var far := rng.randf_range(0.5, 0.64)
			beam(Vector3(x + side * 0.06, BOX_EAVES - 0.2 - far, front), Vector3(x + side * far, BOX_EAVES - 0.24, front), 0.1, 0.1)
	for i in names.size():
		_stall(ends[i], ends[i + 1], deep, str(names[i]), i == names.size() - 1)
	_quoins(left, right, deep + BOX_WALL)
	lantern_hangs(Vector3((ends[2] if ends.size() > 2 else 0.0) + 0.36, 2.16, front - 0.14), 0.62)


## One stall, from the middle of what parts it from the one before to that from the next: cobbles and straw, a manger and hay at the back, boards on its right that end where she could kick them, and a pole from there.
func _stall(from: float, to: float, deep: float, named: String, is_last: bool) -> void:
	var middle := (from + to) / 2.0
	tint(Color(0.3, 0.25, 0.18), func() -> void: box(MATTE, Vector3(middle, -0.3, 0.2), Vector3(to - from, 0.6, deep * 2.0 + 0.5)))
	solid(Vector3(middle, -0.3, 0.2), Vector3(to - from, 0.6, deep * 2.0 + 0.5))
	for i in 9:
		lump(STONE, Vector3(from + (to - from) * (i + 0.5) / 9.0, -0.02, deep + 0.36 + off(0.03)), Vector3(rng.randf_range(0.19, 0.25), 0.22, rng.randf_range(0.2, 0.3)), 0.06, 0.02, Basis(UP, off(0.2)))
	heap(STRAW, Vector3(middle + off(0.1), -0.03, -0.2 + off(0.3)), [Vector2(0.98, 0.0), Vector2(0.86, 0.06), Vector2(0.6, rng.randf_range(0.07, 0.15)), Vector2(0.0, 0.08)] as Array[Vector2], 0.2, 16, Vector3(0.95, 1.0, 1.7), off(0.1))
	for i in 9:
		tuft(STRAW, Vector3(middle + off(0.85), 0.02, deep * 0.5 + off(1.4)), Vector3(off(1.0), 0.15, off(1.0)), 0.3, 6, 0.12)
	# The manger, its edge gnawed down in the middle.
	var wall := -deep + 0.27
	for x: float in [from + 0.1, to - 0.1]:
		box(BOARDS, Vector3(x, 0.84, wall), Vector3(0.045, 0.3, 0.5))
		beam(Vector3(x, 0.0, wall + 0.18), Vector3(x, 0.74, wall + 0.18), 0.09, 0.08)
	box(BOARDS, Vector3(middle, 0.74, wall), Vector3(to - from - 0.2, 0.045, 0.5))
	beam(Vector3(from + 0.06, 0.99, wall + 0.25), Vector3(middle, 0.955, wall + 0.25), 0.1, 0.06, UP)
	beam(Vector3(middle, 0.955, wall + 0.25), Vector3(to - 0.06, 0.985, wall + 0.25), 0.1, 0.06, UP)
	box(BOARDS, Vector3(middle, 0.85, wall + 0.25), Vector3(to - from - 0.2, 0.2, 0.04))
	solid(Vector3(middle, 0.5, wall), Vector3(to - from - 0.1, 1.0, 0.56))
	heap(HAY, Vector3(middle + off(0.3), 0.76, wall), [Vector2(0.34, 0.0), Vector2(0.3, 0.1), Vector2(0.16, rng.randf_range(0.18, 0.34)), Vector2(0.0, rng.randf_range(0.24, 0.42))] as Array[Vector2], 0.3, 11, Vector3(1.5, 1, 0.66))
	if not is_last:
		var ends_at := rng.randf_range(0.15, 0.7)
		beam(Vector3(to, -0.3, ends_at), Vector3(to + off(0.03), rng.randf_range(1.5, 1.72), ends_at), 0.15, 0.14)
		var y := 0.04
		while y < 1.35:
			var wide := rng.randf_range(0.2, 0.3)
			board(BOARDS, Vector3(to + off(0.008), y + wide / 2.0, -deep), Vector3(to + off(0.008), y + wide / 2.0 + off(0.012), ends_at), wide - 0.01, 0.045, UP)
			y += wide
		beam(Vector3(to, y + 0.42, -deep), Vector3(to, y + 0.05, ends_at), 0.1, 0.09, UP)
		solid(Vector3(to, 0.75, (ends_at - deep) / 2.0), Vector3(0.1, 1.5, ends_at + deep))
		# The pole hangs on a chain from the post at the front, so that it gives way when somebody leans on it.
		var hangs := Vector3(to + off(0.02), rng.randf_range(0.82, 1.0), deep - 0.1)
		stick(Vector3(to, 1.02 + off(0.06), ends_at), hangs, 0.055, 0.048, TIMBER, 8, 0.8)
		for k in 8:
			ring(IRON, hangs + UP * (0.06 + 0.055 * k) + Vector3(0, 0, 0.012 * k), 0.026, 0.006, Vector3.BACK if k % 2 else Vector3.RIGHT)
		solid((Vector3(to, 1.0, ends_at) + hangs) / 2.0, Vector3(0.11, 0.14, deep - ends_at))
	if not named.is_empty():
		var wide := maxf(0.72, HandWords.width_of(named, "neat", 0.115) + 0.14)
		var tilt := Basis(Vector3.BACK, off(0.018))
		var at := Vector3(middle + off(0.1), BOX_EAVES - 0.17 + off(0.01), deep + BOX_WALL / 2.0 + 0.125)
		box(BOARDS, at, Vector3(wide, 0.2, 0.026), tilt, 0, 0.0, true)
		say(named, Transform3D(tilt, at + Vector3(0, 0, 0.0145)), Vector2(wide - 0.02, 0.2), 0.105, "neat", "paint", Color(0.3, 0.05, 0.04))


## A lantern on a chain so [param long], its foot at [param at].
func lantern_hangs(at: Vector3, long: float) -> void:
	lantern(at)
	pole(IRON, PackedVector3Array([at + UP * 0.4, at + UP * (0.4 + long)]), [0.008, 0.008], 4)


## A pond where somebody heavy once stood: the print of one hoof, with what is not hollow under it coming in from the heel. "wide" (3.6).
func _hoof_pond(how: Dictionary) -> void:
	var wide: float = how.get("wide", 3.6)
	_pond({"wide": wide, "deep": wide * 1.06})
	var heel := wide * 0.53
	var rings := []
	for i in 7:
		var t := i / 6.0
		var half := lerpf(wide * 0.235, 0.05, pow(t, 0.85))
		rings.append([Vector3(off(0.05), lerpf(0.02, -0.03, t), lerpf(heel + 0.32, -heel * 0.22, t)), Vector3(half, 0, 0), Vector3(0, lerpf(0.13, 0.075, t), 0)])
	_loft(SOIL, rings, 14)
	for i in 9:
		tuft(DRY, Vector3(off(wide * 0.16), 0.1, heel * rng.randf_range(0.45, 1.05)), Vector3(off(0.5), 1.0, off(0.5)), rng.randf_range(0.16, 0.34), 6, 0.06)


## What rises from what is warmer than the air: over "wide" and "deep" metres, from something "high" in the middle, so "much" in the morning, and so much "always".
func _steam(how: Dictionary) -> void:
	moves.append({"script": WARM_HEAP, "at": Transform3D.IDENTITY, "parts": [], "set": {"size": Vector2(how.get("wide", 2.2), how.get("deep", 1.7)), "high": float(how.get("high", 0.5)), "most": float(how.get("much", 1.0)),
			"always": float(how.get("always", 0.0)), "wisps": int(how.get("wisps", 18))}})


## Turnips, pulled and thrown down, and those that were washed are paler: "wide" metres of them, "washed".
func _turnips(how: Dictionary) -> void:
	var wide: float = how.get("wide", 1.3)
	var color := Color(0.78, 0.7, 0.62) if how.get("washed", false) else Color(0.5, 0.4, 0.31)
	tint(color.darkened(0.6), func() -> void: heap(MATTE, UP * -0.04, [Vector2(wide * 0.44, 0.0), Vector2(wide * 0.33, wide * 0.13), Vector2(wide * 0.15, wide * 0.24), Vector2(0.0, wide * 0.27)] as Array[Vector2], 0.15, 12))
	for i in ceili(wide * 52.0):
		var t := sqrt(rng.randf()) * (1.0 if i % 8 else 1.25)
		var turn := rng.randf() * TAU
		var size := rng.randf_range(0.05, 0.082)
		var at := Vector3(cos(turn) * t * wide * 0.45, maxf(wide * 0.27 * (1.0 - t * t), 0.0) + size * 0.55, sin(turn) * t * wide * 0.45)
		var up := (off3(1.0) + UP * 0.4).normalized()
		tint(color, func() -> void: lathe(MATTE, at - up * size * 0.5, [Vector2(0.0, -size * 1.1), Vector2(size * 0.16, -size * 0.55), Vector2(size * 0.72, -size * 0.1), Vector2(size, size * 0.42)] as Array[Vector2], 8, up))
		tint(Color(0.38, 0.14, 0.24), func() -> void: lathe(MATTE, at - up * size * 0.5, [Vector2(size, size * 0.42), Vector2(size * 0.84, size * 0.92), Vector2(size * 0.3, size * 1.16), Vector2(0.0, size * 1.14)] as Array[Vector2], 8, up))
	solid(UP * wide * 0.1, Vector3(wide * 0.7, wide * 0.24, wide * 0.7))


# -- Who picks stones -------------------------------------------------------------------------

## Stones from the fields, as they came up before the plough: "wide" (2.6) metres of them, thrown on one heap by who was as tall as they were.
func _field_stones(how: Dictionary) -> void:
	var wide: float = how.get("wide", 2.6)
	var high := wide * 0.27
	tint(Color(0.2, 0.17, 0.13), func() -> void: heap(MATTE, UP * -0.12, [Vector2(wide * 0.45, 0.0), Vector2(wide * 0.3, high * 0.6), Vector2(wide * 0.1, high * 0.98), Vector2(0.0, high)] as Array[Vector2], 0.2, 14, Vector3(1, 1, 0.8)))
	for i in ceili(wide * 42.0):
		var t := sqrt(rng.randf()) * (1.0 if i % 9 else rng.randf_range(1.1, 1.45))
		var turn := rng.randf() * TAU
		var size := rng.randf_range(0.1, 0.27) * (1.25 - 0.35 * minf(t, 1.0))
		lump(STONE, Vector3(cos(turn) * t * wide * 0.47, maxf(high * (1.0 - t * t) * 1.02, 0.0) + size * 0.12, sin(turn) * t * wide * 0.38), Vector3(size * rng.randf_range(1.0, 1.5), size * rng.randf_range(0.6, 0.9), size), size * 0.3, size * 0.1, Basis.from_euler(off3(0.7)))
	solid(UP * high * 0.3, Vector3(wide * 0.62, high, wide * 0.5))
	solid(UP * high * 0.12, Vector3(wide * 0.9, high * 0.5, wide * 0.72))


## A cart for children, made of a cradle: one end still has its hood. One wheel comes from a barrow, and the other is the end of a cask.
func _cradle_cart(_how: Dictionary) -> void:
	var tilt := Basis.from_euler(Vector3(0.1, 0, -0.045))
	var put := func(at: Vector3) -> Vector3: return Vector3(0, 0.34, 0) + tilt * at
	var half := Vector2(0.27, 0.48)
	board(BOARDS, put.call(Vector3(0, 0.0, -half.y)), put.call(Vector3(0, 0.0, half.y)), half.x * 2.0, 0.022, Vector3.RIGHT)
	for x: float in [-1.0, 1.0]:
		for k in 2:
			board(PAINT, put.call(Vector3(x * (half.x + 0.025 * k), 0.08 + 0.145 * k, -half.y)), put.call(Vector3(x * (half.x + 0.025 * k), 0.08 + 0.145 * k, half.y)), 0.14, 0.018, UP)
	for z: float in [-1.0, 1.0]:
		for k in 2 if z > 0.0 else 4:
			board(PAINT, put.call(Vector3(-half.x - 0.02, 0.08 + 0.145 * k, z * half.y)), put.call(Vector3(half.x + 0.02, 0.08 + 0.145 * k, z * half.y)), 0.14, 0.018, UP)
		# What it was rocked on.
		var path := PackedVector3Array()
		for i in 7:
			var x := lerpf(-0.44, 0.44, i / 6.0)
			path.append(put.call(Vector3(x, -0.09 + 0.3 * x * x, z * (half.y - 0.1))))
		pole(TIMBER, path, [0.022, 0.026, 0.028, 0.026, 0.022], 6)
	# Its hood: three boards bent round, and one is gone.
	for i: int in [0, 1, 3]:
		var a := PI * (i + 0.08) / 4.0
		var b := PI * (i + 0.92) / 4.0
		var from := Vector3(cos(a) * 0.3, 0.33 + sin(a) * 0.23, 0)
		var to := Vector3(cos(b) * 0.3, 0.33 + sin(b) * 0.23, 0)
		board(PAINT, put.call((from + to) / 2.0 + Vector3(0, 0, -half.y)), put.call((from + to) / 2.0 + Vector3(0, 0, -0.06 + off(0.02))), from.distance_to(to), 0.016, (tilt * (to - from)).normalized())
	pole(TIMBER, PackedVector3Array([put.call(Vector3(-0.42, -0.12, 0.05)), put.call(Vector3(0.42, -0.12, 0.05))]), [0.022, 0.022], 7)
	_wheel_at(put.call(Vector3(0.39, -0.12, 0.05)), 0.27, 0.05, tilt * Basis(UP, PI / 2.0), 7)
	pole(TIMBER, PackedVector3Array([put.call(Vector3(-0.42, -0.1, 0.05)), put.call(Vector3(-0.37, -0.1, 0.05))]), [0.215, 0.215], 16)
	# What it is pulled by, and who sits in it has a sack.
	var reins := PackedVector3Array()
	for i in 9:
		var t := i / 8.0
		reins.append(Vector3(0.16 * sin(t * 7.0) * t, lerpf(0.33, 0.015, minf(t * 2.2, 1.0)), 0.47 + 1.05 * t))
	pole(ROPE, reins, [0.011, 0.011], 5)
	stick(reins[-1] + Vector3(-0.17, 0.015, 0.03), reins[-1] + Vector3(0.18, 0.015, -0.02), 0.016, 0.013)
	tint(Color(0.5, 0.42, 0.3), func() -> void: lump(MATTE, put.call(Vector3(0.02, 0.07, 0.05)), Vector3(0.44, 0.13, 0.62), 0.06, 0.03, tilt))
	solid(put.call(Vector3(0, 0.1, 0)), Vector3(0.62, 0.5, 1.0), tilt)


## Where a crow sits who has a name: a dead branch in the ground, with a board, a tin for what was over, and what he was paid with, or has paid with. "name"; "gifts": how many.
func _crow_perch(how: Dictionary) -> void:
	var top := Vector3(0.06, 1.62, -0.05)
	pole(BARK, PackedVector3Array([UP * -0.5, Vector3(0.03, 0.5, 0.02), Vector3(-0.02, 1.05, -0.03), top]), [0.06, 0.05, 0.043, 0.03], 8)
	var arms := [[Vector3(-0.01, 1.0, -0.02), Vector3(-0.34, 1.22, 0.1), Vector3(-0.62, 1.27, 0.15)], [top - UP * 0.1, Vector3(0.3, 1.74, -0.1), Vector3(0.47, 1.98, -0.06)], [Vector3(0.01, 0.8, 0.0), Vector3(0.22, 0.95, 0.12), Vector3(0.3, 1.16, 0.2)]]
	for arm: Array in arms:
		pole(BARK, PackedVector3Array(arm), [0.032, 0.024, 0.012], 6)
	board(BOARDS, Vector3(-0.27, 0.66, 0.065), Vector3(0.27, 0.69, 0.065), 0.17, 0.02, UP, true)
	say(how.get("name", ""), Transform3D(Basis(Vector3.BACK, 0.055), Vector3(0, 0.675, 0.0765)), Vector2(0.52, 0.16), how.get("letters", 0.085), "child", "paint")
	# His white on the board, and a tin nailed to the end of an arm.
	tint(Color(0.82, 0.81, 0.76), func() -> void:
		for i in 6:
			box(MATTE, Vector3(off(0.2), 0.735 - 0.03 * absf(off(1.0)), 0.0785), Vector3(0.011, rng.randf_range(0.03, 0.09), 0.001)))
	var tin := Vector3(-0.56, 1.285, 0.145)
	tint(Color(0.45, 0.43, 0.4), func() -> void: lathe(SHINY, tin, [Vector2(0.0, 0.0), Vector2(0.055, 0.0), Vector2(0.066, 0.045), Vector2(0.061, 0.045), Vector2(0.05, 0.008), Vector2(0.0, 0.008)] as Array[Vector2], 12))
	for i: int in int(how.get("gifts", 6)):
		var arm: Array = arms[i % 3]
		var at: Vector3 = (arm[1] as Vector3).lerp(arm[2], 0.1 + 0.28 * (i / 3.0))
		var down := rng.randf_range(0.1, 0.27)
		rope(at, at + Vector3(0, -down, 0), 0.004, 0.0, "plot/rope_thin")
		var hangs := at + Vector3(0, -down - 0.03, 0)
		match i % 5:
			0: ring(BRASS, hangs, 0.026, 0.006, Vector3.BACK)
			1: tint(Color(0.66, 0.52, 0.24), func() -> void: _disc(SHINY, hangs, 0.022, Vector3(0.3, 0, 1).normalized()))
			2: tint(Color(0.55, 0.53, 0.5), func() -> void: pole(SHINY, PackedVector3Array([hangs + UP * 0.03, hangs - UP * 0.06, hangs - UP * 0.1]), [0.005, 0.006, 0.019], 7))
			3: tint(GLASS, func() -> void: lump(SHINY, hangs, Vector3(0.035, 0.05, 0.02), 0.01, 0.004))
			4: pole(IRON, PackedVector3Array([hangs + UP * 0.03, hangs - UP * 0.05]), [0.006, 0.004], 5)
	solid_round(Vector3.ZERO, 0.14, 1.6)


## A gate that stands alone, and shut: of the fence there is nothing but this. "wide" (1.3).
func _lone_gate(how: Dictionary) -> void:
	var wide: float = how.get("wide", 1.3)
	for side: float in [-1.0, 1.0]:
		stick(Vector3(side * wide / 2.0, -0.5, 0), Vector3(side * (wide / 2.0 + 0.05 + off(0.05)), rng.randf_range(1.05, 1.34), off(0.07)), 0.07, 0.058, BARK, 9)
		solid_round(Vector3(side * wide / 2.0, 0, 0), 0.15, 1.1)
	var tilt := Basis(Vector3.BACK, -0.045)
	var put := func(at: Vector3) -> Vector3: return tilt * at + Vector3(0, 0.0, 0.075)
	for i in 6:
		if i == 4:
			continue
		var x := lerpf(-wide / 2.0 + 0.07, wide / 2.0 - 0.09, i / 5.0)
		board(BOARDS if i % 3 else PAINT, put.call(Vector3(x, 0.14 + off(0.03), 0)), put.call(Vector3(x + off(0.012), rng.randf_range(0.82, 1.0), 0)), rng.randf_range(0.13, 0.18), 0.02, Vector3.RIGHT)
	for y: float in [0.3, 0.74]:
		board(BOARDS, put.call(Vector3(-wide / 2.0, y, -0.022)), put.call(Vector3(wide / 2.0 - 0.04, y + off(0.02), -0.022)), 0.09, 0.022)
	ring(ROPE, Vector3(wide / 2.0, 0.84, 0.03), 0.09, 0.012, Vector3(0.1, 1, 0).normalized())
	for y: float in [0.34, 0.76]:
		ring(ROPE, Vector3(-wide / 2.0, y, 0.03), 0.095, 0.011, UP)
	solid(Vector3(0, 0.55, 0.07), Vector3(wide, 0.9, 0.06))


## For two ducks: half a cask on its side with a hole in it, on two stones, and a board to it.
func _duck_house(_how: Dictionary) -> void:
	for z: float in [-0.27, 0.25]:
		lump(STONE, Vector3(off(0.04), 0.02, z), Vector3(0.52, 0.26, 0.2), 0.06, 0.02, Basis(UP, off(0.2)))
	_staves(Vector3(0, 0.42, -0.44), 0.86, 0.62, Vector3.BACK, 0.1, TIMBER, true)
	tint(SOOT, func() -> void: _disc(MATTE, Vector3(-0.03, 0.37, 0.386), 0.14, Vector3.BACK))
	board(BOARDS, Vector3(-0.02, 0.24, 0.42), Vector3(0.1, -0.03, 1.12), 0.2, 0.02, Vector3.RIGHT)
	for i in 4:
		var t := 0.18 + 0.2 * i
		box(TIMBER, Vector3(-0.02 + 0.12 * t, 0.255 - 0.27 * t, 0.42 + 0.7 * t), Vector3(0.18, 0.016, 0.022), Basis(Vector3.RIGHT, 0.37))
	for i in 6:
		tuft(STRAW, Vector3(off(0.12), 0.27, 0.4 + 0.05 * i), Vector3(off(0.6), -0.3, 1.0), 0.18, 6, 0.05)
	solid(Vector3(0, 0.36, 0), Vector3(0.66, 0.8, 0.95))


# -- Who gleans -------------------------------------------------------------------------------

## Ears that were picked up one by one, in bundles that hang by their stalks from a pole between two forks, "long" (2.3) metres of it: the thick ones are from where the reapers let something fall. "count" (7).
func _ear_bundles(how: Dictionary) -> void:
	var long: float = how.get("long", 2.3)
	var count: int = how.get("count", 7)
	var high: float = how.get("high", 1.72)
	var tops := []
	for side: float in [-1.0, 1.0]:
		var top := Vector3(side * long / 2.0, high + side * 0.05, off(0.05))
		stick(Vector3(top.x + off(0.09), -0.5, off(0.09)), top, 0.05, 0.037, BARK, 8)
		for way: float in [-1.0, 1.0]:
			stick(top - UP * 0.04, top + Vector3(off(0.03), 0.15, way * 0.1), 0.026, 0.018, BARK, 6)
		solid_round(Vector3(top.x, 0, 0), 0.12, high)
		tops.append(top + UP * 0.035)
	var middle: Vector3 = (tops[0] as Vector3).lerp(tops[1], 0.5) - UP * 0.055
	pole(BARK, PackedVector3Array([(tops[0] as Vector3) + Vector3(-0.22, 0.02, 0), middle, (tops[1] as Vector3) + Vector3(0.3, 0.03, 0)]), [0.03, 0.027, 0.02], 7)
	for i in count:
		var t := (i + 0.5 + off(0.3)) / count
		var on: Vector3 = (tops[0] as Vector3).lerp(tops[1], t) - UP * 0.055 * 4.0 * t * (1.0 - t)
		var thick := rng.randf_range(0.022, 0.05)
		var down := rng.randf_range(0.46, 0.64)
		var foot := on + Vector3(off(0.02), -0.05, 0)
		var ears := on + Vector3(off(0.05), -0.05 - down, off(0.05))
		ring("plot/rope_thin", on, 0.036, 0.006, Vector3.RIGHT)
		pole(STRAW, PackedVector3Array([foot + UP * 0.1, foot, foot.lerp(ears, 0.5), ears]), [thick * 1.5, thick * 0.7, thick * 1.1, thick * 1.7], 8)
		ring("plot/rope_thin", foot, thick * 0.8, 0.007, UP)
		tint(WHEAT, func() -> void:
			for k in ceili(thick * 420.0):
				var out := Vector3(off(1.0), 0, off(1.0)) * thick * 1.9
				var from := ears + out * 0.7 + UP * off(0.07)
				lathe(STRAW, from, [Vector2(0.004, 0.0), Vector2(0.011, 0.025), Vector2(0.01, 0.07), Vector2(0.0, 0.11)] as Array[Vector2], 5, (Vector3.DOWN + out * 3.0 + off3(0.12)).normalized()))
		for k in 3:
			tuft(STRAW, ears + off3(thick), Vector3(off(0.35), -1.0, off(0.35)), 0.2, 6, thick)


## Two stones that grind by hand, on a block: the upper has a stick in it that one turns it by, and what comes out falls on a cloth.
func _hand_mill(_how: Dictionary) -> void:
	pole(BARK, PackedVector3Array([UP * -0.2, UP * 0.05, UP * 0.44]), [0.33, 0.29, 0.27], 13, true, TIMBER)
	tint(Color(0.8, 0.76, 0.64), func() -> void: _disc(MATTE, UP * 0.448, 0.36, UP))
	var turn := rng.randf() * TAU
	for part: Array in [[0.45, 0.245, 0.1], [0.56, 0.225, 0.095]]:
		var wide: float = part[1]
		lathe(STONE, UP * part[0], [Vector2(0.0, 0.0), Vector2(wide * 0.96, 0.0), Vector2(wide, 0.02), Vector2(wide * 0.98, part[2] - 0.015), Vector2(wide * 0.9, part[2]), Vector2(0.05, part[2] - 0.012), Vector2(0.0, part[2] - 0.05)] as Array[Vector2], 18)
	tint(Color(0.9, 0.84, 0.7), func() -> void:
		ring(MATTE, UP * 0.452, 0.262, 0.018, UP)
		ring(MATTE, UP * 0.556, 0.222, 0.007, UP)
		heap(MATTE, Vector3(cos(turn + 1.0) * 0.29, 0.448, sin(turn + 1.0) * 0.29), [Vector2(0.075, 0.0), Vector2(0.03, 0.028), Vector2(0.0, 0.034)] as Array[Vector2], 0.2, 10))
	var handle := Vector3(cos(turn), 0, sin(turn)) * 0.17 + UP * 0.64
	stick(handle, handle + Vector3(0.012, 0.22, 0.0), 0.016, 0.019, TIMBER, 7, 0.3)
	for i in 8:
		tuft(STRAW, Vector3(off(0.5), 0.02, off(0.5)), Vector3(off(1.0), 0.1, off(1.0)), 0.13, 5, 0.08)
	solid_round(Vector3.ZERO, 0.6, 0.66)


## Three legs, and a cushion with the hollow of a cat in it, and her hair.
func _cat_stool(_how: Dictionary) -> void:
	var high := 0.4
	for i in 3:
		var turn := TAU * i / 3.0 + 0.5
		stick(Vector3(cos(turn) * 0.19, -0.04, sin(turn) * 0.19), Vector3(cos(turn) * 0.1, high, sin(turn) * 0.1), 0.021, 0.024, TIMBER, 7, 0.4)
	pole(TIMBER, PackedVector3Array([UP * high, UP * (high + 0.04)]), [0.185, 0.18], 15)
	var on := UP * (high + 0.04)
	tint(Color(0.47, 0.24, 0.17), func() -> void: lathe(MATTE, on, [Vector2(0.0, 0.0), Vector2(0.17, 0.0), Vector2(0.196, 0.03), Vector2(0.175, 0.062), Vector2(0.13, 0.058), Vector2(0.07, 0.036), Vector2(0.0, 0.03)] as Array[Vector2], 18))
	tint(Color(0.14, 0.12, 0.11), func() -> void:
		for i in 7:
			var turn := rng.randf() * TAU
			tuft(MATTE, on + Vector3(cos(turn) * 0.09, 0.044, sin(turn) * 0.09), Vector3(-sin(turn), 0.1, cos(turn)), 0.07, 5, 0.03))
	solid_round(Vector3.ZERO, 0.38, high + 0.08)


# -- Who catches rats -------------------------------------------------------------------------

## A line with tails, in tens, because that is how they are counted: "tens" (4) of them and "over" (3). At each ten hangs a tag.
func _tail_line(how: Dictionary) -> void:
	var tens: int = how.get("tens", 4)
	var over: int = how.get("over", 3)
	var long := 0.62 * (tens + 1) + 0.3
	var high := 1.5
	for side: float in [-1.0, 1.0]:
		stick(Vector3(side * (long / 2.0 + 0.1 + off(0.05)), -0.45, off(0.05)), Vector3(side * long / 2.0, high + 0.1, 0), 0.036, 0.029, BARK, 7)
		solid_round(Vector3(side * long / 2.0, 0, 0), 0.1, high)
	var from := Vector3(-long / 2.0, high, 0)
	var to := Vector3(long / 2.0, high + 0.03, 0)
	rope(from, to, 0.007, 0.1, "plot/rope_thin")
	var at := func(t: float) -> Vector3: return from.lerp(to, t) - UP * 0.4 * t * (1.0 - t)
	for group in tens + 1:
		var count := 10 if group < tens else over
		var first := (0.34 + 0.62 * group + off(0.05)) / long
		for i in count:
			var t := first + (0.031 * i + off(0.008)) / long
			var top: Vector3 = at.call(t)
			var down := rng.randf_range(0.17, 0.27)
			var bent := Vector3(off(0.035), 0, off(0.03))
			tint([Color(0.42, 0.28, 0.25), Color(0.34, 0.25, 0.23), Color(0.5, 0.35, 0.31)][i % 3], func() -> void:
				pole(MATTE, PackedVector3Array([top + UP * 0.022, top - UP * down * 0.4 + bent * 0.5, top - UP * down * 0.8 + bent, top - UP * down + bent * 1.7]), [0.0085, 0.0065, 0.004, 0.0015], 5))
		if count == 10:
			var tag: Vector3 = (at.call(first + 0.34 / long) as Vector3) - UP * 0.1
			rope(tag + UP * 0.1, tag, 0.004, 0.0, "plot/rope_thin")
			box(BOARDS, tag - UP * 0.04, Vector3(0.075, 0.09, 0.008), Basis(UP, off(0.5)))
	tint(Color(0.5, 0.42, 0.3), func() -> void: lump(MATTE, Vector3(long / 2.0 - 0.35, 0.11, 0.12), Vector3(0.44, 0.3, 0.34), 0.11, 0.05, Basis(UP, 0.4)))


## Traps of every sort, on a board and beside it: he mends them, and has never set one. "count" (6).
func _traps(how: Dictionary) -> void:
	var count: int = how.get("count", 6)
	for x: float in [-0.68, 0.7]:
		lump(STONE, Vector3(x, 0.12, off(0.04)), Vector3(0.36, 0.56, 0.42), 0.07, 0.025, Basis(UP, off(0.2)))
	board(BOARDS, Vector3(-1.05, 0.42, 0.0), Vector3(1.04, 0.435, 0.02), 0.5, 0.045, Vector3.BACK)
	solid(Vector3(0, 0.22, 0), Vector3(2.1, 0.46, 0.5))
	for i in count:
		var is_up := i < 4
		var at := Vector3(-0.8 + 0.5 * i + off(0.04), 0.458, off(0.06)) if is_up else Vector3(-0.5 + 0.9 * (i - 4) + off(0.1), 0.0, 0.55 + off(0.1))
		var turned := Basis(UP, off(0.5))
		match i % 3:
			0: _cage(at, turned)
			1: _jaws(at, turned)
			2: _box_trap(at, turned)
	# What he mends them with.
	pole(IRON, PackedVector3Array([Vector3(0.93, 0.468, 0.16), Vector3(0.86, 0.47, 0.02)]), [0.009, 0.012], 5)
	ring(IRON, Vector3(0.96, 0.466, -0.12), 0.05, 0.007, UP)


## Of wire bent round, with a hole at one end that is smaller than it was.
func _cage(at: Vector3, turned: Basis) -> void:
	var put := func(there: Vector3) -> Vector3: return at + turned * there
	for i in 7:
		var z := lerpf(-0.17, 0.17, i / 6.0)
		var path := PackedVector3Array()
		for k in 9:
			var a := PI * k / 8.0
			path.append(put.call(Vector3(cos(a) * 0.1, 0.01 + sin(a) * 0.13, z)))
		pole(IRON, path, [0.0036, 0.0036], 4)
	for k in 7:
		var a := PI * k / 6.0
		pole(IRON, PackedVector3Array([put.call(Vector3(cos(a) * 0.1, 0.01 + sin(a) * 0.13, -0.17)), put.call(Vector3(cos(a) * 0.1, 0.01 + sin(a) * 0.13, 0.17))]), [0.003, 0.003], 4)
	box(BOARDS, put.call(Vector3(0, 0.008, 0)), Vector3(0.22, 0.016, 0.37), turned)
	box(BOARDS, put.call(Vector3(0, 0.07, -0.175)), Vector3(0.19, 0.13, 0.012), turned)


## Two half rings with teeth, flat on the ground, with a plate between.
func _jaws(at: Vector3, turned: Basis) -> void:
	var put := func(there: Vector3) -> Vector3: return at + turned * there
	for side: float in [-1.0, 1.0]:
		var path := PackedVector3Array()
		for k in 9:
			var a := PI * k / 8.0
			path.append(put.call(Vector3(cos(a) * 0.13, 0.018, side * (0.012 + sin(a) * 0.11))))
			if k > 0 and k < 8:
				pole(IRON, PackedVector3Array([path[-1], path[-1] + UP * 0.032]), [0.006, 0.001], 4)
		pole(IRON, path, [0.008, 0.008], 5)
	beam(put.call(Vector3(-0.21, 0.01, 0)), put.call(Vector3(0.21, 0.01, 0)), 0.026, 0.01, UP, IRON)
	_disc(IRON, put.call(Vector3(0, 0.024, 0)), 0.045, UP)


## A box with a door that falls, and a stick that holds it up.
func _box_trap(at: Vector3, turned: Basis) -> void:
	var put := func(there: Vector3) -> Vector3: return at + turned * there
	for x: float in [-1.0, 1.0]:
		box(BOARDS, put.call(Vector3(x * 0.075, 0.075, 0)), Vector3(0.014, 0.15, 0.34), turned)
		box(TIMBER, put.call(Vector3(x * 0.075, 0.15, 0.165)), Vector3(0.018, 0.3, 0.018), turned)
	box(BOARDS, put.call(Vector3(0, 0.157, -0.02)), Vector3(0.17, 0.014, 0.3), turned)
	box(DARK, put.call(Vector3(0, 0.07, 0.0)), Vector3(0.13, 0.13, 0.3), turned)
	box(BOARDS, put.call(Vector3(0, 0.215, 0.165)), Vector3(0.134, 0.14, 0.01), turned)


## The end of a pipe of clay that goes into the ground, in a collar of stones: who puts his ear to it hears nothing, and who puts his hand in it is told not to. "wide" (0.3).
func _drainpipe(how: Dictionary) -> void:
	var wide: float = how.get("wide", 0.3)
	var half := wide / 2.0
	var way := Vector3(0, 0.3, 1).normalized()
	var mouth := Vector3(0, half * 0.9, 0.3)
	tint(CLAY, func() -> void: lathe(MATTE, mouth - way * 1.0, [Vector2(half, 0.0), Vector2(half, 0.86), Vector2(half * 1.16, 0.87), Vector2(half * 1.18, 1.0), Vector2(half * 0.94, 1.0), Vector2(half * 0.9, 0.9), Vector2(half * 0.82, 0.6)] as Array[Vector2], 16, way))
	tint(SOOT, func() -> void: _disc(MATTE, mouth - way * 0.3, half * 0.88, way))
	for i in 9:
		var turn := lerpf(-0.35, PI + 0.35, i / 8.0)
		lump(STONE, Vector3(cos(turn) * (half + 0.13), half * 0.8 + sin(turn) * (half + 0.09), 0.1 + off(0.05)), Vector3(rng.randf_range(0.2, 0.28), rng.randf_range(0.15, 0.2), 0.3), 0.06, 0.022, Basis(Vector3.BACK, turn + PI / 2.0 + off(0.2)))
	heap(SOIL, Vector3(0, -0.06, -0.35), [Vector2(0.75, 0.0), Vector2(0.58, half * 1.3), Vector2(0.3, wide * 1.15), Vector2(0.0, wide * 1.25)] as Array[Vector2], 0.2, 16, Vector3(1.0, 1.0, 0.72))
	for i in 9:
		tuft(DRY, Vector3(off(0.6), half * 1.2, -0.35 + off(0.3)), Vector3(off(0.6), 1.0, off(0.6)), rng.randf_range(0.14, 0.28), 6, 0.06)
	solid(Vector3(0, wide * 0.4, -0.2), Vector3(wide + 0.5, wide * 1.4, 0.75))


# -- Who has the last farm --------------------------------------------------------------------

## Cans for the milk of who has no cow, on a plank before the wall: each has the "names" of a family on a tag of tin. It is called for, or brought.
func _named_cans(how: Dictionary) -> void:
	var names: Array = how.get("names", [])
	var apart := 0.47
	var long := apart * names.size() + 0.1
	for x: float in [-0.36, 0.05, 0.38]:
		lump(STONE, Vector3(x * long, 0.03, off(0.03)), Vector3(0.3, 0.5, 0.36), 0.06, 0.02, Basis(UP, off(0.2)))
	board(BOARDS, Vector3(-long / 2.0, 0.3, 0), Vector3(long / 2.0, 0.315, 0.02), 0.44, 0.05, Vector3.BACK)
	solid(Vector3(0, 0.15, 0), Vector3(long, 0.36, 0.46))
	for i in names.size():
		var foot := Vector3((i + 0.5 - names.size() / 2.0) * apart + off(0.03), 0.335, off(0.05))
		_churn({"foot": foot})
		var tilt := Basis.from_euler(Vector3(-0.08, off(0.14), off(0.05)))
		var at := foot + Vector3(0, 0.27, 0.19)
		var wide := maxf(0.25, HandWords.width_of(str(names[i]), "neat", 0.045) + 0.05)
		tint(Color(0.68, 0.64, 0.52), func() -> void: box(MATTE, at, Vector3(wide, 0.085, 0.006), tilt))
		say(str(names[i]), Transform3D(tilt, at + tilt * Vector3(0, 0, 0.0045)), Vector2(wide - 0.01, 0.08), 0.045, "neat", "paint")
		rope(at + tilt * Vector3(-wide * 0.4, 0.035, 0), foot + Vector3(-0.1, 0.45, 0.02), 0.004, 0.0, "plot/rope_thin")
		rope(at + tilt * Vector3(wide * 0.4, 0.035, 0), foot + Vector3(0.1, 0.45, 0.02), 0.004, 0.0, "plot/rope_thin")


## A cart with a "number" on a plate at each side, from when the farms had one.
func _numbered_cart(how: Dictionary) -> void:
	_cart(how)
	var tilt := Basis(Vector3.RIGHT, 0.16)
	for x: float in [-1.0, 1.0]:
		var turned := tilt * Basis(UP, x * PI / 2.0)
		var at := UP * 0.72 + tilt * Vector3(x * 0.723, 0.29, 0.62)
		tint(Color(0.74, 0.68, 0.52), func() -> void: box(MATTE, at, Vector3(0.34, 0.4, 0.02), turned, -1, 0.0, true))
		say(how.get("number", "5"), Transform3D(turned, at + turned * Vector3(0, 0, 0.0115)), Vector2(0.32, 0.38), 0.205, "neat", "paint", Color(0.3, 0.05, 0.04))


## What is left of apples when they are pressed, in the cloths that they were pressed in, and a basket of those that wait.
func _pomace(_how: Dictionary) -> void:
	for k in 3:
		tint(Color(0.47, 0.33, 0.18), func() -> void: lump(MATTE, Vector3(off(0.05), 0.07 + 0.13 * k, off(0.05)), Vector3(0.66 - 0.03 * k, 0.14, 0.62), 0.05, 0.03, Basis(UP, off(0.3))))
	tint(Color(0.36, 0.2, 0.08), func() -> void: heap(MATTE, Vector3(0.66, -0.03, 0.12), [Vector2(0.4, 0.0), Vector2(0.28, 0.1), Vector2(0.1, 0.17), Vector2(0.0, 0.18)] as Array[Vector2], 0.3, 12))
	_balls(Vector3(0.05, 0.03, 0.62), 0.24, 9, Vector3(0.075, 0.07, 0.075), APPLE)
	solid(UP * 0.22, Vector3(0.66, 0.46, 0.62))
