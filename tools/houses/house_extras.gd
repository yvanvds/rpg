extends RefCounted
## What a house has beside its walls, roofs, rooms and hearths (#494; docs/design/houses.md, "What an addition can be"): the stair on the outside, the gallery, the underside of a room over a gate, the
## little roof over a window in the slope, the bones of what isn't finished, a door that was boarded up; and what tells who lives there: a counter, a hatch for the bees, a sign, a bit of brass.
##
## It builds with what the HouseShape that it is given has. What a house has of the last kind is in its file, by the room that it is on.

const HousePlan := preload("res://tools/houses/house_plan.gd")
const HouseSkin := preload("res://tools/houses/house_skin.gd")
const HouseRoof := preload("res://tools/houses/house_roof.gd")
const HouseShore := preload("res://tools/houses/house_shore.gd")
const HouseBrook := preload("res://tools/houses/house_brook.gd")
const UP := Vector3.UP
const DORMER_PITCH := 0.95
## A step of the stair on the outside: so many up to a floor, and how thick its treads are.
const RISERS := HousePlan.STEPS + 1
const PLANK := 0.055
const BARREL: Array[Vector2] = [Vector2(0.0, 0.0), Vector2(0.27, 0.0), Vector2(0.33, 0.22), Vector2(0.35, 0.45), Vector2(0.33, 0.68), Vector2(0.27, 0.9), Vector2(0.24, 0.9), Vector2(0.24, 0.86), Vector2(0.0, 0.86)]
const SKEP: Array[Vector2] = [Vector2(0.2, 0.0), Vector2(0.23, 0.03), Vector2(0.215, 0.06), Vector2(0.235, 0.1), Vector2(0.215, 0.14), Vector2(0.22, 0.18), Vector2(0.19, 0.22), Vector2(0.175, 0.27), Vector2(0.12, 0.31), Vector2(0.0, 0.345)]

var shape: RefCounted
var skin: HouseSkin
var plan: HousePlan


func _init(of: RefCounted) -> void:
	shape = of
	skin = of.skin
	plan = of.plan


func build() -> void:
	for opening in plan.openings:
		match opening.look:
			"dormer": _build_dormer(opening)
			"hatch": _build_hatch(opening)
			"counter": _build_counter(opening)
			"cupboard": HouseShore.new(shape).build_cupboard(opening)
	for one in plan.boarded:
		_build_boarded(one)
	for stair in plan.outside_stairs:
		_build_stair(stair)
	for gallery in plan.galleries:
		_build_gallery(gallery)
	for block in plan.blocks:
		if block.kind == "gate_room":
			_build_underside(block)
	for room in plan.rooms:
		if room.is_bare:
			_build_bones(room)
			continue
		if plan.how(room.id, "sign", "") != "":
			_build_sign(room, plan.how(room.id, "sign", ""))
		if plan.how(room.id, "skeps", 0) > 0:
			_hang_skeps(room, int(plan.how(room.id, "skeps", 0)))
		if plan.how(room.id, "candle", false):
			_set_candle(room)
		if plan.how(room.id, "gold_door", false):
			_add_gold_door(room)
		if plan.how(room.id, "on_door", "") != "":
			_put_on_door(plan.how(room.id, "on_door", ""))
		if plan.how(room.id, "barrels", 0) > 0:
			_put_barrels(room, int(plan.how(room.id, "barrels", 0)))
	# Last, so that the dice fall for the rest of the house as if they were not there.
	if plan.how("house", "small_door", "") != "":
		_cut_small_door(plan.how("house", "small_door", ""))
	_nail_shoes(int(plan.how("house", "shoes", 0)), plan.how("house", "shoes_hang", "up"))
	if plan.how("house", "door_patch", "") != "":
		_patch_door(plan.how("house", "door_patch", ""))
	if plan.how("house", "porch_paint", "") == "hall":
		for porch in plan.porches:
			_gild_porch(porch)
	if plan.how("house", "halves", false):
		_halve_door()
	for room in plan.rooms:
		if int(plan.how(room.id, "hutches", 0)) > 0:
			_build_hutches(room, int(plan.how(room.id, "hutches", 0)))
	if not plan.banked().is_empty():
		_build_bank()


func _astray(most: float) -> float:
	return skin.rng.randf_range(-most, most)


static func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


## [the middle of the wall that an opening is in, at height 0 and s 0; the way along it; the way out] of [param opening].
func _way_of(opening: HousePlan.Opening) -> Array[Vector3]:
	var along := Vector3.RIGHT if opening.along == "x" else Vector3.BACK
	var out := Vector3.BACK if opening.along == "x" else Vector3.RIGHT
	return [out * opening.at, along, out * (-1.0 if opening.rooms[0] == null else 1.0)]


func _inside(opening: HousePlan.Opening) -> HousePlan.Room:
	return opening.rooms[0] if opening.rooms[0] != null else opening.rooms[1]


## A post, a beam: solid too with [param is_solid].
func _beam(a: Vector3, b: Vector3, wide: float, deep: float, out: Vector3, is_solid := false, bow := 0.6) -> void:
	skin.timber("outside/timber", PackedVector3Array([a, b]), wide, deep, out, 0.0, HouseSkin.SEEN | (HouseSkin.SOLID if is_solid else 0), bow)


# -- In the walls and the roof ----------------------------------------------------

## The wall round a window in the slope of the roof, and the roof on that.
func _build_dormer(opening: HousePlan.Opening) -> void:
	var how := _way_of(opening)
	var along := how[1]
	var out := how[2]
	var room := _inside(opening)
	var block := room.block
	var roof: HouseRoof = shape._roof_of[block]
	skin.hand = room.hand
	var plane := how[0] + out * opening.thick / 2.0
	var wide := opening.wide / 2.0 + 0.15
	var plate := opening.y + opening.high + 0.14
	var span := Vector2(opening.middle - wide, opening.middle + wide)
	var top := func(s: float) -> float: return plate + DORMER_PITCH * (wide - absf(s - opening.middle)) + 0.12
	var hole := Rect2(opening.middle - opening.wide / 2.0, opening.y, opening.wide, opening.high)
	var foot := roof.under(_flat(plane + along * opening.middle)) + 0.05
	skin.wall("outside/limewash", plane, along, out, span, minf(foot, opening.y - 0.1), top, [hole], [opening.middle])
	for way: float in [-1.0, 1.0]:
		var post := plane + along * (opening.middle + way * (opening.wide / 2.0 + 0.075)) + out * 0.0
		_beam(post + UP * minf(foot, opening.y - 0.2), post + UP * plate, 0.15, 0.14, out)
		# Its cheeks, as far as the old roof is lower.
		var side := plane + along * (opening.middle + way * wide)
		var deep := opening.thick + (HousePlan.DORMER.y - HousePlan.ROOF_KNEE) / block.pitch + 0.2
		for part: Vector2 in Array(HouseSkin.lines(0.0, deep, 0.3)).slice(1).map(func(s: float) -> Vector2: return Vector2(s - deep / ceilf(deep / 0.3 - 0.01), s)):
			var points := PackedVector3Array()
			for s: float in [part.x, part.y]:
				var at := side - out * s
				points.append(at + UP * minf(roof.under(_flat(at)) + 0.04, plate + 0.1))
			for s: float in [part.y, part.x]:
				points.append(side - out * s + UP * (plate + 0.12))
			skin.face("outside/limewash", points, along * way, out, side)
	_beam(plane + along * (span.x - 0.06) + UP * plate, plane + along * (span.y + 0.06) + UP * plate, 0.16, 0.16, out)
	_beam(plane + along * (span.x + 0.02) + UP * (opening.y - 0.09), plane + along * (span.y - 0.02) + UP * (opening.y - 0.09), 0.15, 0.17, out)
	var a := plane + along * (span.x - 0.2) + out * 0.24
	var b := plane + along * (span.y + 0.2) - out * (opening.thick + (HousePlan.DORMER.y - HousePlan.ROOF_KNEE) / block.pitch + 0.75)
	var little: HouseRoof = HouseRoof.over_dormer(Rect2(_flat(a), Vector2.ZERO).expand(_flat(b)), plate - 0.2 * DORMER_PITCH - 0.08, DORMER_PITCH, skin.rng.randi(), "z" if opening.along == "x" else "x", room.hand.age, roof.stuff)
	little.hides = func(at: Vector2) -> bool:
		# Nor where the side of it would come through the ceiling.
		var farther_in := at - _flat(out) * 0.15
		return little.top(at) < roof.top(at) - 0.12 or little.top(farther_in) < roof.top(farther_in) and little.under(farther_in) < roof.under(farther_in)
	little.parts[0].crowns = Vector2(0.95, 0.0) if out.x + out.z > 0.0 else Vector2(0.0, 0.95)
	little.build(skin)


## A little door in the wall at the height of one's face, to tell the bees what they have to know.
func _build_hatch(opening: HousePlan.Opening) -> void:
	var how := _way_of(opening)
	skin.hand = _inside(opening).hand
	var middle := how[0] + how[1] * opening.middle + UP * (opening.y + opening.high / 2.0)
	var basis := Basis(how[1], UP, how[1].cross(UP))
	for side: Array in [["outside/paint", 0.1], ["inside/boards", -0.1]]:
		for i in 3:
			skin.box(side[0], middle + how[1] * opening.wide * ((i + 0.5) / 3.0 - 0.5) + how[2] * float(side[1]), basis, Vector3(opening.wide / 3.0 - 0.008, opening.high - 0.02, 0.03), HouseSkin.SEEN | HouseSkin.SHADES, 0.0, 1)
		skin.box(side[0], middle + how[2] * (float(side[1]) * 1.25), basis, Vector3(opening.wide - 0.06, 0.09, 0.024), HouseSkin.SEEN)
	for y: float in [-0.14, 0.14]:
		skin.box("outside/iron", middle + how[2] * 0.118 - how[1] * opening.wide * 0.2 + UP * y, basis, Vector3(opening.wide * 0.5, 0.035, 0.01), HouseSkin.SEEN)
	skin.lathe("outside/iron", middle + how[2] * 0.12 + how[1] * opening.wide * 0.33, [Vector2(0.03, 0.0), Vector2(0.034, 0.02), Vector2(0.0, 0.035)], 8, how[2])
	# A sill to rest one's elbows on.
	var sill := how[0] + how[1] * opening.middle + how[2] * (HousePlan.WALL / 2.0 + 0.06) + UP * (opening.y - 0.03)
	_beam(sill - how[1] * (opening.wide / 2.0 + 0.16), sill + how[1] * (opening.wide / 2.0 + 0.16), 0.2, 0.07, UP)


## A window without glass on the street, with a board to sell over, and its flap up.
func _build_counter(opening: HousePlan.Opening) -> void:
	var how := _way_of(opening)
	var along := how[1]
	var out := how[2]
	skin.hand = _inside(opening).hand
	var foot := how[0] + along * opening.middle + UP * opening.y
	var basis := Basis(along, UP, along.cross(UP))
	var far := HousePlan.WALL / 2.0
	for i in 3:
		skin.box("outside/boards", foot + out * (far + 0.02 + 0.17 * i) + UP * 0.03, basis, Vector3(opening.wide + 0.3, 0.05, 0.165), HouseSkin.SEEN | (HouseSkin.SOLID if i == 1 else 0), 0.0, 0)
	for way: float in [-1.0, 1.0]:
		var at := foot + along * way * (opening.wide / 2.0 - 0.1)
		_beam(at + out * far - UP * 0.5, at + out * (far + 0.38) - UP * 0.02, 0.08, 0.08, along)
		_beam(at + out * (far + 0.05) + UP * 0.55, at + out * (far + 0.72) + UP * (opening.high - 0.23), 0.045, 0.045, along)
	# It hangs from under the eaves, and keeps the rain off what is for sale.
	var up := (out * 0.95 - UP * 0.24).normalized()
	var flap := Basis(along, up.cross(along), up)
	for i in 4:
		skin.box("outside/paint", foot + UP * (opening.high - 0.03) + out * (far + 0.05) + up * (0.1 + 0.2 * i), flap, Vector3(opening.wide - 0.04, 0.03, 0.192), HouseSkin.SEEN | HouseSkin.SHADES, 0.0, 0)
	# What is for sale: candles, from thin to thick.
	for i in 11:
		var at := foot + out * (far + 0.1 + 0.18 * float(i % 2) + _astray(0.02)) + along * (opening.wide * (i / 10.0 - 0.5) * 0.82) + UP * 0.055
		var thick := 0.018 + 0.002 * i
		var high := 0.12 + 0.02 * ((i * 7) % 5) + 0.008 * i
		skin.lathe("outside/limewash", at, [Vector2(thick, 0.0), Vector2(thick, high), Vector2(thick * 0.4, high + 0.01), Vector2(0.004, high + 0.012), Vector2(0.003, high + 0.03), Vector2(0.0, high + 0.03)], 8)


## A door that nobody goes through any more: its boards, more boards across them, and before it still its step.
func _build_boarded(one: Dictionary) -> void:
	var room: HousePlan.Room = one.room
	var out2: Vector2 = HousePlan.WAYS[one.side]
	var out := Vector3(out2.x, 0.0, out2.y)
	var along := Vector3.RIGHT if one.side in ["front", "back"] else Vector3.BACK
	var edge := HousePlan._edge(room.block.rect, one.side)
	var foot := out.abs() * (edge + (out.x + out.z) * HousePlan.WALL / 2.0) + along * float(one.middle) + UP * room.y
	var basis := Basis(along, UP, along.cross(UP))
	skin.hand = one.hand
	for side: Array in [["outside", out, HousePlan.WALL / 2.0 + 0.035], ["inside", -out, HousePlan.WALL / 2.0 + 0.02]]:
		var at := foot + (side[1] as Vector3) * float(side[2])
		for i in 5:
			skin.box(side[0] + "/boards", at + along * (i - 2) * 0.23 + UP * HousePlan.DOOR.y / 2.0, basis, Vector3(0.222, HousePlan.DOOR.y, 0.035), HouseSkin.SEEN, 0.0, 1)
		for way: float in [-1.0, 1.0]:
			skin.timber(side[0] + "/timber", PackedVector3Array([at + along * way * 0.65, at + along * way * 0.65 + UP * (HousePlan.DOOR.y + 0.1)]), 0.15, 0.1, side[1])
		skin.timber(side[0] + "/timber", PackedVector3Array([at - along * 0.8 + UP * (HousePlan.DOOR.y + 0.08), at + along * 0.8 + UP * (HousePlan.DOOR.y + 0.08)]), 0.17, 0.12, side[1])
		for y: float in [0.55, 1.2, 1.85]:
			skin.box(side[0] + "/boards", at + (side[1] as Vector3) * 0.035 + UP * (y + _astray(0.08)), basis * Basis(Vector3.BACK, _astray(0.09)), Vector3(1.4 + _astray(0.12), 0.2, 0.03), HouseSkin.SEEN, 0.0, 0)
	var was := HousePlan.Opening.new()
	was.kind = "door"
	was.along = "x" if one.side in ["front", "back"] else "z"
	was.at = out.abs().dot(foot)
	was.middle = one.middle
	was.wide = HousePlan.DOOR.x
	was.high = HousePlan.DOOR.y
	was.rooms.assign([room, null] if out.x + out.z > 0.0 else [null, room])
	shape._build_step(was)


# -- On the outside -----------------------------------------------------------------

## A stair along the wall, open below, with a landing on posts before its door.
func _build_stair(stair: HousePlan.Outside) -> void:
	skin.hand = stair.hand
	var way := Vector3(stair.way.x, 0.0, stair.way.y)
	var out2: Vector2 = HousePlan.WAYS[stair.side]
	var out := Vector3(out2.x, 0.0, out2.y)
	var from := stair.rect.position if stair.way.x + stair.way.y > 0.0 else stair.rect.end
	var wall := HousePlan._edge(stair.rect, HousePlan.OPPOSITE[stair.side])
	var foot := way.abs() * (from.x * absf(way.x) + from.y * absf(way.z)) + out.abs() * wall
	var place := func(along: float, high: float, off: float) -> Vector3: return foot + way * along + UP * high + out * off
	var top := stair.room.y
	var rise := top / RISERS
	var wide := HousePlan.LANDING_WIDE
	var run := HousePlan.STEPS * HousePlan.TREAD
	place = skin.shared(place, run, top, wide / 2.0)
	var basis := Basis(way, UP, way.cross(UP))
	for i in HousePlan.STEPS:
		var high := (i + 1) * rise
		var middle: Vector3 = place.call((i + 0.5) * HousePlan.TREAD, high - PLANK / 2.0, wide / 2.0)
		if i < 2:
			# Its foot is of stone, or it would rot.
			skin.lump("outside/stone", middle - UP * 0.17, basis, Vector3(HousePlan.TREAD + 0.03, 0.42, wide - 0.02), 0.05, 0.012, HouseSkin.SEEN)
		else:
			skin.box("outside/boards", middle, basis, Vector3(HousePlan.TREAD + 0.05, PLANK, wide - 0.1), HouseSkin.SEEN, 0.0, 2)
		skin.box("outside/boards", middle - UP * 0.09, basis, Vector3(HousePlan.TREAD + 0.001, 0.235, wide), HouseSkin.SOLID)
	for off: float in [0.07, wide - 0.07]:
		_beam(place.call(0.3, 0.12, off), place.call(run + 0.05, top - 0.16, off), 0.27, 0.07, out, false, 0.3)
	# The landing.
	var size := HousePlan.LANDING
	var middle: Vector3 = place.call(run + size / 2.0, top, wide / 2.0)
	for i in 6:
		skin.box("outside/boards", middle + way * size * ((i + 0.5) / 6.0 - 0.5) - UP * PLANK / 2.0, basis, Vector3(size / 6.0 - 0.008, PLANK, wide + 0.04), HouseSkin.SEEN, 0.0, 2)
	skin.box("outside/boards", middle - UP * 0.12, basis, Vector3(size, 0.235, wide), HouseSkin.SOLID | HouseSkin.SHADES)
	for s: float in [run + 0.08, run + size - 0.08]:
		var post: Vector3 = place.call(s, 0.0, wide - 0.1)
		skin.lump("outside/stone", post + UP * 0.05, Basis(UP, _astray(0.5)), Vector3(0.36, 0.3, 0.36), 0.09, 0.014, HouseSkin.SEEN)
		_beam(post + UP * 0.15, post + UP * (top - 0.05), 0.18, 0.18, out, true, 1.2)
		_beam(place.call(s, top - 0.15, 0.0), place.call(s, top - 0.15, wide + 0.06), 0.16, 0.16, UP)
		_beam(place.call(s, top - 0.95, 0.03), place.call(s, top - 0.2, 0.7), 0.12, 0.1, way)
	# The rail on its outer side, up the flight and round the landing.
	var rail := wide - 0.07
	var high: float = shape.RAIL
	for s: float in [0.12, run / 2.0, run - 0.05]:
		var at: Vector3 = place.call(s, s / run * (top - rise) + rise * 0.5, rail)
		_beam(at, at + UP * (high + 0.2), 0.11, 0.11, out, true)
	var lift := rise * 0.5 + high
	_beam(place.call(0.05, lift + 0.05, rail), place.call(run, lift + top - rise, rail), 0.08, 0.07, UP)
	var s := 0.3
	while s < run - 0.12:
		shape._add_stick("outside/timber", place.call(s, s / run * (top - rise) + rise * 0.6, rail), high)
		s += 0.16
	for side: Vector3 in [out, -out]:
		skin.face("outside/timber", PackedVector3Array([place.call(0.0, 0.0, rail), place.call(run, top - rise, rail), place.call(run, top - rise + high + 0.1, rail), place.call(0.0, high + 0.1, rail)]), side, way, Vector3.ZERO, HouseSkin.SOLID)
	shape.build_railing(place.call(run + 0.02, top, rail), place.call(run + size - 0.05, top, rail), out, "outside/timber")
	if not plan.galleries.any(func(gallery: HousePlan.Gallery) -> bool: return gallery.flight == stair):
		shape.build_railing(place.call(run + size - 0.05, top, 0.08), place.call(run + size - 0.05, top, rail), way, "outside/timber")


## A floor on posts before a door upstairs, with a rail round it.
func _build_gallery(gallery: HousePlan.Gallery) -> void:
	skin.hand = gallery.hand
	var rect := gallery.rect
	var out2: Vector2 = HousePlan.WAYS[gallery.side]
	var out := Vector3(out2.x, 0.0, out2.y)
	var along := Vector3.RIGHT if gallery.side in ["front", "back"] else Vector3.BACK
	var y := gallery.room.y
	var wall := out.abs() * HousePlan._edge(rect, HousePlan.OPPOSITE[gallery.side])
	var far := absf(out2.dot(rect.size))
	var span := Vector2(rect.position.x, rect.end.x) if along.x > 0.0 else Vector2(rect.position.y, rect.end.y)
	var place := func(s: float, high: float, off: float) -> Vector3: return wall + along * s + UP * high + out * off
	var basis := Basis(along, UP, along.cross(UP))
	var long := span.y - span.x
	skin.boards("outside/boards", rect, y - 0.01, Rect2(), along.x > 0.0)
	skin.box("outside/boards", place.call((span.x + span.y) / 2.0, y - 0.075, far / 2.0), basis, Vector3(long, 0.12, far), HouseSkin.ALL, 0.3)
	var count := maxi(2, roundi(long / 0.85))
	for i in count + 1:
		var s := lerpf(span.x + 0.08, span.y - 0.08, float(i) / count)
		_beam(place.call(s, y - 0.23, -0.1), place.call(s, y - 0.23, far + 0.09 + _astray(0.03)), 0.15, 0.17, UP)
	var posts := maxi(2, ceili(long / 3.4))
	for i in posts + 1:
		var s := lerpf(span.x + 0.12, span.y - 0.12, float(i) / posts)
		if i in range(1, posts) and plan.openings.any(func(opening: HousePlan.Opening) -> bool: return opening.kind == "door" and opening.is_outside() and opening.y < 1.0 and absf(opening.middle - s) < opening.wide / 2.0 + 0.35):
			# Not in the way of who comes out below.
			continue
		var at: Vector3 = place.call(s, 0.0, far - 0.12)
		skin.lump("outside/stone", at + UP * 0.05, Basis(UP, _astray(0.5)), Vector3(0.36, 0.3, 0.36), 0.09, 0.014, HouseSkin.SEEN)
		_beam(at + UP * 0.15, at + UP * (y - 0.4), 0.2, 0.2, out, true, 1.3)
		for way: float in [-1.0, 1.0]:
			if i == 0 and way < 0.0 or i == posts and way > 0.0:
				continue
			_beam(at + UP * (y - 1.2) + along * way * 0.05, at + UP * (y - 0.42) + along * way * 0.75, 0.13, 0.1, out, false, 1.4)
	_beam(place.call(span.x - 0.06, y - 0.4, far - 0.12), place.call(span.y + 0.06, y - 0.4, far - 0.12), 0.2, 0.18, UP)
	var rail := far - 0.07
	shape.build_railing(place.call(span.x + 0.06, y, rail), place.call(span.y - 0.06, y, rail), out, "outside/timber")
	for end: float in [span.x + 0.06, span.y - 0.06]:
		if gallery.flight != null and (end < (span.x + span.y) / 2.0) == (gallery.flight.way.x + gallery.flight.way.y > 0.0):
			# There one comes up.
			continue
		shape.build_railing(place.call(end, y, 0.1), place.call(end, y, rail), along * (-1.0 if end < span.y - 1.0 else 1.0), "outside/timber")


## What carries a room over a gate, seen by who drives under it.
func _build_underside(block: HousePlan.Block) -> void:
	skin.hand = plan.builder(block)
	var rect := block.outer()
	var y := block.level(block.low) - HousePlan.BOARDS
	var xs := HouseSkin.lines(rect.position.x, rect.end.x, 0.7)
	var zs := HouseSkin.lines(rect.position.y, rect.end.y, 0.7)
	skin.sheet("outside/boards", xs, zs, func(_at: Vector2) -> float: return y, false, Callable(), HouseSkin.ALL)
	var count := maxi(3, roundi(block.rect.size.x / 0.75))
	for i in count + 1:
		var x := lerpf(rect.position.x + 0.42, rect.end.x - 0.42, float(i) / count) + _astray(0.05)
		_beam(Vector3(x, y - 0.1, rect.position.y - 0.12), Vector3(x, y - 0.1, rect.end.y + 0.12), 0.2, 0.22, UP, false, 1.0)
	for z: float in [rect.position.y + 0.12, rect.end.y - 0.12]:
		_beam(Vector3(rect.position.x + 0.2, y + 0.06, z), Vector3(rect.end.x - 0.2, y + 0.06, z), 0.34, 0.32, Vector3.BACK * signf(z - rect.get_center().y), false, 0.8)
		for way: float in [-1.0, 1.0]:
			# Bent braces, so that it looks like a gate.
			var side := rect.get_center().x + way * (block.rect.size.x / 2.0)
			var path := PackedVector3Array()
			for i in 6:
				var t := i / 5.0
				path.append(Vector3(side - way * (0.06 + 0.95 * t - 0.16 * sin(PI * t)), y - 1.15 + 1.05 * t + 0.16 * sin(PI * t), z))
			skin.timber("outside/timber", path, 0.17, 0.16, Vector3.BACK, 0.0, HouseSkin.SEEN, 0.3)
			shape.cut_timber("outside/timber", PackedVector3Array([Vector3(side - way * 0.03, 0.1, z), Vector3(side - way * 0.03, y, z)]), 0.22, 0.2, Vector3.BACK, HouseSkin.SEEN | HouseSkin.SOLID, 0.6)


## What isn't finished: posts and beams on their stones, one wall woven, and a cradle that somebody couldn't wait to hang there.
func _build_bones(room: HousePlan.Room) -> void:
	skin.hand = room.hand
	var rect := room.rect.grow(HousePlan.WALL * 0.5)
	var side := room.block.side
	var is_right := side == "right"
	# The old wall is the fourth side.
	var near := (rect.position.x if is_right else rect.end.x) + (0.16 if is_right else -0.16)
	var far := rect.end.x if is_right else rect.position.x
	var plate := HousePlan.PLINTH + 2.35
	var half := rect.size.y / 2.0
	var middle := rect.get_center().y
	for z: float in [rect.position.y, rect.end.y]:
		for i in 3:
			var x := lerpf(near, far, i / 2.0)
			var at := Vector3(x, 0.0, z)
			skin.lump("outside/stone", at + UP * 0.12, Basis(UP, _astray(0.4)), Vector3(0.46, 0.42, 0.42), 0.09, 0.014, HouseSkin.ALL)
			_beam(at + UP * 0.3, at + UP * plate, 0.2, 0.2, Vector3.BACK, true, 1.0)
			if i > 0:
				_beam(at + UP * (plate - 0.75), at + UP * (plate - 0.1) + Vector3((near - far) * 0.16, 0.0, 0.0), 0.12, 0.1, Vector3.BACK, false, 1.3)
		_beam(Vector3(near, plate, z), Vector3(far + signf(far - near) * 0.22, plate, z), 0.21, 0.2, Vector3.BACK, false, 0.8)
	for i in 3:
		var x := lerpf(near, far, i / 2.0)
		_beam(Vector3(x, plate + 0.12, rect.position.y - 0.18), Vector3(x, plate + 0.12, rect.end.y + 0.18), 0.19, 0.2, UP, false, 1.0)
		if i == 1:
			continue
		# Of the rafters two pairs stand already.
		for way: float in [-1.0, 1.0]:
			_beam(Vector3(x, plate + 0.2, middle + way * (half + 0.12)), Vector3(x, plate + 0.2 + HousePlan.PITCH * half, middle), 0.15, 0.14, Vector3.RIGHT, false, 0.8)
		_beam(Vector3(x, plate + 0.2 + HousePlan.PITCH * half * 0.55, middle - half * 0.45), Vector3(x, plate + 0.2 + HousePlan.PITCH * half * 0.55, middle + half * 0.45), 0.13, 0.12, Vector3.RIGHT)
	_beam(Vector3(near, plate + 0.2 + HousePlan.PITCH * half, middle), Vector3(far, plate + 0.2 + HousePlan.PITCH * half, middle), 0.14, 0.14, UP)
	for one: Array in [[Vector3(near, 0.33, rect.position.y), Vector3(far, 0.33, rect.position.y), Vector3.BACK], [Vector3(far, 0.33, rect.position.y), Vector3(far, 0.33, rect.end.y), Vector3.RIGHT]]:
		_beam(one[0], one[1], 0.2, 0.2, one[2], true)
	_beam(Vector3(far, plate, rect.position.y), Vector3(far, plate, rect.end.y), 0.2, 0.18, Vector3.RIGHT)
	# The woven wall, at the back.
	var x := minf(near, far) + 0.14
	var to := maxf(near, far) - 0.14
	var stakes := 0
	while x < to:
		_beam(Vector3(x, 0.42, rect.position.y), Vector3(x + _astray(0.03), plate - 0.08, rect.position.y), 0.045, 0.045, Vector3.BACK, false, 1.5)
		x += 0.34
		stakes += 1
	var y := 0.47
	var row := 0
	while y < plate - 0.55:
		var path := PackedVector3Array()
		for i in stakes * 2 + 1:
			path.append(Vector3(lerpf(minf(near, far) + 0.08, maxf(near, far) - 0.08, i / (stakes * 2.0)), y + _astray(0.008), rect.position.y + (0.03 if (i / 2 + row) % 2 == 0 else -0.03) * float(i % 2 == 1)))
		skin.timber("outside/timber", path, 0.034, 0.022, Vector3.BACK, 0.0, HouseSkin.SEEN, 0.3)
		y += 0.052
		row += 1
	skin.box("outside/timber", Vector3((near + far) / 2.0, plate / 2.0 + 0.1, rect.position.y), Basis.IDENTITY, Vector3(absf(far - near), plate - 0.6, 0.08), HouseSkin.SOLID | HouseSkin.SHADES)
	# The cradle.
	var hangs := Vector3((near + far) / 2.0, 0.0, middle + 0.35)
	for way: float in [-1.0, 1.0]:
		skin.box("outside/timber", hangs + Vector3(way * 0.36, (plate + 1.35) / 2.0, 0.0), Basis.IDENTITY, Vector3(0.016, plate - 1.3, 0.016), HouseSkin.SEEN)
		skin.box("outside/boards", hangs + Vector3(way * 0.42, 1.16, 0.0), Basis(Vector3.BACK, -way * 0.12), Vector3(0.025, 0.42, 0.4), HouseSkin.SEEN)
		skin.box("outside/boards", hangs + Vector3(0.0, 1.1, way * 0.19), Basis(Vector3.RIGHT, way * 0.2), Vector3(0.84, 0.26, 0.022), HouseSkin.SEEN)
	skin.box("outside/boards", hangs + UP * 0.98, Basis.IDENTITY, Vector3(0.82, 0.022, 0.34), HouseSkin.SEEN)


# -- Who lives there ------------------------------------------------------------------

## A board in the gable of the porch at [param room], with [param text] on it.
func _build_sign(room: HousePlan.Room, text: String) -> void:
	for porch in plan.porches:
		if _inside(porch.door) != room:
			continue
		skin.bender.goes_out = false
		skin.hand = porch.hand
		var at := Vector3(porch.rect.get_center().x, HousePlan.PLINTH + shape.PORCH_PLATE + 0.31, porch.rect.end.y + 0.03)
		for i in 2:
			skin.box("outside/boards", at + UP * (i - 0.5) * 0.225, Basis.IDENTITY, Vector3(2.3 - 0.1 * i, 0.22, 0.04), HouseSkin.SEEN, 0.0, 0)
		# As the boards lean.
		var along := (skin.bend(at + Vector3.RIGHT) - skin.bend(at + Vector3.LEFT)).normalized()
		var out := along.cross(skin.bend(at + UP * 0.2) - skin.bend(at)).normalized()
		shape.signs.append({"text": text, "at": Transform3D(Basis(along, out.cross(along), out), skin.bend(at) + out * 0.045), "high": 0.135, "room": Vector2(2.2, 0.445), "hand": "brush"})
		skin.bender.goes_out = true
		return
	# A room without a door of its own has it on the front wall, beside its window (#579): one board, on two nails.
	for opening in plan.openings:
		if opening.kind != "window" or room not in opening.rooms or opening.along != "x" or opening.at < room.rect.get_center().y:
			continue
		skin.hand = room.hand
		var before := opening.middle - opening.wide / 2.0 - room.rect.position.x
		var after := room.rect.end.x - opening.middle - opening.wide / 2.0
		var wide := minf(maxf(before, after) - 0.3, 1.35)
		var x := room.rect.position.x + before / 2.0 if before > after else room.rect.end.x - after / 2.0
		var at := skin.bend(Vector3(x, opening.y + opening.high * 0.72, room.block.outer().end.y + 0.045))
		var turned := Basis(Vector3.BACK, -0.06)
		skin.bender.goes_out = false
		skin.box("outside/boards", at, turned, Vector3(wide, 0.3, 0.036), HouseSkin.SEEN, 0.0, 0)
		for side: float in [-1.0, 1.0]:
			skin.box("outside/iron", at + turned * Vector3(side * (wide / 2.0 - 0.06), 0.03 * side, 0.02), turned, Vector3(0.022, 0.022, 0.012), HouseSkin.SEEN, 0.0, 0)
		skin.bender.goes_out = true
		shape.signs.append({"text": text, "at": Transform3D(turned, at + turned * Vector3(0.0, 0.0, 0.022)), "high": 0.14, "room": Vector2(wide - 0.2, 0.26), "hand": "brush"})
		return


## Skeps under the eaves of the part with [param room], to dry.
func _hang_skeps(room: HousePlan.Room, count: int) -> void:
	skin.hand = room.hand
	var block := room.block
	var roof: HouseRoof = shape._roof_of[block]
	for z: float in [block.outer().end.y + 0.5, block.outer().position.y - 0.5]:
		var is_front := z > block.rect.get_center().y
		for i in count / 2:
			var x := lerpf(block.rect.position.x + 0.3, block.rect.end.x - 0.3, (i + 0.5) / (count / 2)) + _astray(0.05)
			if plan.openings.any(func(opening: HousePlan.Opening) -> bool: return opening.is_outside() and opening.along == "x" and (opening.at > block.rect.get_center().y) == is_front and absf(opening.middle - x) < opening.wide / 2.0 + 0.28):
				continue
			if plan.blocks.any(func(other: HousePlan.Block) -> bool: return other != block and other.outer().grow(0.3).has_point(Vector2(x, z))):
				continue
			# Low enough that one sees them under the edge.
			var edge := roof.parts[0].ground
			var hangs := roof.under(Vector2(x, edge.end.y - 0.05 if is_front else edge.position.y + 0.05)) - 0.32 - 0.1 * float(i % 3)
			var beam := roof.under(Vector2(x, z))
			skin.lathe("outside/thatch", Vector3(x, hangs, z), SKEP, 11)
			skin.box("outside/timber", Vector3(x, (hangs + 0.3 + beam) / 2.0, z), Basis.IDENTITY, Vector3(0.014, beam - hangs - 0.28, 0.014), HouseSkin.SEEN)


## A candle that burns all evening behind the windows of [param room], on a stand.
func _set_candle(room: HousePlan.Room) -> void:
	skin.hand = room.hand
	var taken := room.taken + room.free
	var at := room.rect.get_center()
	for corner: Vector2 in [Vector2(0.18, 0.18), Vector2(0.82, 0.18), Vector2(0.18, 0.82), Vector2(0.82, 0.82)]:
		var there := room.rect.position + room.rect.size * corner
		if not taken.any(func(one: Rect2) -> bool: return one.grow(0.3).has_point(there)):
			at = there
			break
	var foot := Vector3(at.x, room.y, at.y)
	skin.lathe("inside/timber", foot, [Vector2(0.0, 0.0), Vector2(0.24, 0.0), Vector2(0.22, 0.06), Vector2(0.06, 0.1), Vector2(0.05, 0.75), Vector2(0.16, 0.84), Vector2(0.18, 0.88), Vector2(0.0, 0.88)], 12)
	skin.lathe("inside/limewash", foot + UP * 0.88, [Vector2(0.075, 0.0), Vector2(0.07, 0.62), Vector2(0.05, 0.64), Vector2(0.0, 0.62)], 12)
	skin.box("inside/timber", foot + UP * 0.6, Basis.IDENTITY, Vector3(0.36, 1.2, 0.36), HouseSkin.SOLID)
	shape.candles.append(foot + UP * 1.46)
	room.taken.append(Rect2(at - Vector2.ONE * 0.25, Vector2.ONE * 0.5))


## The brass that turns on a chimney, bought from a gnome: a hood that looks away from the wind.
func add_cowl(head: Vector3) -> void:
	skin.lathe("outside/brass", head, [Vector2(0.34, 0.0), Vector2(0.33, 0.05), Vector2(0.2, 0.12), Vector2(0.17, 0.42), Vector2(0.21, 0.44), Vector2(0.21, 0.48), Vector2(0.0, 0.48)], 14)
	var turns := HouseSkin.new(0)
	turns.rng.seed = skin.rng.randi()
	turns.hand = skin.hand
	# Along +X: its mouth; behind it the fin that turns it.
	turns.lathe("outside/brass", Vector3(-0.2, 0.26, 0.0), [Vector2(0.0, -0.06), Vector2(0.12, -0.03), Vector2(0.2, 0.06), Vector2(0.24, 0.2), Vector2(0.25, 0.42), Vector2(0.31, 0.58), Vector2(0.3, 0.585), Vector2(0.23, 0.42), Vector2(0.18, 0.12), Vector2(0.0, 0.06)], 14, Vector3.RIGHT)
	turns.lathe("outside/brass", Vector3.ZERO, [Vector2(0.15, 0.0), Vector2(0.15, 0.16), Vector2(0.0, 0.16)], 12)
	turns.box("outside/brass", Vector3(-0.42, 0.34, 0.0), Basis.IDENTITY, Vector3(0.42, 0.06, 0.02), HouseSkin.SEEN)
	turns.box("outside/brass", Vector3(-0.62, 0.4, 0.0), Basis(Vector3.BACK, 0.12), Vector3(0.3, 0.34, 0.014), HouseSkin.SEEN)
	shape.vanes.append({"at": skin.bend(head + UP * 0.49), "skin": turns})


## A cartwheel that lies on four irons over a chimney of [param size], for a stork to build on (#569).
func add_stork_wheel(head: Vector3, size: Vector2) -> void:
	var tips := Basis(Vector3(0.6, 0.0, 0.8).normalized(), 0.055)
	var hub := head + Vector3(0.03, 0.74, -0.02)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			skin.timber("outside/iron", PackedVector3Array([head + Vector3(x * size.x * 0.4, 0.0, z * size.y * 0.4), hub + tips * Vector3(x * 0.37, -0.03, z * 0.37)]), 0.03, 0.03, Vector3(0.0, 0.0, 1.0), 0.3, HouseSkin.SEEN, 0.0)
	skin.lathe("outside/timber", hub - UP * 0.11, [Vector2(0.07, 0.0), Vector2(0.11, 0.05), Vector2(0.12, 0.12), Vector2(0.09, 0.2), Vector2(0.0, 0.21)], 10)
	const PARTS := 18
	for i in PARTS:
		var way := Vector3.RIGHT.rotated(UP, TAU * i / PARTS)
		var on := Vector3.RIGHT.rotated(UP, TAU * (i + 1) / PARTS)
		var along := (on - way).normalized()
		var middle := (way + on) / 2.0
		skin.box("outside/timber", hub + tips * middle * 0.66, tips * Basis(along, UP, along.cross(UP)), Vector3(0.245, 0.075, 0.085), HouseSkin.SEEN, 0.0, 0)
		skin.box("outside/iron", hub + tips * middle * 0.71, tips * Basis(along, UP, along.cross(UP)), Vector3(0.255, 0.08, 0.014), HouseSkin.SEEN, 0.0, 0)
		if i % 3 != 2 or i == 8:
			skin.timber("outside/timber", PackedVector3Array([hub + tips * way * 0.1, hub + tips * way * 0.63]), 0.042, 0.042, UP, 0.0, HouseSkin.SEEN, 0.2)


## The holes of a dovecote between the timbers of [param frame], with the ends of hazel sticks in them.
func add_holes(frame: RefCounted, origin: Vector3, along: Vector3, out: Vector3, span: Vector2, low: float, high: Callable, holes: Array[Rect2]) -> void:
	var basis := Basis(along, UP, along.cross(UP))
	var y := low + 0.5
	var row := 0
	while y < 7.0:
		var s := span.x + 0.3 + 0.17 * (row % 2)
		while s < span.y - 0.25:
			var at := Vector2(s, y)
			if y < high.call(s) - 0.4 and frame.far(at) > 0.1 and not holes.any(func(hole: Rect2) -> bool: return hole.grow(0.24).has_point(at)):
				var middle := origin + along * s + UP * y + out * 0.03
				skin.box("outside/mortar", middle, basis, Vector3(0.15, 0.19, 0.03), HouseSkin.SEEN, 1.0, 1)
				skin.box("outside/timber", middle + out * 0.03 - UP * 0.115, basis, Vector3(0.23, 0.03, 0.1), HouseSkin.SEEN)
				for i in skin.rng.randi_range(1, 3):
					var way := (out + along * _astray(0.25) + UP * skin.rng.randf_range(0.0, 0.3)).normalized()
					var stick := middle + along * _astray(0.05) + UP * (-0.07 + 0.035 * i)
					var long := skin.rng.randf_range(0.14, 0.3)
					skin.lathe("outside/timber", stick, [Vector2(0.011, 0.0), Vector2(0.011, long), Vector2(0.0, long)], 5, way)
			s += 0.36
		y += 0.37
		row += 1


## A door for somebody as high as a hand and a half, in the wall of a room high up.
func _add_gold_door(room: HousePlan.Room) -> void:
	skin.hand = room.hand
	for side: String in ["front", "right", "left"]:
		for span in plan._spans(room, side):
			if span.y - span.x < 0.8:
				continue
			var out2: Vector2 = HousePlan.WAYS[side]
			var out := Vector3(out2.x, 0.0, out2.y)
			var along := Vector3.RIGHT if side in ["front", "back"] else Vector3.BACK
			var at := out.abs() * (HousePlan._edge(room.rect, side) + (out2.x + out2.y) * (HousePlan.WALL + 0.07)) + along * (span.x + 0.4) + UP * (room.y + 0.75)
			var basis := Basis(along, UP, along.cross(UP))
			for i in 3:
				skin.box("outside/brass", at + along * (i - 1) * 0.095, basis, Vector3(0.092, 0.46 + 0.05 * float(i == 1), 0.03), HouseSkin.SEEN, 0.0, 1)
			_beam(at + along * -0.18 - UP * 0.25, at + along * -0.18 + UP * 0.27, 0.06, 0.07, out)
			_beam(at + along * 0.18 - UP * 0.25, at + along * 0.18 + UP * 0.27, 0.06, 0.07, out)
			_beam(at + along * -0.22 + UP * 0.3, at + along * 0.22 + UP * 0.3, 0.07, 0.09, out)
			_beam(at + along * -0.24 - UP * 0.27 + out * 0.06, at + along * 0.24 - UP * 0.27 + out * 0.06, 0.05, 0.2, UP)
			return


## What is on the front door: "0", "flame" or "skep".
func _put_on_door(what: String) -> void:
	for door: Dictionary in shape.doors:
		if door.opening != plan.front_door:
			continue
		var opening: HousePlan.Opening = door.opening
		var how := _way_of(opening)
		var leaf: HouseSkin = door.skin
		var into := how[2] * (-1.0 if (opening.into == 0) == (how[2].x + how[2].z > 0.0) else 1.0)
		var on_leaf := how[1] * (0.0 if opening.look != "wide" else (0.25 * opening.wide if opening.hinge_high else -0.25 * opening.wide))
		var at := how[0] + how[1] * opening.middle + on_leaf + into * (opening.thick / 2.0 - 0.06 - 0.012) + UP * (opening.y + 1.62)
		var basis := Basis(how[1], UP, how[1].cross(UP))
		var out := -into
		match what:
			"0":
				for i in 12:
					var a := TAU * i / 12.0
					var b := TAU * (i + 1) / 12.0
					var from := Vector3(cos(a) * 0.075, sin(a) * 0.125, 0.0)
					var to := Vector3(cos(b) * 0.075, sin(b) * 0.125, 0.0)
					var way := basis * (to - from)
					leaf.box("inside/brass", at + basis * ((from + to) / 2.0) + out * 0.008, Basis(way.normalized(), out, way.normalized().cross(out)), Vector3(way.length() + 0.012, 0.014, 0.03), HouseSkin.SEEN)
			"flame":
				leaf.lathe("inside/brass", at - UP * 0.12 + out * 0.03, [Vector2(0.0, 0.0), Vector2(0.05, 0.03), Vector2(0.062, 0.09), Vector2(0.045, 0.16), Vector2(0.02, 0.23), Vector2(0.0, 0.29)], 10)
				leaf.box("inside/brass", at + UP * 0.13 + out * 0.012, basis, Vector3(0.09, 0.09, 0.024), HouseSkin.SEEN)
			"crest":
				HouseBrook.new(shape).paint_crest(leaf, at - UP * 1.62, how[1], out, opening.wide, opening.high)
			"skep":
				for i in 7:
					var wide := 0.3 * sqrt(maxf(1.0 - pow(i / 7.2, 2.4), 0.05))
					leaf.box("inside/timber", at + UP * (0.045 * i - 0.12) + out * 0.004, basis, Vector3(wide, 0.036, 0.016), HouseSkin.SEEN, 0.35)


## The shoes of horses over the front door, [param count] of them, by people who have luck to keep in (#505): with their ends "up", or "down", or one "crooked", on its last nail.
func _nail_shoes(count: int, hangs: String) -> void:
	if count == 0:
		return
	var door: HousePlan.Opening = plan.front_door
	skin.hand = plan.hands[0]
	var how := _way_of(door)
	var head := how[0] + how[1] * door.middle + how[2] * (HousePlan.WALL / 2.0 + 0.105) + UP * (door.y + door.high + 0.27)
	for i in count:
		var at := head + how[1] * ((i - (count - 1) / 2.0) * 0.21 + _astray(0.012)) + UP * (_astray(0.02) - 0.03 * absf(i - (count - 1) / 2.0))
		var turn: float = {"up": 0.0, "down": PI, "crooked": 2.35}.get(hangs, 0.0) + _astray(0.14)
		var flat := Basis(how[1], UP, how[1].cross(UP)) * Basis(Vector3.BACK, turn)
		var before := Vector3.INF
		for k in 10:
			var round := PI * (1.0 + 0.16) * (k / 9.0 - 0.5) - PI / 2.0
			var there := at + flat * Vector3(cos(round) * 0.062, sin(round) * 0.075 + 0.01, 0.0)
			if before != Vector3.INF:
				var way := (there - before).normalized()
				skin.box("outside/iron", (there + before) / 2.0, Basis(way, how[2].cross(way), how[2]), Vector3(there.distance_to(before) + 0.008, 0.024 - 0.008 * absf(k / 4.5 - 1.0), 0.014), HouseSkin.SEEN, 0.2, 0)
			before = there


## A small door that stands in the lower half of the front door, for the small people who live there (#505): painted [param paint] (HouseSkin.TILES), with a frame, a knob and a step of its own. Both doors open as one.
func _cut_small_door(paint: String) -> void:
	for door: Dictionary in shape.doors:
		if door.opening != plan.front_door:
			continue
		var opening: HousePlan.Opening = door.opening
		var how := _way_of(opening)
		var leaf: HouseSkin = door.skin
		var into := how[2] * (-1.0 if (opening.into == 0) == (how[2].x + how[2].z > 0.0) else 1.0)
		var out := -into
		var wide := opening.wide * 0.5
		var high := opening.high * 0.47
		var foot := how[0] + how[1] * (opening.middle - opening.wide * 0.06) + into * (opening.thick / 2.0 - 0.06 - 0.012) + UP * (opening.y + 0.09)
		var basis := Basis(how[1], UP, how[1].cross(UP))
		for i in 4:
			var tall := high - 0.035 * absf(i - 1.5) * absf(i - 1.5)
			leaf.box("inside/" + paint, foot + how[1] * ((i - 1.5) * wide / 4.0) + UP * tall / 2.0 + out * 0.018, basis, Vector3(wide / 4.0 - 0.005, tall, 0.03), HouseSkin.SEEN, 0.0, 1)
		for side: float in [-1.0, 1.0]:
			leaf.box("inside/timber", foot + how[1] * side * (wide / 2.0 + 0.025) + UP * high / 2.0 + out * 0.02, basis, Vector3(0.045, high + 0.02, 0.05), HouseSkin.SEEN, 0.0, 1)
			leaf.box("inside/iron", foot + how[1] * -wide * 0.24 + UP * high * (0.5 + 0.3 * side) + out * 0.036, basis, Vector3(wide * 0.5, 0.03, 0.012), HouseSkin.SEEN)
		leaf.box("inside/timber", foot + UP * (high + 0.035) + out * 0.025, basis, Vector3(wide + 0.13, 0.055, 0.065), HouseSkin.SEEN, 0.0, 0)
		leaf.lathe("inside/brass", foot + how[1] * wide * 0.36 + UP * high * 0.52 + out * 0.034, [Vector2(0.012, 0.0), Vector2(0.012, 0.02), Vector2(0.03, 0.035), Vector2(0.026, 0.055), Vector2(0.0, 0.062)], 10, out)


## A piece of another door, [param paint] (HouseSkin.TILES), over the hole in this one: three boards of what was left, each as long as it was (#571).
func _patch_door(paint: String) -> void:
	for door: Dictionary in shape.doors:
		if door.opening != plan.front_door:
			continue
		var opening: HousePlan.Opening = door.opening
		var how := _way_of(opening)
		var leaf: HouseSkin = door.skin
		var into := how[2] * (-1.0 if (opening.into == 0) == (how[2].x + how[2].z > 0.0) else 1.0)
		var out := -into
		var middle := how[0] + how[1] * (opening.middle + opening.wide * 0.1) + into * (opening.thick / 2.0 - 0.06 - 0.012) + UP * (opening.y + opening.high * 0.36)
		var basis := Basis(how[1], UP, how[1].cross(UP)) * Basis(Vector3.BACK, 0.09)
		for i in 3:
			var high: float = [0.52, 0.6, 0.44][i]
			var at := middle + basis * Vector3((i - 1) * 0.168, [0.02, -0.03, 0.05][i], 0.0) + out * 0.014
			leaf.box("inside/" + paint, at, basis, Vector3(0.163, high, 0.026), HouseSkin.SEEN, 0.0, 1)
			for side: float in [-1.0, 1.0]:
				leaf.box("inside/iron", at + basis * Vector3(0.02 * side, side * (high / 2.0 - 0.07), 0.0) + out * 0.014, basis, Vector3(0.02, 0.02, 0.008), HouseSkin.SEEN)


## Cuts the front door across, so that one can lean on the lower half of it (#579): the rails that the cut is between, and a bolt. Both halves open as one.
func _halve_door() -> void:
	for door: Dictionary in shape.doors:
		if door.opening != plan.front_door:
			continue
		var opening: HousePlan.Opening = door.opening
		var how := _way_of(opening)
		var leaf: HouseSkin = door.skin
		var out := how[2] * (1.0 if (opening.into == 0) == (how[2].x + how[2].z > 0.0) else -1.0)
		var middle := how[0] + how[1] * opening.middle - out * (opening.thick / 2.0 - 0.06 - 0.012) + UP * (opening.y + opening.high * 0.52)
		var basis := Basis(how[1], UP, how[1].cross(UP))
		var wide := opening.wide - 0.05
		leaf.box("inside/iron", middle + out * 0.004, basis, Vector3(wide, 0.026, 0.02), HouseSkin.SEEN, 1.0, 1)
		# The upper one hangs a little askew, and the lower one has a shelf where three generations had their elbows.
		leaf.box("inside/paint", middle + UP * 0.085 + out * 0.016, basis * Basis(Vector3.BACK, 0.014), Vector3(wide, 0.125, 0.03), HouseSkin.SEEN, 0.0, 1)
		leaf.box("inside/paint", middle - UP * 0.085 + out * 0.016, basis, Vector3(wide, 0.12, 0.03), HouseSkin.SEEN, 0.0, 1)
		leaf.box("inside/timber", middle - UP * 0.026 + out * 0.045, basis * Basis(Vector3.BACK, -0.008), Vector3(wide - 0.02, 0.034, 0.09), HouseSkin.SEEN, 0.0, 1)
		leaf.box("inside/iron", middle + UP * 0.07 - how[1] * wide * 0.2 + out * 0.037, basis, Vector3(0.2, 0.026, 0.022), HouseSkin.SEEN, 0.0, 0)


## A hurdle of sticks stuffed with straw, [param wide] and [param high], in the place of a door, by who leaned it there on the first cold night and has called it a door since (#579).
func weave_hurdle(leaf: HouseSkin, middle: Vector3, along: Vector3, into: Vector3, wide: float, high: float) -> void:
	var out := into.abs()
	const POSTS := 6
	var post := func(i: int) -> float: return (i / (POSTS - 1.0) - 0.5) * (wide - 0.07)
	# The straw, in bundles that somebody pushed in between.
	for i in 5:
		for k in 7:
			var s := (i - 2.0) * wide / 5.0
			var y := (k + 0.5) * (high - 0.1) / 7.0 + 0.03
			leaf.lump("inside/reed", middle + along * s + UP * y, Basis(along, UP, along.cross(UP)) * Basis(Vector3.BACK, leaf.rng.randf_range(-0.16, 0.16)), Vector3(wide / 5.0 * 1.12, high / 7.0 * 1.1, 0.055), 0.03, 0.02, HouseSkin.SEEN)
	for i in POSTS:
		var tall := high - 0.02 - 0.09 * leaf.rng.randf()
		var s: float = post.call(i)
		leaf.timber("inside/timber", PackedVector3Array([middle + along * s, middle + along * (s + leaf.rng.randf_range(-0.012, 0.012)) + UP * tall * 0.5, middle + along * s + UP * tall]), 0.042, 0.042, out)
	# The withies go before the one post and behind the next, and the row above them the other way round.
	var rows := 15
	for row in rows:
		var y := 0.1 + (high - 0.24) * (row + leaf.rng.randf_range(-0.2, 0.2)) / (rows - 1.0)
		if row == 9:
			# One came out, and there the straw does too.
			continue
		var before := Vector3.INF
		for i in POSTS * 2 - 1:
			var s := lerpf(post.call(0), post.call(POSTS - 1), i / (POSTS * 2.0 - 2.0))
			var side := 0.0 if i % 2 == 1 else (1.0 if (i / 2 + row) % 2 == 0 else -1.0)
			var at := middle + along * s + UP * (y + leaf.rng.randf_range(-0.012, 0.012)) + out * side * 0.046
			if before != Vector3.INF:
				var way := (at - before).normalized()
				leaf.box("inside/boards", (at + before) / 2.0, Basis(way, out.cross(way).normalized(), out), Vector3(before.distance_to(at) + 0.012, 0.026, 0.022), HouseSkin.SEEN, 0.0, 0)
			before = at


## [param count] small doors along the outside of [param room], for those who go in and out there without asking (#579): each of what was left, none as large as the next, with a hook, a step and a name that is only known inside.
func _build_hutches(room: HousePlan.Room, count: int) -> void:
	const PAINTS: Array[String] = ["paint", "boards", "blue", "boards", "paint", "green", "boards"]
	skin.hand = room.hand
	var block := room.block
	var side := block.side if not block.side.is_empty() else "front"
	var how: Array = shape._wall_of(block.outer(), side)
	var origin: Vector3 = how[0]
	var along: Vector3 = how[1]
	var out: Vector3 = -how[2]
	var span: Vector2 = how[3]
	var basis := Basis(along, UP, along.cross(UP))
	var taken: Array[Vector2] = []
	for opening in plan.openings_of(room):
		if opening.is_outside() and opening.along == ("z" if absf(out.x) > 0.5 else "x") and absf(opening.at - origin.dot(out.abs())) < 0.4:
			taken.append(Vector2(opening.middle - opening.wide / 2.0 - 0.12, opening.middle + opening.wide / 2.0 + 0.12))
	var most := ceili(count / 2.0)
	var stood := 0
	# Beside the door, if there is one: as many places, each as wide, as there is wall left.
	var runs: Array[Vector2] = [Vector2(span.x + 0.15, span.y - 0.15)]
	for one in taken:
		var left: Array[Vector2] = []
		for run in runs:
			for rest: Vector2 in [Vector2(run.x, minf(run.y, one.x)), Vector2(maxf(run.x, one.y), run.y)]:
				if rest.y - rest.x > 0.35:
					left.append(rest)
		runs = left
	var all := 0.0
	for run in runs:
		all += run.y - run.x
	for row in 2:
		var many := most if row == 0 else count - most
		var each := all / many
		for i in many:
			var wide := clampf(each * skin.rng.randf_range(0.6, 0.8), 0.24, 0.46)
			var high := skin.rng.randf_range(0.3, 0.44)
			var s := each * (i + 0.5)
			for run in runs:
				if s <= run.y - run.x:
					# Within its own run, also where that ends.
					s = clampf(run.x + s + each * _astray(0.1), run.x + wide / 2.0, run.y - wide / 2.0)
					break
				s -= run.y - run.x
			var at := origin + along * s + UP * (HousePlan.PLINTH + 0.5 + row * 0.62 + _astray(0.06)) + out * 0.05
			var turned := basis * Basis(Vector3.BACK, _astray(0.05))
			var paint := PAINTS[(i * 3 + row * 2) % PAINTS.size()]
			stood += 1
			skin.box("outside/timber", at + turned * Vector3(0.0, high / 2.0, 0.0), turned, Vector3(wide + 0.1, high + 0.1, 0.05), HouseSkin.SEEN, 0.25, 0)
			for k in 2:
				skin.box("inside/" + paint if paint != "boards" else "outside/boards", at + turned * Vector3((k - 0.5) * wide * 0.5, high / 2.0, 0.0) + out * 0.034, turned, Vector3(wide * 0.5 - 0.006, high, 0.022), HouseSkin.SEEN, 0.0, 1)
			for y: float in [0.24, 0.76]:
				skin.box("outside/iron", at + turned * Vector3(-wide * 0.22, high * y, 0.0) + out * 0.048, turned, Vector3(wide * 0.5, 0.022, 0.008), HouseSkin.SEEN, 0.0, 0)
			# The hole that one looks through before one goes out, and the hook.
			skin.lathe("outside/tar", at + turned * Vector3(wide * 0.12, high * 0.6, 0.0) + out * 0.046, [Vector2(0.038, 0.0), Vector2(0.03, 0.004), Vector2(0.0, 0.004)], 10, out, 1.0)
			skin.box("outside/iron", at + turned * Vector3(wide * 0.4, high * 0.48, 0.0) + out * 0.052, turned * Basis(Vector3.BACK, 0.5), Vector3(0.014, 0.075, 0.014), HouseSkin.SEEN, 0.0, 0)
			skin.box("outside/boards", at - UP * 0.04 + out * 0.1, turned, Vector3(wide + 0.04, 0.024, 0.16), HouseSkin.SEEN, 0.0, 0)
	shape.hutches = stood


## How high the bank stands against the house at [param at] (x, z), over its ground (#579): from the edge of the roof on the sides that the house is "banked" on it goes down to the ground as the hill beside it does.
## At a side where the wall is free it ends, and comes down steeply there.
func bank(at: Vector2) -> float:
	var block := plan.blocks[0]
	var roof: HouseRoof = shape._roof_of[block]
	var ground := roof.parts[0].ground.grow(-0.3)
	var walls := block.outer()
	var on := at.clamp(ground.position, ground.end)
	var far := at.distance_to(on)
	# Under the eaves it goes on to the wall, below the turf of the roof.
	var under := at.x - ground.position.x
	for rest: float in [ground.end.x - at.x, at.y - ground.position.y, ground.end.y - at.y]:
		under = minf(under, rest)
	var high := roof.top(on) - lerpf(0.03, 0.5, clampf(under / 0.35, 0.0, 1.0))
	var banked := plan.banked()
	var inside := 0.0
	for side in banked:
		inside = maxf(inside, _beyond(walls, side, at))
	for side: String in HousePlan.WAYS:
		if side in banked:
			continue
		var over := _beyond(walls, side, at)
		if over <= 0.0:
			continue
		high -= over * 1.5
		if over > 0.02 and not plan.blocks.any(func(other: HousePlan.Block) -> bool: return other != block and other.side == side and other.parent == block):
			high -= 2.6 * maxf(1.35 - inside, 0.0)
	var swells := sin(at.x * 0.95 + 1.0) * sin(at.y * 0.8 + 2.0) * 0.2 + sin(at.x * 2.3 - at.y * 1.7) * 0.06 + sin(at.y * 3.1 + at.x * 1.3) * 0.035
	return high - far * (0.86 + 0.1 * sin(at.x * 0.6 - at.y * 0.5)) + swells * smoothstep(0.0, 1.1, far)


static func _beyond(walls: Rect2, side: String, at: Vector2) -> float:
	var way: Vector2 = HousePlan.WAYS[side]
	return (at - walls.get_center()).dot(way) - absf(walls.size.dot(way)) / 2.0


## The earth of the bank that the house was dug into, with grass on it, down to where it is in the ground also on a slope.
func _build_bank() -> void:
	const UNDER := -0.8
	const WIDE := 7.5
	skin.hand = plan.hands[0]
	var block := plan.blocks[0]
	var walls := block.outer()
	var roof: HouseRoof = shape._roof_of[block]
	var ground := roof.parts[0].ground.grow(-0.3)
	var around := walls.grow(WIDE)
	var xs := HouseSkin.lines(around.position.x, around.end.x, 0.42, [walls.position.x, walls.position.x - 0.3, walls.position.x + 0.3, walls.end.x, walls.end.x - 0.3, walls.end.x + 0.3, ground.position.x, ground.end.x])
	var zs := HouseSkin.lines(around.position.y, around.end.y, 0.42, [walls.position.y, walls.end.y, walls.end.y + 0.24, ground.position.y, ground.end.y])
	var banked := plan.banked()
	var leaves_out := func(at: Vector2) -> bool:
		if walls.grow(-0.1).has_point(at) or bank(at) < UNDER or plan.blocks.any(func(other: HousePlan.Block) -> bool: return other.outer().has_point(at)):
			return true
		# Nothing of it stands before a wall that is free, but for what closes its end.
		return HousePlan.WAYS.keys().any(func(side: String) -> bool:
			return side not in banked and _beyond(walls, side, at) > -0.1 and banked.all(func(other: String) -> bool: return _beyond(walls, other, at) < -0.32))
	var before := skin.solid.size()
	skin.sheet("outside/turf", xs, zs, bank, true, leaves_out)
	# It is solid by itself: the house doesn't stand on it.
	shape.bank = {"around": around, "leaves_out": leaves_out, "high": bank, "solid": skin.solid.slice(before)}
	skin.solid.resize(before)


## What is gold on a porch that is grey (#571): a ball on each post and on its peak, and a band along its beam.
func _gild_porch(porch: HousePlan.Porch) -> void:
	skin.bender.goes_out = false
	skin.hand = porch.hand
	var ground := porch.rect
	var plate: float = HousePlan.PLINTH + shape.PORCH_PLATE
	var front := ground.end.y - 0.14
	for x: float in [ground.position.x + 0.14, ground.end.x - 0.14]:
		for band: float in [0.62, 2.2]:
			skin.box("outside/gold", Vector3(x, HousePlan.PLINTH + band, front), Basis.IDENTITY, Vector3(0.25, 0.06, 0.25), HouseSkin.SEEN)
		skin.lathe("outside/gold", Vector3(x, plate + 0.02, ground.end.y + 0.13), [Vector2(0.0, 0.0), Vector2(0.035, 0.01), Vector2(0.03, 0.03), Vector2(0.055, 0.06), Vector2(0.062, 0.095), Vector2(0.045, 0.135), Vector2(0.0, 0.155)], 12, Vector3.BACK)
	skin.box("outside/gold", Vector3(ground.get_center().x, plate + 0.03, front + 0.1), Basis.IDENTITY, Vector3(ground.size.x + 0.02, 0.045, 0.02), HouseSkin.SEEN)
	skin.bender.goes_out = true


## What the chimney ends in of those who had no stone for one: "barrel" without its bottoms, or a "turf" one with a pot on it (#571). [param head] is where it ends; returns where the smoke comes out.
func cap_chimney(what: String, head: Vector3, radius: float) -> Vector3:
	var leans := Basis(Vector3.BACK, 0.07) * Basis(Vector3.RIGHT, -0.05)
	if what == "pot":
		# A pot that lost its bottom, over a hole with some clay round it (#579).
		skin.lathe("outside/mortar", head - UP * 0.3, [Vector2(radius * 1.9, 0.0), Vector2(radius * 1.5, 0.14), Vector2(radius * 1.02, 0.24), Vector2(0.0, 0.25)], 12, UP, 0.3)
		skin.lathe("outside/clay", head - UP * 0.1, [Vector2(0.2, 0.0), Vector2(0.26, 0.09), Vector2(0.31, 0.25), Vector2(0.3, 0.38), Vector2(0.22, 0.49), Vector2(0.27, 0.54), Vector2(0.27, 0.575), Vector2(0.19, 0.575), Vector2(0.17, 0.44), Vector2(0.0, 0.4)], 16, leans * leans * UP, 0.45)
		return head + leans * UP * 0.52
	if what == "turf":
		skin.lathe("outside/mortar", head - UP * 0.12, [Vector2(radius * 0.9, 0.0), Vector2(radius * 0.72, 0.11), Vector2(0.2, 0.16), Vector2(0.0, 0.16)], 12)
		skin.lathe("outside/clay", head - UP * 0.02, [Vector2(0.17, 0.0), Vector2(0.2, 0.05), Vector2(0.235, 0.2), Vector2(0.215, 0.34), Vector2(0.17, 0.42), Vector2(0.21, 0.47), Vector2(0.21, 0.5), Vector2(0.15, 0.5), Vector2(0.14, 0.38), Vector2(0.0, 0.36)], 14, leans * UP, 0.3)
		return head + leans * UP * 0.55
	var foot := head - UP * 0.32
	var size := (radius + 0.09) / 0.27
	var staves: Array[Vector2] = []
	for one: Vector2 in [Vector2(0.27, 0.0), Vector2(0.33, 0.22), Vector2(0.35, 0.45), Vector2(0.33, 0.68), Vector2(0.27, 0.9), Vector2(0.235, 0.9), Vector2(0.235, 0.7), Vector2(0.0, 0.68)]:
		staves.append(one * Vector2(size, 1.0))
	skin.lathe("outside/boards", foot, staves, 14, leans * UP, 0.25)
	for y: float in [0.08, 0.29, 0.62, 0.81]:
		var round := (0.27 + 0.08 * sin(PI * y / 0.9)) * size
		skin.lathe("outside/iron", foot + leans * UP * y, [Vector2(round + 0.002, -0.028), Vector2(round + 0.013, -0.024), Vector2(round + 0.013, 0.024), Vector2(round + 0.002, 0.028)], 14, leans * UP)
	return foot + leans * UP * 0.95


## Barrels, under the stair on the outside.
func _put_barrels(room: HousePlan.Room, count: int) -> void:
	for stair in plan.outside_stairs:
		skin.hand = stair.hand
		var there := stair.rect.merge(stair.landing)
		var way := stair.way
		var top := stair.landing.get_center()
		for i in count:
			var at := top - way * (0.75 * i - 0.3) + way.orthogonal() * _astray(0.12)
			if not there.grow(-0.3).has_point(at):
				continue
			var foot := Vector3(at.x, 0.0, at.y)
			skin.lathe("outside/boards", foot, BARREL, 14)
			for y: float in [0.1, 0.3, 0.6, 0.79]:
				var radius := 0.27 + 0.08 * sin(PI * y / 0.9)
				skin.lathe("outside/iron", foot + UP * y, [Vector2(radius + 0.002, -0.025), Vector2(radius + 0.012, -0.022), Vector2(radius + 0.012, 0.022), Vector2(radius + 0.002, 0.025)], 14)
			skin.box("outside/boards", foot + UP * 0.45, Basis.IDENTITY, Vector3(0.6, 0.9, 0.6), HouseSkin.SOLID)
