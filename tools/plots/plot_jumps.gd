extends "res://tools/plots/plot_brook.gd"
## What stands in the way on the race track of Goldthorpe (#506; docs/design/plots.md, "The race track"). Each lies across the course, its front (+Z) towards who comes, whose right is +X, and is "wide" metres. What is solid of it is low enough
## for a jump at a run, or for a step, and leaves a way past it where that is meant to be.

const TWIG := Color(0.33, 0.215, 0.125)
## What a bank on the course is covered with: turf as green as what is round it, and sand where it is bare.
const SOD := "plot/sod"
const COURSE_SAND := "plot/sand"
const HAND := Color(0.1, 0.07, 0.05)


## A flag at each end, to run between: a white one on the left and a red one on the right.
func _jump_flags(left: Vector3, right: Vector3) -> void:
	for i in 2:
		var foot := left if i == 0 else right
		var high := rng.randf_range(1.75, 2.1)
		var top := foot + Vector3(off(0.07), high, off(0.07))
		stick(foot - UP * 0.5, top, 0.03, 0.022, TIMBER, 7, 0.6)
		solid_round(foot, 0.09, high)
		var out := Vector3(0.8 if i == 1 else -0.8, 0, off(0.5)).normalized()
		cloth(func(u: float, v: float) -> Vector4:
			var at := top + out * u * 0.44 + UP * (-0.04 - v * 0.3 * (1.0 - 0.55 * u) - 0.1 * u * u) + Vector3(0, 0, 0.05 * sin(u * 7.0) * u)
			return Vector4(at.x, at.y, at.z, 0.16 * u), 7, 3, SIGNAL if i == 1 else PALE)


## A fence of birch twigs in a frame, which a horse brushes through with its belly. It is lower on the left, where the Hall's horse jumps, and nobody at the Hall knows how that comes.
func _jump_brush(how: Dictionary) -> void:
	var half := float(how.get("wide", 9.4)) / 2.0
	var high := func(x: float) -> float: return lerpf(0.5, 0.84, smoothstep(-0.55, 0.12, x / half)) + 0.03 * sin(x * 2.7)
	var x := -half
	while x < half - 0.05:
		var long := minf(rng.randf_range(1.1, 1.7), half - x)
		if half - x - long < 0.6:
			long = half - x
		var up: float = high.call(x + long / 2.0)
		dark(Vector3(x + long / 2.0, up * 0.36, 0), Vector3(long + 0.05, up * 0.78, 0.3), Basis(Vector3.BACK, off(0.02)), TWIG.darkened(0.25))
		solid(Vector3(x + long / 2.0, up * 0.3, 0), Vector3(long, up * 0.75, 0.34))
		x += long
	for i in 620:
		var at := Vector3(rng.randf_range(-half, half), 0.05, off(0.17))
		var up: float = high.call(at.x) * rng.randf_range(0.78, 1.1)
		var leans := Vector3(off(0.16), up, at.z * 0.9 + off(0.05) - 0.05)
		tint(TWIG.lightened(rng.randf() * 0.25), func() -> void: pole(MATTE, PackedVector3Array([at, at + leans * 0.6 + off3(0.02), at + leans]), [0.011, 0.003], 3, false))
	leaves(900, func() -> Array:
		var at := Vector3(rng.randf_range(-half, half), 0, (rng.randi() % 2 * 2 - 1) * rng.randf_range(0.1, 0.19))
		return [at + UP * (high.call(at.x) as float) * sqrt(rng.randf()), Vector3(off(0.4), 0.5, at.z * 6.0).normalized()], 0.12, LEAVES, 0.14)
	# What holds it, and what a horse sees the foot of it by.
	for side: float in [-1.0, 1.0]:
		x = -half - 0.1
		while x < half - 0.3:
			var end := minf(x + rng.randf_range(2.3, 3.7), half + 0.1)
			stick(Vector3(x, 0.3 + off(0.02), side * 0.21), Vector3(end, 0.3 + off(0.02), side * 0.21), 0.05, 0.042, PAINT if side > 0.0 else BARK, 7, 0.8)
			x = end - 0.12
	x = -half
	while x < half + 0.1:
		for side: float in [-1.0, 1.0]:
			stick(Vector3(x, -0.4, side * 0.24), Vector3(x + off(0.03), 0.42, side * 0.225), 0.035, 0.03, BARK, 6)
		x += rng.randf_range(1.5, 2.2)
	_jump_flags(Vector3(-half - 0.2, 0, 0.1), Vector3(half + 0.2, 0, -0.05))


## Three rows of cart shafts that no cart wanted, on crossed feet and painted in stripes, as far from each other as they came. Each lies as the ground does there ("spans"), so that one only lifts one's feet.
func _jump_shafts(how: Dictionary) -> void:
	var half := float(how.get("wide", 9.4)) / 2.0
	for row: Vector3 in [Vector3(2.35, 0.14, 0.035), Vector3(0.3, 0.19, -0.05), Vector3(-2.75, 0.165, 0.02)]:
		var put := func(x: float, up: float) -> Vector3: return Vector3(x, up + (under.call(Vector2(x, row.x + x * row.z)) as float), row.x + x * row.z)
		var x := -half + off(0.15)
		while x < half - 0.4:
			var end := minf(x + rng.randf_range(2.3, 3.4), half)
			if half - end < 0.9:
				end = half
			var bow := rng.randf_range(-0.05, 0.05)
			var stripes := roundi((end - x) / rng.randf_range(0.34, 0.5))
			var left: Vector3 = put.call(x, row.y)
			var right: Vector3 = put.call(end, row.y)
			for i in stripes:
				var a := float(i) / stripes
				var b := float(i + 1) / stripes
				var from := left.lerp(right, a)
				var to := left.lerp(right, b)
				tint(SIGNAL if i % 2 == 0 else PALE, func() -> void:
					pole(MATTE, PackedVector3Array([from + Vector3(0, 0, bow * sin(PI * a)), to + Vector3(0, 0, bow * sin(PI * b))]), [lerpf(0.056, 0.04, a), lerpf(0.056, 0.04, b)], 8, i in [0, stripes - 1]), 0.09)
			for foot: float in [x + 0.24 + off(0.1), end - 0.3 + off(0.1)]:
				for turn: float in [-1.0, 1.0]:
					var at: Vector3 = put.call(foot + turn * 0.025, 0.0)
					board(BOARDS, at + Vector3(0, -0.08, -0.25 * turn), at + Vector3(0, row.y + 0.09, 0.15 * turn), 0.075, 0.03, Vector3.RIGHT)
			var along := (right - left).normalized()
			var turned := Basis(along, along.cross(Vector3.FORWARD).normalized(), Vector3.ZERO)
			turned.z = turned.x.cross(turned.y)
			solid((left + right) / 2.0 - turned.y * 0.1, Vector3(left.distance_to(right), 0.24, 0.12), turned)
			x = end + 0.05
	_jump_flags(Vector3(-half - 0.25, 0, 0.4), Vector3(half + 0.2, 0, -0.1))


## An oak that fell over the course from the inside. Somebody began to saw it, and was called to dinner. "wide": how far it reaches; beyond its thin end one can go round it.
func _jump_oak(how: Dictionary) -> void:
	var half := float(how.get("wide", 7.4)) / 2.0
	var path := PackedVector3Array()
	var radii := []
	for i in 9:
		var t := i / 8.0
		var thick := lerpf(0.34, 0.13, pow(t, 0.8)) * (1.0 + off(0.05))
		path.append(Vector3(lerpf(-half, half, t), thick * 0.84, 0.34 * sin(t * 4.2) - 0.16 + off(0.03)))
		radii.append(thick)
	pole(BARK, path, radii, 14, true, TIMBER)
	for i in 8:
		var a := path[i]
		var b := path[i + 1]
		var thick: float = (radii[i] + radii[i + 1]) / 2.0
		solid((a + b) / 2.0 - UP * 0.03, Vector3(a.distance_to(b) + 0.05, thick * 1.85, thick * 1.5), Basis(UP, -atan2(b.z - a.z, b.x - a.x)))
	# What it stood on came up with it.
	var foot := Vector3(-half - 0.12, 0.3, path[0].z)
	lump(SOIL, foot, Vector3(0.5, 1.35, 1.5), 0.24, 0.09, Basis(Vector3.BACK, 0.12))
	heap(SOIL, foot - UP * 0.34, [Vector2(1.05, 0.0), Vector2(0.75, 0.1), Vector2(0.3, 0.2), Vector2(0.0, 0.22)] as Array[Vector2], 0.3, 15, Vector3(0.7, 1.0, 1.1))
	solid(foot, Vector3(0.5, 1.3, 1.3))
	for i in 17:
		var turn := TAU * i / 17.0 + off(0.2)
		var out := Vector3(-0.35 + off(0.25), sin(turn), cos(turn)).normalized()
		if out.y < -0.45:
			continue
		var long := rng.randf_range(0.3, 0.75)
		var from := foot + out * Vector3(0.1, 0.5, 0.55)
		pole(BARK, PackedVector3Array([from, from + out * long * 0.5 + off3(0.06), from + out * long + off3(0.14) - UP * 0.06]), [rng.randf_range(0.035, 0.07), 0.012], 6)
	# Where boughs were, and those that lie behind it with last week's leaves.
	for one: Vector2 in [Vector2(0.3, 0.06), Vector2(0.52, 0.08)]:
		var from := path[roundi(one.x * 8.0)]
		stick(from, from + Vector3(0.1 + off(0.1), 0.38 * (1.0 - one.x), -0.34), one.y, one.y * 0.8, BARK, 8)
	var tips := PackedVector3Array()
	for one: Array in [[5, Vector3(0.9, 0.2, -1.5)], [6, Vector3(1.0, 0.3, 0.55)], [7, Vector3(0.5, 0.25, -1.1)], [8, Vector3(0.55, 0.22, -0.3)], [8, Vector3(0.42, 0.14, 0.5)]]:
		var from := path[one[0]]
		var to: Vector3 = from + one[1]
		stick(from, to, 0.055, 0.02, BARK, 6, 2.0)
		for k in 4:
			var at := from.lerp(to, 0.45 + 0.18 * k)
			var tip := at + Vector3(off(0.4), rng.randf_range(0.0, 0.25), off(0.45))
			stick(at, tip, 0.013, 0.006, BARK, 4, 2.0)
			tips.append_array([at, tip])
	leaves(520, func() -> Array:
		var i := rng.randi() % (tips.size() / 2) * 2
		var at := tips[i].lerp(tips[i + 1], rng.randf_range(0.2, 1.1)) + off3(0.09)
		return [Vector3(at.x, maxf(at.y, 0.04), at.z), (off3(1.0) + UP * 0.6).normalized()], 0.13, LEAVES + "_beech", 0.1)
	# The saw is still in it, and so is what came out.
	var at := path[2] + Vector3(0.16, 0.2, 0)
	box(IRON, at, Vector3(0.006, 0.15, 1.5), Basis.from_euler(Vector3(0.05, 0.04, 0.03)), -1, 0.0, true)
	for side: float in [-1.0, 1.0]:
		stick(at + Vector3(0, -0.06 + 0.04 * side, 0.73 * side), at + Vector3(0.02, 0.26, 0.75 * side), 0.02, 0.018, TIMBER, 7, 0.3)
		tint(Color(0.72, 0.55, 0.33), func() -> void: heap(MATTE, Vector3(at.x, -0.02, 0.36 * side), [Vector2(0.24, 0.0), Vector2(0.12, 0.05), Vector2(0.0, 0.07)] as Array[Vector2], 0.3, 12))


## A rail, and behind it where the course has never been dry. "wide", and "deep" from the one bank to the other.
func _jump_wash(how: Dictionary) -> void:
	var half := float(how.get("wide", 9.0)) / 2.0
	var deep: float = how.get("deep", 2.5)
	_pond({"wide": half * 2.0 - 0.5, "deep": deep})
	var z := deep / 2.0 + 0.85
	var at := [-half, -half * 0.42 + off(0.2), half * 0.3 + off(0.2), half]
	var high := [0.36, 0.44, 0.52, 0.5]
	for i in 4:
		for turn: float in [-1.0, 1.0]:
			stick(Vector3(at[i] + turn * 0.03, -0.4, z - 0.24 * turn), Vector3(at[i] + off(0.03), high[i] + 0.17, z + 0.1 * turn), 0.045, 0.038, BARK, 7)
		if i > 0:
			stick(Vector3(at[i - 1] - 0.14, high[i - 1] + off(0.02), z), Vector3(at[i] + 0.14, high[i] + off(0.02), z), 0.062, 0.05, BARK if i != 2 else PAINT, 8, 1.3)
			var middle := Vector3((at[i - 1] + at[i]) / 2.0, (high[i - 1] + high[i]) / 4.0, z)
			solid(middle, Vector3(at[i] - at[i - 1] + 0.1, (high[i - 1] + high[i]) / 2.0 + 0.05, 0.13))
	for i in 34:
		# Rushes, where a cart doesn't come.
		var side := -1.0 if i % 3 else 1.0
		var foot := Vector3(side * (half - 0.45 + off(0.35)), 0.0, off(deep * 0.45))
		tint(Color(0.2, 0.28, 0.09), func() -> void: tuft(MATTE, foot, Vector3(off(0.15), 1.0, off(0.15)), rng.randf_range(0.35, 0.75), 9, 0.07), 0.2)
	_jump_flags(Vector3(-half - 0.2, 0, z + 0.05), Vector3(half + 0.2, 0, z - 0.1))


## A low bank of turf where a mare lies who always stopped there. One runs up it and down again; its middle is bare from that.
func _jump_mound(how: Dictionary) -> void:
	var half := float(how.get("wide", 10.4)) / 2.0
	var deep := float(how.get("deep", 5.6)) / 2.0
	var top: float = how.get("high", 0.62)
	var height := func(at: Vector2) -> float:
		var out := Vector2(at.x / half, (at.y + 0.22 * sin(at.x * 0.9)) / (deep * (0.86 + 0.13 * sin(at.x * 1.7 + 2.0 * signf(at.y)))))
		var up := smoothstep(1.0, 0.12, absf(out.y)) * smoothstep(1.0, 0.72, absf(out.x))
		return (under.call(at) as float) - 0.07 + (top + 0.07) * up * (1.0 + 0.1 * sin(at.x * 1.1 + 0.6)) + 0.018 * sin(at.x * 5.1) * sin(at.y * 4.3) * up
	var is_bare := func(x: float, z: float) -> bool: return absf(x + 1.1 + 0.35 * sin(z * 1.7)) < 1.7 + 0.25 * sin(z * 3.1)
	var xs := HouseSkin.lines(-half, half, 0.3)
	var zs := HouseSkin.lines(-deep, deep, 0.26)
	# As green and as pale as what is round it, and its edge in tufts.
	skin.sheet(SOD, xs, zs, height, true, func(at: Vector2) -> bool: return is_bare.call(at.x, at.y), HouseSkin.SEEN)
	skin.sheet(COURSE_SAND, xs, zs, height, true, func(at: Vector2) -> bool: return not is_bare.call(at.x, at.y), HouseSkin.SEEN)
	for i in 1050:
		var at := Vector2(off(half * 0.97), off(deep * 0.95))
		if i % 3 == 0:
			at.y = (rng.randi() % 2 * 2 - 1) * deep * rng.randf_range(0.78, 1.02)
		if is_bare.call(at.x, at.y) and rng.randf() < 0.93:
			continue
		var foot := Vector3(at.x, (height.call(at) as float) - 0.06, at.y)
		tint(Color(0.17, 0.25, 0.07).lerp(Color(0.36, 0.38, 0.15), rng.randf() * 0.6), func() -> void: tuft(MATTE, foot, Vector3(off(0.3), 1.0, off(0.3)), rng.randf_range(0.14, 0.27), 5, 0.055), 0.15)
	# In as many pieces as it takes to go up it without a step.
	const PARTS := 6
	const ACROSS := 4
	var wide := half * 1.76 / ACROSS
	for k in ACROSS:
		var x := (k + 0.5 - ACROSS / 2.0) * wide
		for i in PARTS * 2:
			var from := lerpf(-deep, deep, i / (PARTS * 2.0)) * 0.95
			var to := lerpf(-deep, deep, (i + 1) / (PARTS * 2.0)) * 0.95
			var low: float = height.call(Vector2(x, from))
			var high: float = height.call(Vector2(x, to))
			# Tilted to the side as the ground is. Its ends are steeper, and nobody goes up there.
			var middle := (from + to) / 2.0
			var along := Vector3(0.8, (height.call(Vector2(x + 0.4 - 0.2 * signf(x), middle)) as float) - (height.call(Vector2(x - 0.4 - 0.2 * signf(x), middle)) as float), 0).normalized()
			var ahead := Vector3(0, high - low, to - from).normalized()
			var up := ahead.cross(along).normalized()
			solid(Vector3(x, (low + high) / 2.0, (from + to) / 2.0) - up * 0.2, Vector3(wide + 0.02, 0.4, Vector2(high - low, to - from).length() + 0.03), Basis(up.cross(ahead), up, ahead))


## What an inn has over after a fair, in a row that somebody began to stack. "gap": where it has an end and begins again, and so one can go through, in metres from its middle.
func _jump_barrels(how: Dictionary) -> void:
	var half := float(how.get("wide", 9.2)) / 2.0
	var gap: float = how.get("gap", 1.4)
	var x := -half
	while x < half - 0.5:
		if absf(x + 0.4 - gap) < 1.05:
			x = gap + 0.95
			continue
		var long := rng.randf_range(0.74, 0.98)
		var wide := rng.randf_range(0.5, 0.62)
		var turned := Basis.from_euler(Vector3(0, off(0.16), 0))
		var z := off(0.12)
		_staves(Vector3(x, wide * 0.47, z), long, wide, turned.x, 0.14, TIMBER if rng.randf() < 0.7 else BARK, false)
		solid(Vector3(x, wide * 0.45, z) + turned.x * long / 2.0, Vector3(long, wide * 0.9, wide * 0.8), turned)
		for side: float in [-1.0, 1.0]:
			# So that it stays where it is.
			if rng.randf() < 0.6:
				lump(STONE if rng.randf() < 0.5 else TIMBER, Vector3(x + long * rng.randf_range(0.3, 0.7), 0.02, z + side * wide * 0.4), Vector3(0.2, 0.15, 0.13), 0.04, 0.02, Basis(UP, off(0.6)))
		x += long + rng.randf_range(0.03, 0.16)
	# One that stands, at the side of the gap, and one that got away.
	_staves(Vector3(gap + 1.15, -0.03, 0.72), 0.86, 0.6)
	solid_round(Vector3(gap + 1.15, 0, 0.72), 0.6, 0.84)
	var away := Basis(UP, 1.1)
	_staves(Vector3(-half * 0.55, 0.27, -1.55), 0.8, 0.56, away.x, 0.15)
	solid(Vector3(-half * 0.55, 0.26, -1.55) + away.x * 0.4, Vector3(0.8, 0.5, 0.46), away)


## A board on a post beside the course: what comes, in "text", with letters so high as "letters". With "to" ("left" or "right") its end is cut to a point, that way.
func _course_board(how: Dictionary) -> void:
	var wide: float = how.get("wide", 1.25)
	var high: float = how.get("high", 0.5)
	var low := rng.randf_range(0.95, 1.15)
	var tilt := Basis(Vector3.BACK, off(0.035))
	var to := {"left": -1.0, "right": 1.0}.get(how.get("to", ""), 0.0) as float
	var middle := Vector3(0, low + high / 2.0, 0)
	for x: float in [-wide * 0.3, wide * 0.27]:
		beam(Vector3(x + off(0.03), -0.5, -0.055), Vector3(x, low + high + rng.randf_range(0.03, 0.14), -0.055), 0.085, 0.075)
		solid(Vector3(x, low / 2.0, -0.055), Vector3(0.1, low, 0.1))
	var count := maxi(2, roundi(high / 0.21))
	for i in count:
		var y := (i + 0.5) / count - 0.5
		# Each board of it ends where the point is there.
		var tip := (1.0 - absf(y) * 2.0) * high * 0.62 * to
		var ends := Vector2(-wide / 2.0 + off(0.012) + minf(tip, 0.0), wide / 2.0 + off(0.012) + maxf(tip, 0.0))
		box(PAINT, middle + tilt * Vector3((ends.x + ends.y) / 2.0, y * high, 0), Vector3(ends.y - ends.x, high / count - 0.008, 0.032), tilt, 0, 0.0, true)
	if to != 0.0:
		for side: float in [-1.0, 1.0]:
			tint(SIGNAL, func() -> void: box(MATTE, middle + tilt * Vector3(to * (wide / 2.0 + high * 0.2), side * high * 0.2, 0.021), Vector3(high * 0.56, 0.06, 0.012), tilt * Basis(Vector3.BACK, -side * to * 0.68), -1, 0.0, true))
	say(how.get("text", ""), Transform3D(tilt, middle + tilt * Vector3(0, 0, 0.0195)), Vector2(wide - 0.08, high - 0.05), how.get("letters", 0.1), how.get("hand", "quick"), "paint", HAND)
	solid(middle, Vector3(wide, high, 0.1), tilt)
