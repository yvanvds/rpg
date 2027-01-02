extends "res://tools/plots/plot_jumps.gd"
## What stands round a plot (#495; docs/design/plots.md, "The edge"), along a line and over the ground as that goes up and down there: walls, fences, hedges, and what people have who have none of those. And the gates in it.
##
## A line is a PackedVector2Array of (x, z) seen from the house, and [member ground] says how high the ground is at one of them.

const Track := PlotHand.Track
## Each kind: how high it is when a plot doesn't say so, how thick it is, and whether it stops one.
const KINDS := {
	"stone_wall": {"high": 0.58, "thick": 0.46, "stops": true}, "dressed_wall": {"high": 1.05, "thick": 0.34, "stops": true}, "wattle": {"high": 0.95, "thick": 0.1, "stops": true},
	"hedge": {"high": 1.5, "thick": 0.7, "stops": true}, "hawthorn": {"high": 1.7, "thick": 1.2, "stops": true}, "railings": {"high": 1.25, "thick": 0.08, "stops": true}, "pickets": {"high": 0.95, "thick": 0.08, "stops": true},
	"rails": {"high": 1.15, "thick": 0.12, "stops": true}, "boards": {"high": 1.1, "thick": 0.1, "stops": true}, "hoops": {"high": 0.24, "thick": 0.05, "stops": false}, "string": {"high": 0.55, "thick": 0.03, "stops": false},
	"rope": {"high": 0.95, "thick": 0.05, "stops": false},
	# Of a town on a lake (#500).
	"net": {"high": 1.35, "thick": 0.1, "stops": true}, "reed": {"high": 1.55, "thick": 0.14, "stops": true}, "thatched": {"high": 1.25, "thick": 0.24, "stops": true}, "bricks": {"high": 0.6, "thick": 0.24, "stops": true},
	"parts": {"high": 0.2, "thick": 0.3, "stops": false},
	# Of a trade (#569).
	"wheels": {"high": 0.95, "thick": 0.12, "stops": true}, "dry_wall": {"high": 0.9, "thick": 0.44, "stops": true}, "hands": {"high": 0.55, "thick": 0.05, "stops": true},
	# Of the Row (#571).
	"bales": {"high": 0.8, "thick": 0.56, "stops": true}, "leaning": {"high": 1.0, "thick": 0.3, "stops": true},
	# Of the far end of the Row (#579).
	"trunks": {"high": 0.92, "thick": 0.26, "stops": true},
	# Of a race track (#506).
	"race_rail": {"high": 1.16, "thick": 0.1, "stops": true},
	# Of the far house and of who whitens everything (#570).
	"ribs": {"high": 1.2, "thick": 0.16, "stops": true}, "limed": {"high": 0.17, "thick": 0.24, "stops": false},
}
## And of gates.
const GATES := {"wattle": true, "pickets": true, "boards": true, "bars": true, "iron": true, "gap": false}
## Metres that a gate leaves free at least: the camera goes through it too.
const NARROWEST := 1.2

var ground := func(_at: Vector2) -> float: return 0.0


func _on(at: Vector2, up := 0.0) -> Vector3:
	return Vector3(at.x, float(ground.call(at)) + up, at.y)


## A place on a fence that leans: [param s] along [param track] and [param up] high, and [param out] to its side.
func _lean(track: Track, s: float, up: float, out := 0.0) -> Vector3:
	var aside := track.aside(s)
	return _on(track.at(s) + aside * (out + 0.13 * maxf(up, 0.0) * _sway(s)), up)


static func _flat3(way: Vector2) -> Vector3:
	return Vector3(way.x, 0.0, way.y)


static func length(line: PackedVector2Array) -> float:
	return Track.new(line).long


## The [param kind] of edge along [param line], which is as it was bent (PlotHand); [param how] is what a plot says of it: "high", and what its function reads.
func edge(kind: String, line: PackedVector2Array, how := {}) -> void:
	var high: float = how.get("high", KINDS[kind].high)
	var track := Track.new(line)
	call("_edge_" + kind, track, high, how)
	if not KINDS[kind].stops:
		return
	var thick: float = how.get("thick", KINDS[kind].thick)
	var count := maxi(1, ceili(track.long / 1.5))
	for i in count:
		var a := _on(track.at(track.long * i / count))
		var b := _on(track.at(track.long * (i + 1) / count))
		# It goes along with the ground, and down into it.
		var way := (b - a).normalized()
		var side := way.cross(UP).normalized()
		solid((a + b) / 2.0 + UP * (high / 2.0 - 0.15), Vector3(thick + 0.06, high + 0.3, a.distance_to(b) + thick * 0.3), Basis(side, side.cross(way) * -1.0 if side.cross(way).y < 0.0 else side.cross(way), way))


## Stones in about [param count] layers up to [param high], which sags and rises along the wall by the share [param waves], and is as low as [param falls] of it where some came off.
func _layers(track: Track, high: float, count: int, thick: float, sizes: Vector2, waves: float, falls: float, round: float, rough: float) -> void:
	var tall := func(s: float) -> float:
		var fallen := smoothstep(0.45, 0.8, _sway(s * 0.55, 3.0))
		return high * (1.0 + waves * _sway(s * 0.8, 2.0)) * lerpf(1.0, falls, fallen)
	for row in range(-1, count):
		var s := rng.randf() * -0.2
		while s < track.long - 0.04:
			var wide := rng.randf_range(sizes.x, sizes.y) * (1.4 if row < 0 else 1.0)
			var from := maxf(s, 0.0)
			var to := minf(s + wide, track.long)
			s += wide
			if to - from < 0.07:
				continue
			var middle := (from + to) / 2.0
			var layer: float = tall.call(middle) / count
			var y := layer * row if row >= 0 else -0.34
			var up := layer if row >= 0 else 0.4
			var is_top := row == count - 1
			var a := _on(track.at(from))
			var b := _on(track.at(to))
			var way := (b - a).normalized()
			var side := way.cross(UP).normalized()
			var turned := Basis(way, side.cross(way), side) * Basis.from_euler(off3(0.035 + 3.2 * rough * float(is_top)))
			var deep := thick * (1.0 - 0.14 * maxf(y, 0.0) / high) + off(rough * 2.2) + 0.05 * float(is_top)
			var size := Vector3(a.distance_to(b) - 0.012, up * (1.0 + off(3.0 * rough)) - 0.006, deep)
			lump(STONE, _lean(track, middle, y + up / 2.0, off(rough * 1.2)), size, round * (1.35 if is_top else 1.0), rough, turned)
	# What came off lies where it fell.
	var at := 0.4
	while at < track.long:
		if _sway(at * 0.55, 3.0) > 0.55 and rng.randf() < 0.75:
			var side := 1.0 if rng.randf() < 0.7 else -1.0
			var there := track.at(at) + track.aside(at) * side * (thick / 2.0 + rng.randf_range(0.12, 0.5))
			lump(STONE, _on(there, 0.03), Vector3(rng.randf_range(0.18, 0.36), rng.randf_range(0.14, 0.22), rng.randf_range(0.16, 0.28)), 0.07, 0.025, Basis.from_euler(Vector3(off(0.4), off(3.0), off(0.4))))
		at += rng.randf_range(0.25, 0.7)


## Of what lay in the fields, without mortar, its top flat enough to sit on.
func _edge_stone_wall(track: Track, high: float, _how: Dictionary) -> void:
	_layers(track, high, maxi(2, roundi(high / 0.2)), 0.46, Vector2(0.22, 0.62), 0.2, 0.45, 0.065, 0.022)


## Squared, with mortar, and a coping on it. It has sunk here and there since.
func _edge_dressed_wall(track: Track, high: float, _how: Dictionary) -> void:
	_layers(track, high - 0.09, maxi(2, roundi(high / 0.24)), 0.32, Vector2(0.34, 0.68), 0.045, 1.0, 0.035, 0.007)
	var at := track.marks(0.62, 1.05, rng)
	for i in at.size() - 1:
		var middle := (at[i] + at[i + 1]) / 2.0
		var up := (high - 0.09) * (1.0 + 0.045 * _sway(middle * 0.8, 2.0)) + 0.03
		var a := _lean(track, at[i], up)
		var b := _lean(track, at[i + 1], up)
		var way := (b - a).normalized()
		var side := way.cross(UP).normalized()
		lump(STONE, (a + b) / 2.0, Vector3(a.distance_to(b) - 0.012, 0.12, 0.42 + off(0.02)), 0.045, 0.008, Basis(way, side.cross(way), side) * Basis.from_euler(Vector3(off(0.03), off(0.02), off(0.012))))
	for s: float in [0.0, track.long]:
		lump(STONE, _on(track.at(s), high / 2.0 - 0.05), Vector3(0.44, high + 0.5, 0.45), 0.055, 0.01, Basis(UP, off(0.05)))
		lump(STONE, _on(track.at(s), high + 0.24), Vector3(0.52, 0.13, 0.52), 0.06, 0.01, Basis.from_euler(off3(0.045)))
		solid(_on(track.at(s), high / 2.0), Vector3(0.46, high + 0.6, 0.46))


## Hazel, woven round stakes. It sags where it is old, and somebody has mended it with what there was.
func _edge_wattle(track: Track, high: float, _how: Dictionary) -> void:
	var at := track.marks(0.3, 0.52, rng)
	var tall := func(s: float) -> float: return high * (1.0 + 0.15 * _sway(s * 0.7, 2.0) - 0.22 * smoothstep(0.5, 0.9, _sway(s * 0.4, 4.0)))
	for s in at:
		var up: float = tall.call(s)
		stick(_on(track.at(s), -0.35), _lean(track, s, up + rng.randf_range(0.02, 0.24)) + off3(0.03), 0.027, rng.randf_range(0.016, 0.024), BARK, 6)
	# It is dense: what is bright behind it would sparkle through its slits as one walks by.
	for i in at.size() - 1:
		var up: float = tall.call((at[i] + at[i + 1]) / 2.0)
		var low := _lean(track, at[i], -0.06)
		var low_next := _lean(track, at[i + 1], -0.06)
		var top := _lean(track, at[i], up - 0.05)
		var way := (low_next - low).normalized()
		var side := way.cross(top - low).normalized()
		tint(Color(0.35, 0.265, 0.185, 0.0), func() -> void: skin.box(MATTE, (low_next + top) / 2.0, Basis(way, side.cross(way), side), Vector3(low.distance_to(low_next), up, 0.012), HouseSkin.SEEN))
	var row := 0
	var y := 0.04
	while y < high * 1.16:
		# A rod is as long as four or five stakes stand apart; then the next begins. Its ends stick out.
		var from := 0
		while from < at.size() - 1:
			var to := mini(from + rng.randi_range(3, 6), at.size() - 1)
			var path := PackedVector3Array()
			var droops := off(0.03)
			for i in range(from, to + 1):
				var share := float(tall.call(at[i])) / high
				if y * share > tall.call(at[i]) - 0.01:
					continue
				path.append(_lean(track, at[i], y * share + off(0.016) + droops * (i - from) / float(to - from), 0.031 * (1.0 if (i + row) % 2 == 0 else -1.0)))
			if path.size() > 1 and not _is_off(55.0):
				path[0] -= (path[1] - path[0]) * rng.randf_range(0.1, 0.5) + off3(0.02)
				path[-1] += (path[-1] - path[-2]) * rng.randf_range(0.1, 0.6) + off3(0.03)
				pole(WICKER if rng.randf() < 0.6 else BARK, path, [rng.randf_range(0.018, 0.026), 0.013], 4, false)
			from = to
		y += rng.randf_range(0.038, 0.054)
		row += 1
	# Where it gave way there are branches pushed into it.
	var s := 0.6
	while s < track.long - 0.6 and high > 0.6:
		if _sway(s * 0.4, 4.0) > 0.45:
			for i in rng.randi_range(1, 3):
				var side := 1.0 if rng.randf() < 0.5 else -1.0
				stick(_lean(track, s + off(0.3), -0.05, side * rng.randf_range(0.1, 0.24)), _lean(track, s + off(0.7), high * rng.randf_range(0.9, 1.3), side * 0.03), 0.02, 0.008, BARK, 5, 2.6)
		s += rng.randf_range(0.3, 0.8)


## Clipped by eye, so that its top goes up and down; "leaves": "beech", or else hawthorn. "holes": a list of [metres along it, wide, high].
func _edge_hedge(track: Track, high: float, how: Dictionary) -> void:
	_leafy(track, high, how.get("thick", 0.7), lerpf(0.095, 0.045, tidy), 62.0, 0.27, how.get("holes", []), LEAVES + ("_beech" if how.get("leaves", "") == "beech" else ""), lerpf(0.07, 0.025, tidy))


## Never clipped as it should be, and with "flowers" on it.
func _edge_hawthorn(track: Track, high: float, how: Dictionary) -> void:
	_leafy(track, high, how.get("thick", 1.2), 0.19, 48.0, 0.42, how.get("holes", []), LEAVES, 0.15)
	if not how.get("flowers", true):
		return
	var thick: float = how.get("thick", 1.2)
	tint(Color(0.93, 0.91, 0.86), func() -> void:
		var on := skin.surface(MATTE)
		for i in ceili(track.long * 30.0):
			var there := _on_hedge(track, high, thick, 0.19)
			# More on one bough than on another.
			if _sways.get_noise_3d(there[2].x * 2.0, there[0].y * 2.0, there[2].y * 2.0) < rng.randf_range(-0.4, 0.3):
				continue
			var normal: Vector3 = there[1]
			var cluster: Vector3 = there[0] + normal * 0.12
			for k in rng.randi_range(3, 7):
				var at := cluster + off3(0.065)
				var looks := (normal + 0.5 * off3(1.0)).normalized()
				var side := looks.cross(UP + off3(0.3)).normalized() * 0.024
				var up := looks.cross(side)
				var own := skin.piece()
				var four := []
				for corner: Vector2 in [Vector2(-1, -0.6), Vector2(1, -0.6), Vector2(0.7, 0.9), Vector2(-0.7, 0.9)]:
					four.append(on.add(at + side * corner.x + up * corner.y, looks, side.normalized(), Vector2.ZERO, 0.0, own))
				skin._two(on, four, looks), 0.1)


## [half as thick, as high] as a hedge is at [param at].
func _hedge_is(at: Vector2, high: float, thick: float, uneven: float) -> Vector2:
	return Vector2(thick / 2.0 * (1.0 + uneven * 2.2 * skin._noise.get_noise_2dv(at * 0.9) + uneven * 1.6 * _sways.get_noise_2dv(at * 0.6)),
			high * (1.0 + uneven * 1.1 * skin._noise.get_noise_2dv(at * 0.7 + Vector2(40, 7)) + uneven * 1.7 * _sways.get_noise_2dv(at * 0.5 + Vector2(9, 60))))


## [a place on the skin of a hedge, which way is out of it there, the place in its middle, how far along that is].
func _on_hedge(track: Track, high: float, thick: float, uneven: float) -> Array:
	var s := rng.randf() * track.long
	var at := track.at(s)
	var side := _flat3(track.aside(s))
	var now := _hedge_is(at, high, thick, uneven)
	var half := now.x
	var tall := now.y
	var place := rng.randf() * (2.0 * tall + 2.0 * half)
	# The edge along its top is round, as leaves are.
	var turn := PI / 2.0
	var here := _on(at, tall) + side * (rng.randf() * 2.0 - 1.0) * half
	var normal := UP
	var round := minf(half * 0.8, 0.16 + uneven * 1.6)
	if place < 2.0 * tall:
		var face := 1.0 if place < tall else -1.0
		var y := rng.randf() * tall
		normal = side * face
		here = _on(at, y) + side * face * half * (1.0 - 0.16 * y / tall * float(uneven > 0.12))
		turn = smoothstep(tall - round, tall, y) * PI / 3.0
		here -= normal * round * (1.0 - cos(turn))
		normal = normal * cos(turn) + UP * sin(turn)
	else:
		var over := absf((here - _on(at, tall)).dot(side)) - (half - round)
		here.y -= round * 0.5 * pow(clampf(over / round, 0.0, 1.0), 2.0)
	return [here, normal, at, s]


func _leafy(track: Track, high: float, thick: float, uneven: float, many: float, size: float, holes: Array, name: String, wild: float) -> void:
	var is_open := func(s: float, y: float) -> bool:
		return holes.any(func(hole: Array) -> bool: return absf(s - float(hole[0])) < float(hole[1]) / 2.0 and y < float(hole[2]) * (1.0 - 0.7 * pow(absf(s - float(hole[0])) / float(hole[1]) * 2.0, 3.0)))
	# The dark within it, in pieces as long as it is thick.
	var count := maxi(1, ceili(track.long / 0.6))
	var long := track.long / count
	for i in count:
		# It stays within the leaves at its ends, where a gate is.
		var from := i * long + (0.12 if i == 0 else -0.1)
		var to := (i + 1) * long - (0.12 if i == count - 1 else -0.1)
		var s := (from + to) / 2.0
		var at := track.at(s)
		var flat := _flat3(track.way(s))
		var now := _hedge_is(at, high, thick, uneven)
		var foot := -0.25
		for hole: Array in holes:
			if absf(s - float(hole[0])) < float(hole[1]) / 2.0 + long * 0.3:
				foot = float(hole[2])
		var top := now.y - 0.07 - 0.12 * float(uneven > 0.12)
		if top > foot:
			dark(_on(at, (top + foot) / 2.0), Vector3(maxf(to - from, 0.1), top - foot, maxf(now.x * 2.0 - 0.2, 0.2)), Basis(flat, UP, flat.cross(UP)))
	leaves(ceili(track.long * (2.0 * high + thick) * many), func() -> Array:
		var there := _on_hedge(track, high, thick, uneven)
		for i in 6:
			if not is_open.call(there[3], there[0].y - _on(there[2]).y):
				break
			there = _on_hedge(track, high, thick, uneven)
		return there, size, name, wild)
	# And the ends of it.
	for one: Array in [[0.0, -1.0], [track.long, 1.0]]:
		var normal := _flat3(track.way(one[0])) * float(one[1])
		var side := normal.cross(UP)
		var now := _hedge_is(track.at(one[0]), high, thick, uneven)
		leaves(ceili(high * thick * many * 1.3), func() -> Array: return [_on(track.at(one[0]), rng.randf() * now.y) + normal * 0.04 + side * (rng.randf() - 0.5) * now.x * 1.9, normal], size, name, wild)


## Of iron, with points, as in a city: bought in lengths that are straight, and put up by somebody for whom the ground was not.
func _edge_railings(track: Track, high: float, how: Dictionary) -> void:
	var at := track.marks(1.5, 2.3, rng)
	var low: float = how.get("wall", 0.0)
	# Who paints them has them white (#570); else they are as the smith made them.
	var is_painted := String(how.get("paint", "")) != ""
	var of := PAINT if is_painted else IRON
	if low > 0.0:
		_edge_bricks(track, low, how)
	var ups := PackedFloat32Array()
	for i in at.size():
		ups.append(high + 0.055 * _sway(at[i] * 1.7, 2.0) - (0.09 if _is_off(9.0) else 0.0))
		var top := _lean(track, at[i], ups[i])
		pole(of, PackedVector3Array([_on(track.at(at[i]), -0.4), top + UP * 0.08]), [0.032, 0.032], 6)
		lathe(of, top + UP * 0.06, [Vector2(0.03, 0.0), Vector2(0.055, 0.05), Vector2(0.03, 0.1), Vector2(0.0, 0.17)], 8)
	for i in at.size() - 1:
		for y: float in [0.16 + low, -0.14]:
			var a := _lean(track, at[i], y if y > 0.0 else ups[i] + y)
			var b := _lean(track, at[i + 1], y if y > 0.0 else ups[i + 1] + y)
			beam(a, b, 0.05, 0.02, UP, of)
		var count := maxi(2, roundi((at[i + 1] - at[i]) / 0.165))
		for k in range(1, count):
			if _is_off(60.0):
				continue
			var t := float(k) / count
			var foot := _lean(track, at[i], 0.08 + low).lerp(_lean(track, at[i + 1], 0.08 + low), t)
			var top := _lean(track, at[i], ups[i] + 0.0).lerp(_lean(track, at[i + 1], ups[i + 1]), t)
			var knocked := _flat3(track.aside(at[i])) * (off(0.13) if _is_off(16.0) else off(0.008))
			pole(PAINT if is_painted else "outside/iron_thin", PackedVector3Array([foot, foot.lerp(top, 0.55) + knocked * 0.4, top + knocked - UP * 0.03, top + knocked * 1.25 + UP * 0.07]), [0.011, 0.011, 0.011, 0.003], 4, false)


## Painted boards, each with a point; no two as wide or as high, and one is not from the same tree.
## Pickets on two rails. "aside": so many metres along it there is one broad board on a single nail, which a child turns aside (#569).
func _edge_pickets(track: Track, high: float, how: Dictionary) -> void:
	var at := track.marks(1.4, 2.2, rng)
	var turns: float = how.get("aside", -9.0)
	if turns > 0.0:
		var along := _flat3(track.way(turns))
		var nail := _on(track.at(turns), high - 0.16) + _flat3(track.aside(turns)) * 0.05
		var hangs := (Vector3.DOWN + along * 0.62).normalized()
		board(PAINT, nail - hangs * 0.1, nail + hangs * (high - 0.2), 0.2, 0.024, along)
		lump(IRON, nail + _flat3(track.aside(turns)) * 0.016, Vector3.ONE * 0.022, 0.006, 0.0)
	for i in at.size():
		var side := _flat3(track.aside(at[i]))
		beam(_on(track.at(at[i]), -0.4) - side * 0.05, _lean(track, at[i], high - 0.02 + off(0.04), -0.05), 0.09, 0.09, side)
	for i in at.size() - 1:
		var side := _flat3(track.aside((at[i] + at[i + 1]) / 2.0))
		var sags := rng.randf_range(0.0, 0.05) * (1.0 - tidy * 0.6)
		for y: float in [0.24, high - 0.24]:
			var a := _lean(track, at[i] - 0.03, y + off(0.02), -0.02)
			var b := _lean(track, at[i + 1] + 0.03, y + off(0.02), -0.02)
			beam(a, (a + b) / 2.0 + UP * -sags, 0.065, 0.035, side)
			beam((a + b) / 2.0 + UP * -sags, b, 0.065, 0.035, side)
		var s := at[i] + 0.09
		while s < at[i + 1] - 0.05:
			var t := (s - at[i]) / (at[i + 1] - at[i])
			var foot := _on(track.at(at[i])).lerp(_on(track.at(at[i + 1])), t) + UP * (0.06 + off(0.025) - sags * sin(PI * t))
			var out := side * 0.018 + _flat3(track.aside(s)) * 0.13 * high * 0.5 * _sway(s)
			var up := high - 0.06 + 0.035 * _sway(s * 1.4, 5.0) + off(0.024)
			if absf(s - turns) < 0.17 or _is_off(45.0):
				pass
			elif _is_off(22.0):
				board(BOARDS, foot + out, foot + out + UP * (up - rng.randf() * 0.12) + _flat3(track.way(s)) * off(0.05), 0.1, 0.02, _flat3(track.way(s)))
			else:
				_picket(foot + out, up, _flat3(track.way(s)), side)
			s += rng.randf_range(0.115, 0.158)


func _picket(foot: Vector3, high: float, along: Vector3, out: Vector3) -> void:
	var on := skin.surface(PAINT)
	var lean := along * off(0.032) + out * off(0.02)
	var own := skin.piece()
	var starts := Vector2(rng.randf(), (0.0355 + rng.randi() % 12) / 12.95)
	var half := rng.randf_range(0.036, 0.049)
	var point := rng.randf_range(0.04, 0.08)
	var outline := [Vector2(-half, 0), Vector2(half, 0), Vector2(half, high - point + off(0.012)), Vector2(off(0.012), high), Vector2(-half, high - point + off(0.012))]
	var place := func(at: Vector2, face: float) -> Vector3: return foot + along * at.x + UP * at.y + lean * at.y / high + out * 0.01 * face
	for face: float in [1.0, -1.0]:
		var corners := PackedInt32Array()
		for at: Vector2 in outline:
			corners.append(on.add(place.call(at, face), (out * face + along * signf(at.x) * 0.45).normalized(), UP, starts + Vector2(at.y, at.x) / 2.4, 0.0, own, 0.5 * (1.0 - smoothstep(0.0, 0.3, at.y))))
		for k in range(1, 4):
			skin._three(on, corners[0], corners[k], corners[k + 1], out * face)
	for k in range(1, 5):
		var a: Vector2 = outline[k]
		var b: Vector2 = outline[(k + 1) % 5]
		var normal := (along * (b - a).y - UP * (b - a).x).normalized()
		skin._two(on, [on.add(place.call(a, 1.0), normal, UP, starts, 0.0, own), on.add(place.call(b, 1.0), normal, UP, starts + Vector2(0.1, 0), 0.0, own), on.add(place.call(b, -1.0), normal, UP, starts + Vector2(0.1, 0.01), 0.0, own),
				on.add(place.call(a, -1.0), normal, UP, starts + Vector2(0, 0.01), 0.0, own)], normal)


## Poles between posts, for horses: as they grew, and one has come down at an end. "chewed": the topmost is, where horses have stood and waited.
func _edge_rails(track: Track, high: float, how: Dictionary) -> void:
	var at := track.marks(1.9, 3.1, rng)
	for s in at:
		stick(_on(track.at(s), -0.5), _lean(track, s, high + rng.randf_range(0.0, 0.22)), rng.randf_range(0.07, 0.095), 0.065, BARK, 8)
	var count: int = how.get("rails", 2)
	for i in at.size() - 1:
		for k in count:
			var y := high - 0.1 - (high - 0.45) * k / maxf(count - 1, 1)
			var side := 0.07 * (1.0 if (i + k) % 2 == 0 else -1.0)
			var other := y + off(0.1)
			if _is_off(11.0):
				other = 0.09
			if k == 0 and how.get("chewed", false):
				_chewed(_lean(track, at[i] - 0.2, y + off(0.08), side), _lean(track, at[i + 1] + 0.2, y + off(0.08), side))
				continue
			stick(_lean(track, at[i] - rng.randf_range(0.1, 0.35), y + off(0.1), side), _lean(track, at[i + 1] + rng.randf_range(0.1, 0.35), other, side), rng.randf_range(0.046, 0.066), rng.randf_range(0.034, 0.048), TIMBER if rng.randf() < 0.7 else BARK, 7, 3.2)
		if _is_off(9.0):
			# Mended, with what lay about.
			stick(_lean(track, at[i] - 0.2, 0.3, -0.1), _lean(track, at[i + 1] + 0.15, high * 0.95, -0.1), 0.04, 0.026, BARK, 6, 3.0)


## Round a course for horses: white, as high as their chest, of whatever wood there was. Something of it is new each week, and not all of that is painted yet. "moved": [least, most] metres to its other side, where it stood
## before, the holes of that are filled. "goes_on": what comes before it is there, and has the post.
func _edge_race_rail(track: Track, high: float, how: Dictionary) -> void:
	var at := track.marks(1.75, 2.75, rng)
	var moved: Array = how.get("moved", [])
	for i in at.size():
		var s := at[i]
		if i == 0 and how.get("goes_on", false):
			continue
		var is_new := _is_off(9.0)
		if rng.randf() < 0.3:
			stick(_on(track.at(s), -0.5), _lean(track, s, high + rng.randf_range(0.02, 0.12)), rng.randf_range(0.055, 0.075), 0.055, BARK if is_new else PAINT, 8)
		else:
			beam(_on(track.at(s), -0.5), _lean(track, s, high + rng.randf_range(0.01, 0.07)), rng.randf_range(0.085, 0.12), 0.09, _flat3(track.aside(s)), TIMBER if is_new else PAINT)
		if _is_off(7.0):
			# One that gives way has a second beside it.
			stick(_on(track.at(s) - track.aside(s) * rng.randf_range(0.45, 0.6), -0.3), _lean(track, s, high * 0.8), 0.045, 0.04, BARK, 7)
		for aside: float in moved:
			if rng.randf() < 0.9:
				heap(SOIL, _on(track.at(s + off(0.3)) + track.aside(s) * (aside + off(0.12)), -0.025), [Vector2(rng.randf_range(0.17, 0.25), 0.0), Vector2(0.13, 0.035), Vector2(0.0, rng.randf_range(0.03, 0.055))] as Array[Vector2], 0.16, 11)
	for i in at.size() - 1:
		var from := at[i] - rng.randf_range(0.04, 0.14)
		var to := at[i + 1] + rng.randf_range(0.04, 0.14)
		var side := 0.075 + off(0.008)
		var name := PAINT if not _is_off(7.0) else BOARDS
		var rises := off(0.03)
		if rng.randf() < 0.24:
			stick(_lean(track, from, high - 0.07 + rises, side), _lean(track, to, high - 0.07 - rises, side), 0.05, 0.042, name if name == PAINT else BARK, 7, 1.5)
		else:
			board(name, _lean(track, from, high - 0.09 + rises, side), _lean(track, to, high - 0.09 - rises, side), rng.randf_range(0.11, 0.17), rng.randf_range(0.028, 0.045))
		if _is_off(8.0):
			# Broken once: a piece was nailed over it.
			var middle := rng.randf_range(from + 0.5, to - 0.5)
			board(BOARDS, _lean(track, middle - 0.42, high - 0.1 + off(0.03), side + 0.036), _lean(track, middle + 0.42, high - 0.08 + off(0.03), side + 0.036), 0.12, 0.026)


## A pole from which horses had a bite, and then another: thin there, and pale.
func _chewed(from: Vector3, to: Vector3) -> void:
	var on := skin.surface(TIMBER)
	var first := on.vertices.size()
	var path := PackedVector3Array()
	var radii := []
	var bites: Array[Vector2] = []
	for i in 3:
		bites.append(Vector2(rng.randf_range(0.12, 0.88), rng.randf_range(0.35, 0.62)))
	var count := 26
	for i in count + 1:
		var t := float(i) / count
		var gone := 0.0
		for bite in bites:
			gone = maxf(gone, bite.y * exp(-pow((t - bite.x) * from.distance_to(to) / 0.16, 2.0)))
		var thick := lerpf(0.062, 0.05, t) * (1.0 - gone)
		radii.append(thick)
		# They bite from above.
		path.append(from.lerp(to, t) + UP * (0.045 * sin(PI * t) - 0.055 * gone))
	pole(TIMBER, path, radii, 8)
	stain(TIMBER, first, Color(1.0, 0.9, 0.68), func(there: Vector3) -> float:
		var t := (there - from).dot(to - from) / (to - from).length_squared()
		var bare := 0.0
		for bite in bites:
			bare = maxf(bare, bite.y * 1.3 * exp(-pow((t - bite.x) * from.distance_to(to) / 0.17, 2.0)))
		return bare)


## Boards that lie on their side between posts; no two as wide.
func _edge_boards(track: Track, high: float, _how: Dictionary) -> void:
	var at := track.marks(1.4, 2.2, rng)
	for s in at:
		beam(_on(track.at(s), -0.45), _lean(track, s, high + rng.randf_range(-0.02, 0.14)), 0.11, 0.1, _flat3(track.aside(s)))
	for i in at.size() - 1:
		var y := 0.08 + rng.randf() * 0.04
		while y < high - 0.1:
			var wide := minf(rng.randf_range(0.14, 0.27), high - y + 0.03)
			if y < 0.3 or not _is_off(24.0):
				board(BOARDS, _lean(track, at[i] - rng.randf_range(0.02, 0.1), y + wide / 2.0 + off(0.018), 0.065), _lean(track, at[i + 1] + rng.randf_range(0.02, 0.1), y + wide / 2.0 + off(0.018), 0.065), wide, 0.025)
			y += wide + rng.randf_range(0.02, 0.05)


## Of barrels, each through the next, half in the ground; not one barrel was as large as another.
func _edge_hoops(track: Track, high: float, _how: Dictionary) -> void:
	var s := high
	while s < track.long - high * 0.5:
		var radius := high * rng.randf_range(0.72, 1.3)
		var turned := track.way(s).rotated(off(0.34))
		var falls := track.aside(s) * off(0.5)
		var path := PackedVector3Array()
		for k in 11:
			var turn := lerpf(-0.25, PI + 0.25, k / 10.0)
			path.append(_on(track.at(s) + falls * sin(turn) * radius, sin(turn) * radius * 0.92) + _flat3(turned) * cos(turn) * radius)
		if not _is_off(18.0):
			pole(IRON if rng.randf() < 0.55 else WICKER, path, [0.017, 0.017], 5, false)
		s += radius * rng.randf_range(1.05, 1.75)


## Sticks and a string, that was a bit too long.
func _edge_string(track: Track, high: float, how: Dictionary) -> void:
	var line := track.points
	var tops := PackedVector3Array()
	for at in line:
		tops.append(_on(at, high * rng.randf_range(0.82, 1.1)) + Vector3(off(0.09), 0, off(0.09)))
		stick(_on(at, -0.3), tops[-1] + UP * rng.randf_range(0.06, 0.2), 0.02, 0.014, BARK, 6, 2.5)
		solid_round(_on(at), 0.06, high)
		ring("plot/rope_thin", tops[-1], 0.022, 0.006)
	for i in line.size() - 1:
		var sags := rng.randf_range(0.1, 0.34)
		rope(tops[i], tops[i + 1], 0.0065, sags, "plot/rope_thin")
		if how.get("rags", false):
			_rags(tops[i], tops[i + 1], sags)
	# What was over of it.
	var tail := PackedVector3Array([tops[-1]])
	for i in 7:
		tail.append(_on(line[-1] + Vector2(0.07 * i + off(0.05), 0.12 * sin(i * 1.7)), maxf(high * (0.75 - 0.3 * i), 0.01)))
	pole("plot/rope_thin", tail, [0.0065, 0.0065], 4, false)


## Rags on a string that goes from [param from] to [param to] and [param sags]: of everything that was worn in a house for fifty years, each as long as it still was.
func _rags(from: Vector3, to: Vector3, sags: float) -> void:
	var along := (to - from).normalized()
	var s := rng.randf_range(0.12, 0.3)
	var long := from.distance_to(to)
	while s < long - 0.1:
		var t := s / long
		var top := from.lerp(to, t) + Vector3.DOWN * sags * 4.0 * t * (1.0 - t)
		var down := rng.randf_range(0.13, 0.36)
		var wide := rng.randf_range(0.035, 0.09)
		var folds := rng.randf() * 9.0
		var color: Color = [Color(0.5, 0.2, 0.15), Color(0.72, 0.67, 0.55), Color(0.27, 0.33, 0.4), Color(0.6, 0.45, 0.22), Color(0.36, 0.4, 0.29), Color(0.55, 0.38, 0.36)][rng.randi() % 6]
		cloth(func(u: float, v: float) -> Vector4:
			var at := top + along * ((u - 0.5) * wide * (0.35 + 0.9 * v)) + Vector3.DOWN * v * down * (1.0 - 0.16 * absf(sin(u * 5.0 + folds))) + along.cross(UP) * 0.014 * sin(v * 6.0 + u * 7.0 + folds)
			return Vector4(at.x, at.y, at.z, 0.11 * v), 3, 5, color)
		ring("plot/rope_thin", top, 0.012, 0.006, along)
		s += rng.randf_range(0.14, 0.52)


## One trunk after another, as thick as a leg and peeled by who rubbed against it, on forks that are as thick: who leans on it weighs as much as a house.
func _edge_trunks(track: Track, high: float, _how: Dictionary) -> void:
	var at := track.marks(2.6, 4.4, rng)
	for i in at.size():
		var top := _lean(track, at[i], high - 0.12)
		stick(_on(track.at(at[i]), -0.6), top, 0.115, 0.1, BARK, 10)
		for side: float in [-1.0, 1.0]:
			stick(top - UP * 0.1, top + _flat3(track.aside(at[i])) * side * 0.17 + UP * rng.randf_range(0.22, 0.34), 0.055, 0.04, BARK, 7)
	for i in at.size() - 1:
		# The thin end of one lies on the thick one of the next.
		var a := _lean(track, at[i] - rng.randf_range(0.15, 0.5), high + off(0.03))
		var b := _lean(track, at[i + 1] + rng.randf_range(0.1, 0.4), high + 0.06 + off(0.05))
		var middle := a.lerp(b, 0.5) + Vector3.DOWN * rng.randf_range(0.02, 0.09) + _flat3(track.aside(at[i])) * off(0.07)
		pole(TIMBER, PackedVector3Array([a, a.lerp(middle, 0.5) + off3(0.018), middle, middle.lerp(b, 0.5) + off3(0.018), b]), [0.105, 0.1, 0.092, 0.084, 0.072], 11)
		for k in 2:
			var t := rng.randf_range(0.15, 0.85)
			var aside := (_flat3(track.aside(at[i])) * (1.0 if k else -1.0) + UP * off(0.6)).normalized()
			pole(TIMBER, PackedVector3Array([a.lerp(b, t) + aside * 0.07, a.lerp(b, t) + aside * rng.randf_range(0.11, 0.15)]), [0.034, 0.026], 7)


## For a man who doesn't see much, with knots that say how far he is.
func _edge_rope(track: Track, high: float, how: Dictionary) -> void:
	var at := track.marks(2.3, 3.8, rng)
	var knots := 0
	for i in at.size():
		stick(_on(track.at(at[i]), -0.5), _lean(track, at[i], high + rng.randf_range(0.02, 0.12)), 0.05, 0.042, TIMBER, 8)
		solid_round(_on(track.at(at[i])), 0.13, high)
		ring(ROPE, _lean(track, at[i], high - 0.05), 0.055, 0.017)
		if i == at.size() - 1:
			break
		var a := _lean(track, at[i], high - 0.05)
		var b := _lean(track, at[i + 1], high - 0.05)
		var sags := rng.randf_range(0.06, 0.17)
		rope(a, b, 0.017, sags)
		knots += 1
		var t := 0.5 - mini(knots, 5) * 0.024 + off(0.06)
		for k in mini(knots, 5) if how.get("knots", true) else 0:
			heap(ROPE, a.lerp(b, t) + Vector3.DOWN * (sags * 4.0 * t * (1.0 - t) + 0.034), [Vector2(0.015, 0.0), Vector2(rng.randf_range(0.028, 0.038), 0.03), Vector2(0.015, 0.062)] as Array[Vector2], 0.2, 7)
			t += rng.randf_range(0.036, 0.055)


## An old net on poles from the lake, that hangs through between them; peas climb in it when a plot has a row there.
func _edge_net(track: Track, high: float, how: Dictionary) -> void:
	var at := track.marks(1.5, 2.7, rng)
	var tops := PackedVector3Array()
	for s in at:
		tops.append(_lean(track, s, high + rng.randf_range(-0.1, 0.12), off(0.05)))
		stick(_on(track.at(s), -0.5), tops[-1] + UP * rng.randf_range(0.05, 0.3), rng.randf_range(0.04, 0.055), 0.034, BARK, 7, 2.0)
	var color := Color(how.get("color", "#" + NET_BROWN.to_html(false)))
	for i in at.size() - 1:
		var sags := rng.randf_range(0.08, 0.2)
		rope(tops[i], tops[i + 1], 0.011, sags)
		var chance := rng.randf() * 9.0
		var side := _flat3(track.aside((at[i] + at[i + 1]) / 2.0))
		# Here and there it is up from the ground, where somebody small goes under it.
		var lifts := rng.randf_range(0.2, 0.42) if _is_off(20.0) else rng.randf_range(0.0, 0.09)
		cloth(func(u: float, v: float) -> Vector4:
			var top := tops[i].lerp(tops[i + 1], u) + Vector3.DOWN * sags * 4.0 * u * (1.0 - u)
			var foot := _on(track.at(lerpf(at[i], at[i + 1], u)), 0.03 + lifts * sin(PI * u))
			var folds := (0.05 * sin(u * 9.0 + chance) + 0.03 * sin(u * 23.0 + chance)) * (0.4 + v)
			var here := top.lerp(foot, v) + side * folds
			return Vector4(here.x, here.y, here.z, 0.03 * v), maxi(5, ceili((at[i + 1] - at[i]) / 0.3)), 5, color, NET)
		var x := rng.randf_range(0.05, 0.3)
		while x < 0.96:
			lathe(BARK, tops[i].lerp(tops[i + 1], x) + Vector3.DOWN * (sags * 4.0 * x * (1.0 - x) + 0.03), [Vector2(0.0, 0.0), Vector2(0.034, 0.0), Vector2(0.034, 0.05), Vector2(0.0, 0.05)], 6, (Vector3.RIGHT + off3(0.6)).normalized())
			x += rng.randf_range(0.14, 0.4)


## Reed on end, tied to two poles by the handful. The wind has been at its top, and it is thin where somebody took from it.
func _edge_reed(track: Track, high: float, _how: Dictionary) -> void:
	var at := track.marks(1.6, 2.6, rng)
	for s in at:
		stick(_on(track.at(s), -0.5), _lean(track, s, high * rng.randf_range(0.86, 1.02), -0.07), 0.05, 0.04, BARK, 7)
	for i in at.size() - 1:
		for y: float in [high * 0.27, high * 0.7]:
			stick(_lean(track, at[i] - 0.12, y + off(0.05), 0.07), _lean(track, at[i + 1] + 0.12, y + off(0.05), 0.07), 0.024, 0.017, BARK, 5, 2.0)
	var s := 0.05
	while s < track.long:
		var up := high * (1.0 + 0.09 * _sway(s * 0.9, 2.0) - 0.2 * smoothstep(0.55, 0.9, _sway(s * 0.45, 5.0))) + off(0.07)
		var wide := rng.randf_range(0.055, 0.085)
		var foot := _on(track.at(s), -0.04) + _flat3(track.aside(s)) * off(0.025)
		var top := _lean(track, minf(s + off(0.05), track.long), up, off(0.03))
		pole(HAY, PackedVector3Array([foot, foot.lerp(top, 0.3), foot.lerp(top, 0.7), top]), [wide, wide * 0.84, wide * 0.8, wide * 0.6], 5, true)
		if rng.randf() < 0.55:
			tuft(HAY, top - UP * 0.08, (top - foot).normalized(), rng.randf_range(0.16, 0.34), 5, wide * 0.8)
		s += wide * rng.randf_range(1.25, 1.7)


## Boards with a roof of thatch on them, as thick as an arm: it says what its maker can do.
func _edge_thatched(track: Track, high: float, how: Dictionary) -> void:
	_edge_boards(track, high - 0.2, how)
	var s := 0.0
	while s < track.long:
		var side := _flat3(track.aside(s)) * rng.randf_range(0.25, 0.31)
		var over := _lean(track, s, high + 0.035 * _sway(s * 0.8, 3.0))
		var wide := rng.randf_range(0.075, 0.1)
		var along := _flat3(track.way(s)) * off(0.03)
		for way: float in [-1.0, 1.0]:
			pole(HAY, PackedVector3Array([over - side * 0.12 * way + UP * 0.02, over + side * 0.35 * way - UP * 0.055, over + side * way - UP * (0.24 + off(0.02)) + along]), [wide * 0.85, wide, wide * 0.72], 5, true)
		s += wide * 1.45
	# A ridge of the same, held down by hazel.
	var marks := track.marks(0.5, 0.9, rng)
	for i in marks.size() - 1:
		var a := _lean(track, marks[i], high + 0.035 * _sway(marks[i] * 0.8, 3.0) + 0.08)
		var b := _lean(track, marks[i + 1], high + 0.035 * _sway(marks[i + 1] * 0.8, 3.0) + 0.08)
		pole(HAY, PackedVector3Array([a - (b - a) * 0.08, b + (b - a) * 0.08]), [rng.randf_range(0.075, 0.09), 0.08], 7, true)
		var side := _flat3(track.aside(marks[i])) * 0.16
		pole(BARK, PackedVector3Array([a - side - UP * 0.06, a + UP * 0.09, a + side - UP * 0.06]), [0.012, 0.012, 0.012], 4, false)


## Of brick, low, by somebody who had never laid any: it came with the salt boats as ballast.
func _edge_bricks(track: Track, high: float, _how: Dictionary) -> void:
	var count := maxi(2, roundi(high / 0.082))
	var up := high / count
	var seams := maxi(1, ceili(track.long / 0.7))
	for i in seams:
		var a := _on(track.at(track.long * i / seams), high / 2.0 - 0.13)
		var b := _on(track.at(track.long * (i + 1) / seams), high / 2.0 - 0.13)
		var way := (b - a).normalized()
		var side := way.cross(UP).normalized()
		tint(Color(0.43, 0.4, 0.35), func() -> void: skin.box(MATTE, (a + b) / 2.0, Basis(way, side.cross(way), side), Vector3(a.distance_to(b) + 0.02, high + 0.2, 0.19), HouseSkin.SEEN))
	for row in range(-1, count + 1):
		# The last of them stand on their side.
		var is_top := row == count
		var s := rng.randf() * -0.2
		while s < track.long - 0.05:
			var wide := rng.randf_range(0.076, 0.09) if is_top else rng.randf_range(0.2, 0.25)
			var from := maxf(s, 0.0)
			var to := minf(s + wide, track.long)
			s += wide
			if to - from < 0.05 or is_top and _is_off(22.0):
				continue
			var middle := (from + to) / 2.0
			var way := (_on(track.at(to)) - _on(track.at(from))).normalized()
			var side := way.cross(UP).normalized()
			var y := up * (row + 0.5) + 0.02 * _sway(middle * 0.7, 2.0) * (row + 1.0) / count + (0.022 if is_top else 0.0)
			var size := Vector3(to - from - 0.013, up * (1.5 if is_top else 1.0) - 0.013, 0.225 + off(0.012))
			var turned := Basis(way, side.cross(way), side) * Basis.from_euler(off3(0.02))
			_brick(_lean(track, middle, y), turned, size, is_top)


## Only what one sees of it: its two sides, and with [param all] its top and its ends.
func _brick(middle: Vector3, turned: Basis, size: Vector3, all: bool) -> void:
	var on := skin.surface("outside/brick")
	var own := skin.piece()
	var starts := Vector2(rng.randf(), rng.randf())
	for face: Array in [[2, 1.0], [2, -1.0], [1, 1.0], [0, 1.0], [0, -1.0]] if all else [[2, 1.0], [2, -1.0]]:
		var normal: Vector3 = turned[face[0]] * float(face[1])
		var across := turned.x if face[0] != 0 else turned.z
		var up := normal.cross(across)
		var half := Vector2(size.x if face[0] != 0 else size.z, size.y if face[0] != 1 else size.z) / 2.0
		var four := []
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			four.append(on.add(middle + normal * size[face[0]] / 2.0 + across * corner.x * half.x + up * corner.y * half.y, (normal + (across * corner.x + up * corner.y) * 0.22).normalized(), across, starts + corner * half / 0.9, 0.0, own))
		skin._two(on, four, normal)


## Parts of something that is not there yet, on the ground in the order in which they will be needed: brass wheels with teeth, pipes, plates, and rods.
func _edge_parts(track: Track, _high: float, _how: Dictionary) -> void:
	var s := 0.15
	while s < track.long:
		var size := rng.randf_range(0.1, 0.27)
		var here := _on(track.at(s) + track.aside(s) * off(0.07))
		var metal := BRASS if rng.randf() < 0.65 else IRON
		var along := _flat3(track.way(s).rotated(off(0.7)))
		match rng.randi() % 5:
			0, 1:
				# With teeth, flat, or leaning on the one before it.
				var up := (UP + off3(0.12)).normalized()
				ring(metal, here + UP * 0.045, size, 0.024, up, 1.0, 5)
				lathe(metal, here + UP * 0.02, [Vector2(0.0, 0.0), Vector2(size * 0.24, 0.0), Vector2(size * 0.24, 0.05), Vector2(0.0, 0.05)], 9, up)
				var arm := up.cross(along).normalized()
				for turn in 3:
					var way := arm.rotated(up, turn * PI / 3.0) * size
					beam(here + UP * 0.045 - way, here + UP * 0.045 + way, 0.03, 0.016, up, metal)
				var teeth := maxi(8, roundi(size * 60.0))
				for k in teeth:
					box(metal, here + UP * 0.045 + arm.rotated(up, TAU * k / teeth) * (size + 0.026), Vector3(0.026, 0.03, 0.022), Basis(up, -TAU * k / teeth) * Basis(arm, up, arm.cross(up)))
			2:
				pole(metal, PackedVector3Array([here - along * size + UP * 0.05, here + UP * 0.05, here + along * size + UP * 0.05, here + along * (size + 0.09) + UP * 0.16]), [0.045, 0.045, 0.045, 0.045], 8)
			3:
				box(metal, here + UP * 0.02, Vector3(size * 1.7, 0.025, size * 1.2), Basis.looking_at(along) * Basis.from_euler(Vector3(off(0.06), 0, off(0.06))))
				for k in rng.randi_range(1, 4):
					lathe(IRON, here + UP * 0.03 + Vector3(off(size), 0, off(size)) * 0.6, [Vector2(0.018, 0.0), Vector2(0.018, 0.03), Vector2(0.0, 0.034)], 6)
			_:
				for k in rng.randi_range(2, 5):
					var aside := along.cross(UP) * (0.05 * k - 0.1)
					pole(metal, PackedVector3Array([here + aside - along * size + UP * 0.022, here + aside + along * size * rng.randf_range(0.8, 1.2) + UP * 0.022]), [0.014, 0.014], 6)
		s += size * 2.0 + rng.randf_range(0.06, 0.3)


# -- Gates ------------------------------------------------------------------------------------

## The posts on both sides of a gate, seen from its hinge, and so [param wide]: the leaf hangs between them, along +X.
func gate_posts(kind: String, wide: float, high: float, down: float) -> void:
	for x: float in [-0.09, wide + 0.09]:
		var foot := Vector3(x, -0.6 + minf(down, 0.0) * float(x > 0.0), 0)
		match kind:
			"iron":
				pole(IRON, PackedVector3Array([foot, Vector3(x, high + 0.15, 0)]), [0.045, 0.045], 8)
				lathe(IRON, Vector3(x, high + 0.13, 0), [Vector2(0.04, 0.0), Vector2(0.075, 0.06), Vector2(0.04, 0.13), Vector2(0.0, 0.15)], 9)
			"gap":
				pass
			"bars", "wattle":
				stick(foot, Vector3(x, high + 0.2, 0), 0.085 if kind == "bars" else 0.06, 0.075 if kind == "bars" else 0.05, BARK, 9)
			_:
				beam(foot, Vector3(x, high + 0.14, 0), 0.13, 0.13)
				box(TIMBER, Vector3(x, high + 0.16, 0), Vector3(0.17, 0.05, 0.17))
		if kind != "gap":
			solid(Vector3(x, high / 2.0, 0), Vector3(0.14, high + 0.4, 0.14))


## The leaf of a gate from its hinge along +X, its foot at y = 0.
func gate_leaf(kind: String, wide: float, high: float) -> void:
	var foot := 0.1
	var long := wide - 0.05
	match kind:
		"wattle":
			for i in 5:
				var x := 0.04 + (long - 0.04) * i / 4.0
				stick(Vector3(x, foot, 0), Vector3(x, high + 0.06, 0), 0.024, 0.02, BARK, 6)
			var row := 0
			var y := foot + 0.05
			while y < high - 0.02:
				var path := PackedVector3Array()
				for i in 5:
					path.append(Vector3(0.04 + (long - 0.04) * i / 4.0, y + off(0.01), 0.026 if (i + row) % 2 == 0 else -0.026))
				pole(WICKER, path, [0.02, 0.014], 4, false)
				y += 0.05
				row += 1
		"iron":
			for y: float in [foot + 0.08, high * 0.55, high - 0.12]:
				beam(Vector3(0.02, y, 0), Vector3(long, y, 0), 0.05, 0.02, UP, IRON)
			for i in 9:
				var x := 0.02 + (long - 0.02) * i / 8.0
				pole(IRON, PackedVector3Array([Vector3(x, foot, 0), Vector3(x, high - 0.04, 0), Vector3(x, high + 0.07, 0)]), [0.015, 0.015, 0.003], 5, false)
		"bars":
			for i in 4:
				stick(Vector3(0.02, foot + 0.14 + 0.25 * i, 0), Vector3(long, foot + 0.14 + 0.25 * i, 0), 0.035, 0.03, TIMBER, 7)
			for x: float in [0.05, long - 0.05]:
				beam(Vector3(x, foot, 0), Vector3(x, high + 0.02, 0), 0.08, 0.06)
			beam(Vector3(0.08, foot + 0.1, 0.03), Vector3(long - 0.1, high - 0.12, 0.03), 0.06, 0.03)
		"pickets", "boards":
			var count := roundi(long / (0.135 if kind == "pickets" else 0.17))
			for y: float in [foot + 0.18, high - 0.2]:
				beam(Vector3(0.02, y, -0.02), Vector3(long, y, -0.02), 0.075, 0.035)
			beam(Vector3(0.06, foot + 0.2, -0.02), Vector3(long - 0.06, high - 0.22, -0.02), 0.07, 0.03)
			for i in count:
				var t := (i + 0.5) / count
				var top := high - (0.0 if kind == "pickets" else 0.13 * (1.0 - pow(2.0 * t - 1.0, 2.0)))
				if kind == "pickets":
					_picket(Vector3(long * t, foot, 0.01), top - foot, Vector3.RIGHT, Vector3.BACK)
				else:
					board(PAINT, Vector3(long * t, foot, 0.01), Vector3(long * t, top, 0.01), long / count - 0.006, 0.024, Vector3.RIGHT)
			for y: float in [foot + 0.18, high - 0.2]:
				box(IRON, Vector3(0.16, y, 0.03), Vector3(0.34, 0.035, 0.006))


# -- Of a trade (#569) ---------------------------------------------------------------------

## Wheels on end, half in the ground, each tied to the next: what a wheelwright doesn't sell any more. No two are as large, and one in so many has lost its spokes or its rim.
func _edge_wheels(track: Track, high: float, _how: Dictionary) -> void:
	var s := 0.0
	var last := Vector3.ZERO
	while s < track.long - 0.25:
		var radius := high * rng.randf_range(0.42, 0.72)
		var sunk := radius * 2.0 - high * rng.randf_range(0.8, 1.14)
		var middle := minf(s + radius * 0.96, track.long - 0.1)
		var way := _flat3(track.way(middle))
		var side := _flat3(track.aside(middle))
		var lean := off(0.1)
		var turned := Basis(way, UP, side) * Basis(Vector3.RIGHT, lean) * Basis(Vector3.BACK, rng.randf() * TAU)
		var at := _on(track.at(middle), radius - maxf(sunk, 0.07)) + side * off(0.06)
		var kind := rng.randf()
		if kind < 0.14:
			pole(IRON, _round(at, radius, turned), [0.022, 0.022], 5, false)
		else:
			_wheel_at(at, radius, rng.randf_range(0.05, 0.075), turned, [7, 8, 9, 10][rng.randi() % 4], IRON, rng.randi() % 9 if kind < 0.5 else -1)
		if last != Vector3.ZERO:
			var tied := at - way * radius * 0.9 + UP * radius * 0.2
			rope(last, tied, 0.012, 0.03)
			ring(ROPE, tied, 0.05, 0.011, way)
		last = at + way * radius * 0.9 + UP * radius * 0.2
		s = middle + radius * 0.98


func _round(middle: Vector3, radius: float, turned: Basis) -> PackedVector3Array:
	var path := PackedVector3Array()
	for k in 23:
		var turn := TAU * k / 22.0
		path.append(middle + turned * Vector3(cos(turn) * radius, sin(turn) * radius, 0.0))
	return path


## Without mortar and without a stone that moves: each was looked at for as long as it took. Under stones on edge its top is level, for as far as the ground is.
func _edge_dry_wall(track: Track, high: float, _how: Dictionary) -> void:
	_layers(track, high - 0.16, maxi(3, roundi(high / 0.15)), 0.42, Vector2(0.16, 0.52), 0.0, 1.0, 0.028, 0.006)
	var s := 0.0
	while s < track.long - 0.05:
		var thick := minf(rng.randf_range(0.09, 0.2), track.long - s)
		var middle := s + thick / 2.0
		var way := _flat3(track.way(middle))
		var side := _flat3(track.aside(middle))
		lump(STONE, _on(track.at(middle), high - 0.055), Vector3(thick - 0.006, 0.2 + off(0.018), 0.4 + off(0.025)), 0.03, 0.006, Basis(way, UP, side) * Basis(Vector3.BACK, 0.07))
		s += thick


## The hands of clocks, on a rail of brass: of church clocks and of kitchen clocks, as they came, and each points where it stopped.
func _edge_hands(track: Track, high: float, _how: Dictionary) -> void:
	var at := track.marks(0.9, 1.5, rng)
	for s in at:
		pole(IRON, PackedVector3Array([_on(track.at(s), -0.3), _lean(track, s, high * 0.95)]), [0.016, 0.012], 6)
		lump(BRASS, _lean(track, s, high * 0.97), Vector3.ONE * 0.042, 0.02, 0.0)
	for i in at.size() - 1:
		for y: float in [0.16, 0.66]:
			pole(BRASS, PackedVector3Array([_lean(track, at[i], high * y), _lean(track, (at[i] + at[i + 1]) / 2.0, high * y - 0.012), _lean(track, at[i + 1], high * y)]), [0.009, 0.009], 5)
		var s := at[i] + 0.1
		while s < at[i + 1] - 0.05:
			var foot := _lean(track, s, high * 0.12)
			var side := _flat3(track.aside(s))
			var along := _flat3(track.way(s))
			_hand(foot, (UP + along * off(0.34)).normalized(), high * rng.randf_range(0.62, 1.04), side, rng.randi() % 4, BRASS if rng.randf() < 0.45 else IRON)
			s += rng.randf_range(0.11, 0.2)


# -- Of the Row (#571) ---------------------------------------------------------------------

## Bales of straw, one or two high as they were put down last, and some were taken again.
func _edge_bales(track: Track, high: float, _how: Dictionary) -> void:
	const TALL := 0.38
	for row in maxi(1, roundi(high / TALL)):
		var s := rng.randf() * 0.4 * row
		while s < track.long - 0.45:
			var long := rng.randf_range(0.76, 0.98)
			var middle := s + long / 2.0
			s += long + (rng.randf_range(0.03, 0.3) if rng.randf() < 0.4 else 0.02)
			if row > 0 and _sway(middle * 0.7, 2.0) > 0.12:
				continue
			var way := _flat3(track.way(middle))
			var side := _flat3(track.aside(middle))
			var turned := Basis(way, UP, side) * Basis.from_euler(Vector3(off(0.06), off(0.15), off(0.05)))
			var at := _on(track.at(middle) + track.aside(middle) * off(0.07), TALL * (0.5 + 0.95 * row) - 0.05)
			var size := Vector3(long, TALL * rng.randf_range(0.9, 1.1), rng.randf_range(0.46, 0.56))
			lump(STRAW, at, size, 0.16, 0.07, turned)
			for x: float in [-0.22, 0.2]:
				var path := PackedVector3Array()
				for k in 13:
					var turn := TAU * k / 12.0
					var out := Vector2(cos(turn), sin(turn))
					var far := 1.0 / pow(pow(absf(out.x), 3.2) + pow(absf(out.y), 3.2), 1.0 / 3.2)
					path.append(at + turned * Vector3(x * long + 0.02 * sin(turn), out.y * far * size.y * 0.5, out.x * far * size.z * 0.5))
				pole(ROPE, path, [0.011, 0.011], 4, false)
			for end: float in [-1.0, 1.0]:
				tuft(STRAW, at + turned * Vector3(end * long * 0.47, 0, 0), turned * Vector3(end, -0.1, 0), 0.15, 10, 0.12)
			tuft(STRAW, at + side * off(0.4) + UP * (0.02 - TALL * 0.4), side + off3(0.5), 0.26, 8, 0.15)


## Hurdles of hazel that lean on each other and on a stake here and there, as each was put where the last one had begun to fall.
func _edge_leaning(track: Track, high: float, _how: Dictionary) -> void:
	var s := 0.0
	var falls := 0.24
	while s < track.long - 0.3:
		var long := minf(rng.randf_range(1.15, 1.65), track.long - s)
		var tall := high * rng.randf_range(0.82, 1.1)
		falls = clampf(-falls + off(0.12), -0.42, 0.42) if rng.randf() < 0.6 else falls * 0.8
		var tip := off(0.07)
		var from := s
		var put := func(along: float, up: float, out := 0.0) -> Vector3:
			var at := minf(from + along, track.long)
			return _on(track.at(at) + track.aside(at) * (falls * up + out), up * (1.0 - 0.3 * falls * falls) + tip * (along / long - 0.5) * 2.0)
		var stakes := 5
		for k in stakes:
			var along := 0.06 + (long - 0.12) * k / (stakes - 1.0)
			stick(put.call(along, -0.12), put.call(along + off(0.02), tall + 0.06), 0.019, 0.015, BARK, 5, 0.4)
		var rows := ceili((tall - 0.12) / 0.075)
		for row in rows:
			if rng.randf() < 0.07:
				continue
			var path := PackedVector3Array()
			for k in stakes:
				path.append(put.call(0.02 + (long - 0.04) * k / (stakes - 1.0), 0.12 + row * 0.075 + off(0.012), 0.02 if (k + row) % 2 else -0.02))
			pole(WICKER, path, [0.017, 0.012], 4, false)
		if absf(falls) > 0.2:
			# What keeps it up.
			var at := minf(s + long * 0.55, track.long)
			var prop := track.at(at) + track.aside(at) * signf(falls) * (absf(falls) + 0.28)
			stick(_on(prop, -0.2), put.call(long * 0.55, tall * 0.8), 0.028, 0.022, BARK, 6, 0.5)
		s += long * rng.randf_range(0.9, 1.0)


## The ribs of something large, a pair to a place, in a row along a pole that they are tied to: pale, scrubbed, and nowhere quite as high. With "flowers" there are roses in it, and then one has to look twice (#570).
func _edge_ribs(track: Track, high: float, how: Dictionary) -> void:
	var s := rng.randf_range(0.05, 0.16)
	var bound := PackedVector3Array()
	while s < track.long - 0.04:
		var side := _flat3(track.aside(s))
		var along := _flat3(track.way(s))
		var tall := high * (0.93 + 0.1 * _sway(s * 0.9, 4.0) + off(0.05))
		var bulge := 0.17 + off(0.035)
		var turn := off(0.07)
		if not _is_off(26.0):
			for way: float in [-1.0, 1.0]:
				var path := PackedVector3Array()
				for k in 6:
					var t := k / 5.0
					# From the ground outwards, and back to each other at the top, where they don't meet.
					path.append(_on(track.at(s), -0.2 + (tall + 0.2) * t) + side * way * (0.035 + bulge * sin(PI * minf(t * 1.04, 1.0))) + along * turn * sin(PI * t))
				tint(BONE.darkened(rng.randf() * 0.16), func() -> void: pole(MATTE, path, [0.03, 0.017], 6))
		bound.append(_on(track.at(s), high * 0.27))
		s += rng.randf_range(0.19, 0.31)
	for i in bound.size() - 1:
		beam(bound[i], bound[i + 1] + UP * off(0.006), 0.045, 0.045, UP)
	if not how.get("flowers", false):
		return
	var stems: Array[PackedVector3Array] = []
	s = 0.5
	while s < track.long - 0.4:
		for way: float in [-1.0, 1.0]:
			var stem := PackedVector3Array([_on(track.at(s), -0.1)])
			var long := rng.randf_range(0.8, 1.7)
			for k in range(1, 5):
				var at := clampf(s + way * long * k / 4.0, 0.05, track.long - 0.05)
				stem.append(_on(track.at(at) + track.aside(at) * 0.13 * sin(k * 1.9 + s), high * (0.24 + 0.2 * k + off(0.05))))
			stems.append(stem)
		s += rng.randf_range(1.7, 3.1)
	_roses(stems, 0.2, 34.0, 4.5, func(way: Vector3) -> Vector3: return (way + UP * 0.3).normalized())


## Stones along a path that somebody has whitened, each as large as one could carry: they keep nothing in, and one sees them in the dark (#570).
func _edge_limed(track: Track, high: float, _how: Dictionary) -> void:
	var s := rng.randf_range(0.0, 0.2)
	while s < track.long:
		var size := Vector3(rng.randf_range(0.16, 0.3), high * rng.randf_range(0.9, 1.6), rng.randf_range(0.14, 0.24))
		tint(WHITEWASH, func() -> void: lump(MATTE, _on(track.at(s) + track.aside(s) * off(0.07), size.y * 0.2), size, minf(size.y, size.z) * 0.36, 0.02, Basis(UP, rng.randf() * TAU)), 0.05)
		s += rng.randf_range(0.42, 1.15)
