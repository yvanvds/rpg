extends RefCounted
## The walls, floors, stairs, timbers and roofs of a house round its HousePlan (#492, #494; docs/design/houses.md): two meshes, one for what is lit by the sky and one for the rooms, a pane for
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
const HouseHearths := preload("res://tools/houses/house_hearths.gd")
const HouseStairs := preload("res://tools/houses/house_stairs.gd")
const HouseExtras := preload("res://tools/houses/house_extras.gd")
const HouseShore := preload("res://tools/houses/house_shore.gd")
const HouseFine := preload("res://tools/houses/house_fine.gd")
const HouseBrook := preload("res://tools/houses/house_brook.gd")
const UP := Vector3.UP
## The timbers of the walls stand out so far.
const PROUD := 0.045
## Boards that lie over each other come out so far; and so far the post in a corner stands out of a wall of those.
const LAPS := 0.05
const POST_PROUD := 0.07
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
## How wide the beams round the well of a stair are.
const TRIMMER := 0.12
const PORCH_PLATE := 2.75
const PORCH_PITCH := 0.95
## The part of a chimney over the roof: how wide and deep it is, and how far over the ridge it goes.
const STACK := Vector2(1.25, 0.95)
const STACK_OVER := 0.95
## The kinds of chimneys, by how a house's file calls them: how large against STACK, how much farther over the roof it goes, and how much it leans. Those that are "round" have a radius.
const STACKS := {
	"": {"size": Vector2.ONE}, "fat": {"size": Vector2(1.5, 1.45), "over": 0.15}, "wide": {"size": Vector2(1.55, 1.0)}, "tall": {"size": Vector2(0.8, 0.95), "over": 0.9}, "narrow": {"size": Vector2(0.6, 0.72), "over": 0.6, "leans": 0.0},
	"leaning": {"size": Vector2(0.85, 0.95), "over": 0.35, "leans": 3.2}, "cowl": {"size": Vector2(0.85, 0.95), "over": 0.1, "leans": 0.3}, "round": {"round": 0.58, "over": 0.1, "leans": 0.5},
	"clay": {"round": 0.42, "over": -0.25, "leans": 1.6, "of": "clay"}, "stork": {"size": Vector2(0.9, 0.95), "over": 0.15, "leans": 0.6}, "teacup": {"round": 0.13, "over": -0.45, "leans": 2.0, "of": "clay"},
	"barrel": {"round": 0.27, "over": 0.1, "leans": 0.9, "of": "clay"}, "turf": {"round": 0.44, "over": -0.3, "leans": 1.3, "of": "turf"}, "pot": {"round": 0.21, "over": -0.85, "leans": 0.5, "of": "clay"},
	"short": {"size": Vector2(1.1, 1.0), "over": -0.5, "leans": 0.6}, "very_tall": {"size": Vector2(0.85, 0.95), "over": 2.6, "leans": 0.35},
	# Limed by somebody who stood on the roof, as high as he could reach.
	"white": {"size": Vector2(0.95, 0.95), "over": 0.25, "leans": 0.9, "limed": 1.1},
	# A pipe through the wall, and a hearth whose smoke goes up the chimney of the one behind it.
	"pipe": {}, "shared": {},
}

## How far before an older outer wall the plaster of a newer room is: what is on that wall comes out so far.
const BEFORE_OLD := 0.055
## So far behind its plaster ends what of an outer wall would come through it (#551), and what comes nearer than NEARLY counts as that: the plaster isn't flat.
const BEHIND := 0.02
const NEARLY := 0.012

var plan: HousePlan
var skin: HouseSkin
var roofs: Array[HouseRoof] = []
## Of each door: [{"opening", "at": Transform3D of its hinge, "skin": HouseSkin with its leaf, "turns": radians, "is_outside", "middle": Vector3}]. Where the walls bow, "bows" is how far the leaf is from
## upright over its foot, at equal heights from there to its top, at each of its two edges, that at its hinge first (#540); else it is empty.
var doors: Array[Dictionary] = []
## Where a fire burns on the floor of its hearth, and the way it looks.
var fires: Array[Transform3D] = []
## How strong each is, by the size of its room: 1 for a large one.
var strengths := PackedFloat32Array()
## Of each candle, where it stands.
var candles: Array[Vector3] = []
## What turns with the wind: [{"at": Vector3, "skin": HouseSkin}]. And what is written on the house: [{"text", "at": Transform3D, "high": metres, "room": how wide
## and high what it is on is there, and "hand" ([HandWords]), or nothing for what was printed}].
var vanes: Array[Dictionary] = []
var signs: Array[Dictionary] = []
## Where the smoke comes out.
var smokes := PackedVector3Array()
## Of each chimney from where its breast ends: [{"hearth", "rings": where its middle is, from low to high, "sizes": how wide it is at each of those, "is_round",
## "from", "to": how much there was before and after it was built ([method _made])}], as it is on the plan.
var flues: Array[Dictionary] = []
## The corners of the triangles that are solid of the rail round the hole of each ladder that one climbs: it has a body of its own (HouseStairs.build).
var ladder_rails: Dictionary[HousePlan.Stair, PackedVector3Array] = {}
## The triangles that are solid but don't keep the light out: the windows.
var panes := PackedVector3Array()

var _roof_of: Dictionary[HousePlan.Block, HouseRoof] = {}
var _corners_done := {}
## Where bees go in and out.
var bees: Array[Transform3D] = []
## Of a house dug into a bank (#579): "around", the Rect2 that the bank is in, "leaves_out" (x, z) where it isn't, and "high" (x, z) how high it is. Nothing of another.
var bank := {}
## How many small doors stand in its walls for what lives there (HouseExtras._build_hutches()).
var hutches := 0
var _fine: HouseFine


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


## Builds the house of the plan [param of]. When something in it was moved, [param was] is the plan from before that: every stone and timber that has nothing to do with it stays as it was (#549).
func _init(of: HousePlan, seed_number := 0, crooked := 1.0, was: HousePlan = null) -> void:
	plan = of
	skin = HouseSkin.new(seed_number)
	_fine = HouseFine.new(self)
	if was != null:
		skin.as_before = get_script().new(was, seed_number, crooked).skin.thrown
	skin.bender = HouseBend.new(plan, seed_number, crooked)
	for block in plan.blocks:
		if block.is_bare:
			continue
		if block.parent == null or not block.joins:
			var roof: HouseRoof = HouseRoof.over(plan, block, seed_number)
			roofs.append(roof)
			_roof_of[block] = roof
	for block in plan.blocks:
		if block.joins:
			_roof_of[block] = _roof_of[block.parent]
	if plan.is_drawn:
		_end_roofs_in_others()
	for roof in roofs:
		var made := _made()
		roof.build(skin)
		for block in plan.blocks:
			if _roof_of.get(block) == roof:
				_keep_out_of_rooms(block, made, true)
	for room in plan.rooms:
		if not room.is_bare:
			_build_room(room)
	var builds_stairs := HouseStairs.new(self)
	for stair in plan.stairs:
		skin.begin("stair to %s" % stair.to.id)
		if _fine.is_fine(stair.from):
			skin.instead = {"inside/timber": HouseFine.WHITE, "inside/paint": HouseFine.WHITE}
		builds_stairs.build(stair)
		skin.instead = {}
	var builds_hearths := HouseHearths.new(self)
	for hearth in plan.hearths:
		skin.begin("hearth of %s" % hearth.room.id)
		if not hearth.is_sham:
			skin.instead = _fine.washes(hearth.room)
			if _fine.is_fine(hearth.room):
				skin.instead["inside/flags"] = "inside/marble"
			builds_hearths.build(hearth)
			skin.instead = {}
		if hearth.style == "pipe":
			HouseBrook.new(self).build_pipe(hearth)
		elif hearth.has_stack:
			var made := _made()
			_build_stack(hearth)
			flues[-1].from = made
			flues[-1].to = _made()
			_keep_over_ceiling(flues[-1])
			# The dice fall for the rest of the house as if these were not there.
			var dice := skin.rng.state
			for room in plan.rooms:
				for breast in room.breasts:
					if room.block == hearth.room.block and breast.intersects(hearth.rect.grow(0.3)) and not hearth.is_sham:
						skin.hand = room.hand
						_build_breast(hearth, room, breast)
			skin.rng.state = dice
	for block in plan.blocks:
		for side: String in HousePlan.WAYS if not block.is_bare else {}:
			skin.begin("outside %d, %s" % [plan.blocks.find(block), side])
			var made := _made()
			_fine.block_here = block
			_build_outside(block, side)
			_fine.finish_outside(block, side)
			_keep_out_of_rooms(block, made)
	for i in plan.openings.size():
		skin.begin("opening %d" % i)
		_build_opening(plan.openings[i])
	skin.begin("the rest")
	for porch in plan.porches:
		var is_painted: bool = plan.how("house", "porch_paint", "") == "hall"
		if is_painted:
			skin.instead = {"outside/timber": "outside/grey"}
		_build_porch(porch)
		skin.instead = {}
	if not _has_porch(plan.front_door):
		_build_step(plan.front_door)
	for opening in plan.openings:
		if opening.kind == "door" and opening.is_outside() and opening != plan.front_door and opening.y < HousePlan.PLINTH + 0.1 and not _has_porch(opening):
			_build_step(opening)
	HouseExtras.new(self).build()
	HouseShore.new(self).build()
	HouseBrook.new(self).build()
	# Last, so that the dice fall for the rest of the house as if it were not there.
	for block in plan.blocks:
		_close_over_older(block)


## Of a house that was drawn, where each part has a roof of its own: none is built where that of another part is higher, over the ground of that.
func _end_roofs_in_others() -> void:
	for block: HousePlan.Block in _roof_of:
		for other: HousePlan.Block in _roof_of:
			if block.host == null and other.host == null and _roof_of[other] != _roof_of[block]:
				_roof_of[block].beside.append([other.outer(), _roof_of[other]])
	for roof in roofs:
		roof.end_in_others()


func _has_porch(door: HousePlan.Opening) -> bool:
	return plan.porches.any(func(porch: HousePlan.Porch) -> bool: return porch.door == door)


## The skins of all doors, with both leaves of a wide one, and whether each is in an outer wall: [[HouseSkin, bool]].
func leaves() -> Array[Array]:
	var all: Array[Array] = []
	for door in doors:
		all.append([door.skin, door.is_outside])
		if door.has("other"):
			all.append([door.other.skin, door.is_outside])
	return all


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
		for i in 2:
			if block.hips[i] > 0.0:
				var end := (block.rect.position if i == 0 else block.rect.end)[0 if block.is_along_x() else 1]
				(xs if block.is_along_x() else zs).append(end + (from if i == 0 else -from) * (1.0 if block.hips[i] == 1.0 else 0.5))
		if block.ridge == "x":
			zs.append_array([block.rect.position.y + from, block.rect.end.y - from])
		else:
			xs.append_array([block.rect.position.x + from, block.rect.end.x - from])
	for opening in plan.openings_of(room):
		if opening.look == "dormer":
			for way: float in [-1.0, 1.0]:
				for more: float in [0.0, 0.025]:
					(xs if opening.along == "x" else zs).append(opening.middle + way * (opening.wide / 2.0 + more))
	return [xs, zs]


## The well of the stair that arrives in [param room], or nothing.
func _well(room: HousePlan.Room) -> Rect2:
	for stair in plan.stairs:
		if room == stair.to:
			return stair.well
	return Rect2()


## What is open in the ceiling of [param room], for the stair that goes up from it.
func _hole_over(room: HousePlan.Room) -> Rect2:
	for stair in plan.stairs:
		if room == stair.from:
			return stair.well
	return Rect2()


## Whether [param rect], which is taken in a room, is a stair.
func _is_stair(rect: Rect2) -> bool:
	return plan.stairs.any(func(stair: HousePlan.Stair) -> bool: return rect in [stair.rect, stair.well])


func _build_room(room: HousePlan.Room) -> void:
	if _fine.is_fine(room):
		_fine.build_room(room)
		return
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
		var off: Vector3 = how[2] * _before_old(room, side)
		skin.begin("%s, %s" % [room.id, side])
		var top := func(s: float) -> float:
			return over.call(_flat(how[0] + how[1] * s)) + 0.04 if is_top else room.y + room.high
		var frame := _frame_inside(room, side, how, holes, func(s: float) -> float: return over.call(_flat(how[0] + how[1] * s)))
		var marks := frame.marks()
		if room.floor_number < 0:
			# Just under the ceiling: what lights the end of the wall, between that and the floor above, doesn't shine down here.
			marks[1].append(room.y + room.high - HousePlan.BOARDS - 0.02)
		skin.wall("inside/" + room.hand.inner, how[0] + off, how[1], how[2], how[3], room.y, top, holes, (folds[0] if side in ["front", "back"] else folds[1]) + marks[0], 0.5, HouseSkin.ALL, 0.0,
				_plaster(frame, how[3], room.y, 0.45), marks[1])
		_put_up(frame, "inside/timber", how[0] + off, how[1], how[2], 0.03)
	skin.begin("%s, floor" % room.id)
	var well := _well(room)
	var hole_over := _hole_over(room)
	var has_hole := well.has_area()
	var leaves_out := (func(at: Vector2) -> bool: return well.has_point(at)) if has_hole else Callable()
	var leaves_over := (func(at: Vector2) -> bool: return hole_over.has_point(at)) if hole_over.has_area() else Callable()
	var well_xs := []
	var well_zs := []
	for one: Rect2 in [well, hole_over]:
		if one.has_area():
			well_xs.append_array([one.position.x, one.end.x])
			well_zs.append_array([one.position.y, one.end.y])
	var xs := HouseSkin.lines(rect.position.x, rect.end.x, 0.5, well_xs)
	var zs := HouseSkin.lines(rect.position.y, rect.end.y, 0.5, well_zs)
	var is_trodden: bool = plan.how(room.id, "floor", "") == "clay"
	# What is between and under the pieces of the floor is a little lower than what one walks on.
	var is_stone := room.floor_number < 0 or room.floor_number == 0 and (room.use in ["work", "animals", "store", "shop"] or room == plan.rooms[0])
	skin.sheet("inside/boards", xs, zs, func(_at: Vector2) -> float: return room.y, true, leaves_out, HouseSkin.SOLID)
	skin.sheet("inside/clay" if is_trodden else "inside/flags" if is_stone else "inside/boards", xs, zs, func(_at: Vector2) -> float: return room.y - 0.022, true, leaves_out, HouseSkin.SHADES)
	if is_trodden:
		_tread_floor(room, leaves_out)
	# Black, between boards.
	else:
		skin.sheet("inside/mortar" if is_stone else "inside/iron", xs, zs, func(_at: Vector2) -> float: return room.y - (0.012 if is_stone else 0.017), true, leaves_out, HouseSkin.SEEN)
	if is_stone and not is_trodden:
		var laid := HouseStones.lay(Vector2(rect.position.x, rect.end.x), rect.position.y, func(_s: float) -> float: return rect.end.y, [], FLAG, JOINT, skin.rng)
		for stone in laid:
			# They end at the beams round the well. One that is all over it is made as well and thrown away, so that the dice fall for the rest of the house as they do without a well.
			var left := HouseStones.beside(stone, well.grow(TRIMMER)) if has_hole else stone
			var lies := HouseStones.area(left) > FLAG.x * FLAG.y * 0.03
			skin.stones("inside/flags" if lies else "over_the_well/flags", [left if lies else stone], func(at: Vector2) -> Vector3: return Vector3(at.x, room.y - 0.012, at.y), UP, Vector3.RIGHT, 0.013, true)
		skin.surfaces.erase("over_the_well/flags")
	elif not is_trodden:
		skin.boards("inside/boards", rect, room.y, well if has_hole else Rect2(), room.floor_number > 0)
	skin.begin("%s, ceiling" % room.id)
	if is_top:
		var fine_x := HouseSkin.lines(rect.position.x, rect.end.x, 0.4, folds[0] + well_xs)
		var fine_z := HouseSkin.lines(rect.position.y, rect.end.y, 0.4, folds[1] + well_zs)
		skin.sheet("inside/limewash" if room.hand.roof not in ["reed", "hull", "leather"] else "inside/red" if room.hand.roof == "leather" else "inside/reed" if room.hand.roof == "reed" else "inside/boards", fine_x, fine_z, over, false, leaves_over, HouseSkin.SEEN | HouseSkin.SHADES)
		# What is solid is a little lower: the camera stays under the rafters.
		skin.sheet("inside/limewash", fine_x, fine_z, func(at: Vector2) -> float: return over.call(at) - 0.12, false, leaves_over, HouseSkin.SOLID)
		_add_rafters(room, hole_over)
		if hole_over.has_area():
			_line_well(room, hole_over)
	else:
		var high := room.y + room.high - HousePlan.BOARDS
		skin.sheet("inside/boards", xs, zs, func(_at: Vector2) -> float: return high, false, leaves_over, HouseSkin.SEEN | HouseSkin.SHADES)
		skin.sheet("inside/boards", xs, zs, func(_at: Vector2) -> float: return high - HousePlan.BEAM, false, leaves_over, HouseSkin.SOLID)
		_add_beams(room, hole_over)
	skin.begin("%s, posts" % room.id)
	_add_posts(room)


## A floor of clay, as hard as stone by now, with a hollow wherever somebody always went.
func _tread_floor(room: HousePlan.Room, leaves_out: Callable) -> void:
	const HOLLOW := 0.02
	var noise := FastNoiseLite.new()
	noise.seed = skin.rng.randi() & 0xFFFF
	noise.frequency = 0.35
	var rect := room.rect
	skin.sheet("inside/clay", HouseSkin.lines(rect.position.x, rect.end.x, 0.28), HouseSkin.lines(rect.position.y, rect.end.y, 0.28), func(at: Vector2) -> float:
		return room.y + 0.004 - HOLLOW * clampf(0.5 + noise.get_noise_2dv(at), 0.0, 1.0), true, leaves_out, HouseSkin.SEEN)

## How far the plaster of [param room] is before its wall at [param side]: there is the outside of the older wall that it stands against, with its plaster and its timbers.
static func _before_old(room: HousePlan.Room, side: String) -> float:
	return BEFORE_OLD if room.block.parent != null and side == HousePlan.OPPOSITE[room.block.side] else 0.0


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
		if taken in room.breasts:
			# It hides what is behind it.
			continue
		if absf(_flat(how[2]).dot(taken.get_center() - _flat(how[0]))) < absf(_flat(how[2]).dot(taken.size)) / 2.0 + 0.1 and not _is_stair(taken):
			stops.append(Vector2(taken.position.x, taken.end.x) if side in ["front", "back"] else Vector2(taken.position.y, taken.end.y))
	if room.hand.walls == "stone" or room.floor_number < 0:
		return frame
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
		var dice := skin.rng.state
		cut_timber(name, path, one.wide, one.deep, out, HouseSkin.SEEN, one.bow)
		if one.get("is_extra", false):
			# The dice fall for the rest of the house as if it were not there.
			skin.rng.state = dice


static func _is_on(opening: HousePlan.Opening, room: HousePlan.Room, side: String) -> bool:
	return (opening.along == "x") == (side in ["front", "back"]) and opening.rooms[1 if side in ["left", "back"] else 0] == room


## The beams under the floor above: across the room the short way, over a wall plate on each side.
func _add_beams(room: HousePlan.Room, well: Rect2) -> void:
	var rect := room.rect
	var high := room.y + room.high - HousePlan.BOARDS - HousePlan.BEAM / 2.0
	var count := maxi(2, roundi(rect.size.x / BEAMS))
	for i in range(1, count):
		skin.begin("%s, beam %d" % [room.id, i])
		var x := rect.position.x + rect.size.x * (i + _astray(0.13)) / count
		var spans := [Vector2(rect.position.y, rect.end.y)]
		if well.has_area() and x > well.position.x - 0.1 and x < well.end.x + 0.1:
			spans = [Vector2(rect.position.y, well.position.y), Vector2(well.end.y, rect.end.y)].filter(func(one: Vector2) -> bool: return one.y - one.x > 0.15)
		for one: Vector2 in spans:
			skin.timber("inside/timber", PackedVector3Array([Vector3(x, high, one.x), Vector3(x, high, one.y)]), skin.rng.randf_range(0.19, 0.27) * room.hand.wide, HousePlan.BEAM, Vector3.DOWN, 0.0, HouseSkin.SEEN, 1.5)
	skin.begin("%s, plates" % room.id)
	for z: float in [rect.position.y + 0.05, rect.end.y - 0.05]:
		if well.has_area() and z < well.end.y and z > well.position.y:
			for part: Vector2 in [Vector2(rect.position.x, well.position.x - 0.02), Vector2(well.end.x + 0.02, rect.end.x)]:
				if part.y - part.x > 0.2:
					skin.timber("inside/timber", PackedVector3Array([Vector3(part.x, high, z), Vector3(part.y, high, z)]), 0.14, HousePlan.BEAM * 0.8, Vector3.DOWN)
			continue
		skin.timber("inside/timber", PackedVector3Array([Vector3(rect.position.x, high, z), Vector3(rect.end.x, high, z)]), 0.14, HousePlan.BEAM * 0.8, Vector3.DOWN)
	if not well.has_area():
		return
	# Round the well: a trimmer on each side, as thick as the floor and its beams.
	var low := high - HousePlan.BEAM / 2.0
	var top := room.y + room.high
	var middle := (low + top) / 2.0
	var deep := top - low
	var newer: HouseHand = plan.stairs[plan.stairs.find_custom(func(stair: HousePlan.Stair) -> bool: return stair.from == room)].to.hand
	for side: String in ["back", "front", "left", "right"]:
		var how := _wall_of(well, side)
		var into: Vector3 = how[2]
		var a: Vector3 = how[0] + how[1] * how[3].x
		var b: Vector3 = how[0] + how[1] * how[3].y
		var there := how[1] as Vector3
		if absf(HousePlan._edge(well, side) - HousePlan._edge(rect, side)) < 0.05:
			# In the well one sees the wall of both floors: the beam on the old wall, and on that the one that the wall upstairs stands on.
			for beam: Array in [[low + 0.1, 0.3, 0.17, room.hand], [top + 0.04, 0.19, 0.14, newer]]:
				skin.hand = beam[3]
				skin.timber("inside/timber", PackedVector3Array([a - there * 0.05 + UP * beam[0] + into * 0.03, b + there * 0.05 + UP * beam[0] + into * 0.03]), beam[1], beam[2], into)
			skin.hand = room.hand
			continue
		var from := a - into * 0.06 + UP * middle
		var to := b - into * 0.06 + UP * middle
		if side in ["left", "right"] and absf(well.position.y - rect.position.y) < 0.05:
			to += there * 0.12
		skin.timber("inside/timber", PackedVector3Array([from, to]), deep, TRIMMER, into, 0.0, HouseSkin.SEEN, 0.3)
		from += into * 0.055
		to += into * 0.055
		skin.face("inside/timber", PackedVector3Array([from + UP * (low - middle), to + UP * (low - middle), to + UP * (top - middle), from + UP * (top - middle)]), into, there, from, HouseSkin.SOLID | HouseSkin.SHADES)


## The sides of a well between the slope of the ceiling of [param room] and the floor above that.
func _line_well(room: HousePlan.Room, well: Rect2) -> void:
	var top := room.y + room.high
	for side: String in HousePlan.WAYS:
		var how := _wall_of(well.grow(-0.01), side)
		var under := func(s: float) -> float: return plan.ceiling(room, _flat(how[0] + how[1] * s)) - 0.02
		var columns := HouseSkin.lines(how[3].x, how[3].y, 0.3)
		for i in columns.size() - 1:
			var a: Vector3 = how[0] + how[1] * columns[i]
			var b: Vector3 = how[0] + how[1] * columns[i + 1]
			skin.face("inside/boards", PackedVector3Array([a + UP * under.call(columns[i]), b + UP * under.call(columns[i + 1]), b + UP * top, a + UP * top]), how[2], how[1], a)
		var ends := PackedVector3Array([how[0] + how[1] * how[3].x + UP * (top - 0.07), how[0] + how[1] * how[3].y + UP * (top - 0.07)])
		skin.timber("inside/timber", ends, 0.16, 0.1, how[2], 0.0, HouseSkin.SEEN, 0.3)


## Rafters on the slopes over a room, with a collar between two that meet.
func _add_rafters(room: HousePlan.Room, hole: Rect2) -> void:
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
		for a in HouseSkin.lines(low, low + over_it, 5.0 if not block.is_hull else 0.45, _folds(room)[0 if is_z else 1]):
			path.append(place.call(s, a))
		for j in path.size() - 1:
			var way := (path[j + 1] - path[j]).normalized()
			var middle := (path[j] + path[j + 1]) / 2.0
			# Not across the fold where the old roof comes in.
			if absf(plan.ceiling(room, _flat(middle)) - 0.03 - middle.y) > 0.06:
				continue
			if hole.has_area() and Geometry2D.segment_intersects_segment(_flat(path[j]), _flat(path[j + 1]), hole.position, hole.end) != null or hole.has_point(_flat(middle)):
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
			cut_timber("inside/timber", ends, 0.18, 0.12, (Vector3.RIGHT if is_z else Vector3.BACK) * (1.0 if a == low else -1.0))


## A post in each corner, and a sill along the floor.
func _add_posts(room: HousePlan.Room) -> void:
	var rect := room.rect
	for corner: Vector2 in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		var high := plan.ceiling(room, corner.move_toward(rect.get_center(), 0.05))
		if _well(room).grow(0.1).has_point(corner) or _hole_over(room).grow(0.1).has_point(corner) or room.hand.walls == "stone" or room.floor_number < 0:
			continue
		if room.taken.any(func(taken: Rect2) -> bool: return taken.grow(0.05).has_point(corner)):
			continue
		skin.timber("inside/timber", PackedVector3Array([Vector3(corner.x, room.y, corner.y), Vector3(corner.x, high, corner.y)]), skin.rng.randf_range(0.2, 0.27), 0.22, Vector3.BACK if corner.y < rect.get_center().y else Vector3.FORWARD, 0.0, HouseSkin.SEEN, 0.5)
	for side: String in HousePlan.WAYS:
		skin.begin("%s, sill %s" % [room.id, side])
		var how := _wall_of(rect, side)
		var cuts: Array[Vector2] = []
		for opening in plan.openings_of(room):
			if opening.kind == "door" and _is_on(opening, room, side):
				cuts.append(Vector2(opening.middle - opening.wide / 2.0, opening.middle + opening.wide / 2.0))
		for stair in plan.stairs:
			var there := stair.rect if stair.from == room else stair.well if stair.to == room else Rect2()
			if there.has_area() and absf(HousePlan._edge(there, side) - HousePlan._edge(rect, side)) < 0.05:
				cuts.append(Vector2(there.position.x, there.end.x) if side in ["front", "back"] else Vector2(there.position.y, there.end.y))
		cuts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var s: float = how[3].x
		for cut in cuts + [Vector2(how[3].y, how[3].y)] as Array[Vector2]:
			if cut.x - s > 0.3:
				# It goes on under the floor, which is not quite level.
				var foot: Vector3 = how[0] + UP * (room.y + 0.05) + how[2] * 0.01
				skin.timber("inside/timber", PackedVector3Array([foot + how[1] * s, foot + how[1] * cut.x]), skin.rng.randf_range(0.17, 0.22), 0.09, how[2], 0.0, HouseSkin.SEEN, 0.25)
			s = cut.y


## One of the sticks under a rail: a branch, cut to size.
func _add_stick(name: String, foot: Vector3, high: float) -> void:
	var wide := skin.rng.randf_range(0.034, 0.05)
	skin.timber(name, PackedVector3Array([foot, foot + Vector3(_astray(0.015), high, _astray(0.008))]), wide, wide, Vector3.BACK, 0.0, HouseSkin.SEEN, 1.8)


## A railing on a floor from [param a] to [param b], with nothing to stand on beyond it, to [param well]. It is as HousePlan.RAILS has [param kind].
func build_railing(a: Vector3, b: Vector3, well: Vector3, name := "inside/timber", kind := "sticks") -> void:
	if kind != "sticks":
		HouseStairs.new(self).build_railing(a, b, well, kind)
		return
	var way := (b - a).normalized()
	var length := a.distance_to(b)
	var out := way.cross(UP)
	for at: Vector3 in [a, b]:
		skin.timber(name, PackedVector3Array([at, at + UP * (RAIL + 0.12)]), 0.11, 0.11, out)
	skin.timber(name, PackedVector3Array([a + UP * RAIL, b + UP * RAIL]), 0.07, 0.07, UP)
	var count := maxi(1, roundi(length / 0.15))
	for i in range(1, count):
		_add_stick(name, a + way * length * (i + _astray(0.12)) / count, RAIL)
	skin.box(name, (a + b) / 2.0 + UP * (RAIL / 2.0 - 0.1) + well * 0.035, Basis(way, UP, way.cross(UP)), Vector3(length + 0.1, RAIL + 0.25, 0.15), HouseSkin.SOLID)


# -- Hearths --------------------------------------------------------------------

## What is solid, and keeps the light out, of what is built of pieces.
func _block_of(middle: Vector3, along: Vector3, size: Vector3, name: String, is_what := HouseSkin.SOLID | HouseSkin.SHADES) -> void:
	skin.box(name, middle, Basis(along, UP, along.cross(UP)), size, is_what)


## The breast of the chimney of [param hearth] in [param room] over it, up to the ceiling there, as it is around the hearth: at [param rect].
func _build_breast(hearth: HousePlan.Hearth, room: HousePlan.Room, rect: Rect2) -> void:
	var how := _wall_of(rect, HousePlan.OPPOSITE[hearth.side])
	var out := -(how[2] as Vector3)
	var high := func(at: Vector3) -> float: return plan.ceiling(room, _flat(at)) + 0.03
	var deep := absf(_flat(out).dot(rect.size))
	var over_it := func(s: float) -> float: return high.call(how[0] + how[1] * s)
	var breast := HouseHearths.breast_of(hearth)
	var builds := HouseHearths.new(self)
	skin.instead = _fine.washes(room)
	builds.clad(breast, how[0], how[1], out, how[3], room.y, over_it, [], Callable(), _folds(room)[0 if hearth.side in ["back", "front"] else 1])
	for end: float in [how[3].x, how[3].y]:
		var over_side := func(s: float) -> float: return high.call(how[0] + how[1] * end - out * (deep - s))
		var looks: Vector3 = how[1] * (-1.0 if end == how[3].x else 1.0)
		builds.clad(breast, how[0] + how[1] * end - out * deep, out, looks, Vector2(0.0, deep), room.y, over_side)
	skin.instead = {}


## The chimney from the ceiling of the room up, through what is over it, and out of the roof: a little nearer to the ridge the higher it is, and not quite straight.
func _build_stack(hearth: HousePlan.Hearth) -> void:
	if plan.is_drawn and hearth.style.is_empty():
		_fine.build_stack(hearth)
		return
	var room := hearth.room
	var style: Dictionary = STACKS[hearth.style]
	var above: HousePlan.Room
	for one in plan.rooms:
		if one.floor_number == room.floor_number + 1 and one.block == room.block and one.rect.intersects(hearth.rect.grow(-0.1)):
			above = one
	var block := room.block
	var base := hearth.rect
	if above != null:
		for taken in above.taken:
			if hearth.rect.grow(0.05).encloses(taken) and not _is_stair(taken) and not taken in above.breasts:
				_build_breast(hearth, above, taken)
				# It goes on behind the low wall of a room under the roof.
				base = taken
				var gap: Vector2 = HousePlan.WAYS[hearth.side] * absf(HousePlan._edge(hearth.rect, hearth.side) - HousePlan._edge(taken, hearth.side))
				if gap.length() > 0.01:
					base = taken.merge(Rect2(taken.position + gap, taken.size))
	if above != null:
		# They had to build it on when the roof went up.
		skin.hand = above.hand
	var roof := _roof_of[block]
	var from := base.get_center()
	var is_x := block.is_along_x()
	var ridge := block.rect.get_center()
	var to_ridge := Vector2(0.0, signf(ridge.y - from.y)) if is_x else Vector2(signf(ridge.x - from.x), 0.0)
	var start := block.plate - 0.2
	var end := block.plate + block.pitch * (block.rect.size.y if is_x else block.rect.size.x) / 2.0 + HouseRoof.CLEAR + HouseRoof.THICK + STACK_OVER + float(style.get("over", 0.0)) + roof.more(ridge)
	var goes := 0.4
	if block.is_lean() or plan.blocks.any(func(other: HousePlan.Block) -> bool: return other.host == block and other.outer().grow(0.6).intersects(base)):
		# Beside a higher wall it goes straight up.
		to_ridge = -to_ridge if not block.is_lean() else Vector2.ZERO
		goes = 0.0
		if block.is_lean():
			end = maxf(roof.top(from) + 1.35, end)
	var way := HousePlan.WAYS[hearth.side] as Vector2
	for other in plan.blocks:
		# What stands on the roof has eaves too.
		if other.host == block and other.outer().grow(0.6).intersects(base):
			to_ridge = way
			goes = absf(HousePlan._edge(other.outer(), hearth.side) - from.dot(way.abs())) + plan.eaves_of(other) + 0.2
	var round_of: float = style.get("round", 0.0)
	var size: Vector2 = STACK * style.size if round_of == 0.0 else Vector2.ONE * 2.0 * round_of
	if hearth.side in ["left", "right"]:
		size = Vector2(size.y, size.x)
	# Inside it is no wider than the breast; over the roof it is, with a shoulder between.
	var shoulder := minf(plan.ceiling(above if above != null else room, base.get_center() + to_ridge * (absf(base.size.dot(to_ridge)) / 2.0)), block.collar) + 0.3
	if roof.stuff not in ["thatch", "reed"]:
		# A thinner roof would leave it bare.
		for x: float in [-0.5, 0.5]:
			for z: float in [-0.5, 0.5]:
				shoulder = minf(shoulder, roof.top(from + Vector2(x, z) * base.size) - 0.12)
	if above == null and HouseHearths.KINDS[hearth.kind].has("goes"):
		# A hood gets narrower: what is wider behind it begins over the ceiling.
		start = shoulder - 0.06
	shoulder = maxf(shoulder, start + (0.1 if start < shoulder - 0.1 else 0.05))
	var rings: Array[Vector3] = [Vector3(from.x, start, from.y), Vector3(from.x, shoulder, from.y)]
	var sizes: Array[Vector2] = [base.size - Vector2.ONE * 0.04, base.size - Vector2.ONE * 0.04]
	var steps := ceili((end - shoulder - 0.3) / 0.5)
	var aside := Vector2(to_ridge.y, to_ridge.x) * skin.rng.randf_range(0.14, 0.24)
	if style.has("leans"):
		aside = (Vector2.RIGHT if is_x else Vector2.DOWN) * (aside.length() if aside != Vector2.ZERO else 0.19) * float(style.leans) * (1.0 if hearth.rect.get_center().x < 0.0 else -1.0)
	for i in steps + 1:
		var t := float(i) / steps
		# It bends where they went up a floor round it.
		var at := from + to_ridge * (0.12 + goes * t) + aside * smoothstep(0.1, 0.6, t) + Vector2(skin.rng.randf_range(-0.02, 0.02), skin.rng.randf_range(-0.02, 0.02))
		rings.append(Vector3(at.x, lerpf(shoulder + 0.3, end, t), at.y))
		sizes.append(size * lerpf(1.08, 0.94, t))
	var over_front := -INF
	if above == null:
		# What of it is in the room stays within the breast, and within a hood.
		var into_room := -way
		var front := base.get_center() + into_room * absf(base.size.dot(way)) / 2.0
		over_front = plan.ceiling(room, front) + 0.03
		var within := base.grow(-0.03)
		if HouseHearths.KINDS[hearth.kind].has("goes"):
			within = Rect2(base.get_center() - base.size * 0.27, base.size * 0.54)
			within.position += way * absf(base.size.dot(way)) * 0.21
		for i in rings.size():
			if rings[i].y > over_front + 0.35:
				continue
			var there := Rect2(Vector2(rings[i].x, rings[i].z) - sizes[i] / 2.0, sizes[i]).intersection(within)
			if there.has_area():
				rings[i] = Vector3(there.get_center().x, rings[i].y, there.get_center().y)
				sizes[i] = there.size
	flues.append({"hearth": hearth, "rings": rings, "sizes": sizes, "is_round": round_of > 0.0})
	# Its stones, from where it comes out of the thatch.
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
	if round_of > 0.0:
		_build_round_stack(rings, sizes, tall, maxf(starts, over_front), end, round_of, style.get("of", "stone"))
		if hearth.style in ["barrel", "turf", "pot"]:
			smokes.append(skin.bend(HouseExtras.new(self).cap_chimney(hearth.style, rings[-1], round_of)))
			return
		smokes.append(skin.bend(rings[-1] + UP * 0.1))
		return
	for i in rings.size() - 1:
		_ring(rings[i], sizes[i], rings[i + 1], sizes[i + 1], from)
	for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var along := Vector3(absf(side.z), 0.0, absf(side.x))
		var wide := absf(_flat(along).dot(size))
		var from_y := maxf(starts, over_front) if _flat(side).is_equal_approx(-way) else starts
		var laid := HouseStones.lay(Vector2(-wide / 2.0 - 0.02, wide / 2.0 + 0.02), from_y, func(_s: float) -> float: return end - 0.08, [], STONE * Vector2(1.0, 1.1), JOINT, skin.rng)
		var on := func(at: Vector2) -> Vector3:
			var here: Array = tall.call(at.y)
			return (here[0] as Vector3) + side * absf(_flat(side).dot(here[1])) / 2.0 + along * at.x * absf(_flat(along).dot(here[1])) / wide
		if style.has("limed"):
			var is_limed := func(stone: PackedVector2Array) -> bool: return stone[0].y < starts + style.limed + 0.22 * sin(stone[0].x * 7.0 + side.x * 2.0 + side.z)
			skin.stones("outside/limewash", laid.filter(is_limed), on, side, along, STONE_OUT * 1.1)
			laid = laid.filter(func(stone: PackedVector2Array) -> bool: return not is_limed.call(stone))
		skin.stones("outside/stone", laid, on, side, along, STONE_OUT * 1.1)
	# Its head: a course that stands out, and a slab over the flue on four feet.
	var head := rings[-1]
	for x: float in [-1.0, 1.0]:
		skin.lump("outside/stone", head + Vector3(x * size.x * 0.25, -0.08 + _astray(0.012), 0.0), Basis(UP, _astray(0.04)), Vector3(size.x * 0.5 + 0.1, 0.17, size.y * 0.94 + 0.24), 0.05)
	_block_of(head - UP * 0.1, Vector3.RIGHT, Vector3(size.x * 0.94 + 0.2, 0.2, size.y * 0.94 + 0.2), "outside/mortar")
	if hearth.style == "cowl":
		skin.box("outside/mortar", head + UP * 0.008, Basis.IDENTITY, Vector3(size.x * 0.9, 0.012, size.y * 0.9), HouseSkin.SEEN, 0.6)
		HouseExtras.new(self).add_cowl(head)
		smokes.append(skin.bend(head + UP * 0.95))
		return
	if hearth.style == "stork":
		HouseExtras.new(self).add_stork_wheel(head, size)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			skin.lump("outside/stone", head + Vector3(x * (size.x * 0.38), 0.12, z * (size.y * 0.36)), Basis(UP, _astray(0.3)), Vector3(0.24, 0.26, 0.22), 0.07, 0.012, HouseSkin.SEEN, 0.35)
	skin.lump("outside/stone", head + UP * 0.29, Basis(Vector3.BACK, 0.05) * Basis(UP, 0.06), Vector3(size.x * 0.94 + 0.2, 0.12, size.y * 0.94 + 0.2), 0.05, 0.014, HouseSkin.SEEN)
	skin.box("outside/mortar", head + UP * 0.008, Basis.IDENTITY, Vector3(size.x * 0.7, 0.012, size.y * 0.7), HouseSkin.SEEN, 1.0)
	smokes.append(skin.bend(head + UP * 0.2))


## A round chimney, of stones or of clay over sticks, open at its top.
func _build_round_stack(rings: Array[Vector3], sizes: Array[Vector2], tall: Callable, starts: float, end: float, radius: float, of: String) -> void:
	const SIDES := 14
	var place := func(turn: float, y: float, more := 0.0) -> Vector3:
		var here: Array = tall.call(y)
		return (here[0] as Vector3) + Vector3(cos(turn), 0.0, sin(turn)) * (minf((here[1] as Vector2).x, 2.2 * radius) / 2.0 + more)
	for i in range(2, rings.size() - 1):
		for k in SIDES:
			var a := TAU * k / SIDES
			var b := TAU * (k + 1) / SIDES
			var normals := PackedVector3Array([Vector3(cos(a), 0, sin(a)), Vector3(cos(b), 0, sin(b)), Vector3(cos(b), 0, sin(b)), Vector3(cos(a), 0, sin(a))])
			skin.face("outside/mortar", PackedVector3Array([place.call(a, rings[i].y), place.call(b, rings[i].y), place.call(b, rings[i + 1].y), place.call(a, rings[i + 1].y)]), Vector3(cos((a + b) / 2.0), 0, sin((a + b) / 2.0)), UP, Vector3.ZERO, HouseSkin.ALL,
					0.0, normals)
	for i in 2:
		_ring(rings[i], sizes[i], rings[i + 1], sizes[i + 1], _flat(rings[0]))
	if of == "turf":
		_stack_sods(tall, starts, end, radius)
		return
	if of == "clay":
		# The sticks show where the rain took the clay.
		var y := starts + 0.15
		while y < end - 0.08 and radius > 0.2:
			var here: Array = tall.call(y)
			skin.lathe("outside/timber", here[0], [Vector2(radius * 0.98, -0.03), Vector2(radius + 0.045, -0.02), Vector2(radius + 0.05, 0.015), Vector2(radius * 0.98, 0.03)], SIDES)
			y += skin.rng.randf_range(0.2, 0.4)
	else:
		for stone in HouseStones.lay(Vector2(0.0, TAU * radius), starts, func(_s: float) -> float: return end - 0.05, [], STONE, JOINT, skin.rng):
			var turn := 0.0
			for point in stone:
				turn += point.x / radius / stone.size()
			var one: Array[PackedVector2Array] = [stone]
			skin.stones("outside/stone", one, func(at: Vector2) -> Vector3: return place.call(at.x / radius, at.y), Vector3(cos(turn), 0, sin(turn)), Vector3(-sin(turn), 0, cos(turn)), STONE_OUT)
	var lip := maxf(radius * 0.16, 0.03)
	var head := rings[-1]
	var name := "outside/mortar" if of == "clay" else "outside/stone"
	skin.lathe(name, head, [Vector2(radius * 0.92, -0.16), Vector2(radius + lip, -0.13), Vector2(radius + lip * 1.2, -0.02), Vector2(radius + lip * 0.6, 0.05), Vector2(radius * 0.72, 0.05), Vector2(radius * 0.68, -0.1)], SIDES)
	skin.lathe("outside/mortar", head - UP * 0.1, [Vector2(radius * 0.7, 0.0), Vector2(0.0, 0.01)], SIDES, UP, 1.0)


## A chimney of sods, each laid over where two of those under it meet, and none as thick as the next (#571).
func _stack_sods(tall: Callable, starts: float, end: float, radius: float) -> void:
	const EACH := 6
	var y := starts
	var turn := 0.0
	while y < end - 0.02:
		var thick := skin.rng.randf_range(0.13, 0.2)
		var here: Array = tall.call(y)
		for i in EACH:
			var a := turn + TAU * (i + _astray(0.1)) / EACH
			var out := Vector3(cos(a), 0.0, sin(a))
			skin.lump("outside/turf", (here[0] as Vector3) + out * radius * 0.62 + UP * (thick / 2.0 + _astray(0.012)), Basis(UP, -a) * Basis(Vector3.BACK, -0.07 + _astray(0.06)),
					Vector3(radius * (0.84 + _astray(0.1)), thick + 0.02, TAU * radius / EACH * 1.12), 0.06, 0.02)
		y += thick
		turn += PI / EACH + _astray(0.16)


func _ring(a: Vector3, wide: Vector2, b: Vector3, wider: Vector2, from: Vector2) -> void:
	for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var along := Vector3(absf(side.z), 0.0, absf(side.x))
		var out := absf(_flat(side).dot(wide)) / 2.0
		var out_b := absf(_flat(side).dot(wider)) / 2.0
		var long := absf(_flat(along).dot(wide)) / 2.0
		var long_b := absf(_flat(along).dot(wider)) / 2.0
		skin.face("outside/mortar", PackedVector3Array([a + side * out - along * long, a + side * out + along * long, b + side * out_b + along * long_b, b + side * out_b - along * long_b]),
				side, along, Vector3(from.x, 0.0, from.y))


## Lifts what was built of [param flue] in the rooms that it goes through over the ceiling of the highest of them, straight up: there the breast stands for it, and where the house leans its stones would come
## through that, or through the thatch beside it (#557).
func _keep_over_ceiling(flue: Dictionary) -> void:
	# A roof is thicker than this, also one of slates.
	const OVER := 0.06
	var hearth: HousePlan.Hearth = flue.hearth
	var highest := hearth.room
	for room in plan.rooms:
		if room.block == hearth.room.block and not room.is_bare and room.floor_number > highest.floor_number and \
				room.taken.any(func(taken: Rect2) -> bool: return taken.intersects(hearth.rect.grow(0.05)) and not _is_stair(taken)):
			highest = room
	var lift := func(corners: PackedVector3Array, from: int) -> PackedVector3Array:
		for i in range(from, corners.size()):
			var at := skin.bender.back(corners[i])
			var least := plan.ceiling(highest, _flat(at)) + OVER
			if at.y < least:
				corners[i] = skin.bend(Vector3(at.x, least, at.z))
		return corners
	for name in skin.surfaces:
		if name.begins_with("outside/"):
			skin.surfaces[name].vertices = lift.call(skin.surfaces[name].vertices, flue.from.get(name, 0))
	skin.solid = lift.call(skin.solid, flue.from.solid)
	skin.shade = lift.call(skin.shade, flue.from.shade)


# -- Outside --------------------------------------------------------------------

## The parts of the outer wall of [param block] at [param side] that another part of the house doesn't stand before.
static func open_parts(plan: HousePlan, block: HousePlan.Block, side: String, floor_number: int) -> Array[Vector2]:
	var how := _wall_of(block.outer(), side)
	var whole: Vector2 = how[3]
	if plan.is_drawn:
		return _drawn_parts(plan, block, side, whole)
	if block.parent != null and not block.flush and (block.side in ["front", "back"]) == (side in ["left", "right"]) and not HousePlan.stands_out(block, side):
		# It ends in the older wall, as its roof does; one that stands out past that goes on to its own corner.
		var old := block.parent.rect.grow(HousePlan.WALL * 0.7)
		var span := Vector2(old.position.y, old.end.y) if side in ["left", "right"] else Vector2(old.position.x, old.end.x)
		whole = Vector2(maxf(whole.x, span.y), whole.y) if block.side in ["front", "right"] else Vector2(whole.x, minf(whole.y, span.x))
	for other in plan.blocks:
		if other.parent == block and other.flush and (other.side in ["front", "back"]) == (side in ["left", "right"]):
			# And it goes no farther than the outside of a wing that is as high; but to its own corner where the wing stands farther in.
			var there := other.outer()
			var ahead := HousePlan.WAYS[side]
			if maxf(there.position.dot(ahead), there.end.dot(ahead)) < maxf(block.outer().position.dot(ahead), block.outer().end.dot(ahead)) - 0.05:
				continue
			var span := Vector2(there.position.y, there.end.y) if side in ["left", "right"] else Vector2(there.position.x, there.end.x)
			whole = Vector2(whole.x, minf(whole.y, span.x)) if other.side in ["front", "right"] else Vector2(maxf(whole.x, span.y), whole.y)
	var parts: Array[Vector2] = [whole]
	for other in plan.blocks:
		if other == block or (other.parent == block and not other.flush) or other.low > floor_number:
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


## The same in a house that was drawn, in which no part was built against another: a wall is left out along each part that stands before it and covers all of it.
static func _drawn_parts(plan: HousePlan, block: HousePlan.Block, side: String, whole: Vector2) -> Array[Vector2]:
	var is_x := side in ["front", "back"]
	var at := HousePlan._edge(block.outer(), side)
	var inner := HousePlan._edge(block.rect, side)
	var is_gable := not block.is_lean() and (block.ridge == "x") != is_x and block.goes_on[0 if side in ["left", "back"] else 1] == 0.0
	var parts: Array[Vector2] = [whole]
	for other in plan.blocks:
		if other == block or other.host != null or other.low > block.low or block.host != null:
			continue
		var there := other.outer()
		var way: Vector2 = HousePlan.WAYS[side]
		var before := (Vector2(whole.x, at) if is_x else Vector2(at, whole.x)) + way * 0.02
		if before.dot(way) < minf(there.position.dot(way), there.end.dot(way)) or before.dot(way) > maxf(there.position.dot(way), there.end.dot(way)):
			continue
		var from := maxf(whole.x, there.position.x if is_x else there.position.y)
		var to := minf(whole.y, there.end.x if is_x else there.end.y)
		if to < from + 0.1:
			continue
		var covers := true
		for i in 9:
			var s := lerpf(from, to, i / 8.0)
			var high := block.slope(Vector2(s, inner) if is_x else Vector2(inner, s)) if is_gable else block.plate
			var over := (Vector2(s, at) if is_x else Vector2(at, s)).clamp(other.rect.position, other.rect.end)
			covers = covers and other.slope(over) + 0.05 > high
		if not covers:
			continue
		var left: Array[Vector2] = []
		for part in parts:
			if from > part.x + 0.05:
				left.append(Vector2(part.x, minf(part.y, from)))
			if to < part.y - 0.05:
				left.append(Vector2(maxf(part.x, to), part.y))
		parts = left
	return parts


## Where the outside of the house that [param plan] describes would be open: where a floor ends and no part has a wall there. "" if nowhere.
static func gap_in(plan: HousePlan) -> String:
	const EVERY := 0.05
	var walled := plan.blocks.filter(func(block: HousePlan.Block) -> bool: return not block.is_bare)
	for floor_number in walled.map(func(block: HousePlan.Block) -> int: return block.walled()).max():
		var here := walled.filter(func(block: HousePlan.Block) -> bool: return block.low <= floor_number and floor_number < block.walled())
		for side: String in HousePlan.WAYS:
			var way: Vector2 = HousePlan.WAYS[side]
			var is_x := side in ["front", "back"]
			# Of each wall that looks that way: how far out it is, and from where to where it goes.
			var there := []
			for block: HousePlan.Block in here:
				for part in open_parts(plan, block, side, block.low):
					there.append([HousePlan._edge(block.outer(), side), part])
			for block: HousePlan.Block in here:
				var at := HousePlan._edge(block.outer(), side)
				var span: Vector2 = _wall_of(block.outer(), side)[3]
				for i in int((span.y - span.x) / EVERY):
					var s := span.x + (i + 0.5) * EVERY
					var before := (Vector2(s, at) if is_x else Vector2(at, s)) + way * 0.02
					if here.any(func(other: HousePlan.Block) -> bool: return other.outer().has_point(before)):
						continue
					if not there.any(func(one: Array) -> bool: return absf(one[0] - at) < 0.06 and s > one[1].x - 0.01 and s < one[1].y + 0.01):
						return "the %s wall of %s is open at %.2f on floor %d" % [side, block.id, s, floor_number]
	return ""


## The timbers that cross a door or a window of this house, in words, "" if none does: each ends at the posts of the opening (#539). It goes by the plan, as all of the house bends in the same way.
func across_openings() -> String:
	# So thin is a rope, or a stick that holds up a shutter or a railing: not a timber of a wall.
	const STICK := 0.06
	var found := PackedStringArray()
	for opening in plan.openings:
		if opening.look == "cupboard":
			# Behind its door is the floor that was put in, with the posts of the rooms on that.
			continue
		for one in skin.timbers:
			if one.wide < STICK:
				continue
			var at := _crosses(opening, one.path, one.wide, one.deep, one.out, one.gaps)
			if at.is_finite():
				var rooms := opening.rooms.map(func(room: HousePlan.Room) -> String: return room.id if room != null else "outside")
				found.append("a timber crosses the %s from %s to %s, %.2f m over its foot" % [opening.kind, rooms[0], rooms[1], at.y - opening.y])
	return "; ".join(found)


## A place where a timber along [param path] is in the way in [param opening], or right before it; Vector3.INF if it is nowhere but in its [param gaps]. The posts and beams round an opening come a little
## over its edge, so only the middle of a timber counts along the wall; up it counts how wide the timber is.
static func _crosses(opening: HousePlan.Opening, path: PackedVector3Array, wide: float, deep: float, out: Vector3, gaps: Array[Vector2] = []) -> Vector3:
	const EDGE := 0.08
	const BEFORE := 0.16
	const EVERY := 0.05
	var along := Vector3.RIGHT if opening.along == "x" else Vector3.BACK
	var gone := 0.0
	for i in path.size() - 1:
		var way := path[i + 1] - path[i]
		var half := _half_of(way, wide, deep, out)
		var count := maxi(1, ceili(way.length() / EVERY))
		for j in count + 1:
			var at := path[i] + way * j / count
			if absf(at.dot(along) - opening.middle) < opening.wide / 2.0 - EDGE and at.y + half.y > opening.y + EDGE and at.y - half.y < opening.y + opening.high - EDGE \
					and absf((at - along * at.dot(along)).dot(Vector3.ONE - along - UP) - opening.at) < opening.thick / 2.0 + BEFORE + half.dot(Vector3.ONE - along - UP) \
					and not HouseSkin._is_in_gap(gaps, gone + way.length() * j / count):
				return at
		gone += way.length()
	return Vector3.INF


## How far a timber along [param way] comes from its middle on each axis, by how wide and deep it is.
static func _half_of(way: Vector3, wide: float, deep: float, out: Vector3) -> Vector3:
	var side := way.cross(out).normalized()
	return (side.abs() * wide + side.cross(way).normalized().abs() * deep) / 2.0


## Turns each door that would go through a wall, a hearth or a stair when it is open (#542) back until it is free, and says in words which can't be: "" if all can. It looks at all that is built, so it
## comes last. What is over TALL is not looked at: under a low roof a corner of the leaf may touch the slope. A door that only comes by something on its way is fine too.
func free_doors() -> String:
	const LEAST := 70
	const TALL := 2.0
	if doors.is_empty():
		return ""
	var faces := PackedVector3Array()
	for name in skin.surfaces:
		if not name.begins_with("glass/"):
			var surface: HouseSkin.Surface = skin.surfaces[name]
			for i in surface.indices:
				faces.append(surface.vertices[i])
	var all := TriangleMesh.new()
	all.create_from_faces(faces)
	var stuck := PackedStringArray()
	for door in doors:
		var opening: HousePlan.Opening = door.opening
		var turns := roundi(absf(rad_to_deg(door.turns)))
		var most := turns
		while turns >= LEAST and [door, door.get("other", door)].any(func(leaf: Dictionary) -> bool: return _goes_through(all, leaf, deg_to_rad(turns), minf(opening.high - 0.1, TALL))):
			turns -= 1
		if turns < LEAST:
			var rooms := opening.rooms.map(func(room: HousePlan.Room) -> String: return room.id if room != null else "outside")
			stuck.append("the door from %s to %s goes through something when it is open" % rooms)
		elif turns < most:
			for leaf: Dictionary in [door] + ([door.other] if door.has("other") else []):
				leaf.turns = deg_to_rad(turns) * signf(leaf.turns)
	return "; ".join(stuck)


## Whether [param leaf], opened as far as [param turns], goes through what is in [param all], up to [param high]: with its ledges, but not right at its hinge, which is in the frame.
static func _goes_through(all: TriangleMesh, leaf: Dictionary, turns: float, high: float) -> bool:
	const AT_HINGE := 0.3
	const ROWS := 24
	# Over the uneven stones of a floor.
	const LOW := 0.12
	# So many of the ROWS times four lines may touch something: the plaster of a wall isn't flat.
	const MAY := 8
	var hinge: Vector3 = leaf.at.origin
	var to_middle: Vector3 = leaf.foot - hinge
	var shut := (leaf.along as Vector3) * signf((leaf.along as Vector3).dot(to_middle))
	var way := shut * cos(turns) + (leaf.into as Vector3) * sin(turns)
	# To the side where its opening is.
	var aside := shut * sin(turns) - (leaf.into as Vector3) * cos(turns)
	var bows: Array[PackedVector3Array] = leaf.bows
	var turned := Basis(UP, turns * signf(leaf.turns))
	var count := 0
	for i in ROWS:
		var y := lerpf(LOW, high, (i + 0.5) / ROWS)
		var near := Vector3.ZERO
		var far := Vector3.ZERO
		if not bows.is_empty():
			# As its boards are bent, and it doesn't turn round the edge of its foot.
			var edge: Vector3 = leaf.edge - hinge
			near = turned * (edge + HouseBend.bowed(bows[0], y / leaf.high))
			far = turned * (edge + HouseBend.bowed(bows[1], y / leaf.high))
		for off: float in [-0.03, 0.0, 0.03, 0.06]:
			var from := hinge + UP * y + aside * off
			if not all.intersect_segment(from + near.lerp(far, AT_HINGE / leaf.wide) + way * AT_HINGE, from + far + way * (leaf.wide - 0.02)).is_empty():
				count += 1
	return count > MAY


## Where a chimney hangs through the ceiling of a room, in words, "" if none does (#541): in each room that it goes through it is behind its breast, or as thick as that.
func loose_flues() -> String:
	# So far under the ceiling, and out of its breast, nobody sees it: there are rafters, and stones that come out.
	const MAY := 0.05
	const EVERY := 0.06
	var found := PackedStringArray()
	for flue in flues:
		var worst: Dictionary[HousePlan.Room, float] = {}
		for i in (flue.rings as Array).size() - 1:
			var a: Vector3 = flue.rings[i]
			var b: Vector3 = flue.rings[i + 1]
			var count := maxi(1, ceili((b.y - a.y) / EVERY))
			for j in count + 1:
				var middle := a.lerp(b, float(j) / count)
				var half: Vector2 = (flue.sizes[i] as Vector2).lerp(flue.sizes[i + 1], float(j) / count) / 2.0
				for k in 24:
					var turn := Vector2.from_angle(TAU * k / 24.0)
					var at := _flat(middle) + half * (turn if flue.is_round else turn / maxf(absf(turn.x), absf(turn.y)))
					for room in plan.rooms:
						if room.is_bare or middle.y < room.y or not room.rect.grow(-MAY).has_point(at) or room.taken.any(func(taken: Rect2) -> bool: return taken.grow(MAY).has_point(at) and not _is_stair(taken)):
							continue
						var under := plan.ceiling(room, at) - middle.y
						if under > MAY:
							worst[room] = maxf(worst.get(room, 0.0), under)
		for room in worst:
			found.append("the chimney of %s hangs %.2f m through the ceiling of %s" % [flue.hearth.room.id, worst[room], room.id])
	return "; ".join(found)


## A timber that ends at the posts of each door and window that it would cross, and goes on behind them.
func cut_timber(name: String, path: PackedVector3Array, wide: float, deep: float, out: Vector3, is_what := HouseSkin.SEEN, bow := 1.0) -> void:
	# So far it goes into those posts; and what would be left of it that is shorter than LEAST isn't there.
	const INTO := 0.03
	const LEAST := 0.2
	const EVERY := 0.01
	var gaps: Array[Vector2] = []
	var long := 0.0
	for i in path.size() - 1:
		long += path[i].distance_to(path[i + 1])
	for opening in plan.openings:
		if not _crosses(opening, path, wide, deep, out).is_finite():
			continue
		var along := Vector3.RIGHT if opening.along == "x" else Vector3.BACK
		var gap := Vector2(INF, -INF)
		var gone := 0.0
		for i in path.size() - 1:
			var way := path[i + 1] - path[i]
			var high := _half_of(way, wide, deep, out).y if absf(way.y) < absf(way.dot(along)) else 0.0
			var count := maxi(1, ceili(way.length() / EVERY))
			for j in count + 1:
				var at := path[i] + way * j / count
				if absf(at.dot(along) - opening.middle) < opening.wide / 2.0 + INTO and at.y > opening.y - INTO - high and at.y < opening.y + opening.high + INTO + high:
					gap = Vector2(minf(gap.x, gone + way.length() * j / count), maxf(gap.y, gone + way.length() * j / count))
			gone += way.length()
		gaps.append(Vector2(gap.x if gap.x > LEAST else -1.0, gap.y if gap.y < long - LEAST else long + 1.0))
	skin.timber(name, path, wide, deep, out, 0.0, is_what, bow, gaps)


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
		if other.parent != block or other.flush or other.side != side or other.low > 0 or other.is_bare:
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
		var off := absf(opening.at - (_flat(origin - out * block.thick / 2.0)).dot(_flat(out).abs()))
		# In a house that was drawn a door goes through the walls of both parts at once.
		return (opening.along == "x") == (side in ["front", "back"]) and off < (opening.thick / 2.0 if plan.is_drawn else 0.02))
	var holes: Array[Rect2] = []
	for opening: HousePlan.Opening in openings:
		holes.append(Rect2(opening.middle - opening.wide / 2.0, opening.y, opening.wide, opening.high))
	var through := openings
	openings = openings.filter(func(opening: HousePlan.Opening) -> bool: return opening.is_outside())
	var is_gable := not block.is_lean() and (block.ridge == "x") == (side in ["left", "right"])
	var middle: Array = [block.rect.get_center().dot(_flat(along))]
	for part in open_parts(plan, block, side, block.low):
		# Each floor, and each stretch of it, as whoever built that did it.
		for floor_number in range(block.low, block.walled()):
			for built: Array in plan.builders(block, side, floor_number, part):
				var hand := _clad_as(block, side, built[1])
				var span: Vector2 = built[0]
				skin.hand = hand
				var base := hand.base
				if floor_number == 0:
					var uneven := skin.rng.randf() * TAU
					_build_footing(origin, along, out, span, through if plan.is_drawn else openings, block, side, func(s: float) -> float: return base + 0.03 * sin(s * 1.7 + uneven) + 0.015 * sin(s * 4.1 + uneven))
				var is_top := floor_number == block.walled() - 1
				var low := (0.2 if not hand.piles and hand.walls != "coach" else 0.0) if floor_number == 0 else _seam(block, floor_number)
				if block.host != null and floor_number == block.low:
					low = minf(_foot_on_roof(block, origin, along, span), low)
				var high := top if is_top and not is_gable else func(_s: float) -> float: return block.plate if is_top else _seam(block, floor_number + 1)
				var frame := _frame_outside(block, side, origin, along, out, span, part, floor_number, top, openings, hand)
				var gone := holes
				if block.host != null and floor_number == block.low:
					gone = holes + _in_rooms_under(block, frame, origin, along, span, low)
				_fill(frame, origin, along, out, span, low, high, gone, middle, base if floor_number == 0 else low, 0.9 if floor_number == 0 else 0.25)
		if is_gable:
			# What is over the low walls came down again as it was when they lifted the roof.
			skin.hand = _clad_as(block, side, plan.builder(block))
			var frame := _frame_gable(block, part, top)
			_frame_round(frame, openings, block)
			for span in _beside_towers(block, side, part):
				_fill(frame, origin, along, out, span, block.plate, top, holes, middle, block.plate, 0.15)


## How many corners there are of each surface, and of what is solid and keeps the light out.
func _made() -> Dictionary[String, int]:
	var made: Dictionary[String, int] = {"solid": skin.solid.size(), "shade": skin.shade.size()}
	for name in skin.surfaces:
		made[name] = skin.surfaces[name].vertices.size()
	return made


## Presses what was built of the outside of [param block], or of its roof, since there was [param made] ([method _made]) behind the plaster of the rooms that stand against it: a post in its corner, the
## stones at its foot, its boards or the end of its thatch would come through that (#551).
func _keep_out_of_rooms(block: HousePlan.Block, made: Dictionary[String, int], is_roof := false) -> void:
	# So far into the room it is of that wall, or of the roof over it.
	var most_deep := 1.2 if is_roof else 0.3
	for room in plan.rooms:
		if room.block == block or room.is_bare or room.floor_number < 0 or is_roof and _roof_of.get(room.block) == _roof_of[block]:
			continue
		for side: String in HousePlan.WAYS:
			var beside: Vector2 = _wall_of(block.outer(), side)[3]
			var span: Vector2 = _wall_of(room.rect, side)[3]
			if absf(HousePlan._edge(room.rect, side) - HousePlan._edge(block.outer(), HousePlan.OPPOSITE[side])) > 0.05 or minf(span.y, beside.y) - maxf(span.x, beside.x) < 0.1:
				continue
			for name in skin.surfaces:
				if name.begins_with("outside/"):
					skin.surfaces[name].vertices = _pressed(skin.surfaces[name].vertices, made.get(name, 0), room, side, most_deep)
			if is_roof:
				skin.solid = _pressed(skin.solid, made.solid, room, side, most_deep)
				skin.shade = _pressed(skin.shade, made.shade, room, side, most_deep)


## [param corners] with those from number [param from] on that are in [param room], up to [param most_deep] from its wall at [param side], behind the plaster of that.
func _pressed(corners: PackedVector3Array, from: int, room: HousePlan.Room, side: String, most_deep: float) -> PackedVector3Array:
	# So far past the ends of the wall and over the ceiling it is still behind something.
	const PAST := 0.1
	const OVER := 0.2
	# So far the house may be from its plan, for a first look.
	const ASTRAY_BY := 1.2
	var how := _wall_of(room.rect, side)
	var origin: Vector3 = how[0]
	var along: Vector3 = how[1]
	var into: Vector3 = how[2]
	var span: Vector2 = how[3]
	var before := _before_old(room, side)
	# The end of a roof is flat, and most lie right against the wall.
	var nearly := -0.005 if most_deep > 1.0 else NEARLY
	var low := room.y - (OVER if room.floor_number == 0 else PAST)
	var around := AABB(origin + along * span.x + UP * low, Vector3.ZERO).expand(origin + along * span.y + into * most_deep + UP * (low + 2.0 * HousePlan.STOREY)).grow(ASTRAY_BY)
	for i in range(from, corners.size()):
		if not around.has_point(corners[i]):
			continue
		var at := skin.bender.back(corners[i])
		var deep := (at - origin).dot(into)
		var s := at.dot(along)
		if deep > before - nearly and deep < most_deep and s > span.x - PAST and s < span.y + PAST and at.y > low and at.y < plan.ceiling(room, _flat(origin + along * clampf(s, span.x, span.y))) + OVER:
			corners[i] = skin.bend(at + into * (before - BEHIND - deep))
	return corners


## The wall of [param block] on the side where it stands against an older part, over the roof of that: only one that is higher has it (#541). It stands in the middle of the wall that they share, under the
## end of its own roof.
func _close_over_older(block: HousePlan.Block) -> void:
	const WIDE := 0.1
	if block.parent == null or block.is_bare or block.parent.is_bare or block.is_lean() or block.joins or block.host != null or not block.side in HousePlan.OPPOSITE:
		return
	var side: String = HousePlan.OPPOSITE[block.side]
	var how := _wall_of(block.rect.grow(HousePlan.WALL / 2.0), side)
	var origin: Vector3 = how[0]
	var along: Vector3 = how[1]
	var out := -(how[2] as Vector3)
	var roof := _roof_of[block]
	var older := _roof_of[block.parent]
	var high := func(s: float) -> float: return roof.under(_flat(origin + along * s)) + 0.03
	# It begins in the older thatch, where nobody sees it from the rooms.
	var least := func(s: float) -> float: return older.under(_flat(origin + along * s)) + 0.25 * older.thick
	var span: Vector2 = _wall_of(block.outer(), side)[3]
	var there: Vector2 = _wall_of(block.parent.outer(), side)[3]
	# What stands past the older part has its wall already.
	span = Vector2(maxf(span.x, there.x), minf(span.y, there.y))
	var count := ceili((span.y - span.x) / WIDE)
	if count < 1:
		return
	var step := (span.y - span.x) / count
	var heights := PackedFloat32Array()
	var low := INF
	var is_seen := false
	for i in count:
		var s := span.x + step * i
		heights.append(maxf(least.call(s), least.call(s + step)))
		low = minf(low, heights[-1])
		is_seen = is_seen or high.call(s + step / 2.0) > older.top(_flat(origin + along * (s + step / 2.0))) + 0.02
	if not is_seen or not is_finite(low):
		return
	var holes: Array[Rect2] = []
	for i in count:
		if heights[i] > low + 0.01:
			holes.append(Rect2(span.x + step * i, low - 1.0, step, heights[i] - low + 1.0))
	skin.hand = _clad_as(block, side, plan.builder(block))
	_fill(Frame.new(), origin, along, out, span, low, high, holes, [], low, 0.15)


## Who built a wall of [param block], [param hand], with what he put on that side of it: the "clad" of its room says so. And paler on the sides where the house is "pale" (#579).
func _clad_as(block: HousePlan.Block, side: String, hand: HouseHand) -> HouseHand:
	if side in plan.how("house", "pale", []):
		hand = hand.paled()
	var of: String = plan.how_all(block.id, "clad", {}).get(side, "")
	return hand if of.is_empty() or hand.fashion == "boards" and of != "brick" else hand.clad_in(of)


## What of [param part] of a gable is its own: where a tower of stone stands on it, stone too, and as far out, the wall of that is there.
func _beside_towers(block: HousePlan.Block, side: String, part: Vector2) -> Array[Vector2]:
	var left: Array[Vector2] = [part]
	for tower in plan.blocks:
		if tower.host != block or plan.builder(tower).walls != "stone" or plan.builder(block).walls != "stone" or absf(HousePlan._edge(tower.outer(), side) - HousePlan._edge(block.outer(), side)) > 0.05:
			continue
		var there: Vector2 = _wall_of(tower.outer(), side)[3]
		var parts: Array[Vector2] = []
		for one in left:
			for rest: Vector2 in [Vector2(one.x, minf(one.y, there.x)), Vector2(maxf(one.x, there.y), one.y)]:
				if rest.y - rest.x > 0.05:
					parts.append(rest)
		left = parts
	return left


## How low the wall of what stands on a roof has to begin to come out of that.
func _foot_on_roof(block: HousePlan.Block, origin: Vector3, along: Vector3, span: Vector2) -> float:
	var low := INF
	for s in HouseSkin.lines(span.x, span.y, 0.4):
		low = minf(low, _roof_of[block.host].under(_flat(origin + along * s)) - 0.1)
	return low


## The parts of the wall of what stands on a roof that would hang in a room under that. The timbers of [param frame] there are taken away too, or end at its ceiling.
func _in_rooms_under(block: HousePlan.Block, frame: Frame, origin: Vector3, along: Vector3, span: Vector2, low: float) -> Array[Rect2]:
	var beneath: Array[HousePlan.Room] = plan.rooms.filter(func(room: HousePlan.Room) -> bool: return room.block == block.host and _is_top(room))
	# From where there can be something: in the thatch, clear of the ceiling.
	var least := func(s: float) -> float:
		var at := _flat(origin + along * s)
		for room in beneath:
			if room.rect.grow(0.1).has_point(at):
				return plan.ceiling(room, at) + 0.08
		return -INF
	var found: Array[Rect2] = []
	const WIDE := 0.12
	var count := ceili((span.y - span.x) / WIDE)
	var step := (span.y - span.x) / count
	for i in count:
		var s := span.x + step * i
		var high := maxf(least.call(s), least.call(s + step))
		if high > low:
			found.append(Rect2(s, low - 0.05, step, high - low + 0.05))
	var kept: Array[Dictionary] = []
	for one in frame.timbers:
		var path := (one.path as PackedVector2Array).duplicate()
		var is_up := absf(path[0].y - path[-1].y) > absf(path[0].x - path[-1].x)
		var is_in := func(at: Vector2) -> bool: return at.y - one.wide / 2.0 < least.call(clampf(at.x, span.x, span.y))
		if not Array(path).any(is_in):
			kept.append(one)
		elif is_up and not Array(path).all(is_in):
			for i in path.size():
				path[i].y = maxf(path[i].y, least.call(clampf(path[i].x, span.x, span.y)))
			one.path = path
			kept.append(one)
	frame.timbers = kept
	return found


## Where one floor of the wall of [param block] ends and the next begins.
func _seam(block: HousePlan.Block, floor_number: int) -> float:
	return skin.bender.levels.x if block == plan.blocks[0] and skin.bender.levels.y > 0.0 and floor_number == 1 else block.level(floor_number)


## What is between the timbers of [param frame], and those themselves: plaster, or boards over all of it.
func _fill(frame: Frame, origin: Vector3, along: Vector3, out: Vector3, span: Vector2, low: float, high: Callable, holes: Array[Rect2], also: Array, foot: float, splash: float) -> void:
	if skin.hand.walls == "stone":
		skin.wall("outside/mortar", origin, along, out, span, low, high, holes, also, 0.45)
		_lay_stones("outside/stone", origin, along, out, span, foot - 0.06, func(s: float) -> float: return high.call(s) - 0.02, holes, STONE * 1.25)
		_put_up(frame, "outside/timber", origin, along, out, PROUD + 0.02)
		return
	if skin.hand.walls == "limed_brick":
		_fine.fill(origin, along, out, span, low, high, holes, also, foot)
		return
	if skin.hand.walls in ["brick", "bundles"]:
		HouseShore.new(self).fill(origin, along, out, span, low, high, holes, also, foot)
		_put_up(frame, "outside/timber", origin, along, out, PROUD + 0.03)
		return
	if skin.hand.walls == "coach":
		HouseBrook.new(self).fill_coach(origin, along, out, span, low, high, holes, also, foot)
		_put_up(frame, "outside/tar", origin, along, out, PROUD)
		return
	if skin.hand.fashion == "boards":
		var boards := "outside/boards" if not skin.hand.tar else "outside/tar"
		skin.wall(boards, origin, along, out, span, low, high, holes, also, 0.45, HouseSkin.ALL, 0.4)
		skin.clad(boards, origin, along, out, span, foot, high, holes)
		_put_up(frame, "outside/timber", origin, along, out, PROUD + 0.03)
		return
	if plan.how(plan.rooms[0].id, "holes", false):
		HouseExtras.new(self).add_holes(frame, origin, along, out, span, foot, high, holes)
	var marks := frame.marks()
	skin.wall("outside/limewash" if skin.hand.walls != "clay" else "outside/clay", origin, along, out, span, low, high, holes, also + marks[0], 0.45, HouseSkin.ALL, 0.0, _plaster(frame, span, foot, splash), marks[1])
	_put_up(frame, "outside/timber", origin, along, out, PROUD)
	if skin.hand.walls == "half_brick" and low < 0.5:
		HouseShore.new(self).build_apron(origin, along, out, span, foot, holes)


## Stones under the timber, deep enough for a slope.
func _build_footing(origin: Vector3, along: Vector3, out: Vector3, part: Vector2, openings: Array, block: HousePlan.Block, side: String, over: Callable) -> void:
	if skin.hand.piles or skin.hand.walls == "coach":
		return
	var cuts := [part.x - FOOT, part.y + FOOT]
	for opening: HousePlan.Opening in openings:
		if opening.kind == "door" and opening.y < 1.0 and opening.middle > part.x and opening.middle < part.y:
			cuts.append_array([opening.middle - opening.wide / 2.0, opening.middle + opening.wide / 2.0])
	# None behind what was built against it: one goes through there.
	for other in plan.blocks:
		if other.parent == block and not other.flush and other.side == side and other.low == 0 and not other.is_bare:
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
		var door := openings.filter(func(opening: HousePlan.Opening) -> bool: return opening.kind == "door" and opening.y < 1.0 and absf(opening.middle - (a + b) / 2.0) < 0.05)
		var is_door := not door.is_empty()
		if is_door and not door[0].is_outside():
			continue
		var from := origin + out * FOOT
		var high := func(s: float) -> float: return (minf(HousePlan.PLINTH, door[0].y) if plan.is_drawn else HousePlan.PLINTH) - 0.01 if is_door else over.call(s)
		if skin.hand.walls == "limed_brick" and not is_door:
			_fine.build_foot(origin, along, out, a, b, HousePlan.PLINTH + 0.06)
			continue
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
	var is_put_on := block == plan.blocks[0] and block.raised and skin.bender.levels.y > 0.0
	var jetty := skin.bender.jetty if side == "front" and is_put_on else 0.0
	var is_corner := func(s: float) -> bool: return absf(s - (_flat(along).dot(block.outer().position) if s < part.x + 0.1 else _flat(along).dot(block.outer().end))) < 0.02
	var is_top := floor_number == block.walled() - 1
	var low := block.level(floor_number) - 0.02 if floor_number > 0 else hand.base + 0.03
	if block.host != null and floor_number == block.low:
		low = _foot_on_roof(block, origin, along, span)
	if is_put_on and floor_number > 0:
		low = skin.bender.levels.y + 0.02
	var high := block.level(floor_number + 1) - 0.02 if not is_top else eaves
	if is_put_on and not is_top:
		high = skin.bender.levels.x - (0.24 if jetty > 0.0 else 0.06)
	var here := openings.filter(func(opening: HousePlan.Opening) -> bool:
		return opening.look != "dormer" and opening.y > block.level(floor_number) - 0.1 and opening.y < (block.level(floor_number) + HousePlan.STOREY if is_top else block.level(floor_number + 1)) - 0.2 and opening.middle > span.x and opening.middle < span.y)
	if hand.walls == "limed_brick":
		return frame
	if hand.walls in ["stone", "brick"]:
		# Only a beam of oak over each opening.
		for opening: HousePlan.Opening in here:
			frame.add(PackedVector2Array([Vector2(opening.middle - opening.wide / 2.0 - 0.28, opening.y + opening.high + 0.09), Vector2(opening.middle + opening.wide / 2.0 + 0.28, opening.y + opening.high + 0.09)]), 0.2, 0.15, 0.012, false, 0.5)
		return frame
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
			from = block.level(floor_number) - 0.03
		# Up to a rail; or in the end of a lean-to, to its roof.
		var to: float = high if not is_end_of_lean else top.call(post.x) - 0.02
		if to - from < 0.3:
			continue
		var is_end := absf(post.x - span.x) < 0.1 or absf(post.x - span.y) < 0.1
		var is_ours: bool = is_end and (absf(post.x - part.x) < 0.1 or absf(post.x - part.y) < 0.1) and is_corner.call(part.x if post.x < (part.x + part.y) / 2.0 else part.y)
		frame.add(PackedVector2Array([Vector2(post.x, from), Vector2(post.x + (_astray(0.03) * hand.astray if not is_end else 0.0), to)]), post.y * hand.wide, 0.13, 0.0, is_ours)
		if is_ours:
			var is_low: bool = post.x < (part.x + part.y) / 2.0
			var beside: String = (["left", "right"] if side in ["front", "back"] else ["back", "front"])[0 if is_low else 1]
			var before := 0.0
			if hand.fashion == "boards" or _clad_as(block, beside, hand).fashion == "boards":
				before = maxf(POST_PROUD - (_corner_wide() / 2.0 - 0.09), 0.0) if _corner_wide() / 2.0 - 0.09 < LAPS else 0.0
			var foot := origin + along * post.x - out * 0.09
			if plan.is_drawn and block.host != null and floor_number == block.low:
				# The whole of it stays over the room in the roof below, whose slope is steep (#504).
				for under in plan.rooms:
					if under.block == block.host and _is_top(under):
						for off: Vector2 in [Vector2(-0.16, -0.16), Vector2(0.16, -0.16), Vector2(0.16, 0.16), Vector2(-0.16, 0.16)]:
							from = maxf(from, plan.ceiling(under, _flat(foot) + off) + 0.11)
			_add_corner(foot, out, from - 0.03, to + 0.03, floor_number, (out + along * (-1.0 if is_low else 1.0)) * before)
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
	if hand.fashion in ["boards", "covered"]:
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
	if not is_put_on and not is_end_of_lean and _comes_out(origin + along * (span.x + span.y) / 2.0, out, low, high):
		# A wall of one piece beside a floor that was put on: over the beam that carries that floor it comes out too, so the beam goes on here (#517).
		var dice := rng.state
		var before := frame.timbers.size()
		_rail(frame, block, side, span, skin.bender.levels.y + 0.07, 0.27, 0.17, [], 0.02)
		rng.state = dice
		for one in frame.timbers.slice(before):
			one.is_extra = true
	return frame


## Whether a wall from [param low] to [param high] at [param foot] comes out farther over the floor that was put on the old walls, so that one sees it.
func _comes_out(foot: Vector3, out: Vector3, low: float, high: float) -> bool:
	const SEEN_FROM := 0.05
	var levels := skin.bender.levels
	return levels.y > 0.0 and low < levels.x - 0.5 and high > levels.y + 0.5 and (skin.bend(foot + UP * levels.y) - skin.bend(foot + UP * levels.x)).dot(out) > SEEN_FROM


## Takes the timbers of a gable out of the way of the windows of a room under the roof, and puts a frame round those.
func _frame_round(frame: Frame, openings: Array, block: HousePlan.Block) -> void:
	for opening: HousePlan.Opening in openings:
		if opening.y < block.level(block.walled()) or not block.is_attic or skin.hand.walls == "limed_brick":
			continue
		var hole := Rect2(opening.middle - opening.wide / 2.0, opening.y, opening.wide, opening.high).grow(0.09)
		var kept: Array[Dictionary] = []
		for one in frame.timbers:
			var path: PackedVector2Array = one.path
			var crosses := false
			for i in path.size() - 1:
				crosses = crosses or hole.has_point(path[i].lerp(path[i + 1], 0.5)) or range(4).any(func(k: int) -> bool:
					var corners := [hole.position, Vector2(hole.end.x, hole.position.y), hole.end, Vector2(hole.position.x, hole.end.y)]
					return Geometry2D.segment_intersects_segment(path[i], path[i + 1], corners[k], corners[(k + 1) % 4]) != null)
			if not crosses:
				kept.append(one)
			elif absf(path[0].x - path[-1].x) < 0.3 and path[0].y < hole.position.y - 0.25:
				frame.add(PackedVector2Array([path[0], Vector2(path[0].x, hole.position.y)]), one.wide)
				kept.append(frame.timbers.pop_back())
		frame.timbers = kept
		for way: float in [-1.0, 1.0]:
			frame.add(PackedVector2Array([Vector2(opening.middle + way * (opening.wide / 2.0 + 0.08), minf(block.plate, opening.y - 0.3)), Vector2(opening.middle + way * (opening.wide / 2.0 + 0.08), opening.y + opening.high + 0.1)]), 0.17)
		for y: float in [opening.y - 0.08, opening.y + opening.high + 0.09]:
			frame.add(PackedVector2Array([Vector2(opening.middle - opening.wide / 2.0 - 0.22, y), Vector2(opening.middle + opening.wide / 2.0 + 0.22, y)]), 0.17, 0.14, 0.012, false, 0.6)


## The gable over the plate: rafters under the thatch, a collar, and studs up to them.
func _frame_gable(block: HousePlan.Block, part: Vector2, top: Callable) -> Frame:
	var frame := Frame.new()
	if part.y - part.x < 2.0 or skin.hand.walls in ["stone", "brick", "limed_brick"] or top.call((part.x + part.y) / 2.0) - block.plate < 0.9:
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
	if hand.fashion in ["covered", "boards"] and hand.tar:
		# The rest is behind the clay, or the boards.
		return frame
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


## How thick the post in a corner is, of whoever builds there.
func _corner_wide() -> float:
	return 0.28 * minf(skin.hand.wide, 1.15)


## A post in a corner of the house, once for both of its sides, [param more] out of it than usual: the boards of both sides end behind it, or they would lie over it with every other one (#541).
func _add_corner(at: Vector3, out: Vector3, from: float, to: float, floor_number: int, more := Vector3.ZERO) -> void:
	var key := Vector3i((Vector3(at.x, 0.0, at.z) * 4.0).round()) + Vector3i(0, floor_number, 0)
	for x in range(-1, 2):
		for z in range(-1, 2):
			if _corners_done.has(key + Vector3i(x, 0, z)):
				return
	_corners_done[key] = true
	at += more
	skin.timber("outside/timber", PackedVector3Array([Vector3(at.x, from, at.z), Vector3(at.x, to, at.z)]), _corner_wide(), _corner_wide(), out, 0.0, HouseSkin.SEEN, 0.35)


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
		if openings.any(func(opening: HousePlan.Opening) -> bool: return absf(opening.middle - s) < opening.wide / 2.0 + 0.75 and share > 0.0 and share < 1.0) or plan.porches.any(func(porch: HousePlan.Porch) -> bool: return porch.door == plan.front_door and s > porch.rect.position.x - 0.2 and s < porch.rect.end.x + 0.2):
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
		if other.parent == block and not other.flush and other.side == side and other.low == 0 and not other.is_bare:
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
	var is_limed: bool = _fine.is_limed(opening)
	var is_white: bool = opening.rooms.any(_fine.is_fine)
	for layer: Array in layers:
		var a: Vector3 = out * layer[0]
		var b: Vector3 = out * layer[1]
		var name: String = layer[2] + ("/enamel" if is_white or layer[2] == "outside" and is_limed else "/timber")
		for way: float in [-1.0, 1.0]:
			skin.wall(name, foot + along * half * way, out, along * -way, Vector2(layer[0], layer[1]), 0.0, func(_s: float) -> float: return opening.high)
		skin.face(name, PackedVector3Array([foot - along * half + a, foot + along * half + a, foot + along * half + b, foot - along * half + b]), UP, along, foot)
		skin.face(name, PackedVector3Array([foot - along * half + a + UP * opening.high, foot + along * half + a + UP * opening.high, foot + along * half + b + UP * opening.high, foot - along * half + b + UP * opening.high]), Vector3.DOWN, along, foot)
	if opening.kind == "door" and not opening.is_outside() and opening.rooms[0].block != opening.rooms[1].block:
		# Two floors that lean each their own way meet a centimetre apart, and over an edge as low as that one steps only with room over one's head. So it is round, for the feet.
		for looks: Vector3 in [out, -out]:
			var line := []
			for one: Array in [[thick - 0.11, -0.004], [thick + 0.006, 0.012], [thick + 0.17, -0.004]]:
				line.append(foot + looks * one[0] + UP * one[1])
			for i in 2:
				skin.face("inside/boards", PackedVector3Array([line[i] - along * half, line[i] + along * half, line[i + 1] + along * half, line[i + 1] - along * half]), UP, along, foot, HouseSkin.SOLID)
	# An oak frame round it on the sides of the rooms; the outside has that from its wall.
	for i in 2:
		if opening.rooms[i] == null:
			continue
		var looks := out * (-1.0 if i == 0 else 1.0)
		if _fine.is_fine(opening.rooms[i]):
			_fine.frame(opening, i, foot, along, looks)
			continue
		skin.hand = newer.hand if opening.kind == "door" else opening.rooms[i].hand
		# As far before an older wall as the plaster there, or it would be behind that (#551).
		var on := thick - 0.03 + _before_old(opening.rooms[i], (["front", "back"] if opening.along == "x" else ["right", "left"])[i])
		var at := foot + looks * on
		var is_door := opening.kind == "door"
		for way: float in [-1.0, 1.0]:
			skin.timber("inside/timber", PackedVector3Array([at + along * (half + 0.06) * way + UP * (0.0 if is_door else -0.12), at + along * (half + 0.06) * way + UP * (opening.high + 0.14)]), skin.rng.randf_range(0.14, 0.19), 0.15, looks, 0.0, HouseSkin.SEEN, 0.7)
		skin.timber("inside/timber", PackedVector3Array([at - along * (half + skin.rng.randf_range(0.14, 0.3)) + UP * (opening.high + 0.08) + looks * 0.012, at + along * (half + skin.rng.randf_range(0.14, 0.3)) + UP * (opening.high + 0.08) + looks * 0.012]),
				skin.rng.randf_range(0.17, 0.24), 0.17, looks, 0.0, HouseSkin.SEEN, 0.8)
		if not is_door:
			# A thick board as its sill.
			var sill := at - UP * 0.015
			skin.timber("inside/timber", PackedVector3Array([sill - along * (half + 0.17 + _astray(0.04)), sill + along * (half + 0.17 + _astray(0.04))]), 0.32, 0.075, UP, 0.0, HouseSkin.SEEN, 0.4)
	if is_limed:
		_fine.surround(opening, foot, along, out * (-1.0 if opening.rooms[0] == null else 1.0))
	if opening.kind == "window":
		_build_window(opening, foot, along, out)
	else:
		_build_door(opening, foot, along, out)


func _build_window(opening: HousePlan.Opening, foot: Vector3, along: Vector3, out: Vector3) -> void:
	var half := opening.wide / 2.0
	var high := opening.high
	var outward := out * (-1.0 if opening.rooms[0] == null else 1.0)
	if opening.look in ["hatch", "counter", "cupboard"]:
		_close(opening, foot, along, out)
		return
	var lights := maxi(1, roundi(opening.wide / 0.6))
	# Bars throw no shadow: the map of the sun's shadows is too coarse for them, and would shut the whole window.
	var is_limed: bool = _fine.is_limed(opening)
	if is_limed:
		_fine.build_window(opening, foot, along, outward)
	for name: String in ["outside/timber/bars", "inside/timber/bars"] if not is_limed else []:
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
	_close(opening, foot, along, out)
	var room: HousePlan.Room = opening.rooms[0] if opening.rooms[0] != null else opening.rooms[1]
	if room.floor_number == 0 and room.use in ["living", "shop", "guests"] and opening.look.is_empty() and not is_limed and room.hand.walls != "coach" and not (outward.z > 0.5 and plan.how("house", "false_front", false)):
		_build_shutters(foot, along, outward, half, high, opening.thick)


## One can't step into [param opening] from either side, and the camera stays in the room.
func _close(opening: HousePlan.Opening, foot: Vector3, along: Vector3, out: Vector3) -> void:
	var half := along * opening.wide / 2.0
	var high := UP * opening.high
	var corners := PackedVector3Array([foot - half, foot + half, foot + half + high, foot - half + high])
	for looks: Vector3 in [out, -out]:
		var before := looks * opening.thick / 2.0
		for three: Array in [[0, 1, 2], [0, 2, 3]]:
			var triangle := PackedVector3Array()
			for corner: int in three:
				triangle.append(skin.bend(corners[corner] + before))
			if (triangle[1] - triangle[0]).cross(triangle[2] - triangle[0]).dot(looks) > 0.0:
				triangle = PackedVector3Array([triangle[0], triangle[2], triangle[1]])
			panes.append_array(triangle)


## Open shutters of three boards, in the colour of the front door.
func _build_shutters(foot: Vector3, along: Vector3, outward: Vector3, half: float, high: float, thick: float) -> void:
	var wide := minf(half, 0.6)
	for way: float in [-1.0, 1.0]:
		var middle := foot + along * way * (half + wide / 2.0 + 0.09) + outward * (thick / 2.0 + 0.075) + UP * high / 2.0
		# It hangs from two hinges, and one of them has sunk.
		var hangs := Basis(along, UP, along.cross(UP)) * Basis(Vector3.BACK, _astray(0.022)) * Basis(UP, _astray(0.06))
		var side := signf(along.cross(UP).dot(outward))
		for i in 3:
			skin.box("outside/paint", middle + hangs * Vector3(wide * ((i + 0.5) / 3.0 - 0.5), _astray(0.012), _astray(0.005)), hangs, Vector3(wide / 3.0 - 0.008, high + 0.08 + _astray(0.025), 0.032), HouseSkin.SEEN, 0.0, 1)
		for y: float in [-0.32, 0.32]:
			skin.box("outside/paint", middle + hangs * Vector3(0.0, high * y + _astray(0.02), 0.027 * side), hangs * Basis(Vector3.BACK, _astray(0.03)), Vector3(wide - 0.05, 0.1, 0.026), HouseSkin.SEEN)


## Its leaf, shut, which turns round its hinge into the room, or out of it; or both leaves of a wide one.
func _build_door(opening: HousePlan.Opening, foot: Vector3, along: Vector3, out: Vector3) -> void:
	var into := out * (-1.0 if opening.into == 0 else 1.0)
	var half := opening.wide / 2.0
	var hinge_way := 1.0 if opening.hinge_high else -1.0
	var is_wide := opening.look == "wide"
	var own := opening.wide if not is_wide else half
	var found := _build_leaf(opening, foot + along * hinge_way * (half - own / 2.0), along, into, own, hinge_way)
	if not opening.rooms.any(_fine.is_fine):
		_build_head(foot - into * (opening.thick / 2.0 - 0.045), along, -into, half, opening.high)
	if is_wide:
		found["other"] = _build_leaf(opening, foot - along * hinge_way * (half - own / 2.0), along, into, own, -hinge_way)
	found.merge({"opening": opening, "is_outside": opening.is_outside(), "middle": skin.bend(foot), "size": Vector3(opening.wide, opening.high, LEAF)})
	doors.append(found)


## One leaf round [param foot], [param own_wide] and with its hinge on the side [param hinge_way] of it.
func _build_leaf(opening: HousePlan.Opening, foot: Vector3, along: Vector3, into: Vector3, own_wide: float, hinge_way: float) -> Dictionary:
	var out := into.abs()
	var leaf := HouseSkin.new(0)
	leaf.rng.seed = skin.rng.randi()
	leaf.bender = skin.bender
	leaf.hand = skin.hand
	var half := own_wide / 2.0
	var name := "inside/paint" if opening.is_outside() else "inside/boards"
	var middle := foot + into * (opening.thick / 2.0 - LEAF / 2.0)
	var basis := Basis(along, UP, along.cross(UP))
	var wide := own_wide - 0.02
	# Where the wall bows, its boards were bent as those of the hull.
	var parts := skin.bender.parts(opening.high)
	var widths := PackedFloat32Array()
	var all := 0.0
	for i in 5:
		widths.append(leaf.rng.randf_range(0.75, 1.3))
		all += widths[-1]
	var gone := -wide / 2.0
	var is_fine: bool = opening.rooms.any(_fine.is_fine)
	var is_hurdle: bool = opening == plan.front_door and plan.how("house", "door_leaf", "") == "hurdle"
	if is_hurdle:
		HouseExtras.new(self).weave_hurdle(leaf, middle, along, into, wide, opening.high)
	elif is_fine:
		_fine.dress_leaf(leaf, middle, along, into, wide, opening.high, LEAF, -hinge_way)
	for one in widths if not is_fine and not is_hurdle else PackedFloat32Array():
		var own := wide * one / all
		leaf.box(name, middle + along * (gone + own / 2.0) + UP * (opening.high / 2.0 + 0.004), basis, Vector3(own - 0.007, opening.high - 0.03, LEAF - 0.012 + leaf.rng.randf_range(-0.005, 0.005)), HouseSkin.SEEN, 0.0, 1, Vector2.INF, parts)
		gone += own
	if is_fine or is_hurdle:
		pass
	elif parts == 1:
		leaf.box(name, middle + UP * opening.high / 2.0, basis, Vector3(wide, opening.high - 0.012, LEAF * 0.5), HouseSkin.ALL, 0.5, 1)
	else:
		# Behind each of them by itself, or it comes through the boards where those bend.
		gone = -wide / 2.0
		for one in widths:
			var own := wide * one / all
			leaf.box(name, middle + along * (gone + own / 2.0) + UP * opening.high / 2.0, basis, Vector3(own + 0.01, opening.high - 0.012, LEAF * 0.3), HouseSkin.SEEN, 0.5, 1, Vector2.INF, parts)
			gone += own
	# What lies across them goes along with that too.
	var across := func(on: String, at: Vector3, turned: float, size: Vector3) -> void:
		if parts == 1:
			leaf.box(on, at, basis * Basis(Vector3.BACK, turned), size, HouseSkin.SEEN)
		else:
			leaf.box(on, at, basis * Basis(Vector3.BACK, turned + PI / 2.0), Vector3(size.y, size.x, size.z), HouseSkin.SEEN, 0.0, 1, Vector2.INF, widths.size())
	# On the side of the room, also when it opens out of that.
	var inner := into if opening.rooms[opening.into] != null else -into
	# Ledges on the side of the room, straps of iron on the hinges, and a ring to pull it by.
	for y: float in [0.28, opening.high / 2.0 - 0.05, opening.high - 0.3] if not is_fine and not is_hurdle else []:
		across.call(name, middle + inner * (LEAF / 2.0 + 0.008) + UP * (y + leaf.rng.randf_range(-0.02, 0.02)), leaf.rng.randf_range(-0.012, 0.012), Vector3(wide - 0.08, 0.16, 0.034))
	for y: float in [0.45, opening.high - 0.45] if not is_fine and not is_hurdle else []:
		across.call("inside/iron", middle - inner * (LEAF / 2.0) + along * hinge_way * (wide * 0.5 - wide * 0.36) + UP * y, 0.0, Vector3(wide * 0.72, 0.055, 0.014))
	for side: float in [-1.0, 1.0] if not is_fine and not is_hurdle else []:
		var at := middle + inner * side * (LEAF / 2.0 + (0.035 if side > 0.0 else 0.012)) - along * hinge_way * (half - 0.13) + UP * HANDLE
		leaf.box("inside/iron", at, basis, Vector3(0.09, 0.2, 0.012), HouseSkin.SEEN)
		var ring := PackedVector3Array()
		for i in 9:
			var turn := TAU * i / 8.0
			ring.append(at + inner * side * 0.022 + along * sin(turn) * 0.055 + UP * (cos(turn) * 0.055 - 0.04))
		for i in 8:
			leaf.box("inside/iron", (ring[i] + ring[i + 1]) / 2.0, Basis((ring[i + 1] - ring[i]).normalized(), out, (ring[i + 1] - ring[i]).normalized().cross(out)), Vector3(0.048, 0.014, 0.014), HouseSkin.SEEN)
	var hinge := middle + into * LEAF / 2.0 + along * hinge_way * half
	# Which way round it turns when it opens: from where it is shut to where [into] points.
	var shut := -along * hinge_way
	var turns := deg_to_rad(opening.turns) * signf(shut.cross(into).y)
	# As it stands in the house.
	var along_there := skin.bend(foot + along * half) - skin.bend(foot - along * half)
	along_there = Vector3(along_there.x, 0.0, along_there.z).normalized()
	var into_there := along_there.cross(UP) * signf(along.cross(UP).dot(into))
	var edge_at := skin.bend(hinge)
	var at := edge_at
	var bows: Array[PackedVector3Array] = []
	if parts > 1:
		var around := AABB()
		for way: float in [hinge_way, -hinge_way]:
			var edge := PackedVector3Array()
			for i in parts + 1:
				var off := skin.bend(middle + along * way * half + UP * opening.high * i / parts) - skin.bend(middle + along * way * half)
				edge.append(Vector3(off.x, 0.0, off.z))
				if way == hinge_way:
					around = around.expand(edge[-1])
			bows.append(edge)
		# It turns round the middle of how far it bows, so that open it stands no farther into its opening than it goes behind the post.
		at += around.get_center()
	return {"at": Transform3D(Basis.IDENTITY, at), "skin": leaf, "turns": turns, "along": along_there, "into": into_there, "foot": skin.bend(foot), "wide": own_wide, "high": opening.high, "edge": edge_at, "bows": bows}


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

## Two steps up to a door that has no porch; to a wide one a ramp, for what has wheels or hooves.
func _build_step(opening: HousePlan.Opening) -> void:
	skin.hand = (opening.rooms[0] if opening.rooms[0] != null else opening.rooms[1]).hand
	var along := Vector3.RIGHT if opening.along == "x" else Vector3.BACK
	var out := (Vector3.BACK if opening.along == "x" else Vector3.RIGHT) * (-1.0 if opening.rooms[0] == null else 1.0)
	var foot := (Vector3(0.0, 0.0, opening.at) if opening.along == "x" else Vector3(opening.at, 0.0, 0.0)) + along * opening.middle + out * opening.thick / 2.0
	if skin.hand.piles:
		HouseShore.new(self).build_step(foot, along, out, opening.wide)
		return
	if skin.hand.walls == "coach":
		HouseBrook.new(self).build_coach_step(foot, along, out, opening.wide)
		return
	if opening.look == "wide":
		const LONG := 1.7
		var wide := opening.wide + 0.5
		var high := HousePlan.PLINTH - 0.012
		var slope := (UP * LONG + out * high).normalized()
		var place := func(at: Vector2) -> Vector3: return foot + along * at.x + out * at.y + UP * (high - at.y * (high + 0.03) / LONG)
		const PARTS := 8
		for i in PARTS:
			for j in PARTS:
				var at := Vector2(wide * (float(i) / PARTS - 0.5), LONG * j / PARTS)
				var size := Vector2(wide, LONG) / PARTS
				skin.face("outside/mortar", PackedVector3Array([place.call(at), place.call(at + Vector2(size.x, 0.0)), place.call(at + size), place.call(at + Vector2(0.0, size.y))]), slope, along, foot)
		for way: float in [-1.0, 1.0]:
			skin.face("outside/mortar", PackedVector3Array([place.call(Vector2(way * wide / 2.0, 0.0)), place.call(Vector2(way * wide / 2.0, LONG)), foot + along * way * wide / 2.0 + out * LONG - UP * 0.5, foot + along * way * wide / 2.0 - UP * 0.5]), along * way, out, foot)
		var laid := HouseStones.lay(Vector2(-wide / 2.0, wide / 2.0), 0.0, func(_s: float) -> float: return LONG, [], FLAG * 0.6, JOINT * 1.4, skin.rng)
		skin.stones("outside/stone", laid, place, slope, along, 0.012, true)
		return
	for i in 2:
		var high := (minf(HousePlan.PLINTH, opening.y) if plan.is_drawn else HousePlan.PLINTH) * (2 - i) / 2.0 - 0.015
		var deep := 0.75 + 0.36 * i
		var wide := opening.wide + 0.5 + 0.35 * i
		_block_of(foot + out * deep / 2.0 + UP * (high - 0.4), along, Vector3(wide, 0.8, deep), "outside/mortar")
		# Two stones each, that never quite matched.
		var share := skin.rng.randf_range(0.38, 0.62)
		for one: Vector2 in [Vector2(0.0, share), Vector2(share, 1.0)]:
			skin.lump("outside/stone", foot + along * wide * ((one.x + one.y) / 2.0 - 0.5) + out * (deep + _astray(0.03)) / 2.0 + UP * (high - 0.15 + 0.004), Basis(along, UP, along.cross(UP)),
					Vector3(wide * (one.y - one.x) - 0.02, 0.3 + _astray(0.008), deep + _astray(0.03)), 0.06, 0.012, HouseSkin.SEEN)


func _build_porch(porch: HousePlan.Porch) -> void:
	if porch.is_grand:
		skin.bender.goes_out = false
		_fine.build_porch(porch)
		skin.bender.goes_out = true
		return
	if porch.is_along:
		HouseShore.new(self).build_porch_along(porch)
		return
	# It stands before the front, under what comes out over that.
	skin.bender.goes_out = false
	skin.hand = porch.hand
	var ground := porch.rect
	# How far what is over it comes out there.
	var jetty := maxf(skin.bender.comes_out(ground.position.x), skin.bender.comes_out(ground.end.x)) if porch.door == plan.front_door else 0.0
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
	var step := Vector3(porch.door.middle, HousePlan.PLINTH / 2.0 - 0.41, ground.end.y + 0.2)
	_block_of(step, Vector3.RIGHT, Vector3(1.8, 0.8, 0.5), "outside/mortar")
	for way: float in [-1.0, 1.0]:
		skin.lump("outside/stone", step + Vector3(way * 0.46, 0.25, _astray(0.03)), Basis(UP, _astray(0.04)), Vector3(0.92, 0.3, 0.54), 0.07, 0.014, HouseSkin.SEEN)
	var plate := HousePlan.PLINTH + PORCH_PLATE
	var posts := [Vector3(ground.position.x + 0.14, y, ground.end.y - 0.14), Vector3(ground.end.x - 0.14, y, ground.end.y - 0.14)]
	for post: Vector3 in posts:
		# On a stone, or its foot would rot.
		skin.lump("outside/stone", post + UP * 0.07, Basis(UP, _astray(0.5)), Vector3(0.36, 0.2, 0.36), 0.09, 0.014, HouseSkin.SEEN)
		if plan.how(plan.rooms[0].id, "pillars", false):
			HouseShore.new(self).stand_pillar(post + UP * 0.12, plate - y - 0.17)
		else:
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
		cut_timber("outside/timber", PackedVector3Array([Vector3(post.x, y, ground.position.y + 0.07), Vector3(post.x, plate - 0.05, ground.position.y + 0.07)]), 0.18, 0.15, Vector3.BACK)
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
	if skin.hand.roof == "reed":
		roof.stuff = "reed"
	roof.build(skin)
	# Its gable is open: a king post, and the rafters under the thatch.
	for z: float in [ground.end.y - 0.14, (ground.position.y + ground.end.y) / 2.0 + 0.1, ground.position.y + 0.07 + jetty]:
		var peak := roof.under(Vector2(middle.x, z)) - 0.05
		for way: float in [-1.0, 1.0]:
			cut_timber("outside/timber", PackedVector3Array([Vector3(middle.x + way * (ground.size.x / 2.0 + 0.1), roof.under(Vector2(middle.x + way * (ground.size.x / 2.0 + 0.1), z)) - 0.06, z), Vector3(middle.x, peak, z)]), 0.13, 0.13, Vector3.BACK)
		if z == ground.end.y - 0.14:
			skin.timber("outside/timber", PackedVector3Array([Vector3(middle.x, plate, z), Vector3(middle.x, peak, z)]), 0.15, 0.13, Vector3.BACK)
	skin.bender.goes_out = true
