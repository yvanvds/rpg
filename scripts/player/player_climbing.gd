class_name PlayerClimbing
extends RefCounted
## The player on a [Ladder] (#584; docs/design/player-character.md, "Climbing"): where they are on it, and where their feet and hands are then. It moves no node and no
## bone: [Player] goes where [method place] says, and [LadderHold] puts the body there.
##
## All of it follows from one number, [member way]: how far they have climbed, from standing at the foot (0) over the floor above ([member _floor]) to standing there
## ([member _whole]). So they go down as they go up, the other way round, and nothing jumps when they change their mind.
##
## A foot goes up by as many rungs at a time as its leg takes easily ([member _stride]), past the other one, and the hand of the other side goes with it. Half way
## through that, both feet and both hands are at rest, and there they stay when nobody says anything.

## They walk up to it and turn round, are on it, or are done with it.
enum {COMES, TURNS, CLIMBS, OVER}

## Metres from the ladder to who stands at its foot, and between it and the middle of their shape as they go up: they touch nothing.
const AWAY := 0.38
## Who stands on the upper floor is so far behind what of the ladder comes through it.
const CLEAR := 0.37
## How fast a human climbs, in m/s, and how many strides in a second anybody makes at most. With sprint it is more.
const SPEED := 0.62
const STRIDES := 1.5
const SPRINTS := 1.9
## How soon they have that speed, in m/s².
const STARTS := 3.5
## Up to this share of the leg one foot goes up at a time.
const STEP_SHARE := 0.62
## How long a leg that stands is, next to straight.
const STRAIGHT := 0.955
## Coming to it: so near is there, and after so long, or so long without getting on, they leave it.
const THERE := 0.03
const LONGEST := 2.5
const STUCK_SEC := 0.4
## How fast they turn round, in radians a second, and how far from straight they already take hold.
const TURN := 4.5
const FACES := 0.3
## How fast what they came too far or too near goes away.
const SETTLES := 9.0
## The hand goes a little before the foot, as a share of a stride.
const HAND_LEADS := 0.05


## How long the parts of a body are, in metres, standing at rest.
class Body:
	var leg := 0.875
	## From the floor to where the thigh begins, to the ankle and to the ball of the foot.
	var hip := 0.959
	var ankle := 0.084
	var ball := 0.022
	## How far to the side the foot is, and how far in front the ball of it.
	var aside := 0.1
	var ahead := 0.127
	## From the ankle to the ball.
	var foot := 0.15
	var shoulder := 1.445
	var shoulder_aside := 0.18
	var arm := 0.524
	var hand := 0.12
	var neck := 1.537

	static func of(skeleton: Skeleton3D) -> Body:
		var body := Body.new()
		var rest := func(bone: String) -> Vector3: return skeleton.get_bone_global_rest(skeleton.find_bone(bone)).origin
		var thigh: Vector3 = rest.call("LeftUpperLeg")
		var knee: Vector3 = rest.call("LeftLowerLeg")
		var ankle_at: Vector3 = rest.call("LeftFoot")
		var ball_at: Vector3 = rest.call("LeftToes")
		var shoulder_at: Vector3 = rest.call("LeftUpperArm")
		var elbow: Vector3 = rest.call("LeftLowerArm")
		var wrist: Vector3 = rest.call("LeftHand")
		body.leg = thigh.distance_to(knee) + knee.distance_to(ankle_at)
		body.hip = thigh.y
		body.ankle = ankle_at.y
		body.ball = ball_at.y
		body.aside = absf(ball_at.x)
		body.ahead = ball_at.z
		body.foot = ball_at.z - ankle_at.z
		body.shoulder = shoulder_at.y
		body.shoulder_aside = absf(shoulder_at.x)
		body.arm = shoulder_at.distance_to(elbow) + elbow.distance_to(wrist)
		body.hand = wrist.distance_to(rest.call("LeftMiddleProximal"))
		body.neck = rest.call("Neck").y
		return body


## Where a foot or a hand is.
class Spot:
	## In the ladder's space: the ball of the foot, or what the hand holds.
	var at := Vector3.ZERO
	## From 0 on a floor to 1 on a rung. Of a hand: from 0 round a rung to 1 round a pole.
	var kind := 0.0
	## From 0, where it stands or holds, to 1 half way to the next.
	var swings := 0.0


var ladder: Ladder
var body: Body
## COMES, TURNS, CLIMBS or OVER.
var phase := COMES
## How far they are, and how far they were a physics step ago.
var way := 0.0
var way_before := 0.0
## 1 as they go up and -1 as they go down.
var heading := 1
## Seconds since they are on it.
var lasted := 0.0

var _speed := 0.0
var _pace := 1.0
var _long := 0.0
var _gap := 0.0
## How many rungs a foot passes at a time, and how far that is.
var _rungs := 1
var _stride := 0.0
## Where on [member way] the upper floor is, where it ends, and the last place to rest under it.
var _floor := 0.0
var _whole := 0.0
var _last_rest := 0.0
## How many strides there are to the floor, and to the end.
var _strides_up := 0.0
var _strides_all := 0.0
## How far from the ladder the hips are, and how much lower than standing.
var _hips_away := 0.0
var _sinks := 0.0
var _first_hand := 1
var _behind := 0.0
var _for := 0.0
var _stuck_for := 0.0
var _last_left := INF


## [param its_body] is at the foot of [param its_ladder], or at its top, and [param pace] times as fast as a human.
func _init(its_ladder: Ladder, its_body: Body, at_top: bool, pace := 1.0) -> void:
	ladder = its_ladder
	body = its_body
	heading = -1 if at_top else 1
	_pace = pace
	_long = ladder.get_length()
	_gap = ladder.get_gap()
	_rungs = maxi(floori(body.leg * STEP_SHARE / _gap), 1)
	_stride = _rungs * _gap
	_behind = CLEAR + ladder.thick + ladder.lean * ladder.above / ladder.height
	_floor = _long
	_whole = _long + AWAY + _behind
	_last_rest = maxf(floorf((_long - 0.05) / (_stride * 0.5)), 1.0) * _stride * 0.5
	_strides_up = _strides_at(_long)
	# A stride over the floor is about as long as the leg, and there is at least one for each foot.
	_strides_all = ceilf((_strides_up + maxf((_whole - _floor) / (body.leg * 1.1), 1.05)) * 2.0) * 0.5
	_hips_away = 0.2 + 0.2 * body.neck / 1.537
	var across := _hips_away - body.foot
	var reach := sqrt(maxf(pow(body.leg * STRAIGHT, 2.0) - across * across, pow(body.leg * 0.5, 2.0)))
	_sinks = body.leg - reach
	_first_hand = maxi(roundi((body.shoulder - _sinks + body.arm * 0.15) / _gap - ceili(_rungs * 0.5) * 0.5), 1)
	way = _whole if at_top else 0.0
	way_before = way


## The level way, in the world, that who climbs it looks.
func get_facing() -> Vector3:
	var ahead := -ladder.global_basis.z
	return Vector3(ahead.x, 0.0, ahead.z).normalized()


## Where they stand when they are done: on the upper floor or at the foot.
func get_end(at_top: bool) -> Vector3:
	return ladder.to_global(place(_whole if at_top else 0.0))


## The nearest of these to where they are.
func get_nearer_end() -> Vector3:
	return get_end(way > _floor * 0.5)


func is_on() -> bool:
	return phase == CLIMBS


## Whether the ladder is still there.
func is_sound() -> bool:
	return is_instance_valid(ladder) and ladder.is_inside_tree()


## Goes on toward the ladder, from [param at] in the world, by [param delta] seconds and not faster than [param speed]. Returns the velocity the player should have, level.
func come(at: Vector3, speed: float, delta: float) -> Vector3:
	_for += delta
	var left := get_end(heading < 0) - at
	left.y = 0.0
	var far := left.length()
	_stuck_for = _stuck_for + delta if far > _last_left - 0.1 * delta else 0.0
	_last_left = far
	if far < THERE:
		phase = TURNS
		return Vector3.ZERO
	if _for > LONGEST or _stuck_for > STUCK_SEC:
		phase = OVER
	return left / far * minf(speed, maxf(far * 6.0, 0.15))


## Goes on by [param delta] seconds: up when [param wish] is 1, down when it is -1, and when it is 0 to where a foot and a hand come to rest.
func climb(wish: int, sprints: bool, delta: float) -> void:
	way_before = way
	lasted += delta
	var half := _stride * 0.5
	if wish != 0:
		heading = wish
	# What is begun at either end goes on by itself.
	var carries_on := wish != 0 or way < half - 0.001 or way > _last_rest + 0.001
	var goal := (0.0 if heading < 0 else _whole) if carries_on else way
	if wish == 0:
		if way < half:
			goal = half if heading > 0 else 0.0
		elif way > _last_rest:
			goal = _whole if heading > 0 else _last_rest
		else:
			goal = clampf((floorf(way / half + 0.01) if heading < 0 else ceilf(way / half - 0.01)) * half, half, _last_rest)
	var top := get_speed(sprints)
	var left := absf(goal - way)
	if wish == 0 or goal == 0.0 or goal == _whole:
		top = minf(top, sqrt(2.0 * STARTS * left) + 0.04)
	_speed = move_toward(_speed, top * signf(goal - way), STARTS * 2.0 * delta)
	way = move_toward(way, goal, absf(_speed) * delta) if signf(_speed) == signf(goal - way) else clampf(way + _speed * delta, 0.0, _whole)
	if way == goal:
		_speed = 0.0
		if (goal == 0.0 and heading < 0) or (goal == _whole and heading > 0):
			phase = OVER


## How fast they climb, in m/s.
func get_speed(sprints: bool) -> float:
	return minf(SPEED * _pace, STRIDES * _stride) * (SPRINTS if sprints else 1.0)


## Whether who lets go here falls: not over the upper floor.
func can_let_go() -> bool:
	return way < _floor


## Where they are, in the ladder's space: the bottom of their shape.
func place(at_way: float) -> Vector3:
	# Round the corner onto the floor.
	var bend := minf(0.2, _stride * 0.5)
	var off := at_way - _floor
	if absf(off) < bend:
		var part := (off + bend) / (2.0 * bend)
		var corner := _straight(_floor)
		return _straight(_floor - bend).lerp(corner, part).lerp(corner.lerp(_straight(_floor + bend), part), part)
	return _straight(at_way)


func _straight(at_way: float) -> Vector3:
	var up := minf(at_way, _floor)
	return ladder.point(up, 0.0) + Vector3.BACK * (AWAY - maxf(at_way - _floor, 0.0))


## How many strides they have made there. The first half one is from the floor.
func _strides_at(at_way: float) -> float:
	if at_way <= _floor or _whole <= _floor:
		return at_way / _stride - 0.5
	return lerpf(_strides_up, _strides_all, (at_way - _floor) / (_whole - _floor))


func _way_at(strides: float) -> float:
	if strides <= _strides_up:
		return (strides + 0.5) * _stride
	return lerpf(_floor, _whole, (strides - _strides_up) / (_strides_all - _strides_up))


## How far on the ladder they are and no longer standing, 0 to 1.
func get_share(at_way: float) -> float:
	return smoothstep(0.0, _stride * 0.5, at_way) * (1.0 - smoothstep(_floor, lerpf(_floor, _whole, 0.75), at_way))


## Where the hips are, from where they are as one stands at [method place], in the ladder's space.
func hips(at_way: float) -> Vector3:
	var share := get_share(at_way)
	var strides := _strides_at(at_way)
	var behind := minf(at_way, _stride * 0.5) * clampf(1.0 - (strides - _strides_up) * 2.0, 0.0, 1.0)
	# Over the foot that stands.
	var sway := -sin(strides * TAU) * 0.13 * ladder.width * share
	return Vector3(sway, -behind - _sinks * share, (_hips_away - AWAY) * share)


## Where the left ([param side] 0) or the right foot (1) is.
func foot(side: int, at_way: float) -> Spot:
	var strides := _strides_at(at_way)
	var from: int
	var part: float
	if side == 0:
		from = floori(strides)
		part = (strides - from) * 2.0
	else:
		from = floori(strides - 0.5)
		part = (strides - 0.5 - from) * 2.0
	var base := 0 if side == 0 else ceili(_rungs * 0.5)
	# The half stride in which it lands there, for the floor above.
	var lands := from * 2 if side == 0 else from * 2 + 1
	return _between(_foothold(side, from * _rungs + base, lands - 1), _foothold(side, (from + 1) * _rungs + base, lands + 1), _swing(part, 0.06, 0.94))


func _foothold(side: int, rung: int, lands: int) -> Spot:
	var spot := Spot.new()
	var left := -1.0 if side == 0 else 1.0
	if rung <= 0:
		spot.at = Vector3(left * body.aside, body.ball, AWAY - body.ahead)
	elif rung < ladder.count():
		var aside := clampf(body.aside * 1.05, 0.05, maxf(ladder.width * 0.5 - ladder.thick - 0.3 * body.foot, 0.05))
		spot.at = ladder.rung(rung, left * aside) + Vector3.UP * (ladder.rung_radius(rung) + body.ball)
		spot.kind = 1.0
	else:
		var end := place(_whole).z - body.ahead
		var at := end
		if lands < roundi(_strides_all * 2.0) - 1:
			# A bit before where they are then.
			var here := place(_way_at(lands * 0.5 + 0.25)).z - body.ahead
			at = clampf(here, end, -ladder.lean - ladder.thick - body.foot * 1.2)
		spot.at = Vector3(left * body.aside, ladder.height + body.ball, at)
	return spot


## Where the left ([param side] 0) or the right hand (1) is.
func hand(side: int, at_way: float) -> Spot:
	# The hand goes with the foot of the other side. What they take hold of first is where they begin.
	var strides := maxf(_strides_at(at_way) + HAND_LEADS, 0.0) + (0.5 if side == 0 else 0.0)
	var from := floori(strides)
	var base := _first_hand if side == 1 else _first_hand + ceili(_rungs * 0.5) - _rungs
	return _between(_handhold(side, from * _rungs + base), _handhold(side, (from + 1) * _rungs + base), _swing((strides - from) * 2.0, 0.0, 0.9))


func _handhold(side: int, rung: int) -> Spot:
	var spot := Spot.new()
	var left := -1.0 if side == 0 else 1.0
	rung = maxi(rung, 1)
	if rung < ladder.count():
		var most := ladder.width * 0.5 - ladder.thick - 0.45 * body.hand
		spot.at = ladder.rung(rung, left * clampf(body.shoulder_aside * 1.05, 0.05, maxf(most, 0.05)))
	else:
		var end := _long * (1.0 + ladder.above / ladder.height) - 0.05
		spot.at = ladder.point(minf(rung * _gap, end), 0.0, left * ladder.width * 0.5)
		spot.kind = 1.0
	return spot


## How firmly that hand holds on, 0 to 1: first the right one takes hold, and above, the left one lets go first.
func get_grip(side: int, at_way: float) -> float:
	var half := _stride * 0.5
	var late := 0.3 if side == 0 else 0.0
	var over := (at_way - _floor) / (_whole - _floor)
	return smoothstep(0.1 + late, 0.65 + late, at_way / half) * (1.0 - smoothstep(0.35 + late * 0.5, 0.65 + late * 0.5, over))


## How much of a foot's place is this one's and not the clip's.
func get_footing(at_way: float) -> float:
	return smoothstep(0.0, _stride * 0.12, at_way) * (1.0 - smoothstep(0.85, 1.0, (at_way - _floor) / (_whole - _floor)))


static func _swing(part: float, from: float, to: float) -> float:
	return smoothstep(from, to, part)


static func _between(one: Spot, other: Spot, part: float) -> Spot:
	var spot := Spot.new()
	spot.at = one.at.lerp(other.at, part)
	spot.kind = lerpf(one.kind, other.kind, part)
	# What stays where it is, is not lifted.
	spot.swings = sin(part * PI) * clampf(one.at.distance_to(other.at) / 0.1, 0.0, 1.0)
	return spot
