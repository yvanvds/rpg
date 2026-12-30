extends RefCounted
## Lays stones that fit each other as a mason does with what the field gives (#492; docs/design/houses.md, "Every piece by itself"): the outline of each, on a wall or a floor of which one
## says how large it is. HouseSkin makes them round.


## The outlines of the stones between s [param span].x and .y, from [param foot] up to what [param top] says of s, round the [param holes] in it. They are about [param size] wide and high,
## and [param gap] apart.
static func lay(span: Vector2, foot: float, top: Callable, holes: Array[Rect2], size: Vector2, gap: float, rng: RandomNumberGenerator) -> Array[PackedVector2Array]:
	var highest := foot
	for i in 9:
		highest = maxf(highest, top.call(lerpf(span.x, span.y, i / 8.0)))
	var seeds := PackedVector2Array()  # In sizes of a stone, so that all are wider than high.
	var y := foot
	while y < highest:
		var high := size.y * rng.randf_range(0.7, 1.4)
		var s := span.x - size.x * rng.randf_range(0.0, 0.5)
		while s < span.y:
			var wide := size.x * rng.randf_range(0.55, 1.6)
			seeds.append(Vector2(s + wide / 2.0, y + high * rng.randf_range(0.28, 0.72)) / size)
			s += wide
		y += high
	var laid: Array[PackedVector2Array] = []
	for i in seeds.size():
		var at := seeds[i]
		var stone := PackedVector2Array([at + Vector2(-1.6, -1.6), at + Vector2(1.6, -1.6), at + Vector2(1.6, 1.6), at + Vector2(-1.6, 1.6)])
		for j in seeds.size():
			var other := seeds[j] - at
			if j != i and other.length_squared() < 10.0:
				stone = _cut(stone, at + other / 2.0, other)
		for k in stone.size():
			stone[k] *= size
		stone = _cut(stone, Vector2(span.x, 0.0), Vector2.LEFT)
		stone = _cut(stone, Vector2(span.y, 0.0), Vector2.RIGHT)
		stone = _cut(stone, Vector2(0.0, foot), Vector2.UP)
		var middle := (at * size).clamp(Vector2(span.x, foot), Vector2(span.y, highest))
		var before := Vector2(middle.x - 0.1, top.call(maxf(middle.x - 0.1, span.x)))
		var after := Vector2(middle.x + 0.1, top.call(minf(middle.x + 0.1, span.y)))
		stone = _cut(stone, before, Vector2(before.y - after.y, after.x - before.x))
		for hole in holes:
			stone = _beside(stone, hole)
		if stone.size() < 3:
			continue
		for one in Geometry2D.offset_polygon(stone, -gap / 2.0):
			if area(one) > size.x * size.y * 0.08:
				laid.append(_rounded(one, rng))
	return laid


static func area(stone: PackedVector2Array) -> float:
	var sum := 0.0
	for i in stone.size():
		sum += stone[i].cross(stone[(i + 1) % stone.size()])
	return absf(sum) / 2.0


## What is left of [param stone] on the near side of the line through [param at] that [param beyond] looks away from.
static func _cut(stone: PackedVector2Array, at: Vector2, beyond: Vector2) -> PackedVector2Array:
	var left := PackedVector2Array()
	for i in stone.size():
		var here := stone[i]
		var next := stone[(i + 1) % stone.size()]
		var a := (here - at).dot(beyond)
		var b := (next - at).dot(beyond)
		if a <= 0.0:
			left.append(here)
		if (a < 0.0 and b > 0.0) or (a > 0.0 and b < 0.0):
			left.append(here.lerp(next, a / (a - b)))
	return left


## The largest part of it that is beside [param hole].
static func _beside(stone: PackedVector2Array, hole: Rect2) -> PackedVector2Array:
	if stone.size() < 3:
		return stone
	var box := Rect2(stone[0], Vector2.ZERO)
	for point in stone:
		box = box.expand(point)
	if not box.intersects(hole):
		return stone
	var best := PackedVector2Array()
	var most := 0.0
	for cut: Array in [[hole.position, Vector2.RIGHT], [hole.end, Vector2.LEFT], [hole.position, Vector2.DOWN], [hole.end, Vector2.UP]]:
		var part := _cut(stone, cut[0], cut[1])
		if part.size() >= 3 and area(part) > most:
			most = area(part)
			best = part
	return best


## Without its corners, which a stone from the field has lost.
static func _rounded(stone: PackedVector2Array, rng: RandomNumberGenerator) -> PackedVector2Array:
	# Two that nearly touch are one corner.
	var corners := PackedVector2Array()
	for i in stone.size():
		if stone[i].distance_to(stone[(i + 1) % stone.size()]) > 0.035:
			corners.append(stone[i])
	if corners.size() < 3:
		corners = stone
	var round := PackedVector2Array()
	for i in corners.size():
		var here := corners[i]
		var share := rng.randf_range(0.2, 0.36)
		round.append(here.lerp(corners[posmod(i - 1, corners.size())], share))
		round.append(here.lerp(corners[(i + 1) % corners.size()], share))
	return round
