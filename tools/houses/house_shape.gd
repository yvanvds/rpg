extends RefCounted
## The walls, floors, stairs, timbers and roofs of a house round its HousePlan (#492; docs/design/houses.md): two meshes, one for what is lit by the sky and one for the rooms, a pane for
## each window, a leaf for each door, the fires, and what is solid.
##
## Every room is closed on all sides by itself: its own floor, walls and ceiling, with the openings of the plan in them. The outside is a second skin round that, with the same openings, so
## both sides of a wall agree.

const HousePlan := preload("res://tools/houses/house_plan.gd")
const HouseSkin := preload("res://tools/houses/house_skin.gd")
const HouseRoof := preload("res://tools/houses/house_roof.gd")
const HouseBend := preload("res://tools/houses/house_bend.gd")
const HouseStones := preload("res://tools/houses/house_stones.gd")
const HouseHand := preload("res://tools/houses/house_hand.gd")
const UP := Vector3.UP
## The timbers of the walls stand out so far.
const PROUD := 0.045
## Metres between two beams; how much farther apart the posts are in the rooms than outside, and how far at most; and how far each is from where it should be, as a share of that.
const BEAMS := 1.15
const POSTS_INSIDE := 1.35
const POSTS_FAR := 2.3
const ASTRAY := 0.17
## How thick the leaf of a door is, and how high its handle.
const LEAF := 0.06
const HANDLE := 1.05
## How high the rail of a stair and of its well is.
const RAIL := 0.95
## The footing stands out so far.
const FOOT := 0.09
## How large the stones are of a wall, a chimney and a floor, and how far they come out of it.
const STONE := Vector2(0.36, 0.21)
const STONE_OUT := 0.045
const FLAG := Vector2(0.78, 0.6)
const JOINT := 0.018
const PORCH_PLATE := 2.75
const PORCH_PITCH := 0.95
## The part of a chimney over the roof: how wide and deep it is, and how far over the ridge it goes.
const STACK := Vector2(1.25, 0.95)
const STACK_OVER := 0.95

var plan: HousePlan
var skin: HouseSkin
var roofs: Array[HouseRoof] = []
## Of each door: [{"opening", "at": Transform3D of its hinge, "skin": HouseSkin with its leaf, "turns": radians, "is_outside", "middle": Vector3}].
var doors: Array[Dictionary] = []
## Where a fire burns on the floor of its hearth, and the way it looks.
var fires: Array[Transform3D] = []
## How strong each is, by the size of its room: 1 for a large one.
var strengths := PackedFloat32Array()
## Where the smoke comes out.
var smokes := PackedVector3Array()
## The triangles that are solid but don't keep the light out: the windows.
var panes := PackedVector3Array()

var _roof_of: Dictionary[HousePlan.Block, HouseRoof] = {}
var _corners_done := {}


## The timbers in one side of a wall, in (s, height): what the plaster lies between.
class Frame:
	var timbers: Array[Dictionary] = []

	## A timber along [param path], [param wide]; how deep it is, and how far more it stands out than the others. One that [param is_there] already is only for the plaster.
	func add(path: PackedVector2Array, wide: float, deep := 0.12, off := 0.0, is_there := false, bow := 1.0) -> void:
		timbers.append({"path": path, "wide": wide, "deep": deep, "off": off, "is_there": is_there, "bow": bow})

	## Metres from the nearest one's edge.
	func far(at: Vector2) -> float:
		var nearest := 9.0
		for one in timbers:
			var path: PackedVector2Array = one.path
			for i in path.size() - 1:
				nearest = minf(nearest, Geometry2D.get_closest_point_to_segment(at, path[i], path[i + 1]).distance_to(at) - one.wide / 2.0)
		return maxf(nearest, 0.0)

	## Where the plaster beside the straight ones needs corners: [along s, up].
	func marks() -> Array:
		var found := [[], []]
		for one in timbers:
			var path: PackedVector2Array = one.path
			var axis := 0 if absf(path[0].x - path[-1].x) < 0.02 else (1 if absf(path[0].y - path[-1].y) < 0.02 else -1)
			if axis >= 0 and path.size() == 2:
				found[axis].append_array([path[0][axis] - one.wide / 2.0 - 0.13, path[0][axis] + one.wide / 2.0 + 0.13])
		return found


func _init(of: HousePlan, seed_number := 0, crooked := 1.0) -> void:
	plan = of
	skin = HouseSkin.new(seed_number)
	skin.bender = HouseBend.new(plan, seed_number, crooked)
	for block in plan.blocks:
		if block.parent == null or not block.joins:
			var roof: HouseRoof = HouseRoof.over(plan, block, seed_number)
			roofs.append(roof)
			_roof_of[block] = roof
	for block in plan.blocks:
		if block.joins:
			_roof_of[block] = _roof_of[block.parent]
	for roof in roofs:
		roof.build(skin)
	for room in plan.rooms:
		_build_room(room)
	for stair in plan.stairs:
		_build_stair(stair)
	for hearth in plan.hearths:
		_build_hearth(hearth)
	for block in plan.blocks:
		for side: String in HousePlan.WAYS:
			_build_outside(block, side)
	for opening in plan.openings:
		_build_opening(opening)
	if plan.porch.has_area():
		_build_porch()
	else:
		_build_step(plan.front_door)
	for opening in plan.openings:
		if opening.kind == "door" and opening.is_outside() and opening != plan.front_door:
			_build_step(opening)


## The places of the windows, for the light.
func solid() -> PackedVector3Array:
	return skin.solid + panes


## How far something is from where it should be, [param most] at most.
func _astray(most: float) -> float:
	return skin.rng.randf_range(-most, most)


## What a wall of plaster is like between the timbers of [param frame]: it bulges in the middle of each panel, and it is dirty beside the wood and at the foot of the wall, up to [param splash].
func _plaster(frame: Frame, span: Vector2, foot: float, splash: float) -> Callable:
	var noise := FastNoiseLite.new()
	noise.seed = skin.rng.randi() & 0xFFFF
	noise.frequency = 0.9
	return func(at: Vector2) -> Vector3:
		var far := frame.far(at)
		var other := noise.get_noise_2dv(at)
		var bulge := (0.034 * smoothstep(0.0, 0.42, far) - 0.008 + 0.018 * other * smoothstep(0.0, 0.2, far)) * clampf(minf(at.x - span.x, span.y - at.x) / 0.15, 0.0, 1.0)
		var dirt := maxf(0.8 * (1.0 - smoothstep(0.0, 0.17, far)), 0.95 * (1.0 - smoothstep(0.1 * splash, splash, at.y - foot + 0.5 * splash * other)))
		return Vector3(bulge, dirt, 0.0)


## The stones on a wall that is there already: from [param origin] along [param along], as [method HouseSkin.wall] has it.
func _lay_stones(name: String, origin: Vector3, along: Vector3, normal: Vector3, span: Vector2, foot: float, top: Callable, holes: Array[Rect2] = [], size := STONE, soot := Callable()) -> void:
	var laid := HouseStones.lay(span, foot, top, holes, size, JOINT, skin.rng)
	skin.stones(name, laid, func(at: Vector2) -> Vector3: return origin + along * at.x + UP * at.y, normal, along, STONE_OUT, false, soot)


# -- Rooms ----------------------------------------------------------------------

## [origin, along, normal] of the wall of [param rect] at [param side], seen from inside: s along it is x or z itself.
static func _wall_of(rect: Rect2, side: String) -> Array:
	match side:
		"left": return [Vector3(rect.position.x, 0, 0), Vector3.BACK, Vector3.RIGHT, Vector2(rect.position.y, rect.end.y)]
		"right": return [Vector3(rect.end.x, 0, 0), Vector3.BACK, Vector3.LEFT, Vector2(rect.position.y, rect.end.y)]
		"back": return [Vector3(0, 0, rect.position.y), Vector3.RIGHT, Vector3.BACK, Vector2(rect.position.x, rect.end.x)]
	return [Vector3(0, 0, rect.end.y), Vector3.RIGHT, Vector3.FORWARD, Vector2(rect.position.x, rect.end.x)]


static func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


func _is_top(room: HousePlan.Room) -> bool:
	return room.floor_number == room.block.floors - 1


## Where the ceiling of a room folds: [xs, zs].
func _folds(room: HousePlan.Room) -> Array:
	var xs := []
	var zs := []
	for block in plan.blocks:
		if block != room.block and not HousePlan.joined(block, room.block) or block.is_lean():
			continue
		var from := (block.collar - block.plate) / block.pitch
		if block.ridge == "x":
			zs.append_array([block.rect.position.y + from, block.rect.end.y - from])
		else:
			xs.append_array([block.rect.position.x + from, block.rect.end.x - from])
	return [xs, zs]


## The well of the stair that goes up from [param room] or arrives in it, or nothing.
func _well(room: HousePlan.Room) -> Rect2:
	for stair in plan.stairs:
		if room in [stair.from, stair.to]:
			return stair.rect
	return Rect2()


func _build_room(room: HousePlan.Room) -> void:
	skin.hand = room.hand
	var rect := room.rect
	var folds := _folds(room) if _is_top(room) else [[], []]
	var is_top := _is_top(room)
	var over := func(at: Vector2) -> float: return plan.ceiling(room, at)
	for side: String in HousePlan.WAYS:
		var how := _wall_of(rect, side)
		var holes: Array[Rect2] = []
		for opening in plan.openings_of(room):
			if _is_on(opening, room, side):
				holes.append(Rect2(opening.middle - opening.wide / 2.0, opening.y, opening.wide, opening.high))
		# A hair before the outside of the older wall that it stands against.
		var off: Vector3 = how[2] * (0.012 if room.block.parent != null and side == HousePlan.OPPOSITE[room.block.side] else 0.0)
		var top := func(s: float) -> float:
			return over.call(_flat(how[0] + how[1] * s)) + 0.04 if is_top else room.y + HousePlan.STOREY
		var frame := _frame_inside(room, side, how, holes, func(s: float) -> float: return over.call(_flat(how[0] + how[1] * s)))
		var marks := frame.marks()
		skin.wall("inside/limewash", how[0] + off, how[1], how[2], how[3], room.y, top, holes, (folds[0] if side in ["front", "back"] else folds[1]) + marks[0], 0.5, HouseSkin.ALL, 0.0,
				_plaster(frame, how[3], room.y, 0.45), marks[1])
		_put_up(frame, "inside/timber", how[0] + off, how[1], how[2], 0.03)
	var well := _well(room)
	var arrives := plan.stairs.any(func(stair: HousePlan.Stair) -> bool: return stair.to == room)
	var has_hole := well.has_area() and arrives
	var leaves_out := (func(at: Vector2) -> bool: return well.has_point(at)) if has_hole else Callable()
	var xs := HouseSkin.lines(rect.position.x, rect.end.x, 0.5, [well.position.x, well.end.x] if well.has_area() else [])
	var zs := HouseSkin.lines(rect.position.y, rect.end.y, 0.5, [well.position.y, well.end.y] if well.has_area() else [])
	# What is between and under the pieces of the floor is a little lower than what one walks on.
	var is_stone := room.floor_number == 0 and (room.use in ["work", "animals", "store", "shop"] or room == plan.rooms[0])
	skin.sheet("inside/boards", xs, zs, func(_at: Vector2) -> float: return room.y, true, leaves_out, HouseSkin.SOLID)
	skin.sheet("inside/flags" if is_stone else "inside/boards", xs, zs, func(_at: Vector2) -> float: return room.y - 0.022, true, leaves_out, HouseSkin.SHADES)
	# Black, between boards.
	skin.sheet("inside/mortar" if is_stone else "inside/iron", xs, zs, func(_at: Vector2) -> float: return room.y - (0.012 if is_stone else 0.017), true, leaves_out, HouseSkin.SEEN)
	if is_stone:
		var laid := HouseStones.lay(Vector2(rect.position.x, rect.end.x), rect.position.y, func(_s: float) -> float: return rect.end.y, [], FLAG, JOINT, skin.rng)
		skin.stones("inside/flags", laid, func(at: Vector2) -> Vector3: return Vector3(at.x, room.y - 0.012, at.y), UP, Vector3.RIGHT, 0.013, true)
	else:
		skin.boards("inside/boards", rect, room.y, well if has_hole else Rect2(), room.floor_number > 0)
	if is_top:
		var fine_x := HouseSkin.lines(rect.position.x, rect.end.x, 0.4, folds[0])
		var fine_z := HouseSkin.lines(rect.position.y, rect.end.y, 0.4, folds[1])
		skin.sheet("inside/limewash", fine_x, fine_z, over, false, Callable(), HouseSkin.SEEN | HouseSkin.SHADES)
		# What is solid is a little lower: the camera stays under the rafters.
		skin.sheet("inside/limewash", fine_x, fine_z, func(at: Vector2) -> float: return over.call(at) - 0.12, false, Callable(), HouseSkin.SOLID)
		_add_rafters(room)
	else:
		var high := room.y + HousePlan.STOREY - HousePlan.BOARDS
		var goes_up := plan.stairs.any(func(stair: HousePlan.Stair) -> bool: return stair.from == room)
		var leaves_well := (func(at: Vector2) -> bool: return well.has_point(at)) if goes_up else Callable()
		skin.sheet("inside/boards", xs, zs, func(_at: Vector2) -> float: return high, false, leaves_well, HouseSkin.SEEN | HouseSkin.SHADES)
		skin.sheet("inside/boards", xs, zs, func(_at: Vector2) -> float: return high - HousePlan.BEAM, false, leaves_well, HouseSkin.SOLID)
		_add_beams(room, well if goes_up else Rect2())
	_add_posts(room)


## The timbers that show in a wall of a room: posts where they were needed, a rail or a brace between some.
func _frame_inside(room: HousePlan.Room, side: String, how: Array, holes: Array[Rect2], over: Callable) -> Frame:
	var frame := Frame.new()
	var span: Vector2 = how[3]
	var low := room.y + 0.08
	var stops: Array[Vector2] = [Vector2(span.x, span.x + 0.1), Vector2(span.y - 0.1, span.y)]
	for hole in holes:
		stops.append(Vector2(hole.position.x - 0.13, hole.end.x + 0.13))
		# The frame round it, which comes with the opening.
		for s: float in [hole.position.x - 0.055, hole.end.x + 0.055]:
			frame.add(PackedVector2Array([Vector2(s, hole.position.y - 0.1), Vector2(s, hole.end.y + 0.14)]), 0.15, 0.14, 0.0, true)
		frame.add(PackedVector2Array([Vector2(hole.position.x - 0.2, hole.end.y + 0.07), Vector2(hole.end.x + 0.2, hole.end.y + 0.07)]), 0.17, 0.14, 0.0, true)
		if hole.position.y > room.y + 0.1:
			frame.add(PackedVector2Array([Vector2(hole.position.x - 0.15, hole.position.y), Vector2(hole.end.x + 0.15, hole.position.y)]), 0.06, 0.14, 0.0, true)
	for taken in room.taken:
		if absf(_flat(how[2]).dot(taken.get_center() - _flat(how[0]))) < absf(_flat(how[2]).dot(taken.size)) / 2.0 + 0.1 and not plan.stairs.any(func(stair: HousePlan.Stair) -> bool: return stair.rect == taken):
			stops.append(Vector2(taken.position.x, taken.end.x) if side in ["front", "back"] else Vector2(taken.position.y, taken.end.y))
	for s: float in [span.x + 0.05, span.y - 0.05]:
		frame.add(PackedVector2Array([Vector2(s, low), Vector2(s, over.call(s))]), 0.12, 0.1, 0.0, true)
	stops.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var s := stops[0].y
	for stop in stops.slice(1):
		var gap := Vector2(s, stop.x)
		s = maxf(s, stop.y)
		var long := gap.y - gap.x
		if long < 0.9:
			continue
		var hand := room.hand
		var parts := maxi(1, ceili(long / minf(hand.posts * POSTS_INSIDE, POSTS_FAR) - 0.2))
		var before := gap.x
		for i in range(1, parts + 1):
			var here := gap.y if i == parts else lerpf(gap.x, gap.y, float(i) / parts) + _astray(ASTRAY) * hand.astray * long / parts
			if i < parts:
				frame.add(PackedVector2Array([Vector2(here, low), Vector2(here + _astray(0.04) * hand.astray, over.call(here) - 0.03)]), skin.rng.randf_range(0.13, 0.21) * hand.wide, 0.12)
			var chance := skin.rng.randf()
			var high: float = minf(over.call(before + 0.1), over.call(here - 0.1)) - 0.1
			if here - before > 0.8 and high - low > 1.6:
				if chance < hand.braces.y * 1.5:
					# A brace, bent as it grew, one way or the other.
					var from := Vector2(before, high)
					var to := Vector2(here, low + (high - low) * skin.rng.randf_range(0.1, 0.35))
					if skin.rng.randf() < 0.5:
						from.x = here
						to.x = before
					_add_brace(frame, from, to, skin.rng.randf_range(0.13, 0.18) * hand.wide, -0.012)
				elif chance < hand.rail or not hand.rails.is_empty():
					var y := low + (high - low) * (skin.rng.randf_range(0.36, 0.62) if hand.rails.is_empty() else hand.rails[0] + 0.12)
					frame.add(PackedVector2Array([Vector2(before, y), Vector2(here, y + _astray(0.05) * hand.astray)]), skin.rng.randf_range(0.11, 0.16) * hand.wide, 0.12, -0.01)
			before = here
	return frame


func _add_brace(frame: Frame, from: Vector2, to: Vector2, wide: float, off := 0.0) -> void:
	var bow := (to - from).orthogonal() * skin.rng.randf_range(0.05, 0.13) * minf(skin.hand.bow, 1.2) * (1.0 if from.x > to.x else -1.0)
	var path := PackedVector2Array()
	for i in 6:
		path.append(from.lerp(to, i / 5.0) + bow * sin(PI * i / 5.0))
	frame.add(path, wide, 0.12, off, false, 0.3)


## Builds the timbers of [param frame] in the wall from [param origin] along [param along]: they stand [param proud] of it.
func _put_up(frame: Frame, name: String, origin: Vector3, along: Vector3, out: Vector3, proud: float) -> void:
	for one in frame.timbers:
		if one.is_there:
			continue
		var path := PackedVector3Array()
		for at: Vector2 in one.path:
			path.append(origin + along * at.x + UP * at.y + out * (proud + one.off - one.deep / 2.0))
		skin.timber(name, path, one.wide, one.deep, out, 0.0, HouseSkin.SEEN, one.bow)


static func _is_on(opening: HousePlan.Opening, room: HousePlan.Room, side: String) -> bool:
	return (opening.along == "x") == (side in ["front", "back"]) and opening.rooms[1 if side in ["left", "back"] else 0] == room


## The beams under the floor above: across the room the short way, over a wall plate on each side.
func _add_beams(room: HousePlan.Room, well: Rect2) -> void:
	var rect := room.rect
	var high := room.y + HousePlan.STOREY - HousePlan.BOARDS - HousePlan.BEAM / 2.0
	var count := maxi(2, roundi(rect.size.x / BEAMS))
	for i in range(1, count):
		var x := rect.position.x + rect.size.x * (i + _astray(0.13)) / count
		var from := rect.position.y
		if well.has_area() and x > well.position.x - 0.1 and x < well.end.x + 0.1:
			from = well.end.y
		skin.timber("inside/timber", PackedVector3Array([Vector3(x, high, from), Vector3(x, high, rect.end.y)]), skin.rng.randf_range(0.19, 0.27) * room.hand.wide, HousePlan.BEAM, Vector3.DOWN, 0.0, HouseSkin.SEEN, 1.5)
	for z: float in [rect.position.y + 0.05, rect.end.y - 0.05]:
		if well.has_area() and z < well.end.y:
			for part: Vector2 in [Vector2(rect.position.x, well.position.x - 0.02), Vector2(well.end.x + 0.02, rect.end.x)]:
				if part.y - part.x > 0.2:
					skin.timber("inside/timber", PackedVector3Array([Vector3(part.x, high, z), Vector3(part.y, high, z)]), 0.14, HousePlan.BEAM * 0.8, Vector3.DOWN)
			continue
		skin.timber("inside/timber", PackedVector3Array([Vector3(rect.position.x, high, z), Vector3(rect.end.x, high, z)]), 0.14, HousePlan.BEAM * 0.8, Vector3.DOWN)
	if not well.has_area():
		return
	# Round the well: a trimmer on each side, as thick as the floor and its beams.
	var low := high - HousePlan.BEAM / 2.0
	var top := room.y + HousePlan.STOREY
	var middle := (low + top) / 2.0
	var deep := top - low
	# In the well one sees the wall of both floors: the beam on the old wall, and on that the one that the wall upstairs stands on.
	var newer: HouseHand = plan.stairs[0].to.hand
	for beam: Array in [[low + 0.1, 0.3, 0.17, room.hand], [top + 0.04, 0.19, 0.14, newer]]:
		skin.hand = beam[3]
		skin.timber("inside/timber", PackedVector3Array([Vector3(well.position.x - 0.05, beam[0], well.position.y + 0.03), Vector3(well.end.x + 0.05, beam[0], well.position.y + 0.03)]), beam[1], beam[2], Vector3.BACK)
	skin.hand = room.hand
	for part: Array in [[Vector3(well.position.x, middle, well.end.y + 0.06), Vector3(well.end.x, middle, well.end.y + 0.06), Vector3.FORWARD],
			[Vector3(well.position.x - 0.06, middle, well.position.y), Vector3(well.position.x - 0.06, middle, well.end.y + 0.12), Vector3.RIGHT],
			[Vector3(well.end.x + 0.06, middle, well.position.y), Vector3(well.end.x + 0.06, middle, well.end.y + 0.12), Vector3.LEFT]]:
		skin.timber("inside/timber", PackedVector3Array([part[0], part[1]]), deep, 0.12, part[2], 0.0, HouseSkin.SEEN, 0.3)
		var along: Vector3 = (part[1] - part[0]).normalized()
		var from: Vector3 = part[0] + part[2] * 0.055
		var length: float = part[0].distance_to(part[1])
		skin.face("inside/timber", PackedVector3Array([from + UP * (low - middle), from + along * length + UP * (low - middle), from + along * length + UP * (top - middle), from + UP * (top - middle)]), part[2], along, from, HouseSkin.SOLID | HouseSkin.SHADES)


## Rafters on the slopes over a room, with a collar between two that meet.
func _add_rafters(room: HousePlan.Room) -> void:
	var block := room.block
	var rect := room.rect
	var is_z := block.ridge in ["z", "left", "right"]
	var from := rect.position.y if is_z else rect.position.x
	var long := rect.size.y if is_z else rect.size.x
	var low := rect.position.x if is_z else rect.position.y
	var over_it := rect.size.x if is_z else rect.size.y
	var count := maxi(2, roundi(long / 1.25))
	var place := func(s: float, a: float) -> Vector3:
		var at := Vector2(a, s) if is_z else Vector2(s, a)
		return Vector3(at.x, plan.ceiling(room, at) - 0.03, at.y)
	for i in count + 1:
		var s := from + 0.09 + (long - 0.18) * (i + (_astray(ASTRAY) if i > 0 and i < count else 0.0)) / count
		var wide := skin.rng.randf_range(0.12, 0.19) * room.hand.wide
		var path := PackedVector3Array()
		for a in HouseSkin.lines(low, low + over_it, 5.0, _folds(room)[0 if is_z else 1]):
			path.append(place.call(s, a))
		for j in path.size() - 1:
			var way := (path[j + 1] - path[j]).normalized()
			var middle := (path[j] + path[j + 1]) / 2.0
			# Not across the fold where the old roof comes in.
			if absf(plan.ceiling(room, _flat(middle)) - 0.03 - middle.y) > 0.06:
				continue
			var out := way.cross(Vector3.BACK if is_z else Vector3.RIGHT)
			skin.timber("inside/timber", PackedVector3Array([path[j], path[j + 1]]), wide, 0.15, out if out.y < 0.0 else -out)
	# The plates on which they stand, and a purlin where the slope ends.
	for a: float in [low, low + over_it]:
		var a_in := a + (0.03 if a == low else -0.03)
		var heights := [plan.ceiling(room, Vector2(a, from + 0.1) if is_z else Vector2(from + 0.1, a)), plan.ceiling(room, Vector2(a, from + long - 0.1) if is_z else Vector2(from + long - 0.1, a))]
		if absf(heights[0] - heights[1]) < 0.05 and heights[0] < block.collar - 0.1:
			var ends := PackedVector3Array()
			for s: float in [from, from + long]:
				ends.append(Vector3(a_in, heights[0] - 0.06, s) if is_z else Vector3(s, heights[0] - 0.06, a_in))
			skin.timber("inside/timber", ends, 0.18, 0.12, (Vector3.RIGHT if is_z else Vector3.BACK) * (1.0 if a == low else -1.0))


## A post in each corner, and a sill along the floor.
func _add_posts(room: HousePlan.Room) -> void:
	var rect := room.rect
	for corner: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		var high := plan.ceiling(room, corner.move_toward(rect.get_center(), 0.05))
		if _well(room).grow(0.1).has_point(corner):
			continue
		if room.taken.any(func(taken: Rect2) -> bool: return taken.grow(0.05).has_point(corner)):
			continue
		skin.timber("inside/timber", PackedVector3Array([Vector3(corner.x, room.y, corner.y), Vector3(corner.x, high, corner.y)]), skin.rng.randf_range(0.2, 0.27), 0.22, Vector3.BACK if corner.y < rect.get_center().y else Vector3.FORWARD, 0.0, HouseSkin.SEEN, 0.5)
	for side: String in HousePlan.WAYS:
		var how := _wall_of(rect, side)
		var cuts: Array[Vector2] = []
		for opening in plan.openings_of(room):
			if opening.kind == "door" and _is_on(opening, room, side):
				cuts.append(Vector2(opening.middle - opening.wide / 2.0, opening.middle + opening.wide / 2.0))
		if _well(room).has_area() and side == "back":
			cuts.append(Vector2(_well(room).position.x, _well(room).end.x))
		cuts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var s: float = how[3].x
		for cut in cuts + [Vector2(how[3].y, how[3].y)] as Array[Vector2]:
			if cut.x - s > 0.3:
				# It goes on under the floor, which is not quite level.
				var foot: Vector3 = how[0] + UP * (room.y + 0.05) + how[2] * 0.01
				skin.timber("inside/timber", PackedVector3Array([foot + how[1] * s, foot + how[1] * cut.x]), skin.rng.randf_range(0.17, 0.22), 0.09, how[2], 0.0, HouseSkin.SEEN, 0.25)
			s = cut.y


# -- Stairs ---------------------------------------------------------------------

func _build_stair(stair: HousePlan.Stair) -> void:
	skin.hand = stair.to.hand
	var rect := stair.rect
	var rise := HousePlan.STOREY / HousePlan.STEPS
	var y := stair.from.y
	var foot := rect.position.x if stair.up > 0.0 else rect.end.x
	var way := Vector3.RIGHT * stair.up
	var front := rect.end.y
	var place := func(along: float, high: float, z: float) -> Vector3: return Vector3(foot, y, 0.0) + way * along + UP * high + Vector3.BACK * z
	for i in HousePlan.STEPS - 1:
		var from := i * HousePlan.TREAD
		var high := (i + 1) * rise
		var to := from + HousePlan.TREAD
		# The tread, worn in the middle of each a little, with its nose over the riser.
		var tread: Vector3 = place.call((from + to) / 2.0, high - 0.022, (rect.position.y + front) / 2.0)
		skin.box("inside/boards", tread, Basis(Vector3.RIGHT, UP, Vector3.BACK), Vector3(HousePlan.TREAD + 0.06, 0.044, rect.size.y), HouseSkin.SEEN, 0.0, 2)
		skin.face("inside/boards", PackedVector3Array([place.call(from, high - rise, rect.position.y), place.call(from, high - rise, front), place.call(from, high, front), place.call(from, high, rect.position.y)]), -way, Vector3.BACK, tread)
		skin.face("inside/boards", PackedVector3Array([place.call(from, high, rect.position.y), place.call(to, high, rect.position.y), place.call(to, high, front), place.call(from, high, front)]), UP, Vector3.BACK, tread, HouseSkin.SOLID | HouseSkin.SHADES)
		# The boards that close it to the room.
		skin.face("inside/boards", PackedVector3Array([place.call(from, 0.0, front), place.call(to, 0.0, front), place.call(to, high, front), place.call(from, high, front)]), Vector3.BACK, UP, place.call(0.0, 0.0, front), HouseSkin.SOLID | HouseSkin.SHADES)
	var last := (HousePlan.STEPS - 1) * HousePlan.TREAD
	var top := HousePlan.STOREY
	var gone := 0.0
	while gone < last - 0.02:
		var wide := minf(skin.rng.randf_range(0.2, 0.32), last - gone)
		var tall := (gone + wide / 2.0) * top / last + 0.02
		skin.box("inside/boards", place.call(gone + wide / 2.0, tall / 2.0, front - 0.006 + _astray(0.005)), Basis.IDENTITY, Vector3(wide - 0.008, tall, 0.03), HouseSkin.SEEN, 0.0, 1)
		gone += wide
	skin.face("inside/boards", PackedVector3Array([place.call(last, top - rise, rect.position.y), place.call(last, top - rise, front), place.call(last, top, front), place.call(last, top, rect.position.y)]), -way, Vector3.BACK, Vector3.ZERO)
	# Its high end, down to the floor.
	skin.wall("inside/boards", Vector3(foot, y, 0.0) + way * last, Vector3.BACK, way, Vector2(rect.position.y, front), 0.0, func(_s: float) -> float: return top - HousePlan.BOARDS)
	# The string board, and a rail on the open side.
	skin.timber("inside/timber", PackedVector3Array([place.call(-0.05, 0.02, front + 0.02), place.call(last, top - 0.1, front + 0.02)]), 0.3, 0.06, Vector3.BACK)
	var z := front + 0.0
	var post := func(at: Vector3, high: float) -> void:
		skin.timber("inside/timber", PackedVector3Array([at, at + UP * high]), 0.11, 0.11, Vector3.BACK, 0.0, HouseSkin.SEEN | HouseSkin.SOLID)
	post.call(place.call(-0.02, 0.0, z), RAIL + 0.3)
	# The rail goes up with it until it is under the floor above.
	var rail_to := last * (top - HousePlan.BOARDS - HousePlan.BEAM - RAIL - 0.1) / top
	skin.timber("inside/timber", PackedVector3Array([place.call(0.0, RAIL + 0.14, z), place.call(rail_to, RAIL + 0.14 + rail_to * top / last, z)]), 0.07, 0.06, Vector3.BACK)
	post.call(place.call(rail_to, rail_to * top / last - 0.05, z), RAIL + 0.3)
	var s := 0.14
	while s < rail_to - 0.05:
		var low := s * top / last
		_add_stick("inside/timber", place.call(s, low + 0.05, z), RAIL + 0.1)
		s += HousePlan.TREAD / 2.0
	for side in [Vector3.BACK, Vector3.FORWARD]:
		skin.face("inside/timber", PackedVector3Array([place.call(0.0, 0.0, z), place.call(rail_to, rail_to * top / last, z), place.call(rail_to, rail_to * top / last + RAIL, z), place.call(0.0, RAIL, z)]), side, way, Vector3.ZERO, HouseSkin.SOLID)
	# Round the well upstairs.
	var above := stair.to.y
	var along_well := [Vector3(rect.position.x, above, front + 0.06), Vector3(rect.end.x, above, front + 0.06)]
	_build_railing(along_well[0], along_well[1], Vector3.FORWARD)
	var closed := foot - 0.06 * stair.up
	if closed > stair.to.rect.position.x + 0.2 and closed < stair.to.rect.end.x - 0.2:
		_build_railing(Vector3(closed, above, rect.position.y + 0.02), Vector3(closed, above, front + 0.06), way)


## One of the sticks under a rail: a branch, cut to size.
func _add_stick(name: String, foot: Vector3, high: float) -> void:
	var wide := skin.rng.randf_range(0.034, 0.05)
	skin.timber(name, PackedVector3Array([foot, foot + Vector3(_astray(0.015), high, _astray(0.008))]), wide, wide, Vector3.BACK, 0.0, HouseSkin.SEEN, 1.8)


## A railing on a floor from [param a] to [param b], with nothing to stand on beyond it, to [param well].
func _build_railing(a: Vector3, b: Vector3, well: Vector3) -> void:
	var way := (b - a).normalized()
	var length := a.distance_to(b)
	var out := way.cross(UP)
	for at: Vector3 in [a, b]:
		skin.timber("inside/timber", PackedVector3Array([at, at + UP * (RAIL + 0.12)]), 0.11, 0.11, out)
	skin.timber("inside/timber", PackedVector3Array([a + UP * RAIL, b + UP * RAIL]), 0.07, 0.07, UP)
	var count := maxi(1, roundi(length / 0.15))
	for i in range(1, count):
		_add_stick("inside/timber", a + way * length * (i + _astray(0.12)) / count, RAIL)
	skin.box("inside/timber", (a + b) / 2.0 + UP * (RAIL / 2.0 - 0.1) + well * 0.035, Basis(way, UP, way.cross(UP)), Vector3(length + 0.1, RAIL + 0.25, 0.15), HouseSkin.SOLID)


# -- Hearths --------------------------------------------------------------------

func _build_hearth(hearth: HousePlan.Hearth) -> void:
	skin.hand = hearth.room.hand
	var room := hearth.room
	var rect := hearth.rect
	var how := _wall_of(rect, HousePlan.OPPOSITE[hearth.side])
	var out := -(how[2] as Vector3)  # Into the room.
	var along: Vector3 = how[1]
	var middle: float = (how[3].x + how[3].y) / 2.0
	var y := room.y
	var fire := HousePlan.FIREPLACE
	var hole := Rect2(middle - fire.x / 2.0, y, fire.x, fire.y)
	var deep := absf(_flat(out).dot(rect.size))
	var is_hood := not hearth.has_stack
	var top := y + 1.95 if is_hood else y + HousePlan.STOREY - (HousePlan.BOARDS if not _is_top(room) else 0.0)
	var high := func(at: Vector3) -> float: return minf(top, plan.ceiling(room, _flat(at)) + 0.03)
	var front: Vector3 = how[0]
	var over_front := func(s: float) -> float: return high.call(front + along * s)
	# Black over the fire, where it smokes.
	var soot := func(at: Vector3) -> float:
		var up := at.y - y - fire.y
		return 0.65 * (1.0 - smoothstep(0.0, 1.1, up)) * (1.0 - smoothstep(0.35, 0.95, absf((at - front).dot(along) - middle)))
	skin.wall("inside/mortar", front, along, out, how[3], y, over_front, [hole])
	_lay_stones("inside/stone", front, along, out, how[3] + Vector2(-0.02, 0.02), y, over_front, [hole], STONE, soot)
	for end: float in [how[3].x, how[3].y]:
		var looks := along * (-1.0 if end == how[3].x else 1.0)
		var beside := front + along * end - out * deep
		var over_side := func(s: float) -> float: return high.call(front + along * end - out * (deep - s))
		skin.wall("inside/mortar", beside, out, looks, Vector2(0.0, deep), y, over_side)
		_lay_stones("inside/stone", beside, out, looks, Vector2(0.0, deep + 0.02), y, over_side)
	if is_hood:
		# It goes back into the wall, to the flue behind that.
		var up := y + 3.05
		var a: Vector3 = front + along * how[3].x
		var b: Vector3 = front + along * how[3].y
		var slope := (UP * deep + out * (up - top)).normalized()
		skin.face("inside/mortar", PackedVector3Array([a + UP * top, b + UP * top, b - out * deep + UP * up, a - out * deep + UP * up]), slope, along, a)
		var way_up := (UP * (up - top) - out * deep) / Vector2(deep, up - top).length()
		var laid := HouseStones.lay(how[3], 0.0, func(_s: float) -> float: return Vector2(deep, up - top).length() - 0.04, [], STONE, JOINT, skin.rng)
		skin.stones("inside/stone", laid, func(at: Vector2) -> Vector3: return front + UP * top + along * at.x + way_up * at.y, slope, along, STONE_OUT)
		for end: Vector3 in [a, b]:
			var looks := along * (-1.0 if end == a else 1.0)
			skin.face("inside/mortar", PackedVector3Array([end + UP * top, end - out * deep + UP * top, end - out * deep + UP * up]), looks, out, end)
			_lay_stones("inside/stone", end - out * deep, out, looks, Vector2(0.0, deep), top, func(s: float) -> float: return lerpf(up, top, s / deep) - 0.03)
	# The fireplace, black with soot, and open above.
	var back := front - out * fire.z
	var low := UP * y
	var left := along * hole.position.x
	var right := along * hole.end.x
	var far := UP * (y + fire.y + 0.3)
	skin.face("inside/mortar", PackedVector3Array([back + left + low, back + right + low, back + right + far, back + left + far]), out, along, back, HouseSkin.ALL, 0.9)
	_lay_stones("inside/stone", back, along, out, Vector2(hole.position.x, hole.end.x), y, func(_s: float) -> float: return y + fire.y + 0.2, [], STONE, func(_at: Vector3) -> float: return 0.85)
	skin.face("inside/mortar", PackedVector3Array([front + left + low, back + left + low, back + left + far, front + left + far]), along, out, back, HouseSkin.ALL, 0.75)
	skin.face("inside/mortar", PackedVector3Array([front + right + low, back + right + low, back + right + far, front + right + far]), -along, out, back, HouseSkin.ALL, 0.75)
	skin.face("inside/mortar", PackedVector3Array([front + left + far, front + right + far, back + right + far, back + left + far]), Vector3.DOWN, along, back, HouseSkin.ALL, 1.0)
	skin.face("inside/flags", PackedVector3Array([front + left + low + UP * 0.05, front + right + low + UP * 0.05, back + right + low + UP * 0.05, back + left + low + UP * 0.05]), UP, along, back, HouseSkin.ALL, 0.6)
	# An oak beam over it, from a tree that was bent, a shelf, and slabs before it.
	var lintel := PackedVector3Array()
	for i in 7:
		var t := i / 6.0
		lintel.append(front + along * (middle + (t * 2.0 - 1.0) * (fire.x / 2.0 + 0.3)) + UP * (y + fire.y + 0.06 + 0.1 * sin(PI * t)) + out * 0.02)
	skin.timber("inside/timber", lintel, 0.3, 0.22, out, 0.25, HouseSkin.SEEN, 0.4)
	var shelf := front + UP * (y + fire.y + 0.38) + out * 0.08
	skin.timber("inside/timber", PackedVector3Array([shelf + along * (how[3].x - 0.08), shelf + along * (how[3].y + 0.07)]), 0.3, 0.075, UP, 0.1, HouseSkin.SEEN, 0.5)
	var slab: float = how[3].x
	while slab < how[3].y - 0.05:
		var wide := minf(skin.rng.randf_range(0.5, 0.85), how[3].y - slab)
		if how[3].y - slab - wide < 0.3:
			wide = how[3].y - slab
		skin.lump("inside/stone", front + along * (slab + wide / 2.0) + UP * (y + 0.01) + out * (0.27 + _astray(0.03)), Basis(along, UP, along.cross(UP)), Vector3(wide - 0.015, 0.09 + _astray(0.008), 0.56), 0.03, 0.006, HouseSkin.SEEN)
		slab += wide
	_block_of(front + along * middle + UP * (y + 0.025) + out * 0.27, along, Vector3(how[3].y - how[3].x, 0.05, 0.54), "inside/flags")
	var at := front + along * middle + UP * (y + 0.05) - out * fire.z * 0.55
	strengths.append(clampf(sqrt(room.rect.get_area()) / 7.0, 0.5, 1.0))
	fires.append(Transform3D(Basis(out.cross(UP) * -1.0, UP, out), at))
	for i in 3:
		var turned := along.rotated(UP, [-0.25, 0.3, 0.05][i])
		var log_at: Vector3 = at + out * [0.09, -0.07, 0.01][i] + UP * [0.07, 0.07, 0.17][i]
		skin.timber("inside/timber", PackedVector3Array([log_at - turned * 0.3, log_at + turned * 0.3]), 0.12, 0.12, UP, 0.75)
	if hearth.has_stack:
		_build_stack(hearth)


## What is solid, and keeps the light out, of what is built of pieces.
func _block_of(middle: Vector3, along: Vector3, size: Vector3, name: String, is_what := HouseSkin.SOLID | HouseSkin.SHADES) -> void:
	skin.box(name, middle, Basis(along, UP, along.cross(UP)), size, is_what)


## The chimney from the ceiling of the room up, through what is over it, and out of the roof: a little nearer to the ridge the higher it is, and not quite straight.
func _build_stack(hearth: HousePlan.Hearth) -> void:
	var room := hearth.room
	var above: HousePlan.Room
	for one in plan.rooms:
		if one.floor_number == room.floor_number + 1 and one.rect.has_point(hearth.rect.get_center()):
			above = one
	var block := room.block
	var base := hearth.rect
	if above != null:
		for taken in above.taken:
			if taken.grow(0.05).has_point(Vector2(hearth.rect.get_center().x, hearth.rect.position.y + 0.3)) and not plan.stairs.any(func(stair: HousePlan.Stair) -> bool: return stair.rect == taken):
				base = taken
				var how := _wall_of(taken, HousePlan.OPPOSITE[hearth.side])
				var out := -(how[2] as Vector3)
				var high := func(at: Vector3) -> float: return plan.ceiling(above, _flat(at)) + 0.03
				var deep := absf(_flat(out).dot(taken.size))
				var over_it := func(s: float) -> float: return high.call(how[0] + how[1] * s)
				skin.wall("inside/mortar", how[0], how[1], out, how[3], above.y, over_it, [], _folds(above)[0])
				_lay_stones("inside/stone", how[0], how[1], out, how[3] + Vector2(-0.02, 0.02), above.y, over_it)
				for end: float in [how[3].x, how[3].y]:
					var over_side := func(s: float) -> float: return high.call(how[0] + how[1] * end - out * (deep - s))
					var looks: Vector3 = how[1] * (-1.0 if end == how[3].x else 1.0)
					skin.wall("inside/mortar", how[0] + how[1] * end - out * deep, out, looks, Vector2(0.0, deep), above.y, over_side)
					_lay_stones("inside/stone", how[0] + how[1] * end - out * deep, out, looks, Vector2(0.0, deep + 0.02), above.y, over_side)
	if above != null:
		# They had to build it on when the roof went up.
		skin.hand = above.hand
	var from := base.get_center()
	var is_x := block.ridge == "x"
	var ridge := block.rect.get_center()
	var to_ridge := Vector2(0.0, signf(ridge.y - from.y)) if is_x else Vector2(signf(ridge.x - from.x), 0.0)
	var start := block.plate - 0.2
	var end := block.plate + block.pitch * (block.rect.size.y if is_x else block.rect.size.x) / 2.0 + HouseRoof.CLEAR + HouseRoof.THICK + STACK_OVER
	var size := STACK if hearth.side in ["front", "back"] else Vector2(STACK.y, STACK.x)
	# Inside it is no wider than the breast; over the roof it is, with a shoulder between.
	var shoulder := minf(plan.ceiling(above if above != null else room, base.get_center() + to_ridge * (absf(base.size.dot(to_ridge)) / 2.0)), block.collar) + 0.08
	var rings: Array[Vector3] = [Vector3(from.x, start, from.y), Vector3(from.x, shoulder, from.y)]
	var sizes: Array[Vector2] = [base.size - Vector2.ONE * 0.04, base.size - Vector2.ONE * 0.04]
	var steps := ceili((end - shoulder - 0.3) / 0.5)
	var aside := Vector2(to_ridge.y, to_ridge.x) * skin.rng.randf_range(0.14, 0.24)
	for i in steps + 1:
		var t := float(i) / steps
		# It bends where they went up a floor round it.
		var at := from + to_ridge * (0.12 + 0.4 * t) + aside * smoothstep(0.1, 0.6, t) + Vector2(skin.rng.randf_range(-0.02, 0.02), skin.rng.randf_range(-0.02, 0.02))
		rings.append(Vector3(at.x, lerpf(shoulder + 0.3, end, t), at.y))
		sizes.append(size * lerpf(1.08, 0.94, t))
	for i in rings.size() - 1:
		_ring(rings[i], sizes[i], rings[i + 1], sizes[i + 1], from)
	# Its stones, from where it comes out of the thatch.
	var roof := _roof_of[block]
	var starts := end
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			starts = minf(starts, roof.top(from + Vector2(x, z) * size) - 0.35)
	starts = maxf(starts, shoulder)
	var tall := func(y: float) -> Array:
		for i in rings.size() - 1:
			if y <= rings[i + 1].y or i == rings.size() - 2:
				var t := inverse_lerp(rings[i].y, rings[i + 1].y, y)
				return [rings[i].lerp(rings[i + 1], t), sizes[i].lerp(sizes[i + 1], t)]
		return [rings[-1], sizes[-1]]
	for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var along := Vector3(absf(side.z), 0.0, absf(side.x))
		var wide := absf(_flat(along).dot(size))
		var laid := HouseStones.lay(Vector2(-wide / 2.0 - 0.02, wide / 2.0 + 0.02), starts, func(_s: float) -> float: return end - 0.08, [], STONE * Vector2(1.0, 1.1), JOINT, skin.rng)
		skin.stones("outside/stone", laid, func(at: Vector2) -> Vector3:
			var here: Array = tall.call(at.y)
			return (here[0] as Vector3) + side * absf(_flat(side).dot(here[1])) / 2.0 + along * at.x * absf(_flat(along).dot(here[1])) / wide, side, along, STONE_OUT * 1.1)
	# Its head: a course that stands out, and a slab over the flue on four feet.
	var head := rings[-1]
	for x: float in [-1.0, 1.0]:
		skin.lump("outside/stone", head + Vector3(x * size.x * 0.25, -0.08 + _astray(0.012), 0.0), Basis(UP, _astray(0.04)), Vector3(size.x * 0.5 + 0.1, 0.17, size.y * 0.94 + 0.24), 0.05)
	_block_of(head - UP * 0.1, Vector3.RIGHT, Vector3(size.x * 0.94 + 0.2, 0.2, size.y * 0.94 + 0.2), "outside/mortar")
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			skin.lump("outside/stone", head + Vector3(x * (size.x * 0.38), 0.12, z * (size.y * 0.36)), Basis(UP, _astray(0.3)), Vector3(0.24, 0.26, 0.22), 0.07, 0.012, HouseSkin.SEEN, 0.35)
	skin.lump("outside/stone", head + UP * 0.29, Basis(Vector3.BACK, 0.05) * Basis(UP, 0.06), Vector3(size.x * 0.94 + 0.2, 0.12, size.y * 0.94 + 0.2), 0.05, 0.014, HouseSkin.SEEN)
	skin.box("outside/mortar", head + UP * 0.008, Basis.IDENTITY, Vector3(size.x * 0.7, 0.012, size.y * 0.7), HouseSkin.SEEN, 1.0)
	smokes.append(skin.bend(head + UP * 0.2))


func _ring(a: Vector3, wide: Vector2, b: Vector3, wider: Vector2, from: Vector2) -> void:
	for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var along := Vector3(absf(side.z), 0.0, absf(side.x))
		var out := absf(_flat(side).dot(wide)) / 2.0
		var out_b := absf(_flat(side).dot(wider)) / 2.0
		var long := absf(_flat(along).dot(wide)) / 2.0
		var long_b := absf(_flat(along).dot(wider)) / 2.0
		skin.face("outside/mortar", PackedVector3Array([a + side * out - along * long, a + side * out + along * long, b + side * out_b + along * long_b, b + side * out_b - along * long_b]),
				side, along, Vector3(from.x, 0.0, from.y))


# -- Outside --------------------------------------------------------------------

## The parts of the outer wall of [param block] at [param side] that another part of the house doesn't stand before.
func _open_parts(block: HousePlan.Block, side: String) -> Array[Vector2]:
	var how := _wall_of(block.outer(), side)
	var whole: Vector2 = how[3]
	if block.parent != null and not block.joins and (block.side in ["front", "back"]) == (side in ["left", "right"]):
		# It ends in the older wall, as its roof does.
		var old := block.parent.rect.grow(HousePlan.WALL * 0.7)
		var span := Vector2(old.position.y, old.end.y) if side in ["left", "right"] else Vector2(old.position.x, old.end.x)
		whole = Vector2(maxf(whole.x, span.y), whole.y) if block.side in ["front", "right"] else Vector2(whole.x, minf(whole.y, span.x))
	for other in plan.blocks:
		if other.parent == block and other.joins and (other.side in ["front", "back"]) == (side in ["left", "right"]):
			# And it goes no farther than the outside of a wing that is as high; but to its own corner where the wing stands farther in.
			var there := other.outer()
			var ahead := HousePlan.WAYS[side]
			if maxf(there.position.dot(ahead), there.end.dot(ahead)) < maxf(block.outer().position.dot(ahead), block.outer().end.dot(ahead)) - 0.05:
				continue
			var span := Vector2(there.position.y, there.end.y) if side in ["left", "right"] else Vector2(there.position.x, there.end.x)
			whole = Vector2(whole.x, minf(whole.y, span.x)) if other.side in ["front", "right"] else Vector2(maxf(whole.x, span.y), whole.y)
	var parts: Array[Vector2] = [whole]
	for other in plan.blocks:
		if other == block or (other.parent == block and not other.joins):
			continue
		var there := other.outer()
		var before := Rect2(block.outer().position + HousePlan.WAYS[side] * 0.1, block.outer().size)
		if not there.grow(-0.01).intersects(before) or block.parent != other and other.parent != block:
			continue
		if absf(_edge_gap(block, other, side)) > HousePlan.WALL + 0.02:
			continue
		var from := there.position.x if side in ["front", "back"] else there.position.y
		var to := there.end.x if side in ["front", "back"] else there.end.y
		var left: Array[Vector2] = []
		for part in parts:
			if from > part.x + 0.05:
				left.append(Vector2(part.x, minf(part.y, from)))
			if to < part.y - 0.05:
				left.append(Vector2(maxf(part.x, to), part.y))
		parts = left
	return parts


static func _edge_gap(block: HousePlan.Block, other: HousePlan.Block, side: String) -> float:
	match side:
		"left": return block.rect.position.x - other.rect.end.x
		"right": return other.rect.position.x - block.rect.end.x
		"back": return block.rect.position.y - other.rect.end.y
	return other.rect.position.y - block.rect.end.y


## How high what stands before the wall there comes: the rooms of a lean-to or a low wing; 0 where nothing does.
func _covered_to(block: HousePlan.Block, side: String, s: float) -> float:
	var high := 0.0
	for other in plan.blocks:
		if other.parent != block or other.joins or other.side != side:
			continue
		var rect := other.outer()
		var from := rect.position.x if side in ["front", "back"] else rect.position.y
		var to := rect.end.x if side in ["front", "back"] else rect.end.y
		if s > from - 0.1 and s < to + 0.1:
			var at := other.rect.get_center() - HousePlan.WAYS[side] * other.rect.size / 2.0
			at = Vector2(clampf(s, other.rect.position.x, other.rect.end.x), at.y) if side in ["front", "back"] else Vector2(at.x, clampf(s, other.rect.position.y, other.rect.end.y))
			high = maxf(high, minf(other.slope(at), other.collar) + 0.45)
	return high


func _build_outside(block: HousePlan.Block, side: String) -> void:
	var how := _wall_of(block.outer(), side)
	var origin: Vector3 = how[0]
	var along: Vector3 = how[1]
	var out := -(how[2] as Vector3)
	var roof := _roof_of[block]
	var top := func(s: float) -> float: return roof.under(_flat(origin + along * s)) + 0.03
	# Those to an addition too, which has its own wall before this one.
	var openings := plan.openings.filter(func(opening: HousePlan.Opening) -> bool:
		return (opening.along == "x") == (side in ["front", "back"]) and absf(opening.at - (_flat(origin - out * HousePlan.WALL / 2.0)).dot(_flat(out).abs())) < 0.02)
	var holes: Array[Rect2] = []
	for opening: HousePlan.Opening in openings:
		holes.append(Rect2(opening.middle - opening.wide / 2.0, opening.y, opening.wide, opening.high))
	openings = openings.filter(func(opening: HousePlan.Opening) -> bool: return opening.is_outside())
	var is_gable := not block.is_lean() and (block.ridge == "x") == (side in ["left", "right"])
	var middle: Array = [block.rect.get_center().dot(_flat(along))]
	for part in _open_parts(block, side):
		# Each floor, and each stretch of it, as whoever built that did it.
		for floor_number in block.floors:
			for built: Array in plan.builders(block, side, floor_number, part):
				var hand: HouseHand = built[1]
				var span: Vector2 = built[0]
				skin.hand = hand
				var base := hand.base
				if floor_number == 0:
					var uneven := skin.rng.randf() * TAU
					_build_footing(origin, along, out, span, openings, block, side, func(s: float) -> float: return base + 0.03 * sin(s * 1.7 + uneven) + 0.015 * sin(s * 4.1 + uneven))
				var is_top := floor_number == block.floors - 1
				var low := 0.2 if floor_number == 0 else _seam(block, floor_number)
				var high := top if is_top and not is_gable else func(_s: float) -> float: return block.plate if is_top else _seam(block, floor_number + 1)
				var frame := _frame_outside(block, side, origin, along, out, span, part, floor_number, top, openings, hand)
				_fill(frame, origin, along, out, span, low, high, holes, middle, base if floor_number == 0 else low, 0.9 if floor_number == 0 else 0.25)
		if is_gable:
			# What is over the low walls came down again as it was when they lifted the roof.
			skin.hand = plan.builder(block)
			var frame := _frame_gable(block, part, top)
			_fill(frame, origin, along, out, part, block.plate, top, holes, middle, block.plate, 0.15)


## Where one floor of the wall of [param block] ends and the next begins.
func _seam(block: HousePlan.Block, floor_number: int) -> float:
	return skin.bender.levels.x if block == plan.blocks[0] and skin.bender.levels.y > 0.0 and floor_number == 1 else HousePlan.floor_y(floor_number)


## What is between the timbers of [param frame], and those themselves: plaster, or boards over all of it.
func _fill(frame: Frame, origin: Vector3, along: Vector3, out: Vector3, span: Vector2, low: float, high: Callable, holes: Array[Rect2], also: Array, foot: float, splash: float) -> void:
	if skin.hand.fashion == "boards":
		skin.wall("outside/boards", origin, along, out, span, low, high, holes, also, 0.45, HouseSkin.ALL, 0.4)
		skin.clad("outside/boards", origin, along, out, span, foot, high, holes)
		_put_up(frame, "outside/timber", origin, along, out, PROUD + 0.03)
		return
	var marks := frame.marks()
	skin.wall("outside/limewash", origin, along, out, span, low, high, holes, also + marks[0], 0.45, HouseSkin.ALL, 0.0, _plaster(frame, span, foot, splash), marks[1])
	_put_up(frame, "outside/timber", origin, along, out, PROUD)


## Stones under the timber, deep enough for a slope.
func _build_footing(origin: Vector3, along: Vector3, out: Vector3, part: Vector2, openings: Array, block: HousePlan.Block, side: String, over: Callable) -> void:
	var cuts := [part.x - FOOT, part.y + FOOT]
	for opening: HousePlan.Opening in openings:
		if opening.kind == "door" and opening.middle > part.x and opening.middle < part.y:
			cuts.append_array([opening.middle - opening.wide / 2.0, opening.middle + opening.wide / 2.0])
	# None behind what was built against it: one goes through there.
	for other in plan.blocks:
		if other.parent == block and not other.joins and other.side == side:
			var there := other.rect
			for s: float in [there.position.x, there.end.x] if side in ["front", "back"] else [there.position.y, there.end.y]:
				if s > part.x + 0.1 and s < part.y - 0.1:
					cuts.append(s)
	cuts.sort()
	for i in cuts.size() - 1:
		var a: float = cuts[i]
		var b: float = cuts[i + 1]
		if _covered_to(block, side, (a + b) / 2.0) > 0.0:
			continue
		var is_door := openings.any(func(opening: HousePlan.Opening) -> bool: return opening.kind == "door" and absf(opening.middle - (a + b) / 2.0) < 0.05)
		var from := origin + out * FOOT
		var high := func(s: float) -> float: return HousePlan.PLINTH - 0.01 if is_door else over.call(s)
		skin.wall("outside/mortar", from, along, out, Vector2(a, b), -HousePlan.FOOTING, high, [], [], 0.6)
		var columns := HouseSkin.lines(a, b, 0.6)
		for j in columns.size() - 1:
			var one := columns[j]
			var two := columns[j + 1]
			skin.face("outside/mortar", PackedVector3Array([from + along * one + UP * high.call(one), from + along * two + UP * high.call(two), origin + along * two + UP * (high.call(two) + 0.05), origin + along * one + UP * (high.call(one) + 0.05)]),
					(UP + out * 0.6).normalized(), along, from)
		if not is_door:
			_lay_stones("outside/stone", from, along, out, Vector2(a, b), -0.35, func(s: float) -> float: return over.call(s) - 0.02, [], STONE * skin.hand.stone)
			# Flat ones over it, that keep the rain off the wall.
			var s := a - 0.02
			while s < b - 0.02:
				var wide := minf(skin.rng.randf_range(0.28, 0.6), b + 0.02 - s)
				if b - s - wide < 0.2:
					wide = b + 0.02 - s
				skin.lump("outside/stone", from + along * (s + wide / 2.0) + UP * (over.call(s + wide / 2.0) + 0.02 + _astray(0.012)) - out * (0.045 + _astray(0.012)), Basis(along, UP, along.cross(UP)) * Basis(Vector3.BACK, _astray(0.03)),
						Vector3(wide - 0.012, skin.rng.randf_range(0.09, 0.14), 0.22), 0.045, 0.01, HouseSkin.SEEN)
				s += wide
		for end: float in [a, b]:
			var looks := along * (-1.0 if end == a else 1.0)
			skin.wall("outside/mortar", origin + along * end, out, looks, Vector2(-0.1, FOOT), -HousePlan.FOOTING, func(_s: float) -> float: return high.call(end))


## The oak frame in the wall of one floor: sills, posts, rails and braces, over [param span] of its [param part], as [param hand] did it. Whoever built it set a post where one was needed, and took the
## wood that was there.
func _frame_outside(block: HousePlan.Block, side: String, origin: Vector3, along: Vector3, out: Vector3, span: Vector2, part: Vector2, floor_number: int, top: Callable, openings: Array, hand: HouseHand) -> Frame:
	var frame := Frame.new()
	var rng := skin.rng
	var is_end_of_lean := block.is_lean() and not (side in [block.ridge, HousePlan.OPPOSITE[block.ridge]])
	var eaves := block.plate - 0.12
	# Of a floor that was put on the old walls, and of those: each has its own beam between them.
	var is_put_on := block == plan.blocks[0] and block.floors > 1 and skin.bender.levels.y > 0.0
	var jetty := skin.bender.jetty if side == "front" and is_put_on else 0.0
	var is_corner := func(s: float) -> bool: return absf(s - (_flat(along).dot(block.outer().position) if s < part.x + 0.1 else _flat(along).dot(block.outer().end))) < 0.02
	var is_top := floor_number == block.floors - 1
	var low := HousePlan.floor_y(floor_number) - 0.02 if floor_number > 0 else hand.base + 0.03
	if is_put_on and floor_number > 0:
		low = skin.bender.levels.y + 0.02
	var high := HousePlan.floor_y(floor_number + 1) - 0.02 if not is_top else eaves
	if is_put_on and not is_top:
		high = skin.bender.levels.x - (0.24 if jetty > 0.0 else 0.06)
	var here := openings.filter(func(opening: HousePlan.Opening) -> bool:
		return opening.y > HousePlan.floor_y(floor_number) - 0.1 and opening.y < HousePlan.floor_y(floor_number) + HousePlan.STOREY - 0.2 and opening.middle > span.x and opening.middle < span.y)
	var posts: Array[Vector2] = [Vector2(span.x + 0.09, 0.26), Vector2(span.y - 0.09, 0.26)]
	for opening: HousePlan.Opening in here:
		for way: float in [-1.0, 1.0]:
			posts.append(Vector2(opening.middle + way * (opening.wide / 2.0 + 0.08), rng.randf_range(0.16, 0.2)))
	posts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var gaps: Array[Vector2] = []
	for i in posts.size() - 1:
		var a := posts[i]
		var b := posts[i + 1]
		if here.any(func(opening: HousePlan.Opening) -> bool: return absf(opening.middle - (a.x + b.x) / 2.0) < 0.05):
			if hand.fashion == "studs":
				# Under a window and over it they go on.
				gaps.append(Vector2(a.x, b.x))
			continue
		var parts := maxi(1, ceili((b.x - a.x) / hand.posts - 0.15))
		var before := a.x
		for j in range(1, parts + 1):
			var s := b.x if j == parts else lerpf(a.x, b.x, float(j) / parts) + _astray(ASTRAY) * hand.astray * (b.x - a.x) / parts
			if j < parts:
				posts.append(Vector2(s, rng.randf_range(0.14, 0.23)))
			gaps.append(Vector2(before, s))
			before = s
	for post in posts:
		var from := maxf(low, _covered_to(block, side, post.x))
		if here.any(func(opening: HousePlan.Opening) -> bool: return opening.kind == "door" and absf(absf(post.x - opening.middle) - opening.wide / 2.0) < 0.12):
			from = HousePlan.floor_y(floor_number) - 0.03
		# Up to a rail; or in the end of a lean-to, to its roof.
		var to: float = high if not is_end_of_lean else top.call(post.x) - 0.02
		if to - from < 0.3:
			continue
		var is_end := absf(post.x - span.x) < 0.1 or absf(post.x - span.y) < 0.1
		var is_ours: bool = is_end and (absf(post.x - part.x) < 0.1 or absf(post.x - part.y) < 0.1) and is_corner.call(part.x if post.x < (part.x + part.y) / 2.0 else part.y)
		frame.add(PackedVector2Array([Vector2(post.x, from), Vector2(post.x + (_astray(0.03) * hand.astray if not is_end else 0.0), to)]), post.y * hand.wide, 0.13, 0.0, is_ours)
		if is_ours:
			_add_corner(origin + along * post.x - out * 0.09, out, from - 0.03, to + 0.03, floor_number)
	if floor_number > 0:
		_rail(frame, block, side, span, skin.bender.levels.y + 0.07 if is_put_on else low, 0.34 if jetty > 0.0 else 0.27, 0.24 if jetty > 0.0 else 0.17, [], 0.02)
	else:
		_rail(frame, block, side, span, low + 0.09, 0.25 * hand.wide, 0.15, here, 0.02)
	if is_put_on and not is_top:
		# The plate on which the roof lay before.
		_rail(frame, block, side, span, high, 0.24, 0.15, [], 0.0)
		if jetty > 0.0:
			skin.hand = plan.builders(block, side, 1, span)[0][1]
			_build_jetty(origin, along, out, span, here)
			skin.hand = hand
	if is_top and not is_end_of_lean:
		_rail(frame, block, side, span, eaves, 0.2, 0.13, [], 0.0)
	for opening: HousePlan.Opening in here:
		for y: float in [opening.y + opening.high + 0.08] + ([opening.y - 0.08] if opening.kind == "window" else []):
			frame.add(PackedVector2Array([Vector2(opening.middle - opening.wide / 2.0 - rng.randf_range(0.1, 0.2), y), Vector2(opening.middle + opening.wide / 2.0 + rng.randf_range(0.1, 0.2), y)]), rng.randf_range(0.15, 0.19), 0.14, 0.012, false, 0.6)
	if hand.fashion == "boards":
		return frame
	for gap in gaps:
		var middle := (gap.x + gap.y) / 2.0
		if gap.y - gap.x < 0.45 or _covered_to(block, side, middle) > low + 0.3:
			continue
		var is_first := absf(gap.x - span.x) < 0.3
		var is_last := absf(gap.y - span.y) < 0.3
		var chance := rng.randf()
		var window := here.filter(func(opening: HousePlan.Opening) -> bool: return absf(opening.middle - middle) < 0.05)
		if not window.is_empty():
			# Short uprights under a window and over it.
			for one: Vector2 in [Vector2(low, window[0].y - 0.1), Vector2(window[0].y + window[0].high + 0.12, high)]:
				var count := maxi(1, roundi((gap.y - gap.x) / hand.posts))
				for i in range(1, count) if one.y - one.x > 0.25 and window[0].kind == "window" else []:
					var s := lerpf(gap.x, gap.y, float(i) / count)
					frame.add(PackedVector2Array([Vector2(s, one.x), Vector2(s, one.y)]), rng.randf_range(0.13, 0.17) * hand.wide, 0.13)
		elif gap.y - gap.x > 0.6 and chance < (hand.braces.x if is_first or is_last else hand.braces.y):
			# A brace, up to the post at the corner or down to its foot.
			var from := Vector2(gap.x, high - 0.15)
			var to := Vector2(gap.y, lerpf(low, high, rng.randf_range(0.08, 0.3)))
			if is_last or not is_first and rng.randf() < 0.5:
				from.x = gap.y
				to.x = gap.x
			if rng.randf() < 0.35:
				from.y = low + 0.2
				to.y = lerpf(high, low, rng.randf_range(0.08, 0.35))
			_add_brace(frame, from, to, rng.randf_range(0.15, 0.22) * hand.wide, -0.012)
		else:
			for share: float in hand.rails if not hand.rails.is_empty() else (PackedFloat32Array([rng.randf_range(0.4, 0.62)]) if chance < hand.rail else PackedFloat32Array()):
				if rng.randf() < 0.14 and not hand.rails.is_empty():
					continue
				var y := lerpf(low, high, share) + _astray(0.05) * hand.astray
				frame.add(PackedVector2Array([Vector2(gap.x, y), Vector2(gap.y, y + _astray(0.05) * hand.astray)]), rng.randf_range(0.12, 0.17) * hand.wide, 0.12, -0.01)
	return frame


## The gable over the plate: rafters under the thatch, a collar, and studs up to them.
func _frame_gable(block: HousePlan.Block, part: Vector2, top: Callable) -> Frame:
	var frame := Frame.new()
	if part.y - part.x < 2.0:
		return frame
	var rng := skin.rng
	var hand := skin.hand
	var eaves := block.plate - 0.12
	var middle := (part.x + part.y) / 2.0
	var rafters := PackedVector2Array()
	for j in 9:
		var s := lerpf(part.x + 0.05, part.y - 0.05, j / 8.0)
		rafters.append(Vector2(s, top.call(s) - 0.14))
	frame.add(rafters, 0.22 * hand.wide, 0.14)
	var ridge: float = top.call(middle)
	var collar := lerpf(eaves, ridge, rng.randf_range(0.42, 0.52))
	var half := (part.y - part.x) / 2.0 * (1.0 - (collar - eaves) / maxf(ridge - eaves, 0.1))
	frame.add(PackedVector2Array([Vector2(middle - half, collar + _astray(0.05)), Vector2(middle + half, collar + _astray(0.05))]), 0.19 * hand.wide, 0.13)
	for share: float in [-0.56, -0.2, 0.2, 0.56]:
		var s := middle + (share + _astray(0.07) * hand.astray) * (part.y - part.x) / 2.0
		frame.add(PackedVector2Array([Vector2(s, eaves), Vector2(s + _astray(0.04) * hand.astray, minf(collar, top.call(s) - 0.15))]), rng.randf_range(0.13, 0.19) * hand.wide)
	if rng.randf() < 0.5:
		frame.add(PackedVector2Array([Vector2(middle, collar), Vector2(middle, ridge - 0.15)]), 0.17 * hand.wide)
	else:
		for way: float in [-1.0, 1.0]:
			_add_brace(frame, Vector2(middle + way * half * 0.12, collar), Vector2(middle + way * half * 0.42, lerpf(collar, ridge, 0.5)), 0.14)
	return frame


## A post in a corner of the house, once for both of its sides.
func _add_corner(at: Vector3, out: Vector3, from: float, to: float, floor_number: int) -> void:
	var key := Vector3i((Vector3(at.x, 0.0, at.z) * 4.0).round()) + Vector3i(0, floor_number, 0)
	for x in range(-1, 2):
		for z in range(-1, 2):
			if _corners_done.has(key + Vector3i(x, 0, z)):
				return
	_corners_done[key] = true
	skin.timber("outside/timber", PackedVector3Array([Vector3(at.x, from, at.z), Vector3(at.x, to, at.z)]), 0.28 * minf(skin.hand.wide, 1.15), 0.28 * minf(skin.hand.wide, 1.15), out, 0.0, HouseSkin.SEEN, 0.35)


## What carries a floor that comes out over the front: the ends of its beams, and a bent bracket under some.
func _build_jetty(origin: Vector3, along: Vector3, out: Vector3, part: Vector2, openings: Array) -> void:
	var y := skin.bender.levels.x - 0.08
	var count := maxi(2, roundi((part.y - part.x) / 0.62))
	for i in count + 1:
		var s := lerpf(part.x + 0.1, part.y - 0.1, float(i) / count) + (_astray(0.07) if i > 0 and i < count else 0.0)
		var at := origin + along * s + UP * (y + _astray(0.01))
		skin.timber("outside/timber", PackedVector3Array([at - out * 0.12, at + out * (skin.bender.comes_out(s) + 0.02 + _astray(0.035))]), skin.rng.randf_range(0.13, 0.19), 0.17, UP, 0.0, HouseSkin.SEEN, 0.4)
	for share: float in [0.0, 0.36, 0.7, 1.0]:
		var s := lerpf(part.x + 0.09, part.y - 0.09, share)
		if openings.any(func(opening: HousePlan.Opening) -> bool: return absf(opening.middle - s) < opening.wide / 2.0 + 0.75 and share > 0.0 and share < 1.0) or plan.porch.has_area() and s > plan.porch.position.x - 0.2 and s < plan.porch.end.x + 0.2:
			continue
		var path := PackedVector3Array()
		for i in 5:
			var t := i / 4.0
			var jetty := skin.bender.comes_out(s)
			path.append(origin + along * s + UP * (y - 0.85 + 0.76 * t + 0.1 * sin(PI * t)) + out * (0.02 + (jetty - 0.02) * t - 0.07 * sin(PI * t)))
		skin.timber("outside/timber", path, 0.16, 0.15, along.cross(UP), 0.0, HouseSkin.SEEN, 0.3)


## A rail along a wall, but not over a door in it or behind what stands before it.
func _rail(frame: Frame, block: HousePlan.Block, side: String, part: Vector2, high: float, wide: float, deep: float, openings: Array, off: float) -> void:
	var cuts: Array[Vector2] = []
	for opening: HousePlan.Opening in openings:
		if opening.kind == "door":
			cuts.append(Vector2(opening.middle - opening.wide / 2.0, opening.middle + opening.wide / 2.0))
	for other in plan.blocks:
		if other.parent == block and not other.joins and other.side == side:
			var rect := other.outer()
			var span := Vector2(rect.position.x, rect.end.x) if side in ["front", "back"] else Vector2(rect.position.y, rect.end.y)
			if _covered_to(block, side, (span.x + span.y) / 2.0) > high:
				cuts.append(span)
	cuts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var s := part.x
	for one in cuts + [Vector2(part.y, part.y)] as Array[Vector2]:
		if one.x - s > 0.2:
			frame.add(PackedVector2Array([Vector2(s, high), Vector2(one.x, high)]), wide * skin.rng.randf_range(0.92, 1.1), deep, off, false, 0.5)
		s = maxf(s, one.y)


# -- Openings -------------------------------------------------------------------

func _build_opening(opening: HousePlan.Opening) -> void:
	# A way through an old wall came with what is behind it.
	var newer := opening.rooms[0] if opening.rooms[1] == null or opening.rooms[0] != null and opening.rooms[0].hand.years < opening.rooms[1].hand.years else opening.rooms[1]
	skin.hand = newer.hand
	var along := Vector3.RIGHT if opening.along == "x" else Vector3.BACK
	var out := Vector3.BACK if opening.along == "x" else Vector3.RIGHT
	var foot := (Vector3(0.0, 0.0, opening.at) if opening.along == "x" else Vector3(opening.at, 0.0, 0.0)) + along * opening.middle + UP * opening.y
	var half := opening.wide / 2.0
	var thick := opening.thick / 2.0
	# From the side of the lower x or z to that of the higher, in what is lit from inside and from outside.
	var layers := []
	if opening.kind == "window":
		layers = [[-thick, 0.0, "outside" if opening.rooms[0] == null else "inside"], [0.0, thick, "outside" if opening.rooms[1] == null else "inside"]]
	else:
		layers = [[-thick - 0.012, thick + 0.012, "inside"]]
	for layer: Array in layers:
		var a: Vector3 = out * layer[0]
		var b: Vector3 = out * layer[1]
		var name: String = layer[2] + "/timber"
		for way: float in [-1.0, 1.0]:
			skin.wall(name, foot + along * half * way, out, along * -way, Vector2(layer[0], layer[1]), 0.0, func(_s: float) -> float: return opening.high)
		skin.face(name, PackedVector3Array([foot - along * half + a, foot + along * half + a, foot + along * half + b, foot - along * half + b]), UP, along, foot)
		skin.face(name, PackedVector3Array([foot - along * half + a + UP * opening.high, foot + along * half + a + UP * opening.high, foot + along * half + b + UP * opening.high, foot - along * half + b + UP * opening.high]), Vector3.DOWN, along, foot)
	# An oak frame round it on the sides of the rooms; the outside has that from its wall.
	for i in 2:
		if opening.rooms[i] == null:
			continue
		var looks := out * (-1.0 if i == 0 else 1.0)
		skin.hand = newer.hand if opening.kind == "door" else opening.rooms[i].hand
		var at := foot + looks * (thick - 0.03)
		var is_door := opening.kind == "door"
		for way: float in [-1.0, 1.0]:
			skin.timber("inside/timber", PackedVector3Array([at + along * (half + 0.06) * way + UP * (0.0 if is_door else -0.12), at + along * (half + 0.06) * way + UP * (opening.high + 0.14)]), skin.rng.randf_range(0.14, 0.19), 0.15, looks, 0.0, HouseSkin.SEEN, 0.7)
		skin.timber("inside/timber", PackedVector3Array([at - along * (half + skin.rng.randf_range(0.14, 0.3)) + UP * (opening.high + 0.08) + looks * 0.012, at + along * (half + skin.rng.randf_range(0.14, 0.3)) + UP * (opening.high + 0.08) + looks * 0.012]),
				skin.rng.randf_range(0.17, 0.24), 0.17, looks, 0.0, HouseSkin.SEEN, 0.8)
		if not is_door:
			# A thick board as its sill.
			var sill := foot + looks * (thick - 0.03) - UP * 0.015
			skin.timber("inside/timber", PackedVector3Array([sill - along * (half + 0.17 + _astray(0.04)), sill + along * (half + 0.17 + _astray(0.04))]), 0.32, 0.075, UP, 0.0, HouseSkin.SEEN, 0.4)
	if opening.kind == "window":
		_build_window(opening, foot, along, out)
	else:
		_build_door(opening, foot, along, out)


func _build_window(opening: HousePlan.Opening, foot: Vector3, along: Vector3, out: Vector3) -> void:
	var half := opening.wide / 2.0
	var high := opening.high
	var outward := out * (-1.0 if opening.rooms[0] == null else 1.0)
	var lights := maxi(1, roundi(opening.wide / 0.6))
	# Bars throw no shadow: the map of the sun's shadows is too coarse for them, and would shut the whole window.
	for name: String in ["outside/timber/bars", "inside/timber/bars"]:
		var off := outward * (0.022 if name.begins_with("outside") else -0.022)
		var bar := func(a: Vector3, b: Vector3, wide: float) -> void:
			var way := (b - a).normalized()
			skin.box(name, foot + off + (a + b) / 2.0, Basis(way, way.cross(outward), outward), Vector3(a.distance_to(b), wide, 0.044), HouseSkin.SEEN)
		for y: float in [0.03, high - 0.03]:
			bar.call(-along * half + UP * y, along * half + UP * y, 0.07)
		for i in lights + 1:
			var s := lerpf(-half + 0.03, half - 0.03, float(i) / lights)
			bar.call(along * s, along * s + UP * high, 0.07 if i in [0, lights] else 0.045)
		var panes := skin.hand.panes
		for row in range(1, panes):
			var y := high * row / panes
			bar.call(-along * half + UP * y, along * half + UP * y, 0.02)
		for i in lights:
			var s := lerpf(-half + 0.03, half - 0.03, (i + 0.5) / lights)
			bar.call(along * s, along * s + UP * high, 0.018)
	var corners := PackedVector3Array([foot - along * half, foot + along * half, foot + along * half + UP * high, foot - along * half + UP * high])
	skin.face("glass/glass", corners, outward, along, foot, HouseSkin.SEEN)
	# One can't step into it from either side, and the camera stays in the room.
	for looks: Vector3 in [out, -out]:
		var before := looks * opening.thick / 2.0
		for three: Array in [[0, 1, 2], [0, 2, 3]]:
			var triangle := PackedVector3Array()
			for corner: int in three:
				triangle.append(skin.bend(corners[corner] + before))
			if (triangle[1] - triangle[0]).cross(triangle[2] - triangle[0]).dot(looks) > 0.0:
				triangle = PackedVector3Array([triangle[0], triangle[2], triangle[1]])
			panes.append_array(triangle)
	var room: HousePlan.Room = opening.rooms[0] if opening.rooms[0] != null else opening.rooms[1]
	if room.floor_number == 0 and room.use in ["living", "shop", "guests"]:
		_build_shutters(foot, along, outward, half, high)


## Open shutters of three boards, in the colour of the front door.
func _build_shutters(foot: Vector3, along: Vector3, outward: Vector3, half: float, high: float) -> void:
	var wide := minf(half, 0.6)
	for way: float in [-1.0, 1.0]:
		var middle := foot + along * way * (half + wide / 2.0 + 0.09) + outward * (HousePlan.WALL / 2.0 + 0.075) + UP * high / 2.0
		# It hangs from two hinges, and one of them has sunk.
		var hangs := Basis(along, UP, along.cross(UP)) * Basis(Vector3.BACK, _astray(0.022)) * Basis(UP, _astray(0.06))
		var side := signf(along.cross(UP).dot(outward))
		for i in 3:
			skin.box("outside/paint", middle + hangs * Vector3(wide * ((i + 0.5) / 3.0 - 0.5), _astray(0.012), _astray(0.005)), hangs, Vector3(wide / 3.0 - 0.008, high + 0.08 + _astray(0.025), 0.032), HouseSkin.SEEN, 0.0, 1)
		for y: float in [-0.32, 0.32]:
			skin.box("outside/paint", middle + hangs * Vector3(0.0, high * y + _astray(0.02), 0.027 * side), hangs * Basis(Vector3.BACK, _astray(0.03)), Vector3(wide - 0.05, 0.1, 0.026), HouseSkin.SEEN)


## Its leaf, shut, which turns round its hinge into the room.
func _build_door(opening: HousePlan.Opening, foot: Vector3, along: Vector3, out: Vector3) -> void:
	var leaf := HouseSkin.new(0)
	leaf.rng.seed = skin.rng.randi()
	leaf.bender = skin.bender
	leaf.hand = skin.hand
	var into := out * (-1.0 if opening.into == 0 else 1.0)
	var half := opening.wide / 2.0
	var hinge_way := 1.0 if opening.hinge_high else -1.0
	var is_outside := opening.is_outside()
	var name := "inside/paint" if is_outside else "inside/boards"
	var middle := foot + into * (opening.thick / 2.0 - LEAF / 2.0)
	var basis := Basis(along, UP, along.cross(UP))
	var wide := opening.wide - 0.02
	var widths := PackedFloat32Array()
	var all := 0.0
	for i in 5:
		widths.append(leaf.rng.randf_range(0.75, 1.3))
		all += widths[-1]
	var gone := -wide / 2.0
	for one in widths:
		var own := wide * one / all
		leaf.box(name, middle + along * (gone + own / 2.0) + UP * (opening.high / 2.0 + 0.004), basis, Vector3(own - 0.007, opening.high - 0.03, LEAF - 0.012 + leaf.rng.randf_range(-0.005, 0.005)), HouseSkin.SEEN, 0.0, 1)
		gone += own
	leaf.box(name, middle + UP * opening.high / 2.0, basis, Vector3(wide, opening.high - 0.012, LEAF * 0.5), HouseSkin.ALL, 0.5, 1)
	# Ledges on the side of the room, straps of iron on the hinges, and a ring to pull it by.
	for y: float in [0.28, opening.high / 2.0 - 0.05, opening.high - 0.3]:
		leaf.box(name, middle + into * (LEAF / 2.0 + 0.008) + UP * (y + leaf.rng.randf_range(-0.02, 0.02)), basis * Basis(Vector3.BACK, leaf.rng.randf_range(-0.012, 0.012)), Vector3(wide - 0.08, 0.16, 0.034), HouseSkin.SEEN)
	for y: float in [0.45, opening.high - 0.45]:
		leaf.box("inside/iron", middle - into * (LEAF / 2.0) + along * hinge_way * (wide * 0.5 - wide * 0.36) + UP * y, basis, Vector3(wide * 0.72, 0.055, 0.014), HouseSkin.SEEN)
	for side: float in [-1.0, 1.0]:
		var at := middle + into * side * (LEAF / 2.0 + (0.035 if side > 0.0 else 0.012)) - along * hinge_way * (half - 0.13) + UP * HANDLE
		leaf.box("inside/iron", at, basis, Vector3(0.09, 0.2, 0.012), HouseSkin.SEEN)
		var ring := PackedVector3Array()
		for i in 9:
			var turn := TAU * i / 8.0
			ring.append(at + into * side * 0.022 + along * sin(turn) * 0.055 + UP * (cos(turn) * 0.055 - 0.04))
		for i in 8:
			leaf.box("inside/iron", (ring[i] + ring[i + 1]) / 2.0, Basis((ring[i + 1] - ring[i]).normalized(), out, (ring[i + 1] - ring[i]).normalized().cross(out)), Vector3(0.048, 0.014, 0.014), HouseSkin.SEEN)
	_build_head(foot - into * (opening.thick / 2.0 - 0.045), along, -into, half, opening.high)
	var hinge := middle + into * LEAF / 2.0 + along * hinge_way * half
	# Which way round it turns when it opens: from where it is shut to where [into] points.
	var shut := -along * hinge_way
	var turns := deg_to_rad(opening.turns) * signf(shut.cross(into).y)
	# As it stands in the house.
	var along_there := skin.bend(foot + along * half) - skin.bend(foot - along * half)
	along_there = Vector3(along_there.x, 0.0, along_there.z).normalized()
	var into_there := along_there.cross(UP) * signf(along.cross(UP).dot(into))
	doors.append({"opening": opening, "at": Transform3D(Basis.IDENTITY, skin.bend(hinge)), "skin": leaf, "turns": turns, "is_outside": is_outside, "middle": skin.bend(foot), "size": Vector3(opening.wide, opening.high, LEAF), "along": along_there, "into": into_there})


## The head of a door, cut round: two pieces in the corners of its frame, on the side to which it does not open.
func _build_head(foot: Vector3, along: Vector3, looks: Vector3, half: float, high: float) -> void:
	for way: float in [-1.0, 1.0]:
		var wide := half * skin.rng.randf_range(0.74, 0.9)
		var deep := skin.rng.randf_range(0.17, 0.24)
		var corner := foot + along * way * half + UP * high
		var under := PackedVector3Array()
		for i in 7:
			var t := i / 6.0
			under.append(corner - along * way * wide * t - UP * deep * pow(1.0 - t, 2.2))
		var own := skin.piece()
		skin.face("inside/timber", PackedVector3Array([corner]) + under, looks, UP, foot, HouseSkin.SEEN, 0.0, PackedVector3Array(), own)
		for i in 6:
			var down := -(UP * wide + along * way * deep * 2.2 * (1.0 - (i + 0.5) / 6.0)).normalized()
			skin.face("inside/timber", PackedVector3Array([under[i], under[i + 1], under[i + 1] - looks * 0.09, under[i] - looks * 0.09]), down, along, foot, HouseSkin.SEEN, 0.15, PackedVector3Array(), own)


# -- Before the doors -----------------------------------------------------------

## Two steps up to a door that has no porch.
func _build_step(opening: HousePlan.Opening) -> void:
	skin.hand = (opening.rooms[0] if opening.rooms[0] != null else opening.rooms[1]).hand
	var along := Vector3.RIGHT if opening.along == "x" else Vector3.BACK
	var out := (Vector3.BACK if opening.along == "x" else Vector3.RIGHT) * (-1.0 if opening.rooms[0] == null else 1.0)
	var foot := (Vector3(0.0, 0.0, opening.at) if opening.along == "x" else Vector3(opening.at, 0.0, 0.0)) + along * opening.middle + out * HousePlan.WALL / 2.0
	for i in 2:
		var high := HousePlan.PLINTH * (2 - i) / 2.0 - 0.015
		var deep := 0.75 + 0.36 * i
		var wide := opening.wide + 0.5 + 0.35 * i
		_block_of(foot + out * deep / 2.0 + UP * (high - 0.4), along, Vector3(wide, 0.8, deep), "outside/mortar")
		# Two stones each, that never quite matched.
		var share := skin.rng.randf_range(0.38, 0.62)
		for one: Vector2 in [Vector2(0.0, share), Vector2(share, 1.0)]:
			skin.lump("outside/stone", foot + along * wide * ((one.x + one.y) / 2.0 - 0.5) + out * (deep + _astray(0.03)) / 2.0 + UP * (high - 0.15 + 0.004), Basis(along, UP, along.cross(UP)),
					Vector3(wide * (one.y - one.x) - 0.02, 0.3 + _astray(0.008), deep + _astray(0.03)), 0.06, 0.012, HouseSkin.SEEN)


func _build_porch() -> void:
	# It stands before the front, under what comes out over that.
	skin.bender.goes_out = false
	skin.hand = plan.porch_hand
	var ground := plan.porch
	# How far what is over it comes out there.
	var jetty := maxf(skin.bender.comes_out(ground.position.x), skin.bender.comes_out(ground.end.x))
	var y := HousePlan.PLINTH - 0.02
	var middle := ground.get_center()
	_block_of(Vector3(middle.x, y - 0.03, middle.y), Vector3.RIGHT, Vector3(ground.size.x, 0.06, ground.size.y), "outside/boards")
	skin.boards("outside/boards", ground, y + 0.006, Rect2(), false)
	for side: String in ["left", "right", "front"]:
		var how := _wall_of(ground.grow(-0.06), side)
		var out := -(how[2] as Vector3)
		var over := func(_s: float) -> float: return y - 0.05
		skin.wall("outside/mortar", how[0], how[1], out, how[3], -HousePlan.FOOTING, over)
		_lay_stones("outside/stone", how[0], how[1], out, how[3] + Vector2(-0.02, 0.02), -0.3, over)
	# A step before it, of two stones.
	var step := Vector3(plan.front_door.middle, HousePlan.PLINTH / 2.0 - 0.41, ground.end.y + 0.2)
	_block_of(step, Vector3.RIGHT, Vector3(1.8, 0.8, 0.5), "outside/mortar")
	for way: float in [-1.0, 1.0]:
		skin.lump("outside/stone", step + Vector3(way * 0.46, 0.25, _astray(0.03)), Basis(UP, _astray(0.04)), Vector3(0.92, 0.3, 0.54), 0.07, 0.014, HouseSkin.SEEN)
	var plate := HousePlan.PLINTH + PORCH_PLATE
	var posts := [Vector3(ground.position.x + 0.14, y, ground.end.y - 0.14), Vector3(ground.end.x - 0.14, y, ground.end.y - 0.14)]
	for post: Vector3 in posts:
		# On a stone, or its foot would rot.
		skin.lump("outside/stone", post + UP * 0.07, Basis(UP, _astray(0.5)), Vector3(0.36, 0.2, 0.36), 0.09, 0.014, HouseSkin.SEEN)
		skin.timber("outside/timber", PackedVector3Array([post + UP * 0.12, post + UP * (plate - y - 0.05)]), 0.21, 0.21, Vector3.BACK, 0.0, HouseSkin.SEEN, 1.5)
		_block_of(post + UP * (plate - y - 0.05) / 2.0, Vector3.RIGHT, Vector3(0.2, plate - y - 0.05, 0.2), "outside/timber")
		var way := signf(middle.x - post.x)
		# Braces to the beam over the front, and to the one at the side.
		for turn: Vector3 in [Vector3.RIGHT * way, Vector3.FORWARD]:
			var long := skin.rng.randf_range(0.85, 1.15)
			var path := PackedVector3Array()
			for i in 5:
				var t := i / 4.0
				path.append(post + UP * (plate - y - 0.75 * long + 0.62 * long * t + 0.12 * sin(PI * t)) + turn * (0.06 + 0.62 * long * t - 0.1 * sin(PI * t)))
			skin.timber("outside/timber", path, 0.13, 0.1, turn.cross(UP), 0.0, HouseSkin.SEEN, 0.4)
		skin.timber("outside/timber", PackedVector3Array([Vector3(post.x, plate, ground.position.y - 0.02), Vector3(post.x, plate, ground.end.y + 0.14)]), 0.19, 0.18, Vector3.UP)
		# A half post against the wall, and a low rail at the side with a board on it to lean on.
		skin.timber("outside/timber", PackedVector3Array([Vector3(post.x, y, ground.position.y + 0.07), Vector3(post.x, plate - 0.05, ground.position.y + 0.07)]), 0.18, 0.15, Vector3.BACK)
		var rail := (ground.position.y + ground.end.y) / 2.0
		var long := ground.size.y - 0.35
		for one: Array in [[0.85, 0.15, 0.06], [0.2, 0.09, 0.08]]:
			skin.timber("outside/timber", PackedVector3Array([Vector3(post.x, y + one[0], rail - long / 2.0), Vector3(post.x, y + one[0] + _astray(0.02), rail + long / 2.0)]), one[1], one[2], UP, 0.0, HouseSkin.SEEN, 1.4)
		for i in range(1, 9):
			_add_stick("outside/timber", Vector3(post.x, y + 0.2, ground.position.y + 0.17 + long * (i + _astray(0.14)) / 9.0), 0.64)
		skin.box("outside/timber", Vector3(post.x, y + 0.45, rail), Basis.IDENTITY, Vector3(0.1, 0.9, long), HouseSkin.SOLID)
	for z: float in [ground.end.y - 0.14, ground.position.y + 0.07]:
		skin.timber("outside/timber", PackedVector3Array([Vector3(ground.position.x - 0.12, plate + 0.02, z), Vector3(ground.end.x + 0.12, plate + 0.02, z)]), 0.19, 0.18, UP, 0.0, HouseSkin.SEEN, 1.3)
	var roof: HouseRoof = HouseRoof.over_porch(ground, plate + 0.08, PORCH_PITCH, skin.rng.randi(), 0.1 if jetty == 0.0 else 0.06 - jetty, skin.hand.age)
	roof.build(skin)
	# Its gable is open: a king post, and the rafters under the thatch.
	for z: float in [ground.end.y - 0.14, (ground.position.y + ground.end.y) / 2.0 + 0.1, ground.position.y + 0.07 + jetty]:
		var peak := roof.under(Vector2(middle.x, z)) - 0.05
		for way: float in [-1.0, 1.0]:
			skin.timber("outside/timber", PackedVector3Array([Vector3(middle.x + way * (ground.size.x / 2.0 + 0.1), roof.under(Vector2(middle.x + way * (ground.size.x / 2.0 + 0.1), z)) - 0.06, z), Vector3(middle.x, peak, z)]), 0.13, 0.13, Vector3.BACK)
		if z == ground.end.y - 0.14:
			skin.timber("outside/timber", PackedVector3Array([Vector3(middle.x, plate, z), Vector3(middle.x, peak, z)]), 0.15, 0.13, Vector3.BACK)
	skin.bender.goes_out = true
