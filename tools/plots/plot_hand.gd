extends RefCounted
## How people lay things out: by eye, on foot, bit by bit (#495; docs/design/art-direction.md, "Made by hand, not with a ruler"). What a plot says is only about where something goes; this makes the line, the distances and the
## numbers of it such that nobody could have used a ruler. PlotBuilder and PlotEdges take every line and every distance from here, so no description can give a straight one.

## Metres between two points of a line that was bent, and how far it wanders from where it was meant to go, at most.
const FINE := 0.3
const WANDERS := 0.42


## A line, by how far one has gone along it.
class Track:
	var points: PackedVector2Array
	var gone := PackedFloat32Array()
	var long := 0.0

	func _init(line: PackedVector2Array) -> void:
		points = line
		gone.append(0.0)
		for i in range(1, line.size()):
			long += line[i].distance_to(line[i - 1])
			gone.append(long)

	func at(s: float) -> Vector2:
		var i := clampi(gone.bsearch(s) - 1, 0, points.size() - 2)
		var part := gone[i + 1] - gone[i]
		# Before its begin and after its end it goes straight on.
		return points[i] + (points[i + 1] - points[i]) * ((s - gone[i]) / maxf(part, 0.0001))

	func way(s: float) -> Vector2:
		return (at(s + 0.2) - at(s - 0.2)).normalized()

	func aside(s: float) -> Vector2:
		var ahead := way(s)
		return Vector2(-ahead.y, ahead.x)

	func cut(from: float, to: float) -> PackedVector2Array:
		var piece := PackedVector2Array([at(from)])
		for i in points.size():
			if gone[i] > from + 0.02 and gone[i] < to - 0.02:
				piece.append(points[i])
		piece.append(at(to))
		return piece

	## How far along it is closest to [param where].
	func nearest(where: Vector2) -> float:
		var best := INF
		var s := 0.0
		for i in points.size() - 1:
			var near := Geometry2D.get_closest_point_to_segment(where, points[i], points[i + 1])
			if near.distance_to(where) < best:
				best = near.distance_to(where)
				s = gone[i] + near.distance_to(points[i])
		return s

	## Places along it for posts, stones and such, from [param least] to [param most] metres apart: as somebody steps them out. Its two ends are among them.
	func marks(least: float, most: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
		var all := PackedFloat32Array([0.0])
		while long - all[-1] > most:
			all.append(all[-1] + rng.randf_range(least, most))
		# The last two share what is left.
		if all.size() > 1 and long - all[-1] < least * 0.7:
			all[-1] = (all[-2] + long) / 2.0
		all.append(long)
		return all


static func _noise(seed_number: int, wide: float) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = seed_number
	noise.frequency = 1.0 / wide
	noise.fractal_octaves = 2
	return noise


## A line through [param through] as somebody walks it, or sets a fence along it: round where it turns, and never quite straight between. The share [param wanders] is how far it is from where it was meant to go. A
## line that is not [param closed] begins and ends where it says.
static func bent(through: PackedVector2Array, closed := false, wanders := 1.0, seed_number := 0) -> PackedVector2Array:
	var points := through.duplicate()
	if closed and points[0].distance_to(points[-1]) < 0.01:
		points.remove_at(points.size() - 1)
	var count := points.size()
	var line := PackedVector2Array()
	for i in count if closed else count - 1:
		var b := points[i]
		var c := points[(i + 1) % count]
		var a := points[posmod(i - 1, count)] if closed or i > 0 else b - (c - b)
		var d := points[(i + 2) % count] if closed or i + 2 < count else c + (c - b)
		var parts := maxi(1, ceili(b.distance_to(c) / FINE))
		for k in parts:
			line.append(_between(a, b, c, d, float(k) / parts))
	line.append(points[0] if closed else points[-1])
	var track := Track.new(line)
	var slow := _noise(seed_number, 11.0)
	var fast := _noise(seed_number + 7, 3.4)
	var made := PackedVector2Array()
	for i in line.size():
		var s := track.gone[i]
		var ends := 1.0 if closed else smoothstep(0.0, 1.6, minf(s, track.long - s))
		made.append(line[i] + track.aside(s) * ends * wanders * WANDERS * clampf(1.5 * slow.get_noise_2dv(line[i]) + 0.55 * fast.get_noise_2dv(line[i]), -1.0, 1.0))
	if closed:
		made[-1] = made[0]
	return made


## A curve from [param b] to [param c], that comes from [param a] and goes on to [param d]: a Catmull-Rom spline by the root of the distances, which doesn't loop in a short part next to a long one.
static func _between(a: Vector2, b: Vector2, c: Vector2, d: Vector2, t: float) -> Vector2:
	var t0 := 0.0
	var t1 := t0 + sqrt(maxf(a.distance_to(b), 0.01))
	var t2 := t1 + sqrt(maxf(b.distance_to(c), 0.01))
	var t3 := t2 + sqrt(maxf(c.distance_to(d), 0.01))
	var at := lerpf(t1, t2, t)
	var one := a.lerp(b, (at - t0) / (t1 - t0))
	var two := b.lerp(c, (at - t1) / (t2 - t1))
	var three := c.lerp(d, (at - t2) / (t3 - t2))
	return one.lerp(two, (at - t0) / (t2 - t0)).lerp(two.lerp(three, (at - t1) / (t3 - t1)), (at - t1) / (t2 - t1))


## Where somebody puts [param count] things of which the first stands at [param first]: each next to one that is there, wherever there was room, and at least [param apart] metres from all others. [param is_free] says of a
## place whether something can stand there. There may be fewer.
static func next_to(first: Vector2, count: int, apart: float, is_free: Callable, rng: RandomNumberGenerator) -> PackedVector2Array:
	var all := PackedVector2Array()
	var tries := 0
	while all.size() < count and tries < 400:
		tries += 1
		var at := first + Vector2.from_angle(rng.randf() * TAU) * rng.randf() * 0.5 * float(tries > 1)
		if not all.is_empty():
			# Mostly by the last ones.
			var by := all[maxi(0, all.size() - 1 - rng.randi() % mini(all.size(), 3))]
			at = by + Vector2.from_angle(rng.randf() * TAU) * apart * rng.randf_range(1.02, 1.75)
		elif tries > 40:
			at = first + Vector2.from_angle(rng.randf() * TAU) * rng.randf() * 0.03 * tries
		if is_free.call(at) and not Array(all).any(func(other: Vector2) -> bool: return other.distance_to(at) < apart):
			all.append(at)
	return all


## How straight [param line] is where it is straightest: the metres over which it stays within [param off] of a ruler. For who checks a plot.
static func straightest(line: PackedVector2Array, off := 0.05) -> float:
	var track := Track.new(line)
	var best := 0.0
	var from := 0.0
	while from < track.long - best:
		var to := from + maxf(best, 0.6)
		while to <= track.long and _is_straight(track, from, to, off):
			best = maxf(best, to - from)
			to += 0.3
		from += 0.4
	return best


static func _is_straight(track: Track, from: float, to: float, off: float) -> bool:
	var a := track.at(from)
	var b := track.at(to)
	var s := from
	while s < to:
		if track.at(s).distance_to(Geometry2D.get_closest_point_to_segment(track.at(s), a, b)) > off:
			return false
		s += 0.3
	return true


## What is wrong with how [param at], four things or more of one kind, stand: in a line, on a circle, or all as far from the next; or "".
static func too_neat(at: PackedVector2Array) -> String:
	if at.size() < 4:
		return ""
	var middle := Vector2.ZERO
	for one in at:
		middle += one / at.size()
	var xx := 0.0
	var yy := 0.0
	var xy := 0.0
	for one in at:
		var off := one - middle
		xx += off.x * off.x
		yy += off.y * off.y
		xy += off.x * off.y
	var way := Vector2.from_angle(0.5 * atan2(2.0 * xy, xx - yy))
	var most := 0.0
	for one in at:
		most = maxf(most, absf((one - middle).cross(way)))
	if most < 0.12:
		return "in a line"
	var nexts := PackedFloat32Array()
	for one in at:
		var least := INF
		for other in at:
			if other != one:
				least = minf(least, one.distance_to(other))
		nexts.append(least)
	if _varies(nexts) < 0.05:
		return "all as far from the next"
	# The circle that fits them best (Kåsa).
	var plane := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var right := Vector3.ZERO
	for one in at:
		var off := one - middle
		var row := Vector3(off.x, off.y, 1.0)
		for i in 3:
			plane[i] += row * row[i]
		right += row * off.length_squared()
	var solves := Basis(plane[0], plane[1], plane[2])
	if at.size() > 5 and absf(solves.determinant()) > 0.001:
		var found := solves.inverse() * right
		var centre := middle + Vector2(found.x, found.y) / 2.0
		var aways := PackedFloat32Array()
		for one in at:
			aways.append(one.distance_to(centre))
		# Three heaps are always on some circle: only what goes round it bit by bit is on one that somebody drew.
		var turns := Array(at).map(func(one: Vector2) -> float: return (one - centre).angle())
		turns.sort()
		var gaps := PackedFloat32Array()
		for i in turns.size():
			gaps.append(fposmod(turns[(i + 1) % turns.size()] - turns[i], TAU))
		gaps.sort()
		if _varies(aways) < 0.03 and _varies(gaps.slice(0, -1)) < 0.6:
			return "on a circle"
	return ""


## How much [param of] differ from each other, as a share of their mean.
static func _varies(of: PackedFloat32Array) -> float:
	var mean := 0.0
	for one in of:
		mean += one / of.size()
	var off := 0.0
	for one in of:
		off += (one - mean) * (one - mean) / of.size()
	return sqrt(off) / maxf(mean, 0.001)
