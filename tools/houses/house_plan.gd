extends RefCounted
## The plan of a house (#492; docs/design/houses.md): which rooms there are, where each lies, and where one goes in, up and through, worked out from the history of the
## house as data/towns/<town>.json has it. HouseShape builds the walls and the roofs round it.
##
## In metres, seen from above: x to the right for who stands before the front door, and z towards them; so the front door faces +Z. The middle of the first room is 0, 0,
## and the ground 0 high. The same history and seed give the same plan.
##
## [codeblock]
## var plan := HousePlan.of(house.history, 7, {"kitchen": {"long": 9.0}})
## if not plan.problem.is_empty(): ...
## [/codeblock]

const HouseHand := preload("res://tools/houses/house_hand.gd")
const HouseStuff := preload("res://tools/houses/house_stuff.gd")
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
## Beside a stair at least so much of the room is left to walk past it.
const BESIDE := 1.2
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
## And so much higher where it leads into a newer part: its floor is up to so much higher or lower there, and the tallest elf comes through all the same.
const UNEVEN_FLOORS := 0.16
## How much a roof rises in a metre, and how much more a wing's does beside the old one.
const PITCH := 1.04
const WING_OVER := 0.12
const PORCH := Vector2(3.2, 2.0)
## A chimney breast: wide and deep, and what of that is the fire's.
const BREAST := Vector2(2.1, 0.9)
const FIREPLACE := Vector3(1.3, 1.2, 0.62)
## The kinds of hearths, by how wide and high the opening of each is (HouseHearths builds them); and of what a stair is: what is under it, its rail and its steps (HouseStairs). The first of each is the
## usual one.
const HEARTHS: Dictionary[String, Vector2] = {
	"beam": Vector2(1.3, 1.2), "plastered": Vector2(1.25, 1.15), "hood": Vector2(1.45, 1.25), "clay": Vector2(1.0, 0.95), "inglenook": Vector2(1.56, 1.5), "arch": Vector2(1.3, 1.22),
	"dressed": Vector2(1.15, 1.1), "blocks": Vector2(1.4, 1.2), "slabs": Vector2(1.2, 1.15), "skep": Vector2(1.1, 1.1), "cobbles": Vector2(1.1, 1.1),
	"stove": Vector2(1.1, 1.1), "copper": Vector2(1.2, 1.1),
}
## Those with a smooth front. Their fires burn deeper in: light along such a wall would show every grain of it.
const SMOOTH: Array[String] = ["plastered", "clay", "inglenook", "arch", "dressed", "slabs", "skep"]
## Chimneys that don't go up through the roof: that of a hearth on the back of another one, into which it draws, and the pipe of a stove (#570).
const NO_STACK: Array[String] = ["shared", "pipe"]
const STAIR_SIDES: Array[String] = ["boards", "plaster", "panels", "stones"]
const RAILS: Array[String] = ["sticks", "turned", "sawn", "bars", "rope"]
const STAIR_STEPS: Array[String] = ["boards", "solid", "stone", "painted"]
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
const KINDS: Array[String] = ["first_room", "bay", "wing", "lean_to", "shed", "gate_room", "upper_floor", "roof_room", "turret", "cellar", "porch", "gallery", "change"]
## The stairs: how many steps, how deep each is and how wide the stair. One to a room under the roof is steeper, or its top would not be where one can stand; and what the records call a ladder has
## treads that one walks up. Only a house that says so has one that one climbs (LADDER).
const STAIRS := {"inside": [STEPS, TREAD, STAIR_WIDE], "roof": [13, 0.225, 1.2], "ladder": [10, 0.2, 1.12]}
## A ladder that one climbs (#585), for who says "climbs" of the room it goes up to: how wide and how long the hole is that it comes up through, in which the tallest fits with the camera behind them; how
## much floor is free before its foot and beyond its top; and how high it has to be over the floor there, and over where one gets on below.
const CLIMBS := "climbs"
const LADDER_HOLE := Vector2(0.9, 1.0)
const LADDER_FREE := Vector2(0.8, 0.9)
const LADDER_HIGH := Vector2(2.2, 2.0)
## So much more floor than that is better before its foot, and in a round room: metres.
const LADDER_BEHIND := Vector2(1.0, 1.6)
## The ladder itself, as Ladder has it: how far it leans, how wide it is, how far apart its rungs are, how far it goes on over the floor and how thick its poles are; and that of a house for smaller people
## (HouseStairs puts it in its place). Its top is so far before the edge of the floor.
const LADDER := {"lean": 0.5, "width": 0.5, "gap": 0.26, "above": 0.9, "thick": 0.034}
const SMALL_LADDER := {"lean": 0.25, "width": 0.42, "gap": 0.17, "above": 0.5, "thick": 0.027}
const LADDER_OFF := 0.06
## How much longer that hole is on the plan of a round house, where things are nearer to each other along the wall (HouseBend).
const LADDER_ROUND := 1.15
## How far the hole over a steep one goes on before its foot: there the head of the tallest is higher than the beams.
const WELL_BEFORE := 0.55
const LANDING := 1.35
const LANDING_WIDE := 1.25
## A room under the roof: how high the old walls stand over its floor, and its own low walls, which are farther in; and how high it has to be where one comes up.
const ROOF_LOW := -0.1
const ROOF_KNEE := 1.0
const HEADROOM := 2.62
## A steep one along the end wall of a house comes up right under the ridge, and one turns there to where the room is. So much free floor does before its foot and beyond its last step, and so high has the
## roof to be over the corners of that: in the middle of it, where the tallest has their head, that is some 0.4 more.
## The hole over it has to begin at least so far before its foot, or the tallest hits their head on the edge of the floor above while they step up.
const TURN := Vector4(0.85, 0.7, 2.2, 0.1)
## A window in the slope of a roof: how wide it is, how high its head is over the floor, and how far out of the low wall it stands.
const DORMER := Vector2(1.05, 2.15)
const DORMER_OUT := 0.55
const DORMER_IN := 1.3
## Deep: a shed, a room over a gate; a turret; the room that one can close at both ends before the front door; and how far a gallery comes out.
const SHED := 4.4
const GATE := 4.0
const TURRET := 3.0
const TURRET_KNEE := 2.25
const TURRET_PITCH := 1.35
const PORCH_ROOM := Vector2(3.3, 2.5)
const GALLERY := 1.5
## A door for wheels, cows or barrels.
const WIDE_DOOR := Vector2(2.3, 2.6)
## A hatch to talk to the bees through, and how high its foot is; and where a shop sells from.
const HATCH := Vector3(0.55, 0.5, 1.35)
const COUNTER := Vector3(2.1, 1.3, 1.0)
## The upper half of a door for people twice as tall, which opens as that of a cupboard does (#500).
const CUPBOARD := Vector3(2.1, 2.0, 0.42)
## How far a roof hangs over the low walls, over its ends, and how far the underside of the thatch is over the slope of the rooms.
const EAVES := 0.55
const VERGE := 0.38
const CLEAR := 0.2
## How round a hull is: 2 is a bow, and more has a flatter bottom.
const HULL := 2.5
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
	## Whether its walls are as high as the parent's too, so that those of the parent end where it stands; else they go on behind it and over it.
	var flush := false
	## Its lowest floor: 1 over a gate.
	var low := 0
	## How high its low walls stand over its highest floor, NAN when that is as usual, and how far its roof hangs over them.
	var knee := NAN
	var eaves := NAN
	## Whether its highest rooms are under the roof, between walls of their own.
	var is_attic := false
	## Whether a floor was put on it, and in which step of the history.
	var raised := false
	var raised_by := 999
	## How much of each end of its ridge its roof slopes back over: 0 is a gable, 1 a hip down to the low walls. Of a single slope, its two sides.
	var hips := Vector2.ZERO
	## Which ends of its ridge are round, and whether all of it is.
	var rounds := [false, false]
	var is_round := false
	## The part on whose roof it stands.
	var host: Block
	## Whether its roof is round, as the bottom of a boat is.
	var is_hull := false
	## Only its posts and beams are there.
	var is_bare := false
	## How thick its walls are; and of a house that was drawn (#504): where its floors are, when not at floor_y(), how much farther its roof goes on at each end of its ridge, into that of the next,
	## and how old that looks, when not as its walls.
	var thick := WALL
	var levels := PackedFloat32Array()
	var goes_on := Vector2.ZERO
	var roof_age := NAN

	func outer() -> Rect2:
		return rect.grow(thick)

	## Where a floor of it is.
	func level(number: int) -> float:
		return levels[number] if number >= 0 and number < levels.size() else PLINTH + STOREY * number

	## How many of its floors have the outer walls round them.
	func walled() -> int:
		return floors - 1 if is_attic else floors

	func is_along_x() -> bool:
		return ridge in ["x", "front", "back"]

	## How high the slope of its roof is over a place, from the inside; without an end, but where it slopes back over one.
	func slope(at: Vector2) -> float:
		var high := _slope(at)
		if hips == Vector2.ZERO:
			return high
		var s := at.x if is_along_x() else at.y
		var from := rect.position.x if is_along_x() else rect.position.y
		var to := rect.end.x if is_along_x() else rect.end.y
		var rise := pitch * (rect.size.y if is_along_x() else rect.size.x) / (1.0 if is_lean() else 2.0)
		var steep := 1.0 if is_lean() else pitch
		for i in 2:
			if hips[i] > 0.0:
				high = minf(high, plate + rise * (1.0 - hips[i]) + steep * (s - from if i == 0 else to - s))
		return high

	func _slope(at: Vector2) -> float:
		if is_hull:
			var half := (rect.size.y if ridge == "x" else rect.size.x) / 2.0
			var aside := absf(at.y - rect.get_center().y if ridge == "x" else at.x - rect.get_center().x) / half
			return plate + pitch * half * (1.0 - pow(minf(aside, 1.13), HULL))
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
	## Those of them that a chimney goes up behind which comes from a room under it, where _go_on_up() has none (#541).
	var breasts: Array[Rect2] = []
	## What has to stay free: before the doors, the stair and the hearth.
	var free: Array[Rect2] = []
	## [{"for", "rect"}], where the furniture has its place.
	var furniture: Array[Dictionary] = []
	## Without walls or a roof: it isn't finished.
	var is_bare := false
	## How high it is, from its floor to the one above it; and whether its ceiling is plastered flat, without a beam or a post in sight.
	var high := STOREY
	var is_flat := false
	var middle := Vector2.INF  # Where one stands in it, if a drawing says so.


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
	## Of a door: to the side of which of them it opens, the outside too when a hearth stands right before it in the room, and whether its hinge is at the higher end.
	var into := 0
	var hinge_high := false
	var turns := 90.0
	## "wide" for a door of two leaves, "hatch" or "counter" for such a window, "dormer" for one in the slope of a roof; and what colour a door has that isn't the house's.
	var look := ""
	var paint := ""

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
	var is_sham := false  # Or there is nothing but a chimney on the roof.
	var goes_on := false  # Its breast goes on up to the hearth over it.
	var style := ""  # Of its chimney: a key of HouseShape.STACKS.
	var kind := "beam"  # A key of HEARTHS.

	## How wide, high and deep its opening is.
	func opening() -> Vector3:
		return Vector3(minf(HEARTHS[kind].x, maxf(rect.size.x, rect.size.y) - 0.5), HEARTHS[kind].y, FIREPLACE.z if kind not in SMOOTH else 0.77)

	## The middle of the fire on the floor.
	func fire() -> Vector2:
		var ahead: Vector2 = WAYS[side] * -1.0
		return rect.get_center() + ahead * (absf(rect.size.dot(ahead)) / 2.0 - fire_in())

	## How far in the fire burns.
	func fire_in() -> float:
		return FIREPLACE.z * 0.55 if kind not in SMOOTH else 0.48


class Stair:
	var rect := Rect2()  # The flight, up to where the floor above begins.
	var well := Rect2()  # What is open over it in that floor.
	var top := Rect2()  # Where one stands beyond its last step.
	var way := Vector2.RIGHT  # In which it rises.
	var open := Vector2.DOWN  # And the side of it that is open to the room.
	var is_free := false  # Or both are.
	var is_turned := false  # Whether it stands with its high end in the room and one turns at its top (TURN).
	var kind := "inside"  # A key of STAIRS, or CLIMBS.
	var side_of := "boards"  # One of STAIR_SIDES, of RAILS and of STAIR_STEPS.
	var rail := "sticks"
	var steps_of := "boards"
	var from: Room
	var to: Room
	var high := STOREY  # From floor to floor.

	## Whether one climbs it. Its [member rect] is then the floor it stands over, and it leans on the edge at the far end of [member well].
	func is_ladder() -> bool:
		return kind == CLIMBS

	func steps() -> int:
		return STAIRS[kind][0]

	func tread() -> float:
		return STAIRS[kind][1]


## A stair along the outside of a wall, up to a landing before a door.
class Outside:
	var room: Room
	var side := ""
	var rect := Rect2()  # The flight.
	var landing := Rect2()
	var way := Vector2.UP  # In which it rises.
	var door: Opening
	var hand: HouseHand


class Porch:
	var rect := Rect2()  # Its floor.
	var is_along := false  # Of the whole front.
	var is_grand := false  # On four pillars, under a gable of its own.
	var door: Opening
	var hand: HouseHand
	var view := ""


## A floor on posts along the outside of a room upstairs.
class Gallery:
	## The flight outside that it goes on from, if there is one.
	var flight: Outside
	var rect := Rect2()
	var side := ""
	var room: Room
	var door: Opening
	var hand: HouseHand
	var view := ""


var blocks: Array[Block] = []
var rooms: Array[Room] = []
var openings: Array[Opening] = []
var hearths: Array[Hearth] = []
var stairs: Array[Stair] = []
var outside_stairs: Array[Outside] = []
var porches: Array[Porch] = []
var galleries: Array[Gallery] = []
var front_door: Opening
## Doors that were boarded up: [{"room", "side", "middle", "hand"}].
var boarded: Array[Dictionary] = []
## Where a roof comes too low over a door, it is lifted there: [{"block", "at", "out", "wide", "high"}].
var lifts: Array[Dictionary] = []
## The corner at which the house sags since its roof was let down on the floor above ("front_left"), or "".
var sags := ""
## Of each step of its history, who built it.
var hands: Array[HouseHand] = []
## Whether it was drawn by hand (HouseDrawn), and not laid out from its history.
var is_drawn := false
## Of a house that was drawn: where it turns a little from there on, [{"is_x", "way", "at", "turns"}] (HouseBend).
var turns: Array[Dictionary] = []
## Why it can't be built, or "".
var problem := ""

## What the history doesn't say, of the part that a room by its id is in ([method how]).
## A door and a stair are so wide here: "doors" of the house times as wide as elsewhere.
var _wider := 1.0
var _door := DOOR
var _stair_wide := STAIR_WIDE
var built := {}

var _steps: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _flips := false
## The step that put a floor on the first room, with its stair inside, which that room is laid out for; or {}. And the ids of the rooms with a hearth.
var _up := {}
var _with_hearth := PackedStringArray()
## Before the way to the stair and to what is behind the first room.
var _approach := Vector2.ZERO


## The plan of a house with that [param history]. [param how_built] says of a room by its id what the history doesn't (docs/design/houses.md, "How large, and in what way"), and [param builds_with] what
## the land gives (TownRecords).
static func of(history: Array, seed_number := 0, how_built := {}, builds_with := {}) -> RefCounted:
	var plan: RefCounted = load("res://tools/houses/house_plan.gd").new()
	plan.built = how_built
	plan._wider = plan.how("house", "doors", 1.0)
	plan._door = DOOR * Vector2(plan._wider, 1.0)
	plan._stair_wide = STAIR_WIDE * plan._wider
	plan._rng.seed = hash([seed_number, history.size()])
	plan._steps.assign(history.map(func(step: Dictionary) -> Dictionary: return step.duplicate(true)))
	plan._split_floors()
	history = plan._steps
	plan.hands.assign(HouseHand.all_of(history, seed_number, builds_with))
	for i in history.size():
		plan.sags = history[i].get("sags", plan.sags)
		if history[i].get("rooms", []).any(func(one: Dictionary) -> bool: return plan.how(one.id, "overgrown", false)):
			plan.hands[i].roof = "turf"
		for one: Dictionary in history[i].get("rooms", []):
			plan.hands[i].keep(plan.how_all(one.id, "kept", -1.0), plan.how_all(one.id, "kept_inside", plan.how_all(one.id, "kept", -1.0)))
			plan.hands[i].inner = plan.how(one.id, "inner", plan.hands[i].inner)
			plan.hands[i].lime = plan.how_all(one.id, "lime", plan.hands[i].lime)
			plan.hands[i].base = plan.how(one.id, "base", plan.hands[i].base)
			plan.hands[i].wide *= float(plan.how("house", "timbers", 1.0))
			if plan.how_all(one.id, "smoked", false):
				plan.hands[i].wash = 1.0
			if plan.how_all(one.id, "limed", false) and plan.hands[i].walls == "clay":
				# As they have it in towns where nobody is ashamed of lime.
				plan.hands[i].walls = "daub"
				plan.hands[i].wash = 0.0
		if not history[i].get("rooms", []).is_empty():
			plan.hands[i].colour(plan.how_all(history[i].rooms[0].id, "ochre", 0.5))
	plan._make()
	return plan


## The plan of the same house from before a stair in it was moved, or became a ladder, of which "stair_was" says where that was; or null.
static func before(history: Array, seed_number := 0, how_built := {}, builds_with := {}) -> RefCounted:
	var then := how_built.duplicate(true)
	var is_moved := false
	for one: Dictionary in then.values():
		if one.has("stair_was"):
			one.stair_at = one.stair_was
			one.erase("stair_up")
			one.erase(CLIMBS)
			is_moved = true
	return of(history, seed_number, then, builds_with) if is_moved else null


## Rooms on two floors that came in one go are laid out as a floor, and then one under the roof on that.
func _split_floors() -> void:
	for i in range(_steps.size() - 1, 0, -1):
		var step := _steps[i]
		if step.kind != "roof_room":
			continue
		var lowest: int = step.rooms.map(func(one: Dictionary) -> int: return int(one.floor)).min()
		var higher: Array = step.rooms.filter(func(one: Dictionary) -> bool: return int(one.floor) > lowest)
		if higher.is_empty():
			continue
		var above := step.duplicate(true)
		step.kind = "upper_floor"
		step.rooms = step.rooms.filter(func(one: Dictionary) -> bool: return int(one.floor) == lowest)
		# The one that the stair comes up in lies over what that goes up from.
		above.rooms = higher.filter(func(one: Dictionary) -> bool: return how(one.id, "at_end", false) == false) + higher.filter(func(one: Dictionary) -> bool: return how(one.id, "at_end", false) == true)
		above.against = step.rooms[0].id
		above.stair = {"kind": step.stair.kind, "from": step.rooms[0].id}
		above.stair_to = higher[0].id
		_steps.insert(i + 1, above)


## The sides on which the bank that it was dug into stands against it up to its roof (#579).
func banked() -> Array[String]:
	return Array(how("house", "banked", []), TYPE_STRING, "", null)


## What is said of the room [param id] about [param what], or [param usual].
func how(id: String, what: String, usual: Variant) -> Variant:
	return built.get(id, {}).get(what, usual)


## The same of what the whole house can have: of a room, or else as the "house" has it.
func how_all(id: String, what: String, usual: Variant) -> Variant:
	return how(id, what, how("house", what, usual))


## The one of [param kinds] that the room [param id] has for its [param what]: the first, when nothing says so.
func _one_of(what: String, id: String, kinds: Array) -> String:
	var kind: String = how_all(id, what, kinds[0])
	if kind in kinds:
		return kind
	problem = "%s can't have the %s \"%s\": there is %s" % [id, what, kind, ", ".join(kinds)]
	return kinds[0]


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
	var own: Array[Room] = []
	# A floor that doesn't go so far has no room there: then who built what is under it built that wall too (#505).
	for number in range(floor_number, block.low - 1, -1):
		own = rooms.filter(func(one: Room) -> bool: return one.block == block and one.floor_number == number and _is_outer(one, side))
		if not own.is_empty():
			break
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
		if one.block == block and one.floor_number == block.low:
			return one.hand
	return hands[0]


## The room that [param at] is in, from the plinth up; null outside.
func room_at(at: Vector3) -> Room:
	for one in rooms:
		if at.y > one.y - 0.5 and at.y < one.y + one.high - 0.5 and one.rect.grow(PARTITION / 2.0).has_point(Vector2(at.x, at.z)):
			return one
	return null


## How high the ceiling is over a place in [param one], from the ground.
func ceiling(one: Room, at: Vector2) -> float:
	if one.floor_number < one.block.floors - 1 or one.is_flat:
		return one.y + one.high - BOARDS
	var high := one.block.slope(at) + lift(one.block, at)
	if is_in_dormer(one, at):
		return maxf(high, one.y + DORMER.y + 0.02)
	if one.block.is_lean() and not one.block.joins and not blocks.any(func(other: Block) -> bool: return joined(other, one.block)):
		return high
	for other in blocks:
		if joined(other, one.block):
			high = _smooth_max(high, other.slope(at) if _reaches(other, at) else -INF, 0.12)
	return minf(high, one.block.collar)


## Whether a place in [param one] is under the roof of a window in the slope.
func is_in_dormer(one: Room, at: Vector2) -> bool:
	for opening in openings:
		if opening.look == "dormer" and one in opening.rooms and absf((at.x if opening.along == "x" else at.y) - opening.middle) < opening.wide / 2.0 + 0.01 \
				and absf((at.y if opening.along == "x" else at.x) - opening.at) < DORMER_OUT / 2.0 + DORMER_IN:
			return true
	return false


## How much the roof of [param block] is lifted over a door at a place.
func lift(block: Block, at: Vector2) -> float:
	var high := 0.0
	for one in lifts:
		if one.block == block:
			var off: Vector2 = at - one.at
			var out: float = off.dot(one.out)
			var aside: float = off.dot((one.out as Vector2).orthogonal()) / float(one.wide)
			high = maxf(high, one.high * exp(-pow(absf(aside), 3.0)) * smoothstep(-1.4, 0.0, out))
	return high


## [param block] and all whose roofs are one with its own, one after another.
func family(block: Block) -> Array[Block]:
	var found: Array[Block] = [block]
	for one in found:
		for other in blocks:
			if other not in found and joined(one, other):
				found.append(other)
	return found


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
		if not block.is_lean() and other.parent == block and other.joins and not other.is_lean() and other.ridge != block.ridge and other.side in (["left", "right"] if block.ridge == "x" else ["front", "back"]):
			rect = rect.expand(other.rect.get_center() if other.ridge == "z" else other.rect.get_center())
			rect = Rect2(rect.position.x, block.rect.position.y, rect.size.x, block.rect.size.y) if block.ridge == "x" else Rect2(block.rect.position.x, rect.position.y, block.rect.size.x, rect.size.y)
	if block.parent != null:
		var way: Vector2 = -WAYS[block.side]
		var gap := WALL * 0.5
		if block.joins and (block.ridge == "z") == (block.side in ["front", "back"]):
			gap = WALL + block.parent.rect.size.y / 2.0 if block.ridge == "z" else WALL + block.parent.rect.size.x / 2.0
			if block.parent.is_lean():
				gap = WALL + (block.parent.rect.size.y if block.ridge == "z" else block.parent.rect.size.x)
		rect = rect.merge(Rect2(rect.position + way * gap, rect.size))
	return rect


# -- What there is --------------------------------------------------------------

func _make() -> void:
	if _steps.is_empty() or _steps[0].kind != "first_room":
		problem = "a house begins with a first_room"
		return
	for step in _steps:
		if step.kind not in KINDS:
			problem = "it can't build a %s" % step.kind
			return
		if step.kind == "porch" and how(step.get("against", ""), "porch", "") == "closed":
			# A room of its own, with a door at both ends.
			step.kind = "porch_room"
			step.rooms = [{"id": "porch", "name": how(step.against, "porch_name", "the porch"), "floor": 0, "use": "passage"}]
	if built.has("drawn"):
		load("res://tools/houses/house_drawn.gd").lay(self)
		return
	var through := _steps.filter(func(step: Dictionary) -> bool: return step.has("through") and step.get("side", "") in ["left", "right"])
	var hearth_side: String = how("house", "hearth_side", "")
	if not hearth_side.is_empty():
		_flips = hearth_side == "right"
	else:
		_flips = through[0].side == "left" if not through.is_empty() else _rng.randf() < 0.5
	if _flips:
		for step in _steps:
			if step.get("side", "") in ["left", "right"]:
				step.side = OPPOSITE[step.side]
	_lay_first()
	for i in range(1, _steps.size()):
		var step := _steps[i]
		if not problem.is_empty():
			return
		match step.kind:
			"bay": _add_bay(step, i)
			"wing", "lean_to", "shed", "gate_room", "porch_room": _add_beside(step)
			"upper_floor", "roof_room":
				if step != _up:
					_add_floor(step, i)
			"turret": _add_turret(step)
			"cellar": _add_cellar(step)
	if not problem.is_empty():
		return
	_settle_roofs()
	_raise_roofs()
	_take_flues()
	_add_stairs()
	_dress_stairs()
	if not problem.is_empty():
		return
	_open_ways()
	if not problem.is_empty():
		return
	_lift_roofs()
	_look_at_stairs()
	_add_windows()
	_place_furniture()
	_put_in_place()
	_turn_doors()
	var lost := unreachable()
	if not lost.is_empty():
		problem = "there is no way to %s" % ", ".join(lost)


## A door with a hearth or a stair right before it on the side that it opens to opens to the other side (#542): hung at either end it would be in the way there, or go through that.
func _turn_doors() -> void:
	for door in openings:
		if door.kind != "door" or not _is_before(door, door.into) or door.rooms[1 - door.into] != null and _is_before(door, 1 - door.into):
			continue
		door.into = 1 - door.into
		door.turns = 105.0
		var is_x := door.along == "x"
		var flight := outside_stairs.filter(func(stair: Outside) -> bool: return stair.door == door)
		if not flight.is_empty():
			# At the end of the landing, not across the way from the steps.
			door.hinge_high = (flight[0].way.x if is_x else flight[0].way.y) > 0.0
			continue
		# Before the longer part of the wall.
		var room: Room = door.rooms[door.into] if door.rooms[door.into] != null else door.rooms[1 - door.into]
		var wall := Vector2(room.rect.position.x, room.rect.end.x) if is_x else Vector2(room.rect.position.y, room.rect.end.y)
		door.hinge_high = wall.y - door.middle > door.middle - wall.x


## Whether something that is always there stands in the way of the leaf of [param door], straight before it, in the room on its [param side].
func _is_before(door: Opening, side: int) -> bool:
	if door.rooms[side] == null:
		return false
	var way := -1.0 if side == 0 else 1.0
	var from := door.place(door.middle - door.wide / 2.0, way * door.thick / 2.0)
	var before := Rect2(from, door.place(door.middle + door.wide / 2.0, way * (door.thick / 2.0 + door.wide + 0.1)) - from).abs()
	return door.rooms[side].taken.any(func(rect: Rect2) -> bool: return rect.intersects(before.grow(-0.02)))


## The ids of the rooms that one can't get to from outside, by the doors and the stairs.
func unreachable() -> PackedStringArray:
	var seen: Array[Room] = [null]
	var grows := true
	while grows:
		var before := seen.size()
		for opening in openings:
			if opening.kind == "door" and (opening.rooms[0] in seen) != (opening.rooms[1] in seen):
				seen.append(opening.rooms[0] if opening.rooms[1] in seen else opening.rooms[1])
		for stair in stairs:
			if (stair.from in seen) != (stair.to in seen):
				seen.append(stair.from if stair.to in seen else stair.to)
		grows = seen.size() > before
	return PackedStringArray(rooms.filter(func(one: Room) -> bool: return one not in seen and not one.is_bare).map(func(one: Room) -> String: return one.id))


func _step(kind: String, with: Callable = func(_step: Dictionary) -> bool: return true) -> Dictionary:
	for step in _steps:
		if step.kind == kind and with.call(step):
			return step
	return {}


## The first room, long enough for what stands along its back: the hearth, the way to what is behind it, and the stair; and the rooms over it when that stair goes up inside.
func _lay_first() -> void:
	var data: Dictionary = _steps[0].rooms[0]
	for step in _steps:
		if step.kind == "upper_floor" and step.get("against", data.id) == data.id and step.get("stair", {}).get("kind", "inside") == "inside" and not how(step.rooms[0].id, CLIMBS, false):
			# With a wall said for its stair, it goes up along that one, and the house can be narrow: a gable on the street (#505).
			if step.rooms.size() > 1 or how(step.rooms[0].id, "stair_at", "") not in ["left", "right"]:
				_up = step
	var up := _up
	var behind := not _step("wing", _is_at.bind("back")).is_empty() or not _step("lean_to", _is_at.bind("back")).is_empty()
	var deep: float = how(data.id, "deep", DEEP)
	var x := 0.0
	var breast := Rect2()
	var hearth_at: String = how(data.id, "hearth_at", "back")
	if data.get("hearth", false):
		if hearth_at == "back":
			x = 0.85 + 0.3 * _rng.randf()
			breast = Rect2(x, 0.0, BREAST.x, BREAST.y)
			x += BREAST.x + 0.05
		else:
			# At the end of the house.
			breast = Rect2(0.0, (deep - BREAST.x) / 2.0, BREAST.y, BREAST.x)
			x = BREAST.y + BEFORE * 0.5
	_approach = Vector2(x, x)
	if behind or not up.is_empty():
		_approach.y = x + PASSAGE
		x = _approach.y
	var flight := Rect2()
	if not up.is_empty():
		flight = Rect2(x, 0.0, (STEPS - 1) * TREAD, _stair_wide)
		x = flight.end.x + PASSAGE
	else:
		x += 1.5
	var block := _new_block(data.id, "first_room")
	block.rect = Rect2(0.0, 0.0, maxf(x, how(data.id, "long", LONG)), deep)
	block.floors = 1 if up.is_empty() else 2
	block.raised = not up.is_empty()
	blocks.append(block)
	var first := _add_room(data, block, block.rect)
	if breast.has_area():
		_add_hearth(first, "back" if hearth_at == "back" else "left", breast)
	if up.is_empty():
		return
	block.raised_by = _steps.find(up)
	var is_landing := func(one: Dictionary) -> bool: return one.use == "passage" or how(one.id, "landing", false)
	var passages: Array = up.rooms.filter(is_landing)
	var others: Array = up.rooms.filter(func(one: Dictionary) -> bool: return not is_landing.call(one))
	var landing_data: Dictionary = passages[0] if not passages.is_empty() else {"id": "landing", "name": "the landing", "floor": 1, "use": "passage"}
	if passages.is_empty() and others.size() == 1:
		# One comes up in the room itself.
		landing_data = others.pop_back()
	var split := maxf(_approach.y - 0.45, 0.0) if not others.is_empty() else 0.0
	# Deeper, where a second stair goes up from it (#505).
	var landing_deep: float = how(landing_data.id, "deep", _stair_wide + PASSAGE) if others.size() > 1 else deep
	var landing := _add_room(landing_data, block, Rect2(split, 0.0, block.rect.end.x - split, landing_deep) if split > 0.0 else block.rect)
	if not others.is_empty():
		_add_room(others[0], block, Rect2(0.0, 0.0, split - PARTITION, deep))
	var each := (landing.rect.size.x + PARTITION) / maxf(others.size() - 1, 1.0) - PARTITION
	if others.size() > 1 and each < 2.4:
		problem = "%d rooms upstairs do not fit" % others.size()
	for i in range(1, others.size()):
		_add_room(others[i], block, Rect2(split + (each + PARTITION) * (i - 1), landing_deep + PARTITION, each, deep - landing_deep - PARTITION))
	var stair := Stair.new()
	stair.rect = flight
	stair.well = flight
	stair.top = Rect2(flight.end.x, 0.0, PASSAGE, _stair_wide)
	if _wider > 1.0:
		# Who is half as tall still lifts a foot as high as others: the head needs more room at the first step.
		stair.well = flight.grow_side(SIDE_LEFT, 0.32)
	stair.from = first
	stair.to = landing
	stairs.append(stair)
	first.taken.append(flight)
	first.free.append(Rect2(_approach.x, 0.0, PASSAGE, _stair_wide + BEFORE))
	landing.taken.append(stair.well)
	landing.free.append(stair.top)
	if breast.has_area():
		_go_on_up(first.hearth)


## Whether a step is at that side of the first room.
func _is_at(step: Dictionary, side: String) -> bool:
	return step.get("side", "") == side and step.get("against", _steps[0].rooms[0].id) == _steps[0].rooms[0].id


## A chimney goes on up through the room over its hearth; or there is a hearth there too, on the same breast.
func _go_on_up(hearth: Hearth) -> void:
	for one in rooms:
		if one.floor_number != hearth.room.floor_number + 1 or one.block != hearth.room.block or not one.rect.intersects(hearth.rect.grow(-0.1)):
			continue
		if one.id in _with_hearth and one.hearth == null:
			_add_hearth(one, hearth.side, hearth.rect)
			hearth.has_stack = false
			hearth.goes_on = true
			return
		var rect := hearth.rect
		var deep := 0.65
		if absf(_edge(rect, hearth.side) - _edge(one.rect, hearth.side)) > 0.05:
			# Of a room under the roof the low wall is farther in, before the breast.
			deep = 0.82
		var strip := Rect2(rect.position.x + 0.25, rect.position.y, rect.size.x - 0.5, deep) if hearth.side == "back" else \
				Rect2(_edge(rect, hearth.side) - (deep if hearth.side == "right" else 0.0), rect.position.y + 0.25, deep, rect.size.y - 0.5) if hearth.side in ["left", "right"] else \
				Rect2(rect.position.x + 0.25, rect.end.y - deep, rect.size.x - 0.5, deep)
		strip = strip.intersection(one.rect)
		if strip.has_area():
			one.taken.append(strip)


## A chimney has a breast in every other room that it goes through too, or it would hang there out of the roof (#541): where the low wall under the roof stands right before that of the room below, on the
## second floor over its hearth, and in the upper room of a wing. There it is as wide as below, and so deep that the chimney, which goes to the ridge, is in it (HouseShape.loose_flues looks whether it is).
## A sham hearth has none (#576): its chimney only begins over the highest ceiling.
func _take_flues() -> void:
	const BEFORE_LOW := 0.26
	const EACH_FLOOR := 0.14
	const LEAST := 0.25
	for hearth in hearths:
		for one in rooms if hearth.has_stack and not hearth.is_sham else []:
			var up := one.floor_number - hearth.room.floor_number
			if up < 1 or one.block != hearth.room.block or one.is_bare or one.taken.any(func(taken: Rect2) -> bool: return hearth.rect.grow(0.05).encloses(taken)):
				continue
			var is_low := absf(_edge(hearth.rect, hearth.side) - _edge(one.rect, hearth.side)) > 0.05
			var more := (BEFORE_LOW if is_low else 0.0) + EACH_FLOOR * (up - 1)
			var into: Side = {"left": SIDE_RIGHT, "right": SIDE_LEFT, "back": SIDE_BOTTOM, "front": SIDE_TOP}[hearth.side]
			var breast := hearth.rect.grow_side(into, more)
			if is_low:
				# A chimney leans over as it goes up: before a low wall that is before the hearth too, a breast is at least so deep.
				var deep := absf(_edge(breast, {"left": "right", "right": "left", "back": "front", "front": "back"}[hearth.side]) - _edge(one.rect, hearth.side))
				breast = breast.grow_side(into, maxf(LEAST - deep, 0.0))
			breast = breast.intersection(one.rect)
			if minf(breast.size.x, breast.size.y) > 0.05:
				one.breasts.append(breast)
				one.taken.append(breast)


func _new_block(id: String, kind: String) -> Block:
	var block := Block.new()
	block.id = id
	block.kind = kind
	block.pitch = how(id, "pitch", PITCH)
	block.knee = how(id, "walls", NAN)
	block.eaves = how(id, "eaves", NAN)
	return block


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
	if data.get("hearth", false):
		_with_hearth.append(one.id)
	rooms.append(one)
	return one


func _add_hearth(one: Room, side: String, rect: Rect2) -> void:
	var hearth := Hearth.new()
	hearth.room = one
	hearth.side = side
	hearth.rect = rect
	hearth.style = how(one.id, "chimney", "")
	hearth.has_stack = not hearth.style in NO_STACK
	hearth.kind = _one_of("hearth", one.id, HEARTHS.keys())
	hearths.append(hearth)
	one.hearth = hearth
	one.taken.append(rect)
	one.free.append(Rect2(rect.position + -WAYS[side] * rect.size.y, rect.size) if side in ["front", "back"] else Rect2(rect.position + -WAYS[side] * rect.size.x, rect.size))


## Lays [param data], the rooms of one floor, side by side over [param rect], along x or z, from its low end. Those that say how long they are, as [param said_as], get that; the others share the rest.
func _lay_rooms(data: Array, block: Block, rect: Rect2, along_x: bool, said_as := "long") -> Array[Room]:
	var whole := (rect.size.x if along_x else rect.size.y) - PARTITION * (data.size() - 1)
	var shares := PackedFloat32Array()
	var said := 0.0
	for one: Dictionary in data:
		shares.append(how(one.id, said_as, 0.0) if data.size() > 1 else whole)
		said += shares[-1]
	var unsaid := Array(shares).count(0.0)
	var laid: Array[Room] = []
	var at := 0.0
	for i in data.size():
		var long := (whole - said) / unsaid if shares[i] == 0.0 else shares[i] * (whole / said if unsaid == 0 else 1.0)
		if long < 1.8:
			problem = "there is no room for %s" % data[i].id
		laid.append(_add_room(data[i], block, Rect2(rect.position.x + at, rect.position.y, long, rect.size.y) if along_x else Rect2(rect.position.x, rect.position.y + at, rect.size.x, long)))
		at += long + PARTITION
	return laid


## The house made longer: the same ridge goes on. When a floor was put on it before, the bay is a lower part beside it.
func _add_bay(step: Dictionary, index: int) -> void:
	var older := room(step.against)
	if older == null or step.side not in ["left", "right"] or older.block.is_lean():
		problem = "a bay goes on at the left or the right of a room under one roof"
		return
	var block := older.block
	if step.has("unfinished") or block.raised_by < index:
		_add_beside(step)
		return
	var at_end := absf(older.rect.end.x - block.rect.end.x) < 0.01 if step.side == "right" else absf(older.rect.position.x - block.rect.position.x) < 0.01
	if not at_end:
		problem = "there is no end of the house at the %s of %s" % [step.side, older.id]
		return
	var data: Array = step.rooms.duplicate()
	if step.side == "left":
		data.reverse()
	var long := -PARTITION
	for one: Dictionary in data:
		long += PARTITION + float(how(one.id, "long", BAY))
	var x := block.rect.end.x + PARTITION if step.side == "right" else block.rect.position.x - PARTITION - long
	var laid := _lay_rooms(data, block, Rect2(x, block.rect.position.y, long, block.rect.size.y), true)
	for one in laid:
		block.rect = block.rect.merge(one.rect)
	for i in laid.size():
		if data[i].get("hearth", false):
			# On the far side, or on the back of the one in the house (#570).
			_add_hearth_at(laid[i], how(data[i].id, "hearth_at", step.side))
	# What the floor that came later has over it.
	for over_it in rooms:
		if over_it.floor_number == 1 and over_it.block == block:
			for later in _steps:
				if later.rooms.any(func(one: Dictionary) -> bool: return one.id == over_it.id and step.rooms.any(func(under: Dictionary) -> bool: return under.id == how(one.id, "over", one.get("over", "")))):
					over_it.rect = over_it.rect.merge(Rect2(x, over_it.rect.position.y, long, over_it.rect.size.y))


## A part of its own, at a side of an older one.
func _add_beside(step: Dictionary) -> void:
	var older := room(step.against)
	if older == null or older.block.is_lean() and step.kind != "shed" or older.is_bare:
		problem = "nothing can be built against %s" % step.against
		return
	var block := _new_block(step.rooms[0].id, step.kind)
	block.side = step.side
	block.parent = older.block
	block.is_bare = step.has("unfinished")
	block.floors = 1 + step.rooms.map(func(one: Dictionary) -> int: return int(one.floor)).max()
	block.low = step.rooms.map(func(one: Dictionary) -> int: return int(one.floor)).min()
	var ground: Array = step.rooms.filter(func(one: Dictionary) -> bool: return int(one.floor) == block.low)
	if (block.low > 0) != (step.kind == "gate_room"):
		problem = "%s hangs in the air" % block.id
		return
	var base := older.block.rect
	var along_x: bool = step.side in ["front", "back"]
	if step.kind == "lean_to":
		block.ridge = step.side
		block.pitch = how(block.id, "pitch", LEAN_PITCH)
	var deep: float = LEAN if step.kind == "lean_to" else BAY if step.kind == "bay" else SHED if step.kind == "shed" else GATE if step.kind == "gate_room" else WING if not along_x else DEEP - 0.6
	if step.kind == "porch_room":
		deep = PORCH_ROOM.y
	deep = how(block.id, "deep", deep)
	if along_x:
		var from := older.rect.position.x
		var long: float = PORCH_ROOM.x if step.kind == "porch_room" else WING
		if step.side == "back":
			if step.kind == "lean_to":
				long = clampf(_approach.y + 1.5 - from, 4.4, older.rect.size.x)
			else:
				from = clampf((_approach.x + _approach.y) / 2.0 - WING / 2.0, older.rect.position.x, older.rect.end.x - WING)
		else:
			from = older.rect.end.x - WING
		long = how(block.id, "long", long)
		if built.get(block.id, {}).has("from"):
			from = older.rect.position.x + float(how(block.id, "from", 0.0)) if not _flips else older.rect.end.x - float(how(block.id, "from", 0.0)) - long
		block.rect = Rect2(from, base.position.y - WALL - deep if step.side == "back" else base.end.y + WALL, long, deep)
	else:
		var z := Vector2(base.position.y + 0.3, base.end.y - 0.5)
		if step.kind == "wing":
			z = Vector2(base.position.y + 0.15 + UNEVEN * _rng.randf(), base.end.y + FORWARD + UNEVEN * _rng.randf_range(-1.0, 1.0))
		elif step.kind == "bay":
			z = Vector2(base.position.y + 0.2, base.end.y - 0.25)
		elif step.kind == "gate_room":
			z = Vector2(base.position.y + 0.9, base.end.y - 0.9)
		if built.get(block.id, {}).has("long"):
			var long: float = how(block.id, "long", 0.0)
			var from: float = how(block.id, "from", (base.size.y - long) / 2.0)
			z = Vector2(base.position.y + from, base.position.y + from + long)
		block.rect = Rect2(base.end.x + WALL if step.side == "right" else base.position.x - WALL - deep, z.x, deep, z.y - z.x)
	for other in blocks:
		if other.outer().grow(-0.05).intersects(block.rect):
			problem = "%s and %s would stand in the same place" % [block.id, other.id]
			return
	blocks.append(block)
	if block.is_bare:
		_add_room(step.rooms[0], block, block.rect).is_bare = true
		return
	for number in range(block.low, block.floors):
		var data: Array = step.rooms.filter(func(one: Dictionary) -> bool: return int(one.floor) == number)
		# Those side by side at the house, each with a door to it; or else one behind the other.
		var is_along := along_x if how(block.id, "side_by_side", not along_x) else not along_x
		if number == block.low and ground.size() > 1 and step.side in ["left", "back"] and is_along != along_x:
			data.reverse()
		var laid := _lay_rooms(data, block, block.rect, is_along, "part")
		for one in laid:
			if one.id in _with_hearth:
				_add_hearth_beside(one)


## Against the wall that it shares with the old house, behind the hearth there if there is one; or at its far end.
func _add_hearth_beside(one: Room) -> void:
	var block := one.block
	var at: String = how(one.id, "hearth_at", "")
	if _flips and at in ["left", "right"]:
		at = OPPOSITE[at]
	for other in hearths:
		if at.is_empty() and other.room.block == block.parent and other.room.floor_number == one.floor_number and other.side == block.side and block.side in ["front", "back"]:
			var x := other.rect.get_center().x
			if x - BREAST.x / 2.0 > one.rect.position.x and x + BREAST.x / 2.0 < one.rect.end.x:
				_add_hearth(one, OPPOSITE[block.side], Rect2(x - BREAST.x / 2.0, one.rect.end.y - BREAST.y if block.side == "back" else one.rect.position.y, BREAST.x, BREAST.y))
				hearths[-1].has_stack = false
				return
	var side := block.side
	if block.is_lean():
		side = "right" if block.side in ["front", "back"] else "back"
	_add_hearth_at(one, side if at.is_empty() else at)


func _add_hearth_at(one: Room, side: String) -> void:
	var middle := one.rect.get_center()
	match side:
		"left": _add_hearth(one, side, Rect2(one.rect.position.x, middle.y - BREAST.x / 2.0, BREAST.y, BREAST.x))
		"right": _add_hearth(one, side, Rect2(one.rect.end.x - BREAST.y, middle.y - BREAST.x / 2.0, BREAST.y, BREAST.x))
		"back": _add_hearth(one, side, Rect2(middle.x - BREAST.x / 2.0, one.rect.position.y, BREAST.x, BREAST.y))
		"front": _add_hearth(one, side, Rect2(middle.x - BREAST.x / 2.0, one.rect.end.y - BREAST.y, BREAST.x, BREAST.y))


## A floor on a part that is there: put on it, or made under its roof.
func _add_floor(step: Dictionary, index: int) -> void:
	var older := room(step.against)
	if older != null and older.floor_number == older.block.floors - 2 and older.block.raised and not rooms.any(func(one: Room) -> bool: return one.block == older.block and one.floor_number == older.floor_number + 1 and one.rect.intersects(older.rect)):
		# It was made longer before a floor was put on all of it, and there is nothing yet over this end.
		for one in _lay_rooms(step.rooms, older.block, older.rect, true):
			one.floor_number = older.floor_number + 1
			one.y = floor_y(one.floor_number)
		return
	if older == null or older.block.is_lean() or older.floor_number != older.block.floors - 1 or older.is_bare:
		problem = "there can be no floor over %s" % step.against
		return
	var block := older.block
	var along_x: bool = block.side not in ["front", "back"]
	block.floors += 1
	block.raised_by = index
	block.is_attic = step.kind == "roof_room"
	block.raised = not block.is_attic
	var rect := block.rect
	if block.is_attic:
		block.knee = how(step.rooms[0].id, "walls", ROOF_LOW)
		var farther_in := maxf((ROOF_KNEE - block.knee) / block.pitch, 0.0)
		# Over that room only, or over all of the house.
		var under := older.rect if not how(step.rooms[0].id, "over_all", false) else block.rect
		rect = under.grow_individual(0.0, -farther_in, 0.0, -farther_in) if along_x else under.grow_individual(-farther_in, 0.0, -farther_in, 0.0)
		# Where the roof slopes back over an end too.
		for i in 2:
			var end: String = (["left", "right"] if along_x else ["back", "front"])[i]
			if how(block.id, "ends", {}).get(OPPOSITE[end] if _flips and along_x else end, "") in ["hip", "round"] and absf(_edge(rect, end) - _edge(block.rect, end)) < 0.01:
				rect = rect.grow_side([[SIDE_LEFT, SIDE_RIGHT], [SIDE_TOP, SIDE_BOTTOM]][0 if along_x else 1][i], -farther_in)
	for one in _lay_rooms(step.rooms, block, rect, along_x):
		one.floor_number = older.floor_number + 1
		one.y = floor_y(one.floor_number)
		if one.id in _with_hearth and older.hearth == null:
			_add_hearth_at(one, how(one.id, "hearth_at", "back"))
	for hearth in hearths.duplicate():
		if hearth.room.block == block and hearth.room.floor_number == older.floor_number:
			_go_on_up(hearth)


## A small part on a roof, with a roof of its own. It is as wide as it is deep, over the middle of what is under it or, with "corner", over one.
func _add_turret(step: Dictionary) -> void:
	var older := room(step.against)
	if older == null or older.block.is_lean():
		problem = "there can be no turret on %s" % step.against
		return
	var block := _new_block(step.rooms[0].id, "turret")
	block.host = older.block
	block.low = step.rooms.map(func(one: Dictionary) -> int: return int(one.floor)).min()
	block.floors = 1 + step.rooms.map(func(one: Dictionary) -> int: return int(one.floor)).max()
	if block.low != older.floor_number + 1:
		problem = "%s hangs in the air" % block.id
		return
	var wide: float = how(block.id, "long", TURRET)
	block.pitch = how(block.id, "pitch", TURRET_PITCH)
	block.hips = Vector2.ONE
	var under := older.rect
	var middle := under.get_center()
	var corner: String = how(block.id, "corner", "")
	if not corner.is_empty():
		under = older.block.rect
		var side := corner.get_slice("_", 1)
		if _flips:
			side = OPPOSITE[side]
		middle = Vector2(under.position.x + wide / 2.0 if side == "left" else under.end.x - wide / 2.0, under.position.y + wide / 2.0 if corner.begins_with("back") else under.end.y - wide / 2.0)
	block.rect = Rect2(middle - Vector2.ONE * wide / 2.0, Vector2.ONE * wide)
	block.is_round = older.block.is_round
	blocks.append(block)
	for data: Dictionary in step.rooms:
		_add_room(data, block, block.rect)
	# What is under it has a flat ceiling.
	if older.floor_number == older.block.floors - 1:
		older.block.collar = minf(floor_y(older.floor_number) + STOREY - BOARDS, older.block.collar if older.block.collar > 0.0 else INF)


func _add_cellar(step: Dictionary) -> void:
	var older := room(step.against)
	if older == null or older.floor_number != 0:
		problem = "there can be no cellar under %s" % step.against
		return
	var data: Dictionary = step.rooms[0]
	var under := older.rect.grow(-float(how(data.id, "farther_in", 0.25)))
	if step.rooms.size() > 1:
		# A second room beside it, behind a wall of its own, as "long" as that says (#569).
		var long: float = how(step.rooms[1].id, "long", under.size.x * 0.35)
		var is_left: bool = (how(step.rooms[1].id, "side", "left") == "left") != _flips
		_add_room(step.rooms[1], older.block, Rect2(under.position if is_left else Vector2(under.end.x - long, under.position.y), Vector2(long, under.size.y)))
		under = Rect2(under.position + (Vector2(long + PARTITION, 0.0) if is_left else Vector2.ZERO), under.size - Vector2(long + PARTITION, 0.0))
	_add_room(data, older.block, under)


# -- Roofs ----------------------------------------------------------------------

## Which way each ridge goes, and which roofs meet; and what is said of their ends.
func _settle_roofs() -> void:
	for block in blocks:
		var parent := block.parent
		if parent != null and not block.is_lean() and block.host == null:
			var along_x: bool = block.side in ["front", "back"]
			var is_gable := along_x == (parent.ridge == "z")
			var is_alike := block.floors == parent.floors and block.is_attic == parent.is_attic and block.low == 0 and not parent.is_lean()
			block.joins = block.kind == "wing" and is_alike
			block.flush = block.joins
			if parent.is_lean():
				block.ridge = "z" if along_x else "x"
				block.joins = true
				block.flush = true
			elif block.joins and is_gable:
				block.ridge = "z" if parent.ridge == "x" else "x"
			else:
				block.ridge = "z" if along_x else "x"
		block.is_hull = builder(block).roof in HouseStuff.BENT
		if block.parent == null:
			block.ridge = how(block.id, "ridge", block.ridge)
		var ends: Dictionary = how(block.id, "ends", {})
		for i in 2:
			var side: String = (["left", "right"] if block.is_along_x() else ["back", "front"])[i]
			if _flips and block.is_along_x():
				side = OPPOSITE[side]
			var end: String = ends.get(side, "")
			if end in ["hip", "round"]:
				block.hips[i] = 1.0
			elif end == "half_hip":
				block.hips[i] = 0.45
			block.rounds[i] = end == "round"
		if ends.has("all"):
			block.is_round = true
			block.hips = Vector2.ONE


func _raise_roofs() -> void:
	for block in blocks:
		var top := floor_y(block.floors - 1)
		var low_collar := block.collar
		if block.is_lean():
			block.plate = top + (LEAN_KNEE if is_nan(block.knee) else block.knee)
			block.collar = INF
			continue
		block.plate = top + (KNEE if block.floors > 1 else LOW_KNEE)
		block.collar = top + (COLLAR if block.floors > 1 else LOW_COLLAR)
		if block.host != null:
			block.plate = top + TURRET_KNEE
			block.collar = top + TURRET_KNEE + 0.7
		if not is_nan(block.knee):
			block.plate = top + block.knee
			if block.floors == 1 or block.host != null:
				block.collar = block.plate + 0.9
		if block.is_hull:
			# Its ribs are the ceiling, nearly up to the keel.
			block.collar = block.plate + block.pitch * _wide(block) / 2.0 * 0.92
		if low_collar > 0.0:
			block.collar = minf(block.collar, low_collar)
	for block in blocks:
		if block.is_lean() and (block.parent.ridge == "x") == (block.side in ["front", "back"]) and (block.parent.is_attic or not is_nan(block.parent.knee) and block.parent.walled() == 1):
			# The old roof goes on over it, less steep.
			var least := 0.24
			block.plate = minf(block.plate, block.parent.plate - least * (_deep(block) + WALL))
			block.pitch = (block.parent.plate - block.plate) / (_deep(block) + WALL)
			block.joins = true
		elif block.is_lean() and block.parent.floors == 1 and (block.parent.ridge == "x") == (block.side in ["front", "back"]):
			# The walls of the old house have to be as high as what leans on them.
			block.parent.plate = maxf(block.parent.plate, block.plate + LEAN_PITCH * (LEAN + WALL) + 0.25)
			block.parent.collar = maxf(block.parent.collar, block.parent.plate + 0.5)
	for block in blocks:
		var parent := block.parent
		if block.flush and parent.is_lean():
			block.plate = parent.plate
			block.pitch = minf(block.pitch, (parent.pitch * _deep(parent) - 0.1) / (_wide(block) / 2.0))
			block.collar = block.plate + 0.8
		elif block.joins and not block.is_lean():
			block.plate = block.parent.plate
			block.collar = block.parent.collar
			var half := (block.rect.size.x if block.ridge == "z" else block.rect.size.y) / 2.0
			var old := (block.parent.rect.size.y if block.parent.ridge == "x" else block.parent.rect.size.x) / 2.0 * block.parent.pitch
			var is_gable := block.ridge != block.parent.ridge and block.side in (["left", "right"] if block.parent.ridge == "x" else ["front", "back"])
			# A hand higher than the old one, or it would not close where that runs into it; and lower where it runs into the old one.
			block.pitch = (old + WING_OVER) / half if is_gable else minf(PITCH, (old - 0.35) / half)
		elif parent != null and not block.is_lean() and not parent.is_lean() and block.ridge != parent.ridge and block.low == 0:
			# A lower one that comes in under the old eaves, or higher, runs into the old roof.
			var rise := block.pitch * _wide(block) / 2.0
			var old := parent.plate + parent.pitch * _wide(parent) / 2.0
			block.pitch = minf(rise, old - 0.4 - block.plate) / (_wide(block) / 2.0)
			block.joins = block.plate + rise > parent.plate - 1.1


## How deep a part is under a single slope, and how wide one is under two.
static func _deep(block: Block) -> float:
	return block.rect.size.y if block.side in ["front", "back"] else block.rect.size.x


static func _wide(block: Block) -> float:
	return block.rect.size.y if block.ridge == "x" else block.rect.size.x


## How far a roof hangs over its low walls.
func eaves_of(block: Block) -> float:
	return EAVES if is_nan(block.eaves) else block.eaves


## Lifts each roof that comes too low over a door.
func _lift_roofs() -> void:
	for door in openings:
		if door.kind != "door" or not door.is_outside():
			continue
		var inside: Room = door.rooms[0] if door.rooms[0] != null else door.rooms[1]
		var block := inside.block
		if inside.floor_number != block.walled() - 1:
			continue
		var out := (Vector2.DOWN if door.along == "x" else Vector2.RIGHT) * (1.0 if door.rooms[1] == null else -1.0)
		var at := door.place(door.middle) - out * door.thick / 2.0
		var hangs := WALL + (eaves_of(block) if absf(block.slope(at + out) - block.slope(at)) > 0.3 else VERGE)
		var high := maxf(door.y + door.high + 0.25 - block.slope(at), inside.y + HEADROOM + 0.05 - block.slope(at + out * hangs) - CLEAR)
		if high > 0.05:
			lifts.append({"block": block, "at": at, "out": out, "wide": door.wide / 2.0 + 0.62, "high": high})


# -- Stairs ---------------------------------------------------------------------

func _add_stairs() -> void:
	for i in _steps.size():
		var step := _steps[i]
		if not step.has("stair") or step == _up or step.kind in ["bay", "wing"] and step.rooms.all(func(one: Dictionary) -> bool: return int(one.floor) == 0):
			continue
		var stair: Dictionary = step.stair
		var before := room(stair.from)
		var floors_there: Array = step.rooms.duplicate()
		floors_there.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return absi(int(a.floor)) < absi(int(b.floor)))
		if step.has("stair_to"):
			floors_there = floors_there.filter(func(one: Dictionary) -> bool: return one.id == step.stair_to)
		if stair.kind == "outside":
			_add_outside_stair(room(floors_there[0].id), hands[i])
			continue
		var done := {}
		for data: Dictionary in floors_there:
			var one := room(data.id)
			if done.has(one.floor_number):
				continue
			done[one.floor_number] = true
			var kind: String = "ladder" if stair.kind == "ladder" or step.kind == "turret" else "roof" if step.kind in ["roof_room", "cellar"] else "inside"
			var lower := before if before.floor_number < one.floor_number else one
			_find_flight(lower, one if lower == before else before, kind)
			# Or in the next room of that floor, when it lies over where one comes from (#505).
			for other: Dictionary in floors_there:
				if not problem.is_empty() and lower == before and other.id != one.id and int(other.floor) == one.floor_number and not step.has("stair_to"):
					problem = ""
					one = room(other.id)
					_find_flight(lower, one, kind)
			if not problem.is_empty():
				return
			before = one
	for id: String in built:
		if how(id, CLIMBS, false) and not stairs.any(func(stair: Stair) -> bool: return stair.is_ladder() and id in [stair.from.id, stair.to.id]):
			problem = "there is no ladder to %s: no stair inside the house goes there" % id
			return


## Finds a place for a stair between two rooms, one over the other: against a wall, where one can stand before it and at its top, and in nobody's way. Nobody puts one in the
## middle of a room (#532): that is only for who asks for it, with "stair_at": "middle".
func _find_flight(lower: Room, upper: Room, kind: String) -> void:
	if how(upper.id if upper.floor_number > 0 else lower.id, CLIMBS, false):
		_find_ladder(lower, upper)
		return
	# Whoever turns round there is as wide as anybody (see "doors").
	var before := 0.95 if _wider == 1.0 else 1.6
	# Up a ladder in a house for gnomes one's head, as wide as anybody's, needs a hole that goes on for twice as far before its foot (#569).
	var hole := 0.0 if _wider == 1.0 or kind != "ladder" else WELL_BEFORE * 2.0
	var best := _best_flight(lower, upper, kind, Vector4(before, before, HEADROOM, hole))
	if best == null and kind != "inside" and _wider == 1.0:
		before = TURN.x
		best = _best_flight(lower, upper, kind, TURN)
		if best != null:
			best.is_turned = true
	if best == null:
		problem = "there is no place along a wall for a stair between %s and %s" % [lower.id, upper.id]
		return
	best.kind = kind
	best.from = lower
	best.to = upper
	# On a steep one one's head comes over its foot sooner.
	best.well = best.rect.merge(_beyond(best.rect, -best.way, maxf(WELL_BEFORE, hole))) if kind != "inside" else best.rect
	best.well = best.well.intersection(upper.rect)
	stairs.append(best)
	lower.taken.append(best.rect)
	lower.free.append(_beyond(best.rect, -best.way, before))
	upper.taken.append(best.well)
	upper.free.append(best.top)


## The best place for such a flight, or null. [param needs] is how much is free before its foot and beyond its top, how high it is there, and how far the hole over it goes on before its foot, as TURN has it.
func _best_flight(lower: Room, upper: Room, kind: String, needs: Vector4) -> Stair:
	var run: float = (STAIRS[kind][0] - 1) * STAIRS[kind][1]
	var wide: float = STAIRS[kind][2] * _wider
	var best: Stair
	var most := -INF
	var both := lower.rect.intersection(upper.rect.grow(0.01))
	var wish: String = how(upper.id if upper.floor_number > 0 else lower.id, "stair_at", "")
	if _flips and wish in ["left", "right"]:
		wish = OPPOSITE[wish]
	# Under a low roof one can't go round its well: it has to come up on the side where the most of the room is.
	var goes: String = how(upper.id if upper.floor_number > 0 else lower.id, "stair_up", "")
	for way: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		var size := Vector2(run, wide) if way.x != 0.0 else Vector2(wide, run)
		var room_for := both.size - size
		if room_for.x < -0.001 or room_for.y < -0.001:
			continue
		var steps := Vector2i((room_for / 0.12).ceil())
		for i in steps.x + 1:
			for j in steps.y + 1:
				var rect := Rect2(both.position + Vector2(room_for.x * i / maxi(steps.x, 1), room_for.y * j / maxi(steps.y, 1)), size)
				var foot := _beyond(rect, -way, needs.x)
				var top := _beyond(rect, way, needs.y)
				if not lower.rect.grow(0.01).encloses(foot) or not upper.rect.grow(0.01).encloses(top):
					continue
				if needs.w > 0.0 and not upper.rect.grow(0.01).encloses(_beyond(rect, -way, needs.w)):
					continue
				if (lower.taken + lower.free).any(func(other: Rect2) -> bool: return other.intersects(rect.grow(-0.01))) or lower.taken.any(func(other: Rect2) -> bool: return other.intersects(foot.grow(-0.01))):
					continue
				var over := rect if kind == "inside" else rect.merge(_beyond(rect, -way, maxf(WELL_BEFORE, needs.w)))
				if (upper.taken + upper.free).any(func(other: Rect2) -> bool: return other.intersects(over.grow(-0.01))) or upper.taken.any(func(other: Rect2) -> bool: return other.intersects(top.grow(-0.01))):
					continue
				if [top.position, top.end, Vector2(top.position.x, top.end.y), Vector2(top.end.x, top.position.y)].any(func(at: Vector2) -> bool: return ceiling(upper, at.move_toward(top.get_center(), 0.12)) < upper.y + needs.z):
					continue
				var closed := ""
				for side: String in (["back", "front"] if way.x != 0.0 else ["left", "right"]):
					if absf(_edge(rect, side) - _edge(lower.rect, side)) < 0.02:
						closed = side
				if closed.is_empty() and wish != "middle":
					# Nobody puts one in the middle of a room (#532).
					continue
				var worth := 0.0 if closed.is_empty() else 3.0
				if closed == wish and not wish.is_empty():
					worth += 9.0
				elif not closed.is_empty() and blocks.any(func(other: Block) -> bool: return other.parent == lower.block and other.side == closed):
					worth -= 2.5
				if closed == "front":
					worth -= 1.0
				for zone in [foot, top]:
					# Room to turn round in.
					var here := lower.rect if zone == foot else upper.rect
					worth += 0.25 * minf(here.size.dot(way.abs()) / 2.0, absf((zone.get_center() - here.get_center()).dot(way)) * -1.0 + 2.0)
				if lower.hearth != null:
					worth += 0.12 * rect.get_center().distance_to(lower.hearth.rect.get_center())
				if not goes.is_empty() and way == (WAYS[OPPOSITE[goes] if _flips and goes in ["left", "right"] else goes] as Vector2):
					worth += 6.0
				if worth > most + 0.001:
					most = worth
					best = Stair.new()
					best.rect = rect
					best.way = way
					best.top = top
					best.is_free = closed.is_empty()
					best.open = -WAYS[closed] if not closed.is_empty() else Vector2(absf(way.y), absf(way.x))
	return best


## Finds a place for a ladder between two rooms, by the same rules as for a stair. It needs less: no more than the hole that one comes up through, and where one gets on and off.
func _find_ladder(lower: Room, upper: Room) -> void:
	var best := _best_ladder(lower, upper)
	if best == null:
		problem = "there is no place along a wall for a ladder between %s and %s" % [lower.id, upper.id]
		return
	best.kind = CLIMBS
	best.from = lower
	best.to = upper
	stairs.append(best)
	lower.taken.append(best.rect)
	lower.free.append(_beyond(best.rect, -best.way, LADDER_FREE.x * _large()))
	upper.taken.append(best.well)
	upper.free.append(best.top)


## The best place for a ladder, or null. It can stand along a wall of the room upstairs too, where that is smaller than the one below it, as under a steep roof.
func _best_ladder(lower: Room, upper: Room) -> Stair:
	var is_round := lower.block.is_round
	var hole := LADDER_HOLE * _large() * Vector2(1.0, LADDER_ROUND if is_round else 1.0)
	var stands: float = ladder(LADDER.lean, SMALL_LADDER.lean) + LADDER_OFF * _large()
	var middle := blocks[0].rect.get_center()
	var best: Stair
	var most := -INF
	var both := lower.rect.intersection(upper.rect.grow(0.01))
	var id := upper.id if upper.floor_number > 0 else lower.id
	var wish: String = how(id, "stair_at", "")
	var goes: String = how(id, "stair_up", "")
	if _flips:
		wish = OPPOSITE[wish] if wish in ["left", "right"] else wish
		goes = OPPOSITE[goes] if goes in ["left", "right"] else goes
	for way: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		var size := Vector2(hole.y, hole.x) if way.x != 0.0 else hole
		var room_for := both.size - size
		if room_for.x < -0.001 or room_for.y < -0.001:
			continue
		var steps := Vector2i((room_for / 0.1).ceil())
		for i in steps.x + 1:
			for j in steps.y + 1:
				var well := Rect2(both.position + Vector2(room_for.x * i / maxi(steps.x, 1), room_for.y * j / maxi(steps.y, 1)), size)
				var rect := _beyond(_beyond(well, way, 0.0), -way, stands)
				var foot := _beyond(rect, -way, LADDER_FREE.x * _large())
				var top := _beyond(well, way, LADDER_FREE.y * _large())
				if not lower.rect.grow(0.01).encloses(foot) or not upper.rect.grow(0.01).encloses(top):
					continue
				if (lower.taken + lower.free).any(func(other: Rect2) -> bool: return other.intersects(rect.grow(-0.01))) or lower.taken.any(func(other: Rect2) -> bool: return other.intersects(foot.grow(-0.01))):
					continue
				if (upper.taken + upper.free).any(func(other: Rect2) -> bool: return other.intersects(well.grow(-0.01))) or upper.taken.any(func(other: Rect2) -> bool: return other.intersects(top.grow(-0.01))):
					continue
				if _is_low(upper, top, LADDER_HIGH.x) or _is_low(upper, rect, LADDER_HIGH.x) or _is_low(lower, foot, LADDER_HIGH.y):
					continue
				var closed := ""
				var worth := 0.0
				for side: String in (["back", "front"] if way.x != 0.0 else ["left", "right"]):
					for there: Room in [upper, lower]:
						if absf(_edge(rect, side) - _edge(there.rect, side)) < 0.02:
							closed = side
							worth = 2.0 if there == upper else 3.0
				if closed.is_empty() and wish != "middle":
					continue
				if closed == wish and not wish.is_empty():
					worth += 9.0
				if closed == "front":
					worth -= 1.0
				if lower.hearth != null:
					worth += 0.12 * rect.get_center().distance_to(lower.hearth.rect.get_center())
				# Whoever gets off comes into the room, and does not stand before a wall.
				worth += 0.25 * minf((upper.rect.get_center() - well.get_center()).dot(way), 1.0)
				# And behind who climbs there is room, for them to come to it and for the camera: a round wall comes nearer there.
				worth += 0.8 * minf(absf(_edge(lower.rect, WAYS.find_key(-way)) - _edge(foot, WAYS.find_key(-way))), LADDER_BEHIND.y if is_round else LADDER_BEHIND.x)
				if is_round:
					# Along the middle of a wall the floor above ends square to it.
					worth -= 0.3 * absf((_beyond(well, way, 0.0).get_center() - middle).dot(way))
				if not goes.is_empty() and way == (WAYS[goes] as Vector2):
					worth += 6.0
				if worth > most + 0.001:
					most = worth
					best = Stair.new()
					best.rect = rect
					best.well = well
					best.way = way
					best.top = top
					best.is_free = closed.is_empty()
					best.open = -WAYS[closed] if not closed.is_empty() else Vector2(absf(way.y), absf(way.x))
	return best


## How much larger things for whoever walks here have to be on the plan: twice, in a house that is made half as large for smaller people, who have wide doors (see "doors").
func _large() -> float:
	return 1.0 if _wider == 1.0 else 2.0


## What the ladders in this house are like in one thing: [param usual], or in one that is made smaller for smaller people [param small], on its plan.
func ladder(usual: float, small: float) -> float:
	return usual if _wider == 1.0 else small * _large()


## Whether the ceiling of [param one] is lower than so many metres where somebody's head comes over [param rect].
func _is_low(one: Room, rect: Rect2, high: float) -> bool:
	var inner := rect.grow(-0.2)
	return [inner.position, inner.end, Vector2(inner.position.x, inner.end.y), Vector2(inner.end.x, inner.position.y)].any(func(at: Vector2) -> bool: return ceiling(one, at) < one.y + high)


## How far [param stair] is from the nearest wall along it, and how wide the free way beside it is, up to the next wall, chimney or stair: the narrower one, when it has one on both sides.
func beside(stair: Stair) -> Vector2:
	var to_wall := INF
	var free_way := INF
	for side: String in ["back", "front"] if stair.way.x != 0.0 else ["left", "right"]:
		var gap := absf(_edge(stair.rect, side) - _edge(stair.from.rect, side))
		to_wall = minf(to_wall, gap)
		if stair.is_ladder():
			# Or along that of the room it goes up to.
			to_wall = minf(to_wall, absf(_edge(stair.rect, side) - _edge(stair.to.rect, side)))
		if gap < 0.02:
			continue
		var way := gap
		for other in stair.from.taken:
			var between := absf(_edge(other, OPPOSITE[side]) - _edge(stair.rect, side))
			if other != stair.rect and between < way and other.intersects(_beyond(stair.rect, WAYS[side], gap)):
				way = between
		free_way = minf(free_way, way)
	return Vector2(to_wall, free_way)


## Whether [param stair] was asked to stand in the middle of its room.
func _is_meant(stair: Stair) -> bool:
	return how(stair.to.id if stair.to.floor_number > 0 else stair.from.id, "stair_at", "") == "middle"


## A stair is where whoever builds a house would put it: along a wall, with a free way beside it, and not right before the front door (#532).
func _look_at_stairs() -> void:
	for stair in stairs:
		if _is_meant(stair):
			continue
		var there := beside(stair)
		if there.x > 0.02:
			problem = "the stair to %s stands %.1f m from the nearest wall, in the middle of %s" % [stair.to.id, there.x, stair.from.id]
		elif there.y < BESIDE and not stair.is_ladder():
			problem = "beside the stair to %s there is only %.1f m of %s left" % [stair.to.id, there.y, stair.from.id]
		elif stair.from in front_door.rooms and stair.rect.intersects(_beyond(front_door.rect(), WAYS["back"], PASSAGE + WALL)):
			problem = "the %s to %s stands right before the front door" % ["ladder" if stair.is_ladder() else "stair", stair.to.id]


## What each stair is of, by the room that it was made for.
func _dress_stairs() -> void:
	for stair in stairs:
		var id := stair.to.id if stair.to.floor_number > 0 else stair.from.id
		stair.side_of = _one_of("stair_side", id, STAIR_SIDES)
		stair.rail = _one_of("stair_rail", id, RAILS)
		stair.steps_of = _one_of("stair_steps", id, STAIR_STEPS)


## What lies beyond the end of [param rect] on the way [param way], so many metres deep.
static func _beyond(rect: Rect2, way: Vector2, deep: float) -> Rect2:
	var size := Vector2(deep, rect.size.y) if way.x != 0.0 else Vector2(rect.size.x, deep)
	var from := rect.position
	if way.x > 0.0:
		from.x = rect.end.x
	elif way.x < 0.0:
		from.x -= deep
	elif way.y > 0.0:
		from.y = rect.end.y
	else:
		from.y -= deep
	return Rect2(from, size)


## A stair along the outside of the wall of [param one], with a door at its top.
func _add_outside_stair(one: Room, hand: HouseHand) -> void:
	var run: float = STEPS * TREAD
	var wish: String = how(one.id, "stair_at", "")
	if _flips and wish in ["left", "right"]:
		wish = OPPOSITE[wish]
	var goes: String = how(one.id, "stair_up", "")
	if _flips and goes in ["left", "right"]:
		goes = OPPOSITE[goes]
	for side: String in [wish] if not wish.is_empty() else ["left", "right", "back"]:
		var is_x := side in ["front", "back"]
		for turn: float in [-1.0, 1.0]:
			if not goes.is_empty() and (Vector2.RIGHT if is_x else Vector2.DOWN) * turn != (WAYS[goes] as Vector2):
				continue
			for span in _spans(one, side):
				# The door is at the far end of the flight, which begins where the wall does, or a little before it.
				var door_at := span.x + 0.85 if turn < 0.0 else span.y - 0.85
				var foot := door_at - turn * (LANDING / 2.0 + run)
				var wall := Vector2(one.block.rect.position.x, one.block.rect.end.x) if is_x else Vector2(one.block.rect.position.y, one.block.rect.end.y)
				if span.y - span.x < 1.6 or foot > wall.y + 1.6 or foot < wall.x - 1.6:
					continue
				var out: Vector2 = WAYS[side]
				var edge := _edge(one.block.rect, side) + (out.x + out.y) * WALL
				var place := func(s: float, off: float) -> Vector2: return Vector2(s, edge + (out.x + out.y) * off) if is_x else Vector2(edge + (out.x + out.y) * off, s)
				var stair := Outside.new()
				stair.room = one
				stair.side = side
				stair.hand = hand
				stair.way = (Vector2.RIGHT if is_x else Vector2.DOWN) * turn
				var a: Vector2 = place.call(foot, 0.0)
				var b: Vector2 = place.call(door_at - turn * LANDING / 2.0, LANDING_WIDE)
				stair.rect = Rect2(a, Vector2.ZERO).expand(b)
				a = place.call(door_at - turn * LANDING / 2.0, 0.0)
				b = place.call(door_at + turn * LANDING / 2.0, LANDING_WIDE)
				stair.landing = Rect2(a, Vector2.ZERO).expand(b)
				if blocks.any(func(other: Block) -> bool: return other != one.block and other.outer().grow(-0.05).intersects(stair.rect.merge(stair.landing))):
					continue
				stair.door = _add_opening("door", one, null, side, door_at, _door)
				outside_stairs.append(stair)
				return
	problem = "there is no place for a stair outside to %s" % one.id


# -- Ways -----------------------------------------------------------------------

func _open_ways() -> void:
	# What comes in at the front first, so that the rest goes round it.
	if _step("porch_room", _is_at.bind("front")).is_empty():
		_open_front()
	for step in _steps:
		if not problem.is_empty():
			return
		if step.kind == "cellar" and step.rooms.size() > 1 and room(step.rooms[1].id) != null:
			_open_between(room(step.rooms[0].id), room(step.rooms[1].id))
			continue
		if step.kind == "first_room" or step.rooms.is_empty() or step.has("unfinished") or step.kind in ["turret", "cellar"]:
			continue
		if step == _up:
			var landing := stairs[0].to
			for one in rooms:
				if one.floor_number == 1 and one.block == landing.block and one != landing and problem.is_empty() and step.rooms.any(func(data: Dictionary) -> bool: return data.id == one.id):
					_open_between(landing, one)
			continue
		for data: Dictionary in step.rooms:
			var one := room(data.id)
			if stairs.any(func(stair: Stair) -> bool: return one in [stair.from, stair.to]) and step.kind in ["roof_room", "upper_floor"] or outside_stairs.any(func(stair: Outside) -> bool: return stair.room == one):
				continue
			var older := room(step.against)
			if one.floor_number != older.floor_number or step.has("through"):
				older = room(step.get("through", ""))
				if older == null or older.floor_number != one.floor_number:
					older = room(step.against)
			if step.kind == "shed" and older.floor_number != one.floor_number:
				_open_out(one)
				continue
			# To the older room, or else to one that came with it.
			var others: Array[Room] = []
			if older.floor_number == one.floor_number:
				others.append(older)
			for sibling: Dictionary in step.rooms:
				if sibling.id != one.id and int(sibling.floor) == one.floor_number:
					others.append(room(sibling.id))
			for other in others:
				problem = ""
				_open_between(other, one)
				if problem.is_empty():
					break
			if others.is_empty():
				problem = "there is no way into %s" % one.id
			if not problem.is_empty():
				return
			if step.kind == "lean_to" and one.use in ["work", "store", "animals"] and how(one.id, "out", null) == null:
				_open_back(one)
			elif step.kind == "shed" or one.use == "animals" and (step.kind != "lean_to" or how(one.id, "out", []).is_empty()):
				_open_out(one)
			if step.kind == "porch_room":
				front_door = _add_opening("door", one, null, step.side, one.rect.get_center().x, _door)
	for one in rooms:
		for side: String in how(one.id, "out", []):
			_open_out(one, OPPOSITE[side] if _flips and side in ["left", "right"] else side)
	for i in _steps.size():
		if _is_stage(_steps[i]):
			if problem.is_empty() and _steps[i].side != "front":
				_open_out(room(_steps[i].against), _steps[i].side)
		elif _steps[i].kind == "porch" and room(_steps[i].against) != rooms[0] and problem.is_empty():
			_open_front(room(_steps[i].against), i)
		elif _steps[i].kind == "gallery" and problem.is_empty() and not (hands[i].piles and room(_steps[i].against).floor_number == 0):
			# One over the water at the height of the floor is a walkway, as all of those are.
			_add_gallery(_steps[i], i)
	for one in rooms:
		_open_hatches(one)


## Whether a porch is no more than a stage before a door, which whoever lays out the ground round the house makes (#500).
func _is_stage(step: Dictionary) -> bool:
	return step.kind == "porch" and how(step.get("against", rooms[0].id), "porch", "") == "stage"


## A front door, with a porch if the history has one there.
func _open_front(first: Room = null, porch_step := -1) -> void:
	if first == null:
		first = rooms[0]
		porch_step = _steps.find_custom(func(step: Dictionary) -> bool: return step.kind == "porch" and step.get("against", first.id) == first.id and not _is_stage(step))
	var has_porch := porch_step >= 0
	if has_porch and _steps[porch_step].get("side", "front") != "front":
		problem = "a porch stands at the front"
		return
	var ideal := (_approach.x + _approach.y) / 2.0 if first == rooms[0] and _approach.y > _approach.x else first.rect.position.x + first.rect.size.x * (0.6 if first == rooms[0] else 0.5)
	var is_wide: bool = how(first.id, "door", "") == "wide"
	var size := WIDE_DOOR if is_wide else _door
	var twin: String = how(first.id, "second_door", "")
	if built.get(first.id, {}).has("door_at"):
		ideal = first.rect.position.x + (float(how(first.id, "door_at", 0.0)) if not _flips else first.rect.size.x - float(how(first.id, "door_at", 0.0)))
	var spans := _spans(first, "front")
	var best := NAN
	var need := 1.6 if has_porch else size.x / 2.0 + 0.45
	if not twin.is_empty():
		need = size.x + 0.9
	for span in spans:
		if span.y - span.x >= 2.0 * need:
			var x := clampf(ideal, span.x + need, span.y - need)
			if is_nan(best) or absf(x - ideal) < absf(best - ideal):
				best = x
	if is_nan(best):
		problem = "there is no place for a front door"
		return
	var aside := 0.0
	if not twin.is_empty():
		aside = (size.x + 0.75) / 2.0
	var door := _add_opening("door", first, null, "front", best - aside, size)
	door.look = "wide" if is_wide else ""
	if first == rooms[0]:
		front_door = door
	if not twin.is_empty():
		_add_opening("door", first, null, "front", best + aside, size).paint = twin
	if has_porch:
		var porch := Porch.new()
		porch.rect = Rect2(best - PORCH.x * 0.58, first.rect.end.y + WALL, PORCH.x, PORCH.y)
		if how(first.id, "porch", "") == "along":
			# All along the front, under a slope of its own.
			porch.rect = Rect2(first.block.outer().position.x, first.rect.end.y + WALL, first.block.outer().size.x, PORCH.y + 0.1)
			porch.is_along = true
		porch.door = door
		porch.hand = hands[porch_step]
		porch.view = _steps[porch_step].get("view", "")
		porches.append(porch)


## A door to the garden at an end of a lean-to, where its ceiling is high.
func _open_back(one: Room) -> void:
	var lean := one.block
	var near := lean.rect.position + lean.rect.size / 2.0 - WAYS[lean.side] * (_deep(lean) / 2.0 - _door.x / 2.0 - 0.3)
	for side: String in ["left", "right"] if lean.side in ["front", "back"] else ["back", "front"]:
		var middle := near.y if side in ["left", "right"] else near.x
		for span in _spans(one, side):
			if middle - _door.x / 2.0 >= span.x and middle + _door.x / 2.0 <= span.y:
				_add_opening("door", one, null, side, middle, _door)
				return


## A door to outside, at [param at] or where there is the most room; a wide one where animals and goods go.
func _open_out(one: Room, at := "") -> void:
	var is_wide: bool = how(one.id, "door", "wide" if one.use in ["animals", "store"] else "") == "wide"
	var size := WIDE_DOOR if is_wide else _door
	if built.get(one.id, {}).has("door_size"):
		size = Vector2(how(one.id, "door_size", [])[0], how(one.id, "door_size", [])[1])
	var best := Vector2.ZERO
	var best_side := ""
	for side: String in [at] if not at.is_empty() else ["front", "right", "left", "back"]:
		if not _is_outer(one, side):
			continue
		for span in _spans(one, side):
			if span.y - span.x >= size.x + 0.5 and span.y - span.x > best.y - best.x + (0.8 if best_side == "front" else 0.0):
				best = span
				best_side = side
	if best_side.is_empty():
		problem = "there is no place for a door out of %s" % one.id
		return
	var door := _add_opening("door", one, null, best_side, (best.x + best.y) / 2.0, size)
	door.look = "wide" if is_wide else ""


## What else is in the walls of a room: a hatch, the counter of a shop, a door that was boarded up.
func _open_hatches(one: Room) -> void:
	for look: String in ["counter", "hatch", "boarded", "cupboard"]:
		var side: String = how(one.id, look, "front" if look == "counter" and one.use == "shop" else "")
		if side.is_empty():
			continue
		if _flips and side in ["left", "right"]:
			side = OPPOSITE[side]
		var size := COUNTER if look == "counter" else HATCH if look == "hatch" else CUPBOARD if look == "cupboard" else Vector3(_door.x, _door.y, 0.0)
		var best := Vector2.ZERO
		for span in _spans(one, side):
			if span.y - span.x > best.y - best.x:
				best = span
		if best.y - best.x < size.x + 0.4:
			problem = "there is no place for a %s in %s" % [look, one.id]
			return
		var middle := clampf(best.x + (best.y - best.x) * (0.5 if look != "hatch" else 0.3), best.x + size.x / 2.0 + 0.2, best.y - size.x / 2.0 - 0.2)
		if look == "cupboard":
			# It is one door with that below it.
			middle = front_door.middle
			front_door.paint = "brass"
		if look == "boarded":
			boarded.append({"room": one, "side": side, "middle": middle, "hand": one.hand})
			one.taken.append(_wall_strip(one, side, middle, size.x))
			continue
		var opening := _add_opening("window", one, null, side, middle, Vector2(size.x, size.y))
		opening.y = one.y + size.z
		opening.look = look


func _wall_strip(one: Room, side: String, middle: float, wide: float) -> Rect2:
	var edge := _edge(one.rect, side)
	if side in ["front", "back"]:
		return Rect2(middle - wide / 2.0, edge - (0.1 if side == "front" else 0.0), wide, 0.1)
	return Rect2(edge - (0.1 if side == "right" else 0.0), middle - wide / 2.0, 0.1, wide)


func _add_gallery(step: Dictionary, index: int) -> void:
	var one := room(step.against)
	if one == null or one.floor_number < 1:
		problem = "a gallery is along a room upstairs"
		return
	var side: String = step.side
	if not _is_outer(one, side):
		# One comes to it through the longest room that is on that side.
		var there := rooms.filter(func(other: Room) -> bool: return other.block == one.block and other.floor_number == one.floor_number and _is_outer(other, side))
		there.sort_custom(func(a: Room, b: Room) -> bool: return a.rect.size.dot(WAYS[side].abs().orthogonal().abs()) > b.rect.size.dot(WAYS[side].abs().orthogonal().abs()))
		if not there.is_empty():
			one = there[0]
	var is_x := side in ["front", "back"]
	# Where a flight comes up on that side, it goes on from its landing, through the longest room there is beyond it (#505).
	var flight: Outside = null
	for stair in outside_stairs:
		if stair.side == side and stair.room.block == one.block and stair.room.floor_number == one.floor_number and how(step.against, "gallery", "") == "all":
			flight = stair
	var beyond := Vector2(-INF, INF)
	if flight != null:
		var is_on := flight.way.x + flight.way.y > 0.0
		var from := _edge(flight.landing, ("right" if is_x else "front") if is_on else ("left" if is_x else "back"))
		beyond = Vector2(from, INF) if is_on else Vector2(-INF, from)
		for other in rooms:
			var middle := other.rect.get_center().x if is_x else other.rect.get_center().y
			if other.block == one.block and other.floor_number == one.floor_number and _is_outer(other, side) and middle > beyond.x and middle < beyond.y:
				one = other
				break
	var wall := Vector2(one.rect.position.x, one.rect.end.x) if is_x else Vector2(one.rect.position.y, one.rect.end.y)
	var best := Vector2.ZERO
	for span in _spans(one, side):
		if span.y - span.x > best.y - best.x:
			best = span
	if best.y - best.x < 1.7:
		problem = "there is no place for a door to the gallery of %s" % one.id
		return
	var gallery := Gallery.new()
	gallery.room = one
	gallery.side = side
	gallery.hand = hands[index]
	gallery.view = step.get("view", "")
	gallery.door = _add_opening("door", one, null, side, best.x + (best.y - best.x) * 0.36, _door)
	var out: Vector2 = WAYS[side]
	var edge := _edge(one.block.rect, side) + (out.x + out.y) * WALL
	var far := edge + (out.x + out.y) * GALLERY
	if how(step.against, "gallery", "") == "all":
		# Past the rooms beside it too, but for a bit at the end.
		wall = Vector2(one.block.outer().position.x, one.block.outer().end.x - 0.5) if is_x else Vector2(one.block.outer().position.y, one.block.outer().end.y - 0.5)
	wall = Vector2(maxf(wall.x, beyond.x), minf(wall.y, beyond.y))
	gallery.flight = flight
	gallery.rect = Rect2(wall.x, minf(edge, far), wall.y - wall.x, GALLERY) if is_x else Rect2(minf(edge, far), wall.x, GALLERY, wall.y - wall.x)
	galleries.append(gallery)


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
				if span.y - span.x < _door.x + 0.1:
					continue
				var here := _under_high_roof(older, newer, side, span, clampf(_hub(older, is_x), span.x + _door.x / 2.0 + 0.05, span.y - _door.x / 2.0 - 0.05))
				if is_nan(best) or absf(here - _hub(older, is_x)) < absf(best - _hub(older, is_x)):
					best = here
		if is_nan(best):
			continue
		_add_opening("door", older, newer, side, best, _door if older.block == newer.block else _door + Vector2(0.0, UNEVEN_FLOORS), gap)
		return
	problem = "there is no place for a door between %s and %s" % [older.id, newer.id]


## The place for a door between two rooms in [param span], as near to [param wanted] as one can stand up straight before and behind it.
func _under_high_roof(one: Room, other: Room, side: String, span: Vector2, wanted: float) -> float:
	var is_free := func(here: float) -> bool:
		for room_there: Room in [one, other]:
			var from: String = side if room_there == one else OPPOSITE[side]
			var edge: float = _edge(room_there.rect, from) - (WAYS[from].x + WAYS[from].y) * 0.4
			for aside: float in [-0.4, 0.4]:
				var at := Vector2(here + aside, edge) if side in ["front", "back"] else Vector2(edge, here + aside)
				# One goes a step up or down there too.
				if ceiling(room_there, at) < room_there.y + HEADROOM + 0.3:
					return false
		return true
	for i in 60:
		for here: float in [wanted + i * 0.1, wanted - i * 0.1]:
			if here > span.x + _door.x / 2.0 and here < span.y - _door.x / 2.0 and is_free.call(here):
				return here
	return wanted


## Where one comes from in a room: the way before the stair, or along the well, but clear of the door at its end; that is where the doors are looked for.
func _hub(one: Room, is_x: bool) -> float:
	if not _up.is_empty() and stairs[0].to == one:
		return stairs[0].rect.position.x + 1.2 if is_x else _stair_wide + PASSAGE / 2.0
	if one == rooms[0]:
		return (_approach.x + _approach.y) / 2.0 if is_x else _stair_wide + BEFORE
	return one.rect.get_center().x if is_x else one.rect.get_center().y


## Whether [param block] stands out past the older part that it joins, on [param side], so that it has a corner of its own there.
static func stands_out(block: Block, side: String) -> bool:
	var way: Vector2 = WAYS[side]
	return (_edge(block.outer(), side) - _edge(block.parent.outer(), side)) * (way.x + way.y) > 0.05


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
		if over_stair and stairs.any(func(stair: Stair) -> bool: return stair.to == one and stair.well == rect):
			continue
		# So much before the wall has to be free.
		if absf(edge - (_edge(rect, side))) < BEFORE * 0.7:
			out.append(Vector2(rect.position.x, rect.end.x) if is_x else Vector2(rect.position.y, rect.end.y))
	for opening in openings_of(one):
		if (opening.along == "x") == is_x and absf(opening.at - edge) < WALL and absf(opening.y - one.y) < STOREY * 0.6:
			var more := 0.3 if opening.kind == "door" else 0.45
			out.append(Vector2(opening.middle - opening.wide / 2.0 - more, opening.middle + opening.wide / 2.0 + more))
	for other in blocks:
		if other.host != null or other == one.block or behind != null and other == behind.block:
			continue
		var rect := other.outer()
		if rect.intersects(Rect2(one.rect.position + way * (WALL + 0.1), one.rect.size)) and _covers(other, one, side):
			out.append(Vector2(rect.position.x, rect.end.x) if is_x else Vector2(rect.position.y, rect.end.y))
	for other in rooms:
		if other != one and other != behind and other.block == one.block and other.floor_number == one.floor_number and other.rect.intersects(Rect2(one.rect.position + way * (WALL + 0.05), one.rect.size)):
			var span := Vector2(other.rect.position.x, other.rect.end.x) if is_x else Vector2(other.rect.position.y, other.rect.end.y)
			if absf(_edge(other.rect, OPPOSITE[side]) - edge) < WALL + 0.02:
				out.append(span)
	for stair in outside_stairs:
		if stair.room.block == one.block and stair.side == side and one.floor_number < stair.room.floor_number and (behind == null or behind.block != one.block):
			# Under it there is a door nor a window, but between two rooms it is in nobody's way.
			var there := stair.rect.merge(stair.landing)
			out.append(Vector2(there.position.x, there.end.x) if is_x else Vector2(there.position.y, there.end.y))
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
	if other.floors > one.floor_number and other.low <= one.floor_number:
		return true
	if other.low > one.floor_number:
		return false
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
	var hinge: String = how(into.id, "hinge", "")
	if not hinge.is_empty():
		# As who goes in sees it: where the leaf would shut off the foot of a stair in the corner behind it (#505).
		var way: Vector2 = -WAYS[side_of_into]
		opening.hinge_high = (-way.y + way.x > 0.0) == ((hinge == "right") != _flips)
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
		if one.is_bare or one.floor_number < 0:
			continue
		var kind: Array = WINDOWS[one.use]
		var size: Vector2 = kind[0] * one.hand.window * float(how(one.id, "window", 1.0))
		var left: int = how(one.id, "windows", kind[1])
		_add_dormers(one)
		for side: String in how(one.id, "windows_at", ["front", "right", "left", "back"]):
			if _flips and built.get(one.id, {}).has("windows_at") and side in ["left", "right"]:
				side = OPPOSITE[side]
			for span in _spans(one, side, null, true):
				var long := span.y - span.x
				if left <= 0 or long < size.x + 0.5 or not _is_outer(one, side):
					continue
				var count := 2 if long > 2.0 * size.x + 2.6 and left > 1 and one.use in ["living", "shop", "work"] else 1
				for i in count:
					var own := (size * Vector2(1.0 + WINDOW_SIZE * _rng.randf_range(-1.0, 1.0), 1.0 + WINDOW_SIZE * 0.7 * _rng.randf_range(-1.0, 1.0))).snappedf(0.01)
					var sill := one.y + float(how(one.id, "sill", SILLS[mini(one.floor_number, 1)])) + WINDOW_UP * _rng.randf_range(-0.8, 1.0)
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


## Windows in the slope of the roof, in a wall of their own that stands on the thatch.
func _add_dormers(one: Room) -> void:
	var asked: Dictionary = how(one.id, "dormers", {})
	for asked_side: String in asked:
		var side: String = OPPOSITE[asked_side] if _flips and asked_side in ["left", "right"] else asked_side
		var spans := _spans(one, side)
		for i in int(asked[asked_side]):
			var wall := Vector2(one.rect.position.x, one.rect.end.x) if side in ["front", "back"] else Vector2(one.rect.position.y, one.rect.end.y)
			var middle := lerpf(wall.x, wall.y, (i + 0.5) / int(asked[asked_side])) + 0.3 * _rng.randf_range(-1.0, 1.0)
			for span in spans:
				if middle - DORMER.x / 2.0 - 0.3 < span.x or middle + DORMER.x / 2.0 + 0.3 > span.y:
					continue
				var dormer := _add_opening("window", one, null, side, middle, Vector2(DORMER.x, DORMER.y - ROOF_KNEE - 0.04), DORMER_OUT)
				dormer.y = one.y + ROOF_KNEE + 0.04
				dormer.look = "dormer"
				break


func _is_outer(one: Room, side: String) -> bool:
	return absf(_edge(one.rect, side) - _edge(one.block.rect, side)) < 0.01


## Finds each room's furniture a place where it is in nobody's way: beds with their head to a wall, the rest along one.
func _place_furniture() -> void:
	for one in rooms:
		if one.is_bare:
			continue
		var wanted: Array = []
		for i in one.sleeps:
			# A pair shares one, with room for a child.
			if one.sleeps >= 2 and i == 0:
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
	var turn := func(way: Vector2) -> Vector2: return Vector2(-way.x, way.y) if _flips else way
	var other_side := func(side: String) -> String: return OPPOSITE[side] if _flips and side in ["left", "right"] else side
	for block in blocks:
		block.rect = move.call(block.rect)
		if _flips:
			block.side = OPPOSITE[block.side] if block.side in ["left", "right"] else block.side
			block.ridge = OPPOSITE[block.ridge] if block.ridge in ["left", "right"] else block.ridge
			if block.is_along_x():
				block.hips = Vector2(block.hips.y, block.hips.x)
				block.rounds.reverse()
	for one in rooms:
		one.rect = move.call(one.rect)
		one.taken.assign(one.taken.map(move))
		one.breasts.assign(one.breasts.map(move))
		one.free.assign(one.free.map(move))
		for thing in one.furniture:
			thing.rect = move.call(thing.rect)
	for hearth in hearths:
		hearth.rect = move.call(hearth.rect)
		hearth.side = other_side.call(hearth.side)
	for stair in stairs:
		stair.rect = move.call(stair.rect)
		stair.well = move.call(stair.well)
		stair.top = move.call(stair.top)
		stair.way = turn.call(stair.way)
		stair.open = turn.call(stair.open)
	for stair in outside_stairs:
		stair.rect = move.call(stair.rect)
		stair.landing = move.call(stair.landing)
		stair.way = turn.call(stair.way)
		stair.side = other_side.call(stair.side)
	for porch in porches:
		porch.rect = move.call(porch.rect)
	for gallery in galleries:
		gallery.rect = move.call(gallery.rect)
		gallery.side = other_side.call(gallery.side)
	for one in boarded:
		var is_x: bool = one.side in ["front", "back"]
		one.middle = (one.middle - middle.x) * (-1.0 if _flips else 1.0) if is_x else one.middle - middle.y
		one.side = other_side.call(one.side)
	for one in lifts:
		one.at = turn.call(one.at - middle)
		one.out = turn.call(one.out)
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
	for stair in stairs:
		var there := beside(stair)
		lines.append("%s from %s to %s: %.2f m from the nearest wall, %.2f m free beside it" % ["ladder" if stair.is_ladder() else "stair", stair.from.id, stair.to.id, there.x, there.y])
	return "\n".join(lines)
