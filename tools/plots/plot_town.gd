extends "res://tools/plots/plot_grand.gd"
## What stands in a town that lives from wheat and horses (#505; docs/design/plots.md, "A town of wheat and horses"): a windmill, the scales of a corn merchant, and what a smith, a saddler, a baker, a shoemaker, a tailor and
## somebody who takes bets have in their yards.
##
## The things are things as all others (THINGS in plot_things.gd names them too).

const HouseStones := preload("res://tools/houses/house_stones.gd")
const MILL_SAILS := "res://scripts/world/mill_sails.gd"
const SACK := Color(0.6, 0.5, 0.34)
const CRUST := Color(0.62, 0.36, 0.13)
const RUST := Color(0.3, 0.16, 0.09)


# -- The mill -----------------------------------------------------------------------------

## A windmill of boards on a round foot of field stones, "high" metres to the middle of its sails (11.4), which are "sails" long (7.0). They look along its +Z, and go round as the wind blows (MillSails). Behind it hangs
## the beam by which the whole cap is turned into the wind.
## It was built once and has been repaired ever since (#583), so "years" are those of four things: the foot and the tower, the cap that came after the storm, the small store against its foot, and the last repairs: the boards
## on the side of the rain, that stretch of the gallery and one of the sails. The ground gave way on one side, and there a pier of stones holds it up.
func _windmill(how: Dictionary) -> void:
	var hub: float = how.get("high", 11.4)
	var long: float = how.get("sails", 7.0)
	var years: Array = how.get("years", [95, 27, 38, 15])
	var foot := 3.05
	var top := hub - 1.05
	structure(Rect2(-3.4, -3.4, 6.8, 6.8), hub + 0.9, {"years": years[0], "sinks": "front_right", "by": 0.15, "leans": [0.3, 0.05], "sags": 0.0}.merged(how.get("bend", {}), true), func() -> void:
		_mill_foot(foot)
		# Where its eight corners are: nobody measured how far from each other. [which way, how much farther out]
		var corners: Array[Vector2] = []
		for k in 8:
			corners.append(Vector2(TAU * (k + 0.5) / 8.0 + off(0.055), off(0.07)))
		_mill_tower(corners, foot, top, years[3])
		solid_round(UP * foot, 4.9, 4.0)
		solid_round(UP * (foot + 4.0), 4.0, top - foot - 4.0)
		_mill_door(Basis(UP, deg_to_rad(float(how.get("door", 118.0)))), 3.2)
		_mill_pier(Basis(UP, deg_to_rad(62.0)))
		part(years[2], {}, func() -> void: _at_place(Transform3D(Basis(UP, deg_to_rad(223.0) + off(0.04)), Vector3.ZERO), _mill_store))
		_mill_gallery(foot, years[3])
		_mill_tail(hub, top, years[3])
		part(years[1], {"side": "top", "from": top - 0.2, "aside": [0.09, -0.05]}, func() -> void: _mill_cap(hub, top, years[3]))
		var turns: Variant = _another()
		turns._sails(long, years[1], years[3])
		moves.append({"script": MILL_SAILS, "at": Transform3D(Basis(Vector3.RIGHT, -0.11), Vector3(0, hub + 0.13, 2.72)), "set": {}, "parts": [{"name": "Sails", "at": Transform3D(Basis(Vector3.BACK, 0.34), Vector3.ZERO), "stuff": turns}]}))


## How far out the foot of the mill is, so high.
static func _foot_wide(y: float) -> float:
	const WIDE: Array[Vector2] = [Vector2(-1.6, 3.42), Vector2(-0.2, 3.34), Vector2(0.5, 3.24), Vector2(1.3, 3.13), Vector2(2.2, 3.03), Vector2(3.1, 2.95)]
	for i in range(1, WIDE.size()):
		if y <= WIDE[i].x:
			return lerpf(WIDE[i - 1].y, WIDE[i].y, inverse_lerp(WIDE[i - 1].x, WIDE[i].x, y))
	return WIDE[-1].y


## Field stones, each laid by itself, a little wider below.
func _mill_foot(foot: float) -> void:
	heap("outside/mortar", Vector3.ZERO, [Vector2(3.4, -1.6), Vector2(3.32, -0.2), Vector2(3.22, 0.5), Vector2(3.11, 1.3), Vector2(3.01, 2.2), Vector2(2.93, foot), Vector2(2.7, foot + 0.03), Vector2(0.0, foot + 0.04)], 0.0, 32)
	const ROUND := 3.15
	var place := func(at: Vector2) -> Vector3:
		var turn := at.x / ROUND
		return Vector3(sin(turn), 0, cos(turn)) * _foot_wide(at.y) + UP * at.y
	for stone in HouseStones.lay(Vector2(0.0, TAU * ROUND), -0.5, func(_s: float) -> float: return foot + 0.02, [], Vector2(0.52, 0.31), 0.024, rng):
		var turn := 0.0
		for point in stone:
			turn += point.x / ROUND / stone.size()
		var one: Array[PackedVector2Array] = [stone]
		skin.stones(STONE, one, place, Vector3(sin(turn), 0.06, cos(turn)).normalized(), Vector3(cos(turn), 0, -sin(turn)), 0.055)
	solid_round(UP * -1.4, 6.3, foot + 1.4)


## Eight sides of boards that lie over each other, from the gallery to the cap. They were tarred once, all of them; where the rain comes from they were renewed since, and nobody has got round to the tar.
func _mill_tower(corners: Array[Vector2], foot: float, top: float, newer: int) -> void:
	var at := func(k: int, y: float, more := 0.0) -> Vector3:
		var one := corners[posmod(k, 8)]
		return Vector3(sin(one.x), 0, cos(one.x)) * (lerpf(2.62, 1.72, clampf((y - foot) / (top - foot), 0.0, 1.0)) + one.y + more) + UP * y
	# So much of a side is new, from where to where up it.
	var renewed := {1: Vector2(0.0, 0.34), 2: Vector2(0.0, 1.0), 3: Vector2(0.0, 0.58), 6: Vector2(0.62, 0.8)}
	for k in 8:
		var y := foot - 0.05
		while y < top - 0.05:
			var t := (y - foot + 0.05) / (top - foot)
			var is_new: bool = renewed.has(k) and t >= renewed[k].x and t < renewed[k].y
			var up := minf(rng.randf_range(0.27, 0.36) if is_new else rng.randf_range(0.2, 0.31), top - y)
			var a: Vector3 = at.call(k, y + up / 2.0)
			var b: Vector3 = at.call(k + 1, y + up / 2.0)
			var out := ((a + b) * Vector3(1, 0, 1)).normalized()
			if is_new:
				part(newer, {}, _mill_row.bind(BOARDS, a, b, out, up))
			elif rng.randf() < 0.07:
				# One came down, and what was put there wasn't as long.
				var until := rng.randf_range(0.35, 0.65)
				_mill_row(TAR, a, a.lerp(b, until), out, up)
				part(rng.randi_range(newer, newer + 12), {}, _mill_row.bind(BOARDS, a.lerp(b, until), b, out, up + 0.02))
			else:
				_mill_row(TAR, a, b, out, up)
			y += up
		var along := PackedVector3Array()
		for i in 5:
			along.append(at.call(k, lerpf(foot - 0.1, top + 0.05, i / 4.0), 0.015))
		skin.timber(TIMBER if k == 3 else TAR, along, 0.19, 0.16, (along[0] * Vector3(1, 0, 1)).normalized())
	# Small windows go up with the stairs, each where one was needed and as large as the frame that was to be had.
	for one: Array in [[0, 0.17, 0.86], [2, 0.44, 1.12], [5, 0.65, 0.95], [6, 0.33, 1.05]]:
		var y := lerpf(foot, top, one[1])
		var a: Vector3 = at.call(one[0], y)
		var b: Vector3 = at.call(one[0] + 1, y)
		var out := ((a + b) * Vector3(1, 0, 1)).normalized()
		_mill_window(Transform3D(Basis(UP.cross(out), UP, out) * Basis(Vector3.BACK, off(0.05)) * Basis.from_scale(Vector3(one[2], one[2] * rng.randf_range(0.9, 1.15), 1.0)), a.lerp(b, 0.5 + off(0.1)) + out * 0.02), one[0] == 5)


func _mill_row(name: String, a: Vector3, b: Vector3, out: Vector3, up: float) -> void:
	var lies := (UP - out * 0.2).normalized()
	var way := (b - a).normalized()
	box(name, (a + b) / 2.0 + out * off(0.01), Vector3(a.distance_to(b) + 0.02, up + 0.05, 0.035), Basis(way, lies, way.cross(lies)).orthonormalized() * Basis(Vector3.BACK, off(0.008)), 0)


## Where the ground gave way, stones were piled up against the foot until it stayed where it was.
func _mill_pier(there: Basis) -> void:
	const STEPS: Array[Vector3] = [Vector3(1.75, 1.0, -0.4), Vector3(1.6, 0.9, 0.02), Vector3(1.45, 0.78, 0.42), Vector3(1.2, 0.62, 0.8), Vector3(1.05, 0.48, 1.16), Vector3(0.8, 0.32, 1.5), Vector3(0.55, 0.2, 1.82)]
	for i in STEPS.size():
		var step := STEPS[i]
		var wide := step.x
		var x := -wide / 2.0
		while x < wide / 2.0 - 0.05:
			var own := minf(rng.randf_range(0.38, 0.72), wide / 2.0 - x)
			if wide / 2.0 - x - own < 0.2:
				own = wide / 2.0 - x
			var out := _foot_wide(step.z) + step.y / 2.0 - 0.12 + off(0.03)
			lump(STONE, there * Vector3(x + own / 2.0 + off(0.02), step.z + 0.19, out), Vector3(own, 0.42 + off(0.03), step.y + 0.24), 0.09, 0.035, there * Basis(UP, off(0.1)))
			x += own
	solid(there * Vector3(0, 0.25, 3.72), Vector3(1.6, 1.3, 0.95), there)
	solid(there * Vector3(0, 1.4, 3.36), Vector3(1.05, 1.1, 0.7), there)


## What the mill had no room for got a roof of its own, under the gallery where it is dry anyway. It was made with a roof as they make them on their house.
func _mill_store() -> void:
	const WIDE := 2.3
	const FRONT := 4.55
	var high := func(at: Vector2) -> float: return 1.98 - (at.y - 3.1) * 0.5
	for side: float in [-1.0, 1.0]:
		var x := side * WIDE / 2.0
		beam(Vector3(x, -0.8, FRONT), Vector3(x + off(0.03), high.call(Vector2(0, FRONT)), FRONT), 0.15, 0.15)
		var z := FRONT - 0.07
		while z > 2.95:
			var wide := rng.randf_range(0.16, 0.27)
			board(BOARDS, Vector3(x, -0.4, z - wide / 2.0), Vector3(x, float(high.call(Vector2(0, z - wide / 2.0))) + 0.05, z - wide / 2.0), wide - 0.005, 0.028, Vector3.BACK)
			z -= wide
	beam(Vector3(-WIDE / 2.0 - 0.15, high.call(Vector2(0, FRONT)), FRONT), Vector3(WIDE / 2.0 + 0.15, high.call(Vector2(0, FRONT)) - 0.02, FRONT), 0.14, 0.13)
	beam(Vector3(0.12, -0.5, FRONT), Vector3(0.1, high.call(Vector2(0, FRONT)), FRONT), 0.12, 0.13)
	var x := -WIDE / 2.0 + 0.08
	while x < WIDE / 2.0 - 0.1:
		var wide := minf(rng.randf_range(0.17, 0.27), WIDE / 2.0 - 0.06 - x)
		# The door was a shutter of the mill, and is as high as that was.
		var is_door := x > 0.12 and x < 0.9
		board(PAINT if is_door else BOARDS, Vector3(x + wide / 2.0, 0.06 if is_door else -0.4, FRONT + (0.035 if is_door else 0.0)), Vector3(x + wide / 2.0, 1.12 if is_door else float(high.call(Vector2(0, FRONT))), FRONT + (0.035 if is_door else 0.0)), wide - 0.006, 0.028, Vector3.RIGHT)
		x += wide
	for y: float in [0.3, 0.9]:
		board(PAINT, Vector3(0.16, y, FRONT + 0.06), Vector3(1.02, y + 0.03, FRONT + 0.06), 0.1, 0.022)
	_at_place(Transform3D(Basis.IDENTITY, Vector3(0, 0, 3.9)), func() -> void:
		thatch(Vector2(WIDE / 2.0 + 0.24, 0.98), func(at: Vector2) -> float: return float(high.call(at + Vector2(0, 3.9))) + 0.25 + 0.03 * sin(at.x * 3.4) - 0.05 * smoothstep(0.6, 1.0, at.y), 0.2))
	solid(Vector3(0, 0.75, 3.75), Vector3(WIDE + 0.1, 2.3, 1.7))


func _mill_cap(hub: float, top: float, newer: int) -> void:
	# A boat that lies upside down, painted, so that it is seen from the coast.
	var rings := []
	for i in 9:
		var t := i / 8.0
		var broad := 1.86 * pow(maxf(1.0 - t * t, 0.0), 0.56) + 0.05
		rings.append([UP * (top - 0.1 + 1.95 * sin(t * PI / 2.0)) + Vector3(off(0.02), 0, off(0.02)), Vector3.RIGHT * broad * 0.94, Vector3.BACK * (broad * 1.16)])
	_loft(PAINT, rings, 18)
	# Laths hold down what the wind would take.
	for i in 7:
		var turn := TAU * (i + 0.3) / 7.0 + off(0.12)
		var along := PackedVector3Array()
		for k in 6:
			var ring: Array = rings[k + 1]
			along.append((ring[0] as Vector3) + ((ring[1] as Vector3) * sin(turn) + (ring[2] as Vector3) * cos(turn)) * 1.012)
		skin.timber(PAINT, along, 0.09, 0.05, Vector3(sin(turn), 0.3, cos(turn)).normalized())
	# It leaked there.
	part(newer, {}, func() -> void:
		for i in 4:
			var turn := 1.35 + 0.16 * i
			var from: Array = rings[1]
			var to: Array = rings[4 - i % 2]
			var out := func(ring: Array) -> Vector3: return (ring[0] as Vector3) + ((ring[1] as Vector3) * sin(turn) + (ring[2] as Vector3) * cos(turn)) * 1.03
			board(BOARDS, out.call(from), out.call(to), 0.3 + off(0.03), 0.03, Vector3(cos(turn), 0, -sin(turn))))
	lathe(TAR, UP * (top - 0.16), [Vector2(1.7, 0.0), Vector2(1.98, 0.02), Vector2(2.0, 0.17), Vector2(1.8, 0.2)], 18)
	lathe(BRASS, UP * (top + 1.84), [Vector2(0.05, 0.0), Vector2(0.04, 0.28), Vector2(0.13, 0.36), Vector2(0.16, 0.47), Vector2(0.11, 0.58), Vector2(0.03, 0.62), Vector2(0.0, 0.9)], 10)
	# The breast, out of which the axle comes.
	for i in 6:
		board(PAINT, Vector3((i - 2.5) * 0.25, hub - 0.84 + off(0.04), 1.95), Vector3((i - 2.5) * 0.25, hub + 0.62 - 0.05 * absf(i - 2.5) + off(0.03), 1.79), 0.246, 0.3, Vector3.RIGHT)
	pole(IRON, PackedVector3Array([Vector3(0, hub, 1.6), Vector3(0, hub + 0.13, 2.75)]), [0.24, 0.21], 12)


func _mill_door(there: Basis, away: float) -> void:
	var out := there.z
	for i in 6:
		var x := (i - 2.5) * 0.2
		board(PAINT, there.x * x + out * (away + 0.1) + UP * 0.1, there.x * x + out * (away + 0.04) + UP * 2.14, 0.19, 0.05, there.x)
	for side: float in [-1.0, 1.0]:
		beam(there.x * side * 0.7 + out * (away + 0.06) - UP * 0.2, there.x * side * 0.69 + out * (away + 0.0) + UP * 2.3, 0.2, 0.3, out)
	beam(there.x * -0.9 + out * away + UP * 2.3, there.x * 0.9 + out * away + UP * 2.32, 0.24, 0.34, out)
	for y: float in [0.5, 1.75]:
		box(IRON, out * (away + 0.115) + there.x * -0.12 + UP * y, Vector3(0.82, 0.05, 0.012), there)
	lump(STONE, out * (away + 0.5) + UP * -0.05, Vector3(1.5, 0.3, 0.7), 0.06, 0.02, there)
	solid(out * (away + 0.5) + UP * -0.05, Vector3(1.4, 0.26, 0.66), there)


## Behind boards is one that broke.
func _mill_window(there: Transform3D, is_shut := false) -> void:
	if is_shut:
		for i in 3:
			board(BOARDS, there * Vector3(-0.36, -0.24 + 0.24 * i + off(0.02), 0.1), there * Vector3(0.36, -0.24 + 0.24 * i + off(0.05), 0.1), 0.21, 0.022, there.basis.y)
	dark(there * Vector3(0, 0, 0.03), Vector3(0.5, 0.66, 0.04), there.basis)
	for side: float in [-1.0, 1.0]:
		beam(there * Vector3(side * 0.28, -0.4, 0.05), there * Vector3(side * 0.28, 0.4, 0.05), 0.08, 0.08, there.basis.z, PAINT)
		beam(there * Vector3(-0.34, side * 0.37, 0.05), there * Vector3(0.34, side * 0.37, 0.05), 0.08, 0.1, there.basis.z, PAINT)
	beam(there * Vector3(0, -0.34, 0.055), there * Vector3(0, 0.34, 0.055), 0.03, 0.03, there.basis.z, PAINT)
	beam(there * Vector3(-0.26, 0.02, 0.055), there * Vector3(0.26, 0.02, 0.055), 0.03, 0.03, there.basis.z, PAINT)


## What one stands on to put the cloth on the sails: boards on struts, and a rail that somebody leaned on too often. A stretch of it came down, and was made anew by somebody who lays boards the other way.
func _mill_gallery(y: float, newer: int) -> void:
	const PARTS := 14
	const NEW: Array[int] = [2, 3, 4, 5]
	var turns := PackedFloat32Array()
	for i in PARTS:
		turns.append(TAU * (i + off(0.16)) / PARTS)
	turns.append(turns[0] + TAU)
	for i in PARTS:
		if i not in NEW:
			_gallery_part(turns[i], turns[i + 1], y, i)
	part(newer, {"built": "sawn"}, func() -> void:
		for i in NEW:
			_gallery_new(turns[i], turns[i + 1], y, i == NEW[-1]))


static func _way_round(turn: float, away: float, up: float) -> Vector3:
	return Vector3(sin(turn) * away, up, cos(turn) * away)


## The bearer of the gallery at [param a], with what holds that up and a post of the rail on it.
func _gallery_post(a: float, y: float, thick: float, leans: float, high: float) -> void:
	var across := Vector3(cos(a), 0, -sin(a))
	beam(_way_round(a, 2.4, y), _way_round(a, 4.05 + off(0.06), y + 0.02), 0.11 * thick, 0.13 * thick, across)
	beam(_way_round(a, 2.9, y - 1.02 + off(0.12)), _way_round(a, 3.86, y - 0.06), 0.1 * thick, 0.1 * thick, across)
	beam(_way_round(a, 3.94, y - 0.1), _way_round(a + leans * 0.3, 3.97 + leans, y + high), 0.08 * thick, 0.08 * thick, _way_round(a, 1.0, 0.0))


func _gallery_part(a: float, b: float, y: float, i: int) -> void:
	var middle := (a + b) / 2.0
	for k in 4:
		var away := 2.86 + 0.34 * k
		board(BOARDS, _way_round(a - 0.006, away, y + 0.1 + off(0.008)), _way_round(b + 0.006, away, y + 0.1 + off(0.008)), 0.32 + off(0.015), 0.04, _way_round(middle, 1.0, 0.0))
	_gallery_post(a, y, 1.0, off(0.05), 1.05 + off(0.03))
	for up: float in [0.56, 1.0]:
		if i == 9 and up < 0.8:
			continue
		if i == 12:
			# That one broke too, and a rope is as good.
			rope(_way_round(a, 3.97, y + up), _way_round(b, 3.97, y + up), 0.017, 0.05)
			continue
		pole(TIMBER, PackedVector3Array([_way_round(a, 3.96, y + up + off(0.03)), _way_round(middle, 3.94, y + up - 0.03), _way_round(b, 3.96, y + up + off(0.03))]), [0.034, 0.03], 6)


func _gallery_new(a: float, b: float, y: float, is_last: bool) -> void:
	var count := 6
	for k in count:
		var turn := lerpf(a, b, (k + 0.5) / count)
		board(BOARDS, _way_round(turn, 2.66, y + 0.1 + 0.006 * (k % 2)), _way_round(turn, 4.04 + off(0.05), y + 0.1 + 0.006 * (k % 2)), 3.5 * (b - a) / count, 0.04, Vector3(cos(turn), 0, -sin(turn)))
	for one: float in [a, b] if is_last else [a]:
		_gallery_post(one, y, 1.15, 0.0, 0.98)
	for up: float in [0.5, 0.95]:
		beam(_way_round(a - 0.02, 3.93, y + up), _way_round(b + 0.02, 3.93, y + up), 0.1, 0.035, _way_round((a + b) / 2.0, 1.0, 0.0))


## The beam at the back of the cap, held by two others, with a rope round a winch at its foot. It split once, and was bound; one of the two that hold it is not the one it was made with.
func _mill_tail(hub: float, top: float, newer: int) -> void:
	var low := Vector3(0, 1.15, -6.6)
	var bend := Vector3(0.07, (top + 2.0) / 2.0, -4.4)
	pole(TIMBER, PackedVector3Array([Vector3(0, top + 0.9, -1.7), bend, low]), [0.13, 0.15, 0.16], 8)
	part(newer, {}, func() -> void: beam(bend.lerp(low, 0.12) + Vector3(0.17, 0.05, 0), bend.lerp(low, 0.52) + Vector3(0.17, 0.05, 0), 0.12, 0.1, Vector3.RIGHT))
	for i in 8:
		ring(ROPE, bend.lerp(low, 0.17 + 0.012 * i + (0.2 if i > 3 else 0.0)) + Vector3(0.07, 0.02, 0), 0.24, 0.02, low - bend)
	for side: float in [-1.0, 1.0]:
		var path := PackedVector3Array([Vector3(side * 1.75, top + 0.2, -0.7), Vector3(side * 0.95, (top + 2.2) / 2.0 + 0.2, -3.9), low + Vector3(side * 0.14, 0.35, 0.3)])
		if side > 0.0:
			part(newer, {}, func() -> void: beam(path[0], path[2], 0.13, 0.11, Vector3.RIGHT))
		else:
			pole(TIMBER, path, [0.09, 0.08], 7)
	pole(TIMBER, PackedVector3Array([low + Vector3(-0.5, 0.05, 0), low + Vector3(0.5, 0.07, 0)]), [0.12, 0.12], 9)
	for i in 4:
		var turn := TAU * i / 4.0 + 0.3
		pole(TIMBER, PackedVector3Array([low + Vector3(0.55, 0.06, 0), low + Vector3(0.56, 0.06 + 0.5 * sin(turn), 0.5 * cos(turn))]), [0.026, 0.02], 5)
	for i in 4:
		ring(ROPE, low + Vector3(-0.3 + 0.06 * i, 0.06, 0), 0.14, 0.02, Vector3.RIGHT)
	var post := low + Vector3(-1.5, -1.15, -0.5)
	pole(TIMBER, PackedVector3Array([post - UP * 0.5, post + UP * 0.62]), [0.1, 0.08], 8)
	rope(low + Vector3(-0.24, 0.02, -0.12), post + UP * 0.5, 0.018, 0.1)
	solid_round(post, 0.2, 0.7)
	solid(low - UP * 0.35, Vector3(1.1, 1.6, 0.45))


## The four sails, which go round the middle: each a beam with a lattice that is turned a little, with cloth on it. They came with the cap, so many [param years] ago, and had their own luck since: one is half rolled up, one was
## mended with a tablecloth, one lost some of its bars at the tip, and one is [param newer].
func _sails(long: float, years: int, newer: int) -> void:
	lathe(IRON, Vector3(0, 0, -0.3), [Vector2(0.0, 0.0), Vector2(0.34, 0.0), Vector2(0.36, 0.14), Vector2(0.3, 0.5), Vector2(0.12, 0.62), Vector2(0.0, 0.64)], 12, Vector3.BACK)
	for i in 4:
		part(newer if i == 3 else years, {}, _sail.bind(i, long))


func _sail(i: int, whole: float) -> void:
	var long: float = whole - [0.0, 0.12, 0.05, 0.22][i]
	var broad: float = [1.6, 1.52, 1.64, 1.7][i]
	var turn: float = TAU * i / 4.0 + [0.0, 0.025, -0.02, 0.01][i]
	var way := Vector3(cos(turn), sin(turn), 0)
	var side := Vector3(-sin(turn), cos(turn), 0)
	var deep := 0.16 if i % 2 else -0.05
	var at := func(r: float, s: float) -> Vector3:
		# Steep near the middle and nearly flat at the tip, as the sails of mills are.
		var twist := lerpf(0.36, 0.06, r / long)
		return way * r + side * s * cos(twist) + Vector3(0, 0, deep - s * sin(twist))
	pole(TIMBER, PackedVector3Array([at.call(0.0, 0.0), at.call(long * 0.5, 0.0) + Vector3(0, 0, 0.05) + side * off(0.04), at.call(long, 0.0)]), [0.15, 0.065], 6)
	var starts := 1.55
	var gap: float = [0.46, 0.46, 0.5, 0.4][i]
	var bars := ceili((long - 0.05 - starts) / gap)
	var tip := starts + gap * (bars - 1)
	for k in bars:
		var r := starts + gap * k + off(0.02)
		# Two went when it hit something, and a third is half as long.
		if i == 0 and k in [bars - 3, bars - 2]:
			continue
		var until := broad * (0.5 if i == 0 and k == bars - 4 else 1.0)
		beam(at.call(r, -0.36), at.call(r + off(0.03), until), 0.045, 0.045, Vector3.BACK)
	for s: float in [-0.34, 0.55, 1.08, broad - 0.02]:
		beam(at.call(1.5, s), at.call(tip - (gap * 2.0 + 0.2 if i == 0 and s > 1.0 else 0.0), s), 0.05, 0.035, Vector3.BACK)
	# The boards along its front, and the cloth behind them.
	if i == 1:
		board(BOARDS, at.call(1.5, -0.17) + Vector3(0, 0, 0.03), at.call(3.4, -0.17) + Vector3(0, 0, 0.03), 0.3, 0.02, side)
		part(2, {}, func() -> void: board(BOARDS, at.call(3.32, -0.19) + Vector3(0, 0, 0.05), at.call(tip, -0.17) + Vector3(0, 0, 0.05), 0.34, 0.02, side))
	else:
		board(BOARDS, at.call(1.5, -0.17) + Vector3(0, 0, 0.03), at.call(tip, -0.17) + Vector3(0, 0, 0.03), 0.3, 0.02, side)
	var until: float = [0.72, 0.97, 0.52, 1.0][i]
	# Cloth is rolled up from the tip; but that of the first was cut off there.
	var end := tip - (gap * 2.0 if i == 0 else 0.0)
	var on := skin.surface(SAILCLOTH)
	var first := on.vertices.size()
	_sail_cloth(at, end, until, broad)
	if i == 1:
		# A patch of another colour: a tablecloth, by the look of it.
		stain(SAILCLOTH, first, Color(0.62, 0.3, 0.2), func(there: Vector3) -> float: return 0.7 if there.dot(way) > 3.3 and there.dot(way) < 4.7 and there.dot(side) > 0.5 else 0.0)
	elif i == 0:
		stain(SAILCLOTH, first, Color(0.2, 0.18, 0.15), func(there: Vector3) -> float: return 0.45 * smoothstep(2.0, 5.5, there.dot(way)))
	if until < 0.9:
		var from := end - (end - 1.6) * until
		pole(SAILCLOTH, PackedVector3Array([at.call(from, 0.05) + Vector3(0, 0, 0.1), at.call(from - 0.06, 0.8) + Vector3(0, 0, 0.12), at.call(from, broad - 0.05) + Vector3(0, 0, 0.1)]), [0.1, 0.12, 0.09], 7)


func _sail_cloth(at: Callable, tip: float, until: float, broad: float) -> void:
	var along := 14
	var on := skin.surface(SAILCLOTH)
	for side: float in [-1.0, 1.0]:
		var rows: Array[PackedInt32Array] = []
		var own := skin.piece()
		for i in along + 1:
			var r := lerpf(tip - (tip - 1.6) * until, tip, float(i) / along)
			var row := PackedInt32Array()
			for k in 5:
				var s := lerpf(0.0, broad, k / 4.0)
				# It bellies between the bars.
				var there: Vector3 = at.call(r, s) + Vector3(0, 0, 0.035 + 0.05 * sin(PI * k / 4.0) + 0.006 * side)
				row.append(on.add(there, Vector3(0, 0, side), Vector3.RIGHT, Vector2(r, s), 0.0, own))
			rows.append(row)
		for i in along:
			for k in 4:
				skin._two(on, [rows[i][k], rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k]], Vector3(0, 0, side))


## A millstone: "as" a "table" on three stones, a "step" that is broken, one that "lies", or the small one of a "grave", with the "text" cut in it.
func _millstone(how: Dictionary) -> void:
	var as_what: String = how.get("as", "lies")
	var half: float = float(how.get("wide", {"table": 1.35, "step": 1.25, "grave": 0.52}.get(as_what, 1.2))) / 2.0
	var thick := half * 0.3
	match as_what:
		"table":
			for i in 3:
				var turn := TAU * i / 3.0 + off(0.3)
				lump(STONE, Vector3(cos(turn) * half * 0.5, 0.2, sin(turn) * half * 0.5), Vector3(0.34 + off(0.05), 0.92, 0.32), 0.07, 0.03, Basis(UP, turn))
			_stone_wheel(Transform3D(Basis(Vector3.RIGHT, off(0.025)), UP * 0.64), half, thick, TAU)
			solid_round(UP * -0.1, half * 2.0, 0.72 + thick)
		"step":
			# Half of it, with the break at the wall.
			_stone_wheel(Transform3D(Basis(UP, PI / 2.0), Vector3(0, -0.02, 0)), half, thick, PI * 1.08)
			solid(Vector3(0, 0.02, half * 0.45), Vector3(half * 1.9, thick * 1.6, half * 0.95))
		"grave":
			_stone_wheel(Transform3D(Basis(Vector3.RIGHT, PI / 2.0 - 0.16), Vector3(0, half * 0.86, 0)), half, half * 0.34, TAU)
			cut(how.get("text", ""), Transform3D(Basis(Vector3.RIGHT, -0.16), Vector3(0, half * 1.28, half * 0.34 - 0.028)), Vector2(half * 1.5, half * 0.5), how.get("letters", 0.07), Color(0.1, 0.09, 0.08))
			solid(Vector3(0, half * 0.8, 0), Vector3(half * 1.8, half * 1.8, half * 0.5))
		_:
			_stone_wheel(Transform3D(Basis(Vector3.RIGHT, off(0.03)), UP * -0.04), half, thick, TAU)
			solid_round(UP * -0.1, half * 2.0, thick + 0.08)


## A round stone with a hole and furrows in its top, which is the +Y of [param there]; only [param share] radians of it, when it broke.
func _stone_wheel(there: Transform3D, half: float, thick: float, share: float) -> void:
	var whole := share > TAU - 0.01
	var parts := 22 if whole else 12
	var hole := half * 0.2
	var at := func(turn: float, away: float, y: float) -> Vector3:
		return there * Vector3(cos(turn) * away, y, sin(turn) * away)
	var own := skin.piece()
	for i in parts:
		var a := share * i / parts
		var b := share * (i + 1) / parts
		var rough := 1.0 if whole else 1.0 + off(0.03)
		for y: float in [thick, 0.0]:
			var looks := there.basis.y * (1.0 if y > 0.0 else -1.0)
			skin.face(CUT_STONE, PackedVector3Array([at.call(a, hole, y), at.call(b, hole, y), at.call(b, half - 0.02, y), at.call(a, half - 0.02, y)]), looks, there.basis.x, Vector3.ZERO, HouseSkin.SEEN, 0.0, PackedVector3Array(), own)
		for one: Array in [[half, 1.0], [hole, -1.0]]:
			var out := (at.call((a + b) / 2.0, 1.0, 0.0) as Vector3) - there.origin
			skin.face(CUT_STONE, PackedVector3Array([at.call(a, one[0] * rough, 0.0), at.call(b, one[0] * rough, 0.0), at.call(b, float(one[0]) * rough - 0.02 * float(one[1]), thick), at.call(a, float(one[0]) * rough - 0.02 * float(one[1]), thick)]), out * float(one[1]), there.basis.y, Vector3.ZERO, HouseSkin.SEEN, 0.0, PackedVector3Array(), own)
	if not whole:
		for turn: float in [0.0, share]:
			var out := (at.call(turn + (-PI / 2.0 if turn == 0.0 else PI / 2.0), 1.0, 0.0) as Vector3) - there.origin
			skin.face(CUT_STONE, PackedVector3Array([at.call(turn, hole, 0.0), at.call(turn, half, 0.0), at.call(turn, half, thick), at.call(turn, hole, thick)]), out, there.basis.y, Vector3.ZERO, HouseSkin.SEEN)
	tint(Color(0.3, 0.28, 0.25), func() -> void:
		for i in 9 if whole else 5:
			var turn := share * (i + 0.5) / (9 if whole else 5)
			pole(MATTE, PackedVector3Array([at.call(turn, hole * 1.3, thick - 0.004), at.call(turn + 0.24, half * 0.94, thick - 0.004)]), [0.011, 0.008], 4, false), 0.1)


# -- Corn ------------------------------------------------------------------------------------

## A sack that was filled and tied, its foot at [param foot], as if it "sags".
func _sack(foot: Vector3, high: float, turned: float, leans := Vector3.ZERO, color := SACK) -> void:
	var there := Basis(UP, turned)
	var wide := high * rng.randf_range(0.3, 0.35)
	var rings := []
	for one: Vector2 in [Vector2(0.72, 0.0), Vector2(1.0, 0.07), Vector2(1.08, 0.25), Vector2(1.0, 0.5), Vector2(0.9, 0.7), Vector2(0.56, 0.82), Vector2(0.2, 0.87), Vector2(0.3, 0.96), Vector2(0.24, 1.0)]:
		var lop := 1.0 + off(0.05)
		rings.append([foot + UP * one.y * high + leans * one.y * one.y, there.x * wide * one.x * lop, there.z * wide * one.x * 0.78])
	tint(color.darkened(rng.randf() * 0.14), func() -> void: _loft(MATTE, rings, 11))
	ring(ROPE, foot + UP * 0.87 * high + leans * 0.76, wide * 0.21, 0.012)


## Sacks of grain: "count" of them, standing together and against each other, and some that lie on those. "rack": on boards, off the wet.
func _sacks(how: Dictionary) -> void:
	var count: int = how.get("count", 5)
	var up := 0.0
	if how.get("rack", false):
		up = 0.24
		for x: float in [-0.9, 0.0, 0.9]:
			lump(STONE, Vector3(x, 0.02, 0), Vector3(0.2, 0.24, 0.8), 0.04, 0.02)
		for z in 4:
			board(BOARDS, Vector3(-1.2 + off(0.04), 0.19, -0.36 + 0.24 * z), Vector3(1.2 + off(0.04), 0.19, -0.36 + 0.24 * z), 0.2, 0.035, Vector3.BACK)
		solid(Vector3(0, 0.1, 0), Vector3(2.4, 0.22, 0.95))
	var stands := mini(count, 5)
	var from := -0.24 * (stands - 1)
	for i in stands:
		var x := from + 0.48 * i + off(0.05)
		var high := rng.randf_range(0.86, 1.0)
		_sack(Vector3(x, up - 0.02, off(0.1)), high, off(0.5), Vector3(off(0.1), 0, -0.05 - rng.randf() * 0.07))
	for i in count - stands:
		# These were laid before them, or on top.
		var x := from + 0.55 * i + 0.15
		var across := Vector3(1, 0, off(0.25)).normalized()
		var rings := []
		var foot := Vector3(x, up + (0.17 if i % 2 else 1.02), 0.42 if i % 2 else 0.0)
		for one: Vector2 in [Vector2(0.5, 0.0), Vector2(0.95, 0.08), Vector2(1.05, 0.4), Vector2(0.95, 0.72), Vector2(0.4, 0.85), Vector2(0.2, 0.89), Vector2(0.3, 1.0)]:
			rings.append([foot + across * (one.y - 0.45) * 0.9 - UP * 0.05 * sin(PI * one.y), UP * 0.17 * one.x, Vector3.BACK * 0.25 * one.x])
		tint(SACK.darkened(rng.randf() * 0.12), func() -> void: _loft(MATTE, rings, 10))
	solid(Vector3(0, up + 0.42, 0), Vector3(0.48 * stands + 0.1, 0.88, 0.5))


## The scales of a corn merchant, under a roof on posts: a beam of iron with a board on chains at each end, and the "weights" in a row, of iron (12), and the one that is a stone.
func _weighing(how: Dictionary) -> void:
	var half := Vector2(2.1, 1.35)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var at := Vector3(x * half.x, 0, z * half.y)
			lump(STONE, at + UP * 0.02, Vector3(0.36, 0.3, 0.36), 0.06, 0.02)
			beam(at + UP * 0.15, at + Vector3(off(0.03), 2.5, off(0.03)), 0.16, 0.16)
			solid(at + UP * 1.2, Vector3(0.2, 2.6, 0.2))
			for way: Vector3 in [Vector3(-x, 0, 0), Vector3(0, 0, -z)]:
				beam(at + UP * 1.85, at + way * 0.62 + UP * 2.45, 0.09, 0.1, way.cross(UP))
	for z: float in [-1.0, 1.0]:
		beam(Vector3(-half.x - 0.3, 2.52, z * half.y), Vector3(half.x + 0.3, 2.56, z * half.y), 0.17, 0.17, Vector3.BACK)
	for x: float in [-1.0, 0.0, 1.0]:
		beam(Vector3(x * half.x, 2.62, -half.y - 0.1), Vector3(x * half.x, 2.62, half.y + 0.1), 0.16, 0.18, Vector3.RIGHT)
		beam(Vector3(x * half.x, 2.6, 0), Vector3(x * half.x, 3.75, 0), 0.13, 0.13)
	var ridge := 3.95
	thatch(Vector2(half.x + 0.62, half.y + 0.55), func(at: Vector2) -> float: return ridge - absf(at.y) * 0.72 - 0.05 * cos(at.x * 1.3) + 0.05 * exp(-pow(at.y / 0.2, 2.0)), 0.22)
	# The beam, which is a little down on one side, as somebody left something on it.
	var middle := Vector3(0, 1.98, 0)
	var tips := 0.05
	pole(IRON, PackedVector3Array([Vector3(0, 2.55, 0), Vector3(0, 2.0, 0)]), [0.022, 0.022], 6)
	lathe(BRASS, middle + Vector3(0, 0, -0.05), [Vector2(0.0, 0.0), Vector2(0.09, 0.0), Vector2(0.09, 0.1), Vector2(0.0, 0.1)], 12, Vector3.BACK)
	var ends: Array[Vector3] = []
	for x: float in [-1.0, 1.0]:
		ends.append(middle + Vector3(x * 1.2, x * tips, 0))
	pole(IRON, PackedVector3Array([ends[0], middle + Vector3(-0.5, 0.05, 0), middle + UP * 0.1, middle + Vector3(0.5, 0.09, 0), ends[1]]), [0.022, 0.034, 0.05, 0.034, 0.022], 7)
	pole(BRASS, PackedVector3Array([middle + Vector3(0, 0.06, 0.06), middle + Vector3(-0.02, 0.42, 0.06)]), [0.016, 0.004], 5)
	for i in 2:
		var pan := ends[i] + Vector3(0, -1.5, 0)
		for x: float in [-0.38, 0.38]:
			for z: float in [-0.38, 0.38]:
				rope(ends[i], pan + Vector3(x, 0.03, z), 0.009, 0.0, IRON)
		for k in 4:
			board(BOARDS, pan + Vector3(-0.44, 0, -0.33 + 0.22 * k), pan + Vector3(0.44, 0, -0.33 + 0.22 * k), 0.21, 0.035, Vector3.BACK)
		solid(pan, Vector3(0.9, 0.12, 0.9))
	_sack(ends[1] + Vector3(0.02, -1.48, 0.0), 0.86, 0.4)
	# The weights, along the back, from the heaviest down. The last is a stone with a dent.
	var count: int = how.get("weights", 12)
	board(BOARDS, Vector3(-1.75, 0.34, -1.2), Vector3(1.75, 0.36, -1.2), 0.3, 0.05, Vector3.BACK)
	for x: float in [-1.5, 0.1, 1.5]:
		lump(STONE, Vector3(x, 0.1, -1.2), Vector3(0.24, 0.46, 0.28), 0.05, 0.02)
	solid(Vector3(0, 0.3, -1.2), Vector3(3.5, 0.7, 0.34))
	var x := -1.66
	for i in count:
		var big := lerpf(0.13, 0.05, float(i) / count)
		x += big + 0.012
		lathe(IRON, Vector3(x, 0.38, -1.2 + off(0.03)), [Vector2(big, 0.0), Vector2(big, big * 1.5), Vector2(big * 0.75, big * 1.75), Vector2(big * 0.25, big * 1.8), Vector2(big * 0.22, big * 2.1), Vector2(big * 0.4, big * 2.25), Vector2(0.0, big * 2.5)], 12)
		x += big + rng.randf_range(0.008, 0.05)
	lump(STONE, Vector3(x + 0.2, 0.47, -1.2), Vector3(0.24, 0.19, 0.2), 0.08, 0.02)


# -- Iron --------------------------------------------------------------------------------------

## A dead tree with a horseshoe nailed on it for each horse that was shod here and is gone: "shoes" of them (70), and the sky through its branches.
func _horseshoe_tree(how: Dictionary) -> void:
	var trunk := PackedVector3Array([Vector3(0, -0.5, 0), Vector3(0.03, 0.5, 0.02), Vector3(-0.06, 1.5, 0.05), Vector3(0.05, 2.5, -0.03), Vector3(0.12, 3.3, 0.02)])
	pole(BARK, trunk, [0.44, 0.34, 0.28, 0.25, 0.2], 11, true, TIMBER)
	var limbs: Array[PackedVector3Array] = [trunk]
	for i in 7:
		var turn := TAU * i * 0.382 + off(0.3)
		var from := trunk[2].lerp(trunk[4], i / 7.0 * 0.95 + 0.05)
		var way := Vector3(cos(turn), rng.randf_range(0.55, 1.15), sin(turn)).normalized()
		var long := rng.randf_range(1.1, 2.1) * (1.0 - 0.06 * i)
		var bent := PackedVector3Array([from, from + way * long * 0.45 + off3(0.06), from + way * long * 0.8 + UP * 0.12 + off3(0.1), from + way * long + UP * 0.34 + off3(0.1)])
		pole(BARK, bent, [0.13, 0.085, 0.055, 0.02], 7)
		limbs.append(bent)
		pole(BARK, PackedVector3Array([bent[1], bent[1] + Vector3(way.z, 0.7, -way.x) * 0.5, bent[1] + Vector3(way.z, 1.0, -way.x) * 0.72 + off3(0.06)]), [0.05, 0.03, 0.01], 5)
	var count: int = how.get("shoes", 70)
	for i in count:
		# The oldest low on the trunk, and the rest wherever there was still room.
		var on_trunk := i < count * 0.6
		var limb: PackedVector3Array = trunk if on_trunk else limbs[1 + i % 7]
		var t := rng.randf_range(0.14, 0.9) * (limb.size() - 1)
		var at := limb[floori(t)].lerp(limb[floori(t) + 1], fmod(t, 1.0))
		var thick := lerpf(0.34, 0.24, t / 4.0) if on_trunk else lerpf(0.115, 0.05, t / 3.0)
		var turn := rng.randf() * TAU
		var out := Vector3(cos(turn), 0, sin(turn))
		var there := Transform3D(Basis(UP.cross(out), UP, out), at + out * (thick + 0.012))
		_shoe_at(there, off(0.5), i % 4 == 0)
	solid_round(UP * -0.2, 0.62, 3.0)


## A horseshoe flat against something, whose +Z is the way out; an old one is brown.
func _shoe_at(there: Transform3D, turn: float, is_old: bool) -> void:
	var path := PackedVector3Array()
	for i in 8:
		var a := lerpf(-0.72, PI + 0.72, i / 7.0) + PI + turn
		path.append(there * Vector3(cos(a) * 0.072, sin(a) * 0.085, 0))
	if is_old:
		tint(RUST, func() -> void: pole(MATTE, path, [0.012, 0.018, 0.012], 4) if path.size() == 3 else pole(MATTE, path, [0.014, 0.016], 4))
	else:
		pole(IRON, path, [0.014, 0.016], 4)


## An anvil on the stump of an oak, with a hammer on it and tongs against it.
func _anvil(_how: Dictionary) -> void:
	pole(BARK, PackedVector3Array([UP * -0.25, UP * 0.1, UP * 0.5]), [0.4, 0.33, 0.31], 12, true, TIMBER)
	for y: float in [0.2, 0.42]:
		ring(IRON, UP * y, 0.335, 0.016)
	box(IRON, Vector3(0, 0.54, 0), Vector3(0.36, 0.08, 0.26))
	box(IRON, Vector3(0, 0.64, 0), Vector3(0.2, 0.14, 0.15))
	lump(IRON, Vector3(0.0, 0.76, 0), Vector3(0.46, 0.13, 0.17), 0.012, 0.003)
	pole(IRON, PackedVector3Array([Vector3(0.2, 0.77, 0), Vector3(0.36, 0.785, 0), Vector3(0.52, 0.815, 0)]), [0.075, 0.055, 0.008], 10)
	board(TIMBER, Vector3(-0.1, 0.84, 0.05), Vector3(0.32, 0.85, 0.2), 0.03, 0.024)
	lump(IRON, Vector3(-0.11, 0.86, 0.045), Vector3(0.07, 0.07, 0.15), 0.01, 0.0, Basis(UP, -0.35))
	for x: float in [0.0, 0.05]:
		pole(IRON, PackedVector3Array([Vector3(-0.42 + x, 0.0, 0.25), Vector3(-0.36 - x * 0.4, 0.42, 0.1), Vector3(-0.35 + x, 0.58, 0.05)]), [0.009, 0.009], 5)
	solid_round(UP * -0.1, 0.68, 0.62)
	solid(Vector3(0.05, 0.72, 0), Vector3(0.8, 0.26, 0.24))


## A grindstone that one sits at, and turns with one's feet; the seat is a saddle's shape by now.
func _grindstone(_how: Dictionary) -> void:
	for x: float in [-0.16, 0.16]:
		beam(Vector3(x, 0.62, -0.5), Vector3(x, 0.58, 1.15), 0.08, 0.09, Vector3.RIGHT)
		for z: float in [-0.42, 0.4]:
			beam(Vector3(x * 1.7, -0.25, z), Vector3(x, 0.66, z * 0.86), 0.08, 0.08)
	beam(Vector3(0, -0.25, 1.05), Vector3(0, 0.56, 1.0), 0.09, 0.09)
	lathe(CUT_STONE, Vector3(-0.055, 0.66, -0.06), [Vector2(0.0, 0.0), Vector2(0.4, 0.0), Vector2(0.415, 0.02), Vector2(0.395, 0.055), Vector2(0.415, 0.09), Vector2(0.4, 0.11), Vector2(0.0, 0.11)], 26, Vector3.RIGHT)
	pole(IRON, PackedVector3Array([Vector3(-0.28, 0.66, -0.06), Vector3(0.24, 0.66, -0.06), Vector3(0.26, 0.55, -0.02), Vector3(0.34, 0.55, -0.02)]), [0.016, 0.016], 6)
	pole(TIMBER, PackedVector3Array([Vector3(0.3, 0.54, -0.02), Vector3(0.3, 0.1, 0.18)]), [0.014, 0.014], 5)
	board(BOARDS, Vector3(0.22, 0.08, -0.1), Vector3(0.22, 0.13, 0.62), 0.16, 0.03, Vector3.RIGHT)
	# The seat, and a can that drips on the stone.
	lump(TIMBER, Vector3(0, 0.67, 0.98), Vector3(0.36, 0.08, 0.3), 0.03, 0.006)
	pole(IRON, PackedVector3Array([Vector3(-0.2, 0.62, -0.42), Vector3(-0.2, 1.2, -0.4), Vector3(0.0, 1.28, -0.2)]), [0.012, 0.01], 5)
	tint(COPPER, func() -> void: lathe(SHINY, Vector3(0.0, 1.16, -0.16), [Vector2(0.02, -0.06), Vector2(0.06, 0.0), Vector2(0.075, 0.14), Vector2(0.0, 0.14)], 10))
	solid(Vector3(0, 0.55, 0.3), Vector3(0.5, 0.9, 1.7))


## Rims for wheels, without wheels: "count" of them (6), leaning on each other and on what is behind them.
func _wheel_rims(how: Dictionary) -> void:
	var count: int = how.get("count", 6)
	var high := 0.0
	for i in count:
		var half := rng.randf_range(0.46, 0.76)
		var lean := 0.2 + 0.035 * i
		var z := 0.1 * i
		var x := off(0.16)
		var there := Basis(Vector3.RIGHT, -lean)
		var middle := Vector3(x, half * cos(lean) - 0.03, z - half * sin(lean) * 0.5)
		var path := PackedVector3Array()
		for k in 25:
			var turn := TAU * k / 24.0
			path.append(middle + there * Vector3(cos(turn) * half, sin(turn) * half, 0))
		if i % 3 == 1:
			tint(RUST, func() -> void: pole(MATTE, path, [0.024, 0.024], 5, false))
		else:
			pole(IRON, path, [0.026, 0.026], 5, false)
		high = maxf(high, half)
	solid(Vector3(0, high * 0.9, 0.1), Vector3(high * 1.7, high * 1.9, 0.14 + 0.1 * count), Basis(Vector3.RIGHT, -0.24))
	leaning.append(PackedVector3Array([Vector3(0, high * 1.3, -high * 0.24), Vector3(0, high * 1.9, -high * 0.34)]))


## Ploughshares that are past mending, stuck in the ground: "count" of them over "long" metres, no two the same.
func _ploughshares(how: Dictionary) -> void:
	var count: int = how.get("count", 7)
	var long: float = how.get("long", 3.6)
	for i in count:
		var x := lerpf(-long / 2.0, long / 2.0, (i + 0.5) / count) + off(long / count * 0.22)
		var high := rng.randf_range(0.42, 0.88)
		var wide := high * rng.randf_range(0.28, 0.42)
		var turn := off(0.6)
		var there := Basis(UP, turn) * Basis(Vector3.BACK, off(0.2))
		var bend := rng.randf_range(0.05, 0.16)
		var foot := Vector3(x, -0.12, off(0.09))
		var rings := []
		for k in 6:
			var t := k / 5.0
			rings.append([foot + there * Vector3(wide * 0.5 * t * t, high * 1.1 * t, bend * sin(t * 2.4)), there.x * (wide * (1.0 - 0.92 * t * t) * 0.5 + 0.008), there.z * 0.016])
		if i % 3 == 0:
			_loft(IRON, rings, 8)
		else:
			tint(RUST.lightened(rng.randf() * 0.12), func() -> void: _loft(MATTE, rings, 8))
		solid(foot + UP * high * 0.55, Vector3(wide, high, 0.06), Basis(UP, turn))


## Daisies of iron, a "count" of them (9) within "wide" metres, made by somebody who was nine. One can see which were the first.
func _iron_daisies(how: Dictionary) -> void:
	var half: float = float(how.get("wide", 1.2)) / 2.0
	var count: int = how.get("count", 9)
	for i in count:
		var turn := i * 2.4 + off(0.3)
		var away := half * sqrt((i + 0.5) / count)
		var foot := Vector3(cos(turn) * away, -0.05, sin(turn) * away)
		var high := rng.randf_range(0.3, 0.56)
		var head := foot + Vector3(off(0.07), high, off(0.07))
		pole(IRON, PackedVector3Array([foot, foot.lerp(head, 0.55) + off3(0.02), head]), [0.007, 0.006], 5)
		var faces := Vector3(off(0.5), 1.0, 0.45 + off(0.3)).normalized()
		var aside := faces.cross(Vector3.RIGHT).normalized()
		var other := faces.cross(aside)
		var petals := 5 + i % 4
		for k in petals:
			var a := TAU * k / petals + off(0.06)
			var way := aside * cos(a) + other * sin(a)
			box(IRON, head + way * 0.055 + faces * 0.008, Vector3(0.075, 0.006, 0.034), Basis(way, faces, way.cross(faces)))
		tint(Color(0.72, 0.5, 0.12), func() -> void: lump(MATTE, head + faces * 0.014, Vector3(0.042, 0.03, 0.042), 0.012, 0.0))


# -- Leather ------------------------------------------------------------------------------------

## The horse of a saddler: of wood, as round as the horses here, with a saddle on it and a chain on one leg, as it was stolen once.
func _wooden_horse(_how: Dictionary) -> void:
	var back := 1.34
	var barrel := []
	for one: Vector3 in [Vector3(-0.78, 0.16, 0.02), Vector3(-0.66, 0.3, 0.0), Vector3(-0.3, 0.36, -0.01), Vector3(0.15, 0.35, -0.03), Vector3(0.5, 0.34, 0.0), Vector3(0.7, 0.24, 0.05), Vector3(0.78, 0.1, 0.06)]:
		barrel.append([Vector3(0, back - 0.3 + one.z, one.x), Vector3.RIGHT * one.y * 0.86, UP * one.y])
	_loft(BOARDS, barrel, 14)
	# The neck and the head are planks, sawn out, one on another; an eye was painted on each side.
	var neck := []
	for one: Array in [[Vector3(0, 1.26, 0.55), 0.3], [Vector3(0, 1.58, 0.8), 0.22], [Vector3(0, 1.86, 0.94), 0.17]]:
		neck.append([one[0], Vector3.RIGHT * 0.1, Vector3(0, -0.5, 0.86) * float(one[1])])
	_loft(TIMBER, neck, 10)
	_loft(TIMBER, [[Vector3(0, 1.97, 0.86), Vector3.RIGHT * 0.07, Vector3(0, 0.1, 0.05)], [Vector3(0, 1.9, 0.98), Vector3.RIGHT * 0.095, Vector3(0, 0.15, 0.08)], [Vector3(0, 1.74, 1.2), Vector3.RIGHT * 0.07, Vector3(0, 0.1, 0.06)], [Vector3(0, 1.63, 1.34), Vector3.RIGHT * 0.06, Vector3(0, 0.07, 0.045)]], 10)
	for side: float in [-1.0, 1.0]:
		pole(TIMBER, PackedVector3Array([Vector3(side * 0.05, 2.0, 0.86), Vector3(side * 0.07, 2.15, 0.84)]), [0.032, 0.006], 5)
		tint(SOOT, func() -> void: lump(MATTE, Vector3(side * 0.096, 1.93, 0.99), Vector3(0.012, 0.035, 0.045), 0.005, 0.0))
		for z: float in [-0.55, 0.5]:
			beam(Vector3(side * 0.34, -0.3, z * 1.12), Vector3(side * 0.18, back - 0.3, z), 0.12, 0.12)
			solid(Vector3(side * 0.26, 0.5, z * 1.05), Vector3(0.16, 1.1, 0.16))
	# A mane and a tail of tow.
	for i in 7:
		tuft(STRAW, Vector3(0, lerpf(1.55, 2.02, i / 6.0), lerpf(0.5, 0.78, i / 6.0)), Vector3(off(0.5), 0.1, -0.5), 0.2, 7, 0.06)
	for i in 4:
		tuft(STRAW, Vector3(off(0.02), back - 0.2, -0.8), Vector3(off(0.15), -1.0, -0.25), 0.72, 8, 0.05)
	# The saddle, which isn't finished.
	tint(LEATHER, func() -> void:
		var seat := []
		for one: Vector3 in [Vector3(-0.32, 0.2, 0.13), Vector3(-0.24, 0.22, 0.09), Vector3(-0.05, 0.16, 0.035), Vector3(0.14, 0.13, 0.05), Vector3(0.24, 0.1, 0.11)]:
			seat.append([Vector3(0, back + 0.05 + one.z, one.x), Vector3.RIGHT * one.y, UP * 0.045])
		_loft(MATTE, seat, 12)
		for side: float in [-1.0, 1.0]:
			_loft(MATTE, [[Vector3(side * 0.17, back + 0.04, 0.0), Vector3(0, 0, 0.27), Vector3(side * 0.02, 0.01, 0)], [Vector3(side * 0.325, back - 0.24, 0.04), Vector3(0, 0, 0.24), Vector3(0.018, 0, 0)], [Vector3(side * 0.35, back - 0.58, 0.08), Vector3(0, 0, 0.14), Vector3(0.014, 0, 0)]], 10)
			pole(MATTE, PackedVector3Array([Vector3(side * 0.345, back - 0.2, 0.0), Vector3(side * 0.375, back - 0.72, 0.02)]), [0.014, 0.014], 5))
	for side: float in [-1.0, 1.0]:
		ring(IRON, Vector3(side * 0.378, back - 0.8, 0.02), 0.062, 0.009, Vector3.RIGHT)
	# The chain, to a ring in the ground.
	var from := Vector3(0.33, 0.14, 0.56)
	for i in 9:
		var t := i / 8.0
		ring(IRON, from.lerp(Vector3(0.95, 0.02, 0.8), t) - UP * 0.09 * sin(PI * t), 0.032, 0.007, Vector3(1, 0, 0.3) if i % 2 else UP)
	solid(Vector3(0, back - 0.3, 0), Vector3(0.6, 0.66, 1.5))
	solid(Vector3(0, 1.7, 0.95), Vector3(0.22, 0.7, 0.6))


## Hides over a beam on two trestles: "count" of them (3), stiff from the tub, each as large as the beast was.
func _hides(how: Dictionary) -> void:
	var count: int = how.get("count", 3)
	var half := 0.62 * count
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			beam(Vector3(x * half, -0.3, z * 0.42), Vector3(x * half, 1.3, z * 0.03), 0.09, 0.09)
		solid(Vector3(x * half, 0.6, 0), Vector3(0.14, 1.2, 0.6))
	pole(TIMBER, PackedVector3Array([Vector3(-half - 0.25, 1.3, 0), Vector3(0, 1.28, 0), Vector3(half + 0.25, 1.31, 0)]), [0.075, 0.07], 8)
	for i in count:
		var x := (i - (count - 1) / 2.0) * 1.12 + off(0.07)
		var color := [Color(0.34, 0.2, 0.11), Color(0.5, 0.36, 0.22), Color(0.23, 0.15, 0.1), Color(0.55, 0.45, 0.32)][(i + rng.randi() % 2) % 4] as Color
		var long := rng.randf_range(0.85, 1.05)
		var chance := rng.randf() * 9.0
		cloth(func(u: float, v: float) -> Vector4:
			# Over the beam in the middle, and with legs at the four corners.
			var s := (v - 0.5) * 2.0
			var legs := 1.0 + 0.3 * smoothstep(0.62, 0.9, absf(s)) * smoothstep(0.2, 0.48, absf(u - 0.5)) - 0.1 * cos(s * PI)
			var falls := absf(s) * long * (0.93 + 0.1 * sin(u * 9.0 + chance) * absf(s) + 0.16 * smoothstep(0.3, 0.5, absf(u - 0.5)) * absf(s))
			return Vector4(x + (u - 0.5) * 0.92 * legs, 1.375 - falls + 0.03 * (1.0 - absf(s)), signf(s) * (0.085 * smoothstep(0.0, 0.1, absf(s)) + 0.07 * absf(s)) + 0.03 * sin(u * 11.0 + chance) * absf(s), 0.01 * absf(s)), 12, 20, color)
	solid(Vector3(0, 0.75, 0), Vector3(half * 2.0, 1.2, 0.3))


## A frame with glass over it, in which beeswax turns white in the sun; "opens" so far.
func _wax_frame(how: Dictionary) -> void:
	var half := Vector2(float(how.get("wide", 1.5)) / 2.0, 0.48)
	var front := 0.3
	var back := 0.52
	for side: float in [-1.0, 1.0]:
		board(BOARDS, Vector3(-half.x, (front if side > 0.0 else back) / 2.0 - 0.06, side * half.y), Vector3(half.x, (front if side > 0.0 else back) / 2.0 - 0.06, side * half.y), (front if side > 0.0 else back) + 0.12, 0.035)
		board(BOARDS, Vector3(side * half.x, 0.17, -half.y), Vector3(side * half.x, 0.11, half.y), 0.52, 0.035)
	var slope := Basis(Vector3.RIGHT, atan2(back - front, half.y * 2.0))
	var there := Transform3D(slope, Vector3(0, (front + back) / 2.0 + 0.04, 0))
	tint(WAX_PALE, func() -> void:
		for i in 9:
			lathe(MATTE, there * Vector3((i % 5 - 2) * half.x * 0.38 + off(0.02), -0.14, (0.2 if i < 5 else -0.2) + off(0.03)), [Vector2(0.0, 0.0), Vector2(0.1, 0.0), Vector2(0.11, 0.03), Vector2(0.0, 0.035)], 10))
	board(BOARDS, there * Vector3(-half.x, -0.17, 0), there * Vector3(half.x, -0.17, 0), half.y * 1.9, 0.02, slope.z)
	for x in 4:
		beam(there * Vector3((x / 1.5 - 1.0) * half.x, 0, -half.y), there * Vector3((x / 1.5 - 1.0) * half.x, 0, half.y), 0.045, 0.035, slope.y, PAINT)
	for z: float in [-1.0, 0.0, 1.0]:
		beam(there * Vector3(-half.x, 0, z * half.y), there * Vector3(half.x, 0, z * half.y), 0.045, 0.035, slope.y, PAINT)
	solid(Vector3(0, 0.22, 0), Vector3(half.x * 2.0, 0.5, half.y * 2.0))


## A standing for one horse, to fit it a saddle: a rail on both sides, worn where they lean.
func _standing(_how: Dictionary) -> void:
	for x: float in [-0.62, 0.62]:
		for z: float in [-1.25, 0.1, 1.3]:
			stick(Vector3(x, -0.55, z), Vector3(x + off(0.03), 1.26 + off(0.04), z + off(0.03)), 0.075, 0.066, BARK, 8)
			solid_round(Vector3(x, 0, z), 0.16, 1.25)
		for y: float in [0.62, 1.14]:
			pole(TIMBER, PackedVector3Array([Vector3(x, y + off(0.02), -1.4), Vector3(x * 1.03, y - 0.03, 0.0), Vector3(x, y + off(0.02), 1.5)]), [0.05, 0.046], 7)
		solid(Vector3(x, 0.9, 0), Vector3(0.1, 0.6, 2.8))
	pole(TIMBER, PackedVector3Array([Vector3(-0.72, 1.06, -1.3), Vector3(0.72, 1.09, -1.3)]), [0.05, 0.05], 7)
	solid(Vector3(0, 1.0, -1.3), Vector3(1.3, 0.3, 0.1))
	ring(IRON, Vector3(0, 0.99, -1.24), 0.05, 0.008, Vector3.BACK)
	heap(STRAW, Vector3(0, -0.02, 0.1), [Vector2(0.6, 0.0), Vector2(0.48, 0.04), Vector2(0.0, 0.05)], 0.3, 14, Vector3(0.9, 1, 1.9))


# -- Bread, cloth and boots ----------------------------------------------------------------------

## A rack on four small wheels, with "loaves" on its shelves, as warm as they came out.
func _bread_rack(how: Dictionary) -> void:
	var half := 0.62
	var high := 1.5
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			beam(Vector3(x * half, 0.17, z * 0.24), Vector3(x * half, high, z * 0.24), 0.06, 0.06)
			_wheel_at(Vector3(x * half, 0.12, z * 0.3), 0.125, 0.04, Basis.IDENTITY, 4)
	var loaves: int = how.get("loaves", 14)
	var shelf := 0
	for y: float in [0.34, 0.74, 1.12, 1.46]:
		for x: float in [-half, half]:
			beam(Vector3(x, y - 0.03, -0.24), Vector3(x, y - 0.03, 0.24), 0.04, 0.035)
		for z: float in [-0.17, 0.0, 0.17]:
			board(BOARDS, Vector3(-half - 0.05, y, z), Vector3(half + 0.05, y, z), 0.13, 0.024, Vector3.BACK)
		if y < 1.4:
			for i in mini(loaves, 5):
				var at := Vector3((i - 2) * 0.235 + off(0.025), y + 0.02, off(0.05))
				var round := (i + shelf) % 3 != 0
				tint(CRUST.darkened(rng.randf() * 0.25), func() -> void: heap(MATTE, at, [Vector2(0.095, 0.0), Vector2(0.115, 0.035), Vector2(0.1, 0.085), Vector2(0.055, 0.118), Vector2(0.0, 0.125)], 0.06, 10, Vector3(1.0, 1.0, 1.0 if round else 1.6)))
			loaves -= 5
		shelf += 1
	pole(TIMBER, PackedVector3Array([Vector3(half + 0.05, 1.3, -0.2), Vector3(half + 0.24, 1.2, -0.2), Vector3(half + 0.24, 1.2, 0.2), Vector3(half + 0.05, 1.3, 0.2)]), [0.018, 0.018], 6)
	solid(Vector3(0, 0.8, 0), Vector3(1.4, 1.6, 0.56))


## A dummy for clothes on one leg, with a coat on it that has one sleeve, and pins.
func _dummy(how: Dictionary) -> void:
	for i in 3:
		var turn := TAU * i / 3.0 + 0.4
		pole(TIMBER, PackedVector3Array([Vector3(0, 0.3, 0), Vector3(cos(turn) * 0.28, 0.0, sin(turn) * 0.28)]), [0.026, 0.02], 6)
	pole(TIMBER, PackedVector3Array([Vector3(0, 0.26, 0), Vector3(0, 0.95, 0)]), [0.03, 0.03], 7)
	var body := []
	for one: Vector2 in [Vector2(0.2, 0.9), Vector2(0.19, 1.05), Vector2(0.155, 1.18), Vector2(0.19, 1.36), Vector2(0.2, 1.46), Vector2(0.14, 1.53), Vector2(0.06, 1.57), Vector2(0.055, 1.64)]:
		body.append([Vector3(0, one.y, 0), Vector3.RIGHT * one.x, Vector3.BACK * one.x * 0.66])
	tint(LINEN.darkened(0.12), func() -> void: _loft(MATTE, body, 12))
	lathe(TIMBER, UP * 1.63, [Vector2(0.05, 0.0), Vector2(0.04, 0.03), Vector2(0.05, 0.07), Vector2(0.0, 0.1)], 9)
	var color := Color(how.get("color", "#3f4a58"))
	cloth(func(u: float, v: float) -> Vector4:
		# Open at the front.
		var turn := lerpf(0.5, TAU - 0.5, u) + PI / 2.0
		var wide := lerpf(0.205, 0.33, smoothstep(0.45, 1.0, v)) * (1.0 - 0.14 * exp(-pow((v - 0.42) / 0.12, 2.0))) * (0.5 + 0.5 * smoothstep(0.0, 0.1, v)) + 0.018 * sin(turn * 8.0) * v
		return Vector4(cos(turn) * wide, 1.55 - 0.98 * v, sin(turn) * wide * 0.72, 0.01 * v), 30, 12, color)
	tint(color.darkened(0.05), func() -> void: _loft(MATTE, [[Vector3(0.17, 1.5, 0), Vector3(0.03, 0.05, 0), Vector3.BACK * 0.07], [Vector3(0.24, 1.36, 0.01), Vector3(0.06, 0.02, 0), Vector3.BACK * 0.065], [Vector3(0.27, 1.0, 0.05), Vector3(0.05, 0.0, 0), Vector3.BACK * 0.055]], 9))
	for i in 11:
		var at := Vector3(off(0.13), rng.randf_range(1.02, 1.48), 0.135)
		pole(BRASS, PackedVector3Array([at - Vector3.BACK * 0.03, at + Vector3(off(0.01), 0.01, 0.025)]), [0.0025, 0.005], 4)
	solid_round(UP * 0.1, 0.42, 1.5)


## A boot for the left foot, as "large" as somebody made it: on the ground, and with "flowers" in it, which the plot plants; or with "hangs" over a door, for a sign.
func _left_boot(how: Dictionary) -> void:
	var size: float = how.get("size", 1.0)
	var color := Color(how.get("color", "#5a3a22"))
	var at := Transform3D(Basis(UP, off(0.3)).scaled(Vector3.ONE * size), Vector3.ZERO)
	if how.get("hangs", false):
		# On an iron arm out of the wall, seen from the side by who comes along.
		at = Transform3D(Basis(UP, PI / 2.0).scaled(Vector3.ONE * size), Vector3(0, -0.52 * size, 0.62))
		pole(IRON, PackedVector3Array([Vector3(0, 0.22, -0.05), Vector3(0, 0.25, 0.5), Vector3(0, 0.2, 1.05)]), [0.02, 0.014], 6)
		pole(IRON, PackedVector3Array([Vector3(0, -0.2, 0.0), Vector3(0, 0.05, 0.3), Vector3(0, 0.23, 0.48)]), [0.012, 0.012], 5)
		for z: float in [0.5, 0.74]:
			pole(IRON, PackedVector3Array([Vector3(0, 0.23, z), Vector3(0, -0.1, z)]), [0.006, 0.006], 4)
	var place := func(x: float, y: float, z: float) -> Vector3: return at * Vector3(x, y, z)
	var ring_of := func(y: float, z: float, wide: float, deep: float) -> Array: return [place.call(0, y, z), at.basis.x * wide, at.basis.z * deep]
	tint(color, func() -> void:
		# The leg, and the foot with a toe that is turned up.
		_loft(MATTE, [ring_of.call(0.44, -0.07, 0.066, 0.075), ring_of.call(0.4, -0.07, 0.062, 0.07), ring_of.call(0.22, -0.065, 0.05, 0.058), ring_of.call(0.12, -0.055, 0.046, 0.068), ring_of.call(0.05, -0.05, 0.044, 0.075)], 12)
		_loft(MATTE, [[place.call(0, 0.075, -0.12), at.basis.x * 0.038, at.basis.y * 0.05], [place.call(0, 0.08, -0.03), at.basis.x * 0.046, at.basis.y * 0.065], [place.call(0.006, 0.062, 0.07), at.basis.x * 0.052, at.basis.y * 0.042], [place.call(0.012, 0.06, 0.13), at.basis.x * 0.044, at.basis.y * 0.032], [place.call(0.014, 0.07, 0.165), at.basis.x * 0.016, at.basis.y * 0.014]], 12))
	tint(SOOT.lightened(0.06), func() -> void:
		lump(MATTE, place.call(0.008, 0.016, 0.06), Vector3(0.1, 0.024, 0.2) * size, 0.01 * size, 0.0, at.basis.orthonormalized())
		lump(MATTE, place.call(0, 0.018, -0.1), Vector3(0.085, 0.036, 0.075) * size, 0.008 * size, 0.0, at.basis.orthonormalized()))
	if not how.get("hangs", false):
		heap(SOIL, place.call(0, 0.39, -0.07), [Vector2(0.06, 0.0), Vector2(0.03, 0.02), Vector2(0.0, 0.025)], 0.1, 9, Vector3.ONE * size)
		if size > 1.5:
			solid(Vector3(0, 0.22 * size, 0), Vector3(0.14, 0.44, 0.3) * size)


## The sign of a shoemaker: the largest boot that he ever made, at his door.
func _boot_sign(how: Dictionary) -> void:
	_left_boot({"hangs": true, "size": how.get("size", 2.1), "color": how.get("color", "#6a4022")})


## A row of lasts, stuck in the ground by the heel: "count" of them (11) over "long" metres. Each is the foot of somebody.
func _lasts(how: Dictionary) -> void:
	var count: int = how.get("count", 11)
	var long: float = how.get("long", 3.2)
	for i in count:
		var x := lerpf(-long / 2.0, long / 2.0, (i + 0.5) / count) + off(long / count * 0.28)
		var size := rng.randf_range(0.75, 1.15)
		var there := Basis(UP, off(0.5)) * Basis(Vector3.RIGHT, off(0.14)) * Basis(Vector3.BACK, off(0.16))
		var foot := Vector3(x, -0.06, off(0.08))
		_loft(TIMBER, [[foot, there.x * 0.03 * size, there.z * 0.034 * size], [foot + there.y * 0.1 * size, there.x * 0.034 * size, there.z * 0.045 * size], [foot + there * Vector3(0, 0.2, 0.01) * size, there.x * 0.045 * size, there.z * 0.03 * size], [foot + there * Vector3(0.006, 0.29, 0.02) * size, there.x * 0.038 * size, there.z * 0.022 * size], [foot + there * Vector3(0.01, 0.335, 0.03) * size, there.x * 0.012 * size, there.z * 0.01 * size]], 9)
	solid(Vector3(0, 0.1, 0), Vector3(long, 0.3, 0.1))


# -- The fair ---------------------------------------------------------------------------------------

## The booth of somebody who takes bets, folded, with a cloth over it, on which the "text" says what it is not.
func _booth(how: Dictionary) -> void:
	var half := Vector3(0.95, 1.3, 0.42)
	# What sticks out below: trestles, a pole with a stripe, and a wheel of fortune that nobody was to see.
	for x: float in [-0.7, 0.72]:
		beam(Vector3(x, -0.1, 0.3), Vector3(x * 0.95, 1.1, 0.1), 0.07, 0.07)
		beam(Vector3(x, -0.1, -0.3), Vector3(x * 0.95, 1.1, -0.1), 0.07, 0.07)
	_wheel_at(Vector3(0.55, 0.42, 0.47), 0.4, 0.05, Basis(Vector3.RIGHT, -0.1), 12, PAINT)
	pole(PAINT, PackedVector3Array([Vector3(-1.25, 0.9, -0.1), Vector3(1.28, 1.02, 0.05)]), [0.035, 0.035], 7)
	var chance := rng.randf() * 9.0
	var hump := func(x: float, z: float) -> float:
		return half.y * (1.0 + 0.05 * sin(x * 3.1 + chance) - 0.1 * pow(absf(x) / half.x, 2.0) - 0.05 * pow(absf(z) / half.z, 2.0))
	# The cloth: over the top, and down to a hand above the ground.
	cloth(func(u: float, v: float) -> Vector4:
		var s := (v - 0.5) * 2.0
		var x := (u - 0.5) * 2.0 * half.x * 1.06
		var over := 0.3
		if absf(s) < over:
			var z := s / over * half.z
			return Vector4(x, float(hump.call(x, z)) + 0.02, z, 0.0)
		var falls := (absf(s) - over) / (1.0 - over)
		var low: float = (hump.call(x, half.z) as float) + 0.02
		var hem := 0.3 + 0.08 * sin(u * 7.0 + chance)
		return Vector4(x * (1.0 + 0.05 * falls), lerpf(low, hem, falls), signf(s) * (half.z + 0.1 * falls + 0.03 * falls * sin(u * 15.0 + chance)), 0.012 * falls), 18, 22, Color(0.55, 0.49, 0.37))
	for side: float in [-1.0, 1.0]:
		cloth(func(u: float, v: float) -> Vector4:
			var z := (u - 0.5) * 2.0 * half.z
			return Vector4(side * half.x * (1.06 + 0.05 * v), lerpf(float(hump.call(side * half.x, z)) + 0.02, 0.4, v), z * (1.0 - 0.1 * v), 0.01 * v), 6, 8, Color(0.55, 0.49, 0.37).darkened(0.06))
	# On a rope round it, so that it can be read.
	say(how.get("text", "POTATOES"), Transform3D(Basis(Vector3.RIGHT, -0.09), Vector3(-0.05, 0.92, half.z + 0.105)), Vector2(1.7, 0.34), how.get("letters", 0.2), how.get("hand", "brush"), "paint", Color(0.16, 0.1, 0.06))
	solid(Vector3(0, 0.68, 0), Vector3(2.0, 1.36, 0.95))


## The bell of the fair, in an iron bracket on a wall, with a rope that "falls" down so far with knots in it.
func _fair_bell(how: Dictionary) -> void:
	pole(IRON, PackedVector3Array([Vector3(0, 0.1, -0.04), Vector3(0, 0.16, 0.24), Vector3(0, 0.1, 0.5)]), [0.026, 0.02], 7)
	pole(IRON, PackedVector3Array([Vector3(0, -0.28, 0.0), Vector3(0, -0.1, 0.2), Vector3(0, 0.12, 0.3)]), [0.016, 0.016], 6)
	_bell(Vector3(0, 0.07, 0.42), 0.17)
	var falls: float = how.get("falls", 1.5)
	var low := Vector3(0.03, -0.24 - falls, 0.16)
	rope(Vector3(0, -0.24, 0.42), low, 0.011)
	for i in 4:
		lump(ROPE, Vector3(0, -0.24, 0.42).lerp(low, 0.4 + 0.2 * i), Vector3(0.045, 0.06, 0.045), 0.018, 0.004)


## Soles that didn't do, thrown on a heap: "count" of them (34).
func _soles(how: Dictionary) -> void:
	var count: int = how.get("count", 34)
	for i in count:
		var share := float(i) / count
		var wide := 0.42 * sqrt(1.0 - share * 0.75)
		var turn := rng.randf() * TAU
		var at := Vector3(cos(turn) * wide * rng.randf(), 0.012 + 0.2 * share, sin(turn) * wide * rng.randf())
		var lies := Basis(UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, off(0.3)) * Basis(Vector3.BACK, off(0.3))
		var size := rng.randf_range(0.8, 1.15)
		var worn := Color(0.3, 0.19, 0.11).lerp(Color(0.44, 0.33, 0.22), rng.randf())
		tint(worn, func() -> void:
			_loft(MATTE, [[at + lies * Vector3(0, 0, -0.13) * size, lies.x * 0.022 * size, lies.y * 0.006], [at + lies * Vector3(0, 0, -0.09) * size, lies.x * 0.034 * size, lies.y * 0.007], [at + lies * Vector3(0.002, 0, 0.0) * size, lies.x * 0.026 * size, lies.y * 0.006], [at + lies * Vector3(0.006, 0, 0.08) * size, lies.x * 0.044 * size, lies.y * 0.006], [at + lies * Vector3(0.004, 0, 0.14) * size, lies.x * 0.02 * size, lies.y * 0.005]], 8))
	solid_round(UP * 0.0, 0.34, 0.22)


## Ropes with a knot in them every so far, by which a field or a horse is measured, hung on pegs in the wall: "count" of them (2), which fall so far ("falls", 1.4).
func _knot_ropes(how: Dictionary) -> void:
	var count: int = how.get("count", 2)
	var falls: float = how.get("falls", 1.4)
	for i in count:
		var x := (i - (count - 1) / 2.0) * 0.62 + off(0.05)
		pole(TIMBER, PackedVector3Array([Vector3(x, 0, -0.06), Vector3(x + off(0.01), 0.035, 0.13)]), [0.017, 0.014], 6)
		for turn in 3:
			var wide := 0.15 + 0.022 * turn + off(0.012)
			var low := falls * (0.62 + 0.16 * turn) * rng.randf_range(0.92, 1.05)
			var path := PackedVector3Array()
			for k in 13:
				var t := k / 12.0
				path.append(Vector3(x - wide * sin((t - 0.5) * PI) * sin(PI * minf(t * 1.0, 1.0)) * 1.15, 0.03 - low * sin(PI * t), 0.035 + 0.03 * turn))
			pole(ROPE, path, [0.013, 0.013], 6)
			for k: int in [3, 5, 8, 10]:
				lump(ROPE, path[k] + Vector3(off(0.006), off(0.03), 0), Vector3(0.05, 0.062, 0.05), 0.02, 0.004)


## A bell that hangs from [param top], so wide at its lip as twice [param half].
func _bell(top: Vector3, half: float) -> void:
	lathe(BRASS, top - UP * half * 1.75, [Vector2(half * 0.9, 0.0), Vector2(half, 0.02), Vector2(half * 0.82, half * 0.35), Vector2(half * 0.62, half * 0.8), Vector2(half * 0.54, half * 1.3), Vector2(half * 0.36, half * 1.58), Vector2(0.0, half * 1.65)], 16)
	ring(BRASS, top - UP * half * 0.03, half * 0.14, half * 0.06, Vector3.BACK)
	tint(SOOT, func() -> void: _disc(MATTE, top - UP * half * 1.68, half * 0.84, Vector3.DOWN))
	lump(IRON, top - UP * half * 1.86, Vector3.ONE * half * 0.4, half * 0.15, 0.0)


## A bell on a post, for the start of work, with a rope to ring it by; "high" metres.
func _bell_post(how: Dictionary) -> void:
	var high: float = how.get("high", 2.35)
	beam(UP * -0.6, UP * high, 0.15, 0.15)
	beam(Vector3(0, high - 0.1, 0), Vector3(0.62, high - 0.08, 0), 0.11, 0.1, Vector3.BACK)
	beam(Vector3(0.02, high - 0.55, 0), Vector3(0.42, high - 0.14, 0), 0.07, 0.07, Vector3.BACK)
	gable_roof(BOARDS, 0.5, 0.42, high + 0.02, high + 0.26, 0.04, 1, Transform3D(Basis(UP, PI / 2.0), Vector3(0.28, 0, 0)))
	_bell(Vector3(0.46, high - 0.14, 0), 0.15)
	rope(Vector3(0.46, high - 0.44, 0), Vector3(0.12, high - 1.05, 0.06), 0.009, 0.04)
	solid(Vector3(0, high / 2.0, 0), Vector3(0.18, high, 0.18))


## Oats for a horse that isn't there: the nosebag that hangs over the door of an inn instead of a sign. It is a real one.
func _nosebag(_how: Dictionary) -> void:
	pole(IRON, PackedVector3Array([Vector3(0, 0.0, -0.05), Vector3(0, 0.06, 0.45), Vector3(0, 0.0, 0.92)]), [0.026, 0.018], 7)
	pole(IRON, PackedVector3Array([Vector3(0, -0.42, 0.0), Vector3(0, -0.14, 0.25), Vector3(0, 0.05, 0.42)]), [0.015, 0.015], 6)
	var top := Vector3(0, -0.02, 0.68)
	for z: float in [-1.0, 1.0]:
		tint(LEATHER, func() -> void: pole(MATTE, PackedVector3Array([top + Vector3(0, 0.05, 0), top + Vector3(0, -0.2, z * 0.1), top + Vector3(0, -0.42, z * 0.15)]), [0.011, 0.011], 5))
	var bag := []
	for one: Vector2 in [Vector2(0.165, -0.4), Vector2(0.172, -0.46), Vector2(0.175, -0.62), Vector2(0.15, -0.78), Vector2(0.07, -0.86)]:
		bag.append([top + UP * one.y, Vector3.RIGHT * one.x * 0.86, Vector3.BACK * one.x])
	tint(Color(0.56, 0.45, 0.28), func() -> void: _loft(MATTE, bag, 13))
	tint(LEATHER, func() -> void: _loft(MATTE, [[top + UP * -0.385, Vector3.RIGHT * 0.15, Vector3.BACK * 0.172], [top + UP * -0.44, Vector3.RIGHT * 0.155, Vector3.BACK * 0.178]], 13))
	for i in 5:
		tuft(HAY, top + Vector3(off(0.08), -0.4, off(0.09)), Vector3(off(0.7), 1.0, off(0.7)), 0.16, 6, 0.06)


## Iron rings in a wall, to tie up what one came with: for carthorses, for riding horses, and for the pony of a gnome.
func _wall_rings(how: Dictionary) -> void:
	var long: float = how.get("long", 2.4)
	var i := 0
	for y: float in how.get("at", [1.45, 1.1, 0.52]):
		var at := Vector3(lerpf(-long / 2.0, long / 2.0, (i + 0.5) / 3.0) + off(0.12), y, 0.0)
		lump(IRON, at, Vector3(0.1, 0.1, 0.03), 0.01, 0.0)
		ring(IRON, at + Vector3(0, -0.055, 0.045), 0.062, 0.01, Vector3(0, 0.3, 1.0).normalized())
		i += 1


## A table that goes round a tree, on legs of its own, with a hole in the middle which was sawn larger three times: "hole" is how wide it is, and "wide" how wide the table.
func _tree_table(how: Dictionary) -> void:
	var inner: float = float(how.get("hole", 0.95)) / 2.0
	var outer: float = float(how.get("wide", 2.5)) / 2.0
	const PARTS := 8
	for i in PARTS:
		var a := TAU * i / PARTS + 0.2
		var b := TAU * (i + 1) / PARTS + 0.2
		var middle := (a + b) / 2.0
		var way := Vector3(cos(middle), 0, sin(middle))
		for k in 4:
			var away := lerpf(inner + 0.12, outer - 0.1, k / 3.0)
			var half := away * tan((b - a) / 2.0) + 0.01
			var across := Vector3(-way.z, 0, way.x)
			if k == 0 and i % 3 == 1:
				# It was sawn here the last time, and not as far as elsewhere.
				away -= 0.05
			board(BOARDS, way * away - across * half + UP * (0.76 + off(0.006)), way * away + across * half + UP * (0.76 + off(0.006)), (outer - inner) / 4.0 - 0.01, 0.04, way)
		if i % 2 == 0:
			var foot := Vector3(cos(a), 0, sin(a))
			beam(foot * (outer - 0.24) - UP * 0.3, foot * (outer - 0.28) + UP * 0.74, 0.09, 0.09)
			beam(foot * (inner + 0.02) + UP * 0.69, foot * (outer - 0.08) + UP * 0.7, 0.08, 0.09, Vector3(-foot.z, 0, foot.x))
		solid(way * (inner + outer) / 2.0 + UP * 0.42, Vector3(outer - inner, 0.76, outer * 0.78), Basis(UP, -middle))


## Stakes with numbers, for the places at the fair: "count" of them (14) that stand together in a rack, some with the number down.
func _stakes(how: Dictionary) -> void:
	var count: int = how.get("count", 14)
	var long := 0.11 * count
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			beam(Vector3(x * (long / 2.0 + 0.08), -0.25, z * 0.2), Vector3(x * (long / 2.0 + 0.08), 0.82, z * 0.14), 0.07, 0.07)
		beam(Vector3(x * (long / 2.0 + 0.08), 0.78, -0.2), Vector3(x * (long / 2.0 + 0.08), 0.78, 0.2), 0.06, 0.06, Vector3.RIGHT)
	for z: float in [-0.13, 0.13]:
		beam(Vector3(-long / 2.0 - 0.14, 0.82, z), Vector3(long / 2.0 + 0.14, 0.82, z), 0.06, 0.06, Vector3.BACK)
	for i in count:
		var x := lerpf(-long / 2.0, long / 2.0, (i + 0.5) / count) + off(0.02)
		var top := rng.randf_range(1.15, 1.42)
		var z := 0.05 + off(0.03)
		beam(Vector3(x + off(0.03), 0.0, z), Vector3(x, top, z - 0.02), 0.06, 0.04)
		if i % 4 != 2:
			tint(LINEN, func() -> void: box(MATTE, Vector3(x, top - 0.1, z + 0.014), Vector3(0.07, 0.09, 0.012)))
			say(str(i + 1), Transform3D(Basis.IDENTITY, Vector3(x, top - 0.1, z + 0.022)), Vector2(0.075, 0.09), 0.042, "neat", "paint")
	solid(Vector3(0, 0.6, 0), Vector3(long + 0.3, 1.3, 0.42))


## A board on two posts with a "title" and "lines" under it, "wide" metres, its letters so high as "letters", and with "hooks" a tag of wood on each line.
func _notice(how: Dictionary) -> void:
	var lines: Array = how.get("lines", [])
	var letters: float = how.get("letters", 0.05)
	var wide: float = how.get("wide", 1.5)
	var row := letters * 2.3
	var high := row * lines.size() + letters * 4.6
	var low: float = how.get("low", 0.8)
	for x: float in [-1.0, 1.0]:
		beam(Vector3(x * (wide / 2.0 - 0.06), -0.6, -0.06), Vector3(x * (wide / 2.0 - 0.06) + off(0.02), low + high + 0.1, -0.06), 0.1, 0.09)
		solid(Vector3(x * (wide / 2.0 - 0.06), low / 2.0, -0.06), Vector3(0.12, low, 0.12))
	var y := low
	while y < low + high - 0.03:
		var up := minf(rng.randf_range(0.19, 0.27), low + high - y)
		if low + high - y - up < 0.1:
			up = low + high - y
		skin.box(BOARDS, Vector3(off(0.015), y + up / 2.0, 0), Basis.IDENTITY, Vector3(wide + off(0.03), up - 0.007, 0.035), HouseSkin.SEEN, 0.0, 0)
		y += up
	for side: float in [-1.0, 1.0]:
		board(BOARDS, Vector3(-wide / 2.0 - 0.1, low + high + 0.1, side * 0.1 - 0.02), Vector3(wide / 2.0 + 0.1, low + high + 0.11, side * 0.1 - 0.02), 0.25, 0.022, Vector3(0, -0.45, side))
	var hand: String = how.get("hand", "neat")
	var tags: bool = how.get("hooks", false)
	say(how.get("title", ""), Transform3D(Basis.IDENTITY, Vector3(0, low + high - letters * 1.9, 0.021)), Vector2(wide - 0.06, letters * 2.6), letters * 1.5, hand, "paint")
	for i in lines.size():
		var at := low + high - letters * 4.0 - row * (i + 0.5)
		say_from(lines[i], Transform3D(Basis.IDENTITY, Vector3(-wide / 2.0 + 0.06, at, 0.021)), Vector2(wide - 0.1 - (0.5 if tags else 0.0), row), letters, hand, "paint")
		if tags:
			for k in 1 + (i * 7 + 3) % 4:
				var hook := Vector3(wide / 2.0 - 0.12 - 0.095 * k, at + 0.02, 0.02)
				pole(IRON, PackedVector3Array([hook, hook + Vector3(0, 0, 0.03), hook + Vector3(0, 0.012, 0.036)]), [0.004, 0.003], 4)
				box(TIMBER, hook + Vector3(off(0.004), -0.03, 0.02), Vector3(0.045, 0.06, 0.008), Basis(Vector3.BACK, off(0.2)))
	solid(Vector3(0, low + high / 2.0, 0), Vector3(wide, high, 0.1))


## Sickles on nails under a small roof, "count" of them (9), each with its number over it; the last nail is empty.
func _sickles(how: Dictionary) -> void:
	var count: int = how.get("count", 9)
	var long := 0.3 * count + 0.2
	for x: float in [-1.0, 1.0]:
		beam(Vector3(x * (long / 2.0 - 0.05), -0.5, -0.05), Vector3(x * (long / 2.0 - 0.05), 1.72, -0.05), 0.1, 0.1)
		solid(Vector3(x * (long / 2.0 - 0.05), 0.8, -0.05), Vector3(0.14, 1.7, 0.14))
	for y: float in [1.1, 1.3, 1.5]:
		board(BOARDS, Vector3(-long / 2.0, y, 0), Vector3(long / 2.0, y, 0), 0.19, 0.03, UP, true)
	gable_roof(BOARDS, long + 0.2, 0.28, 1.66, 1.83, 0.05)
	for i in count:
		var x := lerpf(-long / 2.0 + 0.18, long / 2.0 - 0.18, float(i) / maxi(count - 1, 1))
		pole(IRON, PackedVector3Array([Vector3(x, 1.38, 0.0), Vector3(x, 1.39, 0.06)]), [0.005, 0.005], 4)
		say(str(i + 1), Transform3D(Basis.IDENTITY, Vector3(x, 1.5, 0.018)), Vector2(0.15, 0.12), 0.055, "neat", "paint")
		if i == count - 1:
			continue
		var path := PackedVector3Array()
		for k in 8:
			var turn := lerpf(-0.5, PI * 0.98, k / 7.0)
			path.append(Vector3(x + cos(turn) * 0.105 - 0.0, 1.27 + sin(turn) * 0.13, 0.045))
		pole(IRON, path, [0.006, 0.014, 0.018, 0.018, 0.016, 0.013, 0.009, 0.003], 5)
		pole(TIMBER, PackedVector3Array([path[0], path[0] + Vector3(-0.035, -0.17, 0.0)]), [0.014, 0.018], 6)
	solid(Vector3(0, 1.3, 0), Vector3(long, 0.66, 0.14))


# -- Who was rich once ---------------------------------------------------------------------------------

## A carriage that no horse has stood before for forty years: its roof is green, a door hangs, straw comes out of it, and the "hens" go in over a ladder.
func _carriage(_how: Dictionary) -> void:
	var floor_y := 0.78
	var half := Vector2(0.72, 1.02)
	for z: float in [-1.45, 1.4]:
		var radius := 0.62 if z < 0.0 else 0.46
		for x: float in [-1.0, 1.0]:
			# One wheel is off, and lies under it.
			if x > 0.0 and z > 0.0:
				_wheel_at(Vector3(0.98, 0.1, 1.75), radius, 0.06, Basis(Vector3.RIGHT, PI / 2.0 - 0.2), 10)
				for k in 3:
					lump(STONE, Vector3(0.66 + off(0.02), 0.04 + 0.17 * k, z), Vector3(0.36, 0.17, 0.3), 0.03, 0.015, Basis(UP, off(0.3)))
				continue
			_wheel_at(Vector3(x * 0.84, radius - 0.06, z), radius, 0.06, Basis(UP, PI / 2.0), 10)
			solid(Vector3(x * 0.84, radius, z), Vector3(0.12, radius * 2.0, radius * 1.6))
		pole(TIMBER, PackedVector3Array([Vector3(-0.88, radius - 0.06, z), Vector3(0.84, radius - 0.06, z)]), [0.045, 0.045], 7)
	for x: float in [-0.34, 0.34]:
		pole(IRON, PackedVector3Array([Vector3(x, 0.62, -1.75), Vector3(x, 0.5, -0.9), Vector3(x, 0.56, 0.9), Vector3(x, 0.74, 1.6)]), [0.03, 0.03], 6)
	# The body: panels that were black and have gone brown, rounded below, with windows at the height of a hen.
	var wall := func(a: Vector3, b: Vector3, low: float, high: float) -> void:
		var out := (b - a).normalized().cross(UP)
		var count := 4
		for i in count:
			var p := a.lerp(b, (i + 0.5) / count)
			board(PAINT, p + UP * low, p + UP * high, a.distance_to(b) / count - 0.004, 0.03, (b - a).normalized())
		beam(a + UP * high + out * 0.01, b + UP * high + out * 0.01, 0.06, 0.05, out, TIMBER)
	var corners: Array[Vector3] = [Vector3(-half.x, 0, -half.y), Vector3(half.x, 0, -half.y), Vector3(half.x, 0, half.y), Vector3(-half.x, 0, half.y)]
	for k in 4:
		var a := corners[k]
		var b := corners[(k + 1) % 4]
		if k % 2 == 0:
			wall.call(a, b, floor_y - 0.12, floor_y + 0.72)
		else:
			# A door in the middle of each side; on the right it is open.
			var one := a.lerp(b, 0.3)
			var two := a.lerp(b, 0.7)
			wall.call(a, one, floor_y - 0.1, floor_y + 0.72)
			wall.call(two, b, floor_y - 0.1, floor_y + 0.72)
			if k == 3:
				wall.call(one, two, floor_y - 0.18, floor_y + 0.68)
			else:
				var swung := Vector3(sin(0.95), 0, -cos(0.95)) * one.distance_to(two)
				wall.call(two, two + Vector3(absf(swung.x), 0, 0.3), floor_y - 0.25, floor_y + 0.6)
		beam(a + UP * (floor_y - 0.1), a + UP * (floor_y + 1.28), 0.06, 0.06)
	for z: float in [-0.66, -0.33, 0.0, 0.33, 0.66]:
		board(BOARDS, Vector3(-half.x, floor_y - 0.12, z * 1.35), Vector3(half.x, floor_y - 0.12, z * 1.35), 0.42, 0.04, Vector3.BACK)
	# The roof, with moss on it, and what hangs inside.
	var on := skin.surface(TAR)
	var first := on.vertices.size()
	heap(TAR, Vector3(0, floor_y + 1.26, 0), [Vector2(0.84, 0.0), Vector2(0.87, 0.05), Vector2(0.7, 0.14), Vector2(0.35, 0.2), Vector2(0.0, 0.215)], 0.03, 20, Vector3(1.0, 1.0, 1.38))
	stain(TAR, first, Color(0.34, 0.42, 0.16), func(at: Vector3) -> float: return 0.5 + 0.5 * skin._noise.get_noise_3dv(at * 2.2) if at.y > floor_y + 1.3 else 0.0)
	dark(Vector3(0, floor_y + 0.2, 0), Vector3(half.x * 1.8, 0.05, half.y * 1.8))
	heap(STRAW, Vector3(0, floor_y - 0.1, 0), [Vector2(0.66, 0.0), Vector2(0.6, 0.16), Vector2(0.3, 0.3), Vector2(0.0, 0.33)], 0.25, 14, Vector3(1.0, 1.0, 1.4))
	for i in 7:
		tuft(STRAW, Vector3(half.x + 0.02, floor_y + off(0.05), off(0.3)), Vector3(1.0, -0.6, off(0.6)), 0.3, 7, 0.1)
	# The box of who drove it, with nothing left of its leather but the nails, and the lamp.
	box(PAINT, Vector3(0, floor_y + 0.2, half.y + 0.34), Vector3(1.0, 0.5, 0.5))
	board(BOARDS, Vector3(-0.56, floor_y + 0.49, half.y + 0.32), Vector3(0.56, floor_y + 0.48, half.y + 0.32), 0.46, 0.05, Vector3.BACK)
	lathe(BRASS, Vector3(-0.8, floor_y + 0.5, half.y + 0.1), [Vector2(0.0, 0.0), Vector2(0.05, 0.02), Vector2(0.07, 0.16), Vector2(0.08, 0.2), Vector2(0.0, 0.28)], 8)
	# The ladder for hens.
	board(BOARDS, Vector3(half.x + 0.02, floor_y - 0.1, 0.0), Vector3(half.x + 1.1, 0.0, 0.1), 0.24, 0.03, Vector3.BACK)
	for i in 5:
		var at := Vector3(half.x + 0.02, floor_y - 0.07, 0.0).lerp(Vector3(half.x + 1.1, 0.03, 0.1), (i + 0.7) / 5.5)
		pole(TIMBER, PackedVector3Array([at + Vector3(0, 0.0, -0.11), at + Vector3(0, 0.0, 0.11)]), [0.012, 0.012], 5)
	solid(Vector3(0, floor_y + 0.55, 0), Vector3(half.x * 2.0, 1.5, half.y * 2.0))
	solid(Vector3(0, 0.5, half.y + 0.4), Vector3(1.0, 1.3, 0.6))


## A pier of a gate that has no gate, with a hare of stone sitting on it, "high" metres; without "ears" it lost those.
func _hare_pier(how: Dictionary) -> void:
	var high: float = how.get("high", 1.75)
	lump(STONE, Vector3(0, -0.05, 0), Vector3(0.74, 0.62, 0.74), 0.07, 0.02)
	var y := 0.24
	while y < high - 0.12:
		var up := minf(rng.randf_range(0.24, 0.36), high - y)
		if high - y - up < 0.13:
			up = high - y
		lump(CUT_STONE, Vector3(off(0.01), y + up / 2.0, off(0.01)), Vector3(0.54, up - 0.01, 0.54), 0.04, 0.012, Basis(UP, off(0.03)))
		y += up
	lump(CUT_STONE, UP * (high + 0.05), Vector3(0.7, 0.12, 0.7), 0.035, 0.01)
	var foot := UP * (high + 0.1)
	# It sits up: haunches, a back that is bent, a breast, and the head.
	_loft(CUT_STONE, [[foot + Vector3(0, 0.0, -0.05), Vector3.RIGHT * 0.15, Vector3.BACK * 0.2], [foot + Vector3(0, 0.1, -0.06), Vector3.RIGHT * 0.16, Vector3.BACK * 0.19], [foot + Vector3(0, 0.24, -0.02), Vector3.RIGHT * 0.125, Vector3.BACK * 0.15], [foot + Vector3(0, 0.38, 0.05), Vector3.RIGHT * 0.09, Vector3.BACK * 0.1], [foot + Vector3(0, 0.46, 0.08), Vector3.RIGHT * 0.06, Vector3.BACK * 0.065]], 12)
	_loft(CUT_STONE, [[foot + Vector3(0, 0.53, 0.01), Vector3.RIGHT * 0.045, UP * 0.05], [foot + Vector3(0, 0.525, 0.08), Vector3.RIGHT * 0.07, UP * 0.075], [foot + Vector3(0, 0.495, 0.17), Vector3.RIGHT * 0.05, UP * 0.052], [foot + Vector3(0, 0.475, 0.22), Vector3.RIGHT * 0.022, UP * 0.025]], 11)
	for side: float in [-1.0, 1.0]:
		lump(CUT_STONE, foot + Vector3(side * 0.12, 0.08, 0.02), Vector3(0.1, 0.19, 0.27), 0.045, 0.004)
		pole(CUT_STONE, PackedVector3Array([foot + Vector3(side * 0.055, 0.26, 0.13), foot + Vector3(side * 0.055, 0.03, 0.17), foot + Vector3(side * 0.055, 0.02, 0.24)]), [0.036, 0.03, 0.026], 7)
		if how.get("ears", true):
			pole(CUT_STONE, PackedVector3Array([foot + Vector3(side * 0.035, 0.57, 0.03), foot + Vector3(side * 0.055, 0.72, -0.01), foot + Vector3(side * 0.05, 0.88, -0.05)]), [0.026, 0.034, 0.008], 7)
		else:
			lump(CUT_STONE, foot + Vector3(side * 0.035, 0.59, 0.03), Vector3(0.045, 0.03, 0.04), 0.01, 0.006)
	solid(Vector3(0, high / 2.0, 0), Vector3(0.66, high + 0.2, 0.66))


## A sundial on a pillar, that is right when there is sun.
func _sundial(how: Dictionary) -> void:
	lump(CUT_STONE, UP * -0.02, Vector3(0.6, 0.26, 0.6), 0.04, 0.01)
	lathe(CUT_STONE, UP * 0.1, [Vector2(0.2, 0.0), Vector2(0.16, 0.08), Vector2(0.11, 0.18), Vector2(0.13, 0.42), Vector2(0.1, 0.68), Vector2(0.15, 0.78), Vector2(0.26, 0.82), Vector2(0.27, 0.9), Vector2(0.0, 0.9)], 16)
	lathe(BRASS, UP * 1.0, [Vector2(0.0, 0.0), Vector2(0.21, 0.0), Vector2(0.215, 0.015), Vector2(0.0, 0.018)], 20)
	for side: float in [-1.0, 1.0]:
		skin.face(BRASS, PackedVector3Array([Vector3(side * 0.004, 1.018, 0.11), Vector3(side * 0.004, 1.018, -0.11), Vector3(side * 0.004, 1.19, -0.11)]), Vector3(side, 0, 0), Vector3.BACK, Vector3.ZERO, HouseSkin.SEEN)
	tint(SOOT, func() -> void:
		for i in 9:
			var turn := lerpf(-1.9, 1.9, i / 8.0)
			pole(MATTE, PackedVector3Array([Vector3(sin(turn) * 0.13, 1.019, cos(turn) * 0.13 - 0.02), Vector3(sin(turn) * 0.19, 1.019, cos(turn) * 0.19 - 0.02)]), [0.004, 0.004], 4, false))
	if how.get("door", false):
		# For whoever goes in when it rains.
		box(BRASS, Vector3(0, 0.36, 0.135), Vector3(0.115, 0.2, 0.05), Basis.IDENTITY)
		box(PAINT, Vector3(0, 0.355, 0.158), Vector3(0.09, 0.165, 0.012), Basis.IDENTITY)
		lump(BRASS, Vector3(0.03, 0.35, 0.168), Vector3.ONE * 0.014, 0.006, 0.0)
	solid_round(UP * -0.1, 0.42, 1.1)


## A barrel on two wheels, to give a lawn water: what it comes out of is as wide as the cart, and of copper.
func _water_cart(_how: Dictionary) -> void:
	_staves(Vector3(0, 0.86, -0.62), 0.92, 1.25, Vector3.BACK, 0.14, TIMBER, true, 0.9)
	for x: float in [-1.0, 1.0]:
		beam(Vector3(x * 0.5, 0.42, -0.85), Vector3(x * 0.42, 0.34, 2.15), 0.09, 0.08, Vector3.RIGHT)
		_wheel_at(Vector3(x * 0.68, 0.55, 0.0), 0.58, 0.06, Basis(UP, PI / 2.0), 11)
		solid(Vector3(x * 0.68, 0.55, 0), Vector3(0.12, 1.14, 1.0))
	for z: float in [-0.7, 0.72]:
		beam(Vector3(-0.56, 0.44, z), Vector3(0.56, 0.44, z), 0.1, 0.1, Vector3.BACK)
	tint(COPPER, func() -> void:
		pole(SHINY, PackedVector3Array([Vector3(0, 0.66, -0.66), Vector3(0, 0.6, -0.86), Vector3(0, 0.4, -0.95)]), [0.05, 0.04], 8)
		pole(SHINY, PackedVector3Array([Vector3(-0.78, 0.38, -0.95), Vector3(0.78, 0.38, -0.95)]), [0.045, 0.045], 9))
	solid(Vector3(0, 0.85, 0), Vector3(0.95, 0.95, 1.35))
	solid(Vector3(0, 0.36, 1.5), Vector3(0.9, 0.1, 1.2))


## Boots for a horse, so that it leaves no mark on a lawn: four in a row, of leather, on a board.
func _horse_boots(_how: Dictionary) -> void:
	board(BOARDS, Vector3(-0.62, 0.06, 0), Vector3(0.62, 0.07, 0), 0.34, 0.03, Vector3.BACK)
	for x: float in [-0.5, 0.5]:
		beam(Vector3(x, -0.05, 0), Vector3(x, 0.05, 0), 0.07, 0.3)
	tint(LEATHER.lightened(0.05), func() -> void:
		for i in 4:
			var at := Vector3(-0.42 + 0.28 * i + off(0.02), 0.08, off(0.03))
			var high := 0.2 + off(0.015)
			_loft(MATTE, [[at, Vector3.RIGHT * 0.1, Vector3.BACK * 0.115], [at + UP * high * 0.5, Vector3.RIGHT * 0.085, Vector3.BACK * 0.095], [at + Vector3(off(0.02), high, -0.01), Vector3.RIGHT * 0.075, Vector3.BACK * 0.075]], 12))


## Buckets on a rail, each with a "names" of who drinks from it.
func _named_buckets(how: Dictionary) -> void:
	var names: Array = how.get("names", ["Madam", "Left", "Crumb"])
	var long := 0.52 * names.size()
	beam(Vector3(-long / 2.0, 0.42, -0.1), Vector3(long / 2.0, 0.44, -0.1), 0.08, 0.07, Vector3.BACK)
	for x: float in [-1.0, 1.0]:
		beam(Vector3(x * (long / 2.0 - 0.06), -0.4, -0.1), Vector3(x * (long / 2.0 - 0.06), 1.02, -0.1), 0.09, 0.09)
	skin.box(BOARDS, Vector3(0, 0.9, -0.05), Basis.IDENTITY, Vector3(long + 0.06, 0.16, 0.03), HouseSkin.SEEN, 0.0, 0)
	for i in names.size():
		var x := (i - (names.size() - 1) / 2.0) * 0.52
		_staves(Vector3(x + off(0.03), 0.0, 0.1 + off(0.05)), 0.3, 0.3, UP, -0.1, PAINT if i % 2 else TIMBER)
		tint(Color(0.12, 0.15, 0.16), func() -> void: _disc(SHINY, Vector3(x, 0.25, 0.1), 0.125, UP), 0.0)
		say(names[i], Transform3D(Basis.IDENTITY, Vector3(x, 0.9, -0.032)), Vector2(0.5, 0.15), 0.06, "neat", "paint")
	solid(Vector3(0, 0.5, 0), Vector3(long + 0.1, 1.0, 0.4))
