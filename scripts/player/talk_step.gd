class_name TalkStep
extends RefCounted
## The step or two with which the player comes up to the NPC as a talk opens, so that both
## faces are large (docs/design/conversation.md, "The step up to the NPC"; #329). It says
## how fast to go, and where that ends; the [Player] walks.
##
## [codeblock]
## var step := TalkStep.new(player, npc)
## velocity = step.advance(delta)   # Each physics step, until step.is_over.
## [/codeblock]
##
## It goes straight to the NPC, and only where the player's body has room, on ground they can
## stand on: up and down a low step, but not off a ledge, into water, onto a crate, or through
## somebody. It looks at the whole way again at each physics step, since people move, and
## ends where the way does.

## How far apart they end up, from middle to middle, in metres. Between two whose eyes are more
## than so far above each other it is that difference and [constant ROOM_BESIDE]: nearer, the
## camera has no place from where one face is beside the panel and the other above it, and both
## would be small. Measured for #329.
const DISTANCE := 1.2
const ROOM_BESIDE := 0.8
## How much further off they have to be for a step to be worth it.
const LEAST := 0.1
## How fast the player gets going and slows down, in m/s².
const START := 6.0
const STOP := 5.0
## The most it goes up or down at once, in metres, and how deep the water may be, unless the
## player stands in deeper water already.
const CLIMB := 0.2
const DEPTH := 0.15
## The room kept before whatever is in the way, in metres.
const CLEAR := 0.05
## How far apart it looks at the way, in metres.
const APART := 0.05
## It gives up after this long, and when it doesn't get on for this long, in seconds.
const LONGEST := 3.0
const STUCK_SEC := 0.3

## Whether the player is there, or as near as they get.
var is_over := false

var _player: Player
var _npc: Node3D
var _distance := DISTANCE
## Where it ends, as far as it can tell now, and the level way to the NPC.
var _end: Vector3
var _direction: Vector3
var _lasted := 0.0
var _stuck_for := 0.0


func _init(player: Player, npc: Node3D) -> void:
	_player = player
	_npc = npc
	_end = player.global_position
	_direction = _way().normalized()
	if npc.has_method(&"eye_position"):
		_distance = distance_for(npc.eye_position().y - player.eye_position().y)
	if npc.has_method(&"get_talk_distance"):
		_distance = maxf(_distance, npc.get_talk_distance())
	if player.swimming or player.climbing or _way().length() <= _distance + LEAST:
		is_over = true
	elif player.is_on_floor():
		_end = _find_end()
		is_over = _left() < LEAST


## How far apart two stand whose eyes are [param higher] metres above each other.
static func distance_for(higher: float) -> float:
	return maxf(DISTANCE, absf(higher) + ROOM_BESIDE)


## Where the player will stand.
func get_end() -> Vector3:
	return _player.global_position if is_over else _end


## The level way to the NPC.
func get_direction() -> Vector3:
	return _direction


## Goes on by [param delta] seconds. Returns the velocity the player should have, level.
func advance(delta: float) -> Vector3:
	_lasted += delta
	if is_over or _lasted > LONGEST or not is_instance_valid(_npc) or not _npc.is_inside_tree() or _player.swimming:
		is_over = true
		return Vector3.ZERO
	_direction = _way().normalized()
	if not _player.is_on_floor():
		return Vector3.ZERO  # They land first.
	_end = _find_end()
	var left := _left()
	if left < 0.01:
		is_over = true
		return Vector3.ZERO
	# They turn first.
	var turned := smoothstep(0.5, 0.95, _player.get_facing().dot(_direction))
	_stuck_for = _stuck_for + delta if turned > 0.5 and _player.get_real_velocity().length() < 0.1 else 0.0
	is_over = _stuck_for > STUCK_SEC
	return _direction * minf(minf(_player.body_walk_speed(), sqrt(2.0 * STOP * left)), left / delta) * turned


func _way() -> Vector3:
	var way := _npc.global_position - _player.global_position
	way.y = 0.0
	return way


func _left() -> float:
	return Vector2(_end.x - _player.global_position.x, _end.z - _player.global_position.z).length()


## How far the player gets on the way to where they talk from.
func _find_end() -> Vector3:
	var length := _way().length() - _distance
	var at := _player.global_transform
	var deepest := maxf(DEPTH, _depth_at(at.origin))
	var gone := 0.0
	while gone < length:
		var by := minf(APART, length - gone)
		var next := _next(at, by)
		if next == at:
			# Their feet may have hit the very edge of a low step: a little further they are on it.
			by = minf(APART * 1.5, length - gone)
			next = _next(at, by)
		if next == at or _depth_at(next.origin) > deepest:
			break
		at = next
		gone += by
	return at.origin


## The player's place [param by] metres on from [param at], or [param at] when they can't
## go there.
func _next(at: Transform3D, by: float) -> Transform3D:
	var reach := _direction * (by + CLEAR)
	var next := at
	if _player.test_move(at, reach):
		next = at.translated(Vector3.UP * CLIMB)
		if _player.test_move(at, Vector3.UP * CLIMB) or _player.test_move(next, reach):
			return at
	next = next.translated(_direction * by)
	var ground := KinematicCollision3D.new()
	if not _player.test_move(next, Vector3.DOWN * (next.origin.y - at.origin.y + CLIMB), ground) \
			or ground.get_normal().angle_to(Vector3.UP) > _player.floor_max_angle:
		return at
	next = next.translated(ground.get_travel())
	# Not with the middle of the feet over a ledge.
	var ahead := next.origin + _direction * CLEAR
	var down := PhysicsRayQueryParameters3D.create(ahead + Vector3.UP * CLIMB, ahead + Vector3.DOWN * CLIMB,
			_player.collision_mask, [_player.get_rid()])
	return next if not _player.get_world_3d().direct_space_state.intersect_ray(down).is_empty() else at


func _depth_at(place: Vector3) -> float:
	var water := _player.water.at(place) if _player.water != null else null
	return water.level - place.y if water != null else -INF
