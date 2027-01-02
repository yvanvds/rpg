extends RefCounted
## How far a house is from its plan (#492; docs/design/houses.md, "Nothing is straight"): people built it by eye, each part in its own time, and it has stood for long.
##
## Everything of a house goes through [method at], in one go and without a seam. So what fits together on the plan still does, however crooked it gets:
##
## - the first part was never square: each of its corners is off by up to [constant OFF_SQUARE];
## - what was added stands at an angle to it, by [constant TURNS], and higher or lower, by [constant RISES];
## - a corner has sunk, and the floors go down with it;
## - the walls lean, bulge and wave;
## - some never learned to make a corner, and built an end, or all of it, round (#494);
## - a floor that was put on it later never came down quite where the old walls are: it comes out over the front, by [constant JETTY], more at one end than at the other, and it sags at a corner.

const HousePlan := preload("res://tools/houses/house_plan.gd")
## Metres that a corner of the first part may be from where a square would have it, each way.
const OFF_SQUARE := 0.24
## Degrees that the sides of an addition are turned from those of what it was built on, and its far end from its near one: at least and at most.
const TURNS := Vector2(1.8, 4.2)
## The most that a corner has sunk, and what the far end of an addition may have.
const SINKS := 0.15
const SINKS_ADDED := 0.07
## How far the walls lean at a height of 6 m.
const LEANS := 0.09
const WAVES := 0.055
## How far a wall is from smooth, and how many metres it is from one bulge to the next, about.
const ROUGH := 0.024
const BULGE := 1.3
## How much higher the floor of a wing is than that of the old house, and of a lean-to: at least and at most. In the doorway one goes up or down by that.
const RISES := {"wing": Vector2(0.1, 0.16), "lean_to": Vector2(-0.12, -0.05), "shed": Vector2(-0.1, -0.04)}
## How far the floor above comes out over the front in the middle of it, at least and at most, and how much more or less at its ends, as a share; behind the stair nothing of that is left.
const JETTY := Vector2(0.3, 0.4)
const JETTY_TURNS := Vector2(0.3, 0.5)
const JETTY_FROM := 2.0
## How far that floor is aside of the old walls.
const ASIDE := Vector2(0.08, 0.14)
## How far the corner of it has come down that was let go first, and how far from there one still sees that.
const GIVES_WAY := 0.36
const GIVES_WAY_WIDE := 2.9

## How round a round end is, from 0, square, to 1, half a circle; and how much farther it comes out in its middle, as a share of half the width of the house, so that its room is no smaller.
const BOWS := 0.6
const BOWS_OUT := 0.22
## From the keel to the rail of a house that was built as a boat (#500).
const HULL_HIGH := 4.2
## Metres up such a wall that are as good as straight; and what the leaf of a door in it has with it: how far its boards are from upright, at equal heights from its foot to its top (#540).
const BOW_STEP := 0.3
const LEAF_BOWS := &"bows"
## A house that is round all over: the radius of a wall against half the width that it has on the plan.
const ROUND := 1.128

var crooked := 1.0
## How far the floor above comes out, 0 where it doesn't.
var jetty := 0.0
## Between these heights it goes out: from the ceiling downstairs to the floor on it.
var levels := Vector2.ZERO
## How crooked the first part is, from 0 to 1 (#569): a mason who works with a level builds a straight one, and what somebody else added to it is as crooked as anywhere.
var steady := 1.0
## Off while something is built that stands before the front, such as the porch.
var goes_out := true

var _first := Rect2()
## Half the width of a house that is round, or 0; and of each round end: [where it begins, the way it looks (-1 or 1), half the width of the house, the middle].
var _round := 0.0
var _bows: Array[Array] = []
## How the floor above lies on the old walls: how much the jetty differs from one end to the other, how far it is aside, and between which x that is so; and the corner that has come down, how far and
## from which height to which.
var _turned := 0.0
var _aside := 0.0
## How far it comes out at its free ends too, as somebody sits on a box that is too small (#569); not where a flight of stairs goes up, which would hit one's head.
var _sits := 0.0
var _goes_up_at := [1.0, 1.0]
var _free := [true, true]
var _wing_at := [-INF, INF]
## The same of a low wing under slates, which that floor doesn't take along; and how high what is over such a wing begins: (Vector2) -> height.
var _slates_at := [-INF, INF]
var _over := Callable()
var _corner := Vector2.ZERO
var _gives := 0.0
var _gives_from := Vector2.ZERO
var _corners: Array[Vector3] = []
var _hinges: Array[Dictionary] = []
var _lean := Vector2.ZERO
var _phases := PackedFloat32Array()
## How far the walls of the first part go out and in again, as those of a boat do.
var _bulge := 0.0
var _noise := FastNoiseLite.new()


func _init(plan: HousePlan, seed_number := 0, how_crooked := 1.0) -> void:
	crooked = how_crooked
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_number, "bend"])
	_noise.seed = seed_number
	_noise.frequency = 1.0 / BULGE
	_noise.fractal_octaves = 2
	for i in 8:
		_phases.append(rng.randf() * TAU)
	_lean = Vector2.from_angle(rng.randf() * TAU) * LEANS * rng.randf_range(0.6, 1.0)
	if plan.how("house", "leans", 0.0) != 0.0:
		# To the right, or the left: more than any other, for as long as anybody remembers.
		_lean = Vector2(float(plan.how("house", "leans", 0.0)), 0.03)
	_bulge = plan.how("house", "bulge", 0.0)
	_sits = plan.how("house", "sits", 0.0)
	for stair in plan.outside_stairs:
		if stair.side in ["left", "right"]:
			_goes_up_at[int(stair.side == "right")] = 0.0
	steady = plan.how("house", "crooked", 1.0)
	_first = plan.blocks[0].rect.grow(HousePlan.WALL)
	var middle := Vector3.ZERO
	var lowest := rng.randi() % 4
	for i in 4:
		var one := Vector3(_either(rng) * rng.randf_range(0.3, 1.0) * OFF_SQUARE, -SINKS * (1.0 if i == lowest else rng.randf_range(0.0, 0.45)), _either(rng) * rng.randf_range(0.3, 1.0) * OFF_SQUARE)
		_corners.append(one)
		middle += Vector3(one.x, 0.0, one.z) / 4.0
	for i in 4:
		_corners[i] -= middle
	if plan.blocks[0].is_round:
		_round = plan.blocks[0].rect.size.x / 2.0
	for block in plan.blocks:
		for i in 2 if block.is_along_x() else 0:
			if block.rounds[i]:
				var half := block.outer().size.y / 2.0
				_bows.append([block.outer().position.x + half if i == 0 else block.outer().end.x - half, -1.0 if i == 0 else 1.0, half, block.rect.get_center().y])
	for block in plan.blocks:
		if block.parent == null:
			continue
		var is_x := block.side in ["left", "right"]
		var way := 1.0 if block.side in ["right", "front"] else -1.0
		var old := block.parent.rect
		var edge := (old.end.x if way > 0.0 else old.position.x) if is_x else (old.end.y if way > 0.0 else old.position.y)
		var rises: Vector2 = RISES.get(block.kind, Vector2.ZERO)
		_hinges.append({"is_x": is_x, "way": way, "at": edge + way * HousePlan.WALL / 2.0, "middle": block.rect.get_center().y if is_x else block.rect.get_center().x,
				"deep": block.rect.size.x if is_x else block.rect.size.y, "turns": _turn(rng), "far": _turn(rng), "sinks": rng.randf_range(-0.2, 1.0) * SINKS_ADDED,
				"rises": rng.randf_range(rises.x, rises.y), "plate": block.plate,
				"leans": float(plan.how(block.id, "leans", 0.0))})
		if is_x and block.floors > 1:
			_free[1 if way > 0.0 else 0] = false
			_wing_at[1 if way > 0.0 else 0] = edge
		elif is_x and block.parent == plan.blocks[0] and plan.builder(block).roof in ["slate", "reed"]:
			_slates_at[1 if way > 0.0 else 0] = edge
			_over = func(place: Vector2) -> float: return plan.blocks[0].slope(place) - 0.25
	for one in plan.turns:
		_hinges.append({"is_x": one.is_x, "way": one.way, "at": one.at, "middle": 0.0, "deep": 10.0, "turns": one.turns, "far": 0.0, "sinks": 0.0, "rises": 0.0, "plate": 99.0, "leans": 0.0})
	if not plan.blocks[0].raised or _round > 0.0:
		return
	levels = Vector2(HousePlan.floor_y(1) - HousePlan.BOARDS, HousePlan.floor_y(1) - 0.01)
	var front_is_free := not plan.blocks.any(func(block: HousePlan.Block) -> bool: return block.side == "front") and plan.galleries.is_empty() and plan.hands[0].fashion != "covered"
	if front_is_free:
		jetty = rng.randf_range(JETTY.x, JETTY.y)
		_turned = rng.randf_range(JETTY_TURNS.x, JETTY_TURNS.y) * _either(rng)
	_aside = rng.randf_range(ASIDE.x, ASIDE.y) * (_either(rng) if _free[0] == _free[1] else (-1.0 if _free[0] else 1.0))
	var sags := plan.sags
	_gives = GIVES_WAY
	if sags.is_empty():
		sags = ["front_left", "front_right", "back_right", "back_left"][rng.randi() % 4]
		_gives *= 0.3
	_corner = Vector2(_first.position.x if sags.ends_with("left") else _first.end.x, _first.position.y if sags.begins_with("back") else _first.end.y)
	_gives_from = Vector2(levels.y, plan.blocks[0].plate)


static func _either(rng: RandomNumberGenerator) -> float:
	return 1.0 if rng.randf() < 0.5 else -1.0


static func _turn(rng: RandomNumberGenerator) -> float:
	return tan(deg_to_rad(rng.randf_range(TURNS.x, TURNS.y))) * _either(rng)


## Where a place of the plan is in the house.
func at(place: Vector3) -> Vector3:
	return place + _off(place) * crooked + _rounded(place)


## In how many parts what stands upright and is [param high] has to be to bend with a wall: 1 where the walls are as good as straight, more in a house of which they bow (#540).
func parts(high: float) -> int:
	return maxi(1, ceili(high / BOW_STEP)) if _bulge > 0.0 else 1


## How far a leaf is from upright at the height [param up], from 0 at its foot to 1, by [param bows] of one of its edges.
static func bowed(bows: PackedVector3Array, up: float) -> Vector3:
	var at := clampf(up, 0.0, 1.0) * (bows.size() - 1)
	var i := mini(int(at), bows.size() - 2)
	return bows[i].lerp(bows[i + 1], at - i)


## How far a place of a round house is from where it is on the plan.
func _rounded(place: Vector3) -> Vector3:
	if _round > 0.0:
		var most := maxf(_round, maxf(absf(place.x), absf(place.z)))
		return Vector3(place.x * (ROUND * sqrt(1.0 - place.z * place.z / (2.0 * most * most)) - 1.0), 0.0, place.z * (ROUND * sqrt(1.0 - place.x * place.x / (2.0 * most * most)) - 1.0))
	var off := Vector3.ZERO
	for bow in _bows:
		var far: float = (place.x - bow[0]) * bow[1]
		if far > 0.0:
			# Each square round the point where the end begins becomes rounder: that of the walls, and that of the eaves round it.
			var aside: float = place.z - bow[3]
			var rounder := lerpf(1.0, maxf(far, absf(aside)) / sqrt(far * far + aside * aside), BOWS)
			off.x += bow[1] * far * (rounder * (1.0 + BOWS_OUT * smoothstep(0.0, bow[2], far)) - 1.0)
			off.z += aside * (rounder - 1.0)
	return off


## Where on the plan a place in the house is.
func back(there: Vector3) -> Vector3:
	var place := there
	for i in 8 if _round == 0.0 and _bows.is_empty() else 40:
		place = there - _off(place) * crooked - _rounded(place)
	return place


## The way a face looks there that looks along [param normal] on the plan.
func way(place: Vector3, normal: Vector3) -> Vector3:
	var a := normal.cross(Vector3.UP if absf(normal.y) < 0.8 else Vector3.RIGHT).normalized()
	var b := a.cross(normal)
	const NEAR := 0.05
	var here := at(place)
	return (at(place + b * NEAR) - here).cross(at(place + a * NEAR) - here).normalized()


## The same of what goes along [param along].
func along(place: Vector3, way_there: Vector3) -> Vector3:
	return (at(place + way_there * 0.1) - at(place - way_there * 0.1)).normalized()


func _off(place: Vector3) -> Vector3:
	var u := clampf((place.x - _first.position.x) / _first.size.x, -0.1, 1.1)
	var v := clampf((place.z - _first.position.y) / _first.size.y, -0.1, 1.1)
	var off := _corners[0].lerp(_corners[1], u).lerp(_corners[3].lerp(_corners[2], u), v)
	var rises := 0.0
	# How much here is as crooked as people build, and how far what was added leans away from the old house.
	var share := steady
	var tips := Vector2.ZERO
	off *= steady
	for hinge in _hinges:
		var far: float = ((place.x if hinge.is_x else place.z) - hinge.at) * hinge.way
		# A slope in the doorway; and in the roof a gentler one.
		var over: float = lerpf(HousePlan.WALL, 1.3, smoothstep(hinge.plate - 0.2, hinge.plate + 0.7, place.y))
		rises += hinge.rises * clampf(far / over + 0.5, 0.0, 1.0)
		if far <= 0.0:
			continue
		var into := clampf(far / 1.2, 0.0, 1.0)
		share = lerpf(share, 1.0, into)
		tips += (Vector2.RIGHT if hinge.is_x else Vector2.DOWN) * hinge.way * hinge.leans * into
		var aside: float = hinge.turns * minf(far, 9.0)
		var ahead: float = hinge.far * clampf((place.z if hinge.is_x else place.x) - hinge.middle, -5.0, 5.0) * minf(far / hinge.deep, 1.2)
		off += Vector3(ahead, 0.0, aside) if hinge.is_x else Vector3(aside, 0.0, ahead)
		off.y -= hinge.sinks * minf(far / hinge.deep, 1.2)
	off.y += rises
	# The ground is where it is.
	off.y *= smoothstep(-0.05, HousePlan.PLINTH, place.y)
	var up := maxf(place.y, 0.0)
	var high := minf(up / 6.0, 1.5)
	off.x += high * (tips.x + share * (_lean.x + WAVES * sin(0.5 * place.z + _phases[0]) + WAVES * 0.8 * sin(0.36 * place.x + _phases[1])))
	off.z += high * (tips.y + share * (_lean.y + WAVES * sin(0.45 * place.x + _phases[4]) + WAVES * 0.6 * sin(0.6 * place.z + _phases[5])))
	off.y += share * smoothstep(0.0, 0.5, up) * (0.014 + 0.04 * high) * sin(0.55 * place.x + _phases[2]) * cos(0.62 * place.z + _phases[3])
	if _bulge > 0.0:
		# The sides of a boat: narrow over the keel, widest where one's shoulders are, and in again to the rail.
		var out := _bulge * (sin(PI * clampf(place.y / HULL_HIGH, 0.0, 1.0)) - 0.55)
		off.z += out * clampf((place.z - _first.get_center().y) / _first.size.y * 2.0, -1.15, 1.15)
		off.x += out * clampf((place.x - _first.get_center().x) / _first.size.x * 2.0, -1.15, 1.15)
	off.x += share * ROUGH * _noise.get_noise_3d(place.x, place.y, place.z)
	off.z += share * ROUGH * _noise.get_noise_3d(place.x + 71.0, place.y, place.z)
	off.y += share * ROUGH * 0.4 * smoothstep(0.0, 0.3, up) * _noise.get_noise_3d(place.x, place.y + 71.0, place.z)
	if levels.y > 0.0 and goes_out and place.y > levels.x:
		off += _put_on(place, u, v)
	return off


## How far the floor above comes out over the front at [param x] on the plan.
func comes_out(x: float) -> float:
	return jetty * (1.0 + _turned * (clampf((x - _first.position.x) / _first.size.x, 0.0, 1.0) * 2.0 - 1.0))


## How far the floor that was put on the old walls is from where those are.
func _put_on(place: Vector3, u: float, v: float) -> Vector3:
	var up := smoothstep(levels.x, levels.y, place.y)
	var off := Vector3.ZERO
	# Not in the wing beside it, nor where that comes forward.
	var here := 1.0
	if place.x > _wing_at[1] - 0.6 or place.x < _wing_at[0] + 0.6:
		var into: float = place.x - _wing_at[1] if place.x > _wing_at[1] - 0.6 else _wing_at[0] - place.x
		here = 1.0 - clampf(into / HousePlan.WALL, 0.0, 1.0)
		here *= 1.0 - smoothstep(-0.6, 0.0, into) * clampf((place.z - _first.end.y - 0.15) / 0.75, 0.0, 1.0)
	# Nor a low one beside it: reed takes that up, but slates would have a step there, all along.
	here *= 1.0 - _under_slates(place)
	off.z = here * up * comes_out(place.x) * clampf((place.z - _first.position.y - JETTY_FROM) / (_first.size.y - JETTY_FROM), 0.0, 1.0)
	off.x = here * up * _aside * (1.0 if _free[0] else u) * (1.0 if _free[1] else 1.0 - u)
	if _sits > 0.0:
		off.x += here * up * _sits * (smoothstep(0.55, 1.0, u) * float(_free[1]) * _goes_up_at[1] - smoothstep(0.45, 0.0, u) * float(_free[0]) * _goes_up_at[0])
	var far := Vector2(place.x, place.z).distance_to(_corner) / GIVES_WAY_WIDE
	off.y = -here * _gives * exp(-far * far) * clampf(inverse_lerp(_gives_from.x, _gives_from.y, place.y), 0.0, 1.0)
	return off


## How much of a place is of a low wing under slates, 0 to 1: beside the first part, and before it where the wing stands out, up to the roof of that.
func _under_slates(place: Vector3) -> float:
	var into := maxf(place.x - _slates_at[1], _slates_at[0] - place.x)
	if into < -1.2:
		return 0.0
	if place.y > _over.call(Vector2(place.x, place.z)):
		# Past what hangs over of it.
		return clampf((into - HousePlan.WALL - 0.55) / 0.4, 0.0, 1.0)
	return maxf(clampf(into / HousePlan.WALL - 1.0, 0.0, 1.0), smoothstep(-1.2, -0.6, into) * smoothstep(_first.end.y + 0.05, _first.end.y + 0.65, place.z))
