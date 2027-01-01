extends RefCounted
## The stairs in a house (#492, #494; docs/design/houses.md, "Stairs and hearths"). All are walked in the same way: a flight along a wall or free of it, closed below, with a rail on the side of the room
## and one round the hole over it. What is under it, its rail and its steps differ from house to house (HousePlan.STAIR_SIDES, RAILS and STAIR_STEPS).
##
## It builds with what the HouseShape that it is given has.

const HousePlan := preload("res://tools/houses/house_plan.gd")
const HouseSkin := preload("res://tools/houses/house_skin.gd")
const UP := Vector3.UP
## How high the rail of a stair and of its well is.
const RAIL := 0.95
## A baluster that was turned: its (radius, height), as a share of how high it is.
const TURNED: Array[Vector2] = [
	Vector2(0.03, 0.0), Vector2(0.03, 0.13), Vector2(0.018, 0.15), Vector2(0.033, 0.18), Vector2(0.018, 0.21), Vector2(0.036, 0.36), Vector2(0.029, 0.5), Vector2(0.017, 0.7), Vector2(0.031, 0.74),
	Vector2(0.018, 0.78), Vector2(0.029, 0.82), Vector2(0.029, 1.0),
]
const KNOB: Array[Vector2] = [Vector2(0.075, 0.0), Vector2(0.075, 0.025), Vector2(0.035, 0.04), Vector2(0.066, 0.085), Vector2(0.072, 0.12), Vector2(0.05, 0.165), Vector2(0.0, 0.185)]

var shape: RefCounted
var skin: HouseSkin
var plan: HousePlan


func _init(of: RefCounted) -> void:
	shape = of
	skin = of.skin
	plan = of.plan


func _astray(most: float) -> float:
	return skin.rng.randf_range(-most, most)


## A flight, with its rail and that of its well.
func build(stair: HousePlan.Stair) -> void:
	skin.hand = stair.to.hand if stair.to.floor_number > 0 else stair.from.hand
	var rect := stair.rect
	var steps := stair.steps()
	var tread_deep := stair.tread()
	var rise := stair.high / steps
	var y := stair.from.y
	var way := Vector3(stair.way.x, 0.0, stair.way.y)
	var open := Vector3(stair.open.x, 0.0, stair.open.y)
	var across := open.abs()
	var is_x := way.x != 0.0
	var basis := Basis(Vector3.RIGHT, UP, Vector3.BACK) if is_x else Basis(Vector3.BACK, UP, Vector3.LEFT)
	var low_corner := Vector3(rect.position.x, 0.0, rect.position.y)
	var high_corner := Vector3(rect.end.x, 0.0, rect.end.y)
	var foot := way.abs() * (low_corner if way.x + way.z > 0.0 else high_corner)
	var front := across.dot(high_corner if open.x + open.z > 0.0 else low_corner)
	var closed := across.dot(low_corner if open.x + open.z > 0.0 else high_corner)
	var wide := absf(front - closed)
	var place := func(along: float, high: float, z: float) -> Vector3: return foot + UP * y + way * along + UP * high + across * z
	if stair.from.floor_number < 0:
		place = skin.shared(place, (steps - 1) * tread_deep, stair.high, (closed + front) / 2.0)
	for i in steps - 1:
		var from := i * tread_deep
		var high := (i + 1) * rise
		var to := from + tread_deep
		# The tread, worn in the middle of each a little, with its nose over the riser.
		var tread: Vector3 = place.call((from + to) / 2.0, high - 0.022, (closed + front) / 2.0)
		match stair.steps_of:
			"solid":
				# A baulk of oak, hewed square.
				skin.box("inside/timber", tread + UP * (0.022 - rise / 2.0), basis, Vector3(tread_deep + 0.05, rise - 0.006, wide), HouseSkin.SEEN, 0.0, 2)
			"stone":
				skin.lump("inside/flags", tread + UP * (0.022 - rise / 2.0), basis, Vector3(tread_deep + 0.05, rise - 0.004, wide), 0.018, 0.005, HouseSkin.SEEN)
			_:
				skin.box("inside/boards", tread, basis, Vector3(tread_deep + 0.06, 0.044, wide), HouseSkin.SEEN, 0.0, 2)
		if stair.steps_of == "painted":
			# In the colour of the front door, but for a strip in the middle, where one walks.
			for side: float in [-1.0, 1.0]:
				skin.box("inside/paint", tread + across * side * wide * 0.36 + UP * 0.003, basis, Vector3(tread_deep + 0.068, 0.048, wide * 0.28), HouseSkin.SEEN, 0.0, 2)
		skin.face("inside/paint" if stair.steps_of == "painted" else "inside/boards", PackedVector3Array([place.call(from, high - rise, closed), place.call(from, high - rise, front), place.call(from, high, front), place.call(from, high, closed)]), -way, across, tread)
		skin.face("inside/boards", PackedVector3Array([place.call(from, high, closed), place.call(to, high, closed), place.call(to, high, front), place.call(from, high, front)]), UP, across, tread, HouseSkin.SOLID | HouseSkin.SHADES)
		# The boards that close it to the room.
		_close(place, Vector2(from, to), high, front, open)
		if stair.is_free:
			_close(place, Vector2(from, to), high, closed, -open)
	var last := (steps - 1) * tread_deep
	var top := stair.high
	for side: Array in [[front, open]] + ([[closed, -open]] if stair.is_free else []):
		var gone := 0.0 if stair.side_of == "boards" else last
		if stair.side_of != "boards":
			_build_side(stair, place, side[0], side[1], way, last)
		while gone < last - 0.02:
			var own := minf(skin.rng.randf_range(0.2, 0.32), last - gone)
			var tall := (gone + own / 2.0) * top / last + 0.02
			skin.box("inside/boards", place.call(gone + own / 2.0, tall / 2.0, side[0]) + (side[1] as Vector3) * (-0.006 + _astray(0.005)), Basis.IDENTITY if is_x else basis, Vector3(own - 0.008, tall, 0.03), HouseSkin.SEEN, 0.0, 1, Vector2.INF, skin.bender.parts(tall))
			gone += own
	skin.face("inside/boards", PackedVector3Array([place.call(last, top - rise, closed), place.call(last, top - rise, front), place.call(last, top, front), place.call(last, top, closed)]), -way, across, Vector3.ZERO)
	# Where the floor above lies farther on than the walls below, its edge comes to meet the last step.
	var goes: float = (skin.bend(place.call(last, top - 0.02, (closed + front) / 2.0)) - skin.bend(place.call(last, top - rise, (closed + front) / 2.0))).dot(way)
	if goes > 0.02:
		skin.box("inside/boards", place.call(last - (goes + 0.01) / 2.0, top - 0.02, (closed + front) / 2.0), basis, Vector3(goes + 0.03, 0.044, wide), HouseSkin.ALL, 0.0, 2)
	# Its high end, down to the floor.
	if stair.is_turned:
		_build_end(place, closed, front, way, last, stair.high - HousePlan.BOARDS)
	else:
		skin.wall("inside/boards", foot + UP * y + way * last, across, way, Vector2(minf(closed, front), maxf(closed, front)), 0.0, func(_s: float) -> float: return top - HousePlan.BOARDS)
	for side: Array in [[front, open]] + ([[closed, -open]] if stair.is_free else []):
		_build_stair_rail(stair, place, side[0], side[1], way, last)
	# Round the well upstairs.
	var above := stair.to.y
	for side: String in ["front", "back", "right", "left"]:
		var looks: Vector2 = HousePlan.WAYS[side]
		# A well that is wider than its stair is open beside the last step too.
		var is_beside := looks == stair.way and _beside(stair) > 0.3 and not stair.is_free
		if looks == stair.way and not is_beside or (looks == -stair.open and not stair.is_free):
			continue
		var how: Array = shape._wall_of(stair.well, side)
		var into: Vector3 = how[2]
		var a: Vector3 = how[0] + how[1] * how[3].x - into * 0.06 + UP * above
		var b: Vector3 = how[0] + how[1] * how[3].y - into * 0.06 + UP * above
		var to_wall := absf(HousePlan._edge(stair.well, side) - HousePlan._edge(stair.to.rect, side))
		if to_wall < 0.26:
			continue
		if is_beside:
			if open.x + open.z > 0.0:
				a = b - (how[1] as Vector3) * _beside(stair)
			else:
				b = a + (how[1] as Vector3) * _beside(stair)
		if looks == -stair.way:
			# From the wall to the corner post.
			var from_wall := 0.02
			if open.x + open.z > 0.0:
				a += (how[1] as Vector3) * from_wall
				b += (how[1] as Vector3) * 0.06
			else:
				a -= (how[1] as Vector3) * 0.06
				b -= (how[1] as Vector3) * from_wall
		shape.build_railing(a, b, into, "inside/timber", stair.rail)


## How far the well of [param stair] goes on beyond the flight, on its open side.
func _beside(stair: HousePlan.Stair) -> float:
	var open := stair.open
	return (stair.well.end if open.x + open.y > 0.0 else -stair.well.position).dot(open.abs()) - (stair.rect.end if open.x + open.y > 0.0 else -stair.rect.position).dot(open.abs())


## What is solid under a step on the side at [param z], which looks along [param out], between the two ends of [param span], up to [param high]: as bent as the boards before it (#540).
func _close(place: Callable, span: Vector2, high: float, z: float, out: Vector3) -> void:
	var parts := skin.bender.parts(high)
	for i in parts:
		var low := high * i / parts
		var top := high * (i + 1) / parts
		skin.face("inside/boards", PackedVector3Array([place.call(span.x, low, z), place.call(span.y, low, z), place.call(span.y, top, z), place.call(span.x, top, z)]), out, UP, place.call(0.0, 0.0, z), HouseSkin.SOLID | HouseSkin.SHADES)


## The high end of a flight that one sees from the front door, from the wall at [param closed] to its corner in the room at [param front]: a cupboard, of upright boards on two ledges, with a post at the corner.
func _build_end(place: Callable, closed: float, front: float, way: Vector3, last: float, high: float) -> void:
	var side := signf(front - closed)
	var across: Vector3 = (place.call(last, 0.0, front) - place.call(last, 0.0, closed)).normalized()
	var upright := Basis(across, UP, across.cross(UP))
	skin.face("inside/boards", PackedVector3Array([place.call(last, 0.0, closed), place.call(last, 0.0, front), place.call(last, high, front), place.call(last, high, closed)]), way, across, Vector3.ZERO)
	var gone := 0.0
	var wide := absf(front - closed) - 0.05
	while gone < wide - 0.02:
		var own := skin.rng.randf_range(0.13, 0.25)
		if wide - gone - own < 0.1:
			own = wide - gone
		# None goes quite to the floor, nor as far as the next.
		var foot := skin.rng.randf_range(0.012, 0.05)
		var middle := closed + side * (gone + own / 2.0)
		skin.box("inside/boards", place.call(last, (high + foot) / 2.0, middle) + way * (0.013 + _astray(0.006)), upright.rotated(way, _astray(0.004)), Vector3(own - 0.009, high - foot, 0.026), HouseSkin.SEEN, 0.0, 1)
		gone += own
	for at: float in [0.42, 1.66]:
		var from: Vector3 = place.call(last, at + _astray(0.05), closed + side * 0.09)
		var to: Vector3 = place.call(last, at + _astray(0.05), front - side * 0.12)
		skin.timber("inside/timber", PackedVector3Array([from + way * 0.04, to + way * 0.04]), 0.12, 0.034, way)
	skin.lathe("inside/iron", place.call(last, 1.04, front - side * 0.24) + way * 0.03, [Vector2(0.012, 0.0), Vector2(0.012, 0.03), Vector2(0.026, 0.04), Vector2(0.022, 0.062), Vector2(0.0, 0.068)], 8, way)
	# As thick as it grew; it carries the beam at the well.
	skin.timber("inside/timber", PackedVector3Array([place.call(last - 0.02, 0.0, front - side * 0.02), place.call(last - 0.02, high, front - side * 0.02)]), 0.15, 0.15, way, 0.0, HouseSkin.SEEN, 1.5)


## The string board on a side of a flight, and the rail over it, up to the floor above.
func _build_stair_rail(stair: HousePlan.Stair, place: Callable, z: float, open: Vector3, way: Vector3, last: float) -> void:
	var top := stair.high
	if stair.side_of != "stones":
		skin.timber("inside/timber", PackedVector3Array([place.call(-0.05, 0.02, z) + open * 0.02, place.call(last, top - 0.1, z) + open * 0.02]), 0.3, 0.06, open)
	var post := func(at: Vector3, high: float) -> void:
		skin.timber("inside/timber", PackedVector3Array([at, at + UP * high]), 0.11, 0.11, open, 0.0, HouseSkin.SEEN | HouseSkin.SOLID)
	post.call(place.call(-0.02, 0.0, z), RAIL + 0.3)
	if stair.rail == "turned":
		skin.lathe("inside/timber", place.call(-0.02, RAIL + 0.29, z), KNOB, 10)
	# The rail goes up with it until it is under the floor above.
	var rail_to := last * (top - HousePlan.BOARDS - HousePlan.BEAM - RAIL - 0.1) / top
	skin.timber("inside/timber", PackedVector3Array([place.call(0.0, RAIL + 0.14, z), place.call(rail_to, RAIL + 0.14 + rail_to * top / last, z)]), 0.07, 0.06, open)
	post.call(place.call(rail_to, rail_to * top / last - 0.05, z), RAIL + 0.3)
	var s := 0.14
	if stair.rail != "sticks":
		_fill(stair.rail, place.call(0.0, 0.05, z), place.call(rail_to, rail_to * top / last + 0.05, z), RAIL + 0.08, open)
		s = INF
	while s < rail_to - 0.05:
		var low := s * top / last
		shape._add_stick("inside/timber", place.call(s, low + 0.05, z), RAIL + 0.1)
		s += stair.tread() / 2.0
	for side: Vector3 in [open, -open]:
		skin.face("inside/timber", PackedVector3Array([place.call(0.0, 0.0, z), place.call(rail_to, rail_to * top / last, z), place.call(rail_to, rail_to * top / last + RAIL, z), place.call(0.0, RAIL, z)]), side, way, Vector3.ZERO, HouseSkin.SOLID)


## What is under a flight on the side at [param z], which looks along [param out], if not boards.
func _build_side(stair: HousePlan.Stair, place: Callable, z: float, out: Vector3, way: Vector3, last: float) -> void:
	var rises := stair.high / last
	var origin: Vector3 = place.call(0.0, 0.0, z)
	var floor_at := origin.y
	origin.y = 0.0
	var over := func(s: float) -> float: return floor_at + s * rises + 0.03
	match stair.side_of:
		"plaster":
			var noise := FastNoiseLite.new()
			noise.seed = skin.rng.randi() & 0xFFFF
			skin.wall("inside/limewash", origin, way, out, Vector2(0.0, last), floor_at, over, [], [], 0.4, HouseSkin.SEEN, 0.0, func(at: Vector2) -> Vector3:
				return Vector3(0.004 + 0.012 * noise.get_noise_2dv(at * 90.0), 1.0 - smoothstep(0.0, 0.4, at.y - floor_at), 0.0))
		"stones":
			skin.wall("inside/mortar", origin, way, out, Vector2(0.0, last), floor_at, over, [], [], 0.5, HouseSkin.SEEN)
			shape._lay_stones("inside/stone", origin - out * 0.02, way, out, Vector2(0.0, last), floor_at, func(s: float) -> float: return over.call(s) - 0.02)
		"panels":
			# Boards that lie deeper, in a frame, with a cupboard where it is high enough.
			skin.wall("inside/boards", origin, way, out, Vector2(0.0, last), floor_at, over, [], [], 0.5, HouseSkin.SEEN)
			var count := maxi(3, roundi(last / 0.75))
			for i in range(1, count + 1):
				var s := last * i / count - 0.05
				skin.box("inside/timber", origin + way * s + UP * (floor_at + s * rises / 2.0) + out * 0.012, Basis(way, UP, way.cross(UP)), Vector3(0.1, s * rises, 0.05), HouseSkin.SEEN)
				var from := last * (i - 1) / count
				for high: float in [0.09, 1.0, 1.95]:
					var starts := maxf(from, high / rises)
					if s - starts > 0.12:
						skin.box("inside/timber", origin + way * (starts + s) / 2.0 + UP * (floor_at + high) + out * 0.008, Basis(way, UP, way.cross(UP)), Vector3(s - starts, 0.11 if high > 0.5 else 0.18, 0.04), HouseSkin.SEEN)
			var knob := origin + way * (last * (count - 1.0) / count + 0.04) + UP * (floor_at + 0.62) + out * 0.03
			skin.lathe("inside/iron", knob, [Vector2(0.012, 0.0), Vector2(0.012, 0.03), Vector2(0.026, 0.04), Vector2(0.022, 0.062), Vector2(0.0, 0.068)], 8, out)


## What fills the space under a rail, from [param a] to [param b], the feet of its posts, which are as high as [param high]. [param out] is away from who holds it.
func _fill(kind: String, a: Vector3, b: Vector3, high: float, out: Vector3) -> void:
	var flat := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var long := flat.length()
	if long < 0.25:
		return
	var way := flat / long
	var upright := Basis(way, UP, way.cross(UP))
	match kind:
		"turned":
			var count := maxi(2, roundi(long / 0.14))
			for i in range(1, count):
				var profile: Array[Vector2] = []
				for one in TURNED:
					profile.append(Vector2(one.x, one.y * high))
				skin.lathe("inside/timber", a.lerp(b, float(i) / count), profile, 8)
		"sawn":
			# Boards, each with a waist.
			var count := maxi(2, roundi(long / 0.17))
			for i in range(1, count):
				var foot := a.lerp(b, float(i) / count)
				for part: Array in [[0.0, 0.3, 0.13], [0.3, 0.42, 0.07], [0.42, 0.66, 0.12], [0.66, 0.74, 0.06], [0.74, 1.0, 0.13]]:
					skin.box("inside/boards", foot + UP * high * (part[0] + part[1]) / 2.0, upright, Vector3(part[2], high * (part[1] - part[0]) + 0.004, 0.026), HouseSkin.SEEN, 0.0, 1)
		"bars":
			for share: float in [0.34, 0.67]:
				skin.timber("inside/timber", PackedVector3Array([a + UP * high * share, b + UP * high * share]), 0.095, 0.045, out, 0.0, HouseSkin.SEEN, 1.4)
		"rope":
			for share: float in [0.45, 0.72]:
				var path := PackedVector3Array()
				for i in 7:
					var t := i / 6.0
					path.append(a.lerp(b, t) + UP * (high * share - 0.09 * sin(PI * t)))
				skin.timber("inside/rope", path, 0.034, 0.034, out, 0.0, HouseSkin.SEEN, 0.0)


## A railing on a floor, as HouseShape.build_railing() has it, of another [param kind] than sticks.
func build_railing(a: Vector3, b: Vector3, well: Vector3, kind: String) -> void:
	var way := (b - a).normalized()
	var length := a.distance_to(b)
	var out := way.cross(UP)
	for at: Vector3 in [a, b]:
		skin.timber("inside/timber", PackedVector3Array([at, at + UP * (RAIL + (0.06 if kind == "turned" else 0.12))]), 0.1, 0.1, out, 0.0, HouseSkin.SEEN, 0.0 if kind in ["turned", "sawn"] else 1.0)
		if kind == "turned":
			skin.lathe("inside/timber", at + UP * (RAIL + 0.05), KNOB, 10)
	skin.timber("inside/timber", PackedVector3Array([a + UP * RAIL, b + UP * RAIL]), 0.09 if kind in ["turned", "sawn"] else 0.07, 0.06, UP)
	_fill(kind, a, b, RAIL, out)
	skin.box("inside/timber", (a + b) / 2.0 + UP * (RAIL / 2.0 - 0.1) + well * 0.035, Basis(way, UP, way.cross(UP)), Vector3(length + 0.1, RAIL + 0.25, 0.15), HouseSkin.SOLID)
