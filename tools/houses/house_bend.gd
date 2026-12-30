extends RefCounted
## How far a house is from its plan (#492; docs/design/houses.md, "Nothing is straight"): people built it by eye, each part in its own time, and it has stood for long.
##
## Everything of a house goes through [method at], in one go and without a seam. So what fits together on the plan still does, however crooked it gets:
##
## - the first part was never square: each of its corners is off by up to [constant OFF_SQUARE];
## - what was added stands at an angle to it, by [constant TURNS], and higher or lower, by [constant RISES];
## - a corner has sunk, and the floors go down with it;
## - the walls lean, bulge and wave;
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
const RISES := {"wing": Vector2(0.1, 0.16), "lean_to": Vector2(-0.12, -0.05)}
## How far the floor above comes out over the front in the middle of it, at least and at most, and how much more or less at its ends, as a share; behind the stair nothing of that is left.
const JETTY := Vector2(0.3, 0.4)
const JETTY_TURNS := Vector2(0.3, 0.5)
const JETTY_FROM := 2.0
## How far that floor is aside of the old walls.
const ASIDE := Vector2(0.08, 0.14)
## How far the corner of it has come down that was let go first, and how far from there one still sees that.
const GIVES_WAY := 0.36
const GIVES_WAY_WIDE := 2.9

var crooked := 1.0
## How far the floor above comes out, 0 where it doesn't.
var jetty := 0.0
## Between these heights it goes out: from the ceiling downstairs to the floor on it.
var levels := Vector2.ZERO
## Off while something is built that stands before the front, such as the porch.
var goes_out := true

var _first := Rect2()
## How the floor above lies on the old walls: how much the jetty differs from one end to the other, how far it is aside, and between which x that is so; and the corner that has come down, how far and
## from which height to which.
var _turned := 0.0
var _aside := 0.0
var _free := [true, true]
var _wing_at := [-INF, INF]
var _corner := Vector2.ZERO
var _gives := 0.0
var _gives_from := Vector2.ZERO
var _corners: Array[Vector3] = []
var _hinges: Array[Dictionary] = []
var _lean := Vector2.ZERO
var _phases := PackedFloat32Array()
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
	_first = plan.blocks[0].rect.grow(HousePlan.WALL)
	var middle := Vector3.ZERO
	var lowest := rng.randi() % 4
	for i in 4:
		var one := Vector3(_either(rng) * rng.randf_range(0.3, 1.0) * OFF_SQUARE, -SINKS * (1.0 if i == lowest else rng.randf_range(0.0, 0.45)), _either(rng) * rng.randf_range(0.3, 1.0) * OFF_SQUARE)
		_corners.append(one)
		middle += Vector3(one.x, 0.0, one.z) / 4.0
	for i in 4:
		_corners[i] -= middle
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
				"rises": rng.randf_range(rises.x, rises.y), "plate": block.plate})
		if is_x and block.floors > 1:
			_free[1 if way > 0.0 else 0] = false
			_wing_at[1 if way > 0.0 else 0] = edge
	if plan.blocks[0].floors < 2:
		return
	levels = Vector2(HousePlan.floor_y(1) - HousePlan.BOARDS, HousePlan.floor_y(1) - 0.01)
	var front_is_free := not plan.blocks.any(func(block: HousePlan.Block) -> bool: return block.side == "front")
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
	return place + _off(place) * crooked


## Where on the plan a place in the house is.
func back(there: Vector3) -> Vector3:
	var place := there
	for i in 8:
		place = there - _off(place) * crooked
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
	for hinge in _hinges:
		var far: float = ((place.x if hinge.is_x else place.z) - hinge.at) * hinge.way
		# A slope in the doorway; and in the roof a gentler one.
		var over: float = lerpf(HousePlan.WALL, 1.3, smoothstep(hinge.plate - 0.2, hinge.plate + 0.7, place.y))
		rises += hinge.rises * clampf(far / over + 0.5, 0.0, 1.0)
		if far <= 0.0:
			continue
		var aside: float = hinge.turns * minf(far, 9.0)
		var ahead: float = hinge.far * clampf((place.z if hinge.is_x else place.x) - hinge.middle, -5.0, 5.0) * minf(far / hinge.deep, 1.2)
		off += Vector3(ahead, 0.0, aside) if hinge.is_x else Vector3(aside, 0.0, ahead)
		off.y -= hinge.sinks * minf(far / hinge.deep, 1.2)
	off.y += rises
	# The ground is where it is.
	off.y *= smoothstep(-0.05, HousePlan.PLINTH, place.y)
	var up := maxf(place.y, 0.0)
	var high := minf(up / 6.0, 1.5)
	off.x += high * (_lean.x + WAVES * sin(0.5 * place.z + _phases[0]) + WAVES * 0.8 * sin(0.36 * place.x + _phases[1]))
	off.z += high * (_lean.y + WAVES * sin(0.45 * place.x + _phases[4]) + WAVES * 0.6 * sin(0.6 * place.z + _phases[5]))
	off.y += smoothstep(0.0, 0.5, up) * (0.014 + 0.04 * high) * sin(0.55 * place.x + _phases[2]) * cos(0.62 * place.z + _phases[3])
	off.x += ROUGH * _noise.get_noise_3d(place.x, place.y, place.z)
	off.z += ROUGH * _noise.get_noise_3d(place.x + 71.0, place.y, place.z)
	off.y += ROUGH * 0.4 * smoothstep(0.0, 0.3, up) * _noise.get_noise_3d(place.x, place.y + 71.0, place.z)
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
	off.z = here * up * comes_out(place.x) * clampf((place.z - _first.position.y - JETTY_FROM) / (_first.size.y - JETTY_FROM), 0.0, 1.0)
	off.x = here * up * _aside * (1.0 if _free[0] else u) * (1.0 if _free[1] else 1.0 - u)
	var far := Vector2(place.x, place.z).distance_to(_corner) / GIVES_WAY_WIDE
	off.y = -here * _gives * exp(-far * far) * clampf(inverse_lerp(_gives_from.x, _gives_from.y, place.y), 0.0, 1.0)
	return off
