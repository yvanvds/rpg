extends RefCounted
## The thatch of a house (#492; docs/design/houses.md, "The roof"), or its slates or turf (#494): one roof, or all that join each other as one. Its outside is a map of heights over the ground that it covers, the highest
## of its parts at each place, so where an addition meets the old house it closes by itself; and it is nowhere lower than what the rooms under it need, so no thatch is in a room.

const HousePlan := preload("res://tools/houses/house_plan.gd")
const HouseSkin := preload("res://tools/houses/house_skin.gd")
const HouseStuff := preload("res://tools/houses/house_stuff.gd")
const HouseBrook := preload("res://tools/houses/house_brook.gd")
## Slates are thinner than reed, and turf is thicker; both straight up.
const THICKS := {"thatch": 0.44, "reed": 0.62, "slate": 0.17, "turf": 0.5, "hull": 0.12, "leather": 0.1}
## How thick it is, straight up, and so far its underside is over the slope that the rooms' ceilings have.
const THICK := 0.44
const CLEAR := 0.2
## How far it hangs over the low walls, and over the ends.
const EAVES := 0.55
const VERGE := 0.38
## And over a corner beside an older part.
const CORNER := 0.2
## How far the middle of the ridge has come down, of the oldest part and of what was added.
const SAGS := 0.42
const SAGS_NEW := 0.1
## And how far the ridge of the oldest part has come down at its free end, and its eaves there: a corner always gives way first.
const GIVES_WAY := 0.3
## How far it is lifted over a window under it.
const EYEBROW := 0.42
## The straw on the ridge: how far down it comes on each side, how deep its points are and how far apart, and how thick it is.
const CAP := 0.6
const CAP_POINTS := 0.13
const CAP_EVERY := 0.62
const CAP_THICK := 0.09


## A part of it: over which ground, and how high there.
class Part:
	var ground := Rect2()  # That it covers, with what hangs over.
	var reach := Rect2()  # That and as far as it goes on under another part.
	var juts: Array[Rect2] = []  # What it covers besides: where the part under it stands out past the older one, it goes on round that corner.
	var ridge := "x"
	var slope: Callable  # (Vector2) -> the height of the rooms' slope.
	var half := 0.0  # From under the ridge to the inside of the low wall.
	var middle := 0.0
	var ends := Vector2.ZERO  # Of its ridge.
	var pitch := 1.0
	var sags := 0.0
	## How deep the dips are in a roof that goes up and down along its ridge like a hill (#579).
	var hills := 0.0
	var gives_way := 0  # -1 or 1: at the start or the end of its ridge.
	var gives_side := 1.0  # And on which side of it.
	var age := 0.5  # How old its reed looks (HouseHand).
	var points := 1.0  # How far the points of the straw on its ridge come down against the usual.
	var sharp := 0.09  # How round it is over the ridge.
	var crowns := Vector2.ZERO  # How much shorter its ridge is at each end, where the roof slopes back over that.
	var is_patched := false  # With reed of four harvests.
	var layers := 1  # How often it got a new one over the old (#571): each is as thick as a roof is.
	var stuff := ""  # A key of THICKS, or "" for that of the whole roof.
	var brows := PackedFloat32Array()  # Where along it, and on which side (-1 or 1): two numbers each.

	func covers(at: Vector2) -> bool:
		return ground.has_point(at) or juts.any(func(jut: Rect2) -> bool: return jut.has_point(at))

	func along(at: Vector2) -> float:
		return at.x if ridge == "x" else at.y

	func across(at: Vector2) -> float:
		return (at.y if ridge == "x" else at.x) - middle


var parts: Array[Part] = []
## A key of THICKS.
var stuff := "thatch"
## Where something stands on it that has walls of its own: there it is open.
var outs: Array[Rect2] = []
## Of a little one on another: (Vector2) -> whether that is over it there.
var hides := Callable()
## Of a house that was drawn (#504): the roofs of the other parts, each with what it stands on: [Rect2, this class]. Where one of those is higher, this one ends in it.
var beside: Array[Array] = []
var thick := THICK
## The insides of the walls under it: there it has no underside. The rooms' ceiling there: (Vector2) -> height.
var walls: Array[Rect2] = []
var ceiling := Callable()
## Of a house that was drawn: what its eaves keep above where they reach over another part: (Vector2) -> heights.
var keeps_over := Callable()
var noise := FastNoiseLite.new()


func _init(seed_number: int) -> void:
	noise.seed = seed_number
	noise.frequency = 0.45
	noise.fractal_octaves = 2


## The roof over [param block] and all that joins it.
static func over(plan: HousePlan, block: HousePlan.Block, seed_number: int) -> RefCounted:
	var roof: RefCounted = load("res://tools/houses/house_roof.gd").new(seed_number)
	var family := plan.family(block)
	roof.stuff = plan.builder(block).roof
	roof.thick = THICKS[roof.stuff]
	for one in plan.blocks:
		if one.host in family:
			roof.outs.append(_out_of(one))
		if one not in family:
			continue
		var part := Part.new()
		part.ridge = one.ridge if not one.is_lean() else ("x" if one.ridge in ["front", "back"] else "z")
		part.slope = one.slope if plan.lifts.is_empty() else func(at: Vector2) -> float: return one.slope(at) + plan.lift(one, at)
		part.pitch = one.pitch
		part.half = (one.rect.size.y if part.ridge == "x" else one.rect.size.x) / 2.0
		part.middle = one.rect.get_center().y if part.ridge == "x" else one.rect.get_center().x
		# All eaves of what joins are as low, or they would not meet.
		var eaves := EAVES if one.is_lean() else clampf((EAVES + HousePlan.WALL) * HousePlan.PITCH / one.pitch - HousePlan.WALL, 0.25, 0.8)
		if not is_nan(one.eaves):
			eaves = one.eaves
		var verges := Vector2(eaves if one.hips.x == 1.0 else VERGE, eaves if one.hips.y == 1.0 else VERGE)
		part.ground = one.outer().grow_individual(verges.x, eaves, verges.y, eaves) if part.ridge == "x" else one.outer().grow_individual(eaves, verges.x, eaves, verges.y)
		part.crowns = Vector2(verges.x + HousePlan.WALL + part.half if one.hips.x == 1.0 else 0.0, verges.y + HousePlan.WALL + part.half if one.hips.y == 1.0 else 0.0)
		part.is_patched = plan.how(one.id, "patched", false)
		part.layers = int(plan.how(one.id, "layers", 1))
		part.stuff = plan.builder(one).roof
		if part.stuff == "slate" or part.stuff in HouseStuff.BENT:
			part.sharp = 0.004
		if one.parent != null and not one.joins:
			var whole := part.ground
			part.ground = _end_at(whole, one)
			for side: String in HousePlan.WAYS:
				if (side in ["left", "right"]) != (one.side in ["left", "right"]) and HousePlan.stands_out(one, side):
					part.juts.append(_jut(whole, one, side, 0.4 if side == "front" and one.parent == plan.blocks[0] and plan.blocks[0].raised else -0.1))
		var reach := plan.over(one)
		part.reach = part.ground.merge(reach)
		for jut in part.juts:
			part.reach = part.reach.merge(jut)
		if one.is_lean():
			part.sags = 0.0
		else:
			part.hills = plan.how(one.id, "hills", 0.0)
			# A new roof is still straight.
			part.sags = SAGS * clampf(plan.builder(one).age / 0.9, 0.12, 1.0) if one.parent == null else SAGS_NEW
			if one.host != null or one.is_round or part.stuff == "slate" or part.stuff in HouseStuff.BENT:
				part.sags = 0.02
			elif one.parent == null:
				var joins := plan.blocks.filter(func(other: HousePlan.Block) -> bool: return HousePlan.joined(other, one))
				part.gives_way = 1 if not joins.is_empty() and joins[0].side in ["left", "back"] else -1
				if not plan.sags.is_empty():
					part.gives_way = -1 if plan.sags.ends_with("left") else 1
					part.gives_side = -1.0 if plan.sags.begins_with("back") else 1.0
		if one.hips[0 if part.gives_way < 0 else 1] == 1.0:
			part.gives_way = 0
		if plan.is_drawn:
			# Its ridge can go on into a higher roof. And only the oldest part has given way.
			part.ground = part.ground.grow_individual(one.goes_on.x, 0.0, one.goes_on.y, 0.0) if part.ridge == "x" else part.ground.grow_individual(0.0, one.goes_on.x, 0.0, one.goes_on.y)
			part.reach = part.reach.merge(part.ground)
			part.gives_way = part.gives_way if one == plan.blocks[0] else 0
		part.age = plan.builder(one).age if is_nan(one.roof_age) else one.roof_age
		part.points = plan.builder(one).points
		part.ends = Vector2(reach.position.x, reach.end.x) if part.ridge == "x" else Vector2(reach.position.y, reach.end.y)
		# The eaves of a house built with a level stay straight over its windows too (#569).
		var is_level: bool = one.parent == null and plan.how("house", "crooked", 1.0) == 0.0
		for opening in plan.openings:
			if opening.kind == "window" and opening.look != "dormer" and opening.is_outside() and opening.along == part.ridge and not one.is_lean() and not is_level and plan.builder(one).walls != "limed_brick":
				var inside: HousePlan.Room = opening.rooms[0] if opening.rooms[0] != null else opening.rooms[1]
				if inside.block == one and inside.floor_number == one.floors - 1:
					part.brows.append_array([opening.middle, signf(opening.at - part.middle)])
		roof.parts.append(part)
		roof.walls.append(one.outer())
	for opening in plan.openings:
		if opening.look == "dormer" and (opening.rooms[0] if opening.rooms[0] != null else opening.rooms[1]).block in family:
			var inward := (Vector2.UP if opening.along == "x" else Vector2.LEFT) * (1.0 if opening.rooms[1] == null else -1.0)
			roof.outs.append(opening.rect().merge(Rect2(opening.rect().position + inward * _dormer_in(plan, opening), opening.rect().size)))
	# Those of a lean-to under its eaves too.
	roof.ceiling = func(at: Vector2) -> float:
		var high := -INF
		for one in plan.rooms:
			if one.floor_number == one.block.floors - 1 and (one.block in family or one.block.parent == block) and one.rect.grow(HousePlan.WALL * 0.6).has_point(at):
				high = maxf(high, plan.ceiling(one, at) if not plan.is_in_dormer(one, at) else minf(one.block.slope(at), one.block.collar))
		return high
	if plan.is_drawn:
		roof.keeps_over = func(at: Vector2) -> Array[float]: return _in_others(plan, family, at)
	return roof


## How high the rooms and the doorways are at a place that lie beside those of [param family]. What is drawn stands so close that the eaves of one part reach into the next (#504).
static func _in_others(plan: HousePlan, family: Array, at: Vector2) -> Array[float]:
	var found: Array[float] = []
	for one in plan.rooms:
		if one.block not in family and one.floor_number == one.block.floors - 1 and one.rect.grow(0.05).has_point(at):
			found.append(plan.ceiling(one, at))
	for opening in plan.openings:
		if opening.kind == "door" and not opening.is_outside() and opening.rooms[0].block != opening.rooms[1].block and opening.rect().grow(0.12).has_point(at):
			found.append(opening.y + opening.high)
	return found


## How far into the room the ceiling is higher than the slope, behind a window in that.
static func _dormer_in(plan: HousePlan, opening: HousePlan.Opening) -> float:
	var inside: HousePlan.Room = opening.rooms[0] if opening.rooms[0] != null else opening.rooms[1]
	return (HousePlan.DORMER.y - HousePlan.ROOF_KNEE) / inside.block.pitch


## What [param block] takes out of the roof that it stands on: to the outside of that where it is flush with its wall.
static func _out_of(block: HousePlan.Block) -> Rect2:
	var out := block.outer().grow(-0.12)
	var there := block.host.outer()
	for side: String in HousePlan.WAYS:
		var way: Vector2 = HousePlan.WAYS[side]
		if absf(HousePlan._edge(block.outer(), side) - HousePlan._edge(there, side)) < 0.05:
			out = out.merge(Rect2(out.position + way * 2.0, out.size))
	return out


## The little roof over a window in the slope of another, or over a door: a gable that looks along [param way].
static func over_dormer(rect: Rect2, plate: float, pitch: float, seed_number: int, ridge: String, age: float, stuff_there: String) -> RefCounted:
	var roof: RefCounted = load("res://tools/houses/house_roof.gd").new(seed_number)
	var part := Part.new()
	part.ridge = ridge
	part.pitch = pitch
	part.half = (rect.size.x if ridge == "z" else rect.size.y) / 2.0
	part.middle = rect.get_center().x if ridge == "z" else rect.get_center().y
	part.slope = func(at: Vector2) -> float: return plate + pitch * (part.half - absf((at.x if ridge == "z" else at.y) - part.middle))
	part.ground = rect
	part.reach = rect
	part.ends = Vector2(rect.position.y, rect.end.y) if ridge == "z" else Vector2(rect.position.x, rect.end.x)
	part.sags = 0.02
	part.age = age
	roof.parts.append(part)
	roof.stuff = stuff_there
	roof.thick = 0.24 if stuff_there in ["thatch", "reed"] else 0.14
	return roof


## The roof of the porch, which goes on [param into_wall].
static func over_porch(ground: Rect2, plate: float, pitch: float, seed_number: int, into_wall := 0.1, age := 0.5) -> RefCounted:
	var roof: RefCounted = load("res://tools/houses/house_roof.gd").new(seed_number)
	var part := Part.new()
	part.ridge = "z"
	part.pitch = pitch
	part.half = ground.size.x / 2.0
	part.middle = ground.get_center().x
	part.slope = func(at: Vector2) -> float: return plate + pitch * (part.half - absf(at.x - part.middle))
	part.ground = ground.grow_individual(0.3, into_wall, 0.3, 0.28)
	part.reach = part.ground
	part.ends = Vector2(ground.position.y, ground.end.y)
	part.sags = 0.05
	part.age = age
	roof.parts.append(part)
	roof.thick = 0.3
	return roof


## The roof along a whole front, which comes down from its wall (#500).
static func over_along(ground: Rect2, plate: float, pitch: float, seed_number: int, age: float, stuff_there: String) -> RefCounted:
	var roof: RefCounted = load("res://tools/houses/house_roof.gd").new(seed_number)
	var part := Part.new()
	part.ridge = "x"
	part.pitch = pitch
	part.half = ground.size.y
	part.middle = ground.position.y
	part.slope = func(at: Vector2) -> float: return plate - CLEAR + pitch * (ground.end.y - at.y)
	part.ground = ground.grow_individual(0.25, 0.1, 0.25, 0.4)
	part.reach = part.ground
	part.ends = Vector2(ground.position.x, ground.end.x)
	part.age = age
	roof.parts.append(part)
	roof.stuff = stuff_there
	roof.thick = 0.26
	return roof


## Stops [param ground] in the wall of the older part.
static func _end_at(ground: Rect2, block: HousePlan.Block) -> Rect2:
	var inside := block.rect.grow(HousePlan.WALL * 0.55)
	match block.side:
		"left": ground.size.x = inside.end.x - ground.position.x
		"right": ground = Rect2(inside.position.x, ground.position.y, ground.end.x - inside.position.x, ground.size.y)
		"back": ground.size.y = inside.end.y - ground.position.y
		"front": ground = Rect2(ground.position.x, inside.position.y, ground.size.x, ground.end.y - inside.position.y)
	return ground


## What of [param whole], the roof with all that hangs over, is past the older part on [param side]: a little over the wall that [param block] has there. It begins [param off] from the older
## wall: in that, or before the floor that was put on it and comes out.
static func _jut(whole: Rect2, block: HousePlan.Block, side: String, off: float) -> Rect2:
	var jut := block.outer().grow(CORNER)
	var old := block.parent.outer().grow(off)
	match side:
		"left": return Rect2(whole.position.x, jut.position.y, old.position.x - whole.position.x, jut.size.y)
		"right": return Rect2(old.end.x, jut.position.y, whole.end.x - old.end.x, jut.size.y)
		"back": return Rect2(jut.position.x, whole.position.y, jut.size.x, old.position.y - whole.position.y)
	return Rect2(jut.position.x, old.end.y, jut.size.x, whole.end.y - old.end.y)


## How high the outside of the thatch is.
func top(at: Vector2) -> float:
	var high := _own_top(at)
	if keeps_over.is_valid():
		for below: float in keeps_over.call(at):
			# One that is far below is under that floor, and ends there anyway.
			if high > below + 0.08 + thick - 0.8:
				high = maxf(high, below + 0.08 + thick)
	return high


## The same, whatever lies beside it.
func _own_top(at: Vector2) -> float:
	var high := -INF
	for part in parts:
		var here := _top_of(part, at)
		if high == -INF or here == -INF:
			high = maxf(high, here)
			continue
		# Round in the valley; but not where one of them ends, or it would have a step there.
		var over: float = 0.45 * _far_from_end(part, at) * parts.filter(func(other: Part) -> bool: return other != part).map(func(other: Part) -> float: return _far_from_end(other, at)).max()
		var near := maxf(over - absf(high - here), 0.0) / maxf(over, 0.001)
		high = maxf(high, here) + near * near * over * 0.25
	if high == -INF:
		# Right beside an edge, where that of another part is so near that one line does for both.
		for part in parts:
			var there := at.clamp(part.reach.position, part.reach.end)
			if there.distance_to(at) < 0.1:
				high = maxf(high, _top_of(part, there))
	high += (0.04 * noise.get_noise_2d(at.x, at.y) + 0.02 * noise.get_noise_2d(at.x * 3.1 + 40.0, at.y * 3.1)) * (0.4 if stuff == "slate" else 1.0)
	if ceiling.is_valid():
		high = maxf(high, ceiling.call(at) + 0.05 + thick)
	return high


func under(at: Vector2) -> float:
	return top(at) - thick - more(at)


## How much thicker it is at [param at] than roofs are, where it has more layers than one.
func more(at: Vector2) -> float:
	return (layers_at(at) - 1) * thick


func layers_at(at: Vector2) -> int:
	var highest := -INF
	var count := 1
	for part in parts:
		if parts.all(func(other: Part) -> bool: return other.layers == 1):
			break
		var here := _top_of(part, at.clamp(part.reach.position, part.reach.end) if parts.size() == 1 else at)
		if here > highest:
			highest = here
			count = part.layers
	return count


## Ends it where a roof of [member beside] is higher.
func end_in_others() -> void:
	# So far it still goes on in that, or one would see where it ends; and so far inside the outer wall it is gone.
	const INTO := 0.22
	const IN_WALL := -0.12
	hides = func(at: Vector2) -> bool:
		return beside.any(func(other: Array) -> bool: return (other[0] as Rect2).grow(IN_WALL).has_point(at) and _own_top(at) < other[1]._own_top(at) - INTO)
	for other in beside:
		walls.append((other[0] as Rect2).grow(IN_WALL))


func _far_from_end(part: Part, at: Vector2) -> float:
	var end := part.reach.end - at
	var start := at - part.reach.position
	return clampf(minf(minf(end.x, end.y), minf(start.x, start.y)) / 0.8, 0.0, 1.0)


func _top_of(part: Part, at: Vector2) -> float:
	if not part.reach.grow(0.002).has_point(at):
		return -INF
	var high: float = part.slope.call(at) + CLEAR + thick * part.layers
	if part.ends == Vector2.ZERO:
		return high
	var a := absf(part.across(at))
	var is_lean := part.sags == 0.0
	if part.hills > 0.0:
		# Of two crests, and never of the same height: as land is that somebody has walked over for long.
		# At the walls there is nothing of it, for the plate that the rafters lie on is straight.
		var along := part.along(at)
		high -= part.hills * (0.5 - 0.5 * cos(TAU * along / 6.4 + 0.9) + 0.35 * sin(along * 0.55)) * (1.0 - minf(a / part.half, 1.0))
	if not is_lean:
		high -= part.pitch * (sqrt(a * a + part.sharp) - a)
		var t := clampf(inverse_lerp(part.ends.x, part.ends.y, part.along(at)), 0.0, 1.0)
		high -= part.sags * sin(PI * t) * (1.0 - 0.7 * minf(a / part.half, 1.0))
		if part.gives_way != 0:
			var near := smoothstep(0.45, 1.0, t if part.gives_way > 0 else 1.0 - t)
			high -= GIVES_WAY * near * maxf(1.0 - a / part.half, 0.6 * smoothstep(part.half, part.half + 0.4, a) * float(part.across(at) * part.gives_side > 0.0))
	else:
		# The low edge of a lean-to hangs a little too.
		high -= 0.05 * sin(part.along(at) * 0.9)
	for i in range(0, part.brows.size(), 2):
		if signf(part.across(at)) == part.brows[i + 1]:
			high += EYEBROW * exp(-pow((part.along(at) - part.brows[i]) / 0.78, 2.0)) * smoothstep(part.half - 1.5, part.half + 0.35, a)
	return high


## How old the reed looks that one sees there: that of the part which is on top.
func age(at: Vector3) -> float:
	var highest := -INF
	var is_so := parts[0].age
	for part in parts:
		var here := _top_of(part, Vector2(at.x, at.z).clamp(part.reach.position, part.reach.end) if parts.size() == 1 else Vector2(at.x, at.z))
		if here > highest:
			highest = here
			is_so = part.age if not part.is_patched else _patch(at)
	return is_so


## Of which harvest the reed is there: each piece that was blown off was put back with what there was.
func _patch(at: Vector3) -> float:
	var cell := Vector2(at.x + 0.5 * noise.get_noise_2d(at.z * 2.0, 7.0), at.z + 0.5 * noise.get_noise_2d(at.x * 2.0, 31.0)) / Vector2(1.5, 1.3)
	return [0.02, 0.35, 0.65, 1.0][posmod(floori(cell.x) * 3 + floori(cell.y) * 2 + floori(cell.x / 3.0), 4)]


func build(skin: HouseSkin) -> void:
	skin.ages = age
	var xs := []
	var zs := []
	var bounds := parts[0].ground
	for part in parts:
		bounds = bounds.merge(part.ground)
		xs.append_array([part.ground.position.x, part.ground.end.x])
		zs.append_array([part.ground.position.y, part.ground.end.y])
		for jut in part.juts:
			bounds = bounds.merge(jut)
			xs.append_array([jut.position.x, jut.end.x])
			zs.append_array([jut.position.y, jut.end.y])
		if part.ridge == "x":
			zs.append(part.middle)
		else:
			xs.append(part.middle)
	for wall in walls:
		xs.append_array([wall.position.x, wall.end.x])
		zs.append_array([wall.position.y, wall.end.y])
	for out in outs:
		xs.append_array([out.position.x, out.end.x])
		zs.append_array([out.position.y, out.end.y])
	var across := HouseSkin.lines(bounds.position.x, bounds.end.x, 0.3, xs)
	var deep := HouseSkin.lines(bounds.position.y, bounds.end.y, 0.3, zs)
	var is_out := func(at: Vector2) -> bool:
		return not parts.any(func(part: Part) -> bool: return part.covers(at))
	var is_open := is_out if outs.is_empty() and not hides.is_valid() else func(at: Vector2) -> bool: return is_out.call(at) or outs.any(func(out: Rect2) -> bool: return out.has_point(at)) or hides.is_valid() and hides.call(at)
	for one in _stuffs():
		var is_other := func(at: Vector2) -> bool: return is_open.call(at) or _stuff_at(at) != one
		var made_of := one if not one in HouseStuff.BENT else "tar"
		skin.sheet("outside/" + made_of, across, deep, top, true, is_other, HouseSkin.ALL, Vector3.RIGHT if not one in HouseStuff.BENT or parts[0].ridge == "x" else Vector3.BACK, _lay if one == "slate" else Callable())
		skin.sheet("outside/" + made_of, across, deep, under, false, func(at: Vector2) -> bool:
			return is_other.call(at) or walls.any(func(wall: Rect2) -> bool: return wall.has_point(at)))
	_close_edges(skin, across, deep, is_out)
	for part in parts:
		if part.sags > 0.0:
			skin.ages = func(_at: Vector3) -> float: return part.age
			var one := part.stuff if not part.stuff.is_empty() else stuff
			if one in ["thatch", "reed"]:
				_cap(skin, part, one)
			elif one == "slate":
				_ridge_stones(skin, part)
			elif one == "hull":
				_plank(skin, part)
			elif one == "leather":
				HouseBrook.batten(skin, part, top)
	skin.ages = Callable()


## The planks of a hull, each a little over the next, and the keel along its ridge: a barge that lies upside down (#500).
func _plank(skin: HouseSkin, part: Part) -> void:
	var from := part.ground.position.x if part.ridge == "x" else part.ground.position.y
	var to := part.ground.end.x if part.ridge == "x" else part.ground.end.y
	var half := (part.ground.size.y if part.ridge == "x" else part.ground.size.x) / 2.0
	var place := func(s: float, a: float, lift: float) -> Vector3:
		var at := Vector2(s, part.middle + a) if part.ridge == "x" else Vector2(part.middle + a, s)
		return Vector3(at.x, top(at.clamp(part.ground.position, part.ground.end)) + lift, at.y)
	for side: float in [-1.0, 1.0]:
		var a := 0.13
		while a < half - 0.02:
			var here: Vector3 = place.call((from + to) / 2.0, a * side, 0.0)
			var next: Vector3 = place.call((from + to) / 2.0, minf(a + 0.05, half) * side, 0.0)
			var down := (next - here).normalized()
			var out := down.cross(Vector3.RIGHT if part.ridge == "x" else Vector3.BACK)
			out *= signf(out.y + 0.001)
			var wide := skin.rng.randf_range(0.2, 0.27)
			var step := wide * maxf(Vector2(down.x, down.z).length(), 0.12)
			var s := from
			while s < to - 0.05:
				# No tree was as long as a barge.
				var end := minf(s + skin.rng.randf_range(1.8, 3.6), to)
				if to - end < 0.8:
					end = to
				var path := PackedVector3Array()
				for i in 5:
					path.append((place.call(lerpf(s, end, i / 4.0), minf(a + step / 2.0, half) * side, 0.0) as Vector3) + out * 0.02)
				skin.timber("outside/tar", path, wide + 0.025, 0.04, (out - down * 0.09).normalized(), 0.0, HouseSkin.SEEN, 0.2)
				s = end
			a += step
	var keel := PackedVector3Array()
	for i in 8:
		var t := i / 7.0
		keel.append(place.call(lerpf(from - 0.12, to + 0.12, t), 0.0, 0.07))
	skin.timber("outside/tar", keel, 0.17, 0.22, Vector3.UP, 0.0, HouseSkin.SEEN, 0.5)


## What it is made of, each once.
func _stuffs() -> Array[String]:
	var found: Array[String] = []
	for part in parts:
		var one := part.stuff if not part.stuff.is_empty() else stuff
		if one not in found:
			found.append(one)
	return found


## And at a place: that of the part which is on top there.
func _stuff_at(at: Vector2) -> String:
	var highest := -INF
	var found := stuff
	for part in parts:
		var here := _top_of(part, at)
		if here > highest:
			highest = here
			found = part.stuff if not part.stuff.is_empty() else stuff
	return found


## Where the slates on a piece of the roof round [param middle] are in their rows, for each of its [param points]: metres along the eaves, and metres down from the ridge. By how the roof was meant, so
## the rows go up and down with a wave in it, as they were nailed to it, and none is broken there.
func _lay(middle: Vector2, points: PackedVector3Array) -> PackedVector2Array:
	var part := parts[0]
	for one in parts:
		if _top_of(one, middle) > _top_of(part, middle):
			part = one
	var falls := -Vector2(part.slope.call(middle + Vector2(0.05, 0.0)) - part.slope.call(middle - Vector2(0.05, 0.0)), part.slope.call(middle + Vector2(0.0, 0.05)) - part.slope.call(middle - Vector2(0.0, 0.05)))
	var is_x := absf(falls.x) > absf(falls.y)
	var down := (Vector2(signf(falls.x), 0.0) if is_x else Vector2(0.0, signf(falls.y))) * sqrt(1.0 + part.pitch * part.pitch)
	var found := PackedVector2Array()
	for point in points:
		var at := Vector2(point.x, point.z)
		found.append(Vector2(at.y if is_x else at.x, (at - part.ground.get_center()).dot(down)))
	return found


## Stones that hold the slates down on the ridge.
func _ridge_stones(skin: HouseSkin, part: Part) -> void:
	var way := Vector2.RIGHT if part.ridge == "x" else Vector2.DOWN
	var from := (part.ground.position.x if part.ridge == "x" else part.ground.position.y) + part.crowns.x
	var to := (part.ground.end.x if part.ridge == "x" else part.ground.end.y) - part.crowns.y
	var s := from
	while s < to - 0.05:
		var long := minf(skin.rng.randf_range(0.32, 0.5), to - s)
		var at := Vector2(s + long / 2.0, part.middle) if part.ridge == "x" else Vector2(part.middle, s + long / 2.0)
		if not outs.any(func(out: Rect2) -> bool: return out.has_point(at)) and top(at) < _top_of(part, at) + 0.1 and (beside.is_empty() or not hides.call(at)):
			skin.lump("outside/stone", Vector3(at.x, top(at) + 0.03, at.y), Basis(Vector3(way.x, 0.0, way.y), Vector3.UP, Vector3(way.x, 0.0, way.y).cross(Vector3.UP)), Vector3(long - 0.015, 0.16, 0.3), 0.07, 0.01, HouseSkin.SEEN)
		s += long


## The cut ends of the reed, all round: rounded, and with their own shade under them.
func _close_edges(skin: HouseSkin, xs: PackedFloat32Array, zs: PackedFloat32Array, is_out: Callable) -> void:
	var edges: Array[Array] = []
	var ways: Dictionary[Vector2i, Vector2] = {}
	var is_in := func(i: int, j: int) -> bool:
		return i >= 0 and j >= 0 and i < xs.size() - 1 and j < zs.size() - 1 and not is_out.call(Vector2((xs[i] + xs[i + 1]) / 2.0, (zs[j] + zs[j + 1]) / 2.0))
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			if not is_in.call(i, j):
				continue
			var middle := Vector2((xs[i] + xs[i + 1]) / 2.0, (zs[j] + zs[j + 1]) / 2.0)
			# Nor where something stands on it: what is left of it ends at the wall of that.
			if hides.is_valid() and hides.call(middle) or outs.any(func(out: Rect2) -> bool: return out.has_point(middle)):
				continue
			for side: Array in [[Vector2i(0, -1), Vector2i(i, j), Vector2i(i + 1, j)], [Vector2i(0, 1), Vector2i(i, j + 1), Vector2i(i + 1, j + 1)],
					[Vector2i(-1, 0), Vector2i(i, j), Vector2i(i, j + 1)], [Vector2i(1, 0), Vector2i(i + 1, j), Vector2i(i + 1, j + 1)]]:
				if is_in.call(i + side[0].x, j + side[0].y):
					continue
				edges.append(side)
				for corner: Vector2i in [side[1], side[2]]:
					ways[corner] = ways.get(corner, Vector2.ZERO) + Vector2(side[0])
	# How far out and down each row of the edge is, and how much it looks up.
	var rows := [[0.0, 0.0, 1.5], [0.075, 0.035, 0.9], [0.13, 0.13, 0.3], [0.13, 0.5 * thick, -0.05], [0.07, 0.86 * thick, -0.45], [-0.06, thick, -0.9]]
	if stuff == "slate":
		rows = [[0.0, 0.0, 1.0], [0.03, 0.01, 0.3], [0.03, thick * 0.4, -0.1], [-0.02, thick, -0.9]]
	var usual := rows
	for edge in edges:
		rows = usual
		var layers := 1 if parts.size() == 1 and parts[0].layers == 1 else layers_at((Vector2(xs[edge[1].x] + xs[edge[2].x], zs[edge[1].y] + zs[edge[2].y]) / 2.0) - Vector2(edge[0]) * 0.03)
		if layers > 1:
			rows = _edge_of_layers(layers)
		for row in rows.size() - 1:
			var points := PackedVector3Array()
			var normals := PackedVector3Array()
			for one: Array in [[edge[1], row], [edge[2], row], [edge[2], row + 1], [edge[1], row + 1]]:
				var at := Vector2(xs[one[0].x], zs[one[0].y])
				var out := ways[one[0]].normalized()
				var how: Array = rows[one[1]]
				points.append(Vector3(at.x + out.x * how[0], top(at) - how[1], at.y + out.y * how[0]))
				normals.append(Vector3(out.x, how[2], out.y).normalized())
			var looks := Vector3(edge[0].x, 0.0, edge[0].y)
			var along := Vector3(-looks.z, 0.0, looks.x)
			# At a corner that has come down it can look back a little, over the edge.
			var straight := (points[2] - points[0]).cross(points[3] - points[1]).normalized()
			straight *= signf(straight.dot(normals[0] + normals[1] + normals[2] + normals[3]))
			if straight.dot(looks) < 0.5:
				looks = straight
			var inside := (Vector2(xs[edge[1].x] + xs[edge[2].x], zs[edge[1].y] + zs[edge[2].y]) / 2.0) - Vector2(edge[0]) * 0.03
			var made_of := _stuff_at(inside)
			if made_of in HouseStuff.BENT:
				made_of = "tar"
			var laid := PackedVector2Array()
			if made_of == "slate":
				# The cut sides of one row of them.
				for i in 4:
					laid.append(Vector2(points[i].dot(along), 0.035 + rows[row + int(i > 1)][1]))
			skin.face("outside/" + made_of, points, looks, along, Vector3.ZERO, HouseSkin.ALL, 0.35 if row > 0 else 0.15, normals, HouseSkin.PLAIN, laid)


## The rows of an edge with [param layers], one over the other: each was cut off where whoever laid it thought that the last one had been.
func _edge_of_layers(layers: int) -> Array:
	const OUT: Array[float] = [0.0, 0.13, 0.02, 0.1, -0.04, 0.07]
	var rows := [[0.0, 0.0, 1.5]]
	for i in layers:
		var out: float = OUT[i % OUT.size()]
		for one: Array in [[0.07, 0.07, 0.9], [0.13, 0.28, 0.25], [0.12, 0.66, -0.1], [0.05, 0.9, -0.6]]:
			rows.append([out + one[0], (i + one[1]) * thick, one[2]])
		rows.append([minf(out, OUT[(i + 1) % OUT.size()]) - 0.05, (i + 1.0) * thick, 0.0] if i < layers - 1 else [-0.06, layers * thick, -0.9])
	return rows


## The bundle in which the reed ends on a pointed roof.
func _topknot(skin: HouseSkin, at: Vector2, of: String) -> void:
	var foot := Vector3(at.x, top(at) - 0.55, at.y)
	skin.lathe("outside/" + of, foot, [Vector2(0.62, 0.0), Vector2(0.5, 0.22), Vector2(0.27, 0.62), Vector2(0.15, 0.86), Vector2(0.2, 1.0), Vector2(0.17, 1.14), Vector2(0.05, 1.24), Vector2(0.0, 1.25)], 14)
	skin.lathe("outside/timber", foot + Vector3.UP * 0.83, [Vector2(0.15, 0.0), Vector2(0.19, 0.02), Vector2(0.19, 0.07), Vector2(0.15, 0.09)], 14)


## A second layer over the ridge, cut in points below.
func _cap(skin: HouseSkin, part: Part, of: String) -> void:
	var from := part.ground.position.x if part.ridge == "x" else part.ground.position.y
	var to := part.ground.end.x if part.ridge == "x" else part.ground.end.y
	# Not in a room that stands on it.
	var is_free := func(at: Vector2) -> bool: return not outs.any(func(out: Rect2) -> bool: return out.grow(0.05).has_point(at)) and (beside.is_empty() or not hides.call(at))
	if part.crowns != Vector2.ZERO:
		# As far as the ridge goes, and a little over where it slopes back.
		from += maxf(part.crowns.x - 0.3, 0.0)
		to -= maxf(part.crowns.y - 0.3, 0.0)
		if to - from < 1.0:
			var peak := Vector2((from + to) / 2.0, part.middle) if part.ridge == "x" else Vector2(part.middle, (from + to) / 2.0)
			if is_free.call(peak):
				_topknot(skin, peak, of)
			return
	var place := func(s: float, a: float) -> Vector2: return Vector2(s, part.middle + a) if part.ridge == "x" else Vector2(part.middle + a, s)
	var stations := HouseSkin.lines(from - 0.03, to + 0.03, CAP_EVERY / 4.0)
	var profile := [-1.0, -0.72, -0.4, -0.14, 0.14, 0.4, 0.72, 1.0]
	var scale := minf(part.half / 2.8, 1.0)
	var half_wide := func(s: float) -> float: return scale * (CAP + CAP_POINTS * part.points * (absf(fposmod(s / CAP_EVERY, 1.0) * 2.0 - 1.0) * 2.0 - 1.0)) / sqrt(1.0 + part.pitch * part.pitch) * 1.35
	if of == "reed":
		# No points: bundles laid over it, and cut off where that came out.
		half_wide = func(s: float) -> float: return scale * (CAP + 0.09 * sin(s * 1.9 + part.middle) + 0.05 * sin(s * 5.3)) / sqrt(1.0 + part.pitch * part.pitch) * 1.5
	var height := func(at: Vector2) -> float: return top(at.clamp(part.ground.position, part.ground.end))
	var up := func(s: float, share: float, lift: float) -> Vector3:
		var at: Vector2 = place.call(s, half_wide.call(s) * share)
		return Vector3(at.x, height.call(at) + lift, at.y)
	for i in stations.size() - 1:
		var middle: Vector2 = place.call((stations[i] + stations[i + 1]) / 2.0, 0.0)
		# Where another roof is higher, it is under that.
		if not is_free.call(middle) or parts.any(func(other: Part) -> bool: return other != part and _top_of(other, middle) > _top_of(part, middle) - 0.05):
			continue
		for j in profile.size() - 1:
			var points := PackedVector3Array()
			var normals := PackedVector3Array()
			for one: Array in [[i, j], [i, j + 1], [i + 1, j + 1], [i + 1, j]]:
				points.append(up.call(stations[one[0]], profile[one[1]], CAP_THICK))
				var lean: float = part.pitch * clampf(profile[one[1]] * 2.5, -1.0, 1.0)
				normals.append(Vector3(0.0, 1.0, lean).normalized() if part.ridge == "x" else Vector3(lean, 1.0, 0.0).normalized())
			var looks := (normals[0] + normals[2]).normalized()
			var along := Vector3.RIGHT if part.ridge == "x" else Vector3.BACK
			skin.face("outside/" + of, points, looks, along, Vector3.ZERO, HouseSkin.SEEN, 0.12, normals)
		for side: float in [-1.0, 1.0]:
			var looks := Vector3(0.0, -0.3, side) if part.ridge == "x" else Vector3(side, -0.3, 0.0)
			skin.face("outside/" + of, PackedVector3Array([up.call(stations[i], side, CAP_THICK), up.call(stations[i + 1], side, CAP_THICK), up.call(stations[i + 1], side * 0.97, -0.02), up.call(stations[i], side * 0.97, -0.02)]),
					looks.normalized(), Vector3.RIGHT if part.ridge == "x" else Vector3.BACK, Vector3.ZERO, HouseSkin.SEEN, 0.5)
	for end: float in [stations[0], stations[-1]]:
		if not is_free.call(place.call(end, 0.0)):
			continue
		var looks := (Vector3.RIGHT if part.ridge == "x" else Vector3.BACK) * (-1.0 if end == stations[0] else 1.0)
		for j in profile.size() - 1:
			skin.face("outside/" + of, PackedVector3Array([up.call(end, profile[j], CAP_THICK), up.call(end, profile[j + 1], CAP_THICK), up.call(end, profile[j + 1], -0.1), up.call(end, profile[j], -0.1)]),
					looks, Vector3(looks.z, 0.0, looks.x), Vector3.ZERO, HouseSkin.SEEN, 0.35)
	if of == "reed":
		_cross_ridge(skin, part, Vector2(stations[0], stations[-1]), place, half_wide, is_free)


## What holds that down: pairs of split alder that ride on it, crossed over it, each where one was needed, over a rod along each side (#500).
func _cross_ridge(skin: HouseSkin, part: Part, span: Vector2, place: Callable, half_wide: Callable, is_free: Callable) -> void:
	var s := span.x + skin.rng.randf_range(0.2, 0.5)
	var on := func(at_s: float, a: float, lift: float) -> Vector3:
		var at: Vector2 = place.call(at_s, a)
		return Vector3(at.x, top(at.clamp(part.ground.position, part.ground.end)) + CAP_THICK + lift, at.y)
	var is_hidden := func(at_s: float) -> bool:
		var at: Vector2 = place.call(at_s, 0.0)
		return not is_free.call(at) or parts.any(func(other: Part) -> bool: return other != part and _top_of(other, at) > _top_of(part, at) - 0.05)
	var along := Vector3.RIGHT if part.ridge == "x" else Vector3.BACK
	while s < span.y - 0.15:
		if not is_hidden.call(s):
			for side: float in [-1.0, 1.0]:
				var wide: float = half_wide.call(s)
				var aside := 0.06 * side + skin.rng.randf_range(-0.07, 0.07)
				var foot: Vector3 = on.call(s + aside * 1.6, wide * side * skin.rng.randf_range(1.15, 1.7), 0.02)
				var middle: Vector3 = on.call(s + aside * 1.2, wide * side * 0.5, 0.05)
				var head: Vector3 = on.call(s + aside * 0.6, 0.0, 0.1)
				var way := (head - middle).normalized()
				skin.timber("outside/timber", PackedVector3Array([foot, middle, head, head + way * skin.rng.randf_range(0.14, 0.34)]), skin.rng.randf_range(0.1, 0.15), 0.07, way.cross(along) * side, 0.0, HouseSkin.SEEN, 0.6)
		s += skin.rng.randf_range(0.8, 1.9)
