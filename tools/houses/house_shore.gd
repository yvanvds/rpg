extends RefCounted
## What a house of the lake has that others don't (#500; docs/design/houses.md, "On the lake"): piles under it and boards before its door, walls of bundled reed or of brick, a porch all along its front,
## a little roof over a door, a lid in the floor over the water.
##
## It builds with what the HouseShape that it is given has, and only where the records say so: a house on land is as it would be without this.

const HousePlan := preload("res://tools/houses/house_plan.gd")
const HouseSkin := preload("res://tools/houses/house_skin.gd")
const HouseRoof := preload("res://tools/houses/house_roof.gd")
const UP := Vector3.UP
## A brick, and how far it comes out of its mortar.
const BRICK := Vector2(0.3, 0.105)
const BRICK_OUT := 0.012
## How high brick goes that ends under the windows.
const APRON := 1.14
## How wide a bundle of reed in a wall is, at least and at most.
const BUNDLE := Vector2(0.2, 0.34)
## Piles: how far they go down from the boards that one walks on, about how far apart they are, and how thick.
const PILE_DEEP := 4.4
const PILES_APART := 2.3
const PILE := Vector2(0.11, 0.17)
const FLOOR_BEAM := 0.24

var shape: RefCounted
var skin: HouseSkin
var plan: HousePlan


func _init(of: RefCounted) -> void:
	shape = of
	skin = of.skin
	plan = of.plan


func build() -> void:
	if plan.hands[0].piles:
		_build_piles()
		if plan.how("house", "leg", 0.0) > 0.0:
			_stand_on_leg(plan.how("house", "leg", 0.0))
		if plan.how("house", "keel", false):
			_lay_keel()
	if plan.how("house", "words", "") != "":
		_write_sideways(plan.how("house", "words", ""))
	if plan.how("house", "sail", "") != "":
		_hang_sail(plan.how("house", "sail", ""))
	for room in plan.rooms:
		if plan.how(room.id, "lid", null) is Array:
			_put_lid(room, plan.how(room.id, "lid", null))
		if plan.how(room.id, "hood", false):
			_build_hood(plan.front_door)
		if plan.how(room.id, "straw_birds", 0) > 0:
			_perch(room, int(plan.how(room.id, "straw_birds", 0)))
		if plan.how(room.id, "straw_horse", 0) > 0:
			_stand_horse(room, float(plan.how(room.id, "straw_horse", 0)))


func _astray(most: float) -> float:
	return skin.rng.randf_range(-most, most)


static func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


# -- Walls ----------------------------------------------------------------------

## The wall from [param origin] along [param along], as HouseShape has it, of brick or of bundled reed.
func fill(origin: Vector3, along: Vector3, out: Vector3, span: Vector2, low: float, high: Callable, holes: Array[Rect2], also: Array, foot: float) -> void:
	if skin.hand.walls == "brick":
		skin.wall("outside/mortar", origin, along, out, span, low, high, holes, also, 0.45)
		_lay_bricks(origin, along, out, span, foot, high, holes)
		return
	skin.wall("outside/reed", origin, along, out, span, low, high, holes, also, 0.45, HouseSkin.ALL, 0.5)
	_bundle(origin, along, out, span, foot, high, holes)


func _lay_bricks(origin: Vector3, along: Vector3, out: Vector3, span: Vector2, foot: float, high: Callable, holes: Array[Rect2]) -> void:
	var laid: Array[PackedVector2Array] = []
	var y := foot
	var row := 0
	var highest := foot
	for s in HouseSkin.lines(span.x, span.y, 0.5):
		highest = maxf(highest, high.call(s))
	while y < highest:
		var s := span.x - BRICK.x * (0.5 if row % 2 == 1 else 0.0) + _astray(0.03)
		while s < span.y:
			var a := maxf(s, span.x) + 0.006
			var b := minf(s + BRICK.x + _astray(0.012), span.y) - 0.006
			s += BRICK.x
			var middle := (a + b) / 2.0
			if b - a < 0.05 or y + BRICK.y > high.call(clampf(middle, span.x, span.y)) + 0.03:
				continue
			var one := PackedVector2Array([Vector2(a, y + _astray(0.004)), Vector2(b, y + _astray(0.004)), Vector2(b, y + BRICK.y - 0.014 + _astray(0.004)), Vector2(a, y + BRICK.y - 0.014 + _astray(0.004))])
			for hole in holes:
				if hole.position.y < y + BRICK.y and hole.end.y > y and hole.position.x < b and hole.end.x > a:
					one = shape.HouseStones.beside(one, hole)
			if one.size() >= 3 and shape.HouseStones.area(one) > 0.002:
				laid.append(one)
		y += BRICK.y
		row += 1
	skin.stones("outside/brick", laid, func(at: Vector2) -> Vector3: return origin + along * at.x + UP * at.y, out, along, BRICK_OUT, true)


## Brick before the foot of a wall, up to its windows, with a board on it that the rain runs off.
func build_apron(origin: Vector3, along: Vector3, out: Vector3, span: Vector2, foot: float, holes: Array[Rect2]) -> void:
	const BEFORE := 0.075
	var from := origin + out * BEFORE
	# Under a door it is a bit lower than the floor: the tallest can't step up under its head.
	var lower: Array[Rect2] = []
	lower.assign(holes.map(func(hole: Rect2) -> Rect2: return hole.grow_side(SIDE_TOP, 0.12) if hole.position.y < 0.6 else hole))
	var over := func(_s: float) -> float: return APRON
	skin.wall("outside/mortar", from, along, out, span + Vector2(-BEFORE, BEFORE), foot, over, lower, [], 0.6)
	_lay_bricks(from, along, out, span + Vector2(-BEFORE, BEFORE), foot, over, lower)
	var cuts := [span.x - BEFORE, span.y + BEFORE]
	for hole in holes:
		if hole.position.y < APRON:
			cuts.append_array([hole.position.x, hole.end.x])
	cuts.sort()
	for i in range(0, cuts.size() - 1, 2):
		if cuts[i + 1] - cuts[i] > 0.1:
			skin.timber("outside/timber", PackedVector3Array([from + along * cuts[i] + UP * (APRON + 0.02) - out * 0.03, from + along * cuts[i + 1] + UP * (APRON + 0.02) - out * 0.03]), 0.17, 0.055, UP + out * 0.35, 0.0, HouseSkin.SEEN, 0.4)


## Bundles of reed that stand side by side, each as it was cut: tied to rods that go along the wall, and the wind has bent them.
func _bundle(origin: Vector3, along: Vector3, out: Vector3, span: Vector2, foot: float, high: Callable, holes: Array[Rect2]) -> void:
	var s := span.x - 0.03
	while s < span.y - 0.02:
		var wide := minf(skin.rng.randf_range(BUNDLE.x, BUNDLE.y), maxf(span.y + 0.03 - s, 0.12))
		var middle := s + wide / 2.0
		var pieces: Array[Vector2] = [Vector2(foot - 0.05, float(high.call(clampf(middle, span.x, span.y))))]
		for hole in holes:
			if hole.position.x - 0.02 < s + wide and hole.end.x + 0.02 > s:
				var left: Array[Vector2] = []
				for piece in pieces:
					for one: Vector2 in [Vector2(piece.x, minf(piece.y, hole.position.y - 0.04)), Vector2(maxf(piece.x, hole.end.y + 0.08), piece.y)]:
						if one.y - one.x > 0.12:
							left.append(one)
				pieces = left
		var leans := _astray(0.05)
		for piece in pieces:
			_stand_bundle(origin + along * middle, along, out, piece, wide / 2.0 + 0.02, leans)
		s += wide * skin.rng.randf_range(0.86, 0.98)
	for share: float in [0.16, 0.5, 0.86]:
		var y := lerpf(foot, high.call((span.x + span.y) / 2.0), share) + _astray(0.08)
		var from := span.x + 0.05
		for hole in holes + [Rect2(span.y - 0.05, 0.0, 0.0, 99.0)]:
			if y > hole.position.y - 0.15 and y < hole.end.y + 0.15:
				if hole.position.x - 0.1 - from > 0.3:
					skin.timber("outside/timber", PackedVector3Array([origin + along * from + UP * (y + _astray(0.05)) + out * 0.13, origin + along * (hole.position.x - 0.1) + UP * (y + _astray(0.05)) + out * 0.13]), 0.05, 0.045, out, 0.0, HouseSkin.SEEN, 2.2)
				from = maxf(from, hole.end.x + 0.1)


func _stand_bundle(foot: Vector3, along: Vector3, out: Vector3, piece: Vector2, half: float, leans: float) -> void:
	const SIDES := 6
	var rows := HouseSkin.lines(piece.x, piece.y, 0.75)
	var place := func(k: int, y: float) -> Vector3:
		var turn := PI * k / SIDES
		# Thinner where it is tied.
		var here := half * (1.0 - 0.1 * absf(cos((y - piece.x) * PI / maxf(piece.y - piece.x, 0.5) * 3.0)))
		return foot + UP * y + along * (cos(turn) * here + leans * (y - piece.x)) + out * (sin(turn) * here * 0.75)
	var way := func(k: int) -> Vector3: return (along * cos(PI * k / SIDES) + out * sin(PI * k / SIDES)).normalized()
	for i in rows.size() - 1:
		for k in SIDES:
			var normals := PackedVector3Array([way.call(k), way.call(k + 1), way.call(k + 1), way.call(k)])
			skin.face("outside/reed", PackedVector3Array([place.call(k, rows[i]), place.call(k + 1, rows[i]), place.call(k + 1, rows[i + 1]), place.call(k, rows[i + 1])]), (normals[0] + normals[1]).normalized(), along, Vector3.ZERO, HouseSkin.SEEN,
					0.3 if k in [0, SIDES - 1] else 0.0, normals)


# -- Over the water -------------------------------------------------------------

## What the house stands on: beams, and piles of alder under those that nobody could drive in straight or where he wanted. Some go on up beside a wall, to tie a boat to.
func _build_piles() -> void:
	skin.hand = plan.hands[0]
	var rects: Array[Rect2] = []
	var has_leg: bool = plan.how("house", "leg", 0.0) > 0.0
	var on_blocks: bool = plan.how("house", "keel", false)
	for block in plan.blocks:
		if block.low == 0 and not block.is_bare:
			rects.append(block.outer())
	for rect in rects:
		var xs := HouseSkin.lines(rect.position.x, rect.end.x, 1.2)
		var zs := HouseSkin.lines(rect.position.y, rect.end.y, 1.2)
		skin.sheet("outside/tar", xs, zs, func(_at: Vector2) -> float: return 0.005, false, Callable(), HouseSkin.ALL)
		# Beams the long way under it, and the ends of the shorter ones that lie on those.
		var is_x := rect.size.x > rect.size.y
		var long := rect.size.x if is_x else rect.size.y
		var wide := rect.size.y if is_x else rect.size.x
		var way := Vector3.RIGHT if is_x else Vector3.BACK
		var aside := Vector3.BACK if is_x else Vector3.RIGHT
		var from := Vector3(rect.position.x, 0.0, rect.position.y)
		var lines := maxi(2, roundi(wide / PILES_APART) + 1)
		for i in lines:
			var a := lerpf(0.16, wide - 0.16, float(i) / (lines - 1)) + (_astray(0.3) if i > 0 and i < lines - 1 else 0.0)
			skin.timber("outside/timber", PackedVector3Array([from + aside * a - way * skin.rng.randf_range(0.05, 0.5) - UP * (FLOOR_BEAM * 1.5), from + aside * (a + _astray(0.08)) + way * (long + skin.rng.randf_range(0.05, 0.5)) - UP * (FLOOR_BEAM * 1.5)]),
					FLOOR_BEAM * skin.rng.randf_range(0.85, 1.15), FLOOR_BEAM, UP, 0.25, HouseSkin.SEEN, 1.2)
			var s := skin.rng.randf_range(0.1, 0.4)
			while s < long - 0.05 and not has_leg:
				if on_blocks:
					_put_block(from + aside * (a + _astray(0.12)) + way * s)
				else:
					_drive(from + aside * (a + _astray(0.12)) + way * s, -FLOOR_BEAM * 1.6)
				s += PILES_APART * skin.rng.randf_range(0.62, 1.3)
			if not has_leg and not on_blocks:
				_drive(from + aside * (a + _astray(0.1)) + way * (long - skin.rng.randf_range(0.08, 0.3)), -FLOOR_BEAM * 1.6)
		var t := skin.rng.randf_range(0.1, 0.4)
		while t < long:
			skin.timber("outside/timber", PackedVector3Array([from + way * t - aside * skin.rng.randf_range(0.05, 0.3) - UP * FLOOR_BEAM * 0.48, from + way * (t + _astray(0.1)) + aside * (wide + skin.rng.randf_range(0.05, 0.3)) - UP * FLOOR_BEAM * 0.48]), 0.15 + _astray(0.03), FLOOR_BEAM, UP, 0.25, HouseSkin.SEEN)
			t += skin.rng.randf_range(0.7, 1.35)


## A pile under [param at], with its head at [param top].
func _drive(at: Vector3, top: float) -> void:
	var leans := Vector3(_astray(0.09), 1.0, _astray(0.09)).normalized()
	var wide := skin.rng.randf_range(PILE.x, PILE.y)
	var foot := at + UP * top - leans * PILE_DEEP
	var profile: Array[Vector2] = [Vector2(wide * 0.8, 0.0), Vector2(wide * 1.04, PILE_DEEP * 0.4), Vector2(wide * 0.94, PILE_DEEP * 0.75), Vector2(wide, PILE_DEEP - 0.03), Vector2(wide * 0.8, PILE_DEEP), Vector2(0.0, PILE_DEEP)]
	skin.lathe("outside/timber", foot, profile, 8, leans, 0.2)
	skin.box("outside/timber", at + UP * (top - PILE_DEEP / 2.0), Basis.IDENTITY, Vector3(wide * 1.7, PILE_DEEP, wide * 1.7), HouseSkin.SOLID)


## Two steps of planks up to a door [param wide], over the boards that one comes along.
func build_step(foot: Vector3, along: Vector3, out: Vector3, wide: float) -> void:
	var basis := Basis(along, UP, along.cross(UP))
	for i in 2:
		var high := HousePlan.PLINTH * (2 - i) / 2.0 - 0.01
		var deep := 0.44 + 0.34 * i
		var long := wide + 0.3 + 0.22 * i + _astray(0.08)
		skin.box("outside/boards", foot + out * deep / 2.0 + UP * (high / 2.0 - 0.02), basis, Vector3(long, high + 0.04, deep), HouseSkin.SOLID)
		var from := 0.0 if i == 0 else 0.44
		var count := 2 if i == 0 else 1
		for k in count:
			var own := (deep - from) / count
			skin.box("outside/boards", foot + out * (from + own * (k + 0.5)) + along * _astray(0.03) + UP * (high - 0.026 + _astray(0.004)), basis * Basis(UP, _astray(0.02)), Vector3(long, 0.05, own - 0.012), HouseSkin.SEEN, 0.0, 0)
		for way: float in [-1.0, 1.0]:
			skin.box("outside/timber", foot + out * deep * 0.5 + along * way * (long / 2.0 - 0.12) + UP * (high - 0.05) / 2.0, basis, Vector3(0.09, high - 0.05, deep - 0.05), HouseSkin.SEEN)
		skin.box("outside/tar", foot + out * (deep - 0.05) + UP * (high - 0.05) / 2.0, basis, Vector3(long - 0.1, high - 0.05, 0.03), HouseSkin.SEEN, 0.5)


## A lid in the floor of [param room] over the water, at [param at] from its middle: a frame of planks with a ring of iron, and a line that goes down beside it.
func _put_lid(room: HousePlan.Room, at: Array) -> void:
	skin.hand = room.hand
	var middle := Vector3(room.rect.get_center().x + at[0], room.y, room.rect.get_center().y + at[1])
	var turned := Basis(UP, _astray(0.05))
	for i in 5:
		skin.box("inside/boards", middle + turned * Vector3((i - 2) * 0.172, 0.014, 0.0), turned, Vector3(0.165, 0.03, 0.8 + _astray(0.01)), HouseSkin.SEEN, 0.25, 2)
	for side: float in [-1.0, 1.0]:
		skin.box("inside/iron", middle + turned * Vector3(0.0, 0.034, side * 0.27), turned, Vector3(0.8, 0.012, 0.05), HouseSkin.SEEN)
	for i in 8:
		var turn := TAU * i / 8.0
		skin.box("inside/iron", middle + turned * Vector3(0.09 * cos(turn), 0.042, 0.09 * sin(turn)), turned * Basis(UP, -turn), Vector3(0.016, 0.016, 0.075), HouseSkin.SEEN)


# -- Before the doors -----------------------------------------------------------

## A roof on posts all along the front, that comes down from the wall: under it one works when it rains.
func build_porch_along(porch: HousePlan.Porch) -> void:
	skin.bender.goes_out = false
	skin.hand = porch.hand
	var ground := porch.rect
	var y := HousePlan.PLINTH - 0.02
	var middle := ground.get_center()
	shape._block_of(Vector3(middle.x, y - 0.03, middle.y), Vector3.RIGHT, Vector3(ground.size.x, 0.06, ground.size.y), "outside/boards")
	skin.boards("outside/boards", ground, y + 0.006, Rect2(), false)
	for side: String in ["left", "right", "front"]:
		var how: Array = shape._wall_of(ground.grow(-0.06), side)
		var out := -(how[2] as Vector3)
		var over := func(_s: float) -> float: return y - 0.05
		skin.wall("outside/mortar", how[0], how[1], out, how[3], -HousePlan.FOOTING, over)
		shape._lay_stones("outside/stone", how[0], how[1], out, how[3] + Vector2(-0.02, 0.02), -0.3, over)
	var step := Vector3(porch.door.middle, HousePlan.PLINTH / 2.0 - 0.41, ground.end.y + 0.2)
	shape._block_of(step, Vector3.RIGHT, Vector3(1.9, 0.8, 0.5), "outside/mortar")
	for way: float in [-1.0, 1.0]:
		skin.lump("outside/stone", step + Vector3(way * 0.48, 0.25, _astray(0.03)), Basis(UP, _astray(0.04)), Vector3(0.95, 0.3, 0.54), 0.07, 0.014, HouseSkin.SEEN)
	var low := HousePlan.PLINTH + 2.5
	var high := low + 0.62
	# A post where one was needed, and never before the door.
	var xs := PackedFloat32Array()
	var x := ground.position.x + 0.15
	while x < ground.end.x - 0.9:
		xs.append(x if absf(x - porch.door.middle) > 1.0 else porch.door.middle + 1.0 * signf(x - porch.door.middle + 0.001))
		x += skin.rng.randf_range(1.7, 2.6)
	xs.append(ground.end.x - 0.15)
	for i in xs.size():
		var foot := Vector3(xs[i], y, ground.end.y - 0.16 + _astray(0.05))
		skin.lump("outside/stone", foot + UP * 0.05, Basis(UP, _astray(0.5)), Vector3(0.34, 0.16, 0.34), 0.08, 0.014, HouseSkin.SEEN)
		skin.timber("outside/timber", PackedVector3Array([foot + UP * 0.1, foot + UP * (low - y - 0.05) + Vector3(_astray(0.04), 0.0, 0.0)]), skin.rng.randf_range(0.15, 0.21), 0.17, Vector3.BACK, 0.0, HouseSkin.SEEN, 2.4)
		shape._block_of(foot + UP * (low - y) / 2.0, Vector3.RIGHT, Vector3(0.17, low - y, 0.17), "outside/timber")
		skin.timber("outside/timber", PackedVector3Array([Vector3(xs[i], low + 0.04, ground.end.y + 0.1), Vector3(xs[i] + _astray(0.05), high + 0.06, ground.position.y - 0.02)]), 0.13, 0.12, UP, 0.0, HouseSkin.SEEN, 0.8)
	skin.timber("outside/timber", PackedVector3Array([Vector3(ground.position.x - 0.05, low, ground.end.y - 0.15), Vector3(ground.end.x + 0.05, low, ground.end.y - 0.15)]), 0.2, 0.17, UP, 0.0, HouseSkin.SEEN, 1.2)
	var roof: HouseRoof = HouseRoof.over_along(ground, low + 0.1, (high - low) / ground.size.y, skin.rng.randi(), skin.hand.age, "reed" if skin.hand.roof == "reed" else "thatch")
	roof.build(skin)
	skin.bender.goes_out = true


## A pillar of white stone under a porch, turned for a larger house than this.
func stand_pillar(foot: Vector3, high: float) -> void:
	skin.lathe("outside/limewash", foot, [Vector2(0.2, 0.0), Vector2(0.2, 0.09), Vector2(0.165, 0.12), Vector2(0.175, 0.16), Vector2(0.135, 0.2), Vector2(0.142, high * 0.4), Vector2(0.118, high - 0.24), Vector2(0.135, high - 0.21), Vector2(0.125, high - 0.18),
			Vector2(0.19, high - 0.1), Vector2(0.2, high), Vector2(0.0, high)], 16)


## A little roof on two brackets over [param door].
func _build_hood(door: HousePlan.Opening) -> void:
	skin.hand = plan.hands[0]
	var foot := Vector3(door.middle, 0.0, door.at + HousePlan.WALL / 2.0)
	var plate := door.y + door.high + 0.2
	for side: float in [-1.0, 1.0]:
		var at := foot + Vector3(side * (door.wide / 2.0 + 0.22), 0.0, 0.0)
		var path := PackedVector3Array()
		for i in 5:
			var t := i / 4.0
			path.append(at + UP * (plate - 0.75 + 0.7 * t + 0.1 * sin(PI * t)) + Vector3.BACK * (0.03 + 0.75 * t))
		skin.timber("outside/timber", path, 0.12, 0.1, Vector3.RIGHT, 0.0, HouseSkin.SEEN, 0.4)
		skin.timber("outside/timber", PackedVector3Array([at + UP * plate - Vector3.BACK * 0.1, at + UP * plate + Vector3.BACK * 0.95]), 0.13, 0.12, UP, 0.0, HouseSkin.SEEN)
	var wide := door.wide / 2.0 + 0.5
	var little: HouseRoof = HouseRoof.over_dormer(Rect2(foot.x - wide, foot.z - 0.12, wide * 2.0, 1.2), plate + 0.02, 0.85, skin.rng.randi(), "z", 0.4, plan.hands[0].roof)
	little.build(skin)


## Birds of straw on the ridge over [param room], [param count] of them, by one who makes a new one for each roof that he has done.
func _perch(room: HousePlan.Room, count: int) -> void:
	var roof: HouseRoof = shape._roof_of[room.block]
	var block := room.block
	var span := Vector2(block.rect.position.x, block.rect.end.x) if block.ridge == "x" else Vector2(block.rect.position.y, block.rect.end.y)
	var half := (block.rect.size.y if block.ridge == "x" else block.rect.size.x) / 2.0
	span += Vector2(half * minf(block.hips.x, 1.0) * 0.8, -half * minf(block.hips.y, 1.0) * 0.8)
	var s := span.x
	for i in count:
		s = lerpf(span.x, span.y, (i + 0.5 + _astray(0.34)) / count)
		var at := Vector2(s, block.rect.get_center().y) if block.ridge == "x" else Vector2(block.rect.get_center().x, s)
		var size := skin.rng.randf_range(0.75, 1.3)
		var foot := Vector3(at.x, roof.top(at) + 0.08, at.y)
		var ahead := Vector3.RIGHT.rotated(UP, _astray(PI))
		for leg: float in [-0.04, 0.04]:
			skin.timber("outside/timber", PackedVector3Array([foot - UP * 0.1 + ahead.cross(UP) * leg, foot + UP * 0.2 * size]), 0.014, 0.014, ahead, 0.0, HouseSkin.SEEN)
		var body := foot + UP * 0.28 * size
		skin.lathe("outside/reed", body - ahead * 0.2 * size, _sized([Vector2(0.0, 0.0), Vector2(0.03, 0.02), Vector2(0.1, 0.14), Vector2(0.115, 0.24), Vector2(0.07, 0.36), Vector2(0.0, 0.4)], size), 8, (ahead + UP * 0.25).normalized())
		skin.lathe("outside/reed", body + ahead * 0.13 * size + UP * 0.02, _sized([Vector2(0.05, 0.0), Vector2(0.035, 0.12), Vector2(0.055, 0.2), Vector2(0.03, 0.27), Vector2(0.0, 0.29)], size), 7, (ahead * 0.35 + UP).normalized())
		skin.timber("outside/timber", PackedVector3Array([body + (ahead * 0.22 + UP * 0.25) * size, body + (ahead * 0.38 + UP * 0.22) * size]), 0.03, 0.02, UP, 0.0, HouseSkin.SEEN)
		skin.timber("outside/reed", PackedVector3Array([body - ahead * 0.12 * size, body - (ahead * 0.42 - UP * skin.rng.randf_range(0.02, 0.2)) * size]), 0.12 * size, 0.03, UP, 0.0, HouseSkin.SEEN)


## A horse of bound straw on the ridge over [param room], [param size] times as large as a small one: with a long face, as whoever made it has (#571).
func _stand_horse(room: HousePlan.Room, size: float) -> void:
	var roof: HouseRoof = shape._roof_of[room.block]
	var block := room.block
	var middle := block.rect.get_center() + (Vector2.RIGHT if block.ridge == "x" else Vector2.DOWN) * -0.9
	var foot := Vector3(middle.x, roof.top(middle) + 0.05, middle.y)
	var ahead := (Vector3.LEFT if block.ridge == "x" else Vector3.FORWARD).rotated(UP, 0.22)
	var aside := ahead.cross(UP)
	var place := func(on: float, up: float, off := 0.0) -> Vector3: return foot + (ahead * on + UP * up + aside * off) * size
	var bundle := func(a: Vector3, b: Vector3, thick: float, thin: float) -> void:
		var long := a.distance_to(b)
		skin.lathe("outside/reed", a, [Vector2(0.0, 0.0), Vector2(thick * 0.8, 0.01), Vector2(thick, long * 0.22), Vector2(lerpf(thick, thin, 0.5) * 0.9, long * 0.55), Vector2(thin, long * 0.9), Vector2(thin * 0.7, long), Vector2(0.0, long + 0.01)] as Array[Vector2], 9, (b - a).normalized())
		for t: float in [0.24, 0.72]:
			var here := lerpf(thick, thin, t) + 0.012
			skin.lathe("outside/timber", a.lerp(b, t), [Vector2(here * 0.9, -0.018), Vector2(here, 0.0), Vector2(here * 0.9, 0.018)] as Array[Vector2], 9, (b - a).normalized())
	# One of its legs is up, since there was straw for three and a half.
	for leg: Array in [[0.32, 0.1, 0.0], [0.36, -0.1, 0.24], [-0.34, 0.1, 0.0], [-0.3, -0.1, 0.0]]:
		bundle.call(place.call(leg[0], 0.62, leg[1]), place.call(leg[0] + leg[2] * 0.6 + _astray(0.04), -0.1 + leg[2], leg[1] * 1.2), 0.085 * size, 0.05 * size)
	bundle.call(place.call(-0.5, 0.68), place.call(0.5, 0.74), 0.19 * size, 0.16 * size)
	bundle.call(place.call(0.38, 0.72), place.call(0.66, 1.26), 0.14 * size, 0.085 * size)
	bundle.call(place.call(0.56, 1.3), place.call(0.98, 1.0), 0.1 * size, 0.06 * size)
	for side: float in [-0.05, 0.05]:
		bundle.call(place.call(0.6, 1.3, side), place.call(0.57, 1.47, side * 1.9), 0.03 * size, 0.012 * size)
	for i in 5:
		bundle.call(place.call(0.3 + 0.07 * i, 0.9 + 0.1 * i), place.call(0.16 + 0.07 * i + _astray(0.03), 0.84 + 0.11 * i, _astray(0.07)), 0.035 * size, 0.02 * size)
	bundle.call(place.call(-0.48, 0.74), place.call(-0.74, 0.26, 0.06), 0.07 * size, 0.035 * size)


static func _sized(profile: Array[Vector2], size: float) -> Array[Vector2]:
	var all: Array[Vector2] = []
	for one in profile:
		all.append(one * size)
	return all


# -- What only one house has ----------------------------------------------------

## A block of oak or a stone under a house that was built as one builds a boat.
func _put_block(at: Vector3) -> void:
	if skin.rng.randf() < 0.5:
		skin.lump("outside/stone", at - UP * 0.42, Basis(UP, _astray(0.6)), Vector3(0.5, 0.7, 0.42) * skin.rng.randf_range(0.85, 1.2), 0.1, 0.02)
	else:
		for i in 3:
			skin.box("outside/timber", at - UP * (0.18 + 0.2 * i), Basis(UP, (i % 2) * PI / 2.0 + _astray(0.12)), Vector3(0.62, 0.2, 0.24))


## The keel of a house that would float: a beam under all of it, which bends up into a stem at both ends.
func _lay_keel() -> void:
	skin.hand = plan.hands[0]
	var rect := plan.blocks[0].outer()
	var z := rect.get_center().y
	for way: float in [-1.0, 1.0]:
		var end := rect.end.x if way > 0.0 else rect.position.x
		if plan.blocks.any(func(other: HousePlan.Block) -> bool: return other.side == ("right" if way > 0.0 else "left")):
			continue
		var path := PackedVector3Array()
		for i in 9:
			var t := i / 8.0
			path.append(Vector3(end + way * (0.05 + 0.75 * sin(t * PI * 0.55)), 0.02 + 3.4 * pow(t, 1.5), z))
		skin.timber("outside/tar", path, 0.24, 0.3, Vector3(0, 0, 1), 0.0, HouseSkin.SEEN, 0.3)
	for z_off: float in [-0.0, 0.0]:
		skin.timber("outside/tar", PackedVector3Array([Vector3(rect.position.x - 0.3, -0.1, z + z_off), Vector3(rect.end.x + 0.3, -0.1, z + z_off)]), 0.3, 0.4, UP, 0.0, HouseSkin.SEEN, 0.4)


## One leg of brass with a knee, that goes down [param deep]: from its hip under the middle of the floor out to the knee, and back to its foot.
func _stand_on_leg(deep: float) -> void:
	var rect := plan.blocks[0].outer()
	var hip := Vector3(rect.get_center().x + 0.2, -0.7, rect.get_center().y)
	var knee := hip + Vector3(1.9, -deep * 0.42, 0.55)
	var ankle := Vector3(hip.x - 0.1, -deep, hip.z + 0.1)
	var bone := func(a: Vector3, b: Vector3, wide: float, thin: float) -> void:
		var long := a.distance_to(b)
		skin.lathe("outside/brass", a, [Vector2(0.0, 0.0), Vector2(wide * 1.5, 0.0), Vector2(wide * 1.5, 0.12), Vector2(wide, 0.18), Vector2(wide * 1.08, long * 0.3), Vector2(thin, long * 0.75), Vector2(thin * 1.5, long - 0.2), Vector2(thin * 1.5, long), Vector2(0.0, long)], 12, (b - a).normalized())
		skin.box("outside/brass", (a + b) / 2.0, Basis((b - a).normalized().cross(Vector3.BACK).normalized(), (b - a).normalized(), (b - a).normalized().cross(Vector3.BACK).normalized().cross((b - a).normalized())), Vector3(wide * 1.6, long, wide * 1.6), HouseSkin.SOLID)
	bone.call(hip, knee, 0.26, 0.19)
	bone.call(knee, ankle, 0.24, 0.15)
	# A rod beside each, as a machine has them, and the joints.
	for one: Array in [[hip + Vector3(-0.35, 0.1, 0.42), knee + Vector3(-0.1, 0.35, 0.36)], [knee + Vector3(-0.35, -0.1, -0.34), ankle + Vector3(-0.28, 0.9, -0.2)]]:
		skin.lathe("outside/iron", one[0], [Vector2(0.06, 0.0), Vector2(0.06, (one[0] as Vector3).distance_to(one[1]))], 8, ((one[1] as Vector3) - (one[0] as Vector3)).normalized())
	skin.lathe("outside/brass", knee - Vector3(0, 0, 0.42), [Vector2(0.0, 0.0), Vector2(0.34, 0.0), Vector2(0.4, 0.08), Vector2(0.4, 0.76), Vector2(0.34, 0.84), Vector2(0.0, 0.84)], 16, Vector3.BACK)
	skin.lathe("outside/iron", knee - Vector3(0, 0, 0.5), [Vector2(0.0, 0.0), Vector2(0.12, 0.0), Vector2(0.12, 1.0), Vector2(0.0, 1.0)], 8, Vector3.BACK)
	skin.lathe("outside/brass", hip + UP * 0.02, [Vector2(0.75, 0.68), Vector2(0.7, 0.5), Vector2(0.4, 0.3), Vector2(0.38, 0.0), Vector2(0.0, 0.0)], 16)
	skin.lathe("outside/brass", ankle - UP * 0.2, [Vector2(0.0, 0.0), Vector2(1.1, 0.0), Vector2(1.05, 0.12), Vector2(0.5, 0.3), Vector2(0.24, 0.5), Vector2(0.0, 0.5)], 14)
	# Before its door a floor as wide as two, with a rail; and a ladder down that one walks.
	var door := plan.front_door
	var front := Vector3(door.middle, 0.0, rect.end.y)
	var high := HousePlan.PLINTH - 0.03
	const DEEP := 2.1
	const WIDE := 4.0
	# How wide the ladder is: half as large, a gnome still goes between its rails.
	const LADDER := 1.6
	for i in 7:
		skin.box("outside/boards", front + Vector3((i - 3) * WIDE / 7.0, high - 0.05 + _astray(0.012), DEEP / 2.0 + _astray(0.05)), Basis(UP, _astray(0.012)), Vector3(WIDE / 7.0 - 0.02, 0.1, DEEP), HouseSkin.SEEN, 0.0, 2)
	skin.box("outside/boards", front + Vector3(0.0, high - 0.15, DEEP / 2.0), Basis.IDENTITY, Vector3(WIDE, 0.29, DEEP), HouseSkin.SOLID)
	for x: float in [-WIDE * 0.42, WIDE * 0.4]:
		skin.timber("outside/timber", PackedVector3Array([front + Vector3(x, high - 0.2, -0.1), front + Vector3(x, high - 0.2, DEEP + 0.1)]), 0.17, 0.2, UP, 0.0, HouseSkin.SEEN)
		skin.timber("outside/timber", PackedVector3Array([front + Vector3(x, high - 1.5, 0.02), front + Vector3(x, high - 0.3, DEEP - 0.3)]), 0.15, 0.15, UP, 0.0, HouseSkin.SEEN)
	var gap := WIDE / 2.0 - LADDER - 0.15
	shape.build_railing(front + Vector3(-WIDE / 2.0 + 0.06, high, 0.1), front + Vector3(-WIDE / 2.0 + 0.06, high, DEEP - 0.07), Vector3.LEFT, "outside/timber")
	shape.build_railing(front + Vector3(-WIDE / 2.0 + 0.06, high, DEEP - 0.07), front + Vector3(gap, high, DEEP - 0.07), Vector3.BACK, "outside/timber")
	shape.build_railing(front + Vector3(WIDE / 2.0 - 0.06, high, 0.1), front + Vector3(WIDE / 2.0 - 0.06, high, DEEP - 0.07), Vector3.RIGHT, "outside/timber")
	var down: float = plan.how("house", "ladder", 4.0)
	var steps := ceili((down + high) / 0.31)
	const TREAD := 0.24
	var foot := front + Vector3((gap + WIDE / 2.0 - 0.06) / 2.0, 0.0, DEEP)
	for i in steps:
		var y := high - (down + high) * (i + 1) / steps
		var at := foot + Vector3(0.0, y, TREAD * (i + 0.5))
		if i < steps - 1:
			skin.box("outside/boards", at + Vector3(_astray(0.02), -0.03, 0.0), Basis(Vector3.BACK, _astray(0.02)), Vector3(LADDER - 0.04, 0.06, TREAD + 0.05), HouseSkin.SEEN, 0.0, 0)
			skin.box("outside/boards", at - UP * 0.16, Basis.IDENTITY, Vector3(LADDER, 0.32, TREAD + 0.002), HouseSkin.SOLID)
	for x: float in [-LADDER / 2.0, LADDER / 2.0]:
		skin.timber("outside/timber", PackedVector3Array([foot + Vector3(x, high - 0.12, -0.05), foot + Vector3(x, -down - 0.05, TREAD * steps)]), 0.2, 0.09, Vector3.RIGHT, 0.0, HouseSkin.SEEN, 0.4)
		skin.timber("outside/timber", PackedVector3Array([foot + Vector3(x, high + 0.95, 0.0), foot + Vector3(x, -down + 0.95, TREAD * steps)]), 0.08, 0.08, Vector3.RIGHT, 0.0, HouseSkin.SEEN)
		for t: float in [0.32, 0.72, 0.99]:
			skin.timber("outside/timber", PackedVector3Array([foot + Vector3(x, high - (down + high) * t - 0.1, TREAD * steps * t), foot + Vector3(x, high - (down + high) * t + 1.0, TREAD * steps * t)]), 0.09, 0.09, Vector3.RIGHT, 0.0, HouseSkin.SEEN)


## Words on the side of a crate, that would be right if it lay on its other side.
func _write_sideways(text: String) -> void:
	var rect := plan.blocks[0].outer()
	# They go up the side, from this high.
	var room := Vector2(2.0 * minf(1.7, plan.blocks[0].plate - 1.7), rect.size.y)
	for side: float in [-1.0, 1.0]:
		var at := skin.bend(Vector3(rect.end.x if side > 0.0 else rect.position.x, 1.7, rect.get_center().y)) + Vector3.RIGHT * side * 0.075
		var out := Vector3.RIGHT * side
		shape.signs.append({"text": text, "at": Transform3D(Basis(UP, UP.cross(out) * -1.0, out).orthonormalized() if side > 0.0 else Basis(UP, out.cross(UP), out).orthonormalized(), at), "high": 0.2, "room": room})


## A sail in place of the wall at the [param side] of the house, or of what was built there: on a yard, with the holes for its ropes along its edges. The wind is in it.
func _hang_sail(side: String) -> void:
	var block: HousePlan.Block
	for one in plan.blocks:
		if one.side == side:
			block = one
	if block == null:
		return
	var how: Array = shape._wall_of(block.outer().grow(0.12), side)
	var out := -(how[2] as Vector3)
	var span: Vector2 = how[3] + Vector2(0.2, -0.2)
	var high := block.plate - 0.05
	var noise := FastNoiseLite.new()
	noise.seed = 77
	noise.frequency = 0.5
	skin.wall("outside/sail", how[0], how[1], out, span, 0.12, func(_s: float) -> float: return high, [], [], 0.3, HouseSkin.SEEN, 0.0, func(at: Vector2) -> Vector3:
		var u := (at.x - span.x) / (span.y - span.x)
		var v := (at.y - 0.12) / (high - 0.12)
		var folds := 0.05 * sin(at.x * 5.0 + 2.0 * noise.get_noise_2d(at.x, at.y)) * v
		return Vector3(0.34 * sin(PI * u) * sin(PI * clampf(v * 0.9 + 0.05, 0.0, 1.0)) + folds, 0.3 * (1.0 - v), 0.0))
	skin.timber("outside/timber", PackedVector3Array([how[0] + how[1] * (span.x - 0.3) + UP * (high + 0.06) + out * 0.02, how[0] + how[1] * (span.y + 0.3) + UP * (high + 0.02) + out * 0.02]), 0.13, 0.13, out, 0.0, HouseSkin.SEEN, 1.2)
	for i in 9:
		var at: Vector3 = how[0] + how[1] * (lerpf(span.x + 0.08, span.y - 0.08, i / 8.0) + _astray(0.06)) + out * 0.05
		skin.lathe("outside/iron", at + UP * (high - 0.06), [Vector2(0.02, 0.0), Vector2(0.035, 0.0), Vector2(0.035, 0.012), Vector2(0.02, 0.012)], 8, out)


## A door for tall people of which only the upper half still opens, as that of a cupboard: in it one sees the floor that was put in for smaller ones. What was its lower half is boards now, with their own door in it.
func build_cupboard(opening: HousePlan.Opening) -> void:
	skin.hand = plan.hands[0]
	var way := Vector3.BACK
	var foot := Vector3(opening.middle, opening.y, opening.at + HousePlan.WALL / 2.0)
	var half := opening.wide / 2.0
	var low := HousePlan.PLINTH
	var top := opening.y + opening.high
	for side: float in [-1.0, 1.0]:
		skin.timber("outside/timber", PackedVector3Array([Vector3(foot.x + side * (half + 0.12), 0.0, foot.z + 0.04), Vector3(foot.x + side * (half + 0.12), top + 0.2, foot.z + 0.04)]), 0.26, 0.2, way, 0.0, HouseSkin.SEEN, 0.5)
		# Its two leaves stand open, for the light.
		var hinge := foot + Vector3(side * half, 0.0, 0.1)
		var turned := Basis(UP, side * deg_to_rad(108.0 + 9.0 * side))
		for i in 3:
			skin.box("outside/paint", hinge + turned * Vector3(-side * half * (i + 0.5) / 3.0, opening.high / 2.0 + _astray(0.015), 0.0), turned, Vector3(half / 3.0 - 0.012, opening.high - 0.03, 0.07), HouseSkin.ALL, 0.0, 1)
		for y: float in [0.3, opening.high - 0.3]:
			skin.box("outside/iron", hinge + turned * Vector3(-side * half * 0.42, y, 0.045), turned, Vector3(half * 0.8, 0.09, 0.02), HouseSkin.SEEN)
	skin.timber("outside/timber", PackedVector3Array([Vector3(foot.x - half - 0.35, top + 0.13, foot.z + 0.05), Vector3(foot.x + half + 0.35, top + 0.13, foot.z + 0.05)]), 0.28, 0.22, way, 0.0, HouseSkin.SEEN, 0.6)
	# The lower half, but for the small door in it.
	var small := plan.front_door
	var spans := [Vector2(foot.x - half, small.middle - small.wide / 2.0 - 0.02), Vector2(small.middle + small.wide / 2.0 + 0.02, foot.x + half)]
	for span: Vector2 in spans:
		var count := maxi(1, roundi((span.y - span.x) / 0.32))
		for i in count:
			var wide := (span.y - span.x) / count
			skin.box("outside/paint", Vector3(span.x + wide * (i + 0.5), (low + opening.y) / 2.0, foot.z + 0.05), Basis.IDENTITY, Vector3(wide - 0.012, opening.y - low, 0.07), HouseSkin.SEEN, 0.0, 1)
	var over := small.y + small.high
	skin.box("outside/paint", Vector3(small.middle, (over + opening.y) / 2.0 + 0.04, foot.z + 0.05), Basis.IDENTITY, Vector3(small.wide, opening.y - over - 0.02, 0.07), HouseSkin.SEEN, 0.0, 0)
