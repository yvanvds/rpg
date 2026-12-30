extends GutTest
## The tool that builds the houses, tools/generate_houses.gd with tools/houses/ (#492; docs/design/houses.md), on two small histories of its own, never on the houses in data/houses/.
##
## - The same history and seed give the same house, light and all; another history gives another one, and what it can't build yet it refuses with a reason.
## - One can go everywhere: every room has a way to it, the doors and the way before them are free, and the furniture has its place where it is in nobody's way.
## - The roof is closed where an addition meets the old house: who looks up from a room sees out through a window or a door only, who looks at it from outside never sees into a room or the
##   back of anything, and no thatch is in a room.
## - A wall has a thickness, and a window is at the same place on both sides of it.
## - No part is square with another, and each looks as old as its year in the history says; the floor above sags at the corner that the history names.

const GenerateHouses := preload("res://tools/generate_houses.gd")
const HousePlan := preload("res://tools/houses/house_plan.gd")
const HouseShape := preload("res://tools/houses/house_shape.gd")
const HouseHand := preload("res://tools/houses/house_hand.gd")
const HouseStones := preload("res://tools/houses/house_stones.gd")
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
const BAY := {"kind": "bay", "years_ago": 10, "side": "right", "against": "room", "rooms": [{"id": "end", "name": "the end", "floor": 0, "use": "bedroom", "sleeps": ["b"]}]}

var _shapes := {}


func _shape(history: Array) -> HouseShape:
	if not _shapes.has(history):
		_shapes[history] = HouseShape.new(HousePlan.of(history, SEED), SEED)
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
	assert_true(HousePlan.of(LARGE, SEED).porch.has_area())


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
	var bare := BAY.duplicate(true)
	bare.unfinished = "Posts and beams stand."
	for history: Array in [[], [BAY], [SMALL[0], tower], [SMALL[0], lost], [SMALL[0], bare]]:
		assert_ne(HousePlan.of(history, SEED).problem, "", str(history).left(80))
	for data: Dictionary in [{"history": SMALL, "hearths": "sometimes"}, {"town": "honeywell", "household": "nobody"}, {"history": []}]:
		var made := GenerateHouses.make(data, 0)
		assert_null(made[0])
		assert_ne(made[1], "")


# -- The plan ---------------------------------------------------------------------

func test_one_can_go_everywhere() -> void:
	for history: Array in [SMALL, LARGE, [SMALL[0], BAY]]:
		var plan: HousePlan = HousePlan.of(history, SEED)
		assert_eq(plan.problem, "")
		var seen: Array[HousePlan.Room] = [plan.rooms[0]]
		for i in plan.rooms.size():
			for room in seen.duplicate():
				for opening in plan.openings_of(room):
					for other in opening.rooms:
						if opening.kind == "door" and other != null and other not in seen:
							seen.append(other)
				for stair in plan.stairs:
					if room == stair.from and stair.to not in seen:
						seen.append(stair.to)
		assert_eq(seen.size(), plan.rooms.size(), "every room has a way to it")
		assert_true(plan.front_door in plan.openings and plan.front_door.is_outside())
		for door in plan.openings:
			if door.kind == "door":
				assert_gte(door.wide, HousePlan.DOOR.x)
				assert_gte(door.high, HousePlan.DOOR.y)


func test_what_stands_in_a_room_is_in_nobodys_way() -> void:
	for history: Array in [SMALL, LARGE, [SMALL[0], BAY]]:
		var plan: HousePlan = HousePlan.of(history, SEED)
		for room in plan.rooms:
			for i in room.furniture.size():
				var rect: Rect2 = room.furniture[i].rect
				var called := "%s in %s" % [room.furniture[i].for, room.id]
				assert_true(room.rect.grow(0.01).encloses(rect), called)
				for other: Rect2 in room.free + room.taken + room.furniture.slice(0, i).map(func(one: Dictionary) -> Rect2: return one.rect):
					assert_false(rect.grow(-0.02).intersects(other), "%s stands free" % called)
	var large: HousePlan = HousePlan.of(LARGE, SEED)
	for id: String in ["old", "new", "above", "below"]:
		assert_true(large.room(id).furniture.any(func(one: Dictionary) -> bool: return one.for == "bed"), "%s has a place for a bed" % id)


# -- The walls and the roof ---------------------------------------------------------

func test_the_roof_is_closed_from_outside() -> void:
	for history: Array in [SMALL, LARGE]:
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
	for history: Array in [SMALL, LARGE]:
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
	for history: Array in [SMALL, LARGE]:
		var shape := _shape(history)
		var inside := []
		for there in shape.skin.surfaces["outside/thatch"].vertices:
			# On the plan again.
			var at := shape.skin.bender.back(there)
			for room in shape.plan.rooms:
				var flat := Vector2(at.x, at.z)
				if room.rect.grow(-0.05).has_point(flat) and at.y > room.y + 0.1 and at.y < shape.plan.ceiling(room, flat) - 0.05:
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
	assert_eq(shape.plan.view, "the pond")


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
