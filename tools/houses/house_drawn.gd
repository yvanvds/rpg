extends RefCounted
## Lays out a house that was drawn by hand (#504; docs/design/houses.md, "A house that was drawn"): one that grew so large that no rule finds its rooms a place. Its history still says which rooms there
## are, what each is for, who built it and when. "drawn" in its file says where they are, in metres, with the front at +z: its parts, each with a roof of its own, its rooms, and every door, window,
## hearth and stair. What the rest of the generator makes of a plan is the same.

const HousePlan := preload("res://tools/houses/house_plan.gd")

var plan: HousePlan
var drawn: Dictionary


static func lay(on: RefCounted) -> void:
	var drawer: RefCounted = load("res://tools/houses/house_drawn.gd").new()
	drawer.plan = on
	drawer.drawn = on.built.drawn
	drawer._lay()


func _lay() -> void:
	plan.is_drawn = true
	for lays: Callable in [_lay_parts, _lay_hearths, _lay_stairs, _lay_openings, _lay_porch]:
		lays.call()
		if not plan.problem.is_empty():
			return
	plan._lift_roofs()
	_furnish()
	plan._turn_doors()
	for one: Dictionary in drawn.get("turns", []):
		plan.turns.append({"is_x": one.has("x"), "way": 1.0 if one.get("to", "high") == "high" else -1.0, "at": float(one.get("x", one.get("z", 0.0))), "turns": tan(deg_to_rad(float(one.by)))})
	var lost := plan.unreachable()
	if not lost.is_empty():
		plan.problem = "there is no way to %s" % ", ".join(lost)


static func _rect(x: Array, z: Array) -> Rect2:
	return Rect2(x[0], z[0], x[1] - x[0], z[1] - z[0])


func _room(id: String) -> HousePlan.Room:
	var one := plan.room(id)
	if one == null:
		plan.problem = "%s is drawn, but the history has no such room" % id
	return one


## The parts of the house with their rooms: each room of the history in one of them.
func _lay_parts() -> void:
	var data := {}
	for step in plan._steps:
		for one: Dictionary in step.get("rooms", []):
			data[one.id] = one
	for part: Dictionary in drawn.parts:
		var block := plan._new_block(part.rooms[0], "drawn")
		block.rect = _rect(part.x, part.z)
		block.thick = part.get("thick", HousePlan.WALL)
		block.levels = PackedFloat32Array(part.get("levels", []))
		block.ridge = part.get("ridge", "x")
		block.pitch = part.get("pitch", block.pitch)
		block.plate = part.plate
		block.collar = part.get("collar", INF)
		block.eaves = part.get("eaves", NAN)
		block.hips = Vector2(part.get("hips", [0, 0])[0], part.get("hips", [0, 0])[1])
		block.goes_on = Vector2(part.get("goes_on", [0, 0])[0], part.get("goes_on", [0, 0])[1])
		block.is_attic = part.get("attic", false)
		if part.has("on"):
			block.host = plan.room(part.on).block
		block.roof_age = part.get("roof_age", NAN)
		plan.blocks.append(block)
		var highest := 0
		var lowest := 99
		for id: String in part.rooms:
			if not data.has(id):
				plan.problem = "%s is drawn, but the history has no such room, or it is drawn twice" % id
				return
			var drawn_room: Dictionary = drawn.rooms.get(id, {})
			var one := plan._add_room(data[id], block, _rect(drawn_room.get("x", part.x), drawn_room.get("z", part.z)))
			data.erase(id)
			one.y = drawn_room.get("y", block.level(one.floor_number))
			one.high = drawn_room.get("high", HousePlan.STOREY)
			one.is_flat = drawn_room.get("flat", part.get("flat", false))
			if drawn_room.has("middle"):
				one.middle = Vector2(drawn_room.middle[0], drawn_room.middle[1])
			highest = maxi(highest, one.floor_number)
			lowest = mini(lowest, maxi(one.floor_number, 0))
		block.floors = highest + 1
		block.low = lowest
	if not data.is_empty():
		plan.problem = "the history has %s, which isn't drawn" % ", ".join(data.keys())
		return


func _lay_hearths() -> void:
	for id: String in drawn.get("hearths", {}):
		var one := _room(id)
		if one == null:
			return
		var said: Dictionary = drawn.hearths[id]
		var side: String = said.side
		var deep: float = said.get("deep", HousePlan.BREAST.y)
		var edge := HousePlan._edge(one.rect, side)
		var rect := Rect2(said.from, minf(edge, edge - HousePlan.WAYS[side].y * deep), said.to - said.from, deep) if side in ["front", "back"] \
				else Rect2(minf(edge, edge - HousePlan.WAYS[side].x * deep), said.from, deep, said.to - said.from)
		if said.get("sham", false):
			# For who looks from the town: there is no hearth under it.
			var sham := HousePlan.Hearth.new()
			sham.room = one
			sham.side = side
			sham.rect = rect
			sham.style = plan.how(one.id, "chimney", "")
			sham.is_sham = true
			plan.hearths.append(sham)
		else:
			plan._add_hearth(one, side, rect)
			plan._with_hearth.erase(one.id)
	if not plan._with_hearth.is_empty():
		plan.problem = "there is no place for the hearth of %s" % ", ".join(plan._with_hearth)
		return
	plan._take_flues()


func _lay_stairs() -> void:
	for said: Dictionary in drawn.get("stairs", []):
		var stair := HousePlan.Stair.new()
		stair.from = _room(said.from)
		stair.to = _room(said.to)
		if stair.from == null or stair.to == null:
			return
		stair.kind = said.get("kind", "inside")
		stair.rect = _rect(said.x, said.z)
		stair.way = HousePlan.WAYS[said.up]
		stair.open = HousePlan.WAYS[said.open]
		stair.is_turned = said.get("turned", false)
		stair.high = stair.to.y - stair.from.y
		var run: float = (stair.steps() - 1) * stair.tread()
		if absf(stair.rect.size.dot(stair.way.abs()) - run) > 0.01:
			plan.problem = "the stair to %s has to be %.2f m long" % [stair.to.id, run]
			return
		stair.well = stair.rect if stair.kind == "inside" else stair.rect.merge(HousePlan._beyond(stair.rect, -stair.way, HousePlan.WELL_BEFORE))
		if said.has("well"):
			stair.well = _rect(said.well[0], said.well[1])
		stair.well = stair.well.intersection(stair.to.rect)
		stair.top = HousePlan._beyond(stair.rect, stair.way, HousePlan.TURN.y if stair.is_turned else 0.95)
		plan.stairs.append(stair)
		stair.from.taken.append(stair.rect)
		stair.from.free.append(HousePlan._beyond(stair.rect, -stair.way, 0.95))
		stair.to.taken.append(stair.well)
		stair.to.free.append(stair.top)
	plan._dress_stairs()


## Every door and window, in the order of the file.
func _lay_openings() -> void:
	for said: Dictionary in drawn.doors:
		var one := _room(said.of)
		var other := _room(said.to) if said.has("to") else null
		if one == null or said.has("to") and other == null:
			return
		var side: String = said.side
		var thick := one.block.thick
		if other != null:
			thick = absf(HousePlan._edge(one.rect, side) - HousePlan._edge(other.rect, HousePlan.OPPOSITE[side]))
			if thick > 2.0:
				plan.problem = "%s is %.1f m from %s" % [one.id, thick, other.id]
				return
		# It opens to where one doesn't have to step up into it.
		var into := _room(said.into) if said.has("into") else one if other == null or one.y > other.y else other
		var size := Vector2(said.get("wide", HousePlan.DOOR.x), said.get("high", HousePlan.DOOR.y))
		var door := plan._add_opening("door", one, other, side, said.at, size, thick) if into == other or other == null \
				else plan._add_opening("door", other, one, HousePlan.OPPOSITE[side], said.at, size, thick)
		door.y = maxf(one.y, other.y) if other != null else one.y
		door.wide = size.x
		door.high = size.y
		door.look = said.get("look", "")
		door.paint = said.get("paint", "")
		if said.has("hinge"):
			door.hinge_high = said.hinge == "high"
		if other == null and said.get("front", false):
			plan.front_door = door
	if plan.front_door == null:
		plan.problem = "no door is the front door"
		return
	for id: String in drawn.windows:
		var one := _room(id)
		if one == null:
			return
		for said: Array in drawn.windows[id]:
			# Its side, its middle, how wide and high it is, and its sill.
			var size: Vector2 = HousePlan.WINDOWS[one.use][0] * one.hand.window
			if said.size() > 2:
				size = Vector2(said[2], said[3])
			var window := plan._add_opening("window", one, null, said[0], said[1], size, one.block.thick)
			window.y = one.y + (float(said[4]) if said.size() > 4 else HousePlan.SILLS[clampi(one.floor_number, 0, 1)])


func _lay_porch() -> void:
	if not drawn.has("porch"):
		return
	var step := plan._steps.find_custom(func(one: Dictionary) -> bool: return one.kind == "porch")
	var porch := HousePlan.Porch.new()
	porch.rect = _rect(drawn.porch.x, drawn.porch.z)
	porch.is_grand = true
	porch.door = plan.front_door
	porch.hand = plan.hands[step]
	porch.view = plan._steps[step].get("view", "")
	plan.porches.append(porch)


## A place for what each room is for; "furniture" of a room, [what, how wide, how deep, whether in its middle], for one that is for something else than its use says.
func _furnish() -> void:
	plan._place_furniture()
	for id: String in drawn.rooms:
		if not drawn.rooms[id].has("furniture"):
			continue
		var one := _room(id)
		if one == null:
			return
		one.furniture.clear()
		for thing: Array in drawn.rooms[id].furniture:
			var size := Vector2(thing[1], thing[2])
			var place := plan._middle_place(one, size) if thing.size() > 3 and thing[3] else plan._wall_place(one, size)
			if not place.has_area():
				plan.problem = "there is no place for the %s in %s" % [thing[0], id]
				return
			one.furniture.append({"for": thing[0], "rect": place})
