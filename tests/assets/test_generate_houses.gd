extends GutTest
## The tool that builds the houses, tools/generate_houses.gd with tools/houses/ (#492, #494; docs/design/houses.md), on small histories of its own. Of the houses in data/houses/ it makes only the
## plans, which takes no time: that one can reach each of their rooms, open each door, and has the room for what is done there.
##
## - The same history and seed give the same house, light and all; another history gives another one, and what it can't build yet it refuses with a reason.
## - One can go everywhere: every room has a way to it, the doors and the way before them are free, and the furniture has its place where it is in nobody's way.
## - The roof is closed where an addition meets the old house: who looks up from a room sees out through a window or a door only, who looks at it from outside never sees into a room or the
##   back of anything, and no thatch is in a room.
## - A wall has a thickness, and a window is at the same place on both sides of it.
## - Each other kind of addition is where it belongs, and what a house is made of shows, whatever its shape is.
## - A chimney has a breast in each room that it goes through, and nothing of itself comes through that (#557); a part that is higher than the older one has a wall over the roof of that, and two walls of boards end behind the post in their corner.
## - Where the walls bow, as in a house that was built as a boat, the doors and the boards under the stair are bent with them, and nothing gapes.
## - Nothing of the outside of the older part comes through the plaster of a room that stands against it, and the frame of a door between them is seen whole from both sides, straight or bowed.
## - No part is square with another, and each looks as old as its year in the history says; the floor above sags at the corner that the history names.

const GenerateHouses := preload("res://tools/generate_houses.gd")
const HousePlan := preload("res://tools/houses/house_plan.gd")
const HouseShape := preload("res://tools/houses/house_shape.gd")
const HouseRoof := preload("res://tools/houses/house_roof.gd")
const HouseSkin := preload("res://tools/houses/house_skin.gd")
const HouseHand := preload("res://tools/houses/house_hand.gd")
const HouseStones := preload("res://tools/houses/house_stones.gd")
const HouseLight := preload("res://tools/houses/house_light.gd")
const SEED := 11
## One room, and a lean-to.
const SMALL: Array[Dictionary] = [
	{"kind": "first_room", "years_ago": 60, "rooms": [{"id": "room", "name": "the room", "floor": 0, "use": "living", "hearth": true, "sleeps": ["a"]}]},
	{"kind": "lean_to", "years_ago": 20, "side": "back", "against": "room", "rooms": [{"id": "shed", "name": "the shed", "floor": 0, "use": "store"}]},
]
## Every kind of addition that it knows but the bay, with the wing to the left.
const LARGE: Array[Dictionary] = [
	{"kind": "first_room", "years_ago": 90, "rooms": [{"id": "hall", "name": "the hall", "floor": 0, "use": "living", "hearth": true}]},
	{"kind": "lean_to", "years_ago": 50, "side": "back", "against": "hall", "rooms": [{"id": "dairy", "name": "the dairy", "floor": 0, "use": "work", "hearth": true}]},
	{"kind": "upper_floor", "years_ago": 30, "against": "hall", "sags": "front_right", "stair": {"kind": "inside", "from": "hall"}, "rooms": [
		{"id": "top", "name": "the landing", "floor": 1, "use": "passage"},
		{"id": "old", "name": "the old room", "floor": 1, "use": "bedroom", "sleeps": ["a", "b"]},
		{"id": "new", "name": "the new room", "floor": 1, "use": "bedroom", "sleeps": ["c"]}]},
	{"kind": "wing", "years_ago": 5, "side": "left", "against": "hall", "through": "top", "rooms": [
		{"id": "below", "name": "the room below", "floor": 0, "use": "guests"}, {"id": "above", "name": "the room above", "floor": 1, "use": "bedroom", "sleeps": ["d", "e"]}]},
	{"kind": "porch", "years_ago": 2, "side": "front", "against": "hall", "view": "the pond", "rooms": []},
]
## What LARGE has not: a round end, a tower on the roof, a room in the roof by a ladder and one by a stair on the outside, a cellar, a shed and a room over a gate.
const ODD: Array[Dictionary] = [
	{"kind": "first_room", "years_ago": 70, "rooms": [{"id": "hall", "name": "the hall", "floor": 0, "use": "living", "hearth": true}]},
	{"kind": "roof_room", "years_ago": 40, "against": "hall", "stair": {"kind": "ladder", "from": "hall"}, "rooms": [{"id": "roof", "name": "the room in the roof", "floor": 1, "use": "bedroom", "sleeps": ["a"]}]},
	{"kind": "turret", "years_ago": 20, "against": "roof", "stair": {"kind": "ladder", "from": "roof"}, "rooms": [{"id": "tower", "name": "the tower", "floor": 2, "use": "work"}]},
	{"kind": "shed", "years_ago": 10, "side": "back", "against": "hall", "built_of": {"walls": "fieldstone", "roof": "slate"}, "rooms": [{"id": "barn", "name": "the barn", "floor": 0, "use": "animals"}]},
]
const ODD_BUILT := {"hall": {"ends": {"left": "round"}, "chimney": "round"}, "roof": {"dormers": {"front": 1}}, "barn": {"door": "wide"}, "tower": {"stair_at": "middle"}}
const TALL: Array[Dictionary] = [
	{"kind": "first_room", "years_ago": 60, "rooms": [{"id": "hall", "name": "the hall", "floor": 0, "use": "living", "hearth": true}]},
	{"kind": "cellar", "years_ago": 50, "against": "hall", "stair": {"kind": "inside", "from": "hall"}, "rooms": [{"id": "cellar", "name": "the cellar", "floor": -1, "use": "store"}]},
	{"kind": "upper_floor", "years_ago": 30, "against": "hall", "stair": {"kind": "outside", "from": "hall"}, "rooms": [{"id": "up", "name": "the room upstairs", "floor": 1, "use": "bedroom", "sleeps": ["a"]}]},
	{"kind": "gallery", "years_ago": 20, "side": "front", "against": "up", "view": "the pond", "rooms": []},
	{"kind": "gate_room", "years_ago": 9, "side": "right", "against": "hall", "through": "up", "rooms": [{"id": "gate", "name": "the room over the gate", "floor": 1, "use": "bedroom", "sleeps": ["b"]}]},
]
## A house whose wing, of stone and slate, stands out past it in front, with a tower on the corner of that.
const STONE: Array[Dictionary] = [
	{"kind": "first_room", "years_ago": 60, "rooms": [{"id": "hall", "name": "the hall", "floor": 0, "use": "living", "hearth": true}]},
	{"kind": "upper_floor", "years_ago": 40, "against": "hall", "stair": {"kind": "inside", "from": "hall"}, "rooms": [{"id": "up", "name": "the room upstairs", "floor": 1, "use": "bedroom", "sleeps": ["a"]}]},
	{"kind": "wing", "years_ago": 20, "side": "left", "against": "hall", "built_of": {"walls": "fieldstone", "roof": "slate"}, "rooms": [{"id": "works", "name": "the works", "floor": 0, "use": "work", "hearth": true}]},
	{"kind": "turret", "years_ago": 10, "against": "works", "built_of": {"walls": "fieldstone", "roof": "slate"}, "stair": {"kind": "inside", "from": "works"}, "rooms": [{"id": "loft", "name": "the loft", "floor": 1, "use": "work"}]},
]
const STONE_BUILT := {"works": {"deep": 6.4, "from": 0.3, "long": 7.4, "walls": 2.75, "out": ["front"], "hearth_at": "front"}, "loft": {"corner": "back_left", "long": 3.9, "walls": 2.5, "pitch": 1.7, "windows": 0}}
const BAY := {"kind": "bay", "years_ago": 10, "side": "right", "against": "room", "rooms": [{"id": "end", "name": "the end", "floor": 0, "use": "bedroom", "sleeps": ["b"]}]}

var _shapes := {}


func _shape(history: Array) -> HouseShape:
	if not _shapes.has(history):
		_shapes[history] = HouseShape.new(HousePlan.of(history, SEED, ODD_BUILT if history == ODD else STONE_BUILT if history == STONE else {}), SEED)
	return _shapes[history]


## A number that changes with anything in [param house].
static func _sum_of(house: House) -> int:
	var parts := [house.rooms, house.stairs]
	for node: Node in [house] + house.find_children("*", "", true, false):
		parts.append(node.name)
		if node is Node3D:
			parts.append(node.transform)
		if node is MeshInstance3D:
			for i in node.mesh.get_surface_count():
				parts.append(node.mesh.surface_get_arrays(i))
	return hash(parts)


static func _wall_mesh(shape: HouseShape) -> TriangleMesh:
	var mesh := TriangleMesh.new()
	mesh.create_from_faces(shape.skin.shade)
	return mesh


# -- The same, and another --------------------------------------------------------

func test_the_same_history_and_seed_give_the_same_house() -> void:
	var sums := []
	for number: int in [SEED, SEED, SEED + 1]:
		var made := GenerateHouses.make({"seed": number, "history": SMALL}, 8)
		assert_not_null(made[0], made[1])
		autofree(made[0])
		sums.append(_sum_of(made[0]))
	assert_eq(sums[0], sums[1])
	assert_ne(sums[0], sums[2], "another seed is another house")


func test_another_history_gives_another_house() -> void:
	var ids := func(history: Array) -> Array: return HousePlan.of(history, SEED).rooms.map(func(room: HousePlan.Room) -> String: return room.id)
	assert_eq(ids.call(SMALL), ["room", "shed"])
	assert_eq(ids.call(LARGE), ["hall", "top", "old", "new", "dairy", "below", "above"])
	assert_eq(ids.call([SMALL[0], BAY]), ["room", "end"])
	assert_eq(HousePlan.of(LARGE, SEED).stairs.size(), 1)
	assert_eq(HousePlan.of(SMALL, SEED).stairs.size(), 0)
	assert_eq(HousePlan.of(LARGE, SEED).porches.size(), 1)


func test_a_wing_is_at_its_side() -> void:
	for side: String in ["left", "right"]:
		var history := LARGE.duplicate(true)
		history[3].side = side
		var plan: HousePlan = HousePlan.of(history, SEED)
		assert_eq(plan.problem, "")
		assert_eq(signf(plan.room("below").rect.get_center().x), -1.0 if side == "left" else 1.0, side)
		assert_eq(plan.rooms[0].rect.get_center(), Vector2.ZERO, "the first room is in the middle")
		assert_gt(plan.front_door.at, 0.0, "the front door is at the front")


func test_it_refuses_what_it_can_not_build() -> void:
	var tower := {"kind": "tower", "side": "left", "against": "room", "rooms": []}
	var lost := BAY.duplicate(true)
	lost.against = "nowhere"
	# With no stair, nobody could come into it.
	var shut := ODD[1].duplicate(true)
	shut.erase("stair")
	shut.against = "room"
	for history: Array in [[], [BAY], [SMALL[0], tower], [SMALL[0], lost], [SMALL[0], shut]]:
		assert_ne(HousePlan.of(history, SEED).problem, "", str(history).left(80))
	for data: Dictionary in [{"history": SMALL, "hearths": "sometimes"}, {"town": "honeywell", "household": "nobody"}, {"history": []}]:
		var made := GenerateHouses.make(data, 0)
		assert_null(made[0])
		assert_ne(made[1], "")


# -- The plan ---------------------------------------------------------------------

## The rooms of [param plan] that one can come to from before the front door, by the doors that have ground, a stair or a floor before them, and by the stairs.
static func _reached(plan: HousePlan) -> Array[HousePlan.Room]:
	var seen: Array[HousePlan.Room] = []
	for opening in plan.openings:
		if opening.kind == "door" and opening.is_outside() and (opening.y < 1.0 or plan.outside_stairs.any(func(stair: HousePlan.Outside) -> bool: return stair.door == opening)):
			seen.append(opening.rooms[0] if opening.rooms[0] != null else opening.rooms[1])
	for room in seen:
		for opening in plan.openings_of(room):
			for other in opening.rooms:
				if opening.kind == "door" and other != null and other not in seen:
					seen.append(other)
		for stair in plan.stairs:
			if room in [stair.from, stair.to]:
				for other: HousePlan.Room in [stair.from, stair.to]:
					if other not in seen:
						seen.append(other)
	return seen


## What is wrong with [param plan] for who lives there: a room without a way to it, a door that is too small or that doesn't open, a piece of furniture in the way.
static func _wrong(plan: HousePlan) -> PackedStringArray:
	if not plan.problem.is_empty():
		return [plan.problem]
	var wrong := PackedStringArray()
	var reached := _reached(plan)
	for room in plan.rooms:
		if room.is_bare:
			continue
		if room not in reached:
			wrong.append("no way to %s" % room.id)
		if room.use.is_empty():
			wrong.append("nobody knows what %s is for" % room.id)
		for i in room.furniture.size():
			var rect: Rect2 = room.furniture[i].rect
			var called := "%s in %s" % [room.furniture[i].for, room.id]
			if not room.rect.grow(0.01).encloses(rect):
				wrong.append("%s goes through a wall" % called)
			for other: Rect2 in room.free + room.taken + room.furniture.slice(0, i).map(func(one: Dictionary) -> Rect2: return one.rect):
				if rect.grow(-0.02).intersects(other):
					wrong.append("%s is in the way" % called)
	if plan.front_door not in plan.openings or not plan.front_door.is_outside():
		wrong.append("no front door")
	for door in plan.openings:
		if door.kind != "door":
			continue
		var called := "the door at %s" % door.place(door.middle)
		if door.wide < HousePlan.DOOR.x or door.high < HousePlan.DOOR.y:
			wrong.append("%s is too small" % called)
		for inside in door.rooms:
			var way := (Vector2.DOWN if door.along == "x" else Vector2.RIGHT) * (1.0 if inside == door.rooms[1] else -1.0)
			var aside := Vector2(way.y, way.x).abs() * 0.3
			if inside != null and [-1.0, 1.0].any(func(off: float) -> bool: return plan.ceiling(inside, door.place(door.middle) + way * (door.thick / 2.0 + 0.4) + aside * off) < inside.y + 2.5):
				wrong.append("one hits one's head at %s in %s" % [called, inside.id])
		# Where its leaf turns nothing stands: the chimney, a stair or a bed. It only opens to the outside when that can't be in the room (#542).
		var into := door.rooms[door.into]
		if into == null:
			if not plan._is_before(door, 1 - door.into):
				wrong.append("%s opens to the outside" % called)
			continue
		if plan._is_before(door, door.into):
			wrong.append("%s opens against a hearth or a stair" % called)
		var before := (Vector2.DOWN if door.along == "x" else Vector2.RIGHT) * (1.0 if door.into == 1 else -1.0)
		var free := Rect2(door.place(door.middle) + before * (door.thick / 2.0 + 0.45) - Vector2.ONE * 0.4, Vector2.ONE * 0.8)
		if (into.taken + into.furniture.map(func(one: Dictionary) -> Rect2: return one.rect)).any(func(rect: Rect2) -> bool: return rect.grow(-0.03).intersects(free)):
			wrong.append("something stands behind %s" % called)
	return wrong


func test_one_can_go_everywhere_and_nothing_is_in_the_way() -> void:
	for history: Array in [SMALL, LARGE, [SMALL[0], BAY], ODD, TALL]:
		for number in 4:
			assert_eq(_wrong(HousePlan.of(history, SEED + number, ODD_BUILT if history == ODD else {})), PackedStringArray(), "%s, seed %d" % [history[-1].kind, SEED + number])


## The one test that looks at the houses of a town (#494 asks for it), and only at their plans.
func test_the_plan_of_each_house_that_is_described_works_for_who_lives_there() -> void:
	var files := Array(DirAccess.get_files_at("res://data/houses")).filter(func(file: String) -> bool: return file.ends_with(".json"))
	assert_gt(files.size(), 12)
	for file: String in files:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/houses/" + file))
		var town: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/towns/%s.json" % data.town))
		var household: Dictionary = town.households.filter(func(one: Dictionary) -> bool: return one.id == data.household)[0]
		var plan: HousePlan = HousePlan.of(household.house.history, int(data.seed), data.get("built", {}), town.get("builds_with", {}))
		assert_eq(_wrong(plan), PackedStringArray(), file)
		assert_eq(HouseShape.gap_in(plan), "", "%s: walls all round" % file)
		var described: Array = household.house.history.reduce(func(sum: Array, step: Dictionary) -> Array: return sum + step.rooms, [])
		for room: Dictionary in described:
			var built := plan.room(room.id)
			assert_not_null(built, "%s has %s" % [file, room.id])
			if built == null or built.is_bare:
				continue
			var things := built.furniture.map(func(one: Dictionary) -> String: return one.for)
			if not room.get("sleeps", []).is_empty():
				assert_true("bed" in things, "%s: room for a bed in %s" % [file, room.id])
			if room.use != "passage":
				assert_gt(things.size(), 0, "%s: room for something along the walls of %s" % [file, room.id])


func _loft(built: Dictionary) -> HousePlan:
	return HousePlan.of([SMALL[0], {"kind": "roof_room", "years_ago": 10, "against": "room", "stair": {"kind": "ladder", "from": "room"}, "rooms": [{"id": "loft", "name": "the loft", "floor": 1, "use": "bedroom", "sleeps": ["a"]}]}], SEED, built)


func test_a_stair_goes_along_a_wall_and_never_through_the_middle_of_a_room() -> void:
	# A low house, where the only place under the ridge that is high enough was the middle of the room (#532).
	var low := {"deep": 5.4, "long": 7.6, "pitch": 1.3, "walls": 2.6}
	for at: String in ["left", "right"]:
		for up: String in ["back", "front"]:
			var plan := _loft({"room": low, "loft": {"stair_at": at, "stair_up": up}, "house": {"hearth_side": "right" if at == "left" else "left"}})
			assert_eq(_wrong(plan), PackedStringArray(), "%s, up to the %s" % [at, up])
			var stair := plan.stairs[0]
			assert_eq(stair.way, HousePlan.WAYS[up], "%s, up to the %s" % [at, up])
			assert_almost_eq(HousePlan._edge(stair.rect, at), HousePlan._edge(stair.from.rect, at), 0.01, "along the wall at the %s" % at)
			assert_gt(plan.ceiling(stair.to, stair.top.get_center()), stair.to.y + 2.5, "the tallest can stand where it comes up")
			var foot := HousePlan._beyond(stair.rect, -stair.way, HousePlan.TURN.w)
			assert_true(stair.well.grow(0.01).encloses(foot), "their head is free at the first step")
			assert_string_contains(plan.describe(), "0.00 m from the nearest wall")
	# Round it the roof slopes down at both ends too, so there is no place along a wall; and that is only right for who says so.
	low.ends = {"left": "hip", "right": "hip"}
	assert_string_contains(_loft({"room": low}).problem, "no place along a wall")
	var meant := _loft({"room": low, "loft": {"stair_at": "middle"}})
	assert_eq(_wrong(meant), PackedStringArray())
	assert_true(meant.stairs[0].is_free)
	assert_gt(meant.beside(meant.stairs[0]).x, 1.0)


func test_when_a_stair_is_moved_the_rest_of_the_house_stays_as_it_was() -> void:
	# With windows only in front, where neither stair is.
	var middle := {"room": {"deep": 5.4, "long": 7.6, "pitch": 1.3, "walls": 2.6, "windows": 2}, "loft": {"stair_at": "middle"}}
	var moved := middle.duplicate(true)
	moved.loft = {"stair_at": "right", "stair_up": "front"}
	var history: Array = _loft(middle)._steps
	assert_null(HousePlan.before(history, SEED, moved), "nobody says that it was elsewhere")
	moved.loft.stair_was = "middle"
	var was: HousePlan = HousePlan.before(history, SEED, moved)
	assert_eq(moved.loft.stair_at, "right", "what describes the house stays as it is")
	assert_eq(was.stairs[0].rect, _loft(middle).stairs[0].rect)
	assert_true(was.stairs[0].is_free)
	var plan := _loft(moved)
	assert_eq(_wrong(plan), PackedStringArray())
	assert_ne(plan.stairs[0].rect, was.stairs[0].rect)
	var old := HouseShape.new(was, SEED)
	var new := HouseShape.new(plan, SEED, 1.0, was)
	var careless := HouseShape.new(plan, SEED)
	for name: String in ["outside/timber", "outside/stone", "outside/thatch", "inside/stone"]:
		assert_eq(new.skin.surfaces[name].vertices, old.skin.surfaces[name].vertices, "%s is where it was" % name)
	assert_ne(careless.skin.surfaces["outside/stone"].vertices, old.skin.surfaces["outside/stone"].vertices, "without that each stone is another one")


func test_a_stair_that_is_in_the_way_is_refused() -> void:
	var plan := _loft({"room": {"deep": 5.4, "long": 7.6, "pitch": 1.3, "walls": 2.6}})
	assert_eq(plan.problem, "")
	var stair := plan.stairs[0]
	var room := stair.from.rect
	stair.rect.position = room.get_center() - stair.rect.size / 2.0
	plan._look_at_stairs()
	assert_string_contains(plan.problem, "in the middle of room")
	# Along the front wall, right where one comes in.
	plan.problem = ""
	stair.way = Vector2.RIGHT
	stair.rect = Rect2(plan.front_door.middle - 0.9, room.end.y - 1.12, 1.8, 1.12)
	plan._look_at_stairs()
	assert_string_contains(plan.problem, "before the front door")
	# And in a passage that it fills.
	plan.problem = ""
	stair.rect = Rect2(room.position.x + 0.5, room.position.y, 1.8, 1.12)
	stair.from.taken.assign([stair.rect, Rect2(room.position.x, room.position.y + 2.0, 3.0, 0.5)])
	plan._look_at_stairs()
	assert_string_contains(plan.problem, "only 0.9 m")


## How much of the floor below and above nobody can use for anything else: the stair and the hole, and where one comes to it and off it.
static func _taken(plan: HousePlan) -> Vector2:
	var sum := func(room: HousePlan.Room) -> float: return (room.taken + room.free).reduce(func(all: float, rect: Rect2) -> float: return all + rect.get_area(), 0.0)
	return Vector2(sum.call(plan.stairs[0].from), sum.call(plan.stairs[0].to))


func test_a_ladder_that_one_climbs_takes_less_floor_than_a_steep_stair() -> void:
	# (#585)
	var low := {"deep": 5.4, "long": 7.6, "pitch": 1.3, "walls": 2.6}
	var stair := _loft({"room": low, "loft": {"stair_at": "left", "stair_up": "back"}, "house": {"hearth_side": "right"}})
	assert_eq(stair.stairs[0].kind, "ladder", "what the records call a ladder is a steep stair")
	var plan := _loft({"room": low, "loft": {"stair_at": "left", "stair_up": "back", "climbs": true}, "house": {"hearth_side": "right"}})
	assert_eq(_wrong(plan), PackedStringArray())
	var ladder := plan.stairs[0]
	assert_true(ladder.is_ladder())
	assert_eq(ladder.way, HousePlan.WAYS.back)
	assert_almost_eq(minf(absf(HousePlan._edge(ladder.rect, "left") - ladder.from.rect.position.x), absf(HousePlan._edge(ladder.rect, "left") - ladder.to.rect.position.x)), 0.0, 0.01, "along the wall that is said")
	assert_gt(plan.ceiling(ladder.to, ladder.top.get_center()), ladder.to.y + HousePlan.LADDER_HIGH.x)
	assert_lt(_taken(plan).x, _taken(stair).x - 1.0, "below")
	assert_lt(_taken(plan).y, _taken(stair).y - 1.0, "above")
	# But one stands upright at its top too, and it goes to a room that had a stair inside.
	assert_string_contains(_loft({"room": low.merged({"pitch": 0.6}, true), "loft": {"climbs": true}}).problem, "no place along a wall for a ladder between room and loft")
	assert_string_contains((HousePlan.of(SMALL, SEED, {"shed": {"climbs": true}}) as HousePlan).problem, "no ladder to shed")


func test_a_ladder_in_a_house_can_be_climbed() -> void:
	var built := {"room": {"deep": 5.4, "long": 7.6, "pitch": 1.3, "walls": 2.6}, "loft": {"climbs": true}}
	var houses: Array[House] = []
	for more: Dictionary in [{"built": built}, {"built": {"room": {"deep": 8.0, "long": 9.6, "pitch": 1.5, "walls": 2.8}, "loft": {"climbs": true}, "house": {"doors": 1.28}}, "scale": 0.5}]:
		var made := GenerateHouses.make({"seed": SEED, "history": _loft({})._steps, "hearths": "never"}.merged(more), 0)
		assert_not_null(made[0], made[1])
		houses.append(autofree(made[0]))
	for house in houses:
		var stair := house.stairs[0]
		var ladder: Ladder = house.get_node(^"Ladders/Ladder")
		assert_true(stair.climbs)
		assert_almost_eq(ladder.height, (stair.top as Vector3).y - (stair.foot as Vector3).y, 0.001)
		assert_false(ladder.shows, "the rooms' own mesh has it, with their light")
		var off := ladder.transform.affine_inverse()
		assert_almost_eq((off * (stair.foot as Vector3)).x, 0.0, 0.001, "one stands right before it")
		assert_lt((off * (stair.top as Vector3)).z, -ladder.lean - 0.2, "and comes off behind it")
		var rail: StaticBody3D = house.get_node(^"Ladders/Rail")
		assert_eq(rail.collision_layer, Ladder.LAYER, "the rail stops no camera")
		var faces := ((rail.get_node(^"Shape") as CollisionShape3D).shape as ConcavePolygonShape3D).get_faces()
		var mesh := TriangleMesh.new()
		mesh.create_from_faces(faces)
		var hole := ladder.transform * Vector3(0.0, ladder.height + 0.3, 0.1)
		assert_false(mesh.intersect_segment(hole, hole + ladder.basis.z * 1.5).is_empty(), "it is behind who comes up")
		assert_true(mesh.intersect_segment(hole, hole - ladder.basis.z * 1.5).is_empty(), "and not where they get off")
	assert_almost_eq((houses[1].get_node(^"Ladders/Ladder") as Ladder).width, HousePlan.SMALL_LADDER.width, 0.001, "gnomes have a small one")


func test_a_bedroom_has_a_place_for_a_bed() -> void:
	var large: HousePlan = HousePlan.of(LARGE, SEED)
	for id: String in ["old", "new", "above", "below"]:
		assert_true(large.room(id).furniture.any(func(one: Dictionary) -> bool: return one.for == "bed"), "%s has a place for a bed" % id)


# -- The walls and the roof ---------------------------------------------------------

func test_the_roof_is_closed_from_outside() -> void:
	for history: Array in [SMALL, LARGE, ODD]:
		var shape := _shape(history)
		var mesh := _wall_mesh(shape)
		var bounds := shape.plan.blocks[0].outer()
		for block in shape.plan.blocks:
			bounds = bounds.merge(block.outer())
		var holes := _holes(shape)
		var wrong := []
		var hits := 0
		for i in 40:
			for j in 40:
				var at := bounds.position + bounds.size * Vector2(i + 0.5, j + 0.5) / 40.0
				for way: Vector3 in [Vector3.DOWN, Vector3(1, -1, 0.2), Vector3(-1, -1, -0.2), Vector3(0.2, -1, 1), Vector3(-0.2, -1, -1)]:
					way = way.normalized()
					# Aimed at the height of the walls' tops.
					var from := Vector3(at.x, 3.0, at.y) - way * 15.0
					var hit := mesh.intersect_ray(from, way)
					if hit.is_empty() or holes.any(func(hole: AABB) -> bool: return hole.intersects_segment(from, hit.position + way * 0.1) != null):
						continue
					hits += 1
					var face: int = hit.face_index
					var a := shape.skin.shade[face * 3]
					var normal := (shape.skin.shade[face * 3 + 2] - a).cross(shape.skin.shade[face * 3 + 1] - a)
					if shape.skin.shade_of[face].begins_with("outside") and normal.dot(way) > 0.0:
						# The thatch turns over itself where two of its edges meet; it is closed when its front is right behind that.
						var behind := mesh.intersect_ray(hit.position + way * 0.001, way)
						if not behind.is_empty() and shape.skin.shade_of[behind.face_index].begins_with("outside") and behind.position.distance_to(hit.position) < 0.15:
							continue
					if not shape.skin.shade_of[face].begins_with("outside") or normal.dot(way) > 0.0:
						wrong.append([shape.skin.shade_of[face], (hit.position as Vector3).snappedf(0.01)])
		assert_gt(hits, 4000)
		assert_eq(wrong.size(), 0, "a hole in the roof: %s" % str(wrong.slice(0, 4)))


## Where one can see through: the windows, the doors and the chimneys.
static func _holes(shape: HouseShape) -> Array[AABB]:
	var holes: Array[AABB] = []
	for opening in shape.plan.openings:
		var rect := opening.rect()
		var hole := AABB(shape.skin.bend(Vector3(rect.position.x, opening.y, rect.position.y)), Vector3.ZERO)
		for corner: Vector2 in [rect.position, rect.end, Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y)]:
			for y: float in [opening.y, opening.y + opening.high]:
				hole = hole.expand(shape.skin.bend(Vector3(corner.x, y, corner.y)))
		holes.append(hole.grow(0.12))
	for fire in shape.fires:
		holes.append(AABB(shape.skin.bend(fire.origin) - Vector3(0.7, 0.4, 0.7), Vector3(1.4, 12.0, 1.4)).grow(0.2))
	return holes


func test_the_roof_is_closed_from_the_rooms() -> void:
	for history: Array in [SMALL, LARGE, ODD]:
		var shape := _shape(history)
		var mesh := _wall_mesh(shape)
		var holes := _holes(shape)
		var out := []
		for room in shape.plan.rooms:
			for i in 5:
				for j in 5:
					var at := room.rect.position + room.rect.size * Vector2(i + 0.5, j + 0.5) / 5.0
					if room.taken.any(func(rect: Rect2) -> bool: return rect.grow(0.1).has_point(at)):
						continue
					var from := shape.skin.bend(Vector3(at.x, room.y + 1.5, at.y))
					for k in 120:
						# All round, and more of them up.
						var up := lerpf(-0.1, 1.0, (k + 0.5) / 120.0)
						var way := Vector3(cos(k * 2.39996) * sqrt(1.0 - up * up), up, sin(k * 2.39996) * sqrt(1.0 - up * up))
						if mesh.intersect_ray(from, way).is_empty() and not holes.any(func(hole: AABB) -> bool: return hole.intersects_segment(from, from + way * 20.0) != null):
							out.append([room.id, from.snappedf(0.01), way.snappedf(0.01)])
		assert_eq(out.size(), 0, "from a room one sees out through a window or a door only: %s" % str(out.slice(0, 4)))


func test_no_thatch_is_in_a_room() -> void:
	for history: Array in [SMALL, LARGE, ODD]:
		var shape := _shape(history)
		var inside := []
		for there in shape.skin.surfaces["outside/thatch"].vertices:
			# On the plan again.
			var at := shape.skin.bender.back(there)
			for room in shape.plan.rooms:
				var flat := Vector2(at.x, at.z)
				# Beside a window in the slope it is right behind the cheek of that.
				var high := [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN].map(func(off: Vector2) -> float: return shape.plan.ceiling(room, flat + off * 0.06)).min() as float
				if room.rect.grow(-0.05).has_point(flat) and at.y > room.y + 0.1 and at.y < high - 0.05:
					inside.append([room.id, at])
		assert_eq(inside.size(), 0, str(inside.slice(0, 4)))


func test_a_wall_is_thick_and_a_window_is_where_it_is_on_both_sides() -> void:
	var shape := _shape(LARGE)
	var mesh := _wall_mesh(shape)
	var windows := shape.plan.openings.filter(func(opening: HousePlan.Opening) -> bool: return opening.kind == "window")
	assert_gt(windows.size(), 5)
	for window: HousePlan.Opening in windows:
		var out := Vector3(1, 0, 0) if window.along == "z" else Vector3(0, 0, 1)
		var along := Vector3(0, 0, 1) if window.along == "z" else Vector3(1, 0, 0)
		var flat := window.place(window.middle)
		var middle := Vector3(flat.x, window.y + window.high / 2.0, flat.y)
		var called := "the window at %s" % middle
		var through := 0
		for i in 6:
			for j in 6:
				var at := shape.skin.bend(middle + along * window.wide * (i - 2.5) / 7.0 + Vector3.UP * window.high * (j - 2.5) / 7.0)
				if mesh.intersect_segment(at - out * 0.4, at + out * 0.4).is_empty():
					through += 1
		assert_gt(through, 14, "%s is open all the way through" % called)
		# Clear of its frame, on the side where the wall goes on.
		var thickness := 0.0
		for side: float in [-1.0, 1.0]:
			var at := shape.skin.bend(middle + along * side * (window.wide / 2.0 + 0.32))
			var one := mesh.intersect_segment(at - out * 0.5, at)
			var other := mesh.intersect_segment(at + out * 0.5, at)
			if not one.is_empty() and not other.is_empty():
				thickness = maxf(thickness, one.position.distance_to(other.position))
		assert_between(thickness, HousePlan.WALL - 0.04, HousePlan.WALL + 0.12, "%s is in a wall with a thickness" % called)


# -- Built bit by bit -----------------------------------------------------------------

func test_nothing_is_square_and_one_gets_back_to_the_plan() -> void:
	var shape := _shape(LARGE)
	var bender := shape.skin.bender
	for block in shape.plan.blocks:
		var corners := []
		for at: Vector2 in [block.rect.position, Vector2(block.rect.end.x, block.rect.position.y), block.rect.end, Vector2(block.rect.position.x, block.rect.end.y)]:
			var there := bender.at(Vector3(at.x, HousePlan.PLINTH, at.y))
			assert_almost_eq(bender.back(there), Vector3(at.x, HousePlan.PLINTH, at.y), Vector3.ONE * 0.01)
			corners.append(Vector2(there.x, there.z))
		var most := 0.0
		for i in 4:
			var one: Vector2 = corners[(i + 1) % 4] - corners[i]
			var other: Vector2 = corners[(i + 3) % 4] - corners[i]
			most = maxf(most, absf(rad_to_deg(one.angle_to(other)) - 90.0) if one.angle_to(other) > 0.0 else absf(rad_to_deg(other.angle_to(one)) - 90.0))
		assert_between(most, 0.5, 9.0, "degrees that the worst corner of %s is off" % block.id)


func test_each_part_is_as_old_as_the_history_says() -> void:
	var hands := HouseHand.all_of(LARGE, SEED)
	var ages := hands.map(func(hand: HouseHand) -> float: return hand.age)
	for i in ages.size() - 1:
		assert_gt(ages[i], ages[i + 1])
	assert_eq(hands.map(func(hand: HouseHand) -> String: return hand.fashion), ["panels", "boards", "studs", "squares", "squares"])
	assert_ne(hands[0].wash, hands[2].wash)
	var soon := LARGE.duplicate(true)
	soon[2].years_ago = 88
	assert_eq(HouseHand.all_of(soon, SEED)[2].fashion, "panels", "what came soon after looks as what was there")
	var shape := _shape(LARGE)
	assert_eq(shape.plan.room("above").hand.years, 5)
	assert_eq(shape.plan.room("old").hand.years, 30)
	# On the wall of each: what one sees there says how old it is.
	var wall: HouseShape.HouseSkin.Surface = shape.skin.surfaces["outside/limewash"]
	var found := {}
	for i in wall.vertices.size():
		var at := shape.skin.bender.back(wall.vertices[i])
		var is_new := at.x < shape.plan.blocks[0].rect.position.x - 0.6
		if at.x > shape.plan.blocks[0].rect.position.x + 0.6 or is_new:
			found["wing" if is_new else ("up" if at.y > 4.2 and at.y < shape.plan.blocks[0].plate - 0.2 else "down" if at.y < 3.2 else "")] = wall.others[i].y
	assert_almost_eq(found.wing, ages[3], 0.02)
	assert_almost_eq(found.up, ages[2], 0.02)
	assert_almost_eq(found.down, ages[0], 0.02)


func test_a_floor_that_was_put_on_lies_askew_and_sags_where_the_history_says() -> void:
	var shape := _shape(LARGE)
	var bender := shape.skin.bender
	var outer := shape.plan.blocks[0].outer()
	assert_gt(absf(bender.comes_out(outer.position.x) - bender.comes_out(outer.end.x)), 0.1, "more at one end than at the other")
	var plate := shape.plan.blocks[0].plate
	var down := {}
	for corner: Array in [["front_right", outer.end], ["back_right", Vector2(outer.end.x, outer.position.y)], ["front_left", Vector2(outer.position.x, outer.end.y)]]:
		var at := Vector3(corner[1].x, 0.0, corner[1].y)
		# How much of its height the wall of that floor has lost there.
		down[corner[0]] = (plate - HousePlan.floor_y(1)) - (bender.at(at + Vector3.UP * plate).y - bender.at(at + Vector3.UP * HousePlan.floor_y(1)).y)
	assert_gt(down.front_right, 0.25)
	assert_gt(down.front_right, down.back_right + 0.15)
	assert_gt(down.front_right, down.front_left + 0.15)


func test_a_wing_stands_higher_and_a_porch_looks_at_what_it_is_for() -> void:
	var shape := _shape(LARGE)
	var heights := {}
	for id: String in ["hall", "below", "dairy"]:
		var room := shape.plan.room(id)
		var at := room.rect.get_center().move_toward(shape.plan.rooms[0].rect.get_center(), 1.0)
		heights[id] = shape.skin.bend(Vector3(at.x, room.y, at.y)).y
	assert_gt(heights.below, heights.hall + 0.02)
	assert_lt(heights.dairy, heights.hall)
	assert_eq(shape.plan.porches[0].view, "the pond")


func test_stones_fill_a_wall_and_leave_its_holes_free() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var hole := Rect2(1.0, 0.0, 1.0, 1.2)
	var laid := HouseStones.lay(Vector2(0.0, 4.0), 0.0, func(_s: float) -> float: return 2.0, [hole], Vector2(0.36, 0.21), 0.018, rng)
	var all := 0.0
	for stone in laid:
		all += HouseStones.area(stone)
		for at in stone:
			assert_true(at.x > -0.001 and at.x < 4.001 and at.y > -0.001 and at.y < 2.001 and not hole.grow(-0.01).has_point(at), str(at))
	assert_between(all, 0.72 * (8.0 - 1.2), 8.0 - 1.2, "the rest is what lies between them")
	assert_gt(laid.size(), 50)


# -- What else a house can have (#494) --------------------------------------------------

func test_a_wing_that_stands_out_has_its_own_corner() -> void:
	var shape := _shape(STONE)
	assert_eq(shape.plan.problem, "")
	var works := shape.plan.room("works").block
	assert_true(HousePlan.stands_out(works, "front"))
	assert_eq(HouseShape.gap_in(shape.plan), "")
	var mesh := _wall_mesh(shape)
	var corner := works.outer().end
	for off: float in [0.05, 0.12, 0.2, 0.28]:
		for y: float in [0.6, 1.4, 2.2]:
			var there := shape.skin.bend(Vector3(corner.x - off, y, corner.y))
			assert_false(mesh.intersect_ray(there + Vector3(0.0, 0.0, 0.6), Vector3.FORWARD).is_empty() or mesh.intersect_ray(there + Vector3(0.0, 0.0, 0.6), Vector3.FORWARD).position.z < there.z - 0.15, "%.2f from the corner, %.1f high" % [off, y])
	# The check sees such a wall when it is open.
	works.flush = true
	var open := HouseShape.gap_in(shape.plan)
	works.flush = false
	assert_ne(open, "")


func test_slates_lie_in_rows_and_end_at_a_tower() -> void:
	var shape := _shape(STONE)
	var slate: HouseSkin.Surface = shape.skin.surfaces["outside/slate"]
	var stretched := 0
	var count := 0
	for i in range(0, slate.indices.size(), 3):
		if slate.normals[slate.indices[i]].y < 0.3:
			continue
		for j in 3:
			var a := slate.indices[i + j]
			var b := slate.indices[i + (j + 1) % 3]
			var long := slate.vertices[a].distance_to(slate.vertices[b])
			if long > 0.1:
				count += 1
				stretched += int(absf(slate.uvs[a].distance_to(slate.uvs[b]) / long - 1.0) > 0.45)
	assert_gt(count, 1000)
	assert_lt(float(stretched) / count, 0.02, "as large on the roof as they are, in a wave of it too")
	# Two pieces of the slope that meet have the same rows there, or a slate is broken.
	var works := shape.plan.room("works").block
	var rows: Dictionary[Vector3, float] = {}
	var broken := 0
	for i in slate.vertices.size():
		var there := shape.skin.bender.back(slate.vertices[i])
		# Not the eaves of the tower; and the cut edges have a row of their own, right under the ridge.
		if slate.normals[i].y < 0.3 or slate.uvs[i].y < 0.3 or there.z < works.rect.get_center().y + 1.0 or there.z > works.outer().end.y:
			continue
		var at := slate.vertices[i].snappedf(0.001)
		broken += int(absf(rows.get_or_add(at, slate.uvs[i].y) - slate.uvs[i].y) > 0.01)
	assert_gt(rows.size(), 200)
	assert_eq(broken, 0)
	# Nothing of the roof that the tower took away is left round that.
	var tower := shape.plan.room("loft").block.outer()
	var left := 0
	for at in slate.vertices:
		var there := shape.skin.bender.back(at)
		if there.y < 5.0 and there.z > tower.position.y + 0.3 and there.z < tower.end.y - 0.3 and there.x < tower.position.x - 0.1:
			left += 1
	assert_eq(left, 0)


func test_each_kind_of_addition_is_where_it_belongs() -> void:
	var odd: HousePlan = HousePlan.of(ODD, SEED, ODD_BUILT)
	assert_eq(odd.stairs.map(func(stair: HousePlan.Stair) -> String: return stair.kind), ["ladder", "ladder"])
	for stair in odd.stairs:
		assert_lte(HousePlan.STOREY / stair.steps(), 0.34, "the player walks up without jumping")
	var hall := odd.room("hall").rect
	assert_true(hall.grow(0.01).encloses(odd.room("roof").rect), "in the roof, between its slopes")
	assert_true(odd.room("roof").rect.grow(1.0).encloses(odd.room("tower").rect))
	assert_gt(odd.room("tower").y, odd.room("roof").y + 3.0)
	assert_lt(odd.room("barn").rect.end.y, hall.position.y, "behind the hall")
	assert_eq(odd.openings.filter(func(opening: HousePlan.Opening) -> bool: return opening.look == "dormer").size(), 1)
	assert_true(odd.openings.any(func(opening: HousePlan.Opening) -> bool: return opening.look == "wide" and odd.room("barn") in opening.rooms), "a wide door for the cow")
	var tall: HousePlan = HousePlan.of(TALL, SEED)
	assert_lt(tall.room("cellar").y, -2.5)
	assert_eq(tall.outside_stairs.size(), 1)
	assert_eq(tall.outside_stairs[0].room, tall.room("up"))
	assert_eq(tall.galleries.size(), 1)
	assert_eq(tall.galleries[0].view, "the pond")
	assert_gt(tall.room("gate").rect.position.x, tall.room("hall").rect.end.x)
	assert_false(tall.openings.any(func(opening: HousePlan.Opening) -> bool: return opening.y < 1.0 and opening.is_outside() and tall.room("gate") in opening.rooms), "nothing is under it")


func test_what_it_is_made_of_is_apart_from_its_shape() -> void:
	var hands := HouseHand.all_of(ODD, SEED)
	assert_eq([hands[0].walls, hands[0].roof], ["daub", "thatch"])
	assert_eq([hands[3].walls, hands[3].roof], ["stone", "slate"], "as its own step says")
	var town := HouseHand.all_of(ODD, SEED, {"walls": "slate-grey stone", "roof": "slate"})
	assert_true(town.all(func(hand: HouseHand) -> bool: return hand.walls == "stone" and hand.roof == "slate"), "or all of it as in its town")
	var same: HousePlan = HousePlan.of(ODD, SEED, ODD_BUILT, {"walls": "stone", "roof": "slate"})
	var plan: HousePlan = HousePlan.of(ODD, SEED, ODD_BUILT)
	assert_eq(same.rooms.map(func(room: HousePlan.Room) -> Rect2: return room.rect), plan.rooms.map(func(room: HousePlan.Room) -> Rect2: return room.rect))
	assert_true(_shape(ODD).skin.surfaces.has("outside/slate") and _shape(ODD).skin.surfaces.has("outside/thatch"))


func test_its_walls_are_as_white_as_its_people_keep_them() -> void:
	var hands := func(how_built: Dictionary) -> Array: return HousePlan.of(LARGE, SEED, how_built).hands
	var worn: Array = hands.call({})
	assert_almost_eq(worn[0].wash_age.x, worn[0].age, 0.001, "nobody sees to it")
	assert_lt(worn[0].wash_age.y, worn[0].wash_age.x, "rooms are done more often")
	var kept: Array = hands.call({"house": {"kept": 1.0}, "dairy": {"kept_inside": 0.0}})
	assert_eq(kept[0].wash_age, Vector2.ZERO)
	assert_eq(kept[1].wash_age, Vector2(0.0, worn[1].wash_age.y), "but for one part, on the inside")
	assert_eq(kept[0].age, worn[0].age, "its timbers are as old as they were")
	var last := INF
	for share: float in [0.0, 0.2, 0.5, 0.8, 1.0]:
		var looks: float = hands.call({"house": {"kept": share}})[0].wash_age.x
		assert_lt(looks, last)
		last = looks
	for means: String in ["poor", "getting_by", "comfortable", "well_off", "rich"]:
		assert_true(HouseHand.KEPT.has(means), means)


func test_each_kind_of_hearth_stands_on_the_same_floor() -> void:
	var usual := _shape(SMALL)
	assert_eq(HousePlan.HEARTHS.keys(), HouseShape.HouseHearths.KINDS.keys())
	for kind: String in HousePlan.HEARTHS:
		var shape := HouseShape.new(HousePlan.of(SMALL, SEED, {"room": {"hearth": kind}}), SEED)
		assert_eq(shape.plan.hearths[0].rect, usual.plan.hearths[0].rect, kind)
		assert_eq(shape.fires.size(), 1, kind)
		assert_lt(shape.fires[0].origin.distance_to(usual.fires[0].origin), 0.2, "%s: its fire is where it always is" % kind)
		for name: String in shape.skin.surfaces:
			assert_true(ResourceLoader.exists("res://assets/houses/%s.tres" % name.trim_suffix("/bars").replace("/", "_")) or name.begins_with("glass"), "%s: %s has a material" % [kind, name])
	assert_string_contains(HousePlan.of(SMALL, SEED, {"house": {"hearth": "bonfire"}}).problem, "bonfire")


func test_each_kind_of_stair_is_walked_in_the_same_way() -> void:
	var kinds := [["plaster", "turned", "solid"], ["panels", "sawn", "painted"], ["stones", "bars", "stone"], ["boards", "rope", "boards"]]
	var stands := {}
	for kind: Array in [["boards", "sticks", "boards"]] + kinds:
		var shape := HouseShape.new(HousePlan.of(ODD.slice(0, 2), SEED, {"roof": {"stair_side": kind[0], "stair_rail": kind[1], "stair_steps": kind[2]}}), SEED)
		var stair := shape.plan.stairs[0]
		assert_eq([stair.side_of, stair.rail, stair.steps_of], kind)
		var there := stair.rect.grow(0.2)
		var solid := 0
		for at in shape.skin.solid:
			var on_plan := shape.skin.bender.back(at)
			solid += int(there.has_point(Vector2(on_plan.x, on_plan.z)) and on_plan.y > stair.from.y + 0.05 and on_plan.y < stair.to.y - 0.05)
		stands[solid] = kind
		for name: String in shape.skin.surfaces:
			assert_true(ResourceLoader.exists("res://assets/houses/%s.tres" % name.trim_suffix("/bars").replace("/", "_")) or name.begins_with("glass"), "%s has a material" % name)
	assert_eq(stands.size(), 1, "what is solid of it is the same: %s" % stands)
	assert_string_contains(HousePlan.of(ODD.slice(0, 2), SEED, {"roof": {"stair_rail": "gold"}}).problem, "gold")


func test_a_round_end_is_round() -> void:
	var bender := _shape(ODD).skin.bender
	var outer := _shape(ODD).plan.blocks[0].outer()
	var square := outer.size.y / 2.0 * sqrt(2.0)
	var middle := bender.at(Vector3(outer.position.x + outer.size.y / 2.0, 0.0, outer.get_center().y))
	assert_lt(bender.at(Vector3(outer.position.x, 0.0, outer.end.y)).distance_to(middle), 0.96 * square, "its corners are taken off")
	assert_lt(bender.at(Vector3(outer.position.x, 0.0, outer.get_center().y)).x, outer.position.x - 0.3, "and it comes out in its middle")


func test_the_scene_has_every_stair_and_both_leaves_of_a_wide_door() -> void:
	var house: House = autofree(GenerateHouses.make({"seed": SEED, "history": TALL, "hearths": "never"}, 0)[0])
	assert_eq(house.outside_stairs.map(func(stair: Dictionary) -> String: return stair.to), ["up"])
	assert_lt(house.outside_stairs[0].foot.y, 0.1)
	assert_eq(house.cellars().size(), 1, "whoever puts it down has to leave the ground out there")
	var odd: House = autofree(GenerateHouses.make({"seed": SEED, "history": ODD, "built": ODD_BUILT, "hearths": "never"}, 0)[0])
	assert_eq(odd.cellars().size(), 0)
	assert_eq(odd.stairs.size(), 2)
	assert_eq(odd.get_node(^"Doors").get_children().filter(func(door: Node) -> bool: return door.has_node(^"Other")).size(), 1)


## What is painted on a board stays on it (#546).
func test_a_sign_is_painted_by_hand_and_has_to_fit() -> void:
	var history: Array = SMALL.duplicate()
	history.append({"kind": "porch", "years_ago": 2, "side": "front", "against": "room", "view": "the pond", "rooms": []})
	var data := {"seed": SEED, "history": history, "built": {"room": {"sign": "NOT AN INN"}}, "hearths": "never", "scale": 0.8}
	var made := GenerateHouses.make(data, 0)
	assert_not_null(made[0], made[1])
	var house: House = autofree(made[0])
	var painted: HandWords = house.get_node(^"Sign")
	assert_eq([painted.text, painted.stuff], ["NOT AN INN", "paint"])
	assert_almost_eq(painted.high, 0.135 * 0.8, 0.0001, "smaller with the house")
	assert_null(painted.mesh, "it is made in the world, not in the scene")
	data.built.room.sign = "NOT AN INN AND NEVER WAS ONE"
	made = GenerateHouses.make(data, 0)
	assert_null(made[0])
	assert_string_contains(made[1], "NEVER WAS ONE")


func test_the_light_comes_in_by_the_windows() -> void:
	var made := GenerateHouses.make({"seed": SEED, "history": SMALL, "hearths": "always", "door": "blue"}, 24)
	var house: House = autofree(made[0])
	assert_eq(house.hearths, "always")
	for room in house.rooms:
		assert_between(room.daylight, 0.05, 0.9, room.id)
	assert_gt(house.rooms[0].firelight, 5.0 * house.rooms[1].firelight, "and the fire lights its own room")
	assert_eq(GenerateHouses.paint_of({"door": "blue, and never quite dry"}), GenerateHouses.PAINTS.blue)
	assert_eq(house.get_node(^"Fires").get_child_count(), 1)
	for bars: String in ["BarsOutside", "BarsInside"]:
		assert_eq((house.get_node(bars) as MeshInstance3D).cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "or their shadow would shut the windows")


# -- Posts past the floor that was put on (#517) -----------------------------------

func test_no_post_is_cut_off_where_the_wall_comes_out_over_it() -> void:
	const HISTORY: Array[Dictionary] = [
		{"kind": "first_room", "years_ago": 90, "rooms": [{"id": "hall", "name": "the hall", "floor": 0, "use": "living", "hearth": true}]},
		{"kind": "wing", "years_ago": 70, "side": "back", "against": "hall", "rooms": [{"id": "works", "name": "the works", "floor": 0, "use": "work"}]},
		{"kind": "upper_floor", "years_ago": 60, "against": "hall", "stair": {"kind": "inside", "from": "hall"}, "rooms": [{"id": "up", "name": "the room upstairs", "floor": 1, "use": "bedroom", "sleeps": ["a"]}]},
		{"kind": "roof_room", "years_ago": 50, "against": "works", "through": "up", "rooms": [{"id": "over", "name": "the room over the works", "floor": 1, "use": "bedroom", "sleeps": ["b"]}]},
	]
	# Its own walls go on over that floor, up to the low roof of the room in it.
	var shape := HouseShape.new(HousePlan.of(HISTORY, SEED, {"over": {"walls": 1.6}}), SEED)
	assert_eq(shape.plan.problem, "")
	var levels := shape.skin.bender.levels
	var works: HousePlan.Block = shape.plan.blocks[shape.plan.blocks.find_custom(func(one: HousePlan.Block) -> bool: return one.kind == "wing")]
	var meshes: Array[TriangleMesh] = []
	for name: String in ["outside/timber", "outside/limewash"]:
		var surface: HouseSkin.Surface = shape.skin.surfaces[name]
		var faces := PackedVector3Array()
		for i in surface.indices:
			faces.append(surface.vertices[i])
		var mesh := TriangleMesh.new()
		mesh.create_from_faces(faces)
		meshes.append(mesh)
	var posts := 0
	var out_sides := 0
	for side: String in ["left", "right"]:
		var out := Vector3(HousePlan.WAYS[side].x, 0.0, 0.0)
		var rect := works.outer()
		var x := rect.end.x if side == "right" else rect.position.x
		# Whether who looks at the wall there sees timber.
		var is_timber := func(z: float, y: float) -> bool:
			var from := shape.skin.bend(Vector3(x, y, z)) + out * 0.6
			var hits := meshes.map(func(mesh: TriangleMesh) -> float:
				var hit := mesh.intersect_ray(from, -out)
				return from.distance_to(hit.position) if not hit.is_empty() else INF)
			return hits[0] < hits[1]
		var comes_out: bool = (shape.skin.bend(Vector3(x, levels.y, rect.get_center().y)) - shape.skin.bend(Vector3(x, levels.x, rect.get_center().y))).dot(out) > 0.05
		out_sides += int(comes_out)
		var z := rect.position.y + 0.1
		while z < rect.end.y - HousePlan.WALL - 0.7:
			if comes_out:
				assert_true(is_timber.call(z, levels.y + 0.07), "the beam on the %s at %.2f" % [side, z])
			if [-0.05, 0.0, 0.05].all(func(aside: float) -> bool: return is_timber.call(z + aside, levels.x - 0.4) and is_timber.call(z + aside, levels.x - 0.9)):
				posts += 1
				for i in 14:
					var y := levels.x - 0.35 + i * 0.05
					# It may lean, or bend along the wall.
					assert_true([-0.1, 0.0, 0.1].any(func(aside: float) -> bool: return is_timber.call(z + aside, y)), "the post on the %s at %.2f goes on at %.2f" % [side, z, y])
			z += 0.05
	assert_gt(posts, 5)
	assert_eq(out_sides, 1, "it lies aside of the old walls, so on one side it comes out")


# -- Timbers and openings (#539) ----------------------------------------------------

func test_no_timber_goes_across_a_door_or_a_window() -> void:
	# Low walls under a hull, as at the Wadlows': the plates on them, outside and inside, are at the height of a hip, in the way of the doors through them.
	const SHED := {"kind": "shed", "years_ago": 20, "side": "right", "against": "room", "rooms": [{"id": "shed", "name": "the shed", "floor": 0, "use": "store"}]}
	const BUILT := {"room": {"ridge": "z", "deep": 8.2, "long": 5.4, "walls": 1.3, "pitch": 1.15, "windows_at": ["front", "back"], "hearth_at": "back"}, "shed": {"deep": 3.4, "long": 4.2, "walls": 2.5, "pitch": 0.8, "from": 2.0}}
	var first := SMALL[0].merged({"built_of": {"roof": "the hull of a barge, tarred", "frame": "its ribs"}})
	var low := HouseShape.new(HousePlan.of([first, SHED], SEED, BUILT), SEED)
	assert_eq(low.plan.problem, "")
	assert_gt(low.skin.timbers.filter(func(one: Dictionary) -> bool: return not one.gaps.is_empty()).size(), 1, "the plates end at the doors")
	assert_eq(low.across_openings(), "")
	# And one sees none: what is of oak in the front door, at the height of a hip and of a chest, is only at its edges.
	var door: HousePlan.Opening = low.plan.front_door
	for name: String in ["outside/timber", "inside/timber"]:
		var surface: HouseSkin.Surface = low.skin.surfaces[name]
		var faces := PackedVector3Array()
		for i in surface.indices:
			faces.append(surface.vertices[i])
		var mesh := TriangleMesh.new()
		mesh.create_from_faces(faces)
		for share: float in [0.2, 0.5, 0.8]:
			for i in 14:
				var place := door.place(door.middle + door.wide * (share - 0.5))
				var at := Vector3(place.x, door.y + 0.3 + i * 0.1, place.y)
				assert_true(mesh.intersect_segment(low.skin.bend(at - Vector3.BACK * 0.4), low.skin.bend(at + Vector3.BACK * 0.4)).is_empty(), "%s at %.1f of the front door, %.1f m up" % [name, share, at.y - door.y])
	for history: Array in [SMALL, LARGE, ODD, TALL, STONE]:
		assert_eq(_shape(history).across_openings(), "", history[-1].kind)


func test_a_timber_across_a_door_is_found() -> void:
	var shape := HouseShape.new(HousePlan.of(SMALL, SEED), SEED)
	var door: HousePlan.Opening = shape.plan.front_door
	var beam := func(y: float) -> PackedVector3Array: return PackedVector3Array([Vector3(door.middle - 1.5, door.y + y, door.at + 0.18), Vector3(door.middle + 1.5, door.y + y, door.at + 0.18)])
	shape.skin.timber("outside/timber", beam.call(door.high + 0.1), 0.17, 0.12, Vector3.BACK)
	assert_eq(shape.across_openings(), "", "over it one may lie")
	shape.cut_timber("outside/timber", beam.call(1.0), 0.17, 0.12, Vector3.BACK)
	assert_eq(shape.across_openings(), "", "one that ends at its posts")
	shape.skin.timber("outside/timber", beam.call(1.0), 0.17, 0.12, Vector3.BACK)
	assert_string_contains(shape.across_openings(), "a timber crosses the door from room to outside, 1.00 m")


func test_what_is_left_of_a_timber_with_a_gap_is_as_it_was() -> void:
	var corners := []
	var dice := []
	for gaps: Array[Vector2] in [[] as Array[Vector2], [Vector2(1.0, 2.1)] as Array[Vector2]]:
		var skin := HouseSkin.new(SEED)
		skin.timber("inside/timber", PackedVector3Array([Vector3.ZERO, Vector3(4.0, 0.0, 0.0)]), 0.2, 0.15, Vector3.BACK, 0.0, HouseSkin.SEEN, 1.0, gaps)
		corners.append(skin.surfaces["inside/timber"].vertices)
		dice.append(skin.rng.state)
	assert_eq(dice[0], dice[1], "the rest of the house is the same with it")
	var whole := Array(corners[0])
	for at: Vector3 in corners[1]:
		assert_false(at.x > 1.05 and at.x < 2.05, "nothing is in the gap: %s" % at)
		if at.x < 0.8 or at.x > 2.3:
			assert_true(whole.any(func(one: Vector3) -> bool: return one.distance_to(at) < 0.002), "%s was there before" % at)


# -- Open doors (#542) ---------------------------------------------------------------

func test_a_door_with_a_hearth_right_before_it_opens_to_the_outside() -> void:
	var plan := HousePlan.of(SMALL, SEED)
	var door: HousePlan.Opening = plan.front_door
	var room := door.rooms[door.into]
	assert_not_null(room, "a door opens into the house")
	# As in a narrow lean-to: beside the middle of the doorway, and nearer than the leaf is wide.
	var foot := door.place(door.middle, -door.thick / 2.0 - 1.05)
	room.taken.append(Rect2(foot - Vector2(0.0, 0.9), Vector2(2.1, 0.9)))
	assert_true(plan._is_before(door, door.into))
	plan._turn_doors()
	assert_null(door.rooms[door.into])
	assert_eq(door.hinge_high, room.rect.end.x - door.middle > door.middle - room.rect.position.x, "against the longer part of the wall")
	plan._turn_doors()
	assert_null(door.rooms[door.into], "and it stays so")
	var shape := HouseShape.new(plan, SEED)
	assert_eq(shape.free_doors(), "")
	var root := GenerateHouses._scene_of(shape, null, {}, {})
	autofree(root)
	var front: HouseDoor = root.doors().filter(func(one: HouseDoor) -> bool: return one.called == "Front door")[0]
	assert_eq(front.leads, PackedStringArray([room.id, ""]))
	assert_gt(front.way.z, 0.9, "out of the front")
	var leaf: Vector3 = front.transform * Transform3D(Basis(Vector3.UP, front.turns)) * (front.get_node(^"Leaf/Shape") as Node3D).position
	assert_gt(leaf.z, front.position.z + 0.3, "open, it stands before the house")


func test_an_open_door_goes_through_nothing() -> void:
	for history: Array in [SMALL, LARGE, ODD, TALL, STONE]:
		assert_eq(_shape(history).free_doors(), "", history[-1].kind)
	# A post where its far end comes: it opens less far, and one that it can't stay clear of is refused.
	for is_stuck: bool in [false, true]:
		var shape := HouseShape.new(HousePlan.of(SMALL, SEED), SEED)
		var door: Dictionary = shape.doors.filter(func(found: Dictionary) -> bool: return found.opening == shape.plan.front_door)[0]
		var most: float = absf(rad_to_deg(door.turns))
		assert_eq(shape.free_doors(), "")
		assert_almost_eq(absf(rad_to_deg(door.turns)), most, 0.01, "a door that is free stays as it was")
		if not is_stuck:
			_add_post(shape, door, deg_to_rad(most), 0.05)
			assert_eq(shape.free_doors(), "")
			assert_between(absf(rad_to_deg(door.turns)), 70.0, most - 1.0)
		else:
			_add_post(shape, door, deg_to_rad(80.0), 1.0)
			assert_string_contains(shape.free_doors(), "the door from room to outside goes through something")


## Puts something [param wide] before [param door] of [param shape], where the end of its leaf is when it is open as far as [param turns].
func _add_post(shape: HouseShape, door: Dictionary, turns: float, wide: float) -> void:
	var hinge: Vector3 = door.at.origin
	var shut: Vector3 = door.along * signf((door.along as Vector3).dot(door.foot - hinge))
	var at: Vector3 = hinge + (shut * cos(turns) + door.into * sin(turns)) * door.wide * 0.8 + Vector3.UP
	shape.skin.box("inside/timber", shape.skin.bender.back(at), Basis.IDENTITY, Vector3(wide, 2.4, wide), HouseSkin.SEEN)


# -- Walls that bow (#540) -------------------------------------------------------------

## The house of SMALL and one with a stair, each with walls that go out and in again as those of a boat.
func _bowed() -> Array[HouseShape]:
	if not _shapes.has("bowed"):
		var made: Array[HouseShape] = []
		for history: Array in [SMALL, LARGE.slice(0, 3)]:
			made.append(HouseShape.new(HousePlan.of(history, SEED, {"house": {"bulge": 0.42}}), SEED))
		_shapes.bowed = made
	return _shapes.bowed


static func _seen(skin: HouseSkin, name: String) -> TriangleMesh:
	var faces := PackedVector3Array()
	for index in skin.surfaces[name].indices:
		faces.append(skin.surfaces[name].vertices[index])
	var mesh := TriangleMesh.new()
	mesh.create_from_faces(faces)
	return mesh


func test_a_shut_door_closes_its_opening_in_a_wall_that_bows() -> void:
	for shape in _bowed():
		assert_eq(shape.plan.problem, "")
		var bender := shape.skin.bender
		var most := 0.0
		for door in shape.doors:
			var opening: HousePlan.Opening = door.opening
			var along := Vector3.RIGHT if opening.along == "x" else Vector3.BACK
			var into := (Vector3.BACK if opening.along == "x" else Vector3.RIGHT) * (-1.0 if opening.into == 0 else 1.0)
			var foot := (Vector3(0.0, 0.0, opening.at) if opening.along == "x" else Vector3(opening.at, 0.0, 0.0)) + along * opening.middle + Vector3.UP * opening.y + into * (opening.thick / 2.0 - HouseShape.LEAF / 2.0)
			var leaf := _seen(door.skin, "inside/paint" if opening.is_outside() else "inside/boards")
			var open := 0
			for i in 12:
				for side: float in [-1.0, 1.0]:
					var at := foot + along * side * (opening.wide / 2.0 - 0.03) + Vector3.UP * opening.high * (i + 0.5) / 12.0
					most = maxf(most, absf((bender.at(at) - bender.at(foot + along * side * (opening.wide / 2.0 - 0.03))).dot(into)))
					if leaf.intersect_segment(bender.at(at - into * 0.06), bender.at(at + into * 0.06)).is_empty():
						open += 1
			assert_eq(open, 0, "the %s from %s" % [opening.kind, opening.rooms.map(func(room: HousePlan.Room) -> String: return room.id if room != null else "outside")])
		assert_gt(most, 0.15, "its walls do bow at a door")
		assert_eq(shape.free_doors(), "", "and each can be opened")


func test_what_is_solid_of_a_bent_door_is_where_its_boards_are() -> void:
	var house: House = autofree(GenerateHouses.make({"seed": SEED, "history": SMALL, "built": {"house": {"bulge": 0.42}}, "hearths": "never"}, 0)[0])
	for door in house.doors():
		var shape := door.get_node(^"Leaf/Shape") as CollisionShape3D
		var solid := AABB(shape.transform * (shape.shape as ConvexPolygonShape3D).points[0], Vector3.ZERO)
		for point in (shape.shape as ConvexPolygonShape3D).points:
			solid = solid.expand(shape.transform * point)
		var seen := (door.get_node(^"Leaf/Mesh") as MeshInstance3D).mesh.get_aabb()
		assert_true(solid.grow(0.12).encloses(seen) and seen.grow(0.12).encloses(solid), "%s against %s" % [solid, seen])


func test_nothing_is_open_under_a_stair_in_a_house_that_bows() -> void:
	var shape := _bowed()[1]
	var bender := shape.skin.bender
	var stair: HousePlan.Stair = shape.plan.stairs[0]
	var boards := _seen(shape.skin, "inside/boards")
	var solid := TriangleMesh.new()
	solid.create_from_faces(shape.solid())
	var way := Vector3(stair.way.x, 0.0, stair.way.y)
	var out := Vector3(stair.open.x, 0.0, stair.open.y)
	var middle := Vector3(stair.rect.get_center().x, stair.from.y, stair.rect.get_center().y)
	# The corner of its side and its high end.
	var last := (stair.steps() - 1) * stair.tread() - absf(Vector3(stair.rect.size.x, 0.0, stair.rect.size.y).dot(way)) / 2.0
	var corner := middle + way * last + out * absf(Vector3(stair.rect.size.x, 0.0, stair.rect.size.y).dot(out)) / 2.0
	for i in 12:
		var at := corner + Vector3.UP * lerpf(0.1, HousePlan.STOREY - HousePlan.BOARDS - 0.3, i / 11.0)
		for mesh: TriangleMesh in [boards, solid]:
			var called := "%.2f m up, %s" % [at.y - middle.y, "seen" if mesh == boards else "solid"]
			assert_false(mesh.intersect_segment(bender.at(at - way * 0.05 + out * 0.07), bender.at(at - way * 0.05 - out * 0.07)).is_empty(), "its side, " + called)
			assert_false(mesh.intersect_segment(bender.at(at - out * 0.05 + way * 0.07), bender.at(at - out * 0.05 - way * 0.07)).is_empty(), "its end, " + called)


# -- A cellar (#512) --------------------------------------------------------------

## A room with a hearth and a loft over it, whose low wall stands right before the wall of the room below.
func _with_loft() -> HouseShape:
	var history: Array[Dictionary] = [ODD[0], ODD[1]]
	return HouseShape.new(HousePlan.of(history, SEED, {"hall": {"deep": 5.2, "pitch": 1.28, "chimney": "clay"}, "roof": {"stair_at": "left"}}), SEED)


func test_a_chimney_has_a_breast_in_each_room_that_it_goes_through() -> void:
	var loft := _with_loft()
	assert_eq(loft.plan.problem, "")
	assert_eq(loft.plan.room("roof").breasts.size(), 1, "in a loft whose low wall is before the hearth")
	assert_eq(loft.loose_flues(), "")
	# The upper room of a wing, and a second floor.
	var history := LARGE.duplicate(true)
	history[3].rooms[0].hearth = true
	history.append({"kind": "roof_room", "years_ago": 4, "against": "old", "stair": {"kind": "ladder", "from": "old"}, "rooms": [{"id": "loft", "name": "the loft", "floor": 2, "use": "store"}]})
	var plan: HousePlan = HousePlan.of(history, SEED, {"loft": {"over_all": true}})
	assert_eq(plan.problem, "")
	assert_eq(HouseShape.new(plan, SEED).loose_flues(), "")
	for id: String in ["above", "loft"]:
		assert_eq(plan.room(id).breasts.size(), 1, id)
		for opening in plan.openings_of(plan.room(id)):
			assert_false(opening.rect().grow(0.1).intersects(plan.room(id).breasts[0]), "a window of %s is behind the chimney" % id)


func test_a_chimney_that_hangs_in_a_room_is_found() -> void:
	var shape := _with_loft()
	var loft := shape.plan.room("roof")
	loft.taken.erase(loft.breasts[0])
	assert_string_contains(shape.loose_flues(), "the chimney of hall hangs")
	assert_string_contains(shape.loose_flues(), "of roof")


func test_nothing_of_a_chimney_comes_through_its_breast_or_the_ceiling() -> void:
	# In a loft, in a room with its hearth under the roof, and round or square; the house leans as it does (#557).
	for how: Array in [["clay", ODD.slice(0, 2)], ["leaning", ODD.slice(0, 2)], ["leaning", ODD.slice(0, 1)]]:
		var history: Array[Dictionary] = []
		history.assign(how[1])
		var plan: HousePlan = HousePlan.of(history, SEED, {"hall": {"deep": 5.2, "pitch": 1.28, "chimney": how[0]}, "roof": {"stair_at": "left"}})
		assert_eq(plan.problem, "")
		var shape := HouseShape.new(plan, SEED)
		var room: HousePlan.Room = plan.room("roof") if history.size() > 1 else plan.room("hall")
		var flue := shape.flues[0]
		var count := 0
		var lowest := INF
		for name in shape.skin.surfaces:
			for i in range(flue.from.get(name, 0), flue.to.get(name, 0)) if name.begins_with("outside/") else []:
				var at := shape.skin.bender.back(shape.skin.surfaces[name].vertices[i])
				lowest = minf(lowest, at.y - plan.ceiling(room, Vector2(at.x, at.z)))
				count += 1
		assert_gt(count, 100)
		assert_gt(lowest, 0.05, "a %s chimney, in %s" % [how[0], room.id])


func test_a_part_that_is_higher_than_the_older_one_is_closed_over_its_roof() -> void:
	var history: Array[Dictionary] = [SMALL[0], {"kind": "shed", "years_ago": 50, "side": "right", "against": "room", "rooms": [{"id": "smoke", "name": "the smokehouse", "floor": 0, "use": "work"}]}]
	var shape := HouseShape.new(HousePlan.of(history, SEED, {"smoke": {"walls": 4.6, "pitch": 1.5, "deep": 5.2}}), SEED)
	assert_eq(shape.plan.problem, "")
	var newer := shape.plan.room("smoke").block
	var side := signf(newer.rect.get_center().x)
	var mesh := _wall_mesh(shape)
	var older: RefCounted = shape._roof_of[shape.plan.blocks[0]]
	var own: RefCounted = shape._roof_of[newer]
	var count := 0
	for i in 30:
		var at := Vector2(newer.rect.position.x if side > 0.0 else newer.rect.end.x, lerpf(newer.rect.position.y, newer.rect.end.y, (i + 0.5) / 30.0))
		for share: float in [0.2, 0.5, 0.8]:
			var low: float = older.top(at - Vector2(side * 0.2, 0.0))
			var high: float = own.under(at + Vector2(side * 0.2, 0.0))
			if not is_finite(low) or high - low < 0.4:
				continue
			count += 1
			var place := shape.skin.bend(Vector3(at.x, lerpf(low, high, share), at.y))
			var hit := mesh.intersect_ray(place - Vector3(side * 0.9, 0.0, 0.0), Vector3(side, 0.0, 0.0))
			assert_false(hit.is_empty(), "one sees the sky at %s" % place)
			if not hit.is_empty():
				assert_string_starts_with(shape.skin.shade_of[hit.face_index], "outside/")
				assert_lt(absf(hit.position.x - place.x), 0.6, "its wall stands at the end of its roof, at %s" % place)
	assert_gt(count, 20, "it is higher than the older part")


## A house of bundles of reed with a bedroom and a shed against it, the older part with straight walls and with walls that bow.
func _built_on() -> Array[HouseShape]:
	if not _shapes.has("built on"):
		var history: Array[Dictionary] = [SMALL[0].merged({"built_of": {"walls": "reed bundles"}}), SMALL[1], BAY]
		var made: Array[HouseShape] = []
		for house: Dictionary in [{}, {"bulge": 0.42}]:
			made.append(HouseShape.new(HousePlan.of(history, SEED, {"house": house}), SEED))
		_shapes["built on"] = made
	return _shapes["built on"]


## What one sees from [param from] on the way to [param to], both places of the plan: the name of its surface, or nothing.
static func _first_seen(shape: HouseShape, mesh: TriangleMesh, names: PackedStringArray, from: Vector3, to: Vector3) -> String:
	var hit := mesh.intersect_segment(shape.skin.bend(from), shape.skin.bend(to))
	return "" if hit.is_empty() else names[hit.face_index]


func test_nothing_of_the_older_outside_comes_through_the_plaster_and_a_door_has_its_whole_frame() -> void:
	for shape in _built_on():
		assert_eq(shape.plan.problem, "")
		var faces := PackedVector3Array()
		var names := PackedStringArray()
		for name in shape.skin.surfaces:
			var indices: PackedInt32Array = shape.skin.surfaces[name].indices
			for i in indices.size():
				faces.append(shape.skin.surfaces[name].vertices[indices[i]])
				if i % 3 == 0:
					names.append(name)
		var mesh := TriangleMesh.new()
		mesh.create_from_faces(faces)
		var places := 0
		for room in shape.plan.rooms:
			if room.block.parent == null:
				continue
			var how := HouseShape._wall_of(room.rect, HousePlan.OPPOSITE[room.block.side])
			var span: Vector2 = how[3]
			var outside := 0
			for i in 80:
				for j in 40:
					var at: Vector3 = how[0] + how[1] * lerpf(span.x + 0.05, span.y - 0.05, i / 79.0) + Vector3.UP * (room.y + 0.1 + j * 0.05)
					if at.y > shape.plan.ceiling(room, Vector2(at.x, at.z)) - 0.15:
						continue
					places += 1
					if _first_seen(shape, mesh, names, at + how[2] * 0.4, at - how[2] * 0.1).begins_with("outside/"):
						outside += 1
			# In a corner the end of a rod may still show, for a hand's width.
			assert_lt(outside, 8, "places of the wall of %s where one sees the outside of the older part" % room.id)
		assert_gt(places, 2000)
		var doors := 0
		for opening in shape.plan.openings:
			if opening.kind != "door" or opening.is_outside():
				continue
			doors += 1
			var along := Vector3.RIGHT if opening.along == "x" else Vector3.BACK
			var out := Vector3.BACK if opening.along == "x" else Vector3.RIGHT
			var foot := (out * opening.at) + along * opening.middle + Vector3.UP * opening.y
			for looks: Vector3 in [out, -out]:
				var gone := 0
				for way: float in [-1.0, 1.0]:
					for i in 20:
						var at := foot + along * way * (opening.wide / 2.0 + 0.06) + Vector3.UP * lerpf(0.15, opening.high, i / 19.0)
						if _first_seen(shape, mesh, names, at + looks * (opening.thick / 2.0 + 0.4), at) != "inside/timber":
							gone += 1
				assert_eq(gone, 0, "places of the posts of the door between %s that are behind the plaster" % [opening.rooms.map(func(room: HousePlan.Room) -> String: return room.id)])
		assert_gt(doors, 1)


func test_the_boards_of_two_walls_end_behind_the_post_in_their_corner() -> void:
	# A new part is of thin wood.
	var history := SMALL.duplicate(true)
	history[1].years_ago = 5
	var shape := HouseShape.new(HousePlan.of(history, SEED), SEED)
	var outer := shape.plan.room("shed").block.outer()
	for corner: Vector2 in [outer.position, Vector2(outer.end.x, outer.position.y)]:
		var posts := shape.skin.timbers.filter(func(one: Dictionary) -> bool:
			var path: PackedVector3Array = one.path
			return absf(path[0].x - path[-1].x) < 0.01 and path[-1].y - path[0].y > 1.0 and Vector2(path[0].x, path[0].z).distance_to(corner) < 0.2)
		assert_eq(posts.size(), 1, "a post at %s" % corner)
		for post: Dictionary in posts:
			var away := (Vector2(post.path[0].x, post.path[0].z) - corner) * (corner - outer.get_center()).sign()
			assert_gt(minf(away.x, away.y) + post.wide / 2.0, HouseShape.LAPS, "it stands out of the boards on both sides")
			assert_lt(maxf(away.x, away.y) - post.wide / 2.0, -0.05, "and their ends are behind it")


func test_no_stone_of_the_floor_lies_over_the_stair_to_the_cellar() -> void:
	var shape := _shape(TALL)
	var stair: HousePlan.Stair = shape.plan.stairs[shape.plan.stairs.find_custom(func(one: HousePlan.Stair) -> bool: return one.from.floor_number < 0)]
	var floor_y := stair.to.y
	for name: String in ["inside/flags", "inside/mortar"]:
		var surface: HouseSkin.Surface = shape.skin.surfaces[name]
		var over := 0
		var beside := 0
		for i in range(0, surface.indices.size(), 3):
			var middle := shape.skin.bender.back((surface.vertices[surface.indices[i]] + surface.vertices[surface.indices[i + 1]] + surface.vertices[surface.indices[i + 2]]) / 3.0)
			if absf(middle.y - floor_y) > 0.05:
				continue
			if stair.well.grow(-0.01).has_point(Vector2(middle.x, middle.z)):
				over += 1
			elif stair.well.grow(0.5).has_point(Vector2(middle.x, middle.z)):
				beside += 1
		assert_eq(over, 0, "%s over the well" % name)
		assert_gt(beside, 0, "%s round it" % name)
	assert_false(shape.skin.surfaces.keys().any(func(name: String) -> bool: return name.begins_with("over")), "what was cut away is gone")


func test_no_daylight_comes_through_the_walls_of_a_cellar() -> void:
	# One of its own: its light goes into the colors of what is in it.
	var shape := HouseShape.new(HousePlan.of(TALL, SEED, {}), SEED)
	HouseLight.bake(shape)
	var stair: HousePlan.Stair = shape.plan.stairs[shape.plan.stairs.find_custom(func(one: HousePlan.Stair) -> bool: return one.from.floor_number < 0)]
	var walls: HouseSkin.Surface = shape.skin.surfaces["inside/limewash"]
	var lightest := 0.0
	var count := 0
	for i in walls.vertices.size():
		var there := shape.skin.bender.back(walls.vertices[i])
		# The end of a wall over the ceiling is in nobody's sight.
		if there.y > stair.from.y + HousePlan.STOREY - HousePlan.BOARDS or stair.well.grow(1.0).has_point(Vector2(there.x, there.z)):
			continue
		count += 1
		lightest = maxf(lightest, walls.colors[i].r * walls.colors[i].r)
	assert_gt(count, 50)
	assert_lt(lightest, 0.2, "away from the stair it is dark, also in the corners")


# -- On the lake, and for gnomes (#500) -----------------------------------------------

func test_a_house_of_the_lake_is_of_clay_and_reed_and_stands_on_piles() -> void:
	var clay := {"walls": "daub, and clay from the lake, tarred", "roof": "their own reed"}
	var lake: Array[Dictionary] = [
		{"kind": "first_room", "years_ago": 60, "built_of": {"footing": "piles in the shallows"}, "rooms": [{"id": "hall", "name": "the hall", "floor": 0, "use": "living", "hearth": true}]},
		{"kind": "upper_floor", "years_ago": 30, "against": "hall", "stair": {"kind": "inside", "from": "hall"}, "rooms": [{"id": "up", "name": "the room upstairs", "floor": 1, "use": "bedroom", "sleeps": ["a"]}]},
		{"kind": "shed", "years_ago": 10, "side": "right", "against": "hall", "built_of": {"walls": "reed bundles"}, "rooms": [{"id": "nets", "name": "the nets", "floor": 0, "use": "store"}]},
	]
	var plan: HousePlan = HousePlan.of(lake, SEED, {"hall": {"clad": {"back": "tar"}}}, clay)
	assert_eq(_wrong(plan), PackedStringArray())
	assert_eq(HouseShape.gap_in(plan), "")
	assert_eq(plan.hands.map(func(hand: HouseHand) -> String: return hand.walls), ["clay", "clay", "bundles"])
	assert_true(plan.hands.all(func(hand: HouseHand) -> bool: return hand.piles), "what is built on to a house over water stands in it too")
	var shape: HouseShape = HouseShape.new(plan, SEED)
	assert_eq(shape.skin.bender.jetty, 0.0, "the floor above doesn't come out over the front")
	for name: String in ["outside/clay", "outside/reed", "outside/tar", "inside/reed"]:
		assert_true(shape.skin.surfaces.has(name), name)
	var lowest: float = Array(shape.skin.surfaces["outside/timber"].vertices).map(func(at: Vector3) -> float: return at.y).min()
	assert_lt(lowest, -4.0, "down to the bed of the lake, and into that")
	# No two piles are as far from the next: not one line of them is a comb.
	var feet: Array[float] = []
	for at: Vector3 in shape.skin.surfaces["outside/timber"].vertices:
		if at.y < -4.0 and at.z > plan.room("hall").rect.end.y - 0.4 and not feet.any(func(other: float) -> bool: return absf(other - at.x) < 0.45):
			feet.append(at.x)
	feet.sort()
	var apart := range(1, feet.size()).map(func(i: int) -> float: return feet[i] - feet[i - 1])
	assert_gt(apart.size(), 2)
	assert_gt(float(apart.max()) / float(apart.min()), 1.15)


func test_a_hull_for_a_roof_is_round() -> void:
	var history: Array[Dictionary] = [{"kind": "first_room", "years_ago": 2, "rooms": [{"id": "hold", "name": "the hold", "floor": 0, "use": "living", "hearth": true}]}]
	var plan: HousePlan = HousePlan.of(history, SEED, {"hold": {"deep": 5.4, "long": 6.0, "walls": 1.15, "pitch": 1.0, "eaves": 0.2}}, {"walls": "lake clay", "roof": "the hull of a barge"})
	var block := plan.room("hold").block
	assert_true(block.is_hull)
	var middle := block.rect.get_center()
	var high := func(share: float) -> float: return block.slope(middle + Vector2(0.0, block.rect.size.y / 2.0 * share))
	assert_almost_eq(high.call(1.0), block.plate, 0.01, "it rests on the wall")
	assert_gt(high.call(0.5), lerpf(block.plate, high.call(0.0), 0.75), "and is much higher than a slope would be halfway")
	assert_almost_eq(high.call(0.5), high.call(-0.5), 0.01)


func test_a_house_for_gnomes_is_smaller_as_a_whole() -> void:
	var data := {"seed": SEED, "history": SMALL, "hearths": "never"}
	var human: House = autofree(GenerateHouses.make(data, 0)[0])
	var gnome: House = autofree(GenerateHouses.make(data.merged({"scale": 0.5}), 0)[0])
	for i in human.rooms.size():
		assert_almost_eq((gnome.rooms[i].box as AABB).size, (human.rooms[i].box as AABB).size * 0.5, Vector3.ONE * 0.001)
	assert_almost_eq((gnome.get_node(^"Outside") as MeshInstance3D).mesh.get_aabb().size, (human.get_node(^"Outside") as MeshInstance3D).mesh.get_aabb().size * 0.5, Vector3.ONE * 0.01)
	for i in human.doors().size():
		assert_almost_eq(gnome.doors()[i].size, human.doors()[i].size * 0.5, Vector3.ONE * 0.001)
		assert_almost_eq(gnome.doors()[i].position, human.doors()[i].position * 0.5, Vector3.ONE * 0.001)
	assert_true(gnome.find_children("*", "Node3D", true, false).all(func(node: Node3D) -> bool: return not node is CollisionObject3D or node.scale.is_equal_approx(Vector3.ONE)), "what is solid can't be scaled")


func test_a_gnome_gets_up_a_ladder_into_a_tower_and_stands_in_nobodys_way() -> void:
	# (#569) As wide as anybody in rooms of half the size: their head needs more of the hole, and they more of the floor.
	var built := {"hall": {"deep": 7.6, "long": 8.9, "pitch": 0.95}, "up": {"walls": 2.0}, "tower": {"long": 4.9, "stair_at": "middle"}, "house": {"doors": 1.28}}
	var history: Array[Dictionary] = [TALL[0], {"kind": "upper_floor", "years_ago": 30, "against": "hall", "stair": {"kind": "inside", "from": "hall"}, "rooms": TALL[2].rooms},
		{"kind": "turret", "years_ago": 9, "against": "up", "stair": {"kind": "ladder", "from": "up"}, "rooms": [{"id": "tower", "name": "the tower", "floor": 2, "use": "work"}]}]
	var plan: HousePlan = HousePlan.of(history, SEED, built)
	assert_eq(_wrong(plan), PackedStringArray())
	var ladder: HousePlan.Stair = plan.stairs[1]
	assert_eq(ladder.kind, "ladder")
	assert_almost_eq(ladder.well.get_area(), (ladder.rect.size.dot(ladder.way.abs()) + 2.0 * HousePlan.WELL_BEFORE) * ladder.rect.size.dot(Vector2.ONE - ladder.way.abs()), 0.01, "its hole goes on before its foot")
	for room in plan.rooms:
		var at := GenerateHouses._free_place(room, 0.8)
		assert_true(room.rect.grow(-0.79).has_point(at), room.id)
		assert_false(room.taken.any(func(taken: Rect2) -> bool: return taken.grow(0.79).has_point(at)), room.id)


func test_a_cellar_can_have_a_second_room() -> void:
	var history := TALL.duplicate(true)
	history[1].rooms.append({"id": "far", "name": "the far cellar", "floor": -1, "use": "store"})
	for side: String in ["left", "right"]:
		var plan: HousePlan = HousePlan.of(history, SEED, {"hall": {"long": 9.0, "deep": 7.0}, "cellar": {"stair_at": "right" if side == "left" else "left"}, "far": {"long": 2.6, "side": side}})
		assert_eq(_wrong(plan), PackedStringArray(), side)
		if plan.problem.is_empty():
			assert_almost_eq(plan.room("far").rect.size.x, 2.6, 0.01)
			assert_false(plan.room("far").rect.intersects(plan.room("cellar").rect))


func test_a_mason_builds_a_straight_house_and_who_adds_to_it_does_not() -> void:
	var off := func(built: Dictionary, room: String, up: float) -> Vector3:
		var shape := HouseShape.new(HousePlan.of(SMALL, SEED, built), SEED)
		var rect := shape.plan.room(room).rect
		var at := Vector3(rect.get_center().x, HousePlan.PLINTH + up, rect.get_center().y)
		return shape.skin.bend(at) - shape.skin.bend(Vector3(at.x, HousePlan.PLINTH, at.z)) - Vector3.UP * up
	assert_lt((off.call({"house": {"crooked": 0.0}}, "room", 2.4) as Vector3).length(), 0.005, "upright")
	assert_gt((off.call({}, "room", 2.4) as Vector3).length(), 0.02)
	assert_gt((off.call({"house": {"crooked": 0.0}}, "shed", 1.8) as Vector3).length(), 0.01, "the lean-to is somebody else's")
	# What leans away from it, to the back, and a house that sits comes out at its ends over the sill.
	assert_lt((off.call({"shed": {"leans": 0.3}}, "shed", 1.8) as Vector3).z, (off.call({}, "shed", 1.8) as Vector3).z - 0.05)
	# In the room over the first one, that is: where it was built on.
	var history: Array[Dictionary] = [SMALL[0], {"kind": "upper_floor", "years_ago": 30, "against": "room", "stair": {"kind": "inside", "from": "room"}, "rooms": [{"id": "up", "name": "the room upstairs", "floor": 1, "use": "bedroom", "sleeps": ["b"]}]}]
	var wide := func(built: Dictionary) -> float:
		var shape := HouseShape.new(HousePlan.of(history, SEED, {"room": {"deep": 6.4, "long": 7.6}}.merged(built)), SEED)
		var room := shape.plan.room("up")
		var z := room.rect.get_center().y
		return shape.skin.bend(Vector3(room.rect.end.x, room.y + 1.2, z)).x - shape.skin.bend(Vector3(room.rect.position.x, room.y + 1.2, z)).x
	assert_gt(wide.call({"house": {"sits": 0.5}}), (wide.call({}) as float) + 0.3)


func test_a_stork_has_a_wheel_over_the_chimney() -> void:
	# It lies on irons, and a chimney has none of its own.
	var highest := func(style: Dictionary) -> Vector2:
		var shape := HouseShape.new(HousePlan.of(SMALL, SEED, {"room": style}), SEED)
		var high := Vector2.ZERO
		for name: String in shape.skin.surfaces:
			for vertex: Vector3 in shape.skin.surfaces[name].vertices if name.begins_with("outside/") else PackedVector3Array():
				high[int(name == "outside/iron")] = maxf(high[int(name == "outside/iron")], vertex.y)
		return high
	var plain: Vector2 = highest.call({})
	assert_lt(plain.y, plain.x - 0.5)
	var wheel: Vector2 = highest.call({"chimney": "stork"})
	assert_gt(wheel.y, wheel.x - 0.2, "as high as anything is")


func test_rooms_in_the_roof_can_lie_on_two_floors() -> void:
	var history: Array[Dictionary] = [
		{"kind": "first_room", "years_ago": 60, "rooms": [{"id": "hall", "name": "the hall", "floor": 0, "use": "living", "hearth": true}]},
		{"kind": "roof_room", "years_ago": 10, "against": "hall", "stair": {"kind": "inside", "from": "hall"}, "rooms": [
			{"id": "low", "name": "the floor between", "floor": 1, "use": "work"},
			{"id": "high", "name": "the loft", "floor": 2, "use": "bedroom", "sleeps": ["a"]}]},
	]
	var plan: HousePlan = HousePlan.of(history, SEED, {"hall": {"deep": 8.0, "long": 9.5, "pitch": 1.4}, "low": {"landing": true}, "high": {"over_all": true, "walls": 1.0}})
	assert_eq(_wrong(plan), PackedStringArray())
	assert_eq([plan.room("low").floor_number, plan.room("high").floor_number], [1, 2])
	assert_eq(plan.stairs.size(), 2, "each has its own")


# What the houses of Goldthorpe brought (#505).


func test_what_a_town_says_first_about_its_houses_is_about_all_of_them() -> void:
	var town := {"walls": "timber and daub, washed with ochre. The rich have brick.", "roof": "wheat straw. The Hall has slate."}
	var plan: HousePlan = HousePlan.of(SMALL, SEED, {"house": {"ochre": 0.4}}, town)
	assert_eq([plan.hands[0].walls, plan.hands[0].roof, plan.hands[0].lime], ["daub", "thatch", "ochre"])
	assert_ne(plan.hands[0].wash, plan.hands[1].wash, "a lean-to was done from another bucket")
	var surfaces: Dictionary = HouseShape.new(plan, SEED).skin.surfaces
	assert_true(surfaces.has("outside/ochre") and not surfaces.has("outside/limewash"))
	assert_true(surfaces.has("inside/limewash"), "in the rooms it's lime, for the light")
	assert_eq(HousePlan.of(SMALL, SEED, {"house": {"lime": "limewash"}}, town).hands[0].lime, "limewash", "who wants to be different is white")
	assert_eq(HousePlan.of(SMALL, SEED, {}, {"walls": "daub and timber"}).hands[0].lime, "limewash", "and so is another town")
	var last := -1.0
	for means: String in ["poor", "getting_by", "comfortable", "well_off", "rich"]:
		var wash: float = HousePlan.of(SMALL, SEED, {"house": {"ochre": HouseHand.OCHRE[means]}}, town).hands[0].wash
		assert_gt(wash, last, "who has more buys more of it: %s" % means)
		last = wash


func test_a_narrow_house_has_its_stair_along_the_wall_that_is_said() -> void:
	# A gable on the street, with one room on each floor.
	var history: Array[Dictionary] = [SMALL[0], {"kind": "upper_floor", "years_ago": 30, "against": "room", "stair": {"kind": "inside", "from": "room"}, "rooms": [{"id": "up", "name": "the room upstairs", "floor": 1, "use": "bedroom", "sleeps": ["b"]}]}]
	for at: String in ["left", "right"]:
		var plan: HousePlan = HousePlan.of(history, SEED, {"room": {"deep": 7.2, "long": 4.9, "walls": 2.65, "ridge": "z", "pitch": 1.5, "hearth_at": "right" if at == "left" else "left"}, "up": {"stair_at": at}, "house": {"hearth_side": "right" if at == "left" else "left"}})
		assert_eq(_wrong(plan), PackedStringArray(), at)
		if plan.problem.is_empty():
			assert_almost_eq(HousePlan._edge(plan.stairs[0].rect, at), HousePlan._edge(plan.stairs[0].from.rect, at), 0.01, "along the wall at the %s" % at)
			assert_almost_eq(plan.room("room").rect.size.x, 4.9, 0.3, "and it is as narrow as it was meant to be")


func test_a_landing_can_be_deep_enough_for_a_second_stair() -> void:
	var history: Array[Dictionary] = [LARGE[0], {"kind": "upper_floor", "years_ago": 30, "against": "hall", "stair": {"kind": "inside", "from": "hall"}, "rooms": LARGE[2].rooms},
		{"kind": "roof_room", "years_ago": 10, "against": "top", "stair": {"kind": "inside", "from": "top"}, "rooms": [{"id": "attic", "name": "the attic", "floor": 2, "use": "bedroom", "sleeps": ["d"]}]}]
	var plan: HousePlan = HousePlan.of(history, SEED, {"hall": {"deep": 6.8, "pitch": 1.4}, "top": {"deep": 4.0}, "attic": {"over_all": true, "walls": 0.4}})
	assert_eq(_wrong(plan), PackedStringArray())
	assert_almost_eq(plan.room("top").rect.size.y, 4.0, 0.15)
	assert_eq(plan.stairs.map(func(stair: HousePlan.Stair) -> String: return stair.to.id), ["top", "attic"])
	assert_false((plan.stairs[1].rect as Rect2).intersects(plan.stairs[0].well), "one doesn't go up over the other's hole")


func test_a_gallery_goes_on_from_the_landing_of_the_flight_to_it() -> void:
	# The rooms for guests over the stable of an inn.
	var history: Array[Dictionary] = [
		{"kind": "first_room", "years_ago": 70, "rooms": [{"id": "hall", "name": "the hall", "floor": 0, "use": "living", "hearth": true}]},
		{"kind": "wing", "years_ago": 20, "side": "back", "against": "hall", "stair": {"kind": "outside", "from": "hall"}, "stair_to": "beds", "rooms": [
			{"id": "stable", "name": "the stable", "floor": 0, "use": "animals"}, {"id": "beds", "name": "the rooms over it", "floor": 1, "use": "guests"}, {"id": "last", "name": "the last room", "floor": 1, "use": "guests"}]},
		{"kind": "gallery", "years_ago": 20, "side": "right", "against": "beds", "view": "the yard", "rooms": []},
	]
	var plan: HousePlan = HousePlan.of(history, SEED, {"stable": {"deep": 11.5, "long": 5.0, "walls": 2.6}, "beds": {"gallery": "all", "stair_at": "right", "stair_up": "front"}})
	assert_eq(plan.problem, "")
	if not plan.problem.is_empty():
		return
	var flight := plan.outside_stairs[0]
	var gallery := plan.galleries[0]
	assert_eq(flight.way, HousePlan.WAYS.front, "it goes up to the front, as was said")
	assert_eq(gallery.flight, flight)
	assert_false(gallery.rect.grow(-0.01).intersects(flight.landing), "it doesn't lie over the landing")
	assert_true(gallery.rect.grow(0.02).intersects(flight.landing), "and nothing is between them")
	assert_false(gallery.rect.grow(-0.01).intersects(flight.rect), "nor is it in the way of who climbs")


func test_every_step_of_a_flight_outside_takes_its_share_where_the_floor_it_goes_to_was_lifted() -> void:
	for history: Array in [TALL]:
		var shape: HouseShape = _shape(history)
		var flight := shape.plan.outside_stairs[0]
		var run := absf((flight.rect.size * flight.way).x + (flight.rect.size * flight.way).y)
		var from := flight.rect.get_center() - flight.way * run / 2.0
		var high := flight.room.y
		var place := func(along: float, up: float, off: float) -> Vector3:
			var at := from + flight.way * along + Vector2(-flight.way.y, flight.way.x) * off
			return Vector3(at.x, up, at.y)
		# As if somebody had jacked up that floor by a quarter of a metre more.
		var lifted := shape.skin.shared(place, run, high + 0.25, 0.0)
		var before := 0.0
		for i in 15:
			var share := (i + 1) / 15.0
			var at: Vector3 = lifted.call(run * share, high * share, 0.0)
			var top := shape.skin.bend(at).y
			assert_lt(top - before, 0.34, "step %d is one that the player can take" % i)
			before = top


func test_shoes_hang_over_the_door_and_a_small_door_is_in_the_lower_half_of_it() -> void:
	var of := func(built: Dictionary) -> HouseShape: return HouseShape.new(HousePlan.of(SMALL, SEED, {"house": built}), SEED)
	var bare: HouseShape = of.call({})
	var shod: HouseShape = of.call({"shoes": 1})
	var front := shod.plan.front_door
	var middle := front.place(front.middle)
	var iron := func(shape: HouseShape) -> Array: return Array(shape.skin.surfaces["outside/iron"].vertices).filter(func(at: Vector3) -> bool: return at.y > front.y + front.high + 0.1 and Vector2(at.x, at.z).distance_to(middle) < 0.6) if shape.skin.surfaces.has("outside/iron") else []
	assert_gt(iron.call(shod).size(), iron.call(bare).size(), "over the door")
	assert_gt(iron.call(of.call({"shoes": 3})).size(), iron.call(shod).size())
	assert_ne(iron.call(of.call({"shoes": 1, "shoes_hang": "down"})), iron.call(shod), "who hangs it the other way round lets the luck out")
	var small: HouseShape = of.call({"small_door": "blue"})
	for i in small.doors.size():
		var leaf: HouseSkin = small.doors[i].skin
		var is_front: bool = small.doors[i].opening == small.plan.front_door
		assert_eq(leaf.surfaces.has("inside/blue"), is_front)
		if is_front:
			var highest: float = Array(leaf.surfaces["inside/blue"].vertices).map(func(at: Vector3) -> float: return at.y).max()
			assert_between(highest - small.plan.front_door.y, 0.9, front.high * 0.6, "as high as a gnome needs")


func test_a_door_turns_on_the_side_that_is_said() -> void:
	var sides := ["left", "right"].map(func(side: String) -> bool:
		var plan: HousePlan = HousePlan.of(SMALL, SEED, {"room": {"hinge": side}})
		assert_eq(plan.problem, "")
		return plan.front_door.hinge_high)
	# Who goes in by the front looks to the back, and has the side of the larger x at the right.
	assert_eq(sides, [false, true])


## The steward's house has a floor over its oldest room, and none over the two that were put at its end: the roof goes on over all three, and so does the wall.
func test_the_end_of_a_house_is_closed_where_the_floor_upstairs_does_not_go_so_far() -> void:
	var history: Array[Dictionary] = [LARGE[0], {"kind": "bay", "years_ago": 50, "side": "right", "against": "hall", "rooms": [{"id": "end", "name": "the end", "floor": 0, "use": "work"}]},
		{"kind": "upper_floor", "years_ago": 30, "against": "hall", "stair": {"kind": "inside", "from": "hall"}, "rooms": LARGE[2].rooms}]
	var shape := HouseShape.new(HousePlan.of(history, SEED), SEED)
	assert_eq(shape.plan.problem, "")
	var block := shape.plan.room("end").block
	assert_eq(block, shape.plan.room("hall").block)
	var upstairs := shape.plan.rooms.filter(func(one: HousePlan.Room) -> bool: return one.floor_number == 1)
	assert_gt(upstairs.size(), 0)
	for one: HousePlan.Room in upstairs:
		assert_lt(one.rect.end.x, block.rect.end.x - 1.0, "it doesn't go so far")
	var mesh := _wall_mesh(shape)
	for share: float in [0.15, 0.35, 0.5, 0.65, 0.85]:
		for up: float in [0.3, 1.2, 2.0]:
			var place := shape.skin.bend(Vector3(block.outer().end.x, HousePlan.floor_y(1) + up, lerpf(block.rect.position.y, block.rect.end.y, share)))
			var hit := mesh.intersect_ray(place + Vector3(1.5, 0.0, 0.0), Vector3.LEFT)
			assert_false(hit.is_empty(), "one sees through it at %s" % place)
			if not hit.is_empty():
				assert_lt(absf(hit.position.x - place.x), 0.6, "its wall is at its end, at %s" % place)


# What the houses of the Row brought (#571).


## The top of all that is built of [param name], which is INF under everything when there is none of it.
func _top_of(shape: HouseShape, name: String) -> float:
	var vertices := Array(shape.skin.surfaces[name].vertices) if shape.skin.surfaces.has(name) else []
	return vertices.reduce(func(most: float, at: Vector3) -> float: return maxf(most, at.y), -INF)


func test_a_roof_with_layers_is_thicker_and_its_chimney_comes_out_over_it() -> void:
	var of := func(built: Dictionary) -> HouseShape: return HouseShape.new(HousePlan.of(SMALL, SEED, {"room": {"deep": 5.0}.merged(built)}), SEED)
	var one: HouseShape = of.call({})
	var four: HouseShape = of.call({"layers": 4})
	assert_almost_eq(_top_of(four, "outside/thatch") - _top_of(one, "outside/thatch"), 3.0 * HouseRoof.THICK, 0.15)
	assert_gt(_top_of(four, "outside/stone"), _top_of(four, "outside/thatch"), "its chimney")
	# What is under it is as it was: a loft gets no lower, and it is laid on the same rafters.
	var ridge := one.plan.blocks[0].rect.get_center()
	assert_almost_eq((four._roof_of[four.plan.blocks[0]] as HouseRoof).under(ridge), (one._roof_of[one.plan.blocks[0]] as HouseRoof).under(ridge), 0.01)


func test_who_had_no_stone_built_a_chimney_of_something_else() -> void:
	var of := func(style: String) -> HouseShape: return HouseShape.new(HousePlan.of(SMALL, SEED, {"room": {"chimney": style}}), SEED)
	for made: Array in [["turf", "outside/turf", "outside/clay"], ["barrel", "outside/mortar", "outside/boards"]]:
		var shape: HouseShape = of.call(made[0])
		var ridge := _top_of(shape, "outside/thatch")
		assert_gt(_top_of(shape, made[1]), ridge, "%s goes over the ridge" % made[0])
		assert_gt(_top_of(shape, made[2]), _top_of(shape, made[1]) - 0.1, "%s: what is on top of it" % made[0])
		assert_lt(_top_of(shape, "outside/stone"), ridge, "%s: no stone" % made[0])
		assert_gt(shape.smokes[-1].y, _top_of(shape, made[1]), "%s: the smoke comes out at the top" % made[0])


func test_a_door_gets_a_patch_and_a_ridge_a_horse_of_straw() -> void:
	var patched := HouseShape.new(HousePlan.of(SMALL, SEED, {"house": {"door_patch": "red"}, "room": {"straw_horse": 1.0}}), SEED)
	for door: Dictionary in patched.doors:
		assert_eq((door.skin as HouseSkin).surfaces.has("inside/red"), door.opening == patched.plan.front_door)
	var plain := HouseShape.new(HousePlan.of(SMALL, SEED), SEED)
	assert_between(_top_of(patched, "outside/reed") - _top_of(plain, "outside/thatch"), 0.8, 2.0, "it stands on the ridge")
	assert_false(plain.skin.surfaces.has("outside/reed"))


func test_a_porch_in_the_colours_of_the_hall_is_grey_and_gold() -> void:
	var history: Array[Dictionary] = [SMALL[0], {"kind": "porch", "years_ago": 1, "side": "front", "against": "room", "rooms": []}]
	var of := func(built: Dictionary) -> HouseShape: return HouseShape.new(HousePlan.of(history, SEED, {"house": built}), SEED)
	var plain: HouseShape = of.call({})
	var painted: HouseShape = of.call({"porch_paint": "hall"})
	for name: String in ["outside/grey", "outside/gold"]:
		assert_eq([plain.skin.surfaces.has(name), painted.skin.surfaces.has(name)], [false, true], name)
	assert_lt(painted.skin.surfaces["outside/timber"].vertices.size(), plain.skin.surfaces["outside/timber"].vertices.size(), "its timber has been painted, and that of the house not")


# What the houses of the far end of the Row brought (#579).


func _leaf_of(shape: HouseShape) -> HouseSkin:
	for door: Dictionary in shape.doors:
		if door.opening == shape.plan.front_door:
			return door.skin
	return null


func test_a_front_door_is_a_hurdle_or_of_two_halves() -> void:
	var of := func(built: Dictionary) -> HouseSkin: return _leaf_of(HouseShape.new(HousePlan.of(SMALL, SEED, {"house": built}), SEED))
	var plain: HouseSkin = of.call({})
	assert_false(plain.surfaces.has("inside/reed"))
	assert_true((of.call({"door_leaf": "hurdle"}) as HouseSkin).surfaces.has("inside/reed"), "stuffed with straw")
	var halves: HouseSkin = of.call({"halves": true})
	assert_gt(halves.surfaces["inside/iron"].vertices.size(), plain.surfaces["inside/iron"].vertices.size(), "where it is cut, and its bolt")


func test_a_pot_is_a_chimney() -> void:
	var of := func(style: String) -> HouseShape: return HouseShape.new(HousePlan.of(SMALL, SEED, {"room": {"chimney": style}}), SEED)
	var shape: HouseShape = of.call("pot")
	assert_gt(_top_of(shape, "outside/clay"), _top_of(of.call("narrow"), "outside/clay"), "of clay, on the roof")
	assert_gt(shape.smokes[-1].y, _top_of(shape, "outside/clay") - 0.25, "the smoke comes out of it")


func test_a_ridge_goes_up_and_down_like_a_hill() -> void:
	var spread := func(built: Dictionary) -> float:
		var shape := HouseShape.new(HousePlan.of(SMALL, SEED, {"room": {"long": 8.0}.merged(built)}), SEED)
		var block: HousePlan.Block = shape.plan.blocks[0]
		var roof: HouseRoof = shape._roof_of[block]
		var heights := []
		for i in 13:
			heights.append(roof.top(Vector2(lerpf(block.rect.position.x + 0.8, block.rect.end.x - 0.8, i / 12.0), block.rect.get_center().y)))
		return heights.max() - heights.min()
	assert_gt(spread.call({"hills": 0.4}), spread.call({}) + 0.08)


## A house dug into a bank has earth up to its roof on those sides, and none before its door. One walks up over it, and where the house stands in the world it doesn't count as the house.
func test_a_bank_stands_against_a_house_that_was_dug_into_it() -> void:
	var history: Array[Dictionary] = [SMALL[0]]
	var plan := HousePlan.of(history, SEED, {"house": {"banked": ["back", "left"], "roof_tree": false}, "room": {"walls": 2.0, "pitch": 0.8}})
	assert_eq(plan.problem, "")
	var shape := HouseShape.new(plan, SEED)
	var walls: Rect2 = plan.blocks[0].outer()
	var behind := Vector2(walls.get_center().x, walls.position.y - 0.4)
	var before := Vector2(walls.get_center().x, walls.end.y + 1.0)
	assert_false(shape.bank.leaves_out.call(behind))
	assert_gt(shape.bank.high.call(behind), 1.4, "as high as the eaves")
	assert_true(shape.bank.leaves_out.call(before), "one gets to the door")
	assert_lt(shape.bank.high.call(behind - Vector2(0, 3.0)), shape.bank.high.call(behind) - 1.5, "and it goes down to the land")
	assert_gt((shape.bank.solid as PackedVector3Array).size(), 100)
	assert_eq(HouseShape.new(HousePlan.of(SMALL, SEED), SEED).bank, {})


func test_hutches_stand_beside_the_door_and_not_before_it() -> void:
	var history: Array[Dictionary] = [SMALL[0], {"kind": "lean_to", "years_ago": 9, "side": "right", "against": "room", "rooms": [{"id": "pen", "name": "the pen", "floor": 0, "use": "animals"}]}]
	var plan := HousePlan.of(history, SEED, {"pen": {"hutches": 9}})
	assert_eq(plan.problem, "")
	assert_eq(HouseShape.new(plan, SEED).hutches, 9)


# What the houses by the brook and at the race track brought (#570).


## A front of boards before a house is higher than its roof, one goes in under it by the same door, and its ground is painted: no window of it is one of the house.
func test_a_false_front_is_higher_than_the_house() -> void:
	var of := func(built: Dictionary) -> HouseShape: return HouseShape.new(HousePlan.of([SMALL[0]] as Array[Dictionary], SEED, {"house": built}), SEED)
	var plain: HouseShape = of.call({})
	var fronted: HouseShape = of.call({"false_front": true})
	assert_eq(fronted.plan.problem, "")
	var eaves: float = plain.plan.blocks[0].plate
	assert_gt(_top_of(fronted, "outside/gold"), eaves + 2.0)
	assert_false(plain.skin.surfaces.has("outside/gold"))
	assert_eq(fronted.doors.size(), plain.doors.size())
	assert_eq(fronted.plan.front_door.at, plain.plan.front_door.at)


## Who lives in a carriage has walls of ash and leather and a roof over hoops, and steps down from it.
func test_a_carriage_is_a_room() -> void:
	var coach := SMALL[0].duplicate(true)
	coach.built_of = {"walls": "ash and leather", "roof": "black leather over hoops"}
	coach.rooms[0].hearth = false
	var history: Array[Dictionary] = [coach]
	var plan := HousePlan.of(history, SEED, {"room": {"deep": 3.0, "long": 4.2, "pitch": 0.5, "on_door": "crest"}})
	assert_eq(plan.problem, "")
	var shape := HouseShape.new(plan, SEED)
	assert_true(plan.blocks[0].is_hull, "it has no ridge")
	assert_eq([shape.skin.surfaces.has("outside/gold"), shape.skin.surfaces.has("outside/thatch")], [true, false])
	for name: String in shape.skin.surfaces:
		assert_true(ResourceLoader.exists("res://assets/houses/%s.tres" % name.trim_suffix("/bars").replace("/", "_")) or name.begins_with("glass"), "%s has a material" % name)


## The pipe of a stove goes out through the wall and up past the roof, and smokes there; nothing of stone goes through the roof.
func test_the_pipe_of_a_stove_goes_up_beside_the_house() -> void:
	var usual := _shape(SMALL)
	var shape := HouseShape.new(HousePlan.of(SMALL, SEED, {"room": {"hearth": "stove", "chimney": "pipe"}}), SEED)
	assert_eq(shape.plan.problem, "")
	assert_eq([shape.smokes.size(), shape.fires.size()], [1, 1])
	assert_false(shape.plan.hearths[0].has_stack)
	assert_almost_eq(shape.smokes[0].y, _top_of(shape, "outside/iron"), 0.3)
	var outer: Rect2 = shape.plan.blocks[0].outer()
	assert_false(outer.has_point(Vector2(shape.smokes[0].x, shape.smokes[0].z)), "beside it")
	assert_lt(_top_of(shape, "outside/stone"), _top_of(usual, "outside/stone"))


## The soup and the sheets are boiled on one chimney: of two hearths back to back the one draws into the other.
func test_two_hearths_share_a_chimney() -> void:
	var bay := BAY.duplicate(true)
	bay.rooms[0].merge({"use": "living", "hearth": true}, true)
	var history: Array[Dictionary] = [SMALL[0], bay]
	var built := {"room": {"hearth": "copper", "hearth_at": "left"}, "end": {"hearth_at": "right"}}
	var two := HouseShape.new(HousePlan.of(history, SEED, built.merged({"end": {"hearth_at": "right", "chimney": "narrow"}}, true)), SEED)
	var one := HouseShape.new(HousePlan.of(history, SEED, built.merged({"end": {"hearth_at": "right", "chimney": "shared"}}, true)), SEED)
	assert_eq([two.plan.problem, one.plan.problem], ["", ""])
	assert_eq([two.smokes.size(), one.smokes.size()], [2, 1])
	assert_eq(one.fires.size(), 2)
	var apart := (one.plan.hearths[0].rect.get_center() - one.plan.hearths[1].rect.get_center()).abs()
	assert_lt(apart.x, 2.2, "they stand back to back")


func test_chimneys_are_short_very_tall_or_limed() -> void:
	var of := func(style: String) -> HouseShape: return HouseShape.new(HousePlan.of(SMALL, SEED, {"room": {"chimney": style}}), SEED)
	var tops := ["short", "narrow", "very_tall"].map(func(style: String) -> float: return of.call(style).smokes[0].y)
	assert_lt(tops[0], tops[1])
	assert_gt(tops[2], tops[1] + 1.0)
	var limed := ["narrow", "white"].map(func(style: String) -> int: return of.call(style).skin.surfaces["outside/limewash"].vertices.size())
	assert_gt(limed[1], limed[0] + 100)


## Combs hang in a window, and the boards of an old stand have their numbers still: both only where the house's file says so.
func test_a_window_with_combs_and_a_wall_with_numbers() -> void:
	var count := func(built: Dictionary) -> int:
		var shape := HouseShape.new(HousePlan.of(SMALL, SEED, built), SEED)
		assert_eq(shape.plan.problem, "")
		return shape.skin.surfaces.values().reduce(func(sum: int, surface: HouseSkin.Surface) -> int: return sum + surface.vertices.size(), 0)
	var plain: int = count.call({})
	assert_gt(count.call({"room": {"combs": 7}}), plain + 200)
	assert_gt(count.call({"shed": {"numbers": [["back", 20, 31]]}}), plain + 100)
