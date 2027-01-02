extends "res://tools/plots/plot_town.gd"
## Sheds and a toll hut (#583; docs/design/plots.md, "The sheds"): a roof over what may not get wet, put up with what there was, and then leaned on, made longer or mended. What happened to it is said in its plot, so that no two are the same one in
## another size.
##
## The things are things as all others (THINGS in plot_things.gd names them too).

## What a wall can be closed with: boards on end, boards lying, an old door, rods and clay, staves of barrels, the side of a boat, sides of crates, sheets of iron, field stones, or laths with air between them.
const WALLS := ["boards", "lying", "door", "wattle", "staves", "strakes", "crates", "iron", "stone", "slats"]
## How much higher a roof with a ridge gets for each metre towards it.
const STEEP := 0.85
const RUSTY := Color(0.27, 0.15, 0.09)


## A roof on posts, for what may not get wet: "wide" and "deep", as "high" as its front; "roof" of "thatch", "boards", "slate" or "iron" (sheets of it); it falls to the back, or with "ridge" to both sides (thatch does).
## "walls": the sides that are closed, of "back", "left" and "right"; or for each of these what it was closed with, from left to right as one stands before it: [[what, metres wide], …], of WALLS, the last as wide as there is room.
## How it came to be as it is (docs/design/plots.md, "The sheds"):
## - "years" ago it was built, and "bend" says how it stands by now, as PlotStuff.structure() has it;
## - "longer": a bay that was added at its "side", "wide" of the whole, with a "high", "roof", "walls", "posts" and "years" of its own;
## - "footing": its walls stand on field stones, up to so high;
## - "posts": what each is, from the front left to the back right: "stick", "fork", "hewn", "pad" (hewn, on a stone), "newer" (sawn) or "mast";
## - "props": what keeps it from leaning farther: [[x, z, towards x, towards z], …];
## - "patch": what lies on its roof where that leaked: [x, z, metres wide, what], "stones": how many hold it down;
## - "pipe": where that of a stove comes out, [x, z]; "window": the side that has one.
func _shelter(how: Dictionary) -> void:
	var half := Vector2(how.get("wide", 3.4), how.get("deep", 2.6)) / 2.0
	var longer: Dictionary = how.get("longer", {})
	var room := Rect2(-half, half * 2.0)
	var added := room
	if not longer.is_empty():
		added.size.x = longer.wide
		room.size.x -= added.size.x
		if longer.side == "left":
			room.position.x += added.size.x
		else:
			added.position.x = room.end.x
	var high: float = how.get("high", 2.35)
	structure(Rect2(-half, half * 2.0), high + (half.y * STEEP if _has_ridge(how) else 0.0) + 0.1, {"years": how.get("years", 40), "ridge": "x"}.merged(how.get("bend", {}), true), func() -> void:
		_bay(room, how, "" if longer.is_empty() else longer.side)
		if not longer.is_empty():
			var about := {"side": longer.side, "from": room.end.x if longer.side == "right" else room.position.x}
			part(int(longer.get("years", 8)), about.merged(longer.get("bend", {})), func() -> void: _bay(added, {"high": high - 0.35, "roof": how.get("roof", "thatch")}.merged(longer, true), "", "left" if longer.side == "right" else "right")))


static func _has_ridge(how: Dictionary) -> bool:
	return how.get("ridge", how.get("roof", "thatch") == "thatch")


## One bay of it, or the whole: over [param room], seen from above. On the side [param borne] another was added to it later; on the side [param leans] it lies against an older one, whose posts it uses and under whose roof its own goes.
func _bay(room: Rect2, how: Dictionary, borne := "", leans := "") -> void:
	var half := room.size / 2.0
	var middle := room.get_center().x
	var high: float = how.get("high", 2.35)
	var of: String = how.get("roof", "thatch")
	var is_ridge := _has_ridge(how)
	var drop: float = how.get("falls", 0.4 if of == "slate" else 0.55)
	var under := func(at: Vector2) -> float:
		if is_ridge:
			return high + (half.y - absf(at.y)) * STEEP
		return high - (half.y - at.y) / (2.0 * half.y) * drop
	var ends := Vector2(room.position.x - (0.0 if leans == "left" else 0.35 + off(0.06)), room.end.x + (0.0 if leans == "right" else 0.35 + off(0.06)))
	# Its roof starts under the older one.
	if leans == "left":
		ends.x -= 0.08
	elif leans == "right":
		ends.y += 0.08
	var deep := half.y + 0.4
	_posts(room, how, under, leans)
	for z: float in [-half.y, half.y]:
		var y: float = under.call(Vector2(0, z)) - 0.05
		beam(Vector3(ends.x + 0.1, y + off(0.015), z), Vector3(ends.y - 0.1, y + off(0.015), z), 0.13, 0.12, Vector3.BACK)
	var rafters := ceili((ends.y - ends.x) / 0.62)
	for i in rafters:
		var x := lerpf(ends.x + 0.12, ends.y - 0.12, float(i) / (rafters - 1)) + off(0.06 if i > 0 and i < rafters - 1 else 0.0)
		var makes := func() -> void:
			if is_ridge:
				for side: float in [-1.0, 1.0]:
					stick(Vector3(x, under.call(Vector2(x, deep)) + 0.02, side * deep * 0.97), Vector3(x + off(0.03), under.call(Vector2(x, 0)) + 0.02, 0), 0.042, 0.034, BARK, 5, 0.6)
			else:
				beam(Vector3(x, under.call(Vector2(x, -deep)) + 0.05, -deep * 0.97), Vector3(x, under.call(Vector2(x, deep)) + 0.05, deep * 0.97), 0.08, 0.07, Vector3.RIGHT)
		_or_newer(9.0, makes)
	_cover(of, ends, deep, under, is_ridge)
	# So that the rain stays out and nobody falls through.
	var long := ends.y - ends.x
	var at := (ends.x + ends.y) / 2.0
	if is_ridge:
		for side: float in [-1.0, 1.0]:
			solid(Vector3(at, high + half.y * STEEP / 2.0 + 0.2, side * half.y / 2.0), Vector3(long, 0.2, half.y * 1.5), Basis(Vector3.RIGHT, side * atan(STEEP)))
	else:
		solid(Vector3(at, high - drop / 2.0 + 0.12, 0), Vector3(long, 0.12, deep * 2.0), Basis(Vector3.RIGHT, -atan(drop / (2.0 * half.y))))
	_on_roof(how, ends, deep, under, is_ridge)
	var walls: Variant = how.get("walls", [])
	for side: String in walls:
		if side != leans and side != borne:
			_shed_wall(side, room, func(s: Vector2) -> float: return under.call(s) + 0.07, walls[side] if walls is Dictionary else [["boards", 0.0]], how)
	for one: Array in how.get("props", []):
		var to := Vector3(one[2], float(under.call(Vector2(one[2], one[3]))) - 0.3, one[3])
		var from := Vector3(one[0], -0.25, one[1])
		part(12, {}, func() -> void:
			stick(from, to, 0.075, 0.055, BARK, 7)
			lump(STONE, from + Vector3(signf(one[0] - one[2]) * 0.16, 0.28, signf(one[1] - one[3]) * 0.13), Vector3(0.38, 0.26, 0.3), 0.08, 0.04, Basis(UP, off(0.8))))
		solid(from.lerp(to, 0.4), Vector3(0.14, from.distance_to(to) * 0.7, 0.14), Basis(Quaternion(UP, (to - from).normalized())))
	if how.has("pipe"):
		var there := Vector3(how.pipe[0], 0, how.pipe[1])
		_stove_pipe(there, float(under.call(Vector2(there.x, there.z))))


func _posts(room: Rect2, how: Dictionary, under: Callable, leans: String) -> void:
	var half := room.size / 2.0
	var count := 2 if half.x < 1.9 else 3
	var of: Array = how.get("posts", [])
	var usual: String = "hewn" if how.get("hewn", how.get("roof", "thatch") == "slate") else "stick"
	var i := 0
	for z: float in [half.y, -half.y]:
		for k in count:
			if (k == 0 and leans == "left") or (k == count - 1 and leans == "right"):
				continue
			var x := lerpf(room.position.x, room.end.x, float(k) / (count - 1)) + (off(0.16) if count == 3 and k == 1 else off(0.04))
			var top := Vector3(x + off(0.04), float(under.call(Vector2(x, z))) - 0.1, z)
			_shed_post(of[i % of.size()] if not of.is_empty() else usual, Vector3(x + off(0.05), -0.9, z + off(0.04)), top, k, count)
			solid(Vector3(x, top.y / 2.0, z), Vector3(0.17, top.y + 0.8, 0.17))
			i += 1


## A post: what was to be had that day. [param k] of [param count] along that side; it holds the plate over it by two short pieces, where somebody thought of that.
func _shed_post(of: String, foot: Vector3, top: Vector3, k: int, count: int) -> void:
	var braces := true
	match of:
		"fork":
			# A tree that grew as one would want it: in its fork lies the plate.
			var parts := foot.lerp(top, 0.74) + Vector3(off(0.06), 0, 0)
			stick(foot, parts, 0.105, 0.09, BARK, 9, 1.4)
			for side: float in [-1.0, 1.0]:
				pole(BARK, PackedVector3Array([parts - UP * 0.05, parts + Vector3(side * 0.12, 0.22, 0), Vector3(top.x + side * 0.16, top.y + 0.16, top.z)]), [0.07, 0.062, 0.045], 7, true, TIMBER)
			beam(top + Vector3(-0.2, 0.0, 0), top + Vector3(0.2, 0.0, 0), 0.1, 0.1, Vector3.BACK)
			braces = false
		"pad":
			# The old one rotted off at its foot, and it was the foot that got something else.
			lump(STONE, Vector3(foot.x, 0.1, foot.z), Vector3(0.42, 0.44, 0.4), 0.07, 0.03, Basis(UP, off(0.5)))
			lump(STONE, Vector3(foot.x + 0.01, 0.37, foot.z), Vector3(0.33, 0.14, 0.31), 0.04, 0.02, Basis(UP, off(0.5)))
			beam(Vector3(foot.x, 0.42, foot.z), top, 0.17, 0.16, Vector3.BACK)
		"newer":
			part(7, {"built": "sawn"}, func() -> void: beam(foot, top, 0.15, 0.13, Vector3.BACK))
			braces = false
		"mast":
			pole(TIMBER, PackedVector3Array([foot, foot.lerp(top, 0.5) + Vector3(0.02, 0, 0), top]), [0.1, 0.095, 0.08], 10)
			for y: float in [0.4, 0.46, 1.36]:
				ring(IRON, foot.lerp(top, (y + 0.9) / (top.y + 0.9)), 0.1, 0.014)
			braces = false
		"hewn":
			beam(foot, top, 0.15, 0.14, Vector3.BACK)
		_:
			stick(foot, top, 0.085, 0.07, BARK, 9)
	for side: float in [-1.0, 1.0]:
		if braces and (k > 0 or side > 0.0) and (k < count - 1 or side < 0.0) and not _is_off(5.0):
			var far := 0.5 + off(0.09)
			if of == "stick":
				stick(top + Vector3(side * 0.03, -far - 0.06, 0), top + Vector3(side * far, -0.02, 0), 0.04, 0.034, BARK, 5)
			else:
				beam(top + Vector3(side * 0.03, -far - 0.1, 0), top + Vector3(side * far, -0.04, 0), 0.07, 0.07, Vector3.BACK)


## What lies on the rafters, from [param ends].x to y, [param deep] to the front and to the back.
func _cover(of: String, ends: Vector2, deep: float, under: Callable, is_ridge: bool) -> void:
	var chance := rng.randf() * 10.0
	var middle := (ends.x + ends.y) / 2.0
	var half := (ends.y - ends.x) / 2.0
	if of == "thatch":
		_at_place(Transform3D(Basis.IDENTITY, Vector3(middle, 0, 0)), func() -> void:
			thatch(Vector2(half, deep), func(at: Vector2) -> float: return _straw_over(at, half, deep, under, is_ridge, chance), 0.25))
		return
	var rows := 5 if is_ridge else (4 if of == "iron" else 9)
	for side: float in [-1.0, 1.0] if is_ridge else [1.0]:
		for row in rows:
			var z0: float = deep * (1.0 - float(row) / rows) * side if is_ridge else lerpf(-deep, deep, float(row) / rows)
			var z1: float = deep * (1.0 - (row + 1.12) / rows) * side if is_ridge else lerpf(-deep, deep, minf((row + 1.3) / rows, 1.02))
			var a := Vector3(0, under.call(Vector2(0, z0)) + (0.13 if is_ridge else 0.122), z0)
			var b := Vector3(0, under.call(Vector2(0, z1)) + 0.1, z1)
			var x := ends.x + off(0.05)
			while x < ends.y - 0.1:
				var wide := minf(rng.randf_range(0.28, 0.5) if of == "slate" else (rng.randf_range(0.6, 0.95) if of == "iron" else rng.randf_range(0.9, 2.2)), ends.y + off(0.03) - x)
				var aside := Vector3(x + wide / 2.0, off(0.006), 0)
				_roof_piece(of, (a + b) / 2.0 + aside, Vector3(wide - (0.008 if of != "iron" else -0.06), a.distance_to(b), 0.026 if of != "iron" else 0.012), (b - a).normalized())
				x += wide
	if is_ridge:
		stick(Vector3(ends.x, under.call(Vector2.ZERO) + 0.15, 0), Vector3(ends.y, under.call(Vector2.ZERO) + 0.15, 0), 0.06, 0.055, "outside/slate" if of == "slate" else TIMBER, 6)


func _roof_piece(of: String, middle: Vector3, size: Vector3, up: Vector3) -> void:
	var turned := Basis(Vector3.RIGHT, up, Vector3.RIGHT.cross(up)) * Basis(Vector3.BACK, off(0.012))
	match of:
		"slate":
			box("outside/slate", middle, size, turned, 0)
		"iron":
			# Of boilers that were given up, each in its own state.
			tint(RUSTY.lerp(Color(0.24, 0.25, 0.26), rng.randf()), func() -> void:
				box(MATTE, middle, size, turned, 0)
				for side: float in [-1.0, 1.0]:
					var from := middle + turned * Vector3(side * (size.x / 2.0 - 0.05), -size.y / 2.0 + 0.08, 0.008)
					pole(MATTE, PackedVector3Array([from, from + turned.y * (size.y - 0.16)]), [0.011, 0.011], 4))
		_:
			_or_newer(7.0, func() -> void: box(BOARDS, middle, size, turned, 0))


func _straw_over(at: Vector2, half: float, deep: float, under: Callable, is_ridge: bool, chance: float) -> float:
	return float(under.call(at)) + 0.33 - 0.09 * sin(at.x * 1.1 + chance) * absf(at.x) / half - 0.05 * cos(at.x / half * PI / 2.0) - 0.05 * smoothstep(0.7, 1.0, absf(at.y) / deep) + 0.03 * sin(at.x * 3.1 + at.y * 2.0 + chance) - (0.12 * (1.0 - smoothstep(0.0, 0.25, absf(at.y))) if is_ridge else 0.0)


## Where it leaked, and what keeps the wind from it.
func _on_roof(how: Dictionary, ends: Vector2, deep: float, under: Callable, is_ridge: bool) -> void:
	var at_roof := func(x: float, z: float) -> Transform3D:
		var falls := (float(under.call(Vector2(x, z + 0.05))) - float(under.call(Vector2(x, z - 0.05)))) / 0.1
		return Transform3D(Basis(Vector3.RIGHT, -atan(falls)), Vector3(x, float(under.call(Vector2(x, z))), z))
	if how.has("patch"):
		part(18, {}, _patch.bind(how.patch[3], Vector2(how.patch[0], how.patch[1]), how.patch[2], under, at_roof.call(how.patch[0], how.patch[1]), how.get("roof", "thatch") == "thatch"))
	var count: int = how.get("stones", 0)
	for i in count:
		var z := (deep - 0.35) * (1.0 if i % 2 else -0.7) + off(0.1)
		var there: Transform3D = at_roof.call(lerpf(ends.x + 0.3, ends.y - 0.3, (i + 0.5) / count) + off(0.12), z)
		lump(STONE, there * Vector3(0, 0.2, 0), Vector3(rng.randf_range(0.2, 0.32), 0.16, rng.randf_range(0.17, 0.25)), 0.06, 0.03, there.basis * Basis(UP, off(1.5)))


func _patch(of: String, place: Vector2, wide: float, under: Callable, there: Transform3D, is_straw: bool) -> void:
	if of == "thatch":
		var half := Vector2(wide / 2.0, minf(wide * 0.5, absf(place.y) - 0.12))
		# It ends in the older straw, nowhere with an edge.
		var height := func(at: Vector2) -> float: return float(under.call(at + place)) + 0.4 + 0.02 * sin(at.x * 5.0) - 0.26 * pow(Vector2(at.x / half.x, at.y / half.y).length(), 3.0)
		_at_place(Transform3D(Basis.IDENTITY, Vector3(place.x, 0, place.y)), func() -> void: thatch(half, height, 0.14))
		for side: float in [-0.6, 0.1, 0.7]:
			stick(there * Vector3(side * wide / 2.0, 0.37, -wide * 0.42), there * Vector3(side * wide / 2.0 + off(0.1), 0.37, wide * 0.42), 0.014, 0.011, BARK, 4)
	elif of == "sail":
		# A piece of one, that is held down by two boards. Over straw it lies higher than over boards.
		var rises := 0.44 if is_straw else 0.165
		var half := Vector2(wide / 2.0, wide * 0.45)
		var height := func(at: Vector2) -> float: return float(under.call(at + place)) + rises + 0.014 * sin(at.x * 11.0 + at.y * 4.0) - (0.09 if is_straw else 0.02) * pow(maxf(absf(at.x) / half.x, absf(at.y) / half.y), 4.0)
		_at_place(Transform3D(Basis(UP, 0.06), Vector3(place.x, 0, place.y)), func() -> void: skin.sheet(SAILCLOTH, HouseSkin.lines(-half.x, half.x, 0.17), HouseSkin.lines(-half.y, half.y, 0.17), height, true, Callable(), HouseSkin.SEEN))
		for side: float in [-0.5, 0.5]:
			board(BOARDS, there * Vector3(side * wide * 0.8, rises + 0.02, -wide * 0.5), there * Vector3(side * wide * 0.74, rises + 0.02, wide * 0.5), 0.13, 0.03, there.basis.x)
	else:
		for i in 3:
			board(BOARDS, there * Vector3(-wide / 2.0 + off(0.1), 0.15 + 0.012 * i, 0.26 * (i - 1)), there * Vector3(wide / 2.0 + off(0.1), 0.15 + 0.012 * i, 0.26 * (i - 1) + off(0.04)), 0.28, 0.026, there.basis.z)


## One side of it, closed with what there was: [param of] strips of that, from left to right as one stands before the shed; up to what lies on its rafters ([param top], at a place seen from above), or "walls_high".
func _shed_wall(side: String, room: Rect2, top: Callable, of: Array, how: Dictionary) -> void:
	var is_back := side == "back"
	var low: float = how.get("footing", 0.0)
	var most: float = how.get("walls_high", INF)
	var line := room.position.y if is_back else (room.position.x if side == "left" else room.end.x)
	var s := room.position.x if is_back else room.position.y
	var ends := room.end.x if is_back else room.end.y
	# Where something of a wall is: so far along it, so high, and so far out of it.
	var out := Vector3.FORWARD if is_back else (Vector3.LEFT if side == "left" else Vector3.RIGHT)
	var along := Vector3.RIGHT if is_back else Vector3.BACK
	var at := func(a: float, y: float, o := 0.0) -> Vector3:
		return (Vector3(a, y, line) if is_back else Vector3(line, y, a)) + out * o
	var high := func(a: float) -> float: return minf(float(top.call(Vector2(a, line) if is_back else Vector2(line, a))), most)
	var whole := Vector2(s, ends)
	if low > 0.0:
		_field_wall(at, s, ends, low)
	for i in of.size():
		if of[i][0] not in WALLS:
			problems.append("the %s wall of a shelter can't be of '%s': %s" % [side, of[i][0], ", ".join(WALLS)])
			return
		var wide: float = of[i][1]
		var until := ends if i == of.size() - 1 or wide <= 0.0 else minf(s + wide, ends)
		var makes := Callable(self, "_wall_" + String(of[i][0])).bind(at, along, out, Vector2(s, until), maxf(low - 0.06, -0.35), high, most < INF)
		if of[i].size() > 2:
			part(int(of[i][2]), {}, makes)
		else:
			makes.call()
		if i > 0:
			# The one over the other: nobody cut them to fit.
			beam(at.call(s, -0.5 if low == 0.0 else low - 0.1, -0.05), at.call(s, float(high.call(s)) - 0.06, -0.05), 0.09, 0.08, along)
		s = until
	if how.get("window", "") == side:
		var a := lerpf(whole.x, whole.y, 0.56)
		_mill_window(Transform3D(Basis(UP.cross(out), UP, out) * Basis(Vector3.BACK, off(0.04)), at.call(a, 1.38, 0.03)))
	var lowest := minf(high.call(whole.x), high.call(whole.y))
	solid(at.call((whole.x + whole.y) / 2.0, lowest / 2.0), Vector3(whole.y - whole.x, lowest + 0.6, 0.08) if is_back else Vector3(0.08, lowest + 0.6, whole.y - whole.x))


## Field stones without mortar, two deep where one is not enough.
func _field_wall(at: Callable, s: float, ends: float, high: float) -> void:
	var y := -0.25
	while y < high - 0.04:
		var up := minf(rng.randf_range(0.2, 0.29), high - y)
		var a := s - 0.06 + off(0.05)
		while a < ends:
			var wide := rng.randf_range(0.26, 0.52)
			if ends - a - wide < 0.18:
				wide = ends - a + 0.05
			var deep := 0.34 - 0.1 * y / maxf(high, 0.1) + off(0.03)
			var middle: Vector3 = at.call(a + wide / 2.0, y + up / 2.0 + off(0.012), off(0.02))
			var along: Vector3 = ((at.call(1.0, 0.0) as Vector3) - (at.call(0.0, 0.0) as Vector3)).normalized()
			lump(STONE, middle, Vector3(wide + 0.02, up + 0.03, deep), 0.07, 0.035, Basis(along, UP, along.cross(UP)) * Basis(UP, off(0.05)))
			a += wide
		y += up


## Boards side by side, each up to what is over it. In an old shed one is gone here and there, or was replaced.
func _wall_boards(at: Callable, along: Vector3, _out: Vector3, from: Vector2, low: float, high: Callable, is_open: bool) -> void:
	var s := from.x
	while s < from.y - 0.02:
		var wide := minf(rng.randf_range(0.14, 0.29), from.y - s)
		if from.y - s - wide < 0.08:
			wide = from.y - s
		var a := s + wide / 2.0
		var y := float(high.call(a)) + (off(0.07) if is_open else 0.0)
		var makes := func() -> void: board(BOARDS, at.call(a, low, off(0.006)), at.call(a, y, off(0.006)), wide - 0.004, 0.025, along)
		if s == from.x or s + wide > from.y - 0.02:
			makes.call()
		else:
			mended(22.0, makes)
		s += wide


## Boards that lie, each over the one below it.
func _wall_lying(at: Callable, _along: Vector3, _out: Vector3, from: Vector2, low: float, high: Callable, _is_open: bool, name := BOARDS, lifts := 0.0) -> void:
	var y := low
	var most := maxf(high.call(from.x), high.call(from.y))
	while y < most - 0.02:
		var up := rng.randf_range(0.17, 0.27)
		# Under a roof that falls they get shorter as they go up.
		var ends := from
		while float(high.call(ends.x)) < y + up * 0.4 and ends.x < ends.y - 0.1:
			ends.x += 0.05
		while float(high.call(ends.y)) < y + up * 0.4 and ends.y > ends.x + 0.1:
			ends.y -= 0.05
		if ends.y - ends.x < 0.15:
			break
		var wide := minf(up + 0.04, most - y + 0.03)
		board(name, at.call(ends.x - 0.03 + off(0.03), y + up / 2.0 - lifts / 2.0, 0.012), at.call(ends.y + 0.03 + off(0.03), y + up / 2.0 + lifts / 2.0 + off(0.02), 0.012), wide, 0.026, UP)
		y += up


## Planks of a boat that is no boat any more: still with its paint and its tar, and still with the line that it had.
func _wall_strakes(at: Callable, along: Vector3, out: Vector3, from: Vector2, low: float, high: Callable, is_open: bool) -> void:
	_wall_lying(at, along, out, from, low, high, is_open, TAR)
	var y := low + 0.5
	for k in 2:
		# Two of them have the paint of its name, without the name.
		var path := PackedVector3Array()
		for i in 4:
			var t := i / 3.0
			path.append(at.call(lerpf(from.x - 0.05, from.y + 0.05, t), y + 0.34 * k + 0.16 * t * t, 0.04))
		skin.timber(PAINT, path, 0.2, 0.024, out)


## The door of a house that got a better one, where it was as wide as needed; over it what fitted.
func _wall_door(at: Callable, along: Vector3, out: Vector3, from: Vector2, low: float, high: Callable, _is_open: bool) -> void:
	var count := 4
	var wide := (from.y - from.x) / count
	for i in count:
		var a := from.x + (i + 0.5) * wide
		board(PAINT, at.call(a, low, 0.008), at.call(a, minf(1.83, high.call(a)), 0.008), wide - 0.006, 0.034, along)
	for y: float in [0.35, 1.5]:
		board(PAINT, at.call(from.x + 0.03, y, 0.04), at.call(from.y - 0.03, y, 0.04), 0.13, 0.028, UP)
	ring(IRON, at.call(from.x + wide * 0.6, 1.0, 0.05), 0.05, 0.009, out)
	var y := 1.83
	while y < float(high.call((from.x + from.y) / 2.0)) - 0.02:
		board(BOARDS, at.call(from.x - 0.03, y + 0.09, 0.01), at.call(from.y + 0.03, y + 0.09 + off(0.02), 0.01), 0.22, 0.025, UP)
		y += 0.19


## Rods woven round stakes.
func _wall_wattle(at: Callable, _along: Vector3, _out: Vector3, from: Vector2, low: float, high: Callable, _is_open: bool) -> void:
	var stakes := maxi(3, roundi((from.y - from.x) / 0.36) + 1)
	for i in stakes:
		var a := lerpf(from.x + 0.03, from.y - 0.03, float(i) / (stakes - 1))
		stick(at.call(a, low - 0.1), at.call(a + off(0.03), high.call(a)), 0.026, 0.02, BARK, 5, 0.5)
	var y := maxf(low, 0.0) + 0.03
	var k := 0
	var top := minf(high.call(from.x), high.call(from.y))
	while y < top:
		var path := PackedVector3Array()
		for i in stakes:
			var a := lerpf(from.x - 0.02, from.y + 0.02, float(i) / (stakes - 1))
			path.append(at.call(a, y + off(0.01), 0.03 * (1.0 if (i + k) % 2 else -1.0)))
		pole(WICKER if k % 5 else BARK, path, [0.021, 0.017] if k % 2 else [0.016, 0.022], 4, false)
		y += rng.randf_range(0.034, 0.052)
		k += 1
	# What the roof goes up to above that.
	if maxf(high.call(from.x), high.call(from.y)) > top + 0.1:
		_wall_boards(at, _along, _out, from, top - 0.1, high, false)


## Staves of barrels, one row over the other, and the lid of a vat.
func _wall_staves(at: Callable, along: Vector3, out: Vector3, from: Vector2, low: float, high: Callable, _is_open: bool) -> void:
	var y := low
	var most := maxf(high.call(from.x), high.call(from.y))
	var row := 0
	while y < most - 0.1:
		var s := from.x
		while s < from.y - 0.02:
			var wide := minf(rng.randf_range(0.085, 0.125), from.y - s)
			var a := s + wide / 2.0
			var up := minf(y + rng.randf_range(0.98, 1.1), high.call(a))
			if up > y + 0.05:
				var path := PackedVector3Array()
				for i in 3:
					path.append(at.call(a, lerpf(y, up, i / 2.0), 0.018 * row + 0.045 * (1.0 if i == 1 else 0.0)))
				_or_newer(12.0, func() -> void: skin.timber(BOARDS, path, wide + 0.012, 0.022, out))
			s += wide
		y += 0.97
		row += 1
	var middle := Vector2((from.x + from.y) / 2.0 + off(0.1), 1.2)
	for i in 5:
		var h := 0.17 * (i - 2)
		var half := sqrt(maxf(0.43 * 0.43 - h * h, 0.01))
		board(BOARDS, at.call(middle.x - half, middle.y + h, 0.085), at.call(middle.x + half, middle.y + h, 0.085), 0.166, 0.03, UP)
	board(TIMBER, at.call(middle.x - 0.06, middle.y - 0.4, 0.11), at.call(middle.x + 0.05, middle.y + 0.4, 0.11), 0.12, 0.03, along)


## Crates that were taken apart: no board is longer than that.
func _wall_crates(at: Callable, _along: Vector3, _out: Vector3, from: Vector2, low: float, high: Callable, _is_open: bool) -> void:
	var y := low
	var most := maxf(high.call(from.x), high.call(from.y))
	while y < most - 0.02:
		var up := rng.randf_range(0.11, 0.2)
		var s := from.x
		while s < from.y - 0.02:
			var wide := minf(rng.randf_range(0.55, 1.0), from.y - s)
			if from.y - s - wide < 0.2:
				wide = from.y - s
			var top := minf(y + up, minf(high.call(s + 0.02), high.call(s + wide - 0.02)) + 0.03)
			if top > y + 0.02:
				part(rng.randi_range(1, 30), {}, func() -> void: board(BOARDS, at.call(s - 0.012, (y + top) / 2.0, 0.01 + off(0.006)), at.call(s + wide + 0.012, (y + top) / 2.0 + off(0.012), 0.01 + off(0.006)), top - y + 0.014, 0.018, UP))
			s += wide
		y += up


## Sheets of iron, nailed over each other.
func _wall_iron(at: Callable, along: Vector3, out: Vector3, from: Vector2, low: float, high: Callable, _is_open: bool) -> void:
	var s := from.x
	while s < from.y - 0.02:
		var wide := minf(rng.randf_range(0.5, 0.8), from.y - s)
		if from.y - s - wide < 0.25:
			wide = from.y - s
		var y := low
		while y < float(high.call(s + wide / 2.0)) - 0.02:
			var up := minf(y + rng.randf_range(0.7, 1.15), high.call(s + wide / 2.0))
			tint(RUSTY.lerp(Color(0.24, 0.25, 0.26), rng.randf()), func() -> void:
				board(MATTE, at.call(s + wide / 2.0, y - 0.05, 0.012 + off(0.008)), at.call(s + wide / 2.0, up, 0.012 + off(0.008)), wide + 0.05, 0.008, along)
				for side: float in [-1.0, 1.0]:
					for k in 3:
						lathe(MATTE, at.call(s + wide * (0.5 + 0.44 * side), lerpf(y + 0.05, up - 0.05, k / 2.0), 0.014), [Vector2(0.016, 0.0), Vector2(0.011, 0.012), Vector2(0.0, 0.015)], 5, out))
			y = up
		s += wide


## Field stones up to the roof.
func _wall_stone(at: Callable, _along: Vector3, _out: Vector3, from: Vector2, _low: float, high: Callable, _is_open: bool) -> void:
	_field_wall(at, from.x, from.y, minf(high.call(from.x), high.call(from.y)))


## A tailboard of a cart, and laths, which let the wind through that dries what stands there.
func _wall_slats(at: Callable, along: Vector3, _out: Vector3, from: Vector2, low: float, high: Callable, _is_open: bool) -> void:
	var s := from.x + 0.05
	while s < from.y:
		var a := s
		_or_newer(6.0, func() -> void: board(BOARDS, at.call(a, low, off(0.005)), at.call(a + off(0.02), high.call(a), off(0.005)), 0.075, 0.024, along))
		s += rng.randf_range(0.105, 0.15)
	for y: float in [0.45, 1.5]:
		board(TIMBER, at.call(from.x, y, 0.03), at.call(from.y, y + off(0.05), 0.03), 0.1, 0.035, UP)


## That of a stove, through the roof, with a hat on it; it was never quite straight, and hangs by two wires.
func _stove_pipe(there: Vector3, roof: float) -> void:
	var knee := Vector3(there.x, roof + 0.4, there.z)
	var top := knee + Vector3(0.1, 0.72, -0.03)
	tint(Color(0.13, 0.12, 0.12), func() -> void:
		pole(MATTE, PackedVector3Array([Vector3(there.x, roof - 0.75, there.z), knee, top]), [0.085, 0.083, 0.08], 10)
		for at: Vector3 in [Vector3(there.x, roof - 0.1, there.z), knee, top - UP * 0.1]:
			ring(MATTE, at, 0.088, 0.012)
		lathe(MATTE, top + UP * 0.07, [Vector2(0.19, 0.0), Vector2(0.17, 0.03), Vector2(0.05, 0.12), Vector2(0.0, 0.13)], 10)
		for i in 3:
			var out := Vector3(cos(TAU * i / 3.0), 0, sin(TAU * i / 3.0)) * 0.08
			pole(MATTE, PackedVector3Array([top + out - UP * 0.05, top + out * 1.2 + UP * 0.09]), [0.007, 0.007], 4))
	for side: float in [-1.0, 1.0]:
		rope(top - UP * 0.2, Vector3(there.x + side * 0.7, roof + 0.14, there.z + 0.25), 0.005, 0.0, IRON)


## A very small house at a gate, with a counter that one pays at. It was knocked together from what was left of something else for one summer, and that was "years" ago; since then it got a roof over the counter, because people read for longer than they pay.
func _hut(how: Dictionary) -> void:
	structure(Rect2(-0.95, -0.8, 1.9, 1.6), 2.7, {"years": how.get("years", 17), "built": "scrap", "sinks": "front_left", "by": 0.1, "leans": [-0.13, 0.05], "sags": 0.03, "ridge": "z"}.merged(how.get("bend", {}), true), _toll_hut.bind(how))


func _toll_hut(how: Dictionary) -> void:
	var half := Vector2(0.95, 0.8)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			beam(Vector3(x * half.x, -0.7, z * half.y), Vector3(x * half.x, 2.0, z * half.y), 0.12, 0.12)
	var eaves := 1.98
	var top := 2.62
	var closed := {"back": [["crates", 0.0]], "left": [["lying", 0.9], ["door", 0.0, 50]], "right": [["crates", 0.62], ["lying", 0.0, 4]]}
	for side: String in closed:
		_shed_wall(side, Rect2(-half, half * 2.0), func(_at: Vector2) -> float: return eaves, closed[side], {})
	# Where it sank it was lifted again, on what was at hand.
	for one: Array in [[Vector3(-0.92, 0.0, 0.86), Vector3(0.44, 0.24, 0.36)], [Vector3(-0.96, 0.17, 0.84), Vector3(0.33, 0.13, 0.28)], [Vector3(0.93, -0.02, 0.84), Vector3(0.36, 0.16, 0.3)]]:
		lump(STONE, one[0], one[1], 0.06, 0.03, Basis(UP, off(0.6)))
	# The way in, at the back, and shut.
	for i in 3:
		board(PAINT, Vector3(0.21 * (i - 1), 0.03, -half.y - 0.03), Vector3(0.21 * (i - 1), 1.78, -half.y - 0.03), 0.206, 0.025, Vector3.RIGHT)
	for y: float in [0.35, 1.45]:
		box(IRON, Vector3(-0.08, y, -half.y - 0.047), Vector3(0.46, 0.045, 0.01))
	ring(IRON, Vector3(0.23, 0.95, -half.y - 0.055), 0.04, 0.008, Vector3.FORWARD)
	var s := -half.x
	while s < half.x - 0.02:
		var wide := minf(rng.randf_range(0.18, 0.26), half.x - s)
		board(PAINT, Vector3(s + wide / 2.0, -0.35, half.y), Vector3(s + wide / 2.0, 0.95, half.y), wide - 0.01, 0.025, Vector3.RIGHT)
		s += wide
	board(TIMBER, Vector3(-half.x - 0.1, 1.0, half.y + 0.05), Vector3(half.x + 0.1, 1.0, half.y + 0.05), 0.4, 0.05, Vector3.BACK)
	board(BOARDS, Vector3(-half.x - 0.05, 1.89, half.y + 0.02), Vector3(half.x + 0.05, 1.9, half.y + 0.02), 0.26, 0.03, UP)
	solid(Vector3(0, 0.95, 0), Vector3(half.x * 2.0 + 0.1, 2.3, half.y * 2.0 + 0.1))
	# The book for the opinions, the pen, and the basket for the eggs.
	tint(Color(0.36, 0.16, 0.1), func() -> void: box(MATTE, Vector3(0.28, 1.05, half.y + 0.06), Vector3(0.36, 0.035, 0.26), Basis(UP, -0.12)))
	tint(PAPER, func() -> void: box(MATTE, Vector3(0.28, 1.06, half.y + 0.06), Vector3(0.34, 0.035, 0.24), Basis(UP, -0.12)))
	_woven(Vector3(-0.42, 1.02, half.y + 0.05), 0.3, 0.13)
	_fill("eggs", Vector3(-0.42, 1.14, half.y + 0.05), 0.13)
	part(6, {"side": "front", "from": half.y, "turns": 2.5, "by": 0.0, "leans": 0.03}, func() -> void:
		var falls := func(z: float) -> float: return 2.36 - (z - half.y) * 0.3
		for x: float in [-0.98, 0.92]:
			stick(Vector3(x + off(0.05), -0.6, 1.62 + off(0.05)), Vector3(x, float(falls.call(1.6)) - 0.02, 1.6), 0.05, 0.038, BARK, 7, 1.3)
			solid(Vector3(x, 0.9, 1.62), Vector3(0.11, 1.9, 0.11))
		stick(Vector3(-1.16, float(falls.call(1.6)), 1.6), Vector3(1.12, float(falls.call(1.6)) + 0.01, 1.6), 0.04, 0.034, BARK, 6)
		var x := -1.12
		while x < 1.05:
			var wide := rng.randf_range(0.19, 0.3)
			var ends := 1.63 + off(0.045)
			board(BOARDS, Vector3(x + wide / 2.0, float(falls.call(0.76)) + 0.055 + off(0.008), 0.76), Vector3(x + wide / 2.0 + off(0.02), float(falls.call(ends)) + 0.055 + off(0.008), ends), wide + 0.015, 0.024, Vector3.RIGHT)
			x += wide
		# What it costs moved along to its edge, or nobody would see it.
		board(PAINT, Vector3(-half.x - 0.05, 2.02, 1.68), Vector3(half.x + 0.05, 2.02, 1.68), 0.3, 0.022, UP, true)
		say(how.get("text", "ONE EGG\nOR AN OPINION"), Transform3D(Basis.IDENTITY, Vector3(0, 2.02, 1.701)), Vector2(half.x * 2.0 + 0.1, 0.3), 0.075, "brush", "paint", Color(0.88, 0.85, 0.72)))
	gable_roof("outside/slate", half.y * 2.0 + 0.4, half.x, eaves, top, 0.16, 3, Transform3D(Basis(UP, PI / 2.0), Vector3.ZERO))
	# The boards of its gables hang over the tops of the walls.
	for z: float in [-1.0, 1.0]:
		var one := PackedVector3Array([Vector3(-half.x, eaves, z * (half.y + 0.02)), Vector3(half.x, eaves, z * (half.y + 0.02)), Vector3(0, top, z * (half.y + 0.02))])
		for turned: float in [-1.0, 1.0]:
			skin.face(BOARDS, one, Vector3(0, 0, turned), Vector3.RIGHT, Vector3.ZERO, HouseSkin.SEEN)
