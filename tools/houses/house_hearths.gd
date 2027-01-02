extends RefCounted
## The hearths in a house (#492, #494; docs/design/houses.md, "Stairs and hearths"): each a breast against a wall with a fire in it, as large on the floor in every house, so that one walks round all in the
## same way. What it is built of, what carries its front and whether it goes up straight or as a hood differs by its kind (HousePlan.HEARTHS).
##
## It builds with what the HouseShape that it is given has.

const HousePlan := preload("res://tools/houses/house_plan.gd")
const HouseSkin := preload("res://tools/houses/house_skin.gd")
const HouseStones := preload("res://tools/houses/house_stones.gd")
const HouseBrook := preload("res://tools/houses/house_brook.gd")
const UP := Vector3.UP
## Of each kind: what its breast is clad with, what is over the fire, the shape of what goes up from there ("" is straight), what lies on it, and whether a pot hangs in it.
const KINDS := {
	"beam": {"breast": "stones", "over": "beam", "shelf": "board"},
	"plastered": {"breast": "plaster", "over": "beam", "shelf": "board", "pot": true},
	"hood": {"breast": "stones", "over": "beam", "goes": "hood", "pot": true},
	"clay": {"breast": "plaster", "over": "", "goes": "hood"},
	"inglenook": {"breast": "plaster", "over": "posts", "pot": true},
	"arch": {"breast": "plaster", "over": "bricks", "shelf": "board"},
	"dressed": {"breast": "plaster", "over": "pillars"},
	"blocks": {"breast": "blocks", "over": "lintel", "shelf": "stone"},
	"slabs": {"breast": "plaster", "over": "slabs", "goes": "hood"},
	"skep": {"breast": "plaster", "over": "", "goes": "skep"},
	"cobbles": {"breast": "cobbles", "over": "wedges"},
	"stove": {"breast": "plaster", "over": ""},
	"copper": {"breast": "stones", "over": ""},
}
const NO_HOLES: Array[Rect2] = []
## What one sees in letters that are cut in old, black wood, from which the dirt is rubbed once a year.
const CUT_IN := "inside/boards"
const COBBLE := Vector2(0.17, 0.15)
## How far an arch rises from where it begins to its top.
const RISES := {"bricks": 0.3, "wedges": 0.5}

var shape: RefCounted
var skin: HouseSkin
var plan: HousePlan


func _init(of: RefCounted) -> void:
	shape = of
	skin = of.skin
	plan = of.plan


## What the breast of [param hearth] is clad with, in the room over it too.
static func breast_of(hearth: HousePlan.Hearth) -> String:
	return KINDS[hearth.kind].breast


func _astray(most: float) -> float:
	return skin.rng.randf_range(-most, most)


static func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


## A side of a breast, as HouseSkin.wall() has it, of [param of]. [param soot] says of a place how black it is.
func clad(of: String, origin: Vector3, along: Vector3, out: Vector3, span: Vector2, foot: float, top: Callable, holes: Array[Rect2] = [], soot := Callable(), also := []) -> void:
	var wider := span + (Vector2(-0.02, 0.02) if span.x != 0.0 else Vector2(0.0, 0.02))
	match of:
		"plaster":
			var noise := FastNoiseLite.new()
			noise.seed = skin.rng.randi() & 0xFFFF
			skin.wall("inside/limewash", origin, along, out, span, foot, top, holes, also, 0.4, HouseSkin.ALL, 0.0, func(at: Vector2) -> Vector3:
				var ends := clampf(minf(at.x - span.x, span.y - at.x) / 0.12, 0.0, 1.0)
				return Vector3(0.014 * noise.get_noise_2dv(at * 80.0) * ends, 0.9 * (1.0 - smoothstep(0.0, 0.35, at.y - foot)), soot.call(origin + along * at.x + UP * at.y) if soot.is_valid() else 0.0))
		"blocks":
			skin.wall("inside/mortar", origin, along, out, span, foot, top, holes, also)
			_lay_blocks(origin, along, out, span, foot, top, holes, soot)
		_:
			skin.wall("inside/mortar", origin, along, out, span, foot, top, holes, also)
			shape._lay_stones("inside/stone", origin, along, out, wider, foot, top, holes, COBBLE if of == "cobbles" else shape.STONE, soot)


## Stones that a mason cut to size, course by course.
func _lay_blocks(origin: Vector3, along: Vector3, out: Vector3, span: Vector2, foot: float, top: Callable, holes: Array[Rect2], soot: Callable) -> void:
	var basis := Basis(along, UP, along.cross(UP))
	var y := foot
	var is_odd := false
	while y < maxf(top.call(span.x), top.call(span.y)) - 0.04:
		var high := skin.rng.randf_range(0.27, 0.33)
		for hole in holes:
			# A course ends where the opening does.
			if y < hole.end.y - 0.02 and y + high > hole.end.y - 0.14:
				high = hole.end.y - y
		var ends: Array[float] = [span.x]
		var s := span.x + (0.3 if is_odd else 0.52)
		while s < span.y - 0.2:
			ends.append(s)
			s += skin.rng.randf_range(0.44, 0.62)
		ends.append(span.y)
		is_odd = not is_odd
		for i in ends.size() - 1:
			for part in _free_of(Vector2(ends[i], ends[i + 1]), Vector2(y, y + high), holes):
				var middle := (part.x + part.y) / 2.0
				var tall := minf(high, top.call(middle) - y)
				if part.y - part.x < 0.05 or tall < 0.05:
					continue
				var at := origin + along * middle + UP * (y + tall / 2.0) + out * 0.008
				skin.box("inside/stone", at, basis, Vector3(part.y - part.x - 0.009, tall - 0.009, 0.05), HouseSkin.SEEN, soot.call(at) if soot.is_valid() else 0.0)
		y += high


## The parts of [param span] that no hole is in, between the heights of [param tall].
static func _free_of(span: Vector2, tall: Vector2, holes: Array[Rect2]) -> Array[Vector2]:
	var parts: Array[Vector2] = [span]
	for hole in holes:
		if hole.position.y > tall.y - 0.02 or hole.end.y < tall.x + 0.02:
			continue
		var left: Array[Vector2] = []
		for part in parts:
			for one: Vector2 in [Vector2(part.x, minf(part.y, hole.position.x)), Vector2(maxf(part.x, hole.end.x), part.y)]:
				if one.y - one.x > 0.01:
					left.append(one)
		parts = left
	return parts


## A hearth with its fire, up to the ceiling; its chimney is the work of HouseShape.
func build(hearth: HousePlan.Hearth) -> void:
	match hearth.kind:
		"stove": return HouseBrook.new(shape).build_stove(hearth)
		"copper": return HouseBrook.new(shape).build_copper(hearth, clad)
	skin.hand = hearth.room.hand
	var room := hearth.room
	var rect := hearth.rect
	var how: Array = shape._wall_of(rect, HousePlan.OPPOSITE[hearth.side])
	var out := -(how[2] as Vector3)  # Into the room.
	var along: Vector3 = how[1]
	var middle: float = (how[3].x + how[3].y) / 2.0
	var y := room.y
	var fire := hearth.opening()
	var kind: Dictionary = KINDS[hearth.kind]
	var goes: String = kind.get("goes", "")
	var hole := Rect2(middle - fire.x / 2.0, y, fire.x, fire.y)
	var deep := absf(_flat(out).dot(rect.size))
	var is_hood := not hearth.has_stack and not hearth.goes_on
	# Up to the boards of the floor over it, or as high as the room is.
	var highest: float = y + (HousePlan.STOREY * 2.0 if shape._is_top(room) and not room.is_flat else room.high - HousePlan.BOARDS)
	var top := y + 1.95 if is_hood else highest
	# A hood begins over what carries it.
	var low_top := y + fire.y + (0.4 if kind.over == "slabs" else 0.3 if not kind.over.is_empty() else 0.24)
	if not goes.is_empty():
		top = low_top
	var high := func(at: Vector3) -> float: return minf(top, plan.ceiling(room, _flat(at)) + 0.03)
	var front: Vector3 = how[0]
	var over_front := func(s: float) -> float: return high.call(front + along * s)
	# Black over the fire, where it smokes.
	var soot := func(at: Vector3) -> float:
		var up := at.y - y - fire.y
		return 0.65 * (1.0 - smoothstep(0.0, 1.1, up)) * (1.0 - smoothstep(0.35, 0.95, absf((at - front).dot(along) - middle)))
	clad(kind.breast, front, along, out, how[3], y, over_front, [hole], soot)
	for end: float in [how[3].x, how[3].y]:
		var looks := along * (-1.0 if end == how[3].x else 1.0)
		var beside := front + along * end - out * deep
		var over_side := func(s: float) -> float: return high.call(front + along * end - out * (deep - s))
		clad(kind.breast, beside, out, looks, Vector2(0.0, deep), y, over_side)
	if not goes.is_empty():
		_build_hood(hearth, goes, front, along, out, how[3], deep, low_top, func(at: Vector3) -> float: return minf(highest, plan.ceiling(room, _flat(at))), y + 3.05 if is_hood else 0.0)
	elif is_hood:
		# It goes back into the wall, to the flue behind that.
		var up := y + 3.05
		var a: Vector3 = front + along * how[3].x
		var b: Vector3 = front + along * how[3].y
		var slope := (UP * deep + out * (up - top)).normalized()
		var clads := "inside/limewash" if kind.breast == "plaster" else "inside/mortar"
		skin.face(clads, PackedVector3Array([a + UP * top, b + UP * top, b - out * deep + UP * up, a - out * deep + UP * up]), slope, along, a)
		if kind.breast != "plaster":
			var way_up := (UP * (up - top) - out * deep) / Vector2(deep, up - top).length()
			var laid := HouseStones.lay(how[3], 0.0, func(_s: float) -> float: return Vector2(deep, up - top).length() - 0.04, [], COBBLE if kind.breast == "cobbles" else shape.STONE, shape.JOINT, skin.rng)
			skin.stones("inside/stone", laid, func(at: Vector2) -> Vector3: return front + UP * top + along * at.x + way_up * at.y, slope, along, shape.STONE_OUT)
		for end: Vector3 in [a, b]:
			var looks := along * (-1.0 if end == a else 1.0)
			skin.face(clads, PackedVector3Array([end + UP * top, end - out * deep + UP * top, end - out * deep + UP * up]), looks, out, end)
			if kind.breast != "plaster":
				shape._lay_stones("inside/stone", end - out * deep, out, looks, Vector2(0.0, deep), top, func(s: float) -> float: return lerpf(up, top, s / deep) - 0.03)
	# The fireplace, black with soot, and open above.
	var back := front - out * fire.z
	var low := UP * y
	var left := along * hole.position.x
	var right := along * hole.end.x
	var far := UP * (y + fire.y + 0.3)
	skin.face("inside/mortar", PackedVector3Array([back + left + low, back + right + low, back + right + far, back + left + far]), out, along, back, HouseSkin.ALL, 0.9)
	shape._lay_stones("inside/stone", back, along, out, Vector2(hole.position.x, hole.end.x), y, func(_s: float) -> float: return y + fire.y + 0.2, NO_HOLES, shape.STONE, func(_at: Vector3) -> float: return 0.85)
	skin.face("inside/mortar", PackedVector3Array([front + left + low, back + left + low, back + left + far, front + left + far]), along, out, back, HouseSkin.ALL, 0.75)
	skin.face("inside/mortar", PackedVector3Array([front + right + low, back + right + low, back + right + far, front + right + far]), -along, out, back, HouseSkin.ALL, 0.75)
	skin.face("inside/mortar", PackedVector3Array([front + left + far, front + right + far, back + right + far, back + left + far]), Vector3.DOWN, along, back, HouseSkin.ALL, 1.0)
	skin.face("inside/flags", PackedVector3Array([front + left + low + UP * 0.05, front + right + low + UP * 0.05, back + right + low + UP * 0.05, back + left + low + UP * 0.05]), UP, along, back, HouseSkin.ALL, 0.6)
	# What is over it, a shelf, and slabs before it.
	_build_front(kind.over, front, along, out, hole, how[3])
	if kind.over == "posts":
		for line: Array in shape.plan.how(room.id, "cut", []):
			_cut_in_beam(line, front + along * middle + UP * (y + fire.y + 0.16), out, how[3].y - how[3].x)
	var shelf := front + UP * (y + fire.y + 0.38) + out * 0.08
	match kind.get("shelf", ""):
		"board":
			skin.timber("inside/timber", PackedVector3Array([shelf + along * (how[3].x - 0.08), shelf + along * (how[3].y + 0.07)]), 0.3, 0.075, UP, 0.1, HouseSkin.SEEN, 0.5)
		"stone":
			skin.box("inside/flags", shelf + along * middle, Basis(along, UP, along.cross(UP)), Vector3(how[3].y - how[3].x + 0.14, 0.08, 0.34), HouseSkin.SEEN)
	var slab: float = how[3].x
	while slab < how[3].y - 0.05:
		var wide := minf(skin.rng.randf_range(0.5, 0.85), how[3].y - slab)
		if how[3].y - slab - wide < 0.3:
			wide = how[3].y - slab
		skin.lump("inside/stone", front + along * (slab + wide / 2.0) + UP * (y + 0.01) + out * (0.27 + _astray(0.03)), Basis(along, UP, along.cross(UP)), Vector3(wide - 0.015, 0.09 + _astray(0.008), 0.56), 0.03, 0.006, HouseSkin.SEEN)
		slab += wide
	shape._block_of(front + along * middle + UP * (y + 0.025) + out * 0.27, along, Vector3(how[3].y - how[3].x, 0.05, 0.54), "inside/flags")
	var at := front + along * middle + UP * (y + 0.05) - out * hearth.fire_in()
	shape.strengths.append(clampf(sqrt(room.rect.get_area()) / 7.0, 0.5, 1.0))
	shape.fires.append(Transform3D(Basis(out.cross(UP) * -1.0, UP, out), at))
	for i in 3:
		var turned := along.rotated(UP, [-0.25, 0.3, 0.05][i])
		var log_at: Vector3 = at + out * [0.09, -0.07, 0.01][i] + UP * [0.07, 0.07, 0.17][i]
		skin.timber("inside/timber", PackedVector3Array([log_at - turned * 0.3, log_at + turned * 0.3]), 0.12, 0.12, UP, 0.75)
	if kind.get("pot", false):
		_hang_pot(at, along, fire.x + 0.1, fire.y)


## Words in the beam over a fire that is [param wide] and has its middle at [param at]: [param line] is what they are, how high a capital is, and how far they stand over the middle and beside it.
func _cut_in_beam(line: Array, at: Vector3, out: Vector3, wide: float) -> void:
	var across := UP.cross(out)
	var there := skin.bend(at + UP * line[2] + across * line[3]) + out * 0.212
	var lies := Transform3D(Basis(across, UP, out).rotated(out, _astray(0.012)), there)
	shape.signs.append({"text": line[0], "at": lies, "high": line[1], "room": Vector2(wide - 2.0 * absf(line[3]) - 0.1, 0.36 - 2.0 * absf(line[2])), "is_cut": true})
	skin.letters(CUT_IN, line[0], lies, line[1])


# -- What carries the front -----------------------------------------------------

## What is over the fire and beside it, in the front that begins at [param front], goes [param along] and looks [param out]; [param hole] is the opening in it, and [param span] how wide it is.
func _build_front(kind: String, front: Vector3, along: Vector3, out: Vector3, hole: Rect2, span: Vector2) -> void:
	var middle := hole.get_center().x
	var y := hole.position.y
	var basis := Basis(along, UP, along.cross(UP))
	var at := func(s: float, high: float, far: float) -> Vector3: return front + along * s + UP * (y + high) + out * far
	match kind:
		"beam":
			# From a tree that was bent.
			var lintel := PackedVector3Array()
			for i in 7:
				var t := i / 6.0
				lintel.append(front + along * (middle + (t * 2.0 - 1.0) * (hole.size.x / 2.0 + 0.3)) + UP * (y + hole.size.y + 0.06 + 0.1 * sin(PI * t)) + out * 0.02)
			skin.timber("inside/timber", lintel, 0.3, 0.22, out, 0.25, HouseSkin.SEEN, 0.4)
		"posts":
			# A beam as thick as they could get, on two posts.
			for way: float in [-1.0, 1.0]:
				skin.timber("inside/timber", PackedVector3Array([at.call(middle + way * (hole.size.x / 2.0 + 0.09), 0.0, 0.03), at.call(middle + way * (hole.size.x / 2.0 + 0.09), hole.size.y + 0.03, 0.03)]), 0.2, 0.2, out, 0.1, HouseSkin.SEEN, 0.5)
			skin.timber("inside/timber", PackedVector3Array([at.call(span.x - 0.06, hole.size.y + 0.16, 0.05), at.call(span.y + 0.06, hole.size.y + 0.16, 0.05)]), 0.36, 0.28, out, 0.25, HouseSkin.SEEN, 0.3)
		"bricks", "wedges":
			_build_arch(kind, at, along, out, hole)
		"pillars":
			# Two flat pillars, with a foot and a head, what they carry, and a panel over it.
			for way: float in [-1.0, 1.0]:
				var s := middle + way * (hole.size.x / 2.0 + 0.13)
				skin.box("inside/flags", at.call(s, hole.size.y / 2.0, 0.03), basis, Vector3(0.24, hole.size.y, 0.12), HouseSkin.SEEN)
				skin.box("inside/flags", at.call(s, 0.08, 0.045), basis, Vector3(0.3, 0.16, 0.16), HouseSkin.SEEN)
				skin.box("inside/flags", at.call(s, hole.size.y - 0.05, 0.045), basis, Vector3(0.3, 0.09, 0.16), HouseSkin.SEEN)
			var wide := hole.size.x + 0.52
			skin.box("inside/flags", at.call(middle, hole.size.y + 0.13, 0.035), basis, Vector3(wide, 0.26, 0.13), HouseSkin.SEEN)
			skin.box("inside/flags", at.call(middle, hole.size.y + 0.15, 0.06), basis, Vector3(0.26, 0.3, 0.14), HouseSkin.SEEN)
			skin.box("inside/flags", at.call(middle, hole.size.y + 0.285, 0.07), basis, Vector3(wide + 0.1, 0.055, 0.2), HouseSkin.SEEN)
			skin.box("inside/flags", at.call(middle, hole.size.y + 0.335, 0.1), basis, Vector3(wide + 0.22, 0.05, 0.3), HouseSkin.SEEN)
		"lintel":
			skin.lump("inside/flags", at.call(middle, hole.size.y + 0.16, 0.02), basis, Vector3(hole.size.x + 0.44, 0.33, 0.14), 0.02, 0.005, HouseSkin.SEEN, 0.3)
		"slabs":
			# Two stones that stood in the field, and one that lies on them.
			for way: float in [-1.0, 1.0]:
				skin.lump("inside/stone", at.call(middle + way * (hole.size.x / 2.0 + 0.17), hole.size.y / 2.0, 0.0), basis * Basis(Vector3.BACK, way * 0.035), Vector3(0.38, hole.size.y + 0.06, 0.34), 0.13, 0.045, HouseSkin.SEEN)
			skin.lump("inside/stone", at.call(middle + 0.03, hole.size.y + 0.17, 0.04), basis * Basis(Vector3.BACK, 0.03), Vector3(hole.size.x + 0.88, 0.42, 0.44), 0.16, 0.05, HouseSkin.SEEN, 0.2)


## An arch over the opening [param hole], of bricks or of wedges of stone, and what is between it and the corners of that.
func _build_arch(of: String, at: Callable, along: Vector3, out: Vector3, hole: Rect2) -> void:
	var is_brick := of == "bricks"
	var half := hole.size.x / 2.0
	var middle := hole.get_center().x
	var rise := minf(RISES[of], half)
	var radius := (half * half + rise * rise) / (2.0 * rise)
	var centre := hole.size.y - radius
	var most := asin(minf(half / radius, 1.0))
	var clads := "inside/limewash" if is_brick else "inside/mortar"
	const PARTS := 10
	for i in PARTS:
		var a := lerpf(-most, most, float(i) / PARTS)
		var b := lerpf(-most, most, float(i + 1) / PARTS)
		var from := Vector2(sin(a) * radius, centre + cos(a) * radius)
		var to := Vector2(sin(b) * radius, centre + cos(b) * radius)
		skin.face(clads, PackedVector3Array([at.call(middle + from.x, from.y, 0.0), at.call(middle + to.x, to.y, 0.0), at.call(middle + to.x, hole.size.y + 0.01, 0.0), at.call(middle + from.x, hole.size.y + 0.01, 0.0)]), out, along, at.call(0.0, 0.0, 0.0), HouseSkin.SEEN)
		# Its underside, black.
		skin.face("inside/mortar", PackedVector3Array([at.call(middle + from.x, from.y, 0.0), at.call(middle + to.x, to.y, 0.0), at.call(middle + to.x, to.y, -0.3), at.call(middle + from.x, from.y, -0.3)]),
				-(along * sin((a + b) / 2.0) + UP * cos((a + b) / 2.0)), along, at.call(0.0, 0.0, 0.0), HouseSkin.SEEN, 0.8)
	var count := roundi(2.0 * most * (radius + 0.1) / (0.078 if is_brick else 0.2))
	for i in count:
		var turn := lerpf(-most, most, (i + 0.5) / count)
		var way := along * sin(turn) + UP * cos(turn)
		var basis := Basis(way.cross(out), way, out)
		if is_brick:
			skin.box("inside/brick", at.call(middle, centre, 0.0) + way * (radius + 0.105) + out * 0.004, basis, Vector3(0.068, 0.22, 0.07), HouseSkin.SEEN, 0.25)
		else:
			skin.lump("inside/stone", at.call(middle, centre, 0.0) + way * (radius + 0.12 + _astray(0.015)) + out * 0.015, basis, Vector3(2.0 * most * (radius + 0.1) / count - 0.012, 0.27 + _astray(0.03), 0.13), 0.035, 0.012, HouseSkin.SEEN, 0.25)
	if not is_brick:
		return
	# Down to the floor beside it, every other one short.
	var y := 0.04
	var is_long := true
	while y < hole.size.y - rise:
		for way: float in [-1.0, 1.0]:
			var wide := 0.22 if is_long else 0.14
			skin.box("inside/brick", at.call(middle + way * (half + wide / 2.0), y, 0.004), Basis(along, UP, along.cross(UP)), Vector3(wide, 0.066, 0.07), HouseSkin.SEEN, 0.12)
		y += 0.076
		is_long = not is_long


# -- What goes up ---------------------------------------------------------------

## A hood of plaster over the lower part of a breast: from [param low] up it gets narrower, straight or as round as a skep, until it is through the ceiling or, with [param into], in the wall.
## [param ceiling] says how high the room is at a place.
func _build_hood(hearth: HousePlan.Hearth, goes: String, front: Vector3, along: Vector3, out: Vector3, span: Vector2, deep: float, low: float, ceiling: Callable, into: float) -> void:
	var middle := (span.x + span.y) / 2.0
	var half := (span.y - span.x) / 2.0
	var back := front - out * deep
	var is_skep := goes == "skep"
	# How much is left of its width and its depth at the top.
	var left := Vector2(0.42, 0.62) if is_skep else Vector2(0.6, 0.6)
	if into > 0.0:
		left.y = 0.06
	var up_to := func(s: float, far: float) -> float: return into if into > 0.0 else ceiling.call(back + along * s + out * far) + 0.04
	var section := func(t: float, turns: int) -> PackedVector3Array:
		var points := PackedVector3Array()
		# A skep goes straight up first.
		var share := Vector2.ONE.lerp(left, 1.0 - sqrt(maxf(1.0 - t * t, 0.0)) if is_skep else t)
		var ridge := 0.018 * absf(sin(t * PI * 9.0)) if is_skep else 0.0
		for i in turns + 1:
			var at := Vector2(-1.0, 0.0)
			if is_skep:
				var turn := PI * i / turns
				# Not quite an ellipse: it is as wide as what it stands on.
				at = Vector2(-signf(cos(turn)) * pow(absf(cos(turn)), 0.7), pow(sin(turn), 0.7))
			else:
				at = [Vector2(-1.0, 0.0), Vector2(-1.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0)][i]
			var s := middle + at.x * (half * share.x + ridge)
			var far := at.y * (deep * share.y + ridge)
			points.append(back + along * s + out * far + UP * lerpf(low, up_to.call(s, far), t))
		return points
	for pass_of: Array in [[HouseSkin.SEEN, 28, 16], [HouseSkin.SOLID | HouseSkin.SHADES, 5, 6]] if is_skep else [[HouseSkin.ALL, 5, 3]]:
		var turns: int = pass_of[2]
		var below: PackedVector3Array = section.call(0.0, turns)
		var count: int = pass_of[1]
		var gone := 0.0
		for i: int in pass_of[1]:
			var above: PackedVector3Array = section.call(float(i + 1) / count, turns)
			var under: PackedVector3Array = section.call(maxf(float(i - 1) / count, 0.0), turns)
			var over: PackedVector3Array = section.call(minf(float(i + 2) / count, 1.0), turns)
			var round_it := 0.0
			var rises := (above[turns / 2] - below[turns / 2]).length()
			for k in turns:
				var normal := (below[k + 1] - below[k]).cross(above[k] - below[k]).normalized()
				var away := (below[k] + below[k + 1]) / 2.0 - (back + along * middle)
				if normal.dot(Vector3(away.x, 0.0, away.z)) < 0.0:
					normal = -normal
				var way := (below[k + 1] - below[k]).normalized()
				var normals := PackedVector3Array()
				if is_skep:
					# Round, not of flat pieces.
					for one: Array in [[below, under, above, k], [below, under, above, k + 1], [above, below, over, k + 1], [above, below, over, k]]:
						var at: int = one[3]
						var line: PackedVector3Array = one[0]
						var looks := (line[mini(at + 1, turns)] - line[maxi(at - 1, 0)]).cross((one[2] as PackedVector3Array)[at] - (one[1] as PackedVector3Array)[at]).normalized()
						normals.append(skin._bent_way(line[at], looks if looks.dot(normal) > 0.0 else -looks))
				# The wash goes on from one piece to the next.
				var down := normal.cross(way)
				var from := below[k] - way * round_it + down * (gone * (1.0 if down.y < 0.0 else -1.0))
				round_it += below[k].distance_to(below[k + 1])
				skin.face("inside/limewash", PackedVector3Array([below[k], below[k + 1], above[k + 1], above[k]]), normal, way, from, pass_of[0], 0.0, normals)
			gone += rises
			below = above
	var basis := Basis(along, UP, along.cross(UP))
	if goes == "hood" and hearth.kind == "hood":
		# Its timbers show at the corners.
		var foot: PackedVector3Array = section.call(0.0, 3)
		var head: PackedVector3Array = section.call(1.0, 3)
		for k: int in [1, 2]:
			skin.timber("inside/timber", PackedVector3Array([foot[k], head[k]]), 0.13, 0.13, out, 0.1, HouseSkin.SEEN, 0.4)
	# What it stands on comes out a little: one can put things there.
	var size := Vector3(span.y - span.x + 0.12, 0.075, deep + 0.08)
	var at := front - out * (deep - 0.08) / 2.0 + along * middle + UP * (low + 0.01)
	if hearth.kind == "hood":
		skin.box("inside/timber", at, basis, size, HouseSkin.SEEN, 0.1)
	elif hearth.kind == "slabs":
		skin.lump("inside/stone", at, basis, size, 0.03, 0.01, HouseSkin.SEEN)
	else:
		skin.box("inside/boards", at, basis, size, HouseSkin.SEEN)


## A pot on a chain, from a bar across the chimney.
func _hang_pot(fire: Vector3, along: Vector3, wide: float, high: float) -> void:
	var bar := fire + UP * (high + 0.05)
	skin.box("inside/iron", bar, Basis(along, UP, along.cross(UP)), Vector3(wide, 0.03, 0.03), HouseSkin.SEEN, 0.5)
	var pot := fire + along * 0.05 + UP * 0.5
	skin.box("inside/iron", (bar + pot + along * 0.05 + UP * 0.32) / 2.0, Basis.IDENTITY, Vector3(0.018, maxf(bar.y - pot.y - 0.3, 0.05), 0.018), HouseSkin.SEEN, 0.5)
	skin.lathe("inside/iron", pot, [Vector2(0.0, 0.0), Vector2(0.1, 0.015), Vector2(0.17, 0.08), Vector2(0.185, 0.16), Vector2(0.15, 0.24), Vector2(0.17, 0.265), Vector2(0.155, 0.265), Vector2(0.14, 0.22), Vector2(0.0, 0.2)], 14, UP, 0.4)
	for way: float in [-1.0, 1.0]:
		skin.timber("inside/iron", PackedVector3Array([pot + along * way * 0.155 + UP * 0.25, pot + UP * 0.36]), 0.014, 0.014, along.cross(UP), 0.4)
