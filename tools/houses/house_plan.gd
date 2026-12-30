extends RefCounted
## The plan of a house (#492; docs/design/houses.md): which rooms there are, where each lies, and where one goes in, up and through, worked out from the history of the
## house as data/towns/<town>.json has it. HouseShape builds the walls and the roofs round it.
##
## In metres, seen from above: x to the right for who stands before the front door, and z towards them; so the front door faces +Z. The middle of the first room is 0, 0,
## and the ground 0 high. The same history and seed give the same plan.
##
## [codeblock]
## var plan := HousePlan.of(house.history, 7)
## if not plan.problem.is_empty(): ...
## [/codeblock]

const HouseHand := preload("res://tools/houses/house_hand.gd")
## The sizes of a human house, in metres. The tallest elf is 2.44 high; the camera needs 0.3 on each side.
const DOOR := Vector2(1.15, 2.45)
const WALL := 0.3
const PARTITION := 0.16
## From one floor to the next, and what of that is boards; the beams come so far under those.
const STOREY := 3.3
const BOARDS := 0.15
const BEAM := 0.22
## The walls under a roof are so high, and the ceiling so high in the middle, over a floor upstairs and in a house without one.
const KNEE := 2.25
const COLLAR := 3.15
const LOW_KNEE := 2.7
const LOW_COLLAR := 3.6
## The floor lies so high above the ground, and the footing goes so deep under it.
const PLINTH := 0.36
const FOOTING := 1.0
const STAIR_WIDE := 1.3
const STEPS := 16
const TREAD := 0.25
const PASSAGE := 1.6
## Free floor before a door, a stair and a hearth.
const BEFORE := 1.0
## How deep a house is, and how long at least; a bay, a wing (wide, and how far it comes forward), and a lean-to (deep, how high its low wall is, and how steep).
const DEEP := 6.6
const LONG := 7.4
const BAY := 4.4
const WING := 5.2
const FORWARD := 1.2
const LEAN := 3.7
const LEAN_KNEE := 2.2
const LEAN_PITCH := 0.55
## Nobody measured it: how much more or less the front and the back of an addition come forward than they should, how far a window is from the middle of its piece of wall, and from the height of the
## others, and how much its size may differ, as a share. A door is up to so much wider and higher than DOOR.
const UNEVEN := 0.3
const WINDOW_ASIDE := 0.32
const WINDOW_UP := 0.13
const WINDOW_SIZE := 0.13
const DOOR_MORE := Vector2(0.1, 0.12)
## How much a roof rises in a metre, and how much more a wing's does beside the old one.
const PITCH := 1.04
const WING_OVER := 0.12
const PORCH := Vector2(3.2, 2.0)
## A chimney breast: wide and deep, and what of that is the fire's.
const BREAST := Vector2(2.1, 0.9)
const FIREPLACE := Vector3(1.3, 1.2, 0.62)
## Windows by the use of a room: how wide and high, and how many at most.
const WINDOWS := {
	"living": [Vector2(1.35, 1.15), 4], "bedroom": [Vector2(1.0, 1.05), 2], "guests": [Vector2(1.0, 1.05), 2], "work": [Vector2(1.1, 1.0), 2],
	"shop": [Vector2(1.6, 1.25), 3], "store": [Vector2(0.7, 0.7), 1], "animals": [Vector2(0.7, 0.6), 1], "passage": [Vector2(0.8, 0.95), 1],
}
## Its sill is so high, downstairs and upstairs.
const SILLS: Array[float] = [0.9, 0.8]
## What stands in a room by its use, along a wall (wide, deep) or, with "middle", free of them.
const FURNITURE := {
	"living": [{"for": "table", "size": Vector2(2.4, 1.0), "middle": true}, {"for": "dresser", "size": Vector2(1.6, 0.5)}, {"for": "bench", "size": Vector2(1.5, 0.45)}],
	"bedroom": [{"for": "chest", "size": Vector2(1.0, 0.5)}],
	"guests": [{"for": "bed", "size": Vector2(1.1, 2.1)}, {"for": "chest", "size": Vector2(1.0, 0.5)}],
	"work": [{"for": "workbench", "size": Vector2(2.0, 0.7)}, {"for": "shelves", "size": Vector2(1.4, 0.4)}],
	"shop": [{"for": "counter", "size": Vector2(2.0, 0.6), "middle": true}, {"for": "shelves", "size": Vector2(1.6, 0.4)}],
	"store": [{"for": "shelves", "size": Vector2(1.6, 0.4)}], "animals": [{"for": "manger", "size": Vector2(1.6, 0.5)}], "passage": [],
}
const BED := Vector2(1.1, 2.1)
const WIDE_BED := Vector2(1.7, 2.1)
## What it can build so far; the rest is for #494.
const KINDS: Array[String] = ["first_room", "bay", "wing", "lean_to", "upper_floor", "porch"]
## The way each side looks.
const WAYS: Dictionary[String, Vector2] = {"left": Vector2.LEFT, "right": Vector2.RIGHT, "front": Vector2.DOWN, "back": Vector2.UP}
const OPPOSITE: Dictionary[String, String] = {"left": "right", "right": "left", "front": "back", "back": "front"}


## A part of the house under a roof of its own.
class Block:
	var id := ""
	var kind := ""
	var rect := Rect2()  # Inside its walls.
	var floors := 1
	var side := ""  # Of its parent, for what was added.
	var parent: Block
	## The way its ridge goes, "x" or "z"; or, for a single slope, the side its low wall is on.
	var ridge := "x"
	## Where its roof begins over the inside of its low walls, and how much it rises in a metre.
	var plate := 0.0
	var pitch := PITCH
	var collar := 0.0
	## Whether its roof and its parent's are one; else it ends at the parent's wall.
	var joins := false

	func outer() -> Rect2:
		return rect.grow(WALL)

	## How high the slope of its roof is over a place, from the inside; without an end.
	func slope(at: Vector2) -> float:
		match ridge:
			"x": return plate + pitch * (rect.size.y / 2.0 - absf(at.y - rect.get_center().y))
			"z": return plate + pitch * (rect.size.x / 2.0 - absf(at.x - rect.get_center().x))
			"left": return plate + pitch * (at.x - rect.position.x)
			"right": return plate + pitch * (rect.end.x - at.x)
			"back": return plate + pitch * (at.y - rect.position.y)
		return plate + pitch * (rect.end.y - at.y)

	func is_lean() -> bool:
		return ridge.length() > 1


class Room:
	var id := ""
	var called := ""
	var use := ""
	var floor_number := 0
	var rect := Rect2()
	var y := 0.0
	var block: Block
	## Who built it, and when.
	var hand: HouseHand
	var sleeps := 0
	var hearth: Hearth
	## What is in the way in it: the stair, its well, the chimney.
	var taken: Array[Rect2] = []
	## What has to stay free: before the doors, the stair and the hearth.
	var free: Array[Rect2] = []
	## [{"for", "rect"}], where the furniture has its place.
	var furniture: Array[Dictionary] = []


## A door, a window, or a way through without a door, in a wall.
class Opening:
	var kind := ""  # "door", "window" or "way".
	var along := "x"  # The way its wall goes.
	var at := 0.0  # Where the middle of the wall is, across that.
	var middle := 0.0  # And of the opening, along it.
	var wide := 0.0
	var high := 0.0
	var y := 0.0  # Its foot.
	var thick := WALL
	## The room on the side of the lower x or z, and on the other; null outside.
	var rooms: Array[Room] = [null, null]
	## Of a door: into which of them it opens, and whether its hinge is at the higher end.
	var into := 0
	var hinge_high := false
	var turns := 90.0

	func is_outside() -> bool:
		return rooms[0] == null or rooms[1] == null

	func place(s: float, across := 0.0) -> Vector2:
		return Vector2(s, at + across) if along == "x" else Vector2(at + across, s)

	func rect() -> Rect2:
		var from := place(middle - wide / 2.0, -thick / 2.0)
		return Rect2(from, place(middle + wide / 2.0, thick / 2.0) - from)


class Hearth:
	var room: Room
	var side := "back"  # The wall it stands against.
	var rect := Rect2()
	var has_stack := true  # Or it draws through the wall into the one behind it.

	## The middle of the fire on the floor.
	func fire() -> Vector2:
		var ahead: Vector2 = WAYS[side] * -1.0
		return rect.get_center() + ahead * (absf(rect.size.dot(ahead)) / 2.0 - FIREPLACE.z * 0.55)


class Stair:
	var rect := Rect2()  # The flight, up to where the floor above begins.
	var up := 1.0  # It rises to +x, or with -1 to -x.
	var from: Room
	var to: Room


var blocks: Array[Block] = []
var rooms: Array[Room] = []
var openings: Array[Opening] = []
var hearths: Array[Hearth] = []
var stairs: Array[Stair] = []
## The floor of the porch, or nothing; who built it, and what one looks at from there, or ""; and its door.
var porch := Rect2()
var porch_hand: HouseHand
var view := ""
var front_door: Opening
## The corner at which the house sags since its roof was let down on the floor above ("front_left"), or "".
var sags := ""
## Of each step of its history, who built it.
var hands: Array[HouseHand] = []
## Why it can't be built, or "".
var problem := ""

var _steps: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _flips := false
## Before the way to the stair and to what is behind the first room.
var _approach := Vector2.ZERO


static func of(history: Array, seed_number := 0) -> RefCounted:
	var plan: RefCounted = load("res://tools/houses/house_plan.gd").new()
	plan._rng.seed = hash([seed_number, history.size()])
	plan._steps.assign(history.map(func(step: Dictionary) -> Dictionary: return step.duplicate(true)))
	plan.hands.assign(HouseHand.all_of(history, seed_number))
	for i in history.size():
		plan.sags = history[i].get("sags", plan.sags)
		if history[i].kind == "porch":
			plan.porch_hand = plan.hands[i]
			plan.view = history[i].get("view", "")
	plan._make()
	return plan


static func floor_y(number: int) -> float:
	return PLINTH + STOREY * number


func room(id: String) -> Room:
	for one in rooms:
		if one.id == id:
			return one
	return null


func openings_of(one: Room) -> Array[Opening]:
	return openings.filter(func(opening: Opening) -> bool: return one in opening.rooms)


## Who built the wall of [param block] on a floor at the place [param s] along its [param side], and how far that goes: [[from and to, whose]].
func builders(block: Block, side: String, floor_number: int, span: Vector2) -> Array[Array]:
	var found: Array[Array] = []
	var own := rooms.filter(func(one: Room) -> bool: return one.block == block and one.floor_number == floor_number and _is_outer(one, side))
	var is_x := side in ["front", "back"]
	own.sort_custom(func(a: Room, b: Room) -> bool: return a.rect.position.x < b.rect.position.x if is_x else a.rect.position.y < b.rect.position.y)
	for one: Room in own:
		var from := one.rect.position.x if is_x else one.rect.position.y
		if not found.is_empty() and found[-1][1] == one.hand:
			continue
		# In the middle of the wall between the two.
		var at := maxf(span.x, from - PARTITION / 2.0) if not found.is_empty() else span.x
		if at > span.y - 0.3:
			break
		if not found.is_empty():
			found[-1][0].y = at
		if not found.is_empty() and found[-1][0].y - found[-1][0].x < 0.3:
			found[-1] = [Vector2(found[-1][0].x, span.y), one.hand]
		else:
			found.append([Vector2(at, span.y), one.hand])
	return found


## Who built [param block] first: its lowest floor.
func builder(block: Block) -> HouseHand:
	for one in rooms:
		if one.block == block and one.floor_number == 0:
			return one.hand
	return hands[0]


## The room that [param at] is in, from the plinth up; null outside.
func room_at(at: Vector3) -> Room:
	for one in rooms:
		if at.y > one.y - 0.5 and at.y < one.y + STOREY - 0.5 and one.rect.grow(PARTITION / 2.0).has_point(Vector2(at.x, at.z)):
			return one
	return null


## How high the ceiling is over a place in [param one], from the ground.
func ceiling(one: Room, at: Vector2) -> float:
	if one.floor_number < one.block.floors - 1:
		return one.y + STOREY - BOARDS
	if one.block.is_lean():
		return one.block.slope(at)
	var high := one.block.slope(at)
	for other in blocks:
		if joined(other, one.block):
			high = _smooth_max(high, other.slope(at) if _reaches(other, at) else -INF, 0.12)
	return minf(high, one.block.collar)


static func joined(a: Block, b: Block) -> bool:
	return a != b and (a.joins and a.parent == b or b.joins and b.parent == a)


static func _smooth_max(a: float, b: float, over: float) -> float:
	if b == -INF:
		return a
	var near := maxf(over - absf(a - b), 0.0) / over
	return maxf(a, b) + near * near * over * 0.25


## Whether the roof of [param block] goes on over [param at]: over itself, and up to the ridge of what it joins.
func _reaches(block: Block, at: Vector2) -> bool:
	return over(block).has_point(at)


## The ground under the roof of [param block], from the inside of its walls: with that up to the ridge of what it joins, or to the middle of the wall that it ends at.
func over(block: Block) -> Rect2:
	var rect := block.rect
	for other in blocks:
		if other.parent == block and other.joins and other.ridge != block.ridge and other.side in (["left", "right"] if block.ridge == "x" else ["front", "back"]):
			rect = rect.expand(other.rect.get_center() if other.ridge == "z" else other.rect.get_center())
			rect = Rect2(rect.position.x, block.rect.position.y, rect.size.x, block.rect.size.y) if block.ridge == "x" else Rect2(block.rect.position.x, rect.position.y, block.rect.size.x, rect.size.y)
	if block.parent != null:
		var way: Vector2 = -WAYS[block.side]
		var gap := WALL * 0.5
		if block.joins and (block.ridge == "z") == (block.side in ["front", "back"]):
			gap = WALL + block.parent.rect.size.y / 2.0 if block.ridge == "z" else WALL + block.parent.rect.size.x / 2.0
		rect = rect.merge(Rect2(rect.position + way * gap, rect.size))
	return rect


# -- What there is --------------------------------------------------------------

func _make() -> void:
	if _steps.is_empty() or _steps[0].kind != "first_room":
		problem = "a house begins with a first_room"
		return
	for step in _steps:
		if step.kind not in KINDS:
			problem = "it can't build a %s yet (#494)" % step.kind
		elif step.get("stair", {}).get("kind", "inside") != "inside":
			problem = "it can only build a stair inside so far (#494)"
		elif step.has("unfinished"):
			problem = "it can't leave a %s unfinished yet (#494)" % step.kind
		elif step.kind in ["bay", "wing", "lean_to", "first_room"]:
			for number in 2:
				if step.rooms.filter(func(one: Dictionary) -> bool: return int(one.floor) == number).size() > 1:
					problem = "a %s has one room on a floor so far (#494)" % step.kind
		if not problem.is_empty():
			return
	var through := _steps.filter(func(step: Dictionary) -> bool: return step.has("through") and step.get("side", "") in ["left", "right"])
	_flips = through[0].side == "left" if not through.is_empty() else _rng.randf() < 0.5
	if _flips:
		for step in _steps:
			if step.get("side", "") in ["left", "right"]:
				step.side = OPPOSITE[step.side]
	_lay_first()
	for step in _steps.slice(1):
		if not problem.is_empty():
			return
		match step.kind:
			"bay": _add_bay(step)
			"wing", "lean_to": _add_beside(step)
	if not problem.is_empty():
		return
	_raise_roofs()
	_open_ways()
	if not problem.is_empty():
		return
	_add_windows()
	_place_furniture()
	_put_in_place()


func _step(kind: String, with: Callable = func(_step: Dictionary) -> bool: return true) -> Dictionary:
	for step in _steps:
		if step.kind == kind and with.call(step):
			return step
	return {}


## The first room, long enough for what stands along its back: the hearth, the way to what is behind it, and the stair; and the rooms over it.
func _lay_first() -> void:
	var data: Dictionary = _steps[0].rooms[0]
	var up := _step("upper_floor")
	var behind := not _step("wing", _is_at.bind("back")).is_empty() or not _step("lean_to", _is_at.bind("back")).is_empty()
	var x := 0.0
	var breast := Rect2()
	if data.get("hearth", false):
		x = 0.85 + 0.3 * _rng.randf()
		breast = Rect2(x, 0.0, BREAST.x, BREAST.y)
		x += BREAST.x + 0.05
	_approach = Vector2(x, x)
	if behind or not up.is_empty():
		_approach.y = x + PASSAGE
		x = _approach.y
	var flight := Rect2()
	if not up.is_empty():
		flight = Rect2(x, 0.0, (STEPS - 1) * TREAD, STAIR_WIDE)
		x = flight.end.x + PASSAGE
	else:
		x += 1.5
	var block := Block.new()
	block.id = data.id
	block.kind = "first_room"
	block.rect = Rect2(0.0, 0.0, maxf(x, LONG), DEEP)
	block.floors = 1 if up.is_empty() else 2
	blocks.append(block)
	var first := _add_room(data, block, block.rect)
	if breast.has_area():
		_add_hearth(first, "back", breast)
	if up.is_empty():
		return
	if up.get("against", data.id) != data.id:
		problem = "an upper_floor goes over the first room so far (#494)"
		return
	var passages: Array = up.rooms.filter(func(one: Dictionary) -> bool: return one.use == "passage")
	var others: Array = up.rooms.filter(func(one: Dictionary) -> bool: return one.use != "passage")
	var landing_data: Dictionary = passages[0] if not passages.is_empty() else {"id": "landing", "name": "the landing", "floor": 1, "use": "passage"}
	var split := maxf(_approach.y - 0.45, 0.0) if not others.is_empty() else 0.0
	var deep := STAIR_WIDE + PASSAGE if others.size() > 1 else DEEP
	var landing := _add_room(landing_data, block, Rect2(split, 0.0, block.rect.end.x - split, deep) if split > 0.0 else block.rect)
	if not others.is_empty():
		_add_room(others[0], block, Rect2(0.0, 0.0, split - PARTITION, DEEP))
	var each := (landing.rect.size.x + PARTITION) / maxf(others.size() - 1, 1.0) - PARTITION
	if others.size() > 1 and each < 2.4:
		problem = "%d rooms upstairs do not fit (#494)" % others.size()
	for i in range(1, others.size()):
		_add_room(others[i], block, Rect2(split + (each + PARTITION) * (i - 1), deep + PARTITION, each, DEEP - deep - PARTITION))
	var stair := Stair.new()
	stair.rect = flight
	stair.from = first
	stair.to = landing
	stairs.append(stair)
	first.taken.append(flight)
	first.free.append(Rect2(_approach.x, 0.0, PASSAGE, STAIR_WIDE + BEFORE))
	landing.taken.append(flight)
	landing.free.append(Rect2(flight.end.x, 0.0, PASSAGE, STAIR_WIDE))
	if breast.has_area():
		# It goes on up through the room over it.
		var over_it := _room_over(breast)
		if over_it != null:
			over_it.taken.append(Rect2(breast.position.x + 0.25, 0.0, breast.size.x - 0.5, 0.65))


func _is_at(step: Dictionary, side: String) -> bool:
	return step.get("side", "") == side


func _room_over(rect: Rect2) -> Room:
	for one in rooms:
		if one.floor_number == 1 and one.rect.has_point(rect.get_center()):
			return one
	return null


func _add_room(data: Dictionary, block: Block, rect: Rect2) -> Room:
	var one := Room.new()
	one.id = data.id
	one.called = data.name
	one.use = data.use
	one.floor_number = int(data.floor)
	one.y = floor_y(one.floor_number)
	one.rect = rect
	one.block = block
	one.sleeps = data.get("sleeps", []).size()
	for i in _steps.size():
		if _steps[i].rooms.any(func(other: Dictionary) -> bool: return other.id == one.id) or one.hand == null and _steps[i].kind == "upper_floor":
			one.hand = hands[i]
	rooms.append(one)
	return one


func _add_hearth(one: Room, side: String, rect: Rect2) -> void:
	var hearth := Hearth.new()
	hearth.room = one
	hearth.side = side
	hearth.rect = rect
	hearths.append(hearth)
	one.hearth = hearth
	one.taken.append(rect)
	one.free.append(Rect2(rect.position + -WAYS[side] * rect.size.y, rect.size))


## The house made longer: the same ridge goes on.
func _add_bay(step: Dictionary) -> void:
	var older := room(step.against)
	if older == null or step.side not in ["left", "right"] or older.block.floors > 1 or older.block.is_lean():
		problem = "a bay goes on at the left or the right of a room under one roof (#494)"
		return
	var block := older.block
	var at_end := absf(older.rect.end.x - block.rect.end.x) < 0.01 if step.side == "right" else absf(older.rect.position.x - block.rect.position.x) < 0.01
	if not at_end:
		problem = "there is no end of the house at the %s of %s" % [step.side, older.id]
		return
	var x := block.rect.end.x + PARTITION if step.side == "right" else block.rect.position.x - PARTITION - BAY
	var one := _add_room(step.rooms[0], block, Rect2(x, block.rect.position.y, BAY, block.rect.size.y))
	block.rect = block.rect.merge(one.rect)
	if step.rooms[0].get("hearth", false):
		var end := one.rect.end.x - BREAST.y if step.side == "right" else one.rect.position.x
		_add_hearth(one, step.side, Rect2(end, one.rect.get_center().y - BREAST.x / 2.0, BREAST.y, BREAST.x))


## A wing or a lean-to, at a side of an older one.
func _add_beside(step: Dictionary) -> void:
	var older := room(step.against)
	if older == null or older.block.is_lean():
		problem = "nothing can be built against %s so far (#494)" % step.against
		return
	var block := Block.new()
	block.id = step.rooms[0].id
	block.kind = step.kind
	block.side = step.side
	block.parent = older.block
	block.floors = 1 + step.rooms.map(func(one: Dictionary) -> int: return int(one.floor)).max()
	var ground: Array = step.rooms.filter(func(one: Dictionary) -> bool: return int(one.floor) == 0)
	if ground.is_empty() or step.rooms.size() < block.floors:
		problem = "%s hangs in the air (#494)" % block.id
		return
	var base := older.block.rect
	var along_x: bool = step.side in ["front", "back"]
	var is_gable := along_x == (older.block.ridge == "z")
	block.joins = step.kind == "wing" and block.floors == older.block.floors
	if step.kind == "lean_to":
		block.ridge = step.side
		block.pitch = LEAN_PITCH
	elif block.joins and is_gable:
		block.ridge = "z" if older.block.ridge == "x" else "x"
	else:
		block.ridge = "z" if along_x else "x"
	var deep: float = LEAN if step.kind == "lean_to" else WING if not along_x else DEEP - 0.6
	if along_x:
		var from := older.rect.position.x
		var long := WING
		if step.side == "back":
			if step.kind == "lean_to":
				long = clampf(_approach.y + 1.5 - from, 4.4, older.rect.size.x)
			else:
				from = clampf((_approach.x + _approach.y) / 2.0 - WING / 2.0, older.rect.position.x, older.rect.end.x - WING)
		else:
			from = older.rect.end.x - WING
		block.rect = Rect2(from, base.position.y - WALL - deep if step.side == "back" else base.end.y + WALL, long, deep)
	else:
		var z := Vector2(base.position.y + 0.15 + UNEVEN * _rng.randf(), base.end.y + FORWARD + UNEVEN * _rng.randf_range(-1.0, 1.0)) if step.kind == "wing" else Vector2(base.position.y + 0.3, base.end.y - 0.5)
		block.rect = Rect2(base.end.x + WALL if step.side == "right" else base.position.x - WALL - deep, z.x, deep, z.y - z.x)
	for other in blocks:
		if other.outer().grow(-0.05).intersects(block.rect):
			problem = "%s and %s would stand in the same place" % [block.id, other.id]
			return
	blocks.append(block)
	for data: Dictionary in step.rooms:
		var one := _add_room(data, block, block.rect)
		if data.get("hearth", false):
			_add_hearth_beside(one)


## Against the wall that it shares with the old house, behind the hearth there if there is one; or at its far end.
func _add_hearth_beside(one: Room) -> void:
	var block := one.block
	for other in hearths:
		if other.room.block == block.parent and other.room.floor_number == one.floor_number and other.side == block.side and block.side in ["front", "back"]:
			var x := other.rect.get_center().x
			if x - BREAST.x / 2.0 > one.rect.position.x and x + BREAST.x / 2.0 < one.rect.end.x:
				_add_hearth(one, OPPOSITE[block.side], Rect2(x - BREAST.x / 2.0, one.rect.end.y - BREAST.y if block.side == "back" else one.rect.position.y, BREAST.x, BREAST.y))
				hearths[-1].has_stack = false
				return
	var side := block.side
	if block.is_lean():
		side = "right" if block.side in ["front", "back"] else "back"
	var middle := one.rect.get_center()
	match side:
		"left": _add_hearth(one, side, Rect2(one.rect.position.x, middle.y - BREAST.x / 2.0, BREAST.y, BREAST.x))
		"right": _add_hearth(one, side, Rect2(one.rect.end.x - BREAST.y, middle.y - BREAST.x / 2.0, BREAST.y, BREAST.x))
		"back": _add_hearth(one, side, Rect2(middle.x - BREAST.x / 2.0, one.rect.position.y, BREAST.x, BREAST.y))
		"front": _add_hearth(one, side, Rect2(middle.x - BREAST.x / 2.0, one.rect.end.y - BREAST.y, BREAST.x, BREAST.y))


# -- Roofs ----------------------------------------------------------------------

func _raise_roofs() -> void:
	for block in blocks:
		var top := floor_y(block.floors - 1)
		if block.is_lean():
			block.plate = top + LEAN_KNEE
			block.collar = INF
			continue
		block.plate = top + (KNEE if block.floors > 1 else LOW_KNEE)
		block.collar = top + (COLLAR if block.floors > 1 else LOW_COLLAR)
	for block in blocks:
		if block.is_lean() and block.parent.floors == 1 and (block.parent.ridge == "x") == (block.side in ["front", "back"]):
			# The walls of the old house have to be as high as what leans on them.
			block.parent.plate = maxf(block.parent.plate, block.plate + LEAN_PITCH * (LEAN + WALL) + 0.25)
			block.parent.collar = maxf(block.parent.collar, block.parent.plate + 0.5)
	for block in blocks:
		if block.joins:
			block.plate = block.parent.plate
			block.collar = block.parent.collar
			var half := (block.rect.size.x if block.ridge == "z" else block.rect.size.y) / 2.0
			var old := (block.parent.rect.size.y if block.parent.ridge == "x" else block.parent.rect.size.x) / 2.0 * block.parent.pitch
			var is_gable := block.ridge != block.parent.ridge and block.side in (["left", "right"] if block.parent.ridge == "x" else ["front", "back"])
			# A hand higher than the old one, or it would not close where that runs into it; and lower where it runs into the old one.
			block.pitch = (old + WING_OVER) / half if is_gable else minf(PITCH, (old - 0.35) / half)


# -- Ways -----------------------------------------------------------------------

func _open_ways() -> void:
	# What comes in at the front first, so that the rest goes round it.
	_open_front()
	for step in _steps:
		if step.kind == "first_room" or step.rooms.is_empty():
			continue
		if step.kind == "upper_floor":
			var landing := stairs[0].to
			for one in rooms:
				if one.floor_number == 1 and one.block == landing.block and one != landing and problem.is_empty():
					_open_between(landing, one)
			continue
		for data: Dictionary in step.rooms:
			var one := room(data.id)
			var older := room(step.against)
			if one.floor_number != older.floor_number:
				older = room(step.get("through", ""))
			if older == null or older.floor_number != one.floor_number:
				problem = "there is no way into %s" % one.id
				return
			_open_between(older, one)
			if not problem.is_empty():
				return
			if step.kind == "lean_to" and one.use in ["work", "store", "animals"]:
				_open_back(one)


func _open_front() -> void:
	var first := rooms[0]
	var has_porch := not _step("porch").is_empty()
	if has_porch and _step("porch").get("side", "front") != "front":
		problem = "a porch stands at the front so far (#494)"
		return
	var ideal := (_approach.x + _approach.y) / 2.0 if _approach.y > _approach.x else first.rect.size.x * 0.6
	var spans := _spans(first, "front")
	var best := NAN
	var need := 1.6 if has_porch else DOOR.x / 2.0 + 0.45
	for span in spans:
		if span.y - span.x >= 2.0 * need:
			var x := clampf(ideal, span.x + need, span.y - need)
			if is_nan(best) or absf(x - ideal) < absf(best - ideal):
				best = x
	if is_nan(best):
		problem = "there is no place for a front door"
		return
	front_door = _add_opening("door", first, null, "front", best, DOOR)
	if has_porch:
		porch = Rect2(best - PORCH.x * 0.58, first.rect.end.y + WALL, PORCH.x, PORCH.y)


## A door to the garden at an end of a lean-to, where its ceiling is high.
func _open_back(one: Room) -> void:
	var lean := one.block
	var near := lean.rect.position + lean.rect.size / 2.0 - WAYS[lean.side] * (LEAN / 2.0 - DOOR.x / 2.0 - 0.3)
	for side: String in ["left", "right"] if lean.side in ["front", "back"] else ["back", "front"]:
		var middle := near.y if side in ["left", "right"] else near.x
		for span in _spans(one, side):
			if middle - DOOR.x / 2.0 >= span.x and middle + DOOR.x / 2.0 <= span.y:
				_add_opening("door", one, null, side, middle, DOOR)
				return


func _open_between(older: Room, newer: Room) -> void:
	for side: String in WAYS:
		var way: Vector2 = WAYS[side]
		var beyond := Rect2(older.rect.position + way * (WALL + 0.05), older.rect.size)
		if not beyond.intersects(newer.rect) or Rect2(older.rect.position - way * 0.2, older.rect.size).grow(0.1).encloses(newer.rect):
			continue
		var is_x := side in ["front", "back"]
		var gap := absf((_edge(newer.rect, OPPOSITE[side]) - _edge(older.rect, side)))
		if gap > WALL + 0.01:
			continue
		var best := NAN
		for a in _spans(older, side, newer):
			for b in _spans(newer, OPPOSITE[side], older):
				var span := Vector2(maxf(a.x, b.x), minf(a.y, b.y))
				if span.y - span.x < DOOR.x + 0.1:
					continue
				var here := clampf(_hub(older, is_x), span.x + DOOR.x / 2.0 + 0.05, span.y - DOOR.x / 2.0 - 0.05)
				if is_nan(best) or absf(here - _hub(older, is_x)) < absf(best - _hub(older, is_x)):
					best = here
		if is_nan(best):
			continue
		_add_opening("door", older, newer, side, best, DOOR, gap)
		return
	problem = "there is no place for a door between %s and %s" % [older.id, newer.id]


## Where one comes from in a room: the way before the stair, or along the well, but clear of the door at its end; that is where the doors are looked for.
func _hub(one: Room, is_x: bool) -> float:
	if not stairs.is_empty() and stairs[0].to == one:
		return stairs[0].rect.position.x + 1.2 if is_x else STAIR_WIDE + PASSAGE / 2.0
	if one == rooms[0]:
		return (_approach.x + _approach.y) / 2.0 if is_x else STAIR_WIDE + BEFORE
	return one.rect.get_center().x if is_x else one.rect.get_center().y


static func _edge(rect: Rect2, side: String) -> float:
	match side:
		"left": return rect.position.x
		"right": return rect.end.x
		"back": return rect.position.y
	return rect.end.y


## The parts of a wall of a room, from and to, where nothing stands: no chimney, no stair, no other opening, and no other room behind it but [param behind]. With [param over_stair] what is
## over the well of a stair counts too.
func _spans(one: Room, side: String, behind: Room = null, over_stair := false) -> Array[Vector2]:
	var is_x := side in ["front", "back"]
	var edge := _edge(one.rect, side)
	var way: Vector2 = WAYS[side]
	var spans: Array[Vector2] = [Vector2(one.rect.position.x, one.rect.end.x) if is_x else Vector2(one.rect.position.y, one.rect.end.y)]
	var out: Array[Vector2] = []
	for rect in one.taken:
		if over_stair and stairs.any(func(stair: Stair) -> bool: return stair.to == one and stair.rect == rect):
			continue
		# So much before the wall has to be free.
		if absf(edge - (_edge(rect, side))) < BEFORE * 0.7:
			out.append(Vector2(rect.position.x, rect.end.x) if is_x else Vector2(rect.position.y, rect.end.y))
	for opening in openings_of(one):
		if (opening.along == "x") == is_x and absf(opening.at - edge) < WALL and absf(opening.y - one.y) < STOREY * 0.6:
			var more := 0.3 if opening.kind == "door" else 0.45
			out.append(Vector2(opening.middle - opening.wide / 2.0 - more, opening.middle + opening.wide / 2.0 + more))
	for other in blocks:
		if other == one.block or behind != null and other == behind.block:
			continue
		var rect := other.outer()
		if rect.intersects(Rect2(one.rect.position + way * (WALL + 0.1), one.rect.size)) and _covers(other, one, side):
			out.append(Vector2(rect.position.x, rect.end.x) if is_x else Vector2(rect.position.y, rect.end.y))
	for other in rooms:
		if other != one and other != behind and other.block == one.block and other.floor_number == one.floor_number and other.rect.intersects(Rect2(one.rect.position + way * (WALL + 0.05), one.rect.size)):
			var span := Vector2(other.rect.position.x, other.rect.end.x) if is_x else Vector2(other.rect.position.y, other.rect.end.y)
			if absf(_edge(other.rect, OPPOSITE[side]) - edge) < WALL + 0.02:
				out.append(span)
	if behind != null:
		spans = [Vector2(maxf(spans[0].x, behind.rect.position.x if is_x else behind.rect.position.y), minf(spans[0].y, behind.rect.end.x if is_x else behind.rect.end.y))]
	for less in out:
		var left: Array[Vector2] = []
		for span in spans:
			if less.y <= span.x or less.x >= span.y:
				left.append(span)
				continue
			if less.x > span.x:
				left.append(Vector2(span.x, less.x))
			if less.y < span.y:
				left.append(Vector2(less.y, span.y))
		spans = left
	return spans


## Whether [param other] stands before the wall of [param one], as high as that room is.
func _covers(other: Block, one: Room, side: String) -> bool:
	if other.floors > one.floor_number:
		return true
	# A roof that leans on the wall under a window.
	var at := one.rect.get_center() + WAYS[side] * (one.rect.size * 0.5 + Vector2.ONE * WALL)
	return other.slope(Vector2(at.x if side in ["left", "right"] else other.rect.get_center().x, at.y if side in ["front", "back"] else other.rect.get_center().y)) + 0.7 > one.y + SILLS[1]


func _add_opening(kind: String, one: Room, other: Room, side: String, middle: float, size: Vector2, thick := WALL) -> Opening:
	var opening := Opening.new()
	opening.kind = kind
	if kind == "door":
		size += DOOR_MORE * Vector2(_rng.randf(), _rng.randf())
	opening.along = "x" if side in ["front", "back"] else "z"
	var is_low := side in ["right", "front"]
	opening.at = _edge(one.rect, side) + (thick / 2.0 if is_low else -thick / 2.0)
	opening.middle = middle
	opening.wide = size.x
	opening.high = size.y
	opening.y = one.y
	opening.thick = thick
	opening.rooms.assign([one, other] if is_low else [other, one])
	openings.append(opening)
	if kind != "door":
		return opening
	# Out of the passages, and into the house from outside.
	var into := one if other == null else other
	opening.into = opening.rooms.find(into)
	var wall := Vector2(into.rect.position.x, into.rect.end.x) if opening.along == "x" else Vector2(into.rect.position.y, into.rect.end.y)
	var low := middle - size.x / 2.0 - wall.x
	var high := wall.y - middle - size.x / 2.0
	opening.hinge_high = high < low
	# Against the wall beside it if there is one, or round against its own.
	opening.turns = 86.0 if minf(low, high) < 0.5 else 105.0
	var side_of_into := side if other == null else OPPOSITE[side] as String
	for rect in into.taken:
		if absf(_edge(rect, side_of_into) - _edge(into.rect, side_of_into)) < 0.1:
			var from := rect.position.x if opening.along == "x" else rect.position.y
			var to := rect.end.x if opening.along == "x" else rect.end.y
			if from >= middle and from - middle < 1.4:
				opening.hinge_high = false
			elif to <= middle and middle - to < 1.4:
				opening.hinge_high = true
	for free_in in [one, other]:
		if free_in == null:
			continue
		var from: String = side if free_in == one else OPPOSITE[side]
		var way: Vector2 = -WAYS[from]
		var edge := _edge(free_in.rect, from)
		var foot := opening.place(middle - size.x / 2.0)
		var deep := size.x if free_in == into else BEFORE
		var before := Rect2(foot, Vector2.ZERO)
		if opening.along == "x":
			before = Rect2(foot.x, minf(edge, edge + way.y * deep), size.x, deep)
		else:
			before = Rect2(minf(edge, edge + way.x * deep), foot.y, deep, size.x)
		free_in.free.append(before)
	return opening


# -- Windows and furniture ------------------------------------------------------

func _add_windows() -> void:
	for one in rooms:
		var kind: Array = WINDOWS[one.use]
		var size: Vector2 = kind[0] * one.hand.window
		var left: int = kind[1]
		for side: String in ["front", "right", "left", "back"]:
			for span in _spans(one, side, null, true):
				var long := span.y - span.x
				if left <= 0 or long < size.x + 0.5 or not _is_outer(one, side):
					continue
				var count := 2 if long > 2.0 * size.x + 2.6 and left > 1 and one.use in ["living", "shop", "work"] else 1
				for i in count:
					var own := (size * Vector2(1.0 + WINDOW_SIZE * _rng.randf_range(-1.0, 1.0), 1.0 + WINDOW_SIZE * 0.7 * _rng.randf_range(-1.0, 1.0))).snappedf(0.01)
					var sill := one.y + SILLS[one.floor_number] + WINDOW_UP * _rng.randf_range(-0.8, 1.0)
					var top := sill + own.y + 0.2
					var room_for := maxf(long / count / 2.0 - own.x / 2.0 - 0.25, 0.0)
					var middle := span.x + long * (i + 0.5) / count + minf(room_for, WINDOW_ASIDE) * _rng.randf_range(-1.0, 1.0)
					var at := one.rect.get_center()
					at = Vector2(middle, _edge(one.rect, side)) if side in ["front", "back"] else Vector2(_edge(one.rect, side), middle)
					if ceiling(one, at) < top:
						continue
					var window := _add_opening("window", one, null, side, middle, own)
					window.y = sill
					left -= 1


func _is_outer(one: Room, side: String) -> bool:
	return absf(_edge(one.rect, side) - _edge(one.block.rect, side)) < 0.01


## Finds each room's furniture a place where it is in nobody's way: beds with their head to a wall, the rest along one.
func _place_furniture() -> void:
	for one in rooms:
		var wanted: Array = []
		for i in one.sleeps:
			# A pair shares one, with room for a child.
			if one.sleeps >= 2 and one.use == "bedroom" and i == 0:
				wanted.append({"for": "bed", "size": WIDE_BED})
			elif i > 1 or one.sleeps == 1:
				wanted.append({"for": "bed", "size": BED})
		wanted.append_array(FURNITURE[one.use])
		for thing: Dictionary in wanted:
			var place := _middle_place(one, thing.size) if thing.get("middle", false) else _wall_place(one, thing.size)
			if place.has_area():
				one.furniture.append({"for": thing.for, "rect": place})


func _wall_place(one: Room, size: Vector2) -> Rect2:
	for corner in [true, false]:
		for side: String in ["left", "right", "front", "back"]:
			var is_x := side in ["front", "back"]
			var wall := one.rect.size.x if is_x else one.rect.size.y
			var steps := 1 if corner else int((wall - size.x) / 0.2)
			for i in range(0, steps + 1):
				var s: float = (wall - size.x) * i / maxi(steps, 1)
				var rect := Rect2(one.rect.position + (Vector2(s, 0.0) if is_x else Vector2(0.0, s)), size if is_x else Vector2(size.y, size.x))
				if side == "right":
					rect.position.x = one.rect.end.x - rect.size.x
				elif side == "front":
					rect.position.y = one.rect.end.y - rect.size.y
				if _is_free(one, rect) and (size.y < 1.0 or not _has_window(one, rect.grow(-0.1), side)):
					return rect
	return Rect2()


func _middle_place(one: Room, size: Vector2) -> Rect2:
	var best := Rect2()
	var far := INF
	var ideal := one.rect.get_center() + Vector2(-one.rect.size.x * 0.22, one.rect.size.y * 0.14)
	for turned in [false, true]:
		var own := Vector2(size.y, size.x) if turned else size
		var x := one.rect.position.x + 0.7
		while x + own.x < one.rect.end.x - 0.7:
			var z := one.rect.position.y + 0.7
			while z + own.y < one.rect.end.y - 0.7:
				var rect := Rect2(x, z, own.x, own.y)
				if _is_free(one, rect.grow(0.25)) and rect.get_center().distance_to(ideal) < far:
					best = rect
					far = rect.get_center().distance_to(ideal)
				z += 0.2
			x += 0.2
	return best


func _has_window(one: Room, rect: Rect2, side: String) -> bool:
	return openings_of(one).any(func(opening: Opening) -> bool: return opening.kind == "window" and opening.rect().intersects(Rect2(rect.position + WAYS[side] * WALL * 1.5, rect.size)))


func _is_free(one: Room, rect: Rect2) -> bool:
	var inner := rect.grow(-0.01)
	return not (one.taken + one.free).any(func(other: Rect2) -> bool: return other.intersects(inner)) \
			and not one.furniture.any(func(other: Dictionary) -> bool: return other.rect.grow(0.05).intersects(inner))


# -- In its place ----------------------------------------------------------------

## Has the middle of the first room be 0, 0, and turns left and right round when the house is the other way.
func _put_in_place() -> void:
	var middle := rooms[0].rect.get_center()
	var move := func(rect: Rect2) -> Rect2:
		var there := Rect2(rect.position - middle, rect.size)
		return Rect2(-there.end.x, there.position.y, there.size.x, there.size.y) if _flips else there
	for block in blocks:
		block.rect = move.call(block.rect)
		if _flips:
			block.side = OPPOSITE[block.side] if block.side in ["left", "right"] else block.side
			block.ridge = OPPOSITE[block.ridge] if block.ridge in ["left", "right"] else block.ridge
	for one in rooms:
		one.rect = move.call(one.rect)
		one.taken.assign(one.taken.map(move))
		one.free.assign(one.free.map(move))
		for thing in one.furniture:
			thing.rect = move.call(thing.rect)
	for hearth in hearths:
		hearth.rect = move.call(hearth.rect)
		if _flips and hearth.side in ["left", "right"]:
			hearth.side = OPPOSITE[hearth.side]
	for stair in stairs:
		stair.rect = move.call(stair.rect)
		stair.up = -1.0 if _flips else 1.0
	if porch.has_area():
		porch = move.call(porch)
	for opening in openings:
		if opening.along == "x":
			opening.middle -= middle.x
			opening.at -= middle.y
			if _flips:
				opening.middle = -opening.middle
				opening.hinge_high = not opening.hinge_high
		else:
			opening.middle -= middle.y
			opening.at -= middle.x
			if _flips:
				opening.at = -opening.at
				opening.rooms.reverse()
				opening.into = 1 - opening.into


## What there is in words, a line for each room.
func describe() -> String:
	var lines := PackedStringArray()
	for one in rooms:
		var ways := openings_of(one)
		lines.append("%s (%s): floor %d, %.1f x %.1f m, %d doors, %d windows%s; %s" % [one.id, one.use, one.floor_number, one.rect.size.x, one.rect.size.y,
				ways.filter(func(way: Opening) -> bool: return way.kind == "door").size(), ways.filter(func(way: Opening) -> bool: return way.kind == "window").size(),
				", a hearth" if one.hearth != null else "", ", ".join(one.furniture.map(func(thing: Dictionary) -> String: return thing.for))])
	return "\n".join(lines)
